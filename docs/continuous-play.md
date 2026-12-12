
# Continuous Play Mode

## Phasing

- **Phase 1 — Endless**: automatic back-to-back play with style shifts. Each song is fully fresh. ✅ Built.
- **Phase 2 — Evolve**: within-song evolution passes and between-song continuity. ✅ Built.

---

## Phase 1: Endless Mode

### What it does

Zudio plays songs one after another without stopping. After each song it picks the next style automatically, pre-generates the next song in the background, and transitions through the natural Outro/Intro of adjacent songs.

Every transition is **full fresh** — no track copying, no evolution. Tempo and key reset to style defaults each time.

### Mode selector

A two-segment control placed **immediately below the transport controls**.

Segments (icon left of label):
- 🎵 **Song** — existing behaviour, unchanged
- ∞ **Endless** — continuous automatic play

Uses a custom button-pair control (not SwiftUI Picker) so SF Symbol icons render correctly on macOS. Blue active color matches the track effects buttons. Font and height match the Reset button.

When **Endless** is active, the style selector stays live and sets the style of the **next song only**. Tapping a style stores it as `endlessUserPick` and re-makes the pre-generated next song in that style; the playing song is untouched, and `selectedStyle` still describes it. The selector shows the pick, otherwise the playing style. `decideNextStyle()` moves the axis to the pick instead of rolling, updating the streak counters as if the rotation had chosen it, so the automatic rules continue from there. The pick is cleared when a song in that style starts, so the song after it is automatic again, and on any mode change or Reset. Generate with a pick pending makes that style at once. Every style picker and shortcut goes through `chooseStyle(_:)`. (Before 2.8 the selector dimmed and ignored taps in Endless.)

### Style continuum

The four styles sit on a fixed linear axis:

```
Ambient  ←→  Chill  ←→  Kosmic  ←→  Motorik
```

Movement is normally ±1 step, but the exact probabilities are **asymmetric per side** — tuned (2026) to hit a target style mix rather than a flat/symmetric split:

**Retune 2026-12-11 (current):** steady state about Ambient 26 / Chill 20 / Kosmic 28 / Motorik 25, because Ambient (Zen, Tomba, piano) became a favourite and Kosmic another. Ambient was structurally capped at Chill's share, so Kosmic and Motorik gained direct valves to Ambient; Motorik's step to Chill was cut to 10% so it returns mostly to Kosmic. Found by simulating the chain (exact stationary distribution, shift timing and pair-streak caps included).

- **Ambient**: 70% → Chill, 30% → Kosmic
- **Chill**: 95% → Ambient, 5% → Kosmic
- **Kosmic**: 85% → Motorik, 15% → Ambient (no step to Chill any more)
- **Motorik**: 75% → Kosmic, 10% → Chill, 15% → Ambient
- **Shift odds** (after song 1 / song 2 in a style; always after 3): Kosmic 40% / 60%, Ambient 20% / 40%, Chill and Motorik 30% / 50%.

The percentages in the paragraphs below describe the earlier tuning, including the claim that Ambient can never exceed Chill; both are superseded.

**Retune 2026-10-19:** Chill (with Soho) became much stronger, so the mix moved from Ambient 19.5 / Chill 24 / Kosmic 32 / Motorik 24.5 to roughly 21 / 27 / 28 / 24, found by simulating the chain with a search over the four valves. Chill is now fed mostly by Motorik's larger escape valve (40%); Kosmic's own inward step shrank to 10%. A side effect is shorter Kosmic/Motorik streaks (median 6 songs, down from 9; worst case still 14). The paragraphs below describe the earlier tuning and its reasoning; the figures in them are superseded by the list above.

**Matched escape valves:** an earlier version of this tuning gave Motorik no escape valve at all — it always stepped back to Kosmic. That hit an exact target percentage, but made Kosmic/Motorik a one-way trap only escapable via Kosmic's 17% roll: simulating the chain showed a median unbroken Kosmic/Motorik streak of 16 songs, with ~30% of streaks running 28+ songs. Restoring Motorik's valve roughly halves streak length (median ~9, ~11% running 28+ songs).

