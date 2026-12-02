# Concept012e · Shared Visions Community — Spatial Refinement

Implemented December 3, 2026, by Jeffrey Berthiaume. Published comparison commit `9ae6c0592742d5c390a679811fa485fdcd3c0661`. Open **Concept 012e** from **Featured Concepts** or **All Concepts** in the Shared Visions directory. It is the only featured Concept 012 iteration. The earlier iterations are available under All Concepts.

The 18th Workshop page was inaccessible through the available tools. The supplied comments from Oliver Weidlich and Melissa Randall guided the work.

| Workshop feedback | Implementation |
| --- | --- |
| Set the centerpiece at eye height on entry | Apply one upright root transform using the first valid headset position and horizontal heading. All content and routes use the same scene-local coordinates. |
| Move the experience farther back | Start at 1.70 m with a 1.30–2.20 m **Viewing Distance** slider. The shared front plane and curved sides move together. |
| Make the community read as honeycomb | Fill 50 contiguous cells on a staggered hexagonal lattice. Leave deliberate openings for the documentary and controls. Role filters reuse the occupied cells and All restores the exact original assignment. |
| Put the info panel beside its bubble and make it larger | Place the measured, viewer-facing panel about 4 cm from the selected bubble in projection. Use a 580-point width, a 600-point height cap, larger type and controls, and intrinsic height for short profiles. |

## Entry and tuning

