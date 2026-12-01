#!/usr/bin/env python3
"""Import a contributor credit export for Concept012d. See --help for invocation."""
import argparse
import base64
import csv
import fcntl
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import unicodedata
import zipfile
from collections import Counter
from contextlib import ExitStack
from pathlib import Path, PurePosixPath
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
MAPPINGS = ROOT / "Tools/import_concept012d_mappings.json"
CREDITS = ROOT / "SharedVisionsConcepts01/App/Generated/Concept012dContributors.json"
CATALOG = ROOT / "SharedVisionsConcepts01/Assets.xcassets/Concept012dContributors"
REPORT = ROOT / "Tools/import_concept012d_report.md"
FIELDS = {"name": "Name", "display_name": "Display name", "credit_role": "Credit role",
          "company": "Company", "bio": "Bio", "links": "Links", "city": "City",
          "state_province": "State / province", "country": "Country",
          "image_file": "Image file", "image_status": "Image status"}
ROLES = {"Developer", "Designer", "Artist", "Videographer", "Producer"}
INTERESTS = {"design", "code", "video", "photo", "audio", "model", "music", "education",
             "fitness", "retail", "gaming", "productivity"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def slug(value):
    letters = unicodedata.normalize("NFKD", value).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]+", "-", letters.casefold()).strip("-")


def encode(value):
    return (json.dumps(value, ensure_ascii=False, indent=2) + "\n").encode()


def visible(text):
    return text if text and text.strip() else None


def validate_url(url):
    parts = urlsplit(url)
    require(parts.scheme in {"http", "https"} and parts.hostname and not parts.username
            and not parts.password and not any(c.isspace() or ord(c) < 32 for c in url),
            f"Invalid submitted web URL: {url!r}")
    return parts


def link_kind(url, curated):
    parts = validate_url(url)
    if parts.hostname == "apps.apple.com" and re.search(r"/app/(?:[^/]+/)?id\d+/?$", parts.path):
        return "appStore"
    if parts.hostname == "testflight.apple.com" and re.fullmatch(r"/join/[A-Za-z0-9]+/?", parts.path):
        return "testFlight"
    return curated.get(url, "link")


def key(row):
    return row["name"], row["display_name"], row["image_file"]


def crosscheck(rows, csv_bytes):
    reader = csv.DictReader(io.StringIO(csv_bytes.decode("utf-8-sig"), newline=""))
    require(set(FIELDS.values()).issubset(reader.fieldnames or []), "CSV columns are incomplete")
    indexed = {}
    for source in reader:
        row = {k: source[v] for k, v in FIELDS.items()}
        row["links"] = json.loads(row["links"])
        require(key(row) not in indexed, f"Duplicate CSV submission: {key(row)}")
        indexed[key(row)] = row
    for row in rows:
        require(all(k in row for k in FIELDS), "JSON columns are incomplete")
        other = indexed.pop(key(row), None)
        require(other is not None, f"No unique CSV counterpart: {key(row)}")
        for field in FIELDS:
            value = row[field] if row[field] is not None else ""
            require(other[field] == value, f"JSON/CSV mismatch for {key(row)} in {field}")
    require(not indexed, f"Unmatched CSV submissions: {list(indexed)}")


def validate_mapping(mapping, identity):
    for field, allowed in [("roles", ROLES), ("interests", INTERESTS)]:
        values = mapping.get(field, [])
        require(len(values) == len(set(values)) and all(v in allowed for v in values),
                f"Invalid {field} mapping for {identity}: {values}")
    require(len(mapping.get("interests", [])) <= 3, f"More than three interests: {identity}")


def destinations(row, identity, curated):
    links, apps = [], []
    for supplied in row["links"]:
        url = supplied["url"]
        kind = link_kind(url, curated)
        require(kind in {"appStore", "testFlight", "productWebsite", "appCollection", "link"},
                f"Invalid link kind {kind}: {identity}")
        value = {"title": visible(supplied.get("text")) or validate_url(url).hostname,
                 "url": url, "kind": kind}
        if visible(supplied.get("notes")):
            value["notes"] = supplied["notes"]
        (links if kind == "link" else apps).append(value)
    return links, apps


