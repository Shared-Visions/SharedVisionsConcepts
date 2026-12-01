# Concept 012d · Shared Visions Community

The original December 1, 2026 prototype was built from baseline `8bf11366e20a61a923fc822d0150e819e5ae4feb`. The FigJam connector was unavailable and the board returned HTTP 403. The supplied workshop transcription governed the implementation.

## Run

Open `SharedVisionsConcepts01.xcodeproj`, select the **SharedVisionsConcepts01** scheme and an Apple Vision Pro destination running visionOS 26.2 or later. Run, choose **Concept 012d – Shared Visions Community**, then **Open Concept**. The directory hides while the space is open. **Return to directory** is in the community filter header and remains available beside the restore control when the filters are closed. The sliders button in the header opens prototype tuning.

## Contributor integration · December 1, 2026

This content update builds on local commit `d6673ff`. The dome now contains **28 actual Shared Visions contributors and 22 existing fictional members**, plus the separate documentary. Both populations appear across the dome. Actual members use stable source-name IDs and their preferred display names. Fictional profiles retain their prototype designation.

| Import outcome | Result |
| --- | --- |
| Records | All 29 JSON submissions matched the CSV. The importer excluded the exact `Testing Test` submission displayed as Joseph Simpson. Its JPEG and legitimate Joseph's JPEG have identical SHA-256 hashes. |
| Biographies and provenance | Source biographies, titles, company fields, original image paths, ordered link labels, destinations and notes can be reconstructed from the bundled records. The only visible editorial override is Joseph’s approved profile. Placeholder text is hidden. City, province and country columns stay out of the bundle. |
| Photos | The 22 distinct supplied images totalled 39,497,708 bytes. ImageIO produced 5,787,666 bytes of app images, an 85.35% reduction. The importer applies orientation and retains transparency and native smaller dimensions. The longest edge is at most 1,024 pixels. The ZIP and original images stay outside the app. |
| Framing | All 22 optimized images decoded and produced native Vision masks in macOS testing. Source-to-mask visual review included the supplied illustrations and difficult backgrounds. Amir’s full-length photograph uses a reviewed head-and-shoulders display crop for both the lift and its fallback. Joseph’s portrait comes from `images/joseph-simpson-3.jpeg`. |
| Monograms | Alan Moore, Ian Hamilton, Jimmy Balladares, Mel Randall, Mike Bundy and PaoloPV have no supplied photograph. |
| Roles and interests | Filter membership can overlap. Among actual contributors, 18 match Developer, 11 Designer, five Artist, five Videographer and two Producer. Rich matches Developer, Artist and Designer. Andrew matches Designer, Videographer and Artist through his composition work. Roz matches Developer, Videographer and Producer. Each reviewed interest uses evidence from a credit, biography or application. |
| Incomplete credits | Clem, Florent Morin, Mike Bundy, Minji Lee and Tim Mitra have missing or placeholder titles. Florent, Minji and Tim have evidence for Developer in their biographies. Clem and Mike appear under All only. Ian Hamilton’s journalism credit also has no matching chip. Nine contributors omitted company and seven supplied no links. |
| Links and apps | All 52 supplied links and eight notes are retained. Joseph’s approved Project Graveyard link brings the visible total to 53. The 13 Apps entries comprise six App Store releases, one TestFlight beta, three product websites and three collections. Rich’s profile distinguishes five released Gravitas apps from the Crunch beta. Mathew’s temporary-site note stays visible. |

### Repeat the import

Run these commands from the repository root with the team export available locally.

```sh
python3 Tools/import_concept012d.py "$HOME/Downloads/contributor-credits.zip"
Tools/verify_concept012d.sh "$HOME/Downloads/contributor-credits.zip"
```

The importer accepts a ZIP or extracted directory and supports `--validate-only`. Review role and interest evidence, special portrait framing, link classifications and the Joseph override in `Tools/import_concept012d_mappings.json`. Generated profiles live in `SharedVisionsConcepts01/App/Generated/Concept012dContributors.json`. The generated import report lists missing fields and classifications needing review. Unknown contributors remain in All. The import rejects a roster above 50 before writing bundled files.

### Verification of the contributor build

The Debug app built with Xcode 27.2 and ran on the visionOS 26.5 simulator. The bundled JSON matched the generated resource byte-for-byte. Reimporting from the ZIP and an extracted directory produced identical output. The archive check independently compared each contributor’s saved biography, original credit fields, preferred name, links and portrait association.

The spatial harness passed **243 arrangements and 4,871 transitions** across 27 tuning combinations and five observer positions. With the new multi-role groups, it caught a selected-radius clearance failure at maximum bubble and documentary sizes with the narrowest field of view. Extra vertical clearance at large radii corrected it. The default layout passed its original bounds and the mixed-population check for central and peripheral seats.

The simulator exposed 50 distinct selectable member identities. The Developer filter disabled nonmatching Oliver Weidlich, and the Designer filter allowed his profile to open. Rich Fallat's long profile uses a bounded native scroll view with paging controls. Invoking the rendered paging buttons’ accessibility activation through the simulator debugger moved the viewport down through the biography, website links, App Store rows and final Gravitas Crunch TestFlight entry, and back up again. A visual review prompted higher-contrast link titles and notes. The captures show the actual rendered viewport at each position. XCTest's synthesized tap on the projected page control did not demonstrate the same movement.

Selecting Rich’s supplied Gravitas Discover Web Site opened Safari and loaded gravitasdiscover.com. Selecting Gravitas Crunch from the scrollable profile opened Apple’s TestFlight website in Safari and displayed “View Gravitas Crunch Beta”. Selecting Gravitas Dark Matter displayed its App Store for Vision listing in Safari. The checks ended at the destination pages. The archive check validates all URLs independently of network reachability.

