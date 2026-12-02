//  Shared Visions Concepts
//
//  Title: Concept012e
//
//  Subtitle: Shared Visions Community — Spatial Refinement
//
//  Description: A documentary-centered immersive community discovery experience with eye-relative entry placement, a curved honeycomb of 50 community bubbles, and adjacent member profiles.
//
//  Type: Space
//  Featured: true
//  Created by Jeffrey Berthiaume on 12/3/26.

import SwiftUI
import RealityKit
import Vision
import UIKit
import CoreImage
import AVKit
import ARKit
import QuartzCore
import simd

struct Concept012e: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow
    @State private var role: Role?
    @State private var selected: String?
    @State private var returningToDirectory = false
    @State private var filtersVisible = true
    @State private var tuningVisible = false
    @State private var tuning = CommunityTuning()
    private let portraits = PersonaPortraitStore.shared
    @State private var scene = CommunityScene()

    var body: some View {
        RealityView { content, attachments in
            scene.install(in: &content)
            refresh(attachments)
        } update: { _, attachments in
            refresh(attachments)
        } attachments: {
            ForEach(communityMembers) { person in
                Attachment(id: person.id) {
                    PersonAttachment(person: person, portrait: portraits.portrait(for: person),
                                     isSelected: selected == person.id, matchesFilter: matches(person)) {
                        if matches(person) { selected = person.id }
                    }
                }
            }
            Attachment(id: "documentary") { DocumentaryInvitation() }
            Attachment(id: "filters") {
                if filtersVisible {
                    CommunityFilters(role: role, tuning: tuningControl, exit: exitConcept) { newRole in
                        if newRole != role {
                            selected = nil
                            role = newRole
                        }
                    } close: { filtersVisible = false }
                } else {
                    HStack {
                        Button { filtersVisible = true } label: {
                            Label("Community filters", systemImage: "line.3.horizontal.decrease")
                        }
                        Button("Return to directory", systemImage: "rectangle.portrait.and.arrow.right",
                               action: exitConcept).labelStyle(.iconOnly)
                    }
                }
            }
            Attachment(id: "profile") {
                if let person = communityMembers.first(where: { $0.id == selected }) {
                    PersonSelectionOverlay(person: person) { selected = nil }
                        .id(person.id)
                }
            }
        }
        .task { await portraits.loadIfNeeded(for: communityMembers) }
        .onAppear {
            returningToDirectory = false
            dismissWindow(id: "MainWindow")
        }
        .onDisappear {
            scene.stop()
            if !returningToDirectory { openWindow(id: "MainWindow") }
        }
    }

    private var tuningControl: some View {
        Button { tuningVisible.toggle() } label: { Image(systemName: "slider.horizontal.3") }
            .accessibilityLabel("Prototype tuning")
            .popover(isPresented: $tuningVisible) { CommunitySliders(tuning: $tuning) {
                selected = nil
                tuningVisible = false
                scene.recenter()
            } }
    }

    private func exitConcept() {
        guard !returningToDirectory else { return }
        returningToDirectory = true
        // Start the directory scene while the immersive scene can still request windows.
        openWindow(id: "MainWindow")
        Task { await dismissImmersiveSpace() }
    }

    private func matches(_ person: Person) -> Bool { person.matches(role) }

    private func refresh(_ attachments: RealityViewAttachments) {
        scene.refresh(attachments, tuning: tuning, role: role, selected: selected, reduceMotion: reduceMotion)
    }
}

#Preview { Concept012e() }

fileprivate struct CommunityTuning: Equatable {
    var bubbleScale = 1.35
    var viewingDistance = 1.7
    var fieldOfViewDegrees = 160.0
    var glassOpacity = 0.18

    var layout: DiscoveryLayout {
        DiscoveryLayout(bubbleScale: bubbleScale, fieldOfViewDegrees: fieldOfViewDegrees,
                        viewingDistance: viewingDistance)
    }
}