On Vision Pro, `ARKitSession` runs a `WorldTrackingProvider` and queries a tracked `DeviceAnchor` using `CACurrentMediaTime()`. The headset position approximates the viewer’s eye position. The root stays disabled during the initial pose wait, then translates to that position and rotates on the gravity-aligned vertical axis. After placement the root stays in world space. The provider can supply a current viewpoint when a profile opens and can be sampled deliberately through **Recenter** in Prototype tuning. Leaving the space cancels the pending placement and ends the session. After a 1.25-second pose wait following session startup, an unavailable pose uses the fixed 1.50 m default and forward heading. Recenter can retry tracking without moving a visible scene to the fallback. [Apple’s device-transform sample](https://developer.apple.com/documentation/visionos/placing-entities-using-head-and-device-transform)

The simulator uses fixed placement. A visionOS 26.5 run produced a tracked anchor whose position did not align with the rendered simulator camera. Debug simulator launches can specify `SV_012E_EYE_HEIGHT` to inject a height between 1.0 and 1.9 m. The injected position uses the same root placement as the physical path.

| Tuning | Default |
| --- | --- |
| Viewing distance | 1.70 m |
| Member diameter | 0.135 m at 1.35× bubble size |
| Documentary diameter | 0.540 m, fixed at 4× the member diameter across tuning values |
| Honeycomb pitch | 0.241 m horizontal, 0.209 m between rows |
| Field of view tuning | 160° maximum sweep at default |
| Glass opacity | 0.18 |
| Float | 1.5 mm horizontal and 2.5 mm vertical, disabled by Reduce Motion |
| Filter transition | 1.05 seconds with up to a 25% start stagger |

At 1.7 m the documentary subtends about 18° and a central member about 4.6°. At 1.3 m those same diameters subtend about 24° and 6.0°. The filter attachment fits within a 0.56 × 0.186 m rectangle. A maximum-height profile is approximately 0.43 × 0.44 m using the attachment’s points-to-metres scale. Actual placement reads the attachment bounds and uses the measured physical dimensions.

## Layout and profiles

Each row offsets alternate cells by half a pitch. Vertical spacing is pitch × √3 / 2. Occupancy grows through adjacent safe cells in a rounded silhouette, starting near the documentary and controls. The front ±23° share the documentary’s Z plane. Beyond that seam the lateral coordinate follows arc length on the curved surface, keeping default projected nearest-neighbor world spacing within 1 cm of the unfolded pitch. The same cells hold the interleaved contributor and prototype roster. Filtering reserves the cells nearest the controls for matching members, keeps the original seats for unaffected occupants where possible, and animates the existing entities through routes around the protected regions.

Selecting a member freezes their rendered position, including mid-transition. The selected ring stays visible when focus moves onto the profile. The panel takes the viewer-facing orientation sampled at selection, slightly closer to the viewer than its associated bubble. Candidate positions test horizontal sides first, then vertical and diagonal positions. The solver projects the selected sphere, documentary, filter corners and nearby members into the card’s plane. It considers panel-corner clipping in the current view, favors the side that masks fewer neighbors, and keeps the same placement until the card’s bounds or layout materially change. Closing resumes any interrupted route. The panel can locally cover neighboring portraits at dense seats.

The profile uses stronger name/title hierarchy, five-point biography line spacing, 52-point minimum link rows and 64 × 54 point paging buttons. The native scrolling area remains bounded and the accessibility paging actions are preserved. All contributor fields and portrait assets come from the original bundled data and assets. The roster still contains 28 contributors, 22 fictional members, 22 optimized contributor portraits, six contributor monograms and one Joseph Simpson.

## Verification

- `Tools/verify_concept012e.sh` runs production geometry and roster code on macOS. It passed 243 arrangements, 5,197 transitions, 10,746 settled profile placements and 2,455 profile placements in transit. The edge-to-edge acceptance range is 28–60 mm measured in the card plane. The observed range was 40.0–40.1 mm. The harness covers 1.0–1.9 m entry heights, changed headings, tilted input, stable root placement, the full tuning matrix, all five filters and exact restoration.
- All 30 ordered role/All changes were checked at each tuning combination. All 20,990 moving routes cleared the documentary and filter regions at the sampled positions. Settled bubbles are separated. During motion, routes can briefly cross one another. In the default All → Developer test, the stagger reduced the sample peak to 23 intersecting pairs across 41 frames.
- The unchanged `Tools/verify_concept012d.sh` passed 243 arrangements and 4,871 transitions. Git comparison confirmed the 012d source, verifier, roster JSON, importer and asset catalog match the published comparison commit.
- Xcode 27.2 built the Debug app for the existing visionOS 26.5 Apple Vision Pro simulator. The tracking calls also type-checked against the installed physical visionOS SDK at the 26.2 deployment target. The simulator showed a 50-member All arrangement, subdued and non-hittable nonmatches under Developer, 50 members on return to All, and a working Return to directory control.

## Local visual evidence

Captures and build evidence are in [artifacts/2026-12-03-concept012e-visionos/](artifacts/2026-12-03-concept012e-visionos/). The comparison uses the same Xcode version, simulator, living-room scene, and reset camera.

| Evidence | What it shows |
| --- | --- |
| `012d-forward.jpg`, `012e-forward.jpg` | The same forward view shows the smaller apparent documentary, more consistent row spacing, and visible Play and filter controls. |
| `012e-seated-injected.jpg`, `012e-standing-injected.jpg` | Simulator entries with 1.0 m and 1.9 m injected heights and a correspondingly repositioned simulator camera. |
| `012e-left-periphery.jpg`, `012e-right-periphery.jpg` | Looking around the same world-anchored arrangement. |
| `012d-joseph.jpg`, `012e-joseph-simpson.jpg`, `012e-amir-berenjian.jpg` | Baseline profile comparison and two enlarged cards beside their unobscured selected portraits near the documentary. |
| `012e-rich-fallat.jpg`, `012e-rich-page-1.jpg`, `012e-rich-page-2.jpg`, `012e-rich-scroll-gesture.jpg` | An outer member’s card, application links, and movement of the native viewport through both synthesized page taps and a scroll gesture. |
| `012e-rich-link-handoff.jpg` | Selecting Gravitas Crunch launched Safari via the contributor’s TestFlight link. The returned directory capture also shows the loaded “View Gravitas Crunch Beta” page in Safari. |
| `012e-alan-moore.jpg`, `012e-ellis-vale.jpg` | An incomplete contributor profile with a monogram and a short fictional profile. Both use a compact card. |
| `012e-developer.jpg`, `012e-restored-all.jpg`, `012e-filter-and-restore.mp4` | Gathering, dimmed nonmatches, and the return to the original layout. |
| `012e-directory-return.jpg`, `filter-test.log` | Return to the Shared Visions directory and the targeted simulator rerun. |

An independent review compared the rendered 012d and 012e captures and exercised the production geometry separately. It found the honeycomb immediately recognizable and the new profile association clear. Early captures revealed that a peripheral panel could clip and that too many routes crossed during gathering. The revision considers all four panel corners in the opening view and staggers the motion. The final aimed frames show complete Rich and Alan cards. The filter text is visually smaller at 1.7 m and stays readable in the native simulator capture.

Physical verification still needs a Vision Pro pass for tracking startup and Recenter in several seated and standing positions, comfortable angular size in passthrough, gaze focus and freehand pinch on Close, scrolling and paging, and sustained performance.

## Quiet Buoyancy

The documentary shell, invitation, and Play target share one translation parent in the original world-anchored scene. The frame update applies a fresh offset to the layout’s resting position. The shell keeps its approved scale and the invitation keeps its local position. Reduce Motion returns the parent to equilibrium and suspends the buoyancy clock. Resuming starts at equilibrium with a gradual seven-second ease-in.

The three-axis drift samples deterministic noise through a cubic B-spline with 12-second knot spacing. A gentle current starts 10–18 seconds into each 41-second window. Its direction, start, and 16–20-second duration vary between windows. A smooth envelope brings it back to zero. Ten minutes of production-code sampling at 60 Hz measured 1.59 mm mean displacement and a 2.94 mm peak. The conservative 5.5 mm allowance is included in layout clearance for the sphere, member routes, filter controls and profiles. The original orbit cells, routes, and four-to-one documentary diameter are retained.

The simulator comparison uses the same camera, with system Reduce Motion enabled for the stationary pass and disabled for the animated pass. Prototype Tuning retains its existing controls.

The matched native captures ran for 47 seconds each. Independent review sampled both full captures, visually inspected frames throughout, and tracked the Play button at native resolution. The animated Play button moved about 1.3 pixels horizontally and 3.3 pixels vertically peak to peak on the 3,840-pixel canvas. The stationary pass held it at equilibrium within a fraction of a pixel. The motion read as a slow suspension and the reviewer recommended keeping the amplitude. In simulator interaction testing the moving Play target opened the prototype and Done returned to the invitation.

The [45-second comparison](artifacts/2026-12-03-concept012e-quiet-buoyancy/quiet-buoyancy-comparison.mp4) and simulator logs are local QA evidence. Both host harnesses passed, including the expanded documentary clearance check across 20,990 routes. The previously observed brief bubble crossings during filter transitions remain within the approved behavior.