Local captures are in `artifacts/2026-12-01-contributors-simulator/`. It includes Joseph Simpson, Jeffrey Berthiaume, Oliver Weidlich, Rich Fallat, Alan Moore’s monogram, the community overview and the portrait comparison sheet.

The physical headset was unavailable. Eye-driven focus, stereoscopic framing, comfort, legibility in real passthrough and sustained device performance still need a headset pass. Documentary media remains a separate production dependency.

## Original prototype at d6673ff

The following records the original design implementation and verification before the contributor export arrived.

| Feedback | Implementation |
| --- | --- |
| Documentary | A smoky, reflective sphere centers the exact invitation and Play control. Its default diameter is 0.54 m against 0.135 m for a member. The central region shares the documentary’s 1.3 m depth and the periphery wraps around the viewer. Play currently identifies a playback prototype. An approved target resource named `SharedVisionsDocumentary.mp4` enables the AVPlayer path. |
| Population | A local roster extends the original 20 identities with Joseph and 29 fictional adults. The five role counts are 13 developers, 10 designers, 10 artists, nine videographers and eight producers. Thirty records have distinct bundled portraits. Twenty use initials, including Joseph and two original persona renders of uncertain age. Profiles identify their source. |
| Gaze and selection | A grouped system hover effect reveals one to three interest symbols along the lower arc. Each billboard has one accessible button. The glass has no input target. A deliberate activation selects one member and keeps the accent ring visible when focus moves away. |
| Portrait alignment | In 012c, an inset under the scaled USDA attachment anchor and independent SwiftUI layer depth offsets displaced the image away from the sphere origin. In 012d the billboard and sphere share the same origin and parent. Selection scales the shell and portrait together. Vision cutouts, fallback crops and monograms share the same centered frame. |
| Profile | A bounded glass card expands from the selection. It shows name and professional title first, followed by available company, bio, links and apps. Joseph has the exact supplied copy and three native links. The body can scroll. Close clears selection. |
| Filters | All opens first. Five role chips fit on multiple rows under the requested heading. Each role gathers its members around the controls, with subdued and noninteractive background members. All restores each original seat. Changing roles clears the contextual profile. |
| Motion and cost | Obstacle-aware routes move the existing orbs across the dome. A single frame subscription adds small float offsets to authoritative positions. Reduce Motion snaps to destinations and suppresses floating. The 50 members and centerpiece reuse one sphere mesh, without per-member lights. Vision work is serialized, cancellable between requests and cached by asset. |

### Original verification

The actual app built in Debug with Xcode 27.2, targeting visionOS 26.2, and ran on an existing visionOS 26.5 Apple Vision Pro simulator (09969EDB-3A62-4562-92B2-BC47E11C202A). `Tools/verify_concept012d.sh` executes the production roster and layout on macOS. It exercises 27 tuning combinations, all five role groups, one- and 35-member groups, and repeated return to All. All 243 arrangements and 4,583 transitions passed. It checks identities, local assets, Joseph’s data, deterministic endpoints, separation and projected clearances from five viewer positions.

Independent implementation and simulator reviewers checked spatial usability, visual fidelity, resource handling and regression risk. The first simulator pass exposed the directory behind the translucent title and filters below the default view. The next pass confirmed a clear title and visible controls. Review also moved more photographic portraits into the initial field and softened the edge of the title treatment. A subsequent capture showed Joseph’s expanded profile extending beyond the default right edge. Its revised position keeps the outer edge at 34.3° in the Developer test case. A new simulator capture confirmed the full card, including Close, above the selected bubble.

The simulator exercised the directory, documentary prototype, Developer gathering, Joseph’s profile, link accessibility labels, Close and All. Local visual evidence is under `artifacts/2026-12-01-concept012d-simulator/`. The distributed 50-member field extends beyond a single forward view. Front, side, elevated and lowered captures show different portions of it. The Reduce Motion run produced identical decoded frames one second apart in a settled scene. After a return-to-directory regression was corrected, two entries in the same running process each exposed 50 distinct accessible member buttons with All selected. The explicit exit requests the directory window before dismissing the immersive space. A simulator focus capture shows one lower-edge interest icon on an unselected member. Physical gaze onset and dismissal still require a headset. The dark-room preset could not be confirmed. XCTest reported an invalid accessibility scene ID on a whole-application swipe; the automated run did not verify scrolling to Apps. The three destination URLs were checked by the harness and the link labels were exposed to accessibility. External browser and App Store handoff still need an end-to-end check.

| Local evidence in the dated simulator directory | Contents |
| --- | --- |
| `all-front.jpg`, `all-left.jpg`, `all-right.jpg`, `all-elevated.jpg`, `all-lowered.jpg` | Default composition, documentary treatment and off-axis portraits |
| `developer-gathered.jpg`, `joseph-profile-final.jpg`, `restored-all.jpg` | Role gathering, profile placement and persistent ring |
| `playback-prototype.jpg`, `reentered-all.jpg` | Play prototype and clean second entry |
| `interest-focus-detail.png` | Native-pixel crop of simulator focus on an unselected member |
| `community-discovery.mov` | Simulator recording of the filter and profile interaction |

### Original files and content dependencies

- `SharedVisionsConcepts01/Concepts/Concept012d.swift` contains the concept and its private data, views and layout.
- `SharedVisionsConcepts01/App/Generated/ConceptRegistry.swift` was regenerated with `Tools/generate_concepts.swift`. It registers 012b, 012c and 012d consecutively. The historical concepts and shared roster match the baseline.
- `Tools/verify_concept012d.sh` is the repeatable verification harness. This receipt records the review and integration details.

At this baseline, approved documentary media and production community records were pending. The contributor update above supplies the first 28 records.