// Each attachment owns its SwiftUI input. The transparent shells have no collider,
// so a shell cannot intercept hover, pinch, accessibility activation or a profile link.
@MainActor
fileprivate final class CommunityScene {
    private final class Orb {
        let root = Entity()
        let shell: ModelEntity
        var base: SIMD3<Float> = .zero
        var destination: SIMD3<Float>?
        var route: DiscoveryRoute?
        var elapsed: Float = 0
        let index: Int
        let phase: Float
        var matchesDestinationRole: Bool?

        init(mesh: MeshResource, material: PhysicallyBasedMaterial, index: Int) {
            shell = ModelEntity(mesh: mesh, materials: [material])
            self.index = index
            phase = Float(index) * 2.39996
            root.addChild(shell)
        }
    }

    private let root = Entity()
    private var orbs: [String: Orb] = [:]
    private let documentaryRoot = Entity()
    private var documentary: ModelEntity?
    private var documentaryRest = SIMD3<Float>.zero
    private var buoyancyTime: Double = 0
    private var subscription: EventSubscription?
    private var time: Float = 0
    private var reduceMotion = false
    private var lastTuning: CommunityTuning?
    private var lastRole: Role?
    private var targets: [String: SIMD3<Float>] = [:]
    private var selectedID: String?
    private var profileEntity: ViewAttachmentEntity?
    private var profileSize: SIMD2<Float>?
    private var profileViewpoint: (eye: SIMD3<Float>, forward: SIMD3<Float>)?
    private var entryPose: CommunityEntryPose?
    private let fallbackPose = CommunityEntryPose(position: [0, DomeLayout.defaultEyeLevel, 0], forward: [0, 0, -1])!
    private var session: ARKitSession?
    private var tracking: WorldTrackingProvider?
    private var placementTask: Task<Void, Never>?

    func install(in content: inout RealityViewContent) {
        stop()
        root.isEnabled = false
        content.add(root)
        let mesh = MeshResource.generateSphere(radius: 1)
        let material = glass(0.18)
        for (index, person) in communityMembers.enumerated() {
            let orb = Orb(mesh: mesh, material: material, index: index)
            root.addChild(orb.root)
            orbs[person.id] = orb
        }
        let smoke = WaterSphereMaterial.make(tint: UIColor(white: 0.055, alpha: 1),
                                             opacity: 0.58, emissiveIntensity: 0.025)
        let film = ModelEntity(mesh: mesh, materials: [smoke])
        root.addChild(documentaryRoot)
        documentaryRoot.addChild(film)
        documentary = film
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.tick(Float(event.deltaTime))
        }
        beginPlacement()
    }

    private func beginPlacement() {
        placementTask?.cancel()
        placementTask = Task { [weak self] in
            guard let self else { return }
            #if targetEnvironment(simulator)
            // Simulator may report a tracked anchor in a coordinate frame
            // that does not match the rendered camera. Use a known entry pose.
            #if DEBUG
            if let injected = ProcessInfo.processInfo.environment["SV_012E_EYE_HEIGHT"],
               let height = Float(injected), (1...1.9).contains(height),
               let pose = CommunityEntryPose(position: [0, height, 0], forward: [0, 0, -1]) {
                apply(pose)
                return
            }
            #endif
            apply(fallbackPose)
            #else
            if tracking == nil && WorldTrackingProvider.isSupported {
                let session = ARKitSession()
                let provider = WorldTrackingProvider()
                self.session = session
                do {
                    try await session.run([provider])
                    guard !Task.isCancelled else { return }
                    tracking = provider
                } catch {
                    guard !Task.isCancelled else { return }
                    session.stop()
                    self.session = nil
                }
            }
            if tracking != nil {
                // Keep the scene hidden while waiting for tracking on first entry.
                let deadline = CACurrentMediaTime() + 1.25
                while !Task.isCancelled {
                    if let sample = deviceSample(),
                       let pose = CommunityEntryPose(position: sample.position, forward: sample.forward) {
                        apply(pose)
                        return
                    }
                    if CACurrentMediaTime() >= deadline { break }
                    try? await Task.sleep(for: .milliseconds(16))
                }
            }
            guard !Task.isCancelled else { return }
            // A late pose never moves an already visible scene. Recenter can retry.
            if entryPose == nil { apply(fallbackPose) }
            #endif
        }
    }

    private func deviceSample() -> (position: SIMD3<Float>, forward: SIMD3<Float>)? {
        guard let tracking, tracking.state == .running,
              let anchor = tracking.queryDeviceAnchor(atTimestamp: CACurrentMediaTime()),
              anchor.isTracked else { return nil }
        let transform = anchor.originFromAnchorTransform
        let p = transform.columns.3
        let z = transform.columns.2
        return ([p.x, p.y, p.z], [-z.x, -z.y, -z.z])
    }

    private func apply(_ pose: CommunityEntryPose) {
        root.position = pose.position
        root.orientation = pose.orientation
        entryPose = pose
        root.isEnabled = true
    }

    func recenter() { beginPlacement() }

    func stop() {
        subscription?.cancel()
        subscription = nil
        root.removeFromParent()
        for child in Array(root.children) { child.removeFromParent() }
        orbs.removeAll()
        for child in Array(documentaryRoot.children) { child.removeFromParent() }
        documentary = nil
        documentaryRest = .zero
        documentaryRoot.position = .zero
        buoyancyTime = 0
        lastTuning = nil
        selectedID = nil
        profileEntity = nil
        profileSize = nil
        profileViewpoint = nil
        placementTask?.cancel()
        placementTask = nil
        session?.stop()
        session = nil
        tracking = nil
        entryPose = nil
        time = 0
    }

    private func glass(_ opacity: Double) -> PhysicallyBasedMaterial {
        WaterSphereMaterial.make(tint: UIColor(white: 0.87, alpha: 1),
                                 opacity: Float(opacity), emissiveIntensity: 0.015)
    }

    func refresh(_ attachments: RealityViewAttachments, tuning: CommunityTuning, role: Role?,
                 selected: String?, reduceMotion: Bool) {
        guard let documentary else { return }
        let layout = tuning.layout
        let geometryChanged = lastTuning?.bubbleScale != tuning.bubbleScale ||
            lastTuning?.fieldOfViewDegrees != tuning.fieldOfViewDegrees ||
            lastTuning?.viewingDistance != tuning.viewingDistance
        let relayout = geometryChanged || lastRole != role
        if relayout {
            let matching = role.map { value in Set(communityMembers.filter { $0.matches(value) }.map(\.id)) }
            targets = layout.positions(ids: communityMembers.map(\.id), matching: matching,
                                       portraitIDs: Set(communityMembers.filter { $0.headshot != nil }.map(\.id)),
                                       featuredID: "credit-joseph-simpson")
        }
        let newGlass = lastTuning?.glassOpacity != tuning.glassOpacity ? glass(tuning.glassOpacity) : nil
        self.reduceMotion = reduceMotion
        for person in communityMembers {
            guard let orb = orbs[person.id], let target = targets[person.id] else { continue }
            let radius = layout.memberRadius * (selected == person.id ? 1.24 : 1)
            orb.shell.scale = .init(repeating: radius)
            if let newGlass { orb.shell.model?.materials = [newGlass] }
            orb.root.components.set(OpacityComponent(opacity: person.matches(role) ? 1 : 0.22))
            if let face = attach(person.id, from: attachments, to: orb.root) {
                // The sphere mesh and the billboard share an unrotated origin.
                // Measure attachment-local units before scaling, without the USDA anchor's 1.7x.
                fit(face, width: 2 * radius, fallback: 100 / 1360)
            }
            if geometryChanged || orb.destination == nil || reduceMotion {
                orb.base = target
                orb.root.position = target
                orb.route = nil
            } else if orb.destination != target {
                orb.base = orb.root.position
                orb.route = layout.route(from: orb.base, to: target)
                orb.matchesDestinationRole = role.map { person.matches($0) }
                orb.elapsed = 0
            }
            orb.destination = target
        }
        documentaryRest = layout.documentaryPosition
        if reduceMotion { buoyancyTime = 0 }
        documentaryRoot.position = documentaryRest + DocumentaryBuoyancy.offset(at: buoyancyTime)
        documentary.scale = .init(repeating: layout.documentaryRadius)
        if let title = attach("documentary", from: attachments, to: documentaryRoot) {
            title.position = [0, 0, layout.documentaryRadius * 0.15]
            fit(title, width: layout.documentaryRadius * 1.58, fallback: 350 / 1360)
        }
        if let filters = attach("filters", from: attachments, to: root) {
            filters.position = layout.filterPosition
            // Keep the collapsed restore button at its native size.
            let bounds = filters.visualBounds(relativeTo: filters).extents
            filters.scale = .init(repeating: min(1, 2 * layout.filterHalfSize.x / max(bounds.x, 0.001),
                                                   2 * layout.filterHalfSize.y / max(bounds.y, 0.001)))
        }
        if selectedID != selected, let selected, let orb = orbs[selected] {
            // Freeze the displayed position while its card is open, including when
            // the bubble was selected partway along a filter transition.
            orb.base = orb.root.position
            if let destination = orb.destination, orb.route != nil {
                orb.route = layout.route(from: orb.base, to: destination)
                orb.elapsed = 0
            }
        }
        let attachment = attach("profile", from: attachments, to: root, billboard: false)
        if selectedID != selected || profileEntity !== attachment || geometryChanged {
            profileSize = nil
            profileViewpoint = nil
            attachment?.isEnabled = false
        }
        profileEntity = attachment
        selectedID = selected
        lastTuning = tuning
        placeProfile()
        lastRole = role
    }

    private func attach<ID: Hashable>(_ id: ID, from attachments: RealityViewAttachments,
                                       to parent: Entity, billboard: Bool = true) -> ViewAttachmentEntity? {
        guard let entity = attachments.entity(for: id) else { return nil }
        if entity.parent !== parent {
            parent.addChild(entity)
            if billboard { entity.components.set(BillboardComponent()) }
        }
        return entity
    }

    private func fit(_ entity: Entity, width: Float, fallback: Float) {
        let extent = entity.visualBounds(relativeTo: entity).extents.x
        entity.scale = .init(repeating: width / (extent > 0 ? extent : fallback))
    }

    private func placeProfile() {
        guard let profile = profileEntity, let selectedID, let orb = orbs[selectedID],
              let layout = lastTuning?.layout, let entryPose else { return }
        let extent = profile.visualBounds(relativeTo: profile, excludeInactive: false).extents
        let size = SIMD2(extent.x, extent.y)
        guard size.x > 0.01, size.y > 0.01,
              profileSize.map({ simd_distance($0, size) > 0.004 }) ?? true else { return }
        if profileViewpoint == nil {
            let inverse = entryPose.orientation.inverse
            if let sample = deviceSample() {
                profileViewpoint = (inverse.act(sample.position - entryPose.position), inverse.act(sample.forward))
            } else {
                profileViewpoint = (.zero, [0, 0, -1])
            }
        }
        guard let viewpoint = profileViewpoint,
              let placement = layout.profilePlacement(for: orb.root.position, halfSize: size / 2,
                  eye: viewpoint.eye, forward: viewpoint.forward,
                  neighbors: orbs.filter { $0.key != selectedID }.values.map { $0.root.position }) else { return }
        profile.position = placement.center
        profile.orientation = placement.orientation
        profile.isEnabled = true
        profileSize = size
    }

    private func tick(_ dt: Float) {
        placeProfile()
        guard !reduceMotion else { return }
        time += dt
        if entryPose != nil {
            buoyancyTime += Double(dt)
            documentaryRoot.position = documentaryRest + DocumentaryBuoyancy.offset(at: buoyancyTime)
        }
        for (id, orb) in orbs where id != selectedID {
            if let route = orb.route {
                orb.elapsed += dt
                let fraction = DiscoveryRoute.progress(at: orb.elapsed, index: orb.index,
                                                       matches: orb.matchesDestinationRole)
                orb.base = route.position(at: fraction)
                if fraction >= 1 { orb.route = nil }
            }
            let phase = time * 0.65 + orb.phase
            orb.root.position = orb.base + SIMD3(cos(phase * 0.78) * 0.0015, sin(phase) * 0.0025, 0)
        }
    }
}

