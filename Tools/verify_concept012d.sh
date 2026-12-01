#!/bin/bash
# Run the production roster and geometry on macOS without booting an immersive runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
concept=SharedVisionsConcepts01/Concepts/Concept012d.swift
{
    echo "import ImageIO"
    cat SharedVisionsConcepts01/Layouts/DomeLayout.swift
    cat SharedVisionsConcepts01/App/Generated/PersonaRoster.swift
    # The host verifier only needs the palette, not the SwiftUI preview plug-in.
    sed -n '/^import SwiftUI/p; /^enum SharedVisionsBrand {/,/^}/p; /^extension Color {/,/^}/p' \
        SharedVisionsConcepts01/Utility/SharedVisionsBrand.swift
    sed -n '/^let adultHeadshotNumbers:/,/^}/p' SharedVisionsConcepts01/Utility/Helpers.swift
    sed -n '/^fileprivate enum Role:/,/^@MainActor/{ /^@MainActor/!p; }' "$concept"
    sed -n '/^fileprivate struct DiscoveryLayout {/,/^\/\/ MARK: - End discovery layout/p' "$concept"
    cat <<'SWIFT'
func check(_ pass: Bool, _ message: String) {
    guard pass else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

/// Intersect the sightline through a sphere with a viewer-facing panel and
/// compare the nearest point on that panel to its projected sphere silhouette.
func clearsPanel(sphere: SIMD3<Float>, radius: Float, panel: SIMD3<Float>,
                 halfSize: SIMD2<Float>, eye: SIMD3<Float>) -> Bool {
    let depthAxis = simd_normalize(panel - eye)
    let forward = simd_dot(sphere - eye, depthAxis)
    if forward <= 0 { return true }
    let panelDepth = simd_distance(panel, eye)
    let right = simd_normalize(simd_cross(depthAxis, [0, 1, 0]))
    let up = simd_cross(right, depthAxis)
    let displacement = (sphere - eye) * panelDepth / forward - (panel - eye)
    let point = abs(SIMD2(simd_dot(displacement, right), simd_dot(displacement, up)))
    let delta = simd_max(point - halfSize, .zero)
    return simd_length(delta) > radius * panelDepth / forward
}

struct AssetContents: Decodable {
    struct Image: Decodable { let filename: String }
    let images: [Image]
}

func verifyDiscovery() {
    let people = communityMembers
    let ids = people.map(\.id)
    let photos = Set(people.filter { $0.headshot != nil }.map(\.id))
    check(people.count == 50 && Set(ids).count == 50, "50 unique member IDs")
    check(Set(people.map(\.name)).count == 50, "50 distinct member names")
    check(people.allSatisfy { (0...3).contains($0.interests.count) }, "interest counts")
    let expectedURLs = ["https://stepinto.vision", "https://www.linkedin.com/in/vrhermit/",
                        "https://apps.apple.com/au/app/project-graveyard/id6476829074"]
    guard let joseph = people.first(where: { $0.name == "Joseph Simpson" }) else { exit(1) }
    check(joseph.title == "visionOS Developer" && joseph.matches(.developer), "Joseph title/category")
    check(joseph.company == "Step into Vision" && joseph.headshot != nil, "Joseph organization/portrait")
    check(joseph.bio == "I share practical visionOS example code, articles, labs, guides, newsletters, and community resources through Step Into Vision, and host weekly Office Hours for visionOS developers.", "Joseph biography")
    check((joseph.links + joseph.apps).map { $0.url.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) } == expectedURLs.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }, "Joseph's URLs")
    let contributors = people.filter(\.isContributor)
    let prototypes = people.filter { !$0.isContributor }
    check(contributors.count == 28 && prototypes.count == 22, "28 contributors / 22 prototypes")
    check(Set(prototypes.map(\.id)).isSubset(of: Set(fictionalMembers.map(\.id))), "original fictional identities")
    check(people.filter { $0.name == "Joseph Simpson" }.count == 1 && joseph.isContributor, "one actual Joseph")
    check(people.allSatisfy { $0.name != "Testing Test" }, "no test record")
    let noPortrait = contributors.filter { $0.headshot == nil }
    check(Set(noPortrait.map(\.name)) == ["Alan Moore", "Ian Hamilton", "Jimmy Balladares", "Mel Randall", "Mike Bundy", "PaoloPV"], "six correct monograms")
    check(noPortrait.allSatisfy { $0.portraitMode == .placeholder && !$0.initials.isEmpty }, "usable monograms")
    check(Set(contributors.compactMap(\.headshot)).count == 22, "22 distinct actual photographs")
    let groups = Role.allCases.map { role in Set(people.filter { $0.matches(role) }.map(\.id)) }
    check(groups.allSatisfy { !$0.isEmpty }, "all filters populated")
    for (name, expected) in [
        ("Rich Fallat", Set([Role.developer, .artist, .designer])),
        ("Roz McNulty", [.developer, .videographer]),
        ("Andrew Leitch", [.designer, .videographer, .artist]),
        ("Amir Berenjian", [.videographer, .designer]),
        ("Tim Mitra", [.developer])
    ] {
        check(people.first { $0.name == name }.map { expected.isSubset(of: $0.roles) } == true, "role mapping for \(name)")
    }
    check(people.first { $0.name == "Mike Bundy" }?.roles.isEmpty == true, "unknown role stays in All")
    check(people.allSatisfy { $0.matches(nil) }, "All includes every member")
    guard let rich = contributors.first(where: { $0.name == "Rich Fallat" }) else { exit(1) }
    check(rich.apps.filter { $0.kind == .appStore }.count == 5 && rich.apps.filter { $0.kind == .testFlight }.count == 1, "Rich's released and beta apps")
    for record in contributors.flatMap({ $0.links + $0.apps }) {
        check(["http", "https"].contains(record.url.scheme) && record.url.host != nil, "valid supplied link \(record.url)")
    }
    let catalog = URL(fileURLWithPath: "SharedVisionsConcepts01/Assets.xcassets")
    let files = FileManager.default.enumerator(at: catalog, includingPropertiesForKeys: nil)
    let imageSets = files?.compactMap { $0 as? URL }.filter { $0.pathExtension == "imageset" } ?? []
    for person in people {
        guard let asset = person.headshot else { continue }
        guard let folder = imageSets.first(where: { $0.deletingPathExtension().lastPathComponent == asset }) else {
            check(false, "missing portrait \(asset)")
            continue
        }
        guard person.isContributor else { continue }
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("Contents.json")),
              let catalog = try? JSONDecoder().decode(AssetContents.self, from: data),
              let filename = catalog.images.first?.filename,
              let src = CGImageSourceCreateWithURL(folder.appendingPathComponent(filename) as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            check(false, "cannot decode optimized image for \(person.name)")
            continue
        }
        check(max(cg.width, cg.height) <= 1024, "optimized dimensions for \(asset)")
    }
    let developers = Set(people.filter { $0.matches(.developer) }.map(\.id))
    let observers: [SIMD3<Float>] = [.zero, [-0.18,0,0], [0.18,0,0], [0,0.16,0], [0,-0.16,0]]
    var arrangements = 0, segments = 0
    for scale in [1.0, 1.35, 1.55] {
        for ratio in [3.0, 4.0, 4.5] {
            for fov in [120.0, 160.0, 180.0] {
                let layout = DiscoveryLayout(bubbleScale: scale, documentaryRatio: ratio, fieldOfViewDegrees: fov)
                let all = layout.positions(ids: ids, matching: nil, portraitIDs: photos, featuredID: joseph.id)
                if scale == 1.35 && ratio == 4 && fov == 160 {
                    let byAzimuth = people.sorted { left, right in
                        let a = all[left.id]!, b = all[right.id]!
                        return abs(atan2(a.x, -a.z)) < abs(atan2(b.x, -b.z))
                    }
                    for group in [byAzimuth.prefix(12), byAzimuth.suffix(12)] {
                        let real = group.filter(\.isContributor).count
                        check((2...10).contains(real), "mix of contributors and prototypes across the dome")
                    }
                }
                let film = layout.documentaryPosition, controls = layout.filterPosition
                let selectedRadius = layout.memberRadius * 1.24 + 0.008
                check(abs(layout.documentaryRadius / layout.memberRadius - Float(ratio)) < 0.0001, "diameter ratio")
                func verifyProjection(_ member: SIMD3<Float>) {
                    for offset in observers {
                        let eye = SIMD3<Float>(0, DomeLayout.defaultEyeLevel, 0) + offset
                        check(clearsPanel(sphere: member, radius: selectedRadius, panel: controls,
                                          halfSize: [0.26, 0.085], eye: eye), "filter clearance: \(scale), \(ratio), \(member), \(offset)")
                        let a = member - eye, b = film - eye
                        let separation = atan2(simd_length(simd_cross(a, b)), simd_dot(a, b))
                        let needed = asin(selectedRadius / simd_length(a)) + asin(layout.documentaryRadius / simd_length(b))
                        check(separation > needed, "documentary angular clearance: \(scale), \(ratio), \(fov), \(member), \(offset)")
                    }
                }
                var previous = all
                for matching in [nil] + groups.map(Optional.some) + [Set(ids.prefix(1)), Set(ids.prefix(35)), nil] {
                    let field = layout.positions(ids: ids, matching: matching, portraitIDs: photos, featuredID: joseph.id)
                    check(field.count == 50 && Set(field.values).count == 50, "every member occupies a distinct seat")
                    if let matching {
                        func sumDistances(_ positions: [String: SIMD3<Float>]) -> Float {
                            matching.reduce(0) { $0 + simd_distance(positions[$1]!, controls) }
                        }
                        check(sumDistances(field) <= sumDistances(all) + 0.02, "gathering toward controls")
                    } else { check(field == all, "stable All arrangement") }
                    for (index, id) in ids.enumerated() {
                        let point = field[id]!
                        verifyProjection(point)
                        let radius = layout.memberRadius
                        for other in ids.prefix(index) {
                            check(simd_distance(point, field[other]!) > selectedRadius + radius + 0.008, "bubble separation")
                        }
                        let profile = layout.profilePosition(for: point, halfSize: [0.18, 0.20])
                        if matching == developers && id == joseph.id && scale == 1.35 && ratio == 4 && fov == 160 {
                            let edge = abs(atan2(profile.x, -profile.z)) + atan(0.18 / hypot(profile.x, profile.z))
                            print(String(format: "Joseph Developer profile outer edge: %.1f° (maximum 38°)", edge * 180 / .pi))
                            check(edge < 38 * .pi / 180, "Joseph's full Developer profile must fit the forward 76-degree field")
                        }
                        let eye = SIMD3<Float>(0, DomeLayout.defaultEyeLevel, 0)
                        for offset in observers {
                            check(clearsPanel(sphere: point, radius: selectedRadius, panel: profile,
                                              halfSize: [0.18, 0.20], eye: eye + offset), "profile covers member: \(point), \(profile), \(offset)")
                            check(clearsPanel(sphere: film, radius: layout.documentaryRadius, panel: profile,
                                              halfSize: [0.18, 0.20], eye: eye + offset), "profile covers film: \(point), \(profile), \(offset)")
                        }
                        let start = previous[id]!
                        if start != point {
                            let route = layout.route(from: start, to: point)
                            for step in 0...24 { verifyProjection(route.position(at: Float(step) / 24)) }
                            check(simd_distance(route.position(at: 1), point) < 0.0001, "transition endpoint drift")
                            segments += 1
                        }
                    }
                    previous = field
                    arrangements += 1
                }
            }
        }
    }
    print("PASS: 50 members, 5 roles, 28 contributors, 22 prototypes, \(arrangements) arrangements and \(segments) transitions; documentary projection from 5 viewing positions.")
}
verifyDiscovery()
SWIFT
} | xcrun swift -D CONCEPT012D_VERIFY -


