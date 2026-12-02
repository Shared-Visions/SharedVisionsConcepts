#!/bin/bash
# Run the production roster and geometry on macOS without booting an immersive runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
concept=SharedVisionsConcepts01/Concepts/Concept012e.swift
{
    echo "import ImageIO"
    echo 'import simd'
    cat SharedVisionsConcepts01/App/Generated/PersonaRoster.swift
    # The host verifier only needs the palette, not the SwiftUI preview plug-in.
    sed -n '/^import SwiftUI/p; /^enum SharedVisionsBrand {/,/^}/p; /^extension Color {/,/^}/p' \
        SharedVisionsConcepts01/Utility/SharedVisionsBrand.swift
    sed -n '/^let adultHeadshotNumbers:/,/^}/p' SharedVisionsConcepts01/Utility/Helpers.swift
    sed -n '/^fileprivate enum Role:/,/^@MainActor/{ /^@MainActor/!p; }' "$concept"
    sed -n '/^fileprivate struct CommunityTuning:/,/^}/p' "$concept"
    sed -n '/^fileprivate struct CommunityEntryPose {/,/^\/\/ MARK: - End discovery layout/p' "$concept"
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
    verifyBuoyancy()
    verifyPlacement()
    verifyGeometry(ids: ids, photos: photos, joseph: joseph.id, groups: groups)
}
func verifyBuoyancy() {
    check(DocumentaryBuoyancy.offset(at: 0) == .zero, "entry begins at equilibrium")
    let limit = DocumentaryBuoyancy.maximumDisplacement
    check(limit <= 0.006, "clearance envelope at most 6 mm")
    var previous = SIMD3<Float>.zero
    var velocity = SIMD3<Float>.zero
    var peak: Float = 0
    var sum: Float = 0
    var range = SIMD3<Float>.zero
    for frame in 1...36000 {
        let time = Double(frame) / 60
        let offset = DocumentaryBuoyancy.offset(at: time)
        let nextVelocity = (offset - previous) * 60
        let distance = simd_length(offset)
        check(distance <= limit, "documentary remains within its reserved clearance")
        check(simd_length(nextVelocity) < 0.001, "documentary speed below 1 mm/s")
        check(simd_length(nextVelocity - velocity) * 60 < 0.0006, "continuous gentle acceleration")
        peak = max(peak, distance)
        sum += distance
        range = simd_max(range, abs(offset))
        previous = offset
        velocity = nextVelocity
    }
    check(simd_reduce_min(range) > 0.001, "measurable displacement along all three axes")
    check((0.001...0.003).contains(sum / 36000), "restrained typical displacement")
    check(DocumentaryBuoyancy.offset(at: 71) != DocumentaryBuoyancy.offset(at: 11), "no minute-long repeating cycle")
    print(String(format: "Quiet Buoyancy from 10 minutes of 60 Hz samples: %.2f mm average, %.2f mm peak, %.1f mm clearance envelope.",
                 sum / 36, peak * 1000, limit * 1000))
}

func verifyPlacement() {
    let layout = CommunityTuning().layout
    let scenePoints = [layout.documentaryPosition, layout.filterPosition]
        + Array(layout.positions(ids: communityMembers.map(\.id), matching: nil).values)
    for height: Float in [1, 1.5, 1.9] {
        for yaw: Float in [-2.1, 0, 1.6] {
            let eye = SIMD3<Float>(0.32 + yaw, height, -0.27)
            let rotation = simd_quatf(angle: yaw, axis: [0, 1, 0])
                * simd_quatf(angle: 0.45, axis: [1, 0, 0])
                * simd_quatf(angle: -0.62, axis: [0, 0, 1])
            let pose = CommunityEntryPose(position: eye, forward: rotation.act([0, 0, -1]))!
            check(simd_distance(pose.orientation.act([0, 1, 0]), [0, 1, 0]) < 0.0001, "upright root")
            let world = scenePoints.map { pose.position + pose.orientation.act($0) }
            check(abs(world[0].y - height) < 0.0001, "actual entry eye height")
            check(simd_distance(world[0], eye + simd_quatf(angle: yaw, axis: [0, 1, 0]).act([0, 0, -1.7])) < 0.0001, "entry heading and distance")
            for (local, placed) in zip(scenePoints, world) {
                check(simd_distance(pose.orientation.inverse.act(placed - eye), local) < 0.0001, "shared root transform")
            }
            let later = CommunityEntryPose(position: eye + [0.4, 0.1, 0.2], forward: [1, 0, 0])!
            check(later.position != pose.position, "re-entry samples a new position")
            check(world == scenePoints.map { pose.position + pose.orientation.act($0) }, "original placement remains stable")
        }
    }
    check(CommunityEntryPose(position: .zero, forward: [0, 1, 0]) == nil, "vertical heading needs a usable sample")
}