fileprivate struct DocumentaryInvitation: View {
    @State private var preview = false
    @State private var player: AVPlayer?

    // Supply the approved film as a target resource at this URL when available.
    private var documentaryURL: URL? {
        Bundle.main.url(forResource: "SharedVisionsDocumentary", withExtension: "mp4")
    }

    var body: some View {
        VStack(spacing: 15) {
            Text("Experience the Shared Visions Documentary")
                .font(SharedVisionsFont.semiBold(.extraLargeTitle))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 3)
                .fixedSize(horizontal: false, vertical: true)
            if preview {
                Text("Playback prototype · Film coming soon")
                    .font(SharedVisionsFont.medium(.body))
                Button("Done") { preview = false }
            } else {
                Button {
                    if let url = documentaryURL {
                        player = AVPlayer(url: url)
                    } else {
                        preview = true
                    }
                } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(SharedVisionsFont.semiBold(.title3))
                        .padding(.horizontal, 10)
                }
                .tint(SharedVisionsBrand.sand)
                .accessibilityLabel("Play Shared Visions Documentary")
            }
        }
        .frame(width: 350, height: 244)
        .background {
            RadialGradient(colors: [.black.opacity(0.85), .black.opacity(0.65), .clear],
                           center: .center, startRadius: 55, endRadius: 122)
                .allowsHitTesting(false)
        }
        .foregroundStyle(.white)
        .fullScreenCover(isPresented: Binding(get: { player != nil }, set: { visible in
            if !visible { player?.pause(); player = nil }
        })) {
            if let player {
                VideoPlayer(player: player)
                    .onAppear { player.play() }
                    .overlay(alignment: .topTrailing) {
                        Button("Close") { player.pause(); self.player = nil }.padding()
                    }
            }
        }
        .onDisappear { player?.pause() }
    }
}

fileprivate struct CommunityFilters<Tuning: View>: View {
    let role: Role?
    let tuning: Tuning
    let exit: () -> Void
    let choose: (Role?) -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Learn about the Shared Visions community members")
                    .font(SharedVisionsFont.semiBold(.title2))
                Spacer()
                tuning
                Button("Return to directory", systemImage: "rectangle.portrait.and.arrow.right", action: exit)
                    .labelStyle(.iconOnly)
                Button(action: close) { Image(systemName: "xmark") }
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Close community filters")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], alignment: .leading, spacing: 8) {
                chip("All", value: nil)
                ForEach(Role.allCases) { role in chip(role.rawValue, value: role) }
            }
        }
        .padding(22)
        .frame(width: 610)
        .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: 30))
    }

    private func chip(_ title: String, value: Role?) -> some View {
        Button { choose(value) } label: {
            Text(title).font(SharedVisionsFont.medium(.body)).fixedSize().frame(maxWidth: .infinity)
        }
        .tint(role == value ? SharedVisionsBrand.blue : .clear)
        .accessibilityAddTraits(role == value ? .isSelected : [])
    }
}

fileprivate struct CommunitySliders: View {
    @Binding var tuning: CommunityTuning
    let recenter: () -> Void

    var body: some View {
        VStack {
            slider("Viewing Distance", $tuning.viewingDistance, 1.3...2.2, " m")
            slider("Community bubble size", $tuning.bubbleScale, 1...1.55, "×")
            slider("Glass opacity", $tuning.glassOpacity, 0.06...0.4, "")
            slider("Field of view", $tuning.fieldOfViewDegrees, 120...180, "°")
            Button("Recenter", systemImage: "scope", action: recenter)
        }
        .frame(width: 320)
        .padding(20)
        .glassBackgroundEffect()
    }

    private func slider(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        _ unit: String) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(name)
                Spacer()
                Text("\(value.wrappedValue, format: .number.precision(.fractionLength(unit == "°" ? 0 : 2)))\(unit)")
            }
            .font(SharedVisionsFont.medium(.callout))
            Slider(value: value, in: range).accessibilityLabel(name)
        }
    }
}
fileprivate enum Role: String, Decodable, CaseIterable, Identifiable {
    case developer = "Developer"
    case designer = "Designer"
    case artist = "Artist"
    case videographer = "Videographer"
    case producer = "Producer"

    var id: String { rawValue }
}
fileprivate enum AppTag: String, Decodable, CaseIterable, Identifiable {
    case design
    case code
    case video
    case photo
    case audio
    case model
    case music
    case education
    case fitness
    case retail
    case gaming
    case productivity

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .design: "pencil.and.ruler"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .video: "video"
        case .photo: "camera"
        case .audio: "waveform"
        case .model: "cube"
        case .music: "music.note"
        case .education: "graduationcap"
        case .fitness: "figure.run"
        case .retail: "bag"
        case .gaming: "gamecontroller"
        case .productivity: "checklist"
        }
    }

    var label: String {
        switch self {
        case .design: "Design tools"
        case .code: "Development"
        case .video: "Video editing"
        case .photo: "Photography"
        case .audio: "Audio production"
        case .model: "3D modeling"
        case .music: "Music"
        case .education: "Education"
        case .fitness: "Fitness"
        case .retail: "Retail"
        case .gaming: "Gaming"
        case .productivity: "Productivity"
        }
    }

    /// Brand accents, cycled. Twelve categories over a seven-colour palette
    /// means some tints repeat — the ordering keeps repeats away from each
    /// other, and the icon carries the distinction where colour cannot.
    var tint: Color {
        switch self {
        case .design: SharedVisionsBrand.orchid
        case .code: SharedVisionsBrand.blue
        case .video: SharedVisionsBrand.rose
        case .photo: SharedVisionsBrand.aqua
        case .audio: SharedVisionsBrand.sand
        case .model: SharedVisionsBrand.spring
        case .music: SharedVisionsBrand.periwinkle
        case .education: SharedVisionsBrand.aqua
        case .fitness: SharedVisionsBrand.spring
        case .retail: SharedVisionsBrand.sand
        case .gaming: SharedVisionsBrand.orchid
        case .productivity: SharedVisionsBrand.blue
        }
    }
}

fileprivate enum DestinationKind: String, Decodable {
    case link, appStore, testFlight, productWebsite, appCollection

    var label: String? {
        switch self {
        case .link: nil
        case .appStore: "App Store"
        case .testFlight: "TestFlight beta"
        case .productWebsite: "Product website"
        case .appCollection: "App collection"
        }
    }
}

fileprivate struct ProfileDestination: Identifiable, Decodable {
    let title: String
    let url: URL
    let notes: String?
    let kind: DestinationKind
    var id: URL { url }

    var kindCaption: String? {
        guard let label = kind.label, !title.localizedCaseInsensitiveContains(label) else { return nil }
        return label
    }
}

fileprivate enum PortraitMode: String, Decodable {
    case lift, original, placeholder
}

/// Fractional coordinates in the orientation-normalized source photo, measured from top left.
fileprivate struct PortraitCrop: Decodable {
    let x, y, width, height: CGFloat

    func apply(to image: CGImage) -> CGImage? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let rect = CGRect(x: x * w, y: y * h, width: width * w, height: height * h)
        return image.cropping(to: rect.integral.intersection(CGRect(x: 0, y: 0, width: w, height: h)))
    }
}

/// The bundled export retains the source credit values alongside presentation overrides.
fileprivate struct ContributorCredit: Decodable {
    let id: String
    let name: String
    let title: String?
    let company: String?
    let bio: String?
    let roles: Set<Role>
    let interests: [AppTag]
    let portrait: String?
    let portraitMode: PortraitMode
    let portraitCrop: PortraitCrop?
    let links: [ProfileDestination]
    let apps: [ProfileDestination]
}

