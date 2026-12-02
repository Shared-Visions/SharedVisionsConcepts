//  Shared Visions Concepts
//
//  Title: Concept021
//
//  Subtitle: Shared Visions, Window First
//
//  Description: Start the documentary, meet its community, or explore their apps from a single window. Compare spatial discovery with a window-based directory.
//
//  Type: Window Alt
//
//  Featured: true
//
//  Created by Joseph Simpson on 12/2/26.

import SwiftUI
import RealityKit
import UIKit

struct Concept021: View {
    static let info = ConceptSceneInfo(
        scenes: Concept021Scenes.self,
        entryScene: "concept-021.main"
    )

    @Environment(Model021.self) private var model
    @Environment(\.openImmersiveSpace) private var openSpace
    @Environment(\.dismissImmersiveSpace) private var dismissSpace

    var body: some View {
        @Bindable var model = model

        ZStack(alignment: .bottom) {
            if model.watching {
                PlayerControls021(model: model)
                    .measureWindow021(model)
            } else {
                NavigationStack(path: $model.path) {
                    Launch021 { section in
                        if section == .documentary {
                            model.chapter = 0
                            model.playing = true
                            model.watching = true
                        } else {
                            model.path = [section]
                        }
                    }
                    .toolbarVisibility(.hidden, for: .navigationBar)
                    .navigationDestination(for: Section021.self) { section in
                        Browser021(section: section, model: model)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 36))
                .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: 36))
                .measureWindow021(model)
            }
        }
        // Keep the window's drag bar in place as the visible panel becomes a player bar.
        .frame(minWidth: 720, idealWidth: 800, maxWidth: 880,
               minHeight: 540, idealHeight: 600, maxHeight: 660, alignment: .bottom)
        .onChange(of: model.section) {
            model.selectedMemberID = nil
            model.selectedAppID = nil
            model.communityRole = nil
        }
        .onChange(of: model.requestedSpace, initial: true) {
            Task { await synchronizeSpace() }
        }
        .onDisappear {
            model.windowClosed()
            Task { await synchronizeSpace() }
        }
    }

    private func synchronizeSpace() async {
        await model.synchronizeSpace { presentation in
            await openSpace(id: Concept021Scenes.spaceID, value: presentation) == .opened
        } dismiss: {
            await dismissSpace()
        }
    }
}

#Preview(windowStyle: .plain) {
    Concept021().environment(Model021())
}

struct Concept021Scenes: SwiftUI.Scene {
    fileprivate static let spaceID = "concept-021.space"
    @State private var model = Model021()

    var body: some SwiftUI.Scene {
        Window("Shared Visions", id: Concept021.info.entryScene) {
            Concept021().environment(model)
        }
        .windowStyle(.plain)
        .defaultSize(width: 800, height: 600)
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        ImmersiveSpace(id: Self.spaceID, for: Presentation021.self) { $presentation in
            if let presentation {
                SpatialStage021(presentation: presentation, model: model)
                    .id(presentation.id)
                    .onDisappear { model.presentationEnded(presentation) }
            }
        }
        .immersionStyle(selection: .constant(.mixed), in: .mixed)
        .immersiveEnvironmentBehavior(.coexist)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

fileprivate struct Presentation021: Codable, Hashable {
    var id = UUID()
    let section: Section021
}

fileprivate enum Section021: String, Codable {
    case documentary, community, apps
}

@MainActor @Observable
fileprivate final class Model021 {
    fileprivate var path: [Section021] = [] {
        didSet {
            if path.first != oldValue.first { windowOnlyVisit = nil }
        }
    }
    fileprivate var watching = false
    fileprivate var section: Section021? { watching ? .documentary : path.first }
    fileprivate var presentation: Presentation021?
    private var changingSpace = false
    fileprivate var windowGeometry: WindowGeometry021?

    // Remember each directory's presentation for the next visit in this session.
    private var communityList = false
    private var appsGrid = false
    private var windowOnlyVisit: Section021?
    fileprivate var listMode: Bool {
        get {
            if let section, windowOnlyVisit == section { return true }
            return section == .apps ? appsGrid : communityList
        }
        set {
            windowOnlyVisit = nil
            if section == .apps { appsGrid = newValue } else { communityList = newValue }
        }
    }

    fileprivate var requestedSpace: Section021? {
        watching || !listMode ? section : nil
    }

    fileprivate var selectedMemberID: String?
    fileprivate var communityRole: String?
    fileprivate var communityTuning = Tuning021()
    @ObservationIgnored fileprivate weak var directoryFlight: DirectoryFlight021?
    fileprivate var selectedAppID: String?

    fileprivate var playing = true
    fileprivate var chapter = 0
    fileprivate let chapterTitles = ["First Impressions", "Making Space", "Building Together"]
    fileprivate var chapterTitle: String { chapterTitles[chapter] }

    fileprivate func windowClosed() {
        watching = false
        playing = false
        path = []
        selectedMemberID = nil
        selectedAppID = nil
        communityRole = nil
        windowGeometry = nil
    }

    fileprivate func synchronizeSpace(open: (Presentation021) async -> Bool, dismiss: () async -> Void) async {
        if changingSpace {
            if let current = presentation {
                directoryFlight?.setVisible(requestedSpace == current.section)
            }
            return
        }
        changingSpace = true
        defer { changingSpace = false }

        while presentation?.section != requestedSpace {
            if presentation != nil {
                if let retreat = directoryFlight?.setVisible(false) {
                    await retreat.value
                    continue // A reversal can cancel this retreat or start another one.
                }
                presentation = nil
                directoryFlight = nil
                await dismiss()
            } else if let section = requestedSpace {
                let next = Presentation021(section: section)
                presentation = next
                if !(await open(next)) { presentationEnded(next) }
            }
        }
    }

    fileprivate func presentationEnded(_ finished: Presentation021) {
        // Ignore a late callback for a visit that the window already dismissed.
        guard presentation?.id == finished.id else { return }
        presentation = nil
        directoryFlight = nil
        guard requestedSpace == finished.section else { return }

        if finished.section == .documentary {
            watching = false
            playing = false
        } else {
            windowOnlyVisit = finished.section
        }
    }
}

// MARK: - Documentary

fileprivate struct ChapterArt021: View {
    var chapter = 0

    private let portraits = ["Contributor-mathew-spendlove-55",
                             "Contributor-amir-berenjian-38",
                             "Contributor-anthony-maes-47"]

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .trailing) {
                Color(hex: 0x111211)
                Image(decorative: portraits[chapter])
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width * 0.75, height: size.height)
                    .clipped()
                LinearGradient(stops: [
                    .init(color: Color(hex: 0x111211), location: 0.25),
                    .init(color: Color(hex: 0x111211).opacity(0.85), location: 0.42),
                    .init(color: .clear, location: 0.76)
                ], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, .black.opacity(0.60)],
                               startPoint: .center, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

fileprivate struct CommunityHero021: View {
    // Keep each photo tied to its member as the window changes size.
    private static let photos: [(id: String, asset: String)] = Community021.members.compactMap { member in
        member.contributorPhotoAsset.map { (member.id, $0) }
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let diameter = min(size.width * 0.122, size.height * 0.178)

            ZStack {
                LinearGradient(colors: [Color(hex: 0x10171D), Color(hex: 0x253641)],
                               startPoint: .bottomLeading, endPoint: .topTrailing)

                PortraitHoneycomb(diameter: diameter) {
                    ForEach(Self.photos, id: \.id) { photo in
                        Image(decorative: photo.asset)
                            .resizable()
                            .scaledToFill()
                            .frame(width: diameter, height: diameter)
                            .background(Color(hex: 0x38434B))
                            .clipShape(Circle())
                    }
                }
                .frame(width: size.height, height: size.height)
                .position(x: size.width * 0.69, y: size.height * 0.46)
                .mask {
                    RadialGradient(colors: [.white, .white.opacity(0.85), .clear],
                                   center: UnitPoint(x: 0.69, y: 0.46),
                                   startRadius: diameter, endRadius: diameter * 3.5)
                }
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .white, location: 0.16),
                        .init(color: .white, location: 0.77),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }

                LinearGradient(stops: [
                    .init(color: .black.opacity(0.82), location: 0),
                    .init(color: .black.opacity(0.76), location: 0.36),
                    .init(color: .black.opacity(0.48), location: 0.48),
                    .init(color: .clear, location: 0.69)
                ], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, .black.opacity(0.72)],
                               startPoint: UnitPoint(x: 0.5, y: 0.58), endPoint: .bottom)
            }
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

fileprivate extension CommunityHero021 {
    struct PortraitHoneycomb: Layout {
        let diameter: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            proposal.replacingUnspecifiedDimensions()
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let pitch = diameter * (sqrt(3) / 2 + 0.23)
            var centers = [CGPoint(x: bounds.midX, y: bounds.midY)]
            func addSeat(angle: Double, radius: CGFloat) {
                centers.append(CGPoint(x: bounds.midX + radius * cos(angle), y: bounds.midY + radius * sin(angle)))
            }

            // Place the six corners of each ring, then fill its edges.
            var ring = 1
            while centers.count < subviews.count {
                let radius = CGFloat(ring) * pitch
                for corner in 0..<6 {
                    addSeat(angle: Double(corner) * .pi / 3, radius: radius)
                }
                for edge in 0..<6 {
                    for step in 1..<ring {
                        let angle = (Double(edge) + Double(step) / Double(ring)) * .pi / 3
                        addSeat(angle: angle, radius: radius * 0.85)
                    }
                }
                ring += 1
            }
            let photoSize = ProposedViewSize(width: diameter, height: diameter)
            for (photo, center) in zip(subviews, centers) {
                photo.place(at: center, anchor: .center, proposal: photoSize)
            }
        }
    }
}

