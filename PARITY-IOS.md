# iOS parity column

The iOS column for `core/shared/PARITY.md` (Android build 170). Kept here so status changes don't need the Android
chat to merge them. `done`, `part: <what is missing>`, `todo`, or `skip: <why>`.

## Dec 28 catch-up (core at Android build 458 and later)

Everything in the shared screens and the shared engine since Nov 28 came in with the pin: the Face and its skins, the
Live tab (Pool, Pedals, Vox), Sing, Beatbox, Snap, Force into key, Capture, the Dec 23 engine work (reverb, master bus,
throws), one picked look, the 10 sp floor, the design sweep (dark keys with a family stripe, bottom trays, writing
plates, one sheet title). Same code as Android; built and run on the Simulator, not yet seen or heard on a real iPhone.

| Row | iOS |
|---|---|
| Shares as M4A (MM-P245) | done in Swift (`MediaOut.m4a`, AVAudioFile AAC 160k); not yet played back on a phone |
| Share as a clip (MM-P246) | done in Swift (`MediaOut.clip`: H.264 through AVAssetWriter, the M4A joined without re-encoding); not yet made on a phone |
| Share this mess with its sounds, Save everything, Open a backup (MM-P244, P255) | shared code; `doCopyUri` copies a picked file in Swift |
| Command Center uploads and its key (MM-P248) | done: `httpSend` (URLSession, Hubbub's media API only), the key in the Keychain |
| Owner tools (MM-P247) | shown on a debug build or with `MMOwnerBuild` in Info.plist; hidden on a store build |
| What the FAQ's voice | done (`IosVoice`, the bundled voice clips) |
| Notes with no key (MM-P238) | done: with no GitHub key a note posts to Hubbub (`HubbubNotes`), as on Android |
| Crash and freeze reports that send themselves | todo |
| Live play through the pedals and Vox (Platform.liveMic) | todo: record-then-hear until a low-latency mic path is heard on a real iPhone |
| Hunt's live picture (Bench.listen), the mic's echo canceller switch | todo |
| Pull apart | skip: no splitter network on iPhone |
| Speaker check, Phone check | todo (the Phone check needs the speaker check) |

## Feature sections

Since iOS build 18 the screens are shared too (core/ui, the MessMachine framework): AppState and every Compose screen
run on iPhone, on the iPhone platform pieces in `ios/App/Platform/IosPlatform.swift`. These sections of PARITY.md are
**part** on iPhone: the same code, every tab, sheet and the perform row driven on the Simulator with screenshots
(iOS build 21), pads and Play measured making sound, not yet played on a real phone:

Layouts and looks, Top bar, Tabs, Play page, Bottom dock and More, Settings tray and Edit tray, FannyPack strips,
Perform row and side dock, Hold chords and scales and note repeat, Mute and drop, Loop strip, Synth page,
Seq page (Steps and Roll), Perform page, Sheets, Recording, Undo.

| Row | iOS |
|---|---|
| MIDI in | part: CoreMIDI over USB and Bluetooth (Apple's pairing screen behind the Bluetooth key), every source, parser ported line for line (running status, program change and pressure skipped, bend); events reach the stand-in tone. Pad and key mapping waits on the shared screens. |
| MIDI map | todo |
| MIDI file out | todo (engine) |
| Mic onto a pad, Workbench | part: the shared Workbench screens on `IosBench`, a port of Android's Workbench.kt: mic takes with Auto sample and Android's trim, imports, chops, saved edits, keys measured by the shared KeyFinder, all registered in the Library (`bn:` and `chop:`). Not yet tried with a real mic. |

## Android-only pieces

| Android piece | iOS |
|---|---|
| Low-latency output, lock-free ring, grow on clicks, shrink after 10 clean s | part: RemoteIO render callback reading the same ring design (`ios/Audio`), grows up to 3 blocks on clicks and shrinks after 10 clean s, 5 ms IO buffer asked for, interruptions, route changes (headphones out stops) and media reset handled. Test tone instead of the engine. Not yet measured on a real iPhone. |
| MIDI (android.media.midi) | part: see MIDI in |
| Background play with Stop | done: audio background mode, Now Playing entry with Stop and Pause |
| Notifications permission, reopen notice | skip: not needed on iOS |
| In-app update from GitHub releases | todo: TestFlight, needs Tyler's Apple Developer Program membership |
| Bug notes as GitHub issues | part: same title, body, marker and labels plus `ios`; with a key posts directly, else opens the filled-in page; Replies reads Claude's comments and the issue status back (same status words as Android). Send all as one bundle and the full Notes screen come with the shared screens. |
| Quick note speech | done: Say it in the note sheet (SFSpeechRecognizer, on the phone when it can), one tap to start, one to stop |
| Mic for mouth control and takes | part: mouth control feeds the shared MouthTracker at 16 kHz from MicIn; takes as above. Not yet tried with a real mic. |
| Pad buzz | done: UIImpactFeedbackGenerator on every pad hit (rigid for hard MIDI hits) |
| Lock pins the screen | skip: Guided Access is the user's own setting; no API |
| 60 Hz or Smooth screen | todo |
| Back button closes the top panel | skip: no back key; panels close with their X |
| Light status bar icons on light skins | todo (with skins) |
| Share sheet, open a mess file, import sounds | part: sharing (iOS share sheet), in-app import, opening a mess from Files, Mail or "Open in", and messmachine:// links, all through the shared screens and `IosApp` (iOS build 26). Opening from outside the app is not yet covered by a UI test. |
| Test tags, big test, phone test | part: accessibilityIdentifier uses Android's tags where a control exists (`pad-0`, `bar-play`, `bar-notes`); XCUITest drives the day-one screen with screenshots |

## Mess format

| Part | iOS |
|---|---|
| Top-level keys, clamps, kit loading, missing count, sel fallback | done |
| Loops: len, steps, notes, offs (a tick on a step becomes a hit) | done |
| motion, acc, chance, locks, edits, synths, padOpts | part: carried through unchanged for sounds on a pad; not interpreted until the shared engine reads them |
| v1 top-level steps, v2 `inst` notes, site files, qb: aliases | done |
| Pre-106 LFO filter move in padOpts | todo: lands with the shared engine's PadOpts |
| Missing sounds keep their pads, unknown top-level and per-loop keys carried, `v` above 3 flagged (build 172) | done (the pad's Missing label waits on the shared screens) |
| Writes `app: "ios"` | done |
| Sound packs (SE-17) | part: `IosPacks.swift`, a port of AndroidPacks (packs release, zip unpacked with every entry kept inside its folder, jar in Sounds); tested on zips, not yet against a real pack. Failures reach AppState's message, as on Android (@Throws, iOS build 26). |