fileprivate struct Person: Identifiable {
    let id: String
    let name: String
    let title: String?
    let roles: Set<Role>
    let headshot: String?
    let accentColor: Color
    let interests: [AppTag]
    var company: String?
    var bio: String?
    var links: [ProfileDestination] = []
    var apps: [ProfileDestination] = []
    var portraitMode: PortraitMode = .lift
    var portraitCrop: PortraitCrop?
    var isContributor = false

    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }

    func matches(_ role: Role?) -> Bool { role.map(roles.contains) ?? true }
}

fileprivate let fictionalMembers: [Person] = {
    func member(_ id: Int, _ name: String, _ title: String, _ role: Role, _ asset: String?) -> Person {
        let topics: [AppTag]
        switch role {
        case .developer: topics = [.code, .education, .gaming]
        case .designer: topics = [.design, .model, .productivity]
        case .artist: topics = [.model, .design, .music]
        case .videographer: topics = [.video, .photo, .audio]
        case .producer: topics = [.audio, .video, .education]
        }
        let colors = SharedVisionsBrand.personAccents
        return Person(id: "prototype-\(id)", name: name, title: title, roles: [role], headshot: asset,
                      accentColor: colors[id % colors.count], interests: Array(topics.prefix(1 + id % 3)))
    }

    // Keep the original catalogue's identity and title. Use initials for the two
    // youthful persona renders whose adult status has not been confirmed.
    var result = personaRoster.prefix(20).enumerated().map { index, entry in
        member(index, entry.name, entry.title, Role(rawValue: entry.role) ?? .artist,
               ["Persona14", "Persona18"].contains(entry.asset) ? nil : entry.asset)
    }

    // Fictional workshop participants. Only the twelve audited adult stock
    // images are used, once each. Other profiles use a unique monogram.
    let samples: [(String, String, Role, String)] = [
        ("Ellis Vale", "Creative Coder", .developer, "I build small spatial sketches that respond to movement."),
        ("Wren Hale", "Interaction Designer", .designer, "I sketch ways for people to navigate a room with sound."),
        ("Robin Chen", "Material Artist", .artist, "I collect textures from everyday objects and turn them into digital materials."),
        ("Pia Moss", "Camera Operator", .videographer, "I explore how camera height changes the feeling of an immersive scene."),
        ("Mara Reed", "Field Producer", .producer, "I help crews plan around changing light and weather."),
        ("Rory Park", "Graphics Engineer", .developer, "I study how light moves through translucent objects."),
        ("Remy Ames", "Accessibility Designer", .designer, "I prototype controls that can be used while seated."),
        ("Lou Ward", "Sound Artist", .artist, "I make sound pieces from recordings of working spaces."),
        ("Sol Rowan", "Documentary Editor", .videographer, "I like the pause between a question and its answer."),
        ("Cleo Hart", "Creative Producer", .producer, "I bring illustrators and filmmakers together for short collaborations."),
        ("Ira Bell", "Audio Developer", .developer, "I experiment with locating a voice in a crowded virtual room."),
        ("Kit Finch", "Motion Designer", .designer, "I use timing to help people find their way between views."),
        ("Ari Gale", "Illustrator", .artist, "I translate brush drawings into scenes with depth."),
        ("Nell Frost", "Spatial Cinematographer", .videographer, "I scout quiet locations for long, uninterrupted takes."),
        ("Jules Pike", "Exhibition Producer", .producer, "I plan installations people can encounter at their own pace."),
        ("Sage Hill", "Tools Engineer", .developer, "I make tools that let artists try an idea while it is still fresh."),
        ("Ivy Brooks", "Experience Designer", .designer, "I prototype shared experiences for people meeting for the first time."),
        ("Ash Lane", "Environment Artist", .artist, "I build small interiors around objects that tell a story."),
        ("Tess Snow", "Film Editor", .videographer, "I explore how to guide attention through a scene without a cut."),
        ("Noor West", "Community Producer", .producer, "I host informal exchanges between storytellers and technologists."),
        ("Oren Lake", "Realtime Developer", .developer, "I build responsive instruments for live performance."),
        ("Lena Birch", "Type Designer", .designer, "I test how letterforms hold up against different backgrounds."),
        ("Pax North", "Digital Sculptor", .artist, "I start with clay maquettes before shaping a digital piece."),
        ("Ida Stone", "Immersive Director", .videographer, "I experiment with staging conversations around a stationary camera."),
        ("Zev Brook", "Series Producer", .producer, "I help collaborators shape short episodes into a series."),
        ("Faye Green", "Interaction Engineer", .developer, "I build prototypes for trying gestures in context."),
        ("Uma Day", "Design Researcher", .designer, "I watch how people discover the controls in an unfamiliar space."),
        ("Ben Fern", "Animation Artist", .artist, "I animate tiny gestures that give quiet scenes a sense of life."),
        ("Ada Wynn", "Lighting Cameraperson", .videographer, "I work with reflected light to shape portraits.")
    ]
    for (index, sample) in samples.enumerated() {
        let (name, title, role, bio) = sample
        let asset = index < adultHeadshotNumbers.count ? adultHeadshotName(for: index) : nil
        var person = member(21 + index, name, title, role, asset)
        person.bio = bio
        result.append(person)
    }
    // Alternate the catalogue personas with the existing workshop profiles.
    let personas = Array(result.prefix(20))
    let workshop = Array(result.dropFirst(20))
    return workshop.indices.flatMap { index in
        index < personas.count ? [personas[index], workshop[index]] : [workshop[index]]
    }
}()

fileprivate let communityMembers: [Person] = {
    let credits: [ContributorCredit]
    do {
        #if CONCEPT012E_VERIFY
        let url = URL(fileURLWithPath: "SharedVisionsConcepts01/App/Generated/Concept012dContributors.json")
        #else
        guard let url = Bundle.main.url(forResource: "Concept012dContributors", withExtension: "json") else {
            preconditionFailure("Missing bundled Concept012dContributors.json")
        }
        #endif
        credits = try JSONDecoder().decode([ContributorCredit].self, from: Data(contentsOf: url))
    } catch {
        preconditionFailure("Invalid Concept012d contributor export: \(error)")
    }
    let capacity = 50
    precondition(credits.count <= capacity && credits.count + fictionalMembers.count >= capacity)
    let colors = SharedVisionsBrand.personAccents
    let contributors = credits.enumerated().map { index, credit in
        Person(id: "credit-\(credit.id)", name: credit.name, title: credit.title,
               roles: credit.roles, headshot: credit.portrait, accentColor: colors[index % colors.count],
               interests: credit.interests, company: credit.company, bio: credit.bio,
               links: credit.links, apps: credit.apps, portraitMode: credit.portraitMode,
               portraitCrop: credit.portraitCrop, isContributor: true)
    }

    // Interleave both populations before assigning dome seats; IDs never depend on the seat.
    var real = contributors.makeIterator()
    var fictional = fictionalMembers.makeIterator()
    return (0..<capacity).map { index in
        let before = index * contributors.count / capacity
        let after = (index + 1) * contributors.count / capacity
        return after > before ? real.next()! : fictional.next()!
    }
}()