def profile(row, identity, mapping, curated, image_asset, problems):
    validate_mapping(mapping, identity)
    links, apps = destinations(row, identity, curated)
    result = {"id": identity, "name": visible(row["display_name"]) or row["name"],
              "sourceName": row["name"], "title": visible(row["credit_role"]),
              "company": visible(row["company"]), "bio": visible(row["bio"]), "links": links, "apps": apps,
              "roles": mapping.get("roles", []), "interests": mapping.get("interests", []),
              "portrait": image_asset,
              "portraitMode": mapping.get("portraitMode", "lift") if image_asset else "placeholder"}
    require(result["portraitMode"] in {"lift", "original", "placeholder"}, f"Invalid portrait mode: {identity}")
    # Future exports may change professions. Reuse reviewed roles and interests
    # only as long as the submission still contains the evidence they rely on.
    evidence = json.dumps([row["credit_role"], row["bio"], row["links"]], ensure_ascii=False).casefold()
    if any(phrase.casefold() not in evidence for phrase in mapping.get("requires", [])):
        result["roles"] = []
        result["interests"] = []
        problems.append(f"{row['display_name']}: reviewed role evidence changed; available under All pending review.")
    if crop := mapping.get("portraitCrop"):
        require(set(crop) == {"x", "y", "width", "height"} and
                0 <= crop["x"] < crop["x"] + crop["width"] <= 1 and
                0 <= crop["y"] < crop["y"] + crop["height"] <= 1,
                f"Invalid normalized portrait crop: {identity}")
        # A new image submission needs a fresh framing review.
        if mapping.get("cropSource") == row["image_file"] and image_asset:
            result["portraitCrop"] = crop
    # Keep the source order, labels, URLs and notes, including records split
    # between Links and Apps in the visible profile. City/state/country stay out.
    source = {"imageFile": row["image_file"], "imageStatus": row["image_status"], "links": row["links"]}
    for output_key, input_key, source_key in [("title", "credit_role", "creditRole"),
                                               ("company", "company", "company"), ("bio", "bio", "bio")]:
        if row[input_key] != result[output_key]:
            source[source_key] = row[input_key]
    if row["credit_role"] and row["credit_role"] == mapping.get("hidePlaceholderTitle"):
        source["creditRole"] = row["credit_role"]
        result["title"] = None
    if row["bio"] and row["bio"] == mapping.get("hidePlaceholderBio"):
        source["bio"] = row["bio"]
        result["bio"] = None
    if approved := mapping.get("approvedProfile"):
        for field, source_field in [("title", "creditRole"), ("company", "company"), ("bio", "bio")]:
            source[source_field] = row["credit_role" if field == "title" else field]
            result[field] = approved[field]
        # Preserve future submitted destinations and notes in the visible profile.
        # The approved Step Into Vision URL differs only by its trailing slash.
        for field in ["links", "apps"]:
            merged = [dict(v) for v in approved[field]]
            for v in merged:
                validate_url(v["url"])
            for item in result[field]:
                match = next((v for v in merged if v["url"].rstrip("/") == item["url"].rstrip("/")), None)
                if match is None:
                    merged.append(item)
                elif "notes" in item:
                    match["notes"] = item["notes"]
            result[field] = merged
        source["overrideBasis"] = approved["basis"]
    result["source"] = source
    return result


def image_name(path):
    p = PurePosixPath(path)
    require(len(p.parts) == 2 and p.parts[0] == "images"
            and re.fullmatch(r"[A-Za-z0-9_-]+", p.stem)
            and p.suffix.casefold() in {".png", ".jpg", ".jpeg", ".heic"},
            f"Invalid or unsupported contributor image reference: {path}")
    return "Contributor-" + p.stem


def import_profiles(rows, mappings, image_names):
    profiles, images, excluded, problems = [], {}, [], []
    seen_names, seen_ids, image_owners = set(), set(), {}
    mapped = mappings["members"]
    for row in rows:
        rejected = next((entry for entry in mappings["excluded"]
                         if key(row) == (entry["name"], entry["displayName"], entry["imageFile"])), None)
        if rejected:
            excluded.append(rejected)
            continue
        identity = slug(visible(row["name"]) or row["display_name"])
        display = (visible(row["display_name"]) or row["name"]).strip().casefold()
        require(identity and identity not in seen_ids and display not in seen_names,
                f"Ambiguous contributor ID or display name: {key(row)}. Review before importing.")
        seen_ids.add(identity)
        seen_names.add(display)
        photo = row["image_file"]
        asset = None
        if photo:
            require(photo not in {entry["imageFile"] for entry in mappings["excluded"]},
                    f"Submission uses a known excluded test photo: {identity} / {photo}")
            asset = image_name(photo)
            require(asset.casefold() not in image_owners, f"Image associated with multiple contributors: {photo}")
            image_owners[asset.casefold()] = identity
            if photo not in image_names:
                problems.append(f"{row['display_name']}: missing referenced file {photo}; using initials.")
                asset = None
            elif row["image_status"] != "Included":
                problems.append(f"{row['display_name']}: conflicting image status; using initials pending review.")
                asset = None
            else:
                images[asset] = photo
        if identity not in mapped:
            problems.append(f"{row['display_name']}: classification awaits review; available under All.")
        profile_value = profile(row, identity, mapped.get(identity, {}),
                                mappings["appDestinations"].get(identity, {}), asset, problems)
        profiles.append(profile_value)
    require(len(profiles) <= 50, f"{len(profiles)} valid contributors exceed the 50-member concept capacity")
    require(profiles, "No valid contributors in source export")
    referenced = {row["image_file"] for row in rows if row["image_file"]}
    for name in sorted(image_names - referenced):
        problems.append(f"Unreferenced image: {name}; excluded.")
    return sorted(profiles, key=lambda p: p["id"]), images, excluded, problems