**Chill's forward valve:** the original symmetric design gave Chill a 50/50 split (Ambient or Kosmic). The first version of the 2026 retune removed that entirely — Chill always returned to Ambient — specifically so Ambient's share would land exactly equal to Chill's. That was a bigger change than a probability tweak; it deleted one of Chill's two transitions. Chill's forward valve to Kosmic has been restored, tuned small (8%) so the Ambient/Chill split stays close to the 22.5%/22.5% optimum (see below) while still giving Chill some two-way movement. An earlier version of this fix used 15%, which pushed the split out to ~20.7%/24.3% — noticeably further from optimum than desired, so it was dialed back.

This is a random walk, not a flat weight table, so the actual long-run frequency of each style is the *steady state* of that walk, not the numbers above directly. Simulating the underlying Markov chain (including the shift-timing rule and the pair-streak cap below) gives roughly:

- Ambient: ~21%
- Chill: ~27%
- Kosmic: ~28%
- Motorik: ~24%

(Slightly off the pure-valve target of 21.6%/23.4%/30%/25% — the pair-streak cap below nudges these a little, since it occasionally forces a crossing the probabilities alone wouldn't have chosen. Tighter caps push the split further from the pure-valve target; this is an expected, deliberate trade-off for tighter worst-case bounds.)

**A structural limit worth knowing:** Ambient can only ever be *reached* from Chill — no other transition leads to it — so Ambient's steady-state share can never exceed Chill's, no matter how the probabilities above are tuned. The reverse also holds while Kosmic=30%/Motorik=25% stay fixed: Chill's share can never go *below* 22.5% either. The two meet at exactly 22.5%/22.5% only when Chill's forward valve is 0%; any nonzero valve necessarily pushes Chill above, and Ambient below, that point — so "occasional forward motion" and "Ambient/Chill as close to equal as possible" are in direct tension, and the valve size is a dial between them.

**Pair-streak hard cap (2026):** the valves above only bound the *average* streak length, not the worst case. A probabilistic walk can occasionally get stuck in one pair of adjacent styles for a long time by chance — this was discovered when a real 34-song Endless session landed on ~50% Chill and under 12% combined Kosmic+Motorik, a ~1-in-25 outcome under the valve-only design. To bound the worst case directly: the engine now tracks how many consecutive songs have been confined to one pair — **Ambient+Chill** or **Kosmic+Motorik** — and once that count hits a cap, the *next* transition is forced across to the other pair regardless of the dice roll. The cap differs by pair: **8 songs for Ambient+Chill, 12 for Kosmic+Motorik** (smaller for the less-favored pair). This only ever intervenes in the rare tail case — simulated worst-case streaks are now bounded at 10 (Ambient+Chill) and 14 (Kosmic+Motorik).

*(Earlier revision of this doc described a simpler, fully symmetric design — 25% escape valve at both ends, 50/50 at both middle nodes — which gave a steady state of roughly Ambient 20% / Chill 30% / Kosmic 30% / Motorik 20%. That was changed because Chill was over-represented.)*

### When style shifts happen

No more than 3 consecutive songs in any one style. After the 3rd song, a shift is mandatory. A shift may also happen after the 1st or 2nd song (30% after song 1, 50% after song 2, 100% after song 3).

### Pre-generation timing

12 bars before the current song's Outro begins, pre-generate the next song on a background thread. The status log shows **"Up next: Style - Title"** at this moment — not at the transition. If the song is too short (< 16 bars), pre-generation triggers at playback start.

If the pre-gen wasn't ready when the song ends, a fallback generates synchronously with a brief gap and logs "Loading next song..." followed by "Up next" when ready.

### Transition

- Outgoing song plays its natural Outro to completion
- Incoming song plays its natural Intro

### Song history (both modes)

Zudio keeps a history of the last 10 generated songs. Each entry stores the seed, style, and title — enough to fully regenerate an identical song deterministically.

```swift
struct SongHistoryEntry {
    let seed:  UInt64
    let style: MusicStyle
    let title: String
}
private var songHistory: [SongHistoryEntry] = []   // index 0 = oldest, last = current
private let songHistoryLimit = 10
```

### ⏮ back button behaviour (both modes)

- **In bars 1 or 2** (currentBar < 2): if there is a previous entry in the history stack, pop it, regenerate that song from its seed and style, and begin playback from bar 1.
- **Past bar 2**: seek to bar 1 of the current song.
- If the history stack has no previous entry, do nothing.

### Transport controls in Endless mode

- **Generate**: restarts the stream fresh from the current style; resets history and style counters
- **Play / Stop**: normal
- **⏭ (skip)**: triggers next song transition immediately
- **⏮**: seeks to bar 1 if past bar 2; loads previous song if already in bars 1–2
- **⏩ / ⏪**: normal scrub

### Mode switching while playing

- **Endless → Song**: any pending next-song pick is dropped; current song finishes normally; no new song generated.
- **Song → Endless**: style axis syncs to the currently playing style; pre-gen starts immediately in the background; stream continues when current song ends.

### Status log

- `Up next     Kosmic - The Chromatic Elevator`  (logged ~12 bars before transition)
- `Rewind      Ambient - Weightless Drifting Shore`  (logged on ⏮ back)
- `Endless     Loading next song...`  (fallback only, when pre-gen wasn't ready in time)

---

## Implementation

### Files modified

- `Sources/Zudio/AppState.swift` — `PlayMode` enum; `SongHistoryEntry`; style-shift logic; pre-generation; ⏮ two-press behavior; mode-switch handling
- `Sources/Zudio/Playback/PlaybackEngine.swift` — `onApproachingEnd` callback (12-bar trigger); `onSongEndNaturally` callback
- `Sources/Zudio/UI/TopBarView.swift` — mode selector; style selector lock; ⏭ skip behavior

### Key design notes

- `preGenerateNextSong()` is always silent. The "Up next" log is only emitted by `onApproachingEnd` — either immediately if the next song is already ready, or when generation completes if it was still in progress.
- `shouldLogNextUpWhenReady` flag bridges the case where the approaching-end trigger fires before pre-gen finishes.
- `decideNextStyle()` is called at pre-gen time, advancing the style counter correctly before generation starts.

---

## Phase 2: Evolve (deferred)

To be implemented after Endless mode. Evolve mode stays within a single style for the entire session — if you start in Ambient, you hear only Ambient.

### Within-song evolution passes

Each song plays through **two evolution passes** before its Outro, then transitions to a freshly generated song. Drums and Bass are locked throughout both passes.

**Main body** — the A section of the song only, excluding Intro, Outro, B section, and any bridge. If the song has multiple sections (A, B, bridge), only A counts as the main body for pass length calculations.

**Pass 1** — play a section half as long as the main body (A section length ÷ 2), minimum 32 bars. If the A section is shorter than 64 bars, extend it to meet the 32-bar minimum. Lead 1 and Lead 2 are regenerated fresh. Pads, Rhythm, Texture unchanged.

**Pass 2** — play a section half as long as Pass 1's actual length (so roughly A ÷ 4, but correctly halving the clamped Pass 1 length), minimum 16 bars. Pads and Rhythm are regenerated fresh. Leads, Texture unchanged.

**Instruments** — each pass switches its fresh tracks to a different instrument, drawn from the substyle's own pick list (`instrumentPickPoolStatic`), never from the whole style pool. The Chill pool is the superset of base Chill, Soho and Blues, so the whole pool put Recorder, Flute and Synth Brass on Blues leads (fixed 2026-10-19). Chill's leads are written for their instrument's register, so pass 1 chooses the new Lead 1 and Lead 2 instruments before it is built and generates the leads for them; Lead 2 never takes Lead 1's instrument. At each switch playback restarts first and the instruments change after: on iOS a program change loads the patch synchronously on the main thread, and with the old order each pass waited behind the loads, an audible gap on iPhone only (fixed 2026-10-19).

**Songs with no intro** — a pass copies the body from its first bar, and a song with no intro opens on a cold-start pickup there: drums alone (Blues: half a bar of silence, then a fill; Soho: a drum bar), the band entering on the next downbeat. About half of Blues songs have no intro, and some Soho and base Chill songs. Replaying that bar dropped the whole band out at both Evolve points, so a pass plays the bar one chord cycle later in its place (`pickupStandInOffset`: 16 bars in a 16-bar blues, 4 or 16 in Soho), clipped at the bar line. The leads keep their own first bar (fixed 2026-10-19).

**Every song load starts a new Evolve session** — Generate, the Songs list, ⏮ / ⏭, the next Evolve song and opening a `.zudio` file. Opening a file once left the previous song's session running, and at the new song's outro Evolve played the previous song's pass 1, with its drums, bass and title (fixed 2026-10-19). The session starts after the playhead is back at bar 1, because a song whose playhead is already in its outro skips the passes.

**Pre-generation** — 12 bars before Pass 2 ends, generate the next song in the background. Show "Up next" in the status log at that moment (same as Endless).

**Outro + transition** — current song plays its Outro. If the incoming song's tempo differs, drift gradually toward it over the Outro bars (up to ±5 BPM total). If tempo drift proves too complex to implement cleanly in the step scheduler, snap to the new tempo at the Intro instead. Then the new song begins at its Intro.

Summary of what's locked vs. fresh per pass:

- Pass 1: Drums=Lock, Bass=Lock, Lead 1=Fresh, Lead 2=Fresh, Pads=Same, Rhythm=Same, Texture=Same
- Pass 2: Drums=Lock, Bass=Lock, Lead 1=Same, Lead 2=Same, Pads=Fresh, Rhythm=Fresh, Texture=Same

Locked tracks replay their exact existing MIDI event data — no regeneration needed.

### Between-song continuity

Evolve mode stays within the same style for the entire session. There are exactly **two in-song transitions** (Pass 1, Pass 2), then a new song is generated. Every new song uses:

- Same style
- Same mood (`moodOverride`)
- Key re-picked within the mood's normal range
- Tempo within ±5 BPM of the outgoing song (`tempoOverride`)

There is no alternating odd/even schedule — continuity is always maintained.

Mood and tempo are passed as `moodOverride` and `tempoOverride` into `SongGenerator`. Both are already first-class parameters — no new infrastructure needed.

### What mood controls

- **Dream** → 70% Dorian, 30% Aeolian
- **Deep** → 60% Aeolian, 40% Dorian
- **Bright** → 50% Dorian, 50% Mixolydian
- **Free** → 50% Ionian, 50% Mixolydian

Mood does not directly set key or tempo — those are re-picked fresh within style defaults each song.

### ⏮ back button in Evolve mode

- **Past bar 2**: seeks to bar 1 of the original song (before any evolution passes).
- **In bars 1–2**: goes back to the previous song in history (same two-press behaviour as Endless mode).

Evolve mode keeps a history of the last 10 songs played, identical in structure to Endless mode (`SongHistoryEntry` with seed, style, title). Individual evolution passes are not history entries — only full songs are tracked.

### Switching into Evolve mode

When the user switches to Evolve mid-song, the current song continues playing uninterrupted. Pass 1 and Pass 2 are inserted **before the Outro** — the Outro is pushed back and the two evolution passes play first. Nothing already in progress is interrupted or replaced.

If the Outro is already playing when Evolve is switched on, let it finish naturally. Pass 1 and Pass 2 then apply to the next generated song.

The mood and tempo of the currently playing song become the anchor for all subsequent songs in the session.

### Generate in Evolve mode

Starts a completely fresh song — mood, key, and tempo all re-picked freely from style defaults. Uses whichever style is currently selected in the style picker. Resets evolution state (pass counter, mood anchor, tempo anchor).

### Style selector in Evolve mode

The style selector remains **enabled** in Evolve mode. The active style reflects the currently evolving song, but the user can select a different style at any time. The new style takes effect on the next **Generate** — it does not interrupt the current evolving song.

### Implementation design: mid-song track replacement

This is the hardest new capability required by Evolve. The design below uses existing engine primitives wherever possible.

**How the current engine works (relevant parts)**

- `SongState.trackEvents: [[MIDIEvent]]` — one flat array of events per track, step indices are absolute from bar 0
- `buildStepEventMap(state:)` — iterates all tracks, builds `[Int: [(trackIndex, MIDIEvent)]]` keyed by step, then swaps it in atomically via `stepTimerQueue.sync`. This is already the hot-swap mechanism.
- `StepScheduler` — fires `onStep()` every 16th note; stops when `currentStep >= totalSteps`; `totalSteps` is fixed at init from `songState.frame.totalBars * 16`
- `setTempo(_ bpm:)` — already exists; stops the current scheduler and starts a new one from `currentStep` with the updated `secondsPerStep`. Tempo drift is achievable by calling this once per bar during the Outro.

**New engine method: `switchToPass(_ passState: SongState)`**

Called by AppState at the pass boundary. Does NOT reset audio effects, volumes, LFO, or fade state — the audio graph stays untouched.

```swift
func switchToPass(_ passState: SongState) {
    songState = passState
    approachingEndFired = false
    buildStepEventMap(state: passState)   // atomic swap via stepTimerQueue.sync
    allNotesOff()                         // silence any held notes cleanly
    currentStep = 0
    currentBar  = 0
    currentSchedulerID += 1
    let sched = StepScheduler(engine: self, songState: passState,
                              startStep: 0, schedulerID: currentSchedulerID)
    scheduler?.stop()
    scheduler = sched
    sched.start()
}
```

**Building the pass `SongState`**

AppState generates a `SongState` for each pass with `totalBars = passBars` and the same `frame` (tempo, key, mood) as the anchor song.

- **Fresh tracks** (Lead1/Lead2 on Pass 1; Pads/Rhythm on Pass 2): regenerate using the same style generators with a new seed. Events run from bar 0 to passBars.
- **Locked tracks** (Drums, Bass): copy events directly from the original `SongState` where `stepIndex < passBars * 16`. Since drum and bass patterns are already tiled repeating loops in the original, the first `passBars * 16` steps are exactly the right content — no special tiling logic needed.
- **Unchanged tracks** (Pads/Rhythm on Pass 1; Leads on Pass 2; Texture throughout): copy events from the original `SongState` the same way as locked tracks.

**Pre-generation trigger during passes**

The existing `onApproachingEnd` fires when `step >= outroSection.startBar * 16 - 192`. For pass states, set `structure.outroSection = nil` and instead use a new simpler trigger: fire `onApproachingPassEnd` when `step >= (passBars - 12) * 16`. AppState uses this to pre-generate the next song 12 bars before Pass 2 ends (identical timing to Endless mode).

**Tempo drift during Outro**

Use the existing `setTempo(_ bpm:)` called once per bar during the Outro. AppState calculates the per-bar BPM increment at the start of the Outro:

```swift
let barsInOutro   = outroLength          // bars remaining in Outro
let bpmDelta      = targetBPM - currentBPM   // capped to ±5
let bpmPerBar     = bpmDelta / Double(barsInOutro)
// Then on each bar callback during Outro:
playback.setTempo(Int((currentBPM + bpmPerBar * Double(barsSinceOutroStart)).rounded()))
```

If `bpmDelta` is 0 (tempos already match), nothing is called. This reuses the existing mechanism with no new engine code.

**New AppState state for Evolve**

```swift
private var evolvePass: Int = 0            // 0 = original song, 1 = pass 1, 2 = pass 2
private var evolveAnchorState: SongState?  // original song state for locked track extraction
private var evolveMoodAnchor: Mood?        // locked for the session
private var evolveTempoAnchor: Int = 0     // locked for the session
```

**Sequence of events**

1. User switches to Evolve → AppState notes `evolveAnchorState = currentSongState`, sets `evolveMoodAnchor`, `evolveTempoAnchor`; schedules pass 1 insertion before Outro
2. Song reaches Outro boundary → `playback.switchToPass(pass1State)` fired; `evolvePass = 1`
3. `onApproachingPassEnd` fires 12 bars before Pass 1 ends → pre-generate Pass 2 content
4. Pass 1 scheduler fires `onSongEnd` → `playback.switchToPass(pass2State)`; `evolvePass = 2`
5. `onApproachingPassEnd` fires 12 bars before Pass 2 ends → pre-generate next full song (same mood, ±5 BPM)
6. Pass 2 scheduler fires `onSongEnd` → play Outro of original, then transition to next song
7. Repeat from step 1 with the new song as anchor

### Additional UI (Phase 2)

- Three-state selector: **Song / Evolve / Endless**
- Style selector: enabled; shows current evolving style; change takes effect on next Generate
- Status log: "Up next  Ambient - Dark Honey" (same format as Endless)
- ⏭ in Evolve: skips current evolution pass, advances to next pass (or Outro if on Pass 2)

---
Copyright (c) 2026 Zack Urlocker
