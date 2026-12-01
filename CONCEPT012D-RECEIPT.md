# Concept 012d · Shared Visions Community

Implemented December 1, 2026 from baseline `8bf11366e20a61a923fc822d0150e819e5ae4feb`. The FigJam connector was unavailable and the board returned HTTP 403. The supplied workshop transcription governed the implementation.

## Run

Open `SharedVisionsConcepts01.xcodeproj`, select the **SharedVisionsConcepts01** scheme and an Apple Vision Pro destination running visionOS 26.2 or later. Run, choose **Concept 012d – Shared Visions Community**, then **Open Concept**. The directory hides while the space is open. **Return to directory** is in the community filter header and remains available beside the restore control when the filters are closed. The sliders button in the header opens prototype tuning.

## What changed

| Feedback | Implementation |
| --- | --- |
| Documentary | A smoky, reflective sphere centers the exact invitation and Play control. Its default diameter is 0.54 m against 0.135 m for a member. The central region shares the documentary’s 1.3 m depth and the periphery wraps around the viewer. Play currently identifies a playback prototype. An approved target resource named `SharedVisionsDocumentary.mp4` enables the AVPlayer path. |
| Population | A local roster extends the original 20 identities with Joseph and 29 fictional adults. The five role counts are 13 developers, 10 designers, 10 artists, nine videographers and eight producers. Thirty records have distinct bundled portraits. Twenty use initials, including Joseph and two original persona renders of uncertain age. Profiles identify their source. |
| Gaze and selection | A grouped system hover effect reveals one to three interest symbols along the lower arc. Each billboard has one accessible button. The glass has no input target. A deliberate activation selects one member and keeps the accent ring visible when focus moves away. |
| Portrait alignment | In 012c, an inset under the scaled USDA attachment anchor and independent SwiftUI layer depth offsets displaced the image away from the sphere origin. In 012d the billboard and sphere share the same origin and parent. Selection scales the shell and portrait together. Vision cutouts, fallback crops and monograms share the same centered frame. |
| Profile | A bounded glass card expands from the selection. It shows name and professional title first, followed by available company, bio, links and apps. Joseph has the exact supplied copy and three native links. The body can scroll. Close clears selection. |
| Filters | All opens first. Five role chips fit on multiple rows under the requested heading. Each role gathers its members around the controls, with subdued and noninteractive background members. All restores each original seat. Changing roles clears the contextual profile. |
| Motion and cost | Obstacle-aware routes move the existing orbs across the dome. A single frame subscription adds small float offsets to authoritative positions. Reduce Motion snaps to destinations and suppresses floating. The 50 members and centerpiece reuse one sphere mesh, without per-member lights. Vision work is serialized, cancellable between requests and cached by asset. |

## Verification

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

## Files and content dependencies

- `SharedVisionsConcepts01/Concepts/Concept012d.swift` contains the concept and its private data, views and layout.
- `SharedVisionsConcepts01/App/Generated/ConceptRegistry.swift` was regenerated with `Tools/generate_concepts.swift`. It registers 012b, 012c and 012d consecutively. The historical concepts and shared roster match the baseline.
- `Tools/verify_concept012d.sh` is the repeatable verification harness. This receipt records the review and integration details.

Production still needs approved documentary media, permissioned portraits and verified member records. No unrelated film, URL or photograph stands in for them. The paired physical Vision Pro was unavailable. Eye-driven hover, optical transparency in real rooms, stereoscopic alignment, comfort and sustained device frame rate need a headset pass.