@MainActor
@Observable
fileprivate final class PersonaPortraitStore {
    static let shared = PersonaPortraitStore()
    private var portraits: [String: UIImage] = [:]
    private var unavailable: Set<String> = []
    private var croppedOriginals: [String: UIImage] = [:]

    func portrait(for person: Person) -> UIImage? {
        person.headshot.flatMap { portraits[$0] ?? croppedOriginals[$0] }
    }

    /// Called from the immersive view's cancellable task. One Vision request
    /// at a time bounds peak memory as the gallery opens.
    func loadIfNeeded(for people: [Person]) async {
        // Frame reviewed originals first so that even a failed lift keeps the intended crop.
        for person in people where person.portraitCrop != nil {
            guard let asset = person.headshot, croppedOriginals[asset] == nil,
                  let source = UIImage(named: asset)?.cgImage,
                  let cropped = person.portraitCrop?.apply(to: source) else { continue }
            croppedOriginals[asset] = UIImage(cgImage: cropped)
        }
        for person in people where person.portraitMode == .lift {
            guard !Task.isCancelled else { return }
            guard let asset = person.headshot, portraits[asset] == nil,
                  !unavailable.contains(asset) else { continue }
            guard let cgImage = (croppedOriginals[asset] ?? UIImage(named: asset))?.cgImage else {
                unavailable.insert(asset)
                continue
            }
            let portrait = await Self.liftSubject(from: cgImage)
            guard !Task.isCancelled else { return }
            if let portrait {
                portraits[asset] = portrait
            } else {
                unavailable.insert(asset)
            }
        }
    }

    private nonisolated static let context = CIContext()

    private nonisolated static func liftSubject(from image: CGImage) async -> UIImage? {
        let handler = ImageRequestHandler(image)
        guard let observation = try? await handler.perform(GenerateForegroundInstanceMaskRequest()),
              !Task.isCancelled, !observation.allInstances.isEmpty,
              let masked = try? observation.generateMaskedImage(for: observation.allInstances,
                  imageFrom: handler, croppedToInstancesExtent: true) else { return nil }
        let ci = CIImage(cvPixelBuffer: masked)
        return context.createCGImage(ci, from: ci.extent).map { UIImage(cgImage: $0) }
    }
}

fileprivate struct PersonAttachment: View {
    let person: Person
    let portrait: UIImage?
    let isSelected: Bool
    let matchesFilter: Bool
    let onSelect: () -> Void

    @Namespace private var hoverNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let group = HoverEffectGroup(hoverNamespace)
        Button(action: onSelect) {
            ZStack {
                ZStack {
                    Circle().fill(.black.opacity(0.48))
                    if isSelected {
                        Circle().fill(person.accentColor.opacity(0.58)).blur(radius: 5)
                    }
                    face
                        .frame(width: 76, height: 76)
                        .clipShape(Circle())
                    if isSelected {
                        Circle().strokeBorder(person.accentColor, lineWidth: 3)
                            .shadow(color: person.accentColor.opacity(0.7), radius: 3)
                    }
                }
                .frame(width: 80, height: 80)
                .hoverEffect(in: group) { effect, active, _ in
                    effect.animation(.easeInOut(duration: 0.18)) {
                        $0.scaleEffect(active && !reduceMotion ? 1.02 : 1)
                    }
                }

                ZStack {
                    ForEach(Array(person.interests.enumerated()), id: \.element.id) { index, interest in
                        let angle = (Double(index) - Double(person.interests.count - 1) / 2) * .pi / 6
                        Image(systemName: interest.symbol)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.black.opacity(0.84))
                            .frame(width: 17, height: 17)
                            .background(interest.tint, in: Circle())
                            .overlay { Circle().strokeBorder(.white.opacity(0.42), lineWidth: 0.7) }
                            .offset(x: sin(angle) * 41, y: cos(angle) * 41)
                    }
                }
                .frame(width: 100, height: 100)
                .hoverEffect(in: group) { effect, active, _ in
                    effect.animation(.easeInOut(duration: 0.20)) {
                        $0.opacity(active ? 1 : 0).scaleEffect(active || reduceMotion ? 1 : 0.96)
                    }
                }
            }
            .frame(width: 100, height: 100)
            .contentShape(.interaction, Circle())
            .contentShape(.hoverEffect, Circle())
            .hoverEffectGroup(group)
        }
        .buttonStyle(.plain)
        .grayscale(matchesFilter ? 0 : 1)
        .allowsHitTesting(matchesFilter)
        .accessibilityHidden(!matchesFilter)
        .accessibilityLabel([person.name, person.title].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier("community.member.\(person.id)")
        .accessibilityValue(person.interests.map(\.label).joined(separator: ", "))
        .accessibilityHint("Opens member profile")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var face: some View {
        if let portrait {
            Image(uiImage: portrait).resizable().scaledToFit()
        } else if let asset = person.headshot {
            Image(asset).resizable().scaledToFill()
        } else {
            Circle().fill(person.accentColor.gradient.opacity(0.50))
                .overlay {
                    Text(person.initials)
                        .font(SharedVisionsFont.semiBold(.largeTitle))
                        .foregroundStyle(.white)
                }
        }
    }
}