# Optional independent round-trip check against the team's original ZIP.
if [[ $# -gt 0 ]]; then
    python3 - "$1" <<'PYTHON'
import json
import sys
import zipfile
from pathlib import Path

root = Path("SharedVisionsConcepts01/App/Generated/Concept012dContributors.json")
credits = json.loads(root.read_bytes())
by_source_name = {p["sourceName"]: p for p in credits}
with zipfile.ZipFile(Path(sys.argv[1]).expanduser()) as archive:
    rows = json.loads(archive.read("credits.json"))
    test, = (r for r in rows if r["name"] == "Testing Test")
    joseph, = (r for r in rows if r["name"] == "Joseph Simpson")
    assert test["display_name"] == joseph["display_name"]
    assert archive.read(test["image_file"]) == archive.read(joseph["image_file"])
    retained = [r for r in rows if r != test]
    assert len(retained) == len(by_source_name)
    for row in retained:
        person = by_source_name[row["name"]]
        source = person["source"]
        assert person["name"] == row["display_name"]
        assert source.get("bio", person["bio"]) == row["bio"], person["name"]
        assert source.get("creditRole", person["title"]) == row["credit_role"]
        assert source.get("company", person["company"]) == row["company"]
        assert source["links"] == row["links"]
        assert source["imageFile"] == row["image_file"]
        expected = "Contributor-" + Path(row["image_file"]).stem if row["image_file"] else None
        assert person["portrait"] == expected, person["name"]
        visible = {v["url"].rstrip("/"): v for v in person["links"] + person["apps"]}
        for link in row["links"]:
            shown = visible[link["url"].rstrip("/")]
            assert shown["title"] == link["text"] and shown.get("notes") == link.get("notes")
    assert sum(len(r["links"]) for r in retained) == 52
print("PASS: source credits, biographies, company fields, preferred names, 52 links and image associations match the archive.")
PYTHON
fi