fileprivate struct Launch021: View {
    let enter: (Section021) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let aboutID = "about-project"

    var body: some View {
        GeometryReader { window in
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 0) {
                        LaunchHero021(enter: enter) {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) {
                                scroll.scrollTo(Self.aboutID, anchor: .top)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: window.size.height, alignment: .bottomLeading)
                        .background { CommunityHero021() }

                        AboutProject021()
                            .frame(maxWidth: .infinity, minHeight: window.size.height, alignment: .topLeading)
                            .id(Self.aboutID)
                    }
                }
            }
        }
    }
}

fileprivate struct LaunchHero021: View {
    let enter: (Section021) -> Void
    let readAboutProject: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            SharedVisionsMark(diameter: 55, showsGround: false)
                .accessibilityHidden(true)
            Text("Shared Visions")
                .font(.custom("Inter-SemiBold", size: 62, relativeTo: .largeTitle))
                .accessibilityAddTraits(.isHeader)
            Text("Meet the people building for Apple Vision Pro, in their own words and in the spaces they create.")
                .font(SharedVisionsFont.medium(.title3))
                .frame(maxWidth: 395, alignment: .leading)
            HStack(spacing: 14) {
                Button("Play Shared Visions", systemImage: "play.fill") { enter(.documentary) }
                    .buttonStyle(.borderedProminent)
                    .tint(SharedVisionsBrand.sand)
                    .foregroundStyle(.black)
                Button("Meet the Community") { enter(.community) }
                Button("Explore our apps") { enter(.apps) }
                Button("About the project", systemImage: "arrow.down", action: readAboutProject)
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .help("About the project")
            }
            .controlSize(.regular)
            .padding(.top, 12)
        }
        .padding(28)
        .foregroundStyle(.white)
    }
}

fileprivate struct AboutProject021: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("About the project")
                .font(SharedVisionsFont.semiBold(.largeTitle))
                .accessibilityAddTraits(.isHeader)

            Text("Shared Visions is a community documentary about the people making things for Apple Vision Pro. The people you see in the opening portraits are contributors to the project.")

            Text("Developers, designers, artists, and filmmakers volunteered to make the documentary together. In their videos, contributors tell their stories in their own words.")

            Text("The film is one way to meet this community. You can also choose a portrait to learn about a contributor, or explore the app library to see what building for visionOS can look like.")
        }
        .font(SharedVisionsFont.medium(.title3))
        .lineSpacing(4)
        .frame(maxWidth: 600, alignment: .leading)
        .padding(36)
    }
}

fileprivate struct PlayerControls021: View {
    let model: Model021

    var body: some View {
        HStack(spacing: 16) {
            Button("Back to Shared Visions", systemImage: "chevron.backward") {
                model.watching = false
            }
            .labelStyle(.iconOnly)

            VStack(alignment: .leading, spacing: 3) {
                Text("Chapter \(model.chapter + 1) of \(model.chapterTitles.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(model.chapterTitle).font(.headline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button("Previous chapter", systemImage: "backward.end.fill") { model.chapter -= 1 }
                .disabled(model.chapter == 0)
            Button(model.playing ? "Pause" : "Play", systemImage: model.playing ? "pause.fill" : "play.fill") {
                model.playing.toggle()
            }
            Button("Next chapter", systemImage: "forward.end.fill") { model.chapter += 1 }
                .disabled(model.chapter == model.chapterTitles.count - 1)
        }
        .labelStyle(.iconOnly)
        .buttonBorderShape(.circle)
        .padding(14)
        .frame(width: 510, height: 84)
        .glassBackgroundEffect(in: Capsule())
        .task(id: [model.playing ? 1 : 0, model.chapter]) {
            guard model.playing else { return }
            do {
                try await Task.sleep(for: .seconds(20))
                if model.chapter + 1 < model.chapterTitles.count { model.chapter += 1 }
                else { model.playing = false }
            } catch { /* A transport action interrupted this preview chapter. */ }
        }
    }
}

// MARK: - Browsing

fileprivate struct Browser021: View {
    let section: Section021
    @Bindable var model: Model021

    var body: some View {
        Group {
            if section == .community {
                Community021View(model: model)
            } else {
                Apps021View(model: model)
            }
        }
        .navigationTitle(section == .community ? "Meet the Community" : "Explore our apps")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Picker("Presentation", selection: $model.listMode) {
                    Text("Immersive").tag(false)
                    Text(section == .community ? "List" : "Grid").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 228)
            }
        }
    }
}

fileprivate struct SampleApp021: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let color: Color
    let description: String

    static let all = [
        Self(id: "fieldnotes", name: "Field Notes", symbol: "leaf.fill", color: Color(hex: 0x37745A),
             description: "Collect observations and arrange them in a field journal that grows around you."),
        Self(id: "afterlight", name: "Afterlight", symbol: "sun.horizon.fill", color: Color(hex: 0xAE583D),
             description: "Compose an evening sky with layers of light and color."),
        Self(id: "soundroom", name: "Sound Room", symbol: "waveform", color: Color(hex: 0x5555A6),
             description: "Place sound sources around your room and listen as you move between them."),
        Self(id: "orbitatlas", name: "Orbit Atlas", symbol: "globe.americas.fill", color: Color(hex: 0x286E9B),
             description: "Hold a planet, trace an orbit, and explore the solar system at your own scale."),
        Self(id: "papertheatre", name: "Paper Theatre", symbol: "theatermasks.fill", color: Color(hex: 0xA34161),
             description: "Arrange paper scenery and characters on a miniature stage."),
        Self(id: "formstudy", name: "Form Study", symbol: "cube.fill", color: Color(hex: 0x675581),
             description: "Build a sculpture from simple shapes and walk around the result."),
        Self(id: "tidepool", name: "Tide Pool", symbol: "water.waves", color: Color(hex: 0x156F78),
             description: "Lean over a miniature tide pool to see how its animals move as the water rises."),
        Self(id: "lanterntrail", name: "Lantern Trail", symbol: "flashlight.on.fill", color: Color(hex: 0xA45D16),
             description: "Light a path through a pocket forest and find the creatures hiding beside it."),
        Self(id: "pocketfoundry", name: "Pocket Foundry", symbol: "hammer.fill", color: Color(hex: 0x8A513B),
             description: "Pour virtual metal into molds and inspect each casting at your workbench."),
        Self(id: "quiltwall", name: "Quilt Wall", symbol: "square.grid.3x3.fill", color: Color(hex: 0xAF4C73),
             description: "Arrange fabric swatches on a wall and step back to compare quilt patterns."),
        Self(id: "snowglobe", name: "Snow Globe", symbol: "snowflake", color: Color(hex: 0x386F9E),
             description: "Build a winter scene inside a glass globe and turn it to set the snow in motion."),
        Self(id: "chordgarden", name: "Chord Garden", symbol: "music.note.list", color: Color(hex: 0x7A4795),
             description: "Plant a chord in each flower bed and play a progression by touching the blooms."),
        Self(id: "clouddesk", name: "Cloud Desk", symbol: "cloud.fill", color: Color(hex: 0x496997),
             description: "Move a weather front across a landscape to see where clouds form."),
        Self(id: "coralwindow", name: "Coral Window", symbol: "fish.fill", color: Color(hex: 0xB45449),
             description: "Open a reef beside your desk and follow reef fish through branches of coral."),
        Self(id: "railsketch", name: "Rail Sketch", symbol: "tram.fill", color: Color(hex: 0x836B28),
             description: "Lay track across the floor and send a model tram through your own street plan."),
        Self(id: "parcelpath", name: "Parcel Path", symbol: "shippingbox.fill", color: Color(hex: 0x92583E),
             description: "Arrange ramps and guide a parcel past the obstacles on your table."),
        Self(id: "sailschool", name: "Sail School", symbol: "sailboat.fill", color: Color(hex: 0x276C87),
             description: "Turn a model sailboat into the wind and trim its sails to find your heading."),
        Self(id: "lunarshelf", name: "Lunar Shelf", symbol: "moon.stars.fill", color: Color(hex: 0x425485),
             description: "Arrange moon rocks on a shelf and compare their surfaces under a movable light."),
        Self(id: "inkribbon", name: "Ink Ribbon", symbol: "scribble.variable", color: Color(hex: 0x7B458F),
             description: "Draw ribbons of ink in the air and walk around the shapes you leave behind."),
        Self(id: "framescout", name: "Frame Scout", symbol: "viewfinder", color: Color(hex: 0x42685C),
             description: "Place camera frames around a room to compare shots before filming."),
        Self(id: "fossildrawer", name: "Fossil Drawer", symbol: "tortoise.fill", color: Color(hex: 0x72703B),
             description: "Sort fossil casts into shallow drawers and enlarge the details of a shell."),
        Self(id: "breadbench", name: "Bread Bench", symbol: "birthday.cake.fill", color: Color(hex: 0x9A5D24),
             description: "Practice folding virtual dough and watch each loaf expand in a cutaway oven."),
        Self(id: "echomap", name: "Echo Map", symbol: "ear.fill", color: Color(hex: 0x2A7081),
             description: "Send a pulse through a model room and watch its echoes return from the walls."),
        Self(id: "kiteweather", name: "Kite Weather", symbol: "wind", color: Color(hex: 0x54713A),
             description: "Fly a tabletop kite and change the wind to see how its tail responds."),
        Self(id: "marblerelay", name: "Marble Relay", symbol: "circle.hexagongrid.fill", color: Color(hex: 0x895088),
             description: "Connect rails, bridges, and funnels to carry a marble across your room."),
        Self(id: "prismroom", name: "Prism Room", symbol: "triangle.fill", color: Color(hex: 0x4D589D),
             description: "Pass a beam through glass prisms and guide the separated colors onto a wall."),
        Self(id: "bonsaitable", name: "Bonsai Table", symbol: "tree.fill", color: Color(hex: 0x3F6B41),
             description: "Turn a miniature tree on its stand and shape its canopy one branch at a time."),
        Self(id: "stitchatlas", name: "Stitch Atlas", symbol: "scissors", color: Color(hex: 0xA14856),
             description: "Follow an enlarged thread through fabric to learn how a stitch holds together."),
        Self(id: "paperharbor", name: "Paper Harbor", symbol: "ferry.fill", color: Color(hex: 0x326B90),
             description: "Fold boats for a paper harbor and guide them between the piers."),
        Self(id: "weightshift", name: "Weight Shift", symbol: "scalemass.fill", color: Color(hex: 0x606789),
             description: "Balance unfamiliar objects on a beam and see how their positions change the load."),
        Self(id: "glassworkshop", name: "Glass Workshop", symbol: "wineglass.fill", color: Color(hex: 0x477877),
             description: "Shape a glowing glass vessel while turning it against a dark background."),
        Self(id: "cornergallery", name: "Corner Gallery", symbol: "photo.artframe", color: Color(hex: 0x8C5164),
             description: "Hang a collection of prints at room scale and try different sightlines."),
        Self(id: "pipeorgan", name: "Pipe Organ", symbol: "pianokeys", color: Color(hex: 0x66508F),
             description: "Connect pipes of different lengths to hear how each one changes the pitch."),
        Self(id: "bridgelab", name: "Bridge Lab", symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", color: Color(hex: 0x4A708C),
             description: "Span a model river with beams and watch how the bridge carries a passing load."),
        Self(id: "lampstudies", name: "Lamp Studies", symbol: "lightbulb.fill", color: Color(hex: 0x927025),
             description: "Aim a collection of lamps at a still life and compare their shadows."),
        Self(id: "compasswalk", name: "Compass Walk", symbol: "location.north.fill", color: Color(hex: 0x337267),
             description: "Plot a route through a tabletop landscape and follow its compass bearings.")
    ]
}