def report(profiles, rows, excluded, problems, credits_json, credits_csv, identical):
    photos = [p for p in profiles if p["portrait"]]
    submitted = sum(len(p["source"]["links"]) for p in profiles)
    notes = sum(bool(l.get("notes")) for p in profiles for l in p["source"]["links"])
    counts = Counter(v["kind"] for p in profiles for v in p["links"] + p["apps"])
    missing = [p["name"] for p in profiles if not p["portrait"]]
    unmapped = [p["name"] for p in profiles if not p["roles"]]
    lines = ["# Concept012d contributor import", "",
             f"The JSON and CSV match across all 11 fields for {len(rows)} submissions. "
             f"The roster includes {len(profiles)} contributors, {len(photos)} matched portraits "
             f"and {len(missing)} monograms. {50-len(profiles)} prototype seats remain.",
             "", f"All {submitted} submitted URLs and {notes} supplied link notes are retained. "
             "The original URL order lives in each profile’s source metadata.",
             "", "## Reviewed decisions", ""]
    for entry in excluded:
        lines.append(f"- Excluded {entry['name']} (displayed as {entry['displayName']}, {entry['imageFile']}). {entry['reason']}")
    for digest, names in identical.items():
        lines.append(f"- Byte-identical source images (SHA-256 `{digest}`): " + ", ".join(sorted(names)) + ". Exact row metadata determines ownership.")
    if missing:
        lines.append("- Monograms: " + ", ".join(missing) + ".")
    if unmapped:
        lines.append("- All-only contributors: " + ", ".join(unmapped) + ".")
    for label, field in [("Professional title", "title"), ("Company", "company"),
                         ("Biography", "bio"), ("Submitted links", "links")]:
        empty = [p["name"] for p in profiles
                 if not (p["source"]["links"] if field == "links" else p[field])]
        if empty:
            lines.append(f"- {label} supplied empty or as a placeholder ({len(empty)}): " + ", ".join(empty) + ".")
    for p in profiles:
        source = p["source"]
        if basis := source.get("overrideBasis"):
            lines.append(f"- {p['name']}: approved visible profile ({basis}) with original submission retained.")
        suppressed = [key for key, visible_key in [("creditRole", "title"), ("company", "company"), ("bio", "bio")]
                      if source.get(key) and not p.get(visible_key)]
        if suppressed:
            lines.append(f"- {p['name']}: suppressed empty or placeholder {', '.join(suppressed)} in the visible profile. Original values retained.")
        for value in p["links"] + p["apps"]:
            if "placeholder" in value.get("notes", "").casefold():
                lines.append(f"- {p['name']}: {value['title']} carries a contributor-supplied placeholder note.")
    lines += ["- Contributor identity keys derive from source names. Display names preserve the contributor’s spelling and casing.",
              "", "## Visible destinations", ""]
    for kind, amount in sorted(counts.items()):
        lines.append(f"- {kind}: {amount}.")
    lines += ["", "## Source fingerprints", "",
              f"- credits.json SHA-256: `{hashlib.sha256(credits_json).hexdigest()}`",
              f"- credits.csv SHA-256: `{hashlib.sha256(credits_csv).hexdigest()}`"]
    if problems:
        lines += ["", "## Review on update", ""] + [f"- {v}" for v in problems]
    lines += ["", "## Updating the export", "",
              "Missing or conflicting image references fall back to initials. Unlisted contributors and changed role evidence remain visible under All until their classifications are reviewed in import_concept012d_mappings.json. Professional credit text always comes from the submission or the documented Joseph override.",
              "", "Review new product websites and app collections in appDestinations. Direct App Store and TestFlight URLs are classified by host and route. An ambiguous duplicate identity, shared portrait between retained contributors, CSV discrepancy or more than 50 valid contributors stops the import before bundled files change."]
    lines += ["", "Run from the repository root with an export ZIP or extracted directory.", "",
              "```sh", 'python3 Tools/import_concept012d.py "$HOME/Downloads/contributor-credits.zip"', "```", ""]
    return "\n".join(lines).encode()


