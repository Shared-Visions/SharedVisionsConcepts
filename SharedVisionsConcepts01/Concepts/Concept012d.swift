//  Shared Visions Concepts
//
//  Title: Concept012d
//
//  Subtitle: Shared Visions Community
//
//  Description: A documentary-centered immersive community discovery experience featuring 50 spatial community bubbles, gaze-revealed interests, expanded member profiles, and spatial role filtering.
//
//  Type: Space
//  Featured: false
//  Created by Jeffrey Berthiaume on 12/1/26.

import SwiftUI
import RealityKit
import Vision
import UIKit
import CoreImage
import AVKit

struct Concept012d: View {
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
            .popover(isPresented: $tuningVisible) { CommunitySliders(tuning: $tuning) }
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

#Preview { Concept012d() }

fileprivate struct CommunityTuning: Equatable {
    var bubbleScale = 1.35
    var documentaryRatio = 4.0
    var fieldOfViewDegrees = 160.0
    var glassOpacity = 0.18

    var layout: DiscoveryLayout {
        DiscoveryLayout(bubbleScale: bubbleScale, documentaryRatio: documentaryRatio,
                        fieldOfViewDegrees: fieldOfViewDegrees)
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
        let phase: Float

        init(mesh: MeshResource, material: PhysicallyBasedMaterial, index: Int) {
            shell = ModelEntity(mesh: mesh, materials: [material])
            phase = Float(index) * 2.39996
            root.addChild(shell)
        }
    }

    private let root = Entity()
    private var orbs: [String: Orb] = [:]
    private var documentary: ModelEntity?
    private var subscription: EventSubscription?
    private var time: Float = 0
    private var reduceMotion = false
    private var lastTuning: CommunityTuning?
    private var lastRole: Role?
    private var targets: [String: SIMD3<Float>] = [:]
    private var selectedID: String?
    private var profileDestination: SIMD3<Float>?

    func install(in content: inout RealityViewContent) {
        stop()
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
        root.addChild(film)
        documentary = film
        subscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.tick(Float(event.deltaTime))
        }
    }