fileprivate struct AppIcon021: View {
    let app: SampleApp021
    var size: CGFloat = 72

    var body: some View {
        Image(systemName: app.symbol)
            .resizable()
            .scaledToFit()
            .padding(size * 0.24)
            .frame(width: size, height: size)
            .foregroundStyle(.white)
            .background(app.color, in: Circle())
            .accessibilityHidden(true)
    }
}

fileprivate struct Apps021View: View {
    let model: Model021

    var body: some View {
        if model.listMode {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 16)], spacing: 20) {
                    ForEach(SampleApp021.all) { app in
                        NavigationLink {
                            AppDetail021(app: app)
                        } label: {
                            AppIcon021(app: app)
                        }
                        .buttonStyle(AppOrbStyle021())
                        .accessibilityLabel(app.name)
                        .help(app.name)
                    }
                }
                .padding(28)
            }
        } else if let app = SampleApp021.all.first(where: { $0.id == model.selectedAppID }) {
            AppDetail021(app: app)
        } else {
            ContentUnavailableView("Select an app to view details.", systemImage: "square.grid.2x2")
        }
    }
}

fileprivate struct AppOrbStyle021: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1) }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape([.interaction, .hoverEffect], Circle())
            .hoverEffect(.highlight)
    }
}

fileprivate struct AppDetail021: View {
    let app: SampleApp021

    var body: some View {
        VStack(spacing: 18) {
            AppIcon021(app: app, size: 104)
            Text(app.name).font(SharedVisionsFont.semiBold(.largeTitle))
            Text(app.description)
                .font(.title3)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 430)

            VStack(alignment: .leading, spacing: 6) {
                Text("Release notes")
                    .font(.headline)
                Text("New tools and improvements in this version.")
                    .font(.body)
                    .redacted(reason: .placeholder)
                    .accessibilityHidden(true)
            }
            .padding(.top, 8)
            .frame(maxWidth: 430, alignment: .leading)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Community window

fileprivate struct Community021View: View {
    static let ornamentDiameter: CGFloat = 60
    static let ornamentGap: CGFloat = 12
    @Bindable var model: Model021
    @State private var ascending = true
    @State private var showsTuning = false

    var body: some View {
        Group {
            if model.listMode {
                Community021List(role: model.communityRole, ascending: ascending)
            } else if let member = Community021.members.first(where: { $0.id == model.selectedMemberID }) {
                Community021Profile(member: member)
                    .id(member.id)
            } else {
                ContentUnavailableView("Select a community member to view details.",
                                       systemImage: "person.crop.circle")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: model.communityRole) { model.selectedMemberID = nil }
        .ornament(attachmentAnchor: .scene(.bottom), contentAlignment: .top) {
            Picker("Filter by role", selection: $model.communityRole) {
                Text("All").tag(nil as String?)
                ForEach(["Developer", "Designer", "Artist", "Videographer", "Producer"], id: \.self) { role in
                    Text(role).tag(Optional(role))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(5)
            .glassBackgroundEffect(in: Capsule())
            .padding(.top, 32)
        }
        .ornament(visibility: model.listMode ? .hidden : .visible,
                  attachmentAnchor: .scene(.trailing), contentAlignment: .leading) {
            Button("Adjust orbs", systemImage: "slider.horizontal.3") { showsTuning = true }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .frame(width: Self.ornamentDiameter, height: Self.ornamentDiameter)
                .glassBackgroundEffect(in: Circle())
                .padding(.leading, Self.ornamentGap)
                .popover(isPresented: $showsTuning, arrowEdge: .trailing) {
                    Sliders021(tuning: $model.communityTuning)
                }
        }
        .toolbar {
            if model.listMode {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort by name", selection: $ascending) {
                            Text("Name (A–Z)").tag(true)
                            Text("Name (Z–A)").tag(false)
                        }
                    } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
                }
            }
        }
    }
}

fileprivate struct Community021List: View {
    let role: String?
    let ascending: Bool

    private static let byName = Community021.members.sorted {
        $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }

    var body: some View {
        let members = Self.byName.filter { $0.matches(role) }
        List(ascending ? members : Array(members.reversed())) { member in
            NavigationLink {
                Community021Profile(member: member)
            } label: {
                HStack(spacing: 16) {
                    member.portrait
                        .frame(width: 50, height: 50)
                        .clipShape(Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(member.name).font(.headline)
                        if let title = member.title {
                            Text(title).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

fileprivate struct Community021Profile: View {
    let member: Community021.Member

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) {
                    member.portrait
                        .frame(width: 76, height: 76)
                        .clipShape(Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(member.name)
                            .font(SharedVisionsFont.semiBold(.title))
                            .accessibilityAddTraits(.isHeader)
                        if let title = member.title {
                            Text(title).font(SharedVisionsFont.medium(.headline)).foregroundStyle(.secondary)
                        }
                    }
                }
                member.profileDetails
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
// MARK: - Window placement in the immersive space

fileprivate struct WindowGeometry021: Equatable {
    let widthInPoints: Double
    let topLeft: Point3D
    let topRight: Point3D
    let bottomLeft: Point3D
}

fileprivate extension View {
    func measureWindow021(_ model: Model021) -> some View {
        onGeometryChange3D(for: WindowGeometry021?.self) { proxy in
            let space = proxy.coordinateSpace3D()
            func worldPoint(_ anchor: UnitPoint3D) throws -> Point3D {
                try space.anchored(in: anchor).convert(value: Point3D.zero, to: .worldReference)
            }
            return try? WindowGeometry021(widthInPoints: proxy.size.width, topLeft: worldPoint(.topLeading),
                                          topRight: worldPoint(.topTrailing),
                                          bottomLeft: worldPoint(.bottomLeading))
        } action: { model.windowGeometry = $0 }
    }
}

fileprivate struct SpatialStage021: View {
    let presentation: Presentation021
    private var section: Section021 { presentation.section }
    let model: Model021
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var root = Entity()
    @State private var flight = DirectoryFlight021()
    @State private var lastHalfSize = SIMD2<Float>.zero
    @State private var firstPlacement: EventSubscription?
    @State private var pendingAttachments: EventSubscription?
    @State private var lastWindowPose: Transform?
    @State private var windowMoving = false
    @State private var settleTask: Task<Void, Never>?

    var body: some View {
        RealityView { content, attachments in
            root.isEnabled = false
            content.add(root)
            switch section {
            case .documentary:
                let meterPerPoint = simd_length(content.convert(Vector3D(x: 1), from: .immersiveSpace, to: .scene))
                let screen = Entity()
                screen.components.set(ViewAttachmentComponent(rootView: DocumentaryScreen021(model: model)))
                screen.scale = SIMD3(repeating: Self.screenWidth / (1280 * meterPerPoint))
                root.addChild(screen)
            case .community, .apps:
                guard model.presentation?.id == presentation.id else { return }
                model.directoryFlight = flight
                flight.reduceMotion = reduceMotion
                let ids = section == .apps ? SampleApp021.all.map(\.id) : Community021.members.map(\.id)
                let shell = section == .community ? MeshResource.generateSphere(radius: 1) : nil
                for id in ids {
                    let item = Entity()
                    item.name = id
                    item.components.set(BillboardComponent())
                    if let shell { item.addChild(ModelEntity(mesh: shell)) }
                    root.addChild(item)
                }
                root.components.set(OpacityComponent(opacity: 1))
                if !attachDirectoryItems(attachments) {
                    pendingAttachments = content.subscribe(to: SceneEvents.Update.self) { _ in
                        attachDirectoryItems(attachments)
                    }
                }
                updateCommunity()
            }
            // The entity can join its scene after the RealityView make closure returns.
            placeContent()
            if !root.isEnabled {
                firstPlacement = content.subscribe(to: SceneEvents.Update.self) { _ in placeContent() }
            }
        } update: { _, attachments in
            attachDirectoryItems(attachments)
        } attachments: {
            if section == .apps {
                ForEach(SampleApp021.all) { app in
                    Attachment(id: app.id) {
                        AppTile021(app: app, model: model)
                            .allowsHitTesting(!windowMoving)
                            .accessibilityHidden(windowMoving)
                    }
                }
            } else if section == .community {
                ForEach(Community021.members) { member in
                    Attachment(id: member.id) {
                        MemberOrb021(member: member, model: model)
                            .allowsHitTesting(!windowMoving)
                            .accessibilityHidden(windowMoving)
                    }
                }
            }
        }
        .onDisappear {
            firstPlacement?.cancel()
            pendingAttachments?.cancel()
            settleTask?.cancel()
            flight.stop()
            if model.directoryFlight === flight { model.directoryFlight = nil }
        }
        .onChange(of: reduceMotion) { flight.reduceMotion = reduceMotion }
        .onChange(of: model.windowGeometry) { placeContent() }
        .onChange(of: model.communityRole) {
            guard model.requestedSpace == .community else { return }
            styleMembers()
            placeContent(relayout: true, animated: !reduceMotion)
        }
        .onChange(of: model.communityTuning) { updateCommunity() }
        .onChange(of: model.selectedMemberID) { styleMembers() }
    }

    private static let screenWidth: Float = 1.9

    @discardableResult
    private func attachDirectoryItems(_ attachments: RealityViewAttachments) -> Bool {
        guard section != .documentary, !root.children.isEmpty else { return false }
        var complete = true
        var hasMeasuredItem = false
        for item in root.children {
            let shell = item.children.first as? ModelEntity
            guard let face = attachments.entity(for: item.name) else {
                shell?.isEnabled = false
                complete = false
                continue
            }
            if face.parent !== item { item.addChild(face) }
            let bounds = face.visualBounds(relativeTo: face)
            let width = bounds.extents.x
            guard width.isFinite, width > 0 else {
                shell?.isEnabled = false
                complete = false
                continue
            }
            hasMeasuredItem = true
            if let shell {
                // The portrait and its hover badges fit inside the unit sphere's equator.
                let scale = 1.90 / max(width, bounds.extents.y)
                face.scale = SIMD3(repeating: scale)
                face.position = SIMD3(0, 0, -0.08) - bounds.center * scale
                shell.isEnabled = true
            } else {
                face.scale = SIMD3(repeating: AppTile021.widthInMeters / width)
            }
        }
        if complete {
            pendingAttachments?.cancel()
            pendingAttachments = nil
        }
        if complete || (section == .apps && hasMeasuredItem) {
            flight.contentReady = true
            if model.presentation?.id == presentation.id && model.requestedSpace == section {
                flight.setVisible(true)
            }
        }
        return complete
    }

    private func updateCommunity() {
        guard section == .community else { return }
        let tint = UIColor(white: 0.87, alpha: 1)
        var glass = PhysicallyBasedMaterial()
        glass.baseColor = .init(tint: tint)
        glass.roughness = 0.04
        glass.clearcoat = 1.0
        glass.clearcoatRoughness = 0.02
        glass.emissiveColor = .init(color: tint)
        glass.emissiveIntensity = 0.015
        glass.blending = .transparent(opacity: .init(floatLiteral: Float(model.communityTuning.glassOpacity)))
        glass.writesDepth = false
        for orb in root.children {
            let shell = orb.children.first as? ModelEntity
            shell?.model?.materials = [glass]
        }
        styleMembers()
        placeContent(relayout: true)
    }

    private func styleMembers() {
        guard section == .community else { return }
        let radius = model.communityTuning.radius
        flight.opacities = Community021.members.map { $0.matches(model.communityRole) ? 1 : 0.22 }
        for (member, orb) in zip(Community021.members, root.children) {
            orb.scale = SIMD3(repeating: radius * (model.selectedMemberID == member.id ? 1.24 : 1))
            orb.components.set(OpacityComponent(opacity: member.matches(model.communityRole) ? 1 : 0.22))
        }
    }

    private func updateDirectoryMotion(_ pose: Transform) {
        guard let last = lastWindowPose else {
            lastWindowPose = pose
            return
        }
        // Accumulate small movements, but ignore tracking noise while the window is still.
        guard simd_distance(last.translation, pose.translation) > 0.003 ||
              abs(simd_dot(last.rotation.vector, pose.rotation.vector)) < cos(Float(0.008 / 2)) else { return }
        lastWindowPose = pose
        if !windowMoving {
            windowMoving = true
            Entity.animate(.easeOut(duration: 0.12)) {
                root.components.set(OpacityComponent(opacity: 0))
            }
        }
        settleTask?.cancel()
        settleTask = Task {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            windowMoving = false
            Entity.animate(.easeIn(duration: 0.22)) {
                root.components.set(OpacityComponent(opacity: 1))
            }
        }
    }

    private func placeContent(relayout: Bool = false, animated: Bool = false) {
        guard let window = model.windowGeometry, let scene = root.scene,
              let left = try? scene.convert(value: window.topLeft, from: .worldReference),
              let rightCorner = try? scene.convert(value: window.topRight, from: .worldReference),
              let bottom = try? scene.convert(value: window.bottomLeft, from: .worldReference) else { return }
        let topLeft = SIMD3<Float>(left.vector)
        let rightEdge = SIMD3<Float>(rightCorner.vector - left.vector)
        let downEdge = SIMD3<Float>(bottom.vector - left.vector)
        let halfWidth = simd_length(rightEdge) / 2
        let halfHeight = simd_length(downEdge) / 2
        guard halfWidth > 0, halfHeight > 0 else { return }
        let right = simd_normalize(rightEdge)
        let up = -simd_normalize(downEdge)
        root.position = topLeft + (rightEdge + downEdge) / 2
        root.orientation = simd_quatf(simd_float3x3(columns: (right, up, simd_cross(right, up))))
        root.isEnabled = true
        firstPlacement?.cancel()
        firstPlacement = nil

        switch section {
        case .documentary:
            let screenHeight = Self.screenWidth * 9 / 16
            root.children.first?.position = [0, halfHeight + 0.09 + screenHeight / 2, -0.85]
        case .community:
            updateDirectoryMotion(root.transform)
            let halfSize = SIMD2(halfWidth, halfHeight)
            // Moving the window moves the root. Only a resize or filter/tuning change moves its children.
            guard relayout || simd_distance(halfSize, lastHalfSize) > 0.00001 else { return }
            lastHalfSize = halfSize
            let ornamentWidth = Community021View.ornamentDiameter + Community021View.ornamentGap
            let rightMargin = 2 * halfWidth * Float(ornamentWidth / window.widthInPoints)
            let seats = Dome021.positions(halfWidth: halfWidth, halfHeight: halfHeight, rightMargin: rightMargin,
                                          tuning: model.communityTuning, role: model.communityRole)
            flight.place(seats, in: root, visible: model.requestedSpace == .community, animateFilter: animated)
        case .apps:
            updateDirectoryMotion(root.transform)
            let halfSize = SIMD2(halfWidth, halfHeight)
            guard simd_distance(halfSize, lastHalfSize) > 0.00001 else { return }
            lastHalfSize = halfSize
            let seats = Dome021.arc(count: SampleApp021.all.count, halfWidth: halfWidth, halfHeight: halfHeight,
                                    rightMargin: 0, radius: AppTile021.layoutRadius, bend: 0.7)
            flight.place(seats, in: root, visible: model.requestedSpace == .apps, animateFilter: false)
        }
    }
}

// The scene stays open until the orbs finish returning behind the window.
@MainActor
fileprivate final class DirectoryFlight021 {
    var reduceMotion = false
    var contentReady = false
    var opacities: [Float] = []
    private weak var root: Entity?
    private var seats: [SIMD3<Float>] = []
    private var routeSeats: [SIMD3<Float>] = []
    private var progress: Float = 0
    private var goal: Float = 0
    private var animation: Task<Void, Never>?

    func place(_ newSeats: [SIMD3<Float>], in root: Entity, visible: Bool, animateFilter: Bool) {
        self.root = root
        seats = newSeats
        if progress == 1 && goal == 1 && visible {
            for (orb, seat) in zip(root.children, seats) {
                if animateFilter {
                    var destination = orb.transform
                    destination.translation = seat
                    orb.move(to: destination, relativeTo: root, duration: 0.8, timingFunction: .easeInOut)
                } else {
                    orb.stopAllAnimations()
                    orb.position = seat
                }
            }
        } else {
            routeSeats = newSeats
            draw()
            setVisible(visible)
        }
    }

    @discardableResult
    func setVisible(_ visible: Bool) -> Task<Void, Never>? {
        guard let root, !seats.isEmpty, !visible || contentReady else { return nil }
        let end: Float = visible ? 1 : 0
        if goal == end { return animation }
        stop()
        goal = end
        if !visible && progress == 1 {
            // A filter animation may still be in flight when Back or List is pressed.
            routeSeats = root.children.map(\.position)
            for orb in root.children { orb.stopAllAnimations() }
        }
        if reduceMotion || progress == end {
            progress = end
            draw()
            return nil
        }
        let start = progress
        let started = CACurrentMediaTime()
        animation = Task { @MainActor in
            while !Task.isCancelled {
                let travel = Float((CACurrentMediaTime() - started) / 0.8)
                progress = visible ? min(1, start + travel) : max(0, start - travel)
                draw()
                if progress == end {
                    if visible && seats != routeSeats {
                        place(seats, in: root, visible: true, animateFilter: true)
                    }
                    animation = nil
                    return
                }
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            }
        }
        return animation
    }

    func stop() {
        animation?.cancel()
        animation = nil
    }

    private func draw() {
        guard let root else { return }
        let visibility = min(1, progress / 0.4)
        for (index, pair) in zip(root.children, routeSeats).enumerated() {
            let (orb, seat) = pair
            orb.position = Self.position(for: seat, index: index, progress: progress)
            let opacity: Float = opacities.isEmpty ? 1 : opacities[index]
            orb.components.set(OpacityComponent(opacity: opacity * visibility))
        }
    }

    static func position(for seat: SIMD3<Float>, index: Int, progress: Float) -> SIMD3<Float> {
        let delay = Float((index * 7) % 13) * 0.009
        let t = min(1, max(0, (progress - delay) / (1 - delay)))
        func ease(_ value: Float) -> Float {
            let u = min(1, max(0, value))
            return u * u * (3 - 2 * u)
        }
        // Fan out while entirely behind the panel. Cross its plane only at the clear seat coordinates.
        let spread = 0.09 + 0.91 * ease(t / 0.57)
        let behind = min(-0.34, seat.z - 0.14)
        return [seat.x * spread, seat.y * spread, behind + (seat.z - behind) * ease((t - 0.57) / 0.43)]
    }
}

fileprivate struct MemberOrb021: View {
    let member: Community021.Member
    let model: Model021

    var body: some View {
        member.orb(isSelected: model.selectedMemberID == member.id, matchesFilter: member.matches(model.communityRole)) {
            model.selectedMemberID = member.id
        }
    }
}

fileprivate struct AppTile021: View {
    // The 8 cm icon has room to grow inside its attachment when focused.
    static let widthInMeters: Float = 0.086
    static let layoutRadius = widthInMeters / 2
    let app: SampleApp021
    let model: Model021

    var body: some View {
        Button {
            model.selectedAppID = app.id
        } label: {
            AppIcon021(app: app, size: 78)
                .overlay {
                    if model.selectedAppID == app.id {
                        Circle().strokeBorder(.white, lineWidth: 3)
                    }
                }
        }
        .buttonStyle(AppOrbStyle021())
        .help(app.name)
        .accessibilityLabel(app.name)
        .accessibilityIdentifier("library.app.\(app.id)")
        .accessibilityAddTraits(model.selectedAppID == app.id ? .isSelected : [])
        .padding(3)
    }
}

fileprivate struct DocumentaryScreen021: View {
    let model: Model021

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ChapterArt021(chapter: model.chapter)
            VStack(alignment: .leading, spacing: 12) {
                Text("Shared Visions")
                    .font(.custom("Inter-SemiBold", size: 84))
                Text("Chapter \(model.chapter + 1) · \(model.chapterTitle)")
                    .font(SharedVisionsFont.medium(.largeTitle))
            }
            .padding(56)
        }
        .frame(width: 1280, height: 720)
        .clipShape(.rect(cornerRadius: 20))
        .allowsHitTesting(false)
    }
}
// MARK: - Community dome

fileprivate struct Tuning021: Equatable {
    var bubbleScale = 1.35
    var fieldOfViewDegrees = 160.0
    var glassOpacity = 0.18
    var radius: Float { 0.04 * Float(bubbleScale) }
}

fileprivate enum Dome021 {
    static func arc(count: Int, halfWidth: Float, halfHeight: Float, rightMargin: Float,
                    radius: Float, bend: Float) -> [SIMD3<Float>] {
        let clearance = radius + 0.026
        let pitch = 2 * radius + 0.018
        let base = -halfHeight + clearance
        var seats: [SIMD3<Float>] = []
        var seed: UInt64 = 21
        func sample() -> Float {
            seed = seed &* 6364136223846793005 &+ 1
            return Float(seed >> 40) / 16_777_216
        }

        // Scatter points inside an upper half-ellipse. Expand it only as the near seats fill.
        var reach = pitch * 2.2
        var attempts = 0
        while seats.count < count {
            attempts += 1
            if attempts.isMultiple(of: 240) { reach += pitch * 0.35 }
            let angle = sample() * .pi
            let distance = sqrt(sample())
            let sideWidth = halfWidth + (cos(angle) > 0 ? rightMargin : 0)
            let x = (sideWidth + reach) * cos(angle) * distance
            let y = base + (halfHeight - base + reach * 0.85) * sin(angle) * distance
            let depth = sample() * 0.085 + max(0, abs(x) - halfWidth) * bend * 0.3
            guard abs(x) >= sideWidth + clearance || y >= halfHeight + clearance else { continue }
            let point = SIMD3(x, y, depth)
            // Keep faces apart in the window plane as well as in three dimensions.
            guard seats.allSatisfy({ hypot($0.x - x, $0.y - y) >= pitch }) else { continue }
            seats.append(point)
        }

        return seats
    }

    static func positions(halfWidth: Float, halfHeight: Float, rightMargin: Float, tuning: Tuning021,
                          role: String?) -> [SIMD3<Float>] {
        let members = Community021.members
        let radius = tuning.radius * 1.24
        let clearance = radius + 0.026
        let seats = arc(count: members.count, halfWidth: halfWidth, halfHeight: halfHeight,
                        rightMargin: rightMargin, radius: radius, bend: Float(tuning.fieldOfViewDegrees - 120) / 60)
        guard let role else { return seats }
        let focus = SIMD2<Float>(0, -halfHeight)
        let active = members.map { $0.matches(role) }
        var targets = seats
        // Swap within the same clear side of the window, so the whole movement clears the panel.
        func side(_ p: SIMD3<Float>) -> Int {
            if p.y >= halfHeight + clearance { return 0 }
            return p.x < 0 ? -1 : 1
        }
        for region in -1...1 {
            let indices = seats.indices.filter { side(seats[$0]) == region }
            let ranked = indices.sorted { a, b in
                simd_distance_squared(SIMD2(seats[a].x, seats[a].y), focus) < simd_distance_squared(SIMD2(seats[b].x, seats[b].y), focus)
            }
            let nearest = ranked.prefix(indices.filter { active[$0] }.count)
            var incoming = ranked.dropFirst(nearest.count).filter { active[$0] }
            for slot in nearest where !active[slot] {
                guard let next = incoming.indices.min(by: {
                    simd_distance_squared(seats[incoming[$0]], seats[slot]) <
                    simd_distance_squared(seats[incoming[$1]], seats[slot])
                }) else { break }
                let member = incoming.remove(at: next)
                targets.swapAt(slot, member)
            }
        }
        // Move outward along the dome from a point in front of the window's lower edge.
        // Using that edge keeps the bottom ornament clear as the outer arc expands.
        let domeCenter = SIMD3<Float>(focus.x, focus.y, 1)
        for i in targets.indices {
            if active[i] {
                targets[i].z += 0.045
            } else {
                let outward = simd_normalize(targets[i] - domeCenter)
                targets[i] += outward * 0.5
            }
        }
        return targets
    }
}

// MARK: - Community members

fileprivate enum Community021 {
    struct Member: Identifiable {
        let id: String
        let name: String
        var title: String? = nil
        var headshot: String? = nil
        var company: String? = nil
        var bio: String? = nil
        var roles: [String] = []
        var interests: [Interest021] = []
        let accentIndex: Int
        var portraitCrop: PortraitCrop021? = nil
        var isContributor = false
        var links: [MemberLink021] = []
        var apps: [MemberLink021] = []

        var accentColor: Color { SharedVisionsBrand.personAccents[accentIndex] }
        var contributorPhotoAsset: String? { isContributor ? headshot : nil }
        var initials: String {
            name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        }

        func matches(_ role: String?) -> Bool { role.map(roles.contains) ?? true }
        var portrait: some View { MemberPortrait021(person: self) }
        var profileDetails: some View { MemberDetails021(person: self) }
        func orb(isSelected: Bool, matchesFilter: Bool, onSelect: @escaping () -> Void) -> some View {
            OrbFace021(person: self, isSelected: isSelected, matchesFilter: matchesFilter, onSelect: onSelect)
        }
    }


}

fileprivate struct Sliders021: View {
    @Binding var tuning: Tuning021

    var body: some View {
        VStack {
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

fileprivate enum Interest021: String, CaseIterable, Identifiable {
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

fileprivate enum LinkKind021 {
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

fileprivate struct MemberLink021: Identifiable {
    let title: String
    let url: URL
    let notes: String?
    let kind: LinkKind021
    var id: URL { url }

    init(_ title: String, _ address: String, kind: LinkKind021 = .link, notes: String? = nil) {
        self.title = title
        self.url = URL(string: address)!
        self.kind = kind
        self.notes = notes
    }

    var kindCaption: String? {
        guard let label = kind.label, !title.localizedCaseInsensitiveContains(label) else { return nil }
        return label
    }
}

/// Fractional coordinates in the orientation-normalized source photo, measured from top left.
fileprivate struct PortraitCrop021 {
    let x, y, width, height: CGFloat

    func apply(to image: CGImage) -> CGImage? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let rect = CGRect(x: x * w, y: y * h, width: width * w, height: height * h)
        return image.cropping(to: rect.integral.intersection(CGRect(x: 0, y: 0, width: w, height: h)))
    }
}

// Use the bundled photographs on first display. Cache a small image for each repeated orb or list row.
@MainActor
fileprivate let portraitThumbnails021 = NSCache<NSString, UIImage>()

fileprivate struct OrbFace021: View {
    let person: Community021.Member
    let isSelected: Bool
    let matchesFilter: Bool
    let onSelect: () -> Void

    @Namespace private var hoverNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let group = HoverEffectGroup(hoverNamespace)
        ZStack {
            MemberPortrait021(person: person)
                .frame(width: 76, height: 76)
                .clipShape(Circle())
                .padding(2)
                .background(.black.opacity(0.48), in: Circle())
                .overlay {
                    if isSelected {
                        Circle().strokeBorder(person.accentColor, lineWidth: 3)
                    }
                }
                .grayscale(matchesFilter ? 0 : 1)
                .hoverEffect(in: group) { effect, active, _ in
                    effect.animation(.easeInOut(duration: 0.18)) {
                        $0.scaleEffect(active && !reduceMotion ? 1.04 : 1)
                    }
                }

            ForEach(Array(person.interests.enumerated()), id: \.element.id) { index, interest in
                let angle = (Double(index) - Double(person.interests.count - 1) / 2) * .pi / 6
                Image(systemName: interest.symbol)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.black.opacity(0.84))
                    .frame(width: 18, height: 18)
                    .background(interest.tint, in: Circle())
                    .overlay { Circle().strokeBorder(.white.opacity(0.42), lineWidth: 0.7) }
                    .offset(x: sin(angle) * 40, y: cos(angle) * 40)
                    .hoverEffect(in: group) { effect, active, _ in
                        effect.animation(.easeInOut(duration: 0.20)) {
                            $0.opacity(active ? 1 : 0)
                                .offset(y: active || reduceMotion ? 0 : -4)
                        }
                    }
            }
        }
        // Keep the portrait centered and give every interest badge space inside the attachment.
        .frame(width: 100, height: 100)
        .contentShape(.interaction, Circle())
        .hoverEffectGroup(group)
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([person.name, person.title].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier("community.member.\(person.id)")
        .accessibilityValue(person.interests.map(\.label).joined(separator: ", "))
        .accessibilityHint("Opens member profile")
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction { onSelect() }
        .allowsHitTesting(matchesFilter)
        .accessibilityHidden(!matchesFilter)
    }
}

fileprivate struct MemberPortrait021: View {
    let person: Community021.Member

    @ViewBuilder var body: some View {
        if let portrait {
            Image(uiImage: portrait).resizable().scaledToFill()
        } else {
            Circle().fill(person.accentColor.gradient.opacity(0.50))
                .overlay {
                    Text(person.initials)
                        .font(SharedVisionsFont.semiBold(.largeTitle))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .padding(.horizontal, 3)
                }
        }
    }

    private var portrait: UIImage? {
        guard let asset = person.headshot else { return nil }
        let key = asset as NSString
        if let cached = portraitThumbnails021.object(forKey: key) { return cached }
        guard var image = UIImage(named: asset) else { return nil }
        if let crop = person.portraitCrop, let source = image.cgImage, let cropped = crop.apply(to: source) {
            image = UIImage(cgImage: cropped)
        }
        let thumbnail = image.preparingThumbnail(of: CGSize(width: 224, height: 224)) ?? image
        portraitThumbnails021.setObject(thumbnail, forKey: key)
        return thumbnail
    }
}

fileprivate struct MemberDetails021: View {
    let person: Community021.Member

    var body: some View {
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

    @ViewBuilder private func destinations(_ heading: String, _ records: [MemberLink021]) -> some View {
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

// The 28 contributors and 22 prototype members retain their original order on the dome.
fileprivate extension Community021 {
    static let members: [Member] = [
        Member(id: "prototype-0", name: "Maya",
            title: "Spatial UX Designer",
            headshot: "Persona01",
            roles: ["Designer"],
            interests: [.design],
            accentIndex: 0),
        Member(id: "credit-alan-moore", name: "Alan Moore",
            title: "Retired developer",
            company: "Co-op Source",
            bio: "He’s just this guy, you know…",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 0,
            isContributor: true),
        Member(id: "prototype-21", name: "Ellis Vale",
            title: "Creative Coder",
            headshot: "Headshot01",
            bio: "I build small spatial sketches that respond to movement.",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 0),
        Member(id: "credit-amir", name: "Amir Berenjian",
            title: "Immersive Film Maker, App designer",
            headshot: "Contributor-amir-berenjian-38",
            company: "REM5 Studios",
            bio: "Amir Berenjian is the CEO of REM5 Studios, with over a decade of experience creating immersive experiences across VR, AR, spatial computing, and AI. He has led global productions and deployments that have reached over 100,000 users, working with partners ranging from schools to Fortune 500 companies. Amir focuses on designing and executing immersive solutions at scale that turn complex ideas into impactful, real-world experiences.",
            roles: ["Videographer", "Designer"],
            interests: [.video, .design],
            accentIndex: 1,
            portraitCrop: .init(x: 0.4443359375, y: 0.2928257687, width: 0.1201171875, height: 0.1800878477),
            isContributor: true,
            links: [
                .init("Website // Portfolio", "https://www.rem5studios.com")
            ]),
        Member(id: "prototype-1", name: "Daniel",
            title: "Indie Game Developer",
            headshot: "Persona02",
            roles: ["Developer"],
            interests: [.code, .education],
            accentIndex: 1),
        Member(id: "credit-andrew-leitch", name: "Andrew Leitch",
            title: "Experience Designer/Filmmaker",
            headshot: "Contributor-andrew-leitch-25",
            company: "Betaville",
            bio: "I’m an Experience Designer, Filmmaker and Composer, and am currently pulling from all three disciplines to craft immersive cinematic experiences",
            roles: ["Designer", "Videographer", "Artist"],
            interests: [.design, .video, .music],
            accentIndex: 2,
            isContributor: true),
        Member(id: "prototype-22", name: "Wren Hale",
            title: "Interaction Designer",
            headshot: "Headshot03",
            bio: "I sketch ways for people to navigate a room with sound.",
            roles: ["Designer"],
            interests: [.design, .model],
            accentIndex: 1),
        Member(id: "credit-anthony-maes", name: "Anthony Maes",
            title: "Founder, Engineer",
            headshot: "Contributor-anthony-maes-47",
            company: "Acute Immersive",
            bio: "AR/Tesla Engineer turned Immersive Video infrastructure builder",
            roles: ["Developer"],
            interests: [.code, .video],
            accentIndex: 3,
            isContributor: true,
            links: [
                .init("Acute Immersive", "https://acuteimmersive.com")
            ]),
        Member(id: "credit-clem-boissiere", name: "Clem",
            headshot: "Contributor-clem-23",
            company: "sxp.studio",
            bio: "Indie Builder • Creative Technologist • XR & Apple Platforms\nex-Apple / Meta / TikTok • 🇫🇷🇺🇸",
            accentIndex: 4,
            isContributor: true,
            links: [
                .init("projects", "https://sxp.studio")
            ]),
        Member(id: "prototype-2", name: "Priya",
            title: "Immersive Film Producer",
            headshot: "Persona03",
            roles: ["Videographer"],
            interests: [.video, .photo, .audio],
            accentIndex: 2),
        Member(id: "credit-florent-morin", name: "Florent Morin",
            headshot: "Contributor-florent-morin-39",
            bio: "CTO @ ClearSurgery, the first CE-marked immersive surgical app running on Apple Vision Pro.\nCo-founder @ STUDIO·84 collective. Creator of MVConverter and MVPlayer.app.",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 5,
            isContributor: true,
            links: [
                .init("LinkedIn", "https://www.linkedin.com/in/florentmorin/")
            ]),
        Member(id: "prototype-23", name: "Robin Chen",
            title: "Material Artist",
            headshot: "Headshot04",
            bio: "I collect textures from everyday objects and turn them into digital materials.",
            roles: ["Artist"],
            interests: [.model, .design, .music],
            accentIndex: 2),
        Member(id: "credit-grant-hinkson", name: "Grant Hinkson",
            title: "XR Creator | Technologist | Artist",
            headshot: "Contributor-grant-hinkson-52",
            company: "Parietal Lab, LLC",
            bio: "Grant Hinkson is a multi-disciplinary technologist and artist working at the intersection of design, software, and music. He's the creator of the Apple-featured immersive art experience CONNECTOME, and builds spatial and XR experiences across visionOS, Meta Quest, and beyond, alongside original music and physical installations. Through his studio, Parietal Lab, Grant has created and published four titles on the Meta Horizon Store: CONNECTOME, CONSTELLATIONS: Touch the Stars (a connect-the-dots night sky experience), Project Hydra: Iterations, and Retro 3D. Prior to founding Parietal Lab, Grant spent nearly nine years leading design prototyping as Head of Design Engineering within Amazon's Devices and Services Design Group. Earlier in his career, he worked on Xbox Music and Video at Microsoft. Grant is based in Seattle.",
            roles: ["Artist", "Developer", "Designer"],
            interests: [.design, .code, .music],
            accentIndex: 6,
            isContributor: true,
            links: [
                .init("Personal", "https://www.granthinkson.com"),
                .init("Parietal Lab", "https://www.parietallab.com"),
                .init("LinkedIn", "https://www.linkedin.com/in/granthinkson/"),
                .init("SubStack", "https://granthnk.substack.com"),
                .init("Instagram", "https://www.instagram.com/granthnk"),
                .init("YouTube", "https://www.youtube.com/@granthnk")
            ]),
        Member(id: "prototype-3", name: "Marcus",
            title: "Spatial Audio Composer",
            headshot: "Persona04",
            roles: ["Artist"],
            interests: [.model],
            accentIndex: 3),
        Member(id: "credit-ian-hamilton", name: "Ian Hamilton",
            title: "Journalist",
            bio: "Writer, editor and journalist focused on VR technology for nearly 15 years.",
            accentIndex: 0,
            isContributor: true,
            links: [
                .init("Good Virtual Reality", "http://www.goodvirtualreality.com")
            ]),
        Member(id: "prototype-24", name: "Pia Moss",
            title: "Camera Operator",
            headshot: "Headshot05",
            bio: "I explore how camera height changes the feeling of an immersive scene.",
            roles: ["Videographer"],
            interests: [.video],
            accentIndex: 3),
        Member(id: "credit-jeffrey-berthiaume", name: "Jeffrey Berthiaume",
            title: "Sr. Innovator",
            headshot: "Contributor-jeffrey-berthiaume-17",
            company: "Southwest Airlines",
            bio: "Jeffrey Berthiaume is a senior innovator, XR developer, and early spatial computing pioneer whose career has spanned iOS, AR, VR, and immersive experience design. In the early days of Apple Vision Pro, he was part of the emerging group of creators exploring how the platform could move beyond novelty into meaningful, real-world use. His work blends technical execution with storytelling and product vision, with a focus on making new technology feel useful, intuitive, and human.",
            roles: ["Developer", "Designer"],
            interests: [.code, .design],
            accentIndex: 1,
            isContributor: true,
            links: [
                .init("Blog", "https://jeffreality.com"),
                .init("Github", "https://github.com/jeffreality")
            ]),
        Member(id: "credit-jimmy-balladares", name: "Jimmy Balladares",
            title: "Software Developer",
            bio: "Exploring and creating for Apple Vision Pro",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 2,
            isContributor: true),
        Member(id: "prototype-4", name: "Hiro",
            title: "3D Artist",
            headshot: "Persona05",
            roles: ["Artist"],
            interests: [.model, .design],
            accentIndex: 4),
        Member(id: "credit-joseph-simpson", name: "Joseph Simpson",
            title: "visionOS Developer",
            headshot: "Contributor-joseph-simpson-3",
            company: "Step into Vision",
            bio: "I share practical visionOS example code, articles, labs, guides, newsletters, and community resources through Step Into Vision, and host weekly Office Hours for visionOS developers.",
            roles: ["Developer"],
            interests: [.code, .education],
            accentIndex: 3,
            isContributor: true,
            links: [
                .init("Step Into Vision", "https://stepinto.vision"),
                .init("LinkedIn", "https://www.linkedin.com/in/vrhermit/")
            ],
            apps: [
                .init("Project Graveyard — App Store", "https://apps.apple.com/au/app/project-graveyard/id6476829074", kind: .appStore)
            ]),
        Member(id: "prototype-25", name: "Mara Reed",
            title: "Field Producer",
            headshot: "Headshot06",
            bio: "I help crews plan around changing light and weather.",
            roles: ["Producer"],
            interests: [.audio, .video],
            accentIndex: 4),
        Member(id: "credit-luca-ban", name: "Luca Ban",
            title: "developer",
            headshot: "Contributor-luca-ban-54",
            bio: "“With a heart for board games, I hope to bring their charm into your living space.”\n— Luca Ban",
            roles: ["Developer"],
            interests: [.code, .gaming],
            accentIndex: 4,
            isContributor: true,
            links: [
                .init("Indie Studio", "https://craftingtable.studio/")
            ]),
        Member(id: "prototype-5", name: "Elena",
            title: "Studio Founder",
            headshot: "Persona06",
            roles: ["Producer"],
            interests: [.audio, .video, .education],
            accentIndex: 5),
        Member(id: "credit-mathew-spendlove", name: "Mathew Spendlove",
            title: "Motion Design Director / Creative Technologist",
            headshot: "Contributor-mathew-spendlove-55",
            company: "Matador Motion",
            bio: "Mathew Spendlove is a London-based Creative Technologist and founder of Matador Motion. With a background spanning over 14 years in motion design, 3D and immersive experiences, he's now exploring the possibilities of spatial computing through developing for Apple Vision Pro. His interests lie in bringing together creativity, technology and interaction to create experiences that go beyond traditional screens.",
            roles: ["Designer", "Developer"],
            interests: [.design, .model, .code],
            accentIndex: 5,
            isContributor: true,
            links: [
                .init("Website", "https://www.matadormotion.com/", notes: "(this is placeholder and will be updated soon).")
            ]),
        Member(id: "credit-melissa-randall", name: "Mel Randall",
            title: "Creative Director",
            company: "Arluma Studios",
            bio: "I'm a creative director, musician and full stack product designer. I have a passion for building immersive experiences and co-founded Arluma Studios as the foundation for my first visionOS app, Arluma360.",
            roles: ["Designer", "Artist"],
            interests: [.design, .music],
            accentIndex: 6,
            isContributor: true),
        Member(id: "prototype-26", name: "Rory Park",
            title: "Graphics Engineer",
            headshot: "Headshot07",
            bio: "I study how light moves through translucent objects.",
            roles: ["Developer"],
            interests: [.code, .education, .gaming],
            accentIndex: 5),
        Member(id: "credit-miguel-garcia-gonzalez", name: "Miguel Garcia Gonzalez",
            title: "Developer",
            headshot: "Contributor-miguel-garcia-gonzalez-37",
            company: "Augmenos",
            bio: "Supply chain professional turned spatial computing geek.",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 0,
            isContributor: true,
            links: [
                .init("Website", "https://www.augmenos.com"),
                .init("LinkedIn", "https://www.linkedin.com/in/augmenos/"),
                .init("X", "https://x.com/AugmenosAVP")
            ],
            apps: [
                .init("Apps", "https://linktr.ee/augmenos", kind: .appCollection)
            ]),
        Member(id: "prototype-6", name: "Tomas",
            title: "Junior Swift Developer",
            headshot: "Persona07",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 6),
        Member(id: "credit-mike-bundy", name: "Mike Bundy",
            company: "Step Into Vision",
            accentIndex: 1,
            isContributor: true),
        Member(id: "prototype-27", name: "Remy Ames",
            title: "Accessibility Designer",
            headshot: "Headshot08",
            bio: "I prototype controls that can be used while seated.",
            roles: ["Designer"],
            interests: [.design],
            accentIndex: 6),
        Member(id: "credit-minji-lee", name: "Minji Lee",
            headshot: "Contributor-minji-lee-53",
            bio: "* Swift Student Challenge 2020 winner\n* Apple Developer Academy @ POSTECH, Tech Mentor\n* Let's Vision 2024 Speaker",
            roles: ["Developer"],
            interests: [.code, .education],
            accentIndex: 2,
            isContributor: true),
        Member(id: "prototype-7", name: "Aisha",
            title: "visionOS Developer",
            headshot: "Persona08",
            roles: ["Developer"],
            interests: [.code, .education],
            accentIndex: 0),
        Member(id: "credit-mo-sayyar", name: "Mo Sayyar",
            title: "Design Leader",
            headshot: "Contributor-mo-sayyar-34",
            bio: "Design leader in XR, AI, and product innovation\nI’m a hands-on Design Leader with 19+ years of experience, including 8+ in immersive XR, spatial computing, and AI powered products.",
            roles: ["Designer"],
            interests: [.design],
            accentIndex: 3,
            isContributor: true,
            links: [
                .init("Portfolio", "https://mosayyar.com/"),
                .init("LinkedIn", "https://www.linkedin.com/in/mosayyar/")
            ]),
        Member(id: "credit-oliver-weidlich", name: "Oliver Weidlich",
            title: "Spatial Computing User Experience",
            headshot: "Contributor-oliver-weidlich-18",
            company: "Contxtual",
            bio: "25 years in User Experience; research, strategy and design. Created two of our own apps for visionOS App Store and worked on client visionOS apps. UX Lead for Shared Visions",
            roles: ["Designer"],
            interests: [.design],
            accentIndex: 4,
            isContributor: true,
            links: [
                .init("LinkedIn", "https://www.linkedin.com/in/oliverw/"),
                .init("Spatial Computing", "https://www.contxtu.al/spatialcomputing")
            ],
            apps: [
                .init("Day Ahead", "https://www.contxtu.al/dayahead", kind: .productWebsite)
            ]),
        Member(id: "prototype-28", name: "Lou Ward",
            title: "Sound Artist",
            headshot: "Headshot10",
            bio: "I make sound pieces from recordings of working spaces.",
            roles: ["Artist"],
            interests: [.model, .design],
            accentIndex: 0),
        Member(id: "credit-om-chachad", name: "Om Chachad",
            title: "Design Engineer",
            headshot: "Contributor-om-chachad-58",
            bio: "A student at USC, with an impeccable affection for great software. \nI've been a passionate Apple Platforms developer since 2021, creating apps that have been featured by Apple on the front page of the App Store--including two that have been on the visionOS App Store's front page since launch. My best work has been with Siri Shortcuts, creating workflows used by over a million people around the globe. At the end of the day, my goal is to build software that people love using.",
            roles: ["Designer", "Developer"],
            interests: [.design, .code, .productivity],
            accentIndex: 5,
            isContributor: true,
            links: [
                .init("App Studio", "https://www.starlightapps.org"),
                .init("Siri Shortcuts Collection", "https://www.itecheverything.com/shortcuts")
            ]),
        Member(id: "prototype-8", name: "Greg",
            title: "Veteran Engineer",
            headshot: "Persona09",
            roles: ["Developer"],
            interests: [.code, .education, .gaming],
            accentIndex: 1),
        Member(id: "credit-paolo-villanueva", name: "PaoloPV",
            title: "Think deeply. Lead with empathy. Execute.",
            bio: "Co-Lead Step into Vision \nCreator of LALO Immersive \n\nPaolo V is a product design leader, Apple immersive filmmaker, and creative technologist who codes, shaping thoughtful, human-centered experiences from vision to execution.\n\nHe holds an MFA from Parsons School of Design and a BS in Computer Science from Ateneo, with certifications in project management. He leads with imagination, clarity, and uncommon sense, building alongside cross-functional teams to create products that balance user needs, technical realities, and business goals. Known for accountability without control, Paolo drives outcomes through trust, collaboration, and shared purpose. He brings cultural tenacity to every project, protecting quality and user experience, while acting as a connector and team catalyst for the people around him.\n\nOutside of product, he is a professional photographer with 25 years behind the lens and a musician who plays piano, guitar, drums, and occasionally violin. When he is not building or composing, he is often cooking something slowly or walking his dog, thinking about how small details become the things people trust and remember.",
            roles: ["Designer", "Videographer", "Artist"],
            interests: [.design, .video, .photo],
            accentIndex: 6,
            isContributor: true,
            links: [
                .init("Instagram", "http://instagram.com/itspaolopv"),
                .init("LinkedIn", "https://www.linkedin.com/in/paolopv/"),
                .init("Website", "https://paolopv.com/"),
                .init("Soundcloud", "https://soundcloud.com/itspaolopv")
            ]),
        Member(id: "prototype-29", name: "Sol Rowan",
            title: "Documentary Editor",
            headshot: "Headshot11",
            bio: "I like the pause between a question and its answer.",
            roles: ["Videographer"],
            interests: [.video, .photo, .audio],
            accentIndex: 1),
        Member(id: "credit-rich-fallat", name: "Rich Fallat",
            title: "Developer, Artist, Designer",
            headshot: "Contributor-rich-fallat-27",
            company: "Gravitas Discover",
            bio: "I've been a computer graphics artist for 20 years at places such as Sony Pictures Imageworks, Rhythm & Hues Studios, The Mill, and Walt Disney Animation Studios. I've been developing for Apple Vision Pro since 2025. I studied information and communication technology at University of Denver and develop computer graphics tooling apps professionally.",
            roles: ["Developer", "Artist", "Designer"],
            interests: [.code, .model, .design],
            accentIndex: 0,
            isContributor: true,
            links: [
                .init("Social Links and Github", "https://linktr.ee/gravitasdiscover"),
                .init("Gravitas Discover Web Site", "https://gravitasdiscover.com/")
            ],
            apps: [
                .init("Gravitas Dark Matter", "https://apps.apple.com/us/app/gravitas-dark-matter/id6749031598", kind: .appStore, notes: "Eye Gaze Shooter & Simulation"),
                .init("Gravitas Dream", "https://apps.apple.com/us/app/gravitas-dream/id6755915678", kind: .appStore, notes: "AI storyboard creator"),
                .init("Gravitas Album", "https://apps.apple.com/us/app/gravitas-album/id6756777777", kind: .appStore, notes: "Re-discover your camera roll"),
                .init("Gravitas Reader", "https://apps.apple.com/us/app/gravitas-reader/id6753228121", kind: .appStore, notes: "Spatial information operating system"),
                .init("Gravitas Threads", "https://apps.apple.com/us/app/gravitas-threads/id6752832284", kind: .appStore, notes: "Discover Reddit spatially"),
                .init("Gravitas Crunch", "https://testflight.apple.com/join/pqmbzjMa", kind: .testFlight, notes: "Personal research, feed radio")
            ]),
        Member(id: "prototype-9", name: "Mei",
            title: "Concept Artist",
            headshot: "Persona10",
            roles: ["Artist"],
            interests: [.model],
            accentIndex: 2),
        Member(id: "credit-rohid-jetha", name: "Rohid JETHA",
            title: "Developer and CEO of Devpool",
            headshot: "Contributor-rohid-jetha-26",
            company: "Devpool",
            bio: "CEO of Devpool, started as a web agency and now creating mobile, AI and VR apps.\nDeveloper for more than 12+ years.",
            roles: ["Developer"],
            interests: [.code, .gaming],
            accentIndex: 1,
            isContributor: true,
            links: [
                .init("Devpool (company website)", "https://devpool.fr/"),
                .init("My website", "https://rohidjetha.com")
            ],
            apps: [
                .init("Apps created by me", "https://devpool.fr/#labs", kind: .appCollection),
                .init("Apps for Vision Pro", "https://vision.devpool.fr", kind: .appCollection),
                .init("Party Games (most popular app for the Vision Pro)", "https://partygames.devpool.fr", kind: .productWebsite)
            ]),
        Member(id: "credit-rotem-cohen", name: "Rotem Cohen",
            title: "Developer",
            headshot: "Contributor-rotem-cohen-32",
            company: "Splash Software",
            bio: "Software developer since 2014 with a deep love for building things that feel right. Rotem sees app development as more than engineering — it's an artistic outlet where design, interaction, and code converge into experiences people actually enjoy using.\n\nWith extensive experience across mobile (Android + iOS) and web, Rotem has also built for cutting-edge platforms like Orion, Apple Vision Pro, and Quest.\n\nFor Vision Pro specifically Rotem has built Splash Reader, the first native app for comic book reading and is exploring reading comics in Mixed Reality - using panoramas, 3D shelves, environments and AI tools.",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 2,
            isContributor: true,
            apps: [
                .init("Splash Reader", "https://splashreader.com", kind: .productWebsite)
            ]),
        Member(id: "prototype-30", name: "Cleo Hart",
            title: "Creative Producer",
            headshot: "Headshot12",
            bio: "I bring illustrators and filmmakers together for short collaborations.",
            roles: ["Producer"],
            interests: [.audio],
            accentIndex: 2),
        Member(id: "credit-roz-mcnulty", name: "Roz McNulty",
            title: "Apple Vision Pro Developer and Spatial Filmmaker",
            headshot: "Contributor-roz-mcnulty-24",
            company: "Fashion Innovation Centre",
            bio: "Roz McNulty is the founder of the Fashion Innovation Centre (FIC) and a leader in spatial technology for fashion. Her work focuses on using immersive tools to improve sustainability, apparel review, and virtual showroom experiences. Roz and her team have developed spatial applications for Apple Vision Pro and recently produced a test film with a professional modern dance company using the Blackmagic URSA Cine Immersive camera. She is also the founder of Vancouver Spatials, a local Apple Vision Pro community that hosts bimonthly meetups.",
            roles: ["Developer", "Videographer", "Producer"],
            interests: [.code, .video],
            accentIndex: 3,
            isContributor: true,
            links: [
                .init("LinkedIn", "https://www.linkedin.com/in/rozmcnulty/"),
                .init("Website", "https://www.fashionic.ca/"),
                .init("Immersa Portfolio", "https://immersa.app/fic", notes: "Invite link for invite to immersive films on visionOS")
            ]),
        Member(id: "prototype-10", name: "Jamal",
            title: "Live Performance Producer",
            headshot: "Persona11",
            roles: ["Producer"],
            interests: [.audio, .video],
            accentIndex: 3),
        Member(id: "credit-sam-baumel", name: "Sam Baumel",
            title: "Creative Producer",
            headshot: "Contributor-sam-baumel-22",
            bio: "Sam Baumel is an immersive filmmaker, co-founder of Primary: News in Depth, and Adjunct Professor of New Technologies for Media Production at NYU Tisch. He collaborates with nonprofit organizations, brands, agencies, and artists to transform ideas into impactful, story-driven experiences.\n\nHis work explores how we translate a three-dimensional world into mediated experiences, from traditional cinema to spatial computing. By embracing the creative and technical possibilities of emerging media, Sam approaches each project as an opportunity to rethink how stories are framed, felt, and understood.",
            roles: ["Producer", "Videographer"],
            interests: [.video, .education],
            accentIndex: 4,
            isContributor: true,
            links: [
                .init("Portfolio", "https://www.sambaumel.com/")
            ]),
        Member(id: "prototype-31", name: "Ira Bell",
            title: "Audio Developer",
            headshot: "Headshot13",
            bio: "I experiment with locating a voice in a crowded virtual room.",
            roles: ["Developer"],
            interests: [.code, .education],
            accentIndex: 3),
        Member(id: "credit-tim-mitra", name: "Tim Mitra",
            headshot: "Contributor-tim-mitra-13",
            company: "iT Guy Technologies",
            bio: "Tim is a mobile app developer, podcaster and blogger based in Toronto, Canada. Tim is an expert in various programming languages, frameworks, and technologies, with a particular focus on iOS, visionOS and macOS development. Tim is also a content creator, instructor and tech editor at Kodeco. Tim is the host of the popular podcast \"More Than Just Code\", which covers a wide range of topics related to software development and technology.",
            roles: ["Developer"],
            interests: [.code, .audio, .education],
            accentIndex: 5,
            isContributor: true),
        Member(id: "credit-tom-krikorian", name: "Tom Krikorian",
            title: "Co-Founder",
            headshot: "Contributor-tom-krikorian-19",
            company: "Meije",
            bio: "More than 10 years of experience in Spatial Computing! Mainly building apps and experiences for enterprises.",
            roles: ["Developer"],
            interests: [.code],
            accentIndex: 6,
            isContributor: true,
            links: [
                .init("LinkedIn", "https://www.linkedin.com/in/tomkrikorian/"),
                .init("X.com", "https://x.com/tom_krikorian")
            ])
    ]
}