fileprivate struct PersonSelectionOverlay: View {
    let person: Person
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(person.name).font(SharedVisionsFont.semiBold(.largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    if let title = person.title {
                        Text(verbatim: title).font(SharedVisionsFont.medium(.title3))
                            .foregroundStyle(person.accentColor)
                            .shadow(color: .black.opacity(0.55), radius: 1.5, y: 1)
                            .accessibilityLabel("Role, \(title)")
                    }
                }
                Spacer(minLength: 12)
                Button("Close profile", systemImage: "xmark", action: onClose)
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
            }
            Divider()
            ViewThatFits(in: .vertical) {
                details.fixedSize(horizontal: false, vertical: true)
                ScrollableProfileDetails { details }
                    .frame(maxHeight: .infinity)
            }
        }
        .padding(28)
        .frame(width: 580)
        .frame(maxHeight: 600)
        .fixedSize(horizontal: false, vertical: true)
        .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: 30))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 19) {
            if let company = person.company { field("Company", company) }
            if let bio = person.bio { field("Bio", bio) }
            destinations("Links", person.links)
            destinations("Apps", person.apps)
            if !person.isContributor {
                Text("Fictional prototype member")
                    .font(SharedVisionsFont.light(.callout))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field(_ heading: String, _ content: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(heading).font(SharedVisionsFont.medium(.callout)).foregroundStyle(.secondary)
            Text(content).font(SharedVisionsFont.medium(.title3)).lineSpacing(5)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func destinations(_ heading: String, _ records: [ProfileDestination]) -> some View {
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(heading).font(SharedVisionsFont.medium(.callout)).foregroundStyle(.secondary)
                ForEach(records) { record in
                    Link(destination: record.url) {
                        VStack(alignment: .leading, spacing: 5) {
                            Label(record.title, systemImage: "arrow.up.right")
                                .font(SharedVisionsFont.medium(.body))
                                .foregroundStyle(.white)
                            if let kind = record.kindCaption {
                                Text(kind).font(SharedVisionsFont.medium(.callout)).foregroundStyle(.secondary)
                            }
                            if let notes = record.notes {
                                Text(verbatim: notes).font(SharedVisionsFont.light(.callout))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    }
                    .accessibilityLabel([record.title, record.kindCaption, record.notes].compactMap { $0 }.joined(separator: ", "))
                    .accessibilityHint("Opens external link")
                }
            }
        }
    }
}

/// A long credit has one native scroll view for touch, accessibility scrolling,
/// and the gaze-and-pinch paging buttons. Short credits use their intrinsic height.
fileprivate struct ScrollableProfileDetails<Content: View>: UIViewControllerRepresentable {
    @ViewBuilder let content: Content
    @Environment(\.openURL) private var openURL

    func makeUIViewController(context: Context) -> ProfileScrollController {
        let body = AnyView(content.environment(\.openURL, openURL))
        return ProfileScrollController(body: body)
    }

    func updateUIViewController(_ controller: ProfileScrollController, context: Context) {
        // PersonSelectionOverlay is keyed by member ID. Its local credit data is immutable.
    }
}

@MainActor
fileprivate final class ProfilePageButton: UIButton {
    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        sendActions(for: .primaryActionTriggered)
        return true
    }
}

@MainActor
fileprivate final class ProfileScrollController: UIViewController, UIScrollViewDelegate {
    private let scroll = UIScrollView()
    private let bodyController: UIHostingController<AnyView>
    private let previousPage = ProfilePageButton(type: .system)
    private let nextPage = ProfilePageButton(type: .system)

    init(body: AnyView) {
        bodyController = UIHostingController(rootView: body)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        scroll.delegate = self
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.accessibilityIdentifier = "community.profile.details"
        scroll.alwaysBounceVertical = true
        let buttons = UIStackView(arrangedSubviews: [previousPage, nextPage])
        buttons.spacing = 8
        for (button, forward) in [(previousPage, false), (nextPage, true)] {
            var configuration = UIButton.Configuration.bordered()
            configuration.cornerStyle = .capsule
            configuration.image = UIImage(systemName: forward ? "chevron.down" : "chevron.up")
            button.configuration = configuration
            button.accessibilityLabel = forward ? "Scroll profile down" : "Scroll profile up"
            button.addAction(UIAction { [weak self] _ in self?.page(forward: forward) }, for: .primaryActionTriggered)
            button.widthAnchor.constraint(equalToConstant: 64).isActive = true
        }
        view.addSubview(scroll)
        view.addSubview(buttons)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        buttons.translatesAutoresizingMaskIntoConstraints = false

        addChild(bodyController)
        let body = bodyController.view!
        body.backgroundColor = .clear
        bodyController.sizingOptions = .intrinsicContentSize
        body.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(body)
        bodyController.didMove(toParent: self)
        let guide = scroll.contentLayoutGuide
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: buttons.topAnchor, constant: -6),
            buttons.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            buttons.heightAnchor.constraint(equalToConstant: 54),
            body.topAnchor.constraint(equalTo: guide.topAnchor),
            body.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            body.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // A constrained fitting width is essential for multiline biographies.
        let width = scroll.bounds.width
        guard width > 0 else { return }
        let size = bodyController.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        bodyController.preferredContentSize = CGSize(width: width, height: size.height)
        if heightConstraint == nil {
            heightConstraint = bodyController.view.heightAnchor.constraint(equalToConstant: size.height)
            heightConstraint?.isActive = true
        } else if heightConstraint?.constant != size.height {
            heightConstraint?.constant = size.height
        }
        updateButtons()
    }

    private var heightConstraint: NSLayoutConstraint?
    private var end: CGFloat { max(0, scroll.contentSize.height - scroll.bounds.height) }

    private func page(forward: Bool) {
        let step = max(44, scroll.bounds.height - 32)
        let y = min(end, max(0, scroll.contentOffset.y + (forward ? step : -step)))
        scroll.setContentOffset(CGPoint(x: 0, y: y), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateButtons() }

    private func updateButtons() {
        previousPage.isEnabled = scroll.contentOffset.y > 1
        nextPage.isEnabled = scroll.contentOffset.y < end - 1
    }
}

// MARK: - Discovery layout (also exercised by Tools/verify_concept012d.sh)

/// Device position approximates the viewer's eye position. The horizontal
/// projection of the headset's forward axis supplies heading without tilt.
fileprivate struct CommunityEntryPose {
    let position: SIMD3<Float>
    let orientation: simd_quatf

    init?(position: SIMD3<Float>, forward: SIMD3<Float>) {
        guard hypot(forward.x, forward.z) > 0.01 else { return nil }
        self.position = position
        orientation = simd_quatf(angle: atan2(-forward.x, -forward.z), axis: [0, 1, 0])
    }
}

fileprivate enum DocumentaryBuoyancy {
    // The spline stays inside a cube of ±2.5 mm per axis. The transient
    // current adds at most 1.1 mm radially, for a total bound below 5.5 mm.
    static let maximumDisplacement: Float = 0.0055

    static func offset(at time: Double) -> SIMD3<Float> {
        let cadence = time / 12
        let knot = Int64(cadence)
        let t = Float(cadence - Double(knot))
        let t2 = t * t
        let t3 = t2 * t
        let u = 1 - t

        // A uniform cubic B-spline over deterministic noise has continuous
        // velocity and acceleration, including at each change of direction.
        let drift = (
            sample(knot - 1) * (u * u * u)
            + sample(knot) * (4 - 6 * t2 + 3 * t3)
            + sample(knot + 1) * (1 + 3 * t + 3 * t2 - 3 * t3)
            + sample(knot + 2) * t3
        ) * (0.0025 / 6)

        let window = Int64(time / 41)
        let current = sample(window &+ 10_237)
        let start = 14 + Double(current.x) * 4
        let duration = 18 + Double(current.y) * 2
        let phase = simd_clamp(Float((time - Double(window) * 41 - start) / duration), 0, 1)
        let swell = 4 * phase * (1 - phase)
        let gust = (current * (0.0011 / sqrt(3))) * (swell * swell * swell)

        let entry = min(Float(time / 7), 1)
        let easeIn = entry * entry * entry * (10 + entry * (-15 + entry * 6))
        return (drift + gust) * easeIn
    }

    private static func sample(_ index: Int64) -> SIMD3<Float> {
        var bits = UInt64(bitPattern: index) &+ 0x9E37_79B9_7F4A_7C15
        bits = (bits ^ (bits >> 30)) &* 0xBF58_476D_1CE4_E5B9
        bits = (bits ^ (bits >> 27)) &* 0x94D0_49BB_1331_11EB
        bits ^= bits >> 31
        return SIMD3(Float(bits & 0xFFFF), Float((bits >> 16) & 0xFFFF), Float((bits >> 32) & 0xFFFF))
            * (2 / 65535) - SIMD3(repeating: 1)
    }
}

/// Metres in the entry-root coordinate system. The unfolded surface uses
/// horizontal arc length and eye-relative height, including during transitions.
fileprivate struct DiscoveryLayout {
    let depth: Float
    let memberRadius: Float
    let documentaryRadius: Float
    private let halfAngle: Float

    init(bubbleScale: Double, fieldOfViewDegrees: Double, viewingDistance: Double) {
        depth = Float(viewingDistance)
        memberRadius = 0.05 * Float(bubbleScale)
        documentaryRadius = memberRadius * 4
        halfAngle = Float(fieldOfViewDegrees) * .pi / 360
    }

    var documentaryPosition: SIMD3<Float> { world(.zero) }
    var documentaryClearanceRadius: Float { documentaryRadius + DocumentaryBuoyancy.maximumDisplacement }
    var filterPosition: SIMD3<Float> { world(filterCenter) }
    var pitch: Float { memberRadius * 2.65 + 0.062 }
    var rowStep: Float { pitch * sqrt(3) / 2 }
    let filterHalfSize: SIMD2<Float> = [0.28, 0.093]

    private var filterCenter: SIMD2<Float> { [0, -(documentaryRadius + 0.175)] }
    private var clearance: Float { memberRadius * 1.24 + 0.061 }
    private let seamAngle: Float = 0.40
    private var seam: Float { depth * tan(seamAngle) }
    private var curveRadius: Float { depth / cos(seamAngle) }
    private var halfArc: Float { seam + (halfAngle - seamAngle) * curveRadius }

    private struct Bounds {
        let center: SIMD2<Float>
        let half: SIMD2<Float>

        func contains(_ point: SIMD2<Float>) -> Bool {
            let delta = abs(point - center)
            return delta.x < half.x && delta.y < half.y
        }

        /// Slab intersection with an open rectangle. A path along its boundary is valid.
        func blocks(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool {
            var entry: Float = 0
            var exit: Float = 1
            for axis in 0..<2 {
                let lower = center[axis] - half[axis] + 0.0001
                let upper = center[axis] + half[axis] - 0.0001
                let velocity = b[axis] - a[axis]
                if abs(velocity) < 0.000001 {
                    if a[axis] <= lower || a[axis] >= upper { return false }
                } else {
                    let t1 = (lower - a[axis]) / velocity
                    let t2 = (upper - a[axis]) / velocity
                    entry = max(entry, min(t1, t2))
                    exit = min(exit, max(t1, t2))
                    if entry >= exit { return false }
                }
            }
            return entry < exit
        }

        var corners: [SIMD2<Float>] {
            [center + half, center - half, center + [half.x, -half.y], center + [-half.x, half.y]]
        }
    }

    private func obstacles(padding: SIMD2<Float>) -> [Bounds] {
        // Large spheres subtend more vertical angle for a seated viewer than
        // their flat silhouette suggests. Pad the elevated rim at large tunings.
        let verticalMargin = max(0, documentaryRadius - 0.28) * 0.5
        // The existing routing buffer includes the buoyancy envelope. Keep its
        // outer edge fixed so that approved cells remain reachable by the routes.
        let radius = documentaryClearanceRadius
        let remainingPadding = padding - SIMD2(repeating: DocumentaryBuoyancy.maximumDisplacement)
        return [Bounds(center: .zero, half: SIMD2(radius, radius + verticalMargin) + remainingPadding),
         Bounds(center: filterCenter, half: filterHalfSize + padding)]
    }

    func world(_ uv: SIMD2<Float>) -> SIMD3<Float> {
        let x = abs(uv.x)
        // A shared Z plane in front joins the circular periphery at ±23°.
        if x <= seam { return [uv.x, uv.y, -depth] }
        let yaw = seamAngle + (x - seam) / curveRadius
        return [(uv.x < 0 ? -1 : 1) * curveRadius * sin(yaw), uv.y, -curveRadius * cos(yaw)]
    }

    func surface(_ point: SIMD3<Float>) -> SIMD2<Float> {
        let yaw = atan2(abs(point.x), -point.z)
        let x = yaw <= seamAngle ? depth * tan(yaw) : seam + (yaw - seamAngle) * curveRadius
        return [point.x < 0 ? -x : x, point.y]
    }

    /// Fill a single rounded silhouette around the documentary and controls.
    /// Every row has the same pitch, and only whole cells can be reserved.
    private func seats(count: Int) -> [SIMD2<Float>] {
        let limit = halfArc - clearance
        let columns = Int(limit / pitch) + 1
        let exclusions = obstacles(padding: SIMD2(repeating: clearance))
        var cells: [SIMD2<Float>] = []
        let rows = max(6, count / max(1, columns) + 2)
        for row in -rows...rows {
            let offset: Float = row.isMultiple(of: 2) ? 0 : 0.5
            for column in -columns...columns {
                let cell = SIMD2((Float(column) + offset) * pitch, Float(row) * rowStep)
                if abs(cell.x) <= limit && !exclusions.contains(where: { $0.contains(cell) }) {
                    cells.append(cell)
                }
            }
        }
        func silhouette(_ point: SIMD2<Float>) -> Float {
            let y = point.y + 0.08
            return point.x * point.x + 4.1 * y * y
        }
        var ranked = cells.sorted {
            let left = silhouette($0), right = silhouette($1)
            return left == right ? $0.x < $1.x : left < right
        }
        var occupied = [ranked.removeFirst()]
        while occupied.count < count,
              let index = ranked.firstIndex(where: { cell in
                  occupied.contains { simd_distance_squared(cell, $0) < (pitch + 0.001) * (pitch + 0.001) }
              }) {
            occupied.append(ranked.remove(at: index))
        }
        return occupied.sorted {
            $0.y == $1.y ? $0.x < $1.x : $0.y > $1.y
        }
    }

    func positions(ids: [String], matching: Set<String>?, portraitIDs: Set<String> = [],
                   featuredID: String? = nil) -> [String: SIMD3<Float>] {
        guard !ids.isEmpty else { return [:] }
        let pool = seats(count: ids.count)

        // Spread the interleaved roster through the rows before making a few
        // front-facing assignments for approved sample portraits.
        var original: [String: Int] = [:]
        for (index, id) in ids.enumerated() {
            original[id] = index.isMultiple(of: 2) ? index / 2 : pool.count - 1 - index / 2
        }
        // Keep the supplied member and a mix of full-colour photographs within
        // the initial view. Swap occupancy only; geometry and identities stay stable.
        let central = ids.sorted { lhs, rhs in
            func centrality(_ id: String) -> Float {
                let p = pool[original[id]!]
                return p.x * p.x + p.y * p.y * 1.4
            }
            let a = centrality(lhs), b = centrality(rhs)
            return a == b ? lhs < rhs : a < b
        }.prefix(12)
        let frontSeats = central.compactMap { original[$0] }
        let featured = featuredID.flatMap { original[$0] != nil ? $0 : nil }
        let photos = ids.filter { portraitIDs.contains($0) && $0 != featured }
        let priority = [featured].compactMap { $0 } + Array(photos.prefix(9))
        for (person, seat) in zip(priority, frontSeats) {
            if let occupant = ids.first(where: { original[$0] == seat }) {
                original[occupant] = original[person]
                original[person] = seat
            }
        }
        guard let matching, !matching.isEmpty else { return original.mapValues { world(pool[$0]) } }

        // Reserve the seats nearest the filter, then leave every other member
        // in their original seat whenever possible. Greedy nearest assignment
        // keeps most travel on the member's original side of the documentary.
        func gatheringCost(_ point: SIMD2<Float>) -> Float {
            simd_distance_squared(world(point), filterPosition)
        }
        let ranked = pool.indices.sorted { a, b in
            let lhs = gatheringCost(pool[a]), rhs = gatheringCost(pool[b])
            return lhs == rhs ? a < b : lhs < rhs
        }
        let active = ids.filter(matching.contains)
        var front = Array(ranked.prefix(active.count))
        var occupied = Set(front)
        var result: [String: Int] = [:]
        func nearest(to id: String, among indices: [Int]) -> Int {
            let start = pool[original[id]!]
            return indices.min { simd_length_squared(pool[$0] - start) < simd_length_squared(pool[$1] - start) }!
        }
        for id in active {
            let chosen = nearest(to: id, among: front)
            result[id] = chosen
            front.removeAll { $0 == chosen }
        }
        let inactive = ids.filter { !matching.contains($0) }
        for id in inactive where occupied.insert(original[id]!).inserted { result[id] = original[id] }
        var spare = pool.indices.filter { !occupied.contains($0) }
        for id in inactive where result[id] == nil {
            let chosen = nearest(to: id, among: spare)
            result[id] = chosen
            spare.removeAll { $0 == chosen }
        }
        return result.mapValues { world(pool[$0]) }
    }

    func profilePlacement(for member: SIMD3<Float>, halfSize: SIMD2<Float>, eye: SIMD3<Float>,
                          forward: SIMD3<Float>, neighbors: [SIMD3<Float>]) -> ProfilePlacement? {
        let sightline = simd_normalize(member - eye)
        let right = simd_normalize(simd_cross(sightline, [0, 1, 0]))
        let up = simd_cross(right, sightline)
        let base = eye + (member - eye) * 0.91
        let radius = memberRadius * 1.24
        let directions: [[SIMD2<Float>]] = [
            [[1, 0], [-1, 0]],
            [[0, 1], [0, -1]],
            [[1, 1], [-1, 1], [1, -1], [-1, -1]]
        ]

        var leastClipped: (card: ProfilePlacement, overflow: Float, cost: Float)?
        for tier in directions {
            var suitable: [(card: ProfilePlacement, cost: Float)] = []
            for axis in tier {
                let direction = simd_normalize(right * axis.x + up * axis.y)
                // Find the offset that yields a 4 cm gap in the card's actual
                // plane after projecting the enlarged, rendered sphere.
                var lower: Float = 0
                var upper = simd_length(halfSize) + radius + 0.09
                for _ in 0..<12 {
                    let offset = (lower + upper) / 2
                    let card = ProfilePlacement(center: base + direction * offset, halfSize: halfSize, eye: eye)
                    if card.projectedGap(to: member, radius: radius, eye: eye) < 0.04 {
                        lower = offset
                    } else {
                        upper = offset
                    }
                }
                let card = ProfilePlacement(center: base + direction * upper, halfSize: halfSize, eye: eye)
                guard card.projectedGap(to: documentaryPosition, radius: documentaryClearanceRadius, eye: eye) > 0.015,
                      !card.intersectsPanel(at: filterPosition, halfSize: filterHalfSize + [0.015, 0.015], eye: eye)
                else { continue }

                let masking = neighbors.reduce(Float.zero) { cost, neighbor in
                    let gap = card.projectedGap(to: neighbor, radius: memberRadius, eye: eye)
                    return cost + max(0, 0.02 - gap)
                }
                let viewAngle = acos(simd_clamp(simd_dot(simd_normalize(card.center - eye), forward), -1, 1))
                let cost = masking + viewAngle * 0.20
                let overflow = card.viewOverflow(eye: eye, forward: forward)
                if overflow <= 0 {
                    suitable.append((card, cost))
                } else if leastClipped.map({ overflow < $0.overflow || (overflow == $0.overflow && cost < $0.cost) }) ?? true {
                    leastClipped = (card, overflow, cost)
                }
            }
            if let best = suitable.min(by: { $0.cost < $1.cost }) { return best.card }
        }
        return leastClipped?.card
    }

    func route(from start: SIMD3<Float>, to end: SIMD3<Float>) -> DiscoveryRoute {
        let a = surface(start), b = surface(end)
        let reserved = obstacles(padding: SIMD2(repeating: clearance))
        func clear(_ from: SIMD2<Float>, _ to: SIMD2<Float>) -> Bool {
            !reserved.contains { $0.blocks(from, to) }
        }
        if clear(a, b) { return DiscoveryRoute(points: [a, b], layout: self) }

        // Shortest walk around the inflated obstacles' corners. This graph
        // has ten vertices and is solved only on layout changes, never per frame.
        let nodes = [a, b] + reserved.flatMap(\.corners)
        var cost = Array(repeating: Float.infinity, count: nodes.count)
        var parent = Array(repeating: 0, count: nodes.count)
        var remaining = Array(nodes.indices)
        cost[0] = 0
        while let here = remaining.min(by: { cost[$0] < cost[$1] }), here != 1 {
            remaining.removeAll { $0 == here }
            for next in remaining where clear(nodes[here], nodes[next]) {
                let distance = cost[here] + simd_distance(nodes[here], nodes[next])
                if distance < cost[next] {
                    cost[next] = distance
                    parent[next] = here
                }
            }
        }
        var path = [b]
        var node = 1
        while node != 0 {
            node = parent[node]
            path.append(nodes[node])
        }
        return DiscoveryRoute(points: path.reversed(), layout: self)
    }
}

fileprivate struct DiscoveryRoute {
    static let duration: Float = 1.05

    static func progress(at time: Float, index: Int, matches: Bool?) -> Float {
        // Give the gathering group a head start. A stable stagger on the way
        // back to All reduces cross-traffic without changing the destinations.
        let stagger: Float = 0.25
        let priority: Float = matches.map { $0 ? 0 : 1 } ?? Float((index * 17) % 47) / 47
        let t = simd_clamp((time / duration - stagger * priority) / (1 - stagger), 0, 1)
        return t * t * (3 - 2 * t)
    }

    let points: [SIMD2<Float>]
    private let lengths: [Float]
    private let total: Float

    private let layout: DiscoveryLayout

    init(points: [SIMD2<Float>], layout: DiscoveryLayout) {
        self.points = points
        self.layout = layout
        lengths = zip(points, points.dropFirst()).map { simd_distance($0, $1) }
        total = lengths.reduce(0, +)
    }

    func position(at progress: Float) -> SIMD3<Float> {
        var remaining = min(1, max(0, progress)) * total
        for (index, length) in lengths.enumerated() where length > 0 {
            if remaining < length {
                let point = points[index] + (points[index + 1] - points[index]) * (remaining / length)
                return layout.world(point)
            }
            remaining -= length
        }
        return layout.world(points.last!)
    }
}
/// An upright panel facing the viewer at the moment of selection.
fileprivate struct ProfilePlacement {
    let center: SIMD3<Float>
    let halfSize: SIMD2<Float>
    private let normal: SIMD3<Float>
    private let right: SIMD3<Float>
    private let up: SIMD3<Float>

    init(center: SIMD3<Float>, halfSize: SIMD2<Float>, eye: SIMD3<Float>) {
        self.center = center
        self.halfSize = halfSize
        normal = simd_normalize(center - eye)
        right = simd_normalize(simd_cross(normal, [0, 1, 0]))
        up = simd_cross(right, normal)
    }

    var orientation: simd_quatf { simd_quatf(simd_float3x3(columns: (right, up, -normal))) }

    /// Signed separation in the panel plane. A circle enclosing the exact
    /// perspective ellipse gives a conservative bound for the sphere silhouette.
    func projectedGap(to sphere: SIMD3<Float>, radius: Float, eye: SIMD3<Float>) -> Float {
        let ray = sphere - eye
        let z = simd_dot(ray, normal)
        guard z > radius else { return .infinity }
        let depth = simd_distance(center, eye)
        let denominator = z * z - radius * radius
        let projected = SIMD2(simd_dot(ray, right), simd_dot(ray, up)) * (depth * z / denominator)
        let extent = depth * radius * sqrt(simd_length_squared(ray) - radius * radius) / denominator
        return simd_length(simd_max(abs(projected) - halfSize, .zero)) - extent
    }

    /// Maximum angular overflow of the corners from the viewer's current
    /// central viewing region. A peripheral card stays near its member even
    /// if the viewer needs to turn slightly to see all of it.
    func viewOverflow(eye: SIMD3<Float>, forward: SIMD3<Float>) -> Float {
        let axis = simd_cross(forward, [0, 1, 0])
        guard simd_length_squared(axis) > 0.0001 else { return 0 }
        let viewRight = simd_normalize(axis)
        let viewUp = simd_cross(viewRight, forward)
        var overflow: Float = 0
        for x: Float in [-1, 1] {
            for y: Float in [-1, 1] {
                let ray = center + right * (x * halfSize.x) + up * (y * halfSize.y) - eye
                let depth = simd_dot(ray, forward)
                let yaw = atan2(abs(simd_dot(ray, viewRight)), depth)
                let pitch = atan2(abs(simd_dot(ray, viewUp)), depth)
                overflow = max(overflow, yaw - 38 * .pi / 180, pitch - 28 * .pi / 180)
            }
        }
        return overflow
    }

    func intersectsPanel(at otherCenter: SIMD3<Float>, halfSize otherHalf: SIMD2<Float>, eye: SIMD3<Float>) -> Bool {
        let other = ProfilePlacement(center: otherCenter, halfSize: otherHalf, eye: eye)
        let depth = simd_distance(center, eye)
        var lower = SIMD2<Float>(repeating: .infinity)
        var upper = -lower
        for x: Float in [-1, 1] {
            for y: Float in [-1, 1] {
                let ray = other.center + other.right * (x * otherHalf.x) + other.up * (y * otherHalf.y) - eye
                let denominator = simd_dot(ray, normal)
                if denominator <= 0.001 {
                    // An edge crossing the projection horizon cannot bound a
                    // rectangle in front of this card. Use angular separation.
                    let combinedAngle = atan(simd_length(halfSize) / depth)
                        + atan(simd_length(otherHalf) / simd_distance(other.center, eye))
                    return simd_dot(normal, other.normal) >= cos(combinedAngle)
                }
                let point = SIMD2(simd_dot(ray, right), simd_dot(ray, up)) * (depth / denominator)
                lower = simd_min(lower, point)
                upper = simd_max(upper, point)
            }
        }
        return lower.x < halfSize.x && upper.x > -halfSize.x && lower.y < halfSize.y && upper.y > -halfSize.y
    }
}
// MARK: - End discovery layout