    func stop() {
        subscription?.cancel()
        subscription = nil
        root.removeFromParent()
        for child in Array(root.children) { child.removeFromParent() }
        orbs.removeAll()
        documentary = nil
        lastTuning = nil
        selectedID = nil
        profileDestination = nil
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
            lastTuning?.documentaryRatio != tuning.documentaryRatio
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
                orb.route = layout.route(from: orb.base, to: target)
                orb.elapsed = 0
            }
            orb.destination = target
        }
        documentary.position = layout.documentaryPosition
        documentary.scale = .init(repeating: layout.documentaryRadius)
        if let title = attach("documentary", from: attachments, to: root) {
            title.position = layout.documentaryPosition + SIMD3(0, 0, layout.documentaryRadius * 0.15)
            fit(title, width: layout.documentaryRadius * 1.58, fallback: 350 / 1360)
        }
        if let filters = attach("filters", from: attachments, to: root) {
            filters.position = layout.filterPosition
            // Keep the collapsed restore button at its native size.
            let bounds = filters.visualBounds(relativeTo: filters).extents
            filters.scale = .init(repeating: min(1, 0.52 / max(bounds.x, 0.001), 0.17 / max(bounds.y, 0.001)))
        }
        if let profile = attach("profile", from: attachments, to: root) {
            profile.isEnabled = selected != nil
            if let selected, let target = targets[selected] {
                let size = profile.visualBounds(relativeTo: profile).extents
                let halfSize = SIMD2(max(size.x, 420 / 1360), max(size.y, 440 / 1360)) / 2
                let position = layout.profilePosition(for: target, halfSize: halfSize)
                if selectedID != selected && !reduceMotion {
                    profile.position = orbs[selected]?.root.position ?? target
                    var end = profile.transform
                    end.translation = position
                    profile.move(to: end, relativeTo: root, duration: 0.25, timingFunction: .easeOut)
                } else if profileDestination != position || reduceMotion {
                    profile.position = position
                }
                profileDestination = position
            }
            selectedID = selected
        } else {
            selectedID = nil
            profileDestination = nil
        }
        lastTuning = tuning
        lastRole = role
    }

    private func attach<ID: Hashable>(_ id: ID, from attachments: RealityViewAttachments,
                                       to parent: Entity) -> ViewAttachmentEntity? {
        guard let entity = attachments.entity(for: id) else { return nil }
        if entity.parent !== parent {
            parent.addChild(entity)
            entity.components.set(BillboardComponent())
        }
        return entity
    }

    private func fit(_ entity: Entity, width: Float, fallback: Float) {
        let extent = entity.visualBounds(relativeTo: entity).extents.x
        entity.scale = .init(repeating: width / (extent > 0 ? extent : fallback))
    }

    private func tick(_ dt: Float) {
        guard !reduceMotion else { return }
        time += dt
        for orb in orbs.values {
            if let route = orb.route {
                orb.elapsed += dt
                let t = min(1, orb.elapsed / 0.8)
                orb.base = route.position(at: t * t * (3 - 2 * t))
                if t >= 1 { orb.route = nil }
            }
            let phase = time * 0.65 + orb.phase
            orb.root.position = orb.base + SIMD3(cos(phase * 0.78) * 0.0025, sin(phase) * 0.005, 0)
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

    var body: some View {
        VStack {
            slider("Documentary diameter", $tuning.documentaryRatio, 3...4.5, "×")
            slider("Community bubble size", $tuning.bubbleScale, 1...1.55, "×")
            slider("Glass opacity", $tuning.glassOpacity, 0.06...0.4, "")
            slider("Field of view", $tuning.fieldOfViewDegrees, 120...180, "°")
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
        #if CONCEPT012D_VERIFY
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(person.name).font(SharedVisionsFont.semiBold(.title))
                        .accessibilityAddTraits(.isHeader)
                    if let title = person.title {
                        Text(verbatim: title).font(SharedVisionsFont.medium(.headline))
                            .foregroundStyle(person.accentColor)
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
        .padding(24)
        .frame(width: 420)
        .frame(maxHeight: 440)
        .fixedSize(horizontal: false, vertical: true)
        .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: 30))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 13) {
            if let company = person.company { field("Company", company) }
            if let bio = person.bio { field("Bio", bio) }
            destinations("Links", person.links)
            destinations("Apps", person.apps)
            if !person.isContributor {
                Text("Fictional prototype member")
                    .font(SharedVisionsFont.light(.footnote))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func field(_ heading: String, _ content: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(heading).font(SharedVisionsFont.medium(.footnote)).foregroundStyle(.secondary)
            Text(content).font(SharedVisionsFont.medium(.body))
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func destinations(_ heading: String, _ records: [ProfileDestination]) -> some View {
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(heading).font(SharedVisionsFont.medium(.footnote)).foregroundStyle(.secondary)
                ForEach(records) { record in
                    Link(destination: record.url) {
                        VStack(alignment: .leading, spacing: 3) {
                            Label(record.title, systemImage: "arrow.up.right")
                                .font(SharedVisionsFont.medium(.callout))
                                .foregroundStyle(.white)
                            if let kind = record.kindCaption {
                                Text(kind).font(SharedVisionsFont.medium(.footnote)).foregroundStyle(.secondary)
                            }
                            if let notes = record.notes {
                                Text(verbatim: notes).font(SharedVisionsFont.light(.footnote))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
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
            button.widthAnchor.constraint(equalToConstant: 48).isActive = true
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
            buttons.heightAnchor.constraint(equalToConstant: 44),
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

/// Coordinates on the unfolded dome are (horizontal azimuth × radius, eye-relative
/// height). Keeping paths in this space prevents a peripheral orb travelling on
/// a chord through the viewer as it gathers. All measurements are in metres.
fileprivate struct DiscoveryLayout {
    static let depth: Float = 1.3
    private static let centerHeight = DomeLayout.defaultEyeLevel + 0.10
    let memberRadius: Float
    let documentaryRadius: Float
    let halfArc: Float

    init(bubbleScale: Double, documentaryRatio: Double, fieldOfViewDegrees: Double) {
        memberRadius = 0.05 * Float(bubbleScale)
        documentaryRadius = memberRadius * Float(documentaryRatio)
        halfArc = Self.depth * Float(fieldOfViewDegrees) * .pi / 360
    }

    var documentaryPosition: SIMD3<Float> { world(.zero) }
    var filterPosition: SIMD3<Float> { world(filterCenter) }

    // Keep controls within the initial field of view; focused members flank them.
    private var filterCenter: SIMD2<Float> {
        [0, -(documentaryRadius + 0.155)]
    }

    // Includes the enlarged selection, float, and modest lateral viewer travel.
    private var clearance: Float { memberRadius * 1.24 + 0.056 }
    private var filterHalfSize: SIMD2<Float> { [0.26, 0.095] }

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
        return [Bounds(center: .zero, half: SIMD2(documentaryRadius, documentaryRadius + verticalMargin) + padding),
         Bounds(center: filterCenter, half: filterHalfSize + padding)]
    }

    fileprivate static func world(_ uv: SIMD2<Float>) -> SIMD3<Float> {
        let yaw = uv.x / depth
        // The central ±23° share one Z plane. Beyond that seam the community
        // wraps around the viewer at constant horizontal distance.
        let distance = depth / cos(min(abs(yaw), 0.40))
        return [distance * sin(yaw), centerHeight + uv.y, -distance * cos(yaw)]
    }

    private func world(_ uv: SIMD2<Float>) -> SIMD3<Float> { Self.world(uv) }

    private func surface(_ p: SIMD3<Float>) -> SIMD2<Float> {
        [atan2(p.x, -p.z) * Self.depth, p.y - Self.centerHeight]
    }

    /// A staggered lattice has a provable nearest-neighbour distance even at
    /// the narrowest FoV. Add rows as needed instead of squeezing faces together.
    private func seats(count: Int) -> [SIMD2<Float>] {
        let pitch = memberRadius * 2.55 + 0.047
        let extent = halfArc - clearance
        let halfColumns = max(2, Int(extent / pitch))
        let step = extent / Float(halfColumns)
        let rowStep = pitch * 0.91
        let reserved = obstacles(padding: SIMD2(repeating: clearance))
        var candidates: [SIMD2<Float>] = []
        var band = 0
        repeat {
            let rows = band == 0 ? [0] : [-band, band]
            for row in rows {
                for column in -halfColumns...halfColumns {
                    let offset: Float = row.isMultiple(of: 2) ? 0 : 0.5
                    let x = (Float(column) + offset) * step
                    let point = SIMD2(x, Float(row) * rowStep)
                    if abs(x) <= extent + 0.0001 && !reserved.contains(where: { $0.contains(point) }) {
                        candidates.append(point)
                    }
                }
            }
            band += 1
        } while candidates.count < count || band < 4
        return candidates
    }

    func positions(ids: [String], matching: Set<String>?, portraitIDs: Set<String> = [],
                   featuredID: String? = nil) -> [String: SIMD3<Float>] {
        guard !ids.isEmpty else { return [:] }
        let pool = seats(count: ids.count)

        // Use farthest-point sampling over safe seats to distribute All across
        // the entire field without leaving large empty patches.
        var unused = Array(pool.indices)
        var minimumDistances = Array(repeating: Float.infinity, count: pool.count)
        var original: [String: Int] = [:]
        var previous = unused.min { simd_length_squared(pool[$0] - filterCenter) <
                                    simd_length_squared(pool[$1] - filterCenter) }!
        for id in ids {
            original[id] = previous
            unused.removeAll { $0 == previous }
            for index in unused {
                minimumDistances[index] = min(minimumDistances[index],
                                              simd_length_squared(pool[index] - pool[previous]))
            }
            if let next = unused.max(by: { minimumDistances[$0] < minimumDistances[$1] }) {
                previous = next
            }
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

    func profilePosition(for member: SIMD3<Float>, halfSize: SIMD2<Float>) -> SIMD3<Float> {
        let origin = surface(member)
        let padding = halfSize * 1.40 + SIMD2<Float>(repeating: 0.07)
        let bounds = obstacles(padding: padding)
        let gap = padding + SIMD2<Float>(repeating: clearance)
        let inward: Float = origin.x < 0 ? 1 : -1
        // Side placement for low faces, below the high ones. Diagonals provide
        // a clear option for a face immediately beside a control or a corner.
        let candidates: [SIMD2<Float>] = [
            [inward * gap.x, 0], [0, -gap.y], [0, gap.y], [-inward * gap.x, 0],
            [inward * gap.x, -gap.y], [inward * gap.x, gap.y],
            [-inward * gap.x, -gap.y], [-inward * gap.x, gap.y]
        ]
        // A face beside the film can have its "above" slot just inside the
        // documentary's protected silhouette. Slide that slot to the rim;
        // a full panel-width step outward can clip the Close button.
        let rim = max(abs(origin.x), bounds[0].half.x + 0.002) * -inward
        let above = SIMD2(rim, origin.y + gap.y)
        let below = SIMD2(rim, origin.y - gap.y)
        let points = ([above, below] + candidates.map { origin + $0 }).filter { point in
            !bounds.contains { $0.contains(point) }
        }
        func cost(_ point: SIMD2<Float>) -> Float {
            let outside = max(0, abs(point.x) + padding.x - halfArc)
            let forwardHalfArc = Self.depth * 38 * .pi / 180
            let clipped = max(0, abs(point.x) + halfSize.x / 0.89 - forwardHalfArc)
            return outside * 12 + clipped * 9 + abs(point.y) * 1.5 +
                abs(point.x - origin.x) * 0.8 + simd_distance(point, origin)
        }
        let best = points.min { cost($0) < cost($1) } ?? origin + [0, gap.y]
        // Bring the panel just ahead of neighbouring members, maintaining its viewing angle.
        let eye = SIMD3<Float>(0, DomeLayout.defaultEyeLevel, 0)
        return eye + (world(best) - eye) * 0.89
    }

    func route(from start: SIMD3<Float>, to end: SIMD3<Float>) -> DiscoveryRoute {
        let a = surface(start), b = surface(end)
        let reserved = obstacles(padding: SIMD2(repeating: clearance))
        func clear(_ from: SIMD2<Float>, _ to: SIMD2<Float>) -> Bool {
            !reserved.contains { $0.blocks(from, to) }
        }
        if clear(a, b) { return DiscoveryRoute(points: [a, b]) }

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
        return DiscoveryRoute(points: path.reversed())
    }
}

fileprivate struct DiscoveryRoute {
    let points: [SIMD2<Float>]
    private let lengths: [Float]
    private let total: Float

    init(points: [SIMD2<Float>]) {
        self.points = points
        lengths = zip(points, points.dropFirst()).map { simd_distance($0, $1) }
        total = lengths.reduce(0, +)
    }

    func position(at progress: Float) -> SIMD3<Float> {
        var remaining = min(1, max(0, progress)) * total
        for (index, length) in lengths.enumerated() where length > 0 {
            if remaining < length {
                let point = points[index] + (points[index + 1] - points[index]) * (remaining / length)
                return DiscoveryLayout.world(point)
            }
            remaining -= length
        }
        return DiscoveryLayout.world(points.last!)
    }
}
// MARK: - End discovery layout