func verifyGeometry(ids: [String], photos: Set<String>, joseph: String, groups: [Set<String>]) {
    let defaults = CommunityTuning()
    check(defaults.viewingDistance == 1.7, "1.7 m default")
    let observers: [SIMD3<Float>] = [.zero, [-0.18,0,0], [0.18,0,0], [0,0.16,0], [0,-0.16,0]]
    var arrangements = 0, transitions = 0, profiles = 0, movingProfiles = 0, roleRoutes = 0
    var minGap = Float.infinity, maxGap: Float = 0
    for depth in [1.3, 1.7, 2.2] {
      for scale in [1.0, 1.35, 1.55] {
        for fov in [120.0, 160.0, 180.0] {
            let layout = DiscoveryLayout(bubbleScale: scale, fieldOfViewDegrees: fov, viewingDistance: depth)
            let film = layout.documentaryPosition, controls = layout.filterPosition
            let selected = layout.memberRadius * 1.24
            check(layout.documentaryClearanceRadius >= layout.documentaryRadius + DocumentaryBuoyancy.maximumDisplacement,
                  "layout accounts for the full documentary displacement")
            for eye in observers {
                check(clearsPanel(sphere: film, radius: layout.documentaryClearanceRadius, panel: controls,
                                  halfSize: layout.filterHalfSize, eye: eye), "moving documentary clears filter controls")
            }
            check(abs(film.z + Float(depth)) < 0.0001 && abs(layout.documentaryRadius / layout.memberRadius - 4) < 0.0001, "distance and 4:1 diameter")
            check(atan2(abs(controls.y) + layout.filterHalfSize.y, -controls.z) < 28 * .pi / 180, "controls in initial view")
            let all = layout.positions(ids: ids, matching: nil, portraitIDs: photos, featuredID: joseph)
            let cells = all.values.map(layout.surface)
            if depth == 1.7 && scale == 1.35 && fov == 160 {
                let frontToEdge = ids.sorted {
                    abs(layout.surface(all[$0]!).x) < abs(layout.surface(all[$1]!).x)
                }
                let contributorIDs = Set(communityMembers.filter(\.isContributor).map(\.id))
                for region in [frontToEdge.prefix(12), frontToEdge.suffix(12)] {
                    check((2...10).contains(region.filter(contributorIDs.contains).count), "mix of contributors and fictional members")
                }
            }
            for cell in cells {
                let row = (cell.y / layout.rowStep).rounded()
                let column = cell.x / layout.pitch - row * 0.5
                check(abs(cell.y - row * layout.rowStep) < 0.0001 && abs(column - column.rounded()) < 0.0001, "hex lattice coordinates")
                check(cells.contains { abs(simd_distance(cell, $0) - layout.pitch) < 0.0001 }, "each seat has a lattice neighbor")
            }
            check(abs(layout.rowStep / layout.pitch - sqrt(3) / 2) < 0.0001, "equilateral nearest-neighbor spacing")
            var visited = [cells[0]]
            for _ in cells {
                for cell in cells where !visited.contains(cell) {
                    if visited.contains(where: { simd_distance(cell, $0) < layout.pitch + 0.0001 }) {
                        visited.append(cell)
                    }
                }
            }
            check(visited.count == 50, "contiguous occupancy")
            func verifyProjection(_ member: SIMD3<Float>) {
                for eye in observers {
                    check(clearsPanel(sphere: member, radius: selected, panel: controls,
                                      halfSize: layout.filterHalfSize, eye: eye), "filter clearance: \(depth) \(scale) \(fov) \(member) \(eye)")
                    let a = member - eye, b = film - eye
                    let separation = atan2(simd_length(simd_cross(a, b)), simd_dot(a, b))
                    let needed = asin(selected / simd_length(a)) + asin(layout.documentaryClearanceRadius / simd_length(b))
                    check(separation > needed, "documentary clearance: \(depth) \(scale) \(fov) \(member) \(eye)")
                }
            }
            if depth == 1.7 && scale == 1.35 && fov == 160 {
                let developers = Set(communityMembers.filter { $0.matches(.developer) }.map(\.id))
                let gathered = layout.positions(ids: ids, matching: developers, portraitIDs: photos, featuredID: joseph)
                let routes = ids.map { layout.route(from: all[$0]!, to: gathered[$0]!) }
                let peak = (0...40).map { sample in
                    let time = Float(sample) / 40 * DiscoveryRoute.duration
                    let points = ids.indices.map { index in
                        let fraction = DiscoveryRoute.progress(at: time, index: index, matches: developers.contains(ids[index]))
                        return routes[index].position(at: fraction)
                    }
                    return points.indices.reduce(0) { count, i in
                        count + points.prefix(i).filter { simd_distance($0, points[i]) < layout.memberRadius * 2 }.count
                    }
                }.max()!
                check(peak <= 28, "Developer gathering staggers crossing routes (observed peak: \(peak))")
                print("Default All → Developer: at most \(peak) simultaneous intersecting pairs in 41 sampled frames.")
            }
            let roles = [all] + groups.map { layout.positions(ids: ids, matching: $0, portraitIDs: photos, featuredID: joseph) }
            for (index, source) in roles.enumerated() {
                for (otherIndex, destination) in roles.enumerated() where index != otherIndex {
                    for id in ids where source[id] != destination[id] {
                        let route = layout.route(from: source[id]!, to: destination[id]!)
                        for sample in 0...24 { verifyProjection(route.position(at: Float(sample) / 24)) }
                        roleRoutes += 1
                    }
                }
            }
            var previous = all
            for matching in [nil] + groups.map(Optional.some) + [Set(ids.prefix(1)), Set(ids.prefix(35)), nil] {
                let field = layout.positions(ids: ids, matching: matching, portraitIDs: photos, featuredID: joseph)
                check(field.count == 50 && Set(field.values).count == 50, "unique member cells")
                check(Set(field.values) == Set(all.values), "filter reuses the occupied honeycomb")
                if let matching {
                    let active = matching.map { simd_distance(field[$0]!, controls) }.max()!
                    let inactive = ids.filter { !matching.contains($0) }.map { simd_distance(field[$0]!, controls) }.min()!
                    check(active <= inactive + 0.0001, "nearest cells reserved for matching members")
                } else {
                    check(field == all, "original seats restored")
                }
                for (index, id) in ids.enumerated() {
                    let point = field[id]!
                    check(point.z < 0, "all members remain forward of viewer")
                    verifyProjection(point)
                    for other in ids.prefix(index) {
                        let next = field[other]!
                        let separation = simd_distance(point, next)
                        check(separation > selected + layout.memberRadius + 0.004, "member separation")
                        if abs(simd_distance(layout.surface(point), layout.surface(next)) - layout.pitch) < 0.0001 {
                            check(abs(separation - layout.pitch) < 0.01, "neighbor spacing after projection")
                        }
                    }
                    if matching?.contains(id) != false {
                        for halfSize: SIMD2<Float> in [[0.215, 0.225], [0.215, 0.060]] {
                            let eye: SIMD3<Float> = [0.10, -0.06, 0.07]
                            let forward = simd_normalize(point - eye)
                            guard let card = layout.profilePlacement(for: point, halfSize: halfSize, eye: eye,
                                    forward: forward, neighbors: field.filter { $0.key != id }.map(\.value)) else {
                                check(false, "no adjacent profile for \(id) at \(point) (\(depth), \(scale), \(fov))")
                                continue
                            }
                            let gap = card.projectedGap(to: point, radius: selected, eye: eye)
                            minGap = min(minGap, gap)
                            maxGap = max(maxGap, gap)
                            check(clearsPanel(sphere: point, radius: selected, panel: card.center,
                                              halfSize: halfSize, eye: eye), "independent profile-to-portrait clearance")
                            check((0.028...0.060).contains(gap), "profile projected edge gap \(gap) m for \(id)")
                            check(card.projectedGap(to: film, radius: layout.documentaryClearanceRadius, eye: eye) >= 0, "profile clears documentary")
                            check(!card.intersectsPanel(at: controls, halfSize: layout.filterHalfSize, eye: eye), "profile clears filter panel")
                            let angle = acos(simd_clamp(simd_dot(forward, simd_normalize(card.center - eye)), -1, 1))
                            check(angle < 23 * .pi / 180 && card.viewOverflow(eye: eye, forward: forward) <= 0.0001,
                                  "profile fits in the member's current view, including peripheral cells")
                            profiles += 1
                        }
                    }
                    let start = previous[id]!
                    if start != point {
                        let route = layout.route(from: start, to: point)
                        for step in 0...24 { verifyProjection(route.position(at: Float(step) / 24)) }
                        check(simd_distance(route.position(at: 0), start) < 0.0001, "transition starts at rendered position")
                        check(simd_distance(route.position(at: 1), point) < 0.0001, "transition endpoint drift")
                        if matching?.contains(id) != false {
                            let rendered = route.position(at: 0.47)
                            guard let card = layout.profilePlacement(for: rendered, halfSize: [0.215, 0.225], eye: .zero,
                                     forward: simd_normalize(rendered), neighbors: []) else {
                                check(false, "profile opens alongside a member in transit")
                                continue
                            }
                            check((0.028...0.060).contains(card.projectedGap(to: rendered, radius: selected, eye: .zero)),
                                  "moving selection is measured from rendered pose")
                            let resumed = layout.route(from: rendered, to: point)
                            check(simd_distance(resumed.position(at: 0), rendered) < 0.0001 &&
                                  simd_distance(resumed.position(at: 1), point) < 0.0001, "close resumes exactly at frozen pose")
                            movingProfiles += 1
                        }
                        transitions += 1
                    }
                }
                previous = field
                arrangements += 1
            }
        }
      }
    }
    print("All 30 ordered All/role transitions at each tuning: \(roleRoutes) moving routes clear both exclusion regions.")
    print(String(format: "PASS: %d arrangements, %d transitions, %d settled profiles and %d in transit, %.1f–%.1f mm projected portrait-to-panel clearance.", arrangements, transitions, profiles, movingProfiles, minGap * 1000, maxGap * 1000))
}
verifyDiscovery()
SWIFT
} | xcrun swift -D CONCEPT012E_VERIFY -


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
