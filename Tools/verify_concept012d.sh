#!/bin/bash
# Run the production roster and geometry on macOS without booting an immersive runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
concept=SharedVisionsConcepts01/Concepts/Concept012d.swift
{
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

func verifyDiscovery() {
    let people = mockPeople
    let ids = people.map(\.id)
    let photos = Set(people.filter { $0.headshot != nil }.map(\.id))
    check(people.count == 50 && Set(ids).count == 50, "50 unique member IDs")
    check(Set(people.map(\.name)).count == 50, "50 distinct member names")
    check(people.allSatisfy { (1...3).contains($0.interests.count) }, "interest counts")
    let expectedURLs = ["https://stepinto.vision", "https://www.linkedin.com/in/vrhermit/",
                        "https://apps.apple.com/au/app/project-graveyard/id6476829074"]
    guard let joseph = people.first(where: { $0.name == "Joseph Simpson" }) else { exit(1) }
    check(joseph.title == "visionOS Developer" && joseph.role == .developer, "Joseph title/category")
    check(joseph.company == "Step into Vision" && joseph.headshot == nil, "Joseph organization/portrait")
    check(joseph.bio == "I share practical visionOS example code, articles, labs, guides, newsletters, and community resources through Step Into Vision, and host weekly Office Hours for visionOS developers.", "Joseph biography")
    check((joseph.links + joseph.apps).map { $0.url.absoluteString } == expectedURLs, "Joseph's URLs")
    let groups = Role.allCases.map { role in Set(people.filter { $0.role == role }.map(\.id)) }
    check(groups.map(\.count) == [13, 10, 10, 9, 8], "role filter membership")
    check(groups.reduce(into: Set<Int>()) { $0.formUnion($1) } == Set(ids), "all members reachable")
    let catalog = URL(fileURLWithPath: "SharedVisionsConcepts01/Assets.xcassets")
    let files = FileManager.default.enumerator(at: catalog, includingPropertiesForKeys: nil)
    let bundled = Set(files?.compactMap { ($0 as? URL)?.lastPathComponent } ?? [])
    for asset in people.compactMap(\.headshot) {
        check(bundled.contains("\(asset).imageset"), "bundled portrait \(asset)")
    }
    let developers = Set(people.filter { $0.role == .developer }.map(\.id))
    let observers: [SIMD3<Float>] = [.zero, [-0.18,0,0], [0.18,0,0], [0,0.16,0], [0,-0.16,0]]
    var arrangements = 0, segments = 0
    for scale in [1.0, 1.35, 1.55] {
        for ratio in [3.0, 4.0, 4.5] {
            for fov in [120.0, 160.0, 180.0] {
                let layout = DiscoveryLayout(bubbleScale: scale, documentaryRatio: ratio, fieldOfViewDegrees: fov)
                let all = layout.positions(ids: ids, matching: nil, portraitIDs: photos, featuredID: joseph.id)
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
                        func sumDistances(_ positions: [Int: SIMD3<Float>]) -> Float {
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
    print("PASS: 50 members, 5 roles, supplied profile, \(arrangements) arrangements and \(segments) transitions; documentary projection from 5 viewing positions.")
}
verifyDiscovery()
SWIFT
} | xcrun swift -
