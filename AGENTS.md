# Rockband Project Guidance

## Product Direction

This is a professional band chart / Nashville number chart app for iPad and iOS. The core artifact is not a decorative chord-card grid. It should feel like a real rehearsal/performance chart that musicians can read quickly on stage.

The chart model should treat every measure as an independent logical unit that can be copied, moved, edited, reordered, and assembled into sections and repeated groups.

## Nashville Number / Band Chart Ruler

This project must be judged as a band rehearsal chart system, not as a traditional staff-notation editor.

The primary job of the chart is to communicate rehearsal and performance decisions quickly:

- Global song context: key, tempo, meter, groove/style, title, and song-level notes.
- Arrangement structure: Intro, Verse, Chorus, Bridge, tags, endings, codas, stops, breaks, vamps, and repeats.
- Per-measure harmonic map: Nashville numbers or chord shorthand placed around the top measure line, not centered like decorative cards.
- Performance instructions: stops, kicks, pushes, holds, fills, hits, dynamics, tacet/break, cue text, repeat counts, and role-specific reminders.
- Role projection: drummer, bass, keys, guitar, vocal, MD, and full-band views should read the same master structure with different overlays.

Non-goals for the core editor:

- Do not optimize first for five-line staff notation, noteheads, stems, engraving, or classical score layout.
- Do not make the measure cell a generic card. It is a chart measure with paper-like line continuity and structured rehearsal metadata.
- Do not treat visual polish as correct unless the chart helps a working band answer: where are we, what chord/number, what section, what repeats, and what action happens here?

## Domain Rules

- Use music and band workflow knowledge when designing features.
- Prioritize professional readability over generic app decoration.
- Chords / Nashville numbers should visually live above or attached to the measure's top staff line, following the reference PDFs.
- Measure interiors are for performance information: cues, kicks, holds, breaks, stops, repeats, dynamics, role-specific notes, and arrangement instructions.
- A row commonly contains six measure cells. Horizontal staff lines may extend past cell boundaries; vertical lines may overrun top and bottom lines, matching paper chart conventions.
- Support future parent/child score logic: master score changes should be able to sync into role-specific child scores for drummer, keyboard, guitar, bass, vocals, and full band views.

## UI Direction

- Compare visual work against the provided PDF/image references, not against generic SwiftUI card layouts.
- The read/performance mode should resemble a clean chart page.
- Editing controls can be present, but they should not obscure which measure cell is being edited.
- Use iOS/iPadOS conventions, restrained controls, and clear edit/read mode separation.

## Engineering Direction

- Keep models semantically aligned with music concepts: Song, Section, Measure, Chord, Barline, RoleOverlay, and score operations.
- Prefer extending existing SwiftUI views and model types instead of replacing the project shape.
- Because this Xcode project uses `PBXFileSystemSynchronizedRootGroup`, new Swift files placed under the app source folders can be auto-discovered; do not edit the `.xcodeproj` unless inspection proves it is necessary.
- Do not introduce network/server synchronization until the local score model and editing loop are stable.

## Verification

After code changes, run an Xcode build when practical:

```bash
xcodebuild -project Rockband.xcodeproj -scheme Rockband -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -derivedDataPath .codex-derived-data build CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO
```

When changing UI, also install/launch in the simulator and capture screenshots when practical. If simulator interaction is blocked, report exactly what was verified and what still needs the user to inspect manually.

Clean temporary validation directories such as `.codex-derived-data`, `.verification`, or `.reference-study` after use unless they are needed for the next step.

## Collaboration

If the target is unclear, say so plainly. It is acceptable to say "我没理解这个音乐/产品目标" and then inspect the reference PDF, ask a narrow question, or propose a small visual experiment.

Do not claim the UI is correct until it has been compared against the reference.
