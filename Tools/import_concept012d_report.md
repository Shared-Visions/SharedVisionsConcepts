# Concept012d contributor import

The JSON and CSV match across all 11 fields for 29 submissions. The roster includes 28 contributors, 22 matched portraits and 6 monograms. 22 prototype seats remain.

All 52 submitted URLs and 8 supplied link notes are retained. The original URL order lives in each profile’s source metadata.

## Reviewed decisions

- Excluded Testing Test (displayed as Joseph Simpson, images/joseph-simpson-11.jpeg). Known test submission sharing the legitimate contributor's display name.
- Byte-identical source images (SHA-256 `f32a6c681eb1d1c07d6331e586240244dbf3d870c7464e5b4093fddda26ce309`): images/joseph-simpson-11.jpeg, images/joseph-simpson-3.jpeg. Exact row metadata determines ownership.
- Monograms: Alan Moore, Ian Hamilton, Jimmy Balladares, Mel Randall, Mike Bundy, PaoloPV.
- All-only contributors: Clem, Ian Hamilton, Mike Bundy.
- Professional title supplied empty or as a placeholder (5): Clem, Florent Morin, Mike Bundy, Minji Lee, Tim Mitra.
- Company supplied empty or as a placeholder (9): Florent Morin, Ian Hamilton, Jimmy Balladares, Luca Ban, Minji Lee, Mo Sayyar, Om Chachad, PaoloPV, Sam Baumel.
- Biography supplied empty or as a placeholder (1): Mike Bundy.
- Submitted links supplied empty or as a placeholder (7): Alan Moore, Andrew Leitch, Jimmy Balladares, Mel Randall, Mike Bundy, Minji Lee, Tim Mitra.
- Joseph Simpson: approved visible profile (User-supplied Concept012d profile, baseline d6673ff.) with original submission retained.
- Mathew Spendlove: Website carries a contributor-supplied placeholder note.
- Mike Bundy: suppressed empty or placeholder creditRole, bio in the visible profile. Original values retained.
- Contributor identity keys derive from source names. Display names preserve the contributor’s spelling and casing.

## Visible destinations

- appCollection: 3.
- appStore: 6.
- link: 40.
- productWebsite: 3.
- testFlight: 1.

## Source fingerprints

- credits.json SHA-256: `b9d5c7b7aa8a712bde9e552c7573dd8d9ce05383bb7de0700f282412719ae8f9`
- credits.csv SHA-256: `66ac0e3faf5d230b4d04147e7885b631b828f7434825b72528a11322d1e43e5a`

## Updating the export

Missing or conflicting image references fall back to initials. Unlisted contributors and changed role evidence remain visible under All until their classifications are reviewed in import_concept012d_mappings.json. Professional credit text always comes from the submission or the documented Joseph override.

Review new product websites and app collections in appDestinations. Direct App Store and TestFlight URLs are classified by host and route. An ambiguous duplicate identity, shared portrait between retained contributors, CSV discrepancy or more than 50 valid contributors stops the import before bundled files change.

Run from the repository root with an export ZIP or extracted directory.

```sh
python3 Tools/import_concept012d.py "$HOME/Downloads/contributor-credits.zip"
```