def write_if_changed(path, data):
    if not path.exists() or path.read_bytes() != data:
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary = ROOT / ".codex-work/contributor-import/pending-output"
        temporary.write_bytes(data)
        os.replace(temporary, path)


def run(args, stack):
    source = args.source.expanduser().resolve()
    if source.is_dir():
        def read(name):
            path = (source / name).resolve()
            require(path.is_relative_to(source), f"File outside source export: {name}")
            return path.read_bytes()
        image_names = {p.relative_to(source).as_posix() for p in (source / "images").glob("*")
                       if p.is_file() and not p.name.startswith(".")}
    else:
        archive = stack.enter_context(zipfile.ZipFile(source))
        filenames = [entry.filename for entry in archive.infolist() if not entry.is_dir()]
        require(len(filenames) == len(set(filenames)), "Ambiguous duplicate archive filenames")
        read = archive.read
        image_names = {name for name in filenames if name.startswith("images/") and not PurePosixPath(name).name.startswith(".")}
    json_bytes = read("credits.json")
    csv_bytes = read("credits.csv")
    rows = json.loads(json_bytes)
    crosscheck(rows, csv_bytes)
    mappings = json.loads(MAPPINGS.read_bytes())
    profiles, images, excluded, problems = import_profiles(rows, mappings, image_names)
    fingerprints = {}
    for filename in sorted(image_names):
        image_name(filename)
        digest = hashlib.sha256(read(filename)).hexdigest()
        fingerprints.setdefault(digest, []).append(filename)
    identical = {digest: names for digest, names in fingerprints.items() if len(names) > 1}
    for digest, names in identical.items():
        require(len(set(names).intersection(images.values())) <= 1,
                f"Identical source images assigned to distinct retained contributors: {names} ({digest})")
    for person in profiles:
        if "portraitCrop" in person:
            digest = mappings["members"][person["id"]]["cropSHA256"]
            if person["source"]["imageFile"] not in fingerprints.get(digest, []):
                del person["portraitCrop"]
                problems.append(f"{person['name']}: supplied photo changed; reviewed crop disabled until reframed.")
    output = encode(profiles)
    summary = report(profiles, rows, excluded, problems, json_bytes, csv_bytes, identical)
    if args.validate_only:
        print(summary.decode())
        return
    cache = ROOT / ".codex-work/contributor-import"
    cache.mkdir(parents=True, exist_ok=True)
    lock = stack.enter_context((cache / "import.lock").open("a"))
    fcntl.flock(lock, fcntl.LOCK_EX)
    # Validate the whole batch outside the asset catalogue. A failed conversion
    # leaves the bundled roster and portraits intact.
    stage = cache / "portraits"
    stage.mkdir(exist_ok=True)
    manifest = []
    for asset, name in sorted(images.items()):
        if source.is_dir():
            path = (source / name).resolve()
            require(path.is_relative_to(source), f"Image outside source export: {name}")
            manifest.append({"asset": asset, "source": str(path)})
        else:
            manifest.append({"asset": asset, "data": base64.b64encode(read(name)).decode()})
    subprocess.run(["xcrun", "swift", str(ROOT / "Tools/optimize_contributor_portraits.swift"), str(stage)],
                   input=encode(manifest), check=True)
    write_if_changed(CATALOG / "Contents.json", encode({"info": {"author": "xcode", "version": 1}}))
    for asset in images:
        folder = asset + ".imageset"
        contents = (stage / folder / "Contents.json").read_bytes()
        entries = json.loads(contents)["images"]
        for item in entries:
            if filename := item.get("filename"):
                write_if_changed(CATALOG / folder / filename, (stage / folder / filename).read_bytes())
        write_if_changed(CATALOG / folder / "Contents.json", contents)
    write_if_changed(CREDITS, output)
    write_if_changed(REPORT, summary)
    retained = set(p.stem for p in CATALOG.glob("*.imageset")) - set(images)
    if retained:
        print("Assets no longer referenced; review before quarantine:", ", ".join(sorted(retained)))
    print(f"{len(rows)} submissions checked; {len(profiles)} contributors; {len(images)} portraits. See {REPORT.relative_to(ROOT)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Export ZIP or extracted directory containing credits.json, credits.csv and images/")
    parser.add_argument("--validate-only", action="store_true", help="Validate input and print report without modifying the repository")
    try:
        with ExitStack() as stack:
            run(parser.parse_args(), stack)
    except (ValueError, OSError, KeyError, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        sys.exit(f"Contributor import failed: {error}")
