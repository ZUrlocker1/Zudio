// KosmicBassGenerator.swift — Kosmic bass generation
// Copyright (c) 2026 Zack Urlocker
// Implements KOS-BAS-001 through KOS-BAS-005 and KOS-RULE-17 (dual bass layers)
// KOS-RULE-06: bass range MIDI 40–55
// KOS-RULE-05: synth-bass patterns use velocity = 100 flat

import Foundation

struct KosmicBassGenerator {

    /// Space Rhythm rules the Pump is never drawn under: JMJ Dual-Rate, and the Octave Sequencer, about
    /// 10 notes a bar against the Pump's 12 (Zack, 2026-11-03: too busy with Lead 1 over them).
    static let spaceBusyRhythms: Set<String> = ["KOS-RTHM-005", "KOS-RTHM-016", "KOS-RTHM-017", "KOS-RTHM-018"]

    static func generate(
        frame: GlobalMusicalFrame,
        structure: SongStructure,
        tonalMap: TonalGovernanceMap,
        rng: inout SeededRNG,
        usedRuleIDs: inout Set<String>,
        forceRuleID: String? = nil,
        bassEvolutionBars: inout [Int],
        isKosmicDrift: Bool = false,
        isDriftDreamscape: Bool = false,
        driftVelocityBase: Int = 89,
        isKosmicSpace: Bool = false,
        spaceArrangement: KosmicSpaceArrangement? = nil,
        spaceBusyRhythm: Bool = false
    ) -> [MIDIEvent] {

        // Drift and Space use their own bass pools with new rules and adjusted weights
        let rules: [String]
        let weights: [Double]
        if isKosmicSpace {
            // KOS-BASS-019 Magnetic Fields Octave Pump is raised to 35% of the bass pool where a pump
            // may play (Zack, 2026-11-06: the busy-rhythm exclusion left it in about 7% of songs, and
            // he wanted 10-15%): KOS-BASS-018 Oxygene Falling Walk and KOS-BASS-020 Oxygene 8 Pump
            // 24% each, KOS-BASS-001 Berlin School drone 17%. Neither pump is drawn under the busy
            // Space rhythms in `spaceBusyRhythms`: the walk takes their share.
            // KOS-BASS-021 Magnetic Triad Walk (2026-11-06) joins at the average weight of the others in
            // each case, rescaled to sum to 1: 20% where a pump may play (the others 19.2, 19.2, 13.6,
            // 28), a third under a busy rhythm (walk 50, drone 16.7). As a sparse line it may play
            // under a busy rhythm.
            rules   = ["KOS-BASS-018", "KOS-BASS-020", "KOS-BASS-001", "KOS-BASS-019", "KOS-BASS-021"]
            weights = spaceBusyRhythm ? [0.50, 0.0, 1.0 / 6.0, 0.0, 1.0 / 3.0]
                                      : [0.192, 0.192, 0.136, 0.28, 0.20]
        } else if isKosmicDrift {
            if isDriftDreamscape {
                // Dreamscape forces Four-Bar Hold
                rules   = ["KOS-BASS-017"]
                weights = [1.00]
            } else {
                // Drift-exclusive (014/015/016/017) = 77%; shared = 23%
                rules   = ["KOS-BASS-014", "KOS-BASS-015", "KOS-BASS-016", "KOS-BASS-017",
                           "KOS-BASS-001", "KOS-BASS-004", "KOS-BASS-013"]
                weights = [0.22,           0.20,           0.18,           0.17,
                           0.10,           0.08,           0.05]
            }
        } else {
            rules   = ["KOS-BASS-001", "KOS-BASS-002", "KOS-BASS-003", "KOS-BASS-004", "KOS-BASS-000",
                       "KOS-BASS-008", "KOS-BASS-009", "KOS-BASS-010",
                       "KOS-BASS-011", "KOS-BASS-012", "KOS-BASS-013"]
            weights = [0.09,           0.07,          0.11,           0.09,           0.06,
                       0.08,           0.07,           0.11,
                       0.12,           0.07,           0.13]
        }

        let validForce = forceRuleID.flatMap { rules.contains($0) ? $0 : nil }
        let ruleID = validForce ?? rules[rng.weightedPick(weights)]

        // KOS-BASS-000 = truly absent bass in body sections (intro/outro still get a root note).
        // Always logged so the status shows "Bass absent in main section".
        // Blocks 006 and 007: no point layering over silence.
        let bassAbsent = ruleID == "KOS-BASS-000"
        usedRuleIDs.insert(ruleID)

        // KOS-BASS-006: staccato dual layer — blocked with KOS-BASS-004 (chromatic neighbour
        // clashes with staccato root) and KOS-BASS-010 (Moroder Pulse already fills off-beats).
        // KOS-BASS-008 (Hallogallo Lock) REQUIRES the dual layer — sounds thin without it.
        // Drift: excluded entirely — staccato off-beats clutter the spacious feel.
        //   Exception: KOS-BASS-008 still gets it since it sounds thin without it.
        // Space: excluded — KOS-BASS-018 is a complete figure and extra layers blur it.
        let canUseDualLayer = !bassAbsent && !isKosmicDrift && !isKosmicSpace
            && ruleID != "KOS-BASS-004" && ruleID != "KOS-BASS-010"
            && ruleID != "KOS-BASS-012" && ruleID != "KOS-BASS-013"
        let driftNeedsDual  = isKosmicDrift && ruleID == "KOS-BASS-008"
        let useDualLayer    = driftNeedsDual || (canUseDualLayer && (ruleID == "KOS-BASS-008" || rng.nextDouble() < 0.25))
        if useDualLayer { usedRuleIDs.insert("KOS-BASS-006") }

        // KOS-BASS-007: pulsating tremolo — excluded from Drift (rapid tremolo is anti-spacious).
        let usePulsatingLayer = !isKosmicDrift && !isKosmicSpace && !bassAbsent && !useDualLayer
            && ruleID != "KOS-BASS-004" && ruleID != "KOS-BASS-010"
            && ruleID != "KOS-BASS-012" && ruleID != "KOS-BASS-013"
            && rng.nextDouble() < 0.45
        if usePulsatingLayer { usedRuleIDs.insert("KOS-BASS-007") }

        // Precompute variation windows for static Kosmic rules (same logic as Motorik BassGenerator).
        // Fires for: every B section; every other A section that starts at or after bar 48.
        // KOS-BASS-008 uses middle-third body detection instead (computed below).
        // KOS-BASS-010 omitted: gating IS its variation; no discrete evolution events needed.
        let kosmicVariableRules: Set<String> = ["KOS-BASS-011", "KOS-BASS-012", "KOS-BASS-013"]
        var variationBars = Set<Int>()
        if kosmicVariableRules.contains(ruleID) {
            var aToggle = false
            for bar in 0..<frame.totalBars {
                guard let sec = structure.section(atBar: bar),
                      sec.label != .intro && sec.label != .outro,
                      sec.startBar == bar else { continue }
                if sec.label == .B {
                    for b in sec.startBar..<sec.endBar { variationBars.insert(b) }
                } else if sec.label == .A && sec.startBar >= 48 {
                    aToggle.toggle()
                    if aToggle { for b in sec.startBar..<sec.endBar { variationBars.insert(b) } }
                }
            }
        }

        // KOS-BASS-008: middle-third body evolution (same approach as KOS-BASS-003 pedalPulseBar).
        // Reliable even in songs with no B sections or short A sections.
        var cos008EvoStart = Int.max
        var cos008EvoEnd   = Int.max
        if ruleID == "KOS-BASS-008", let introSec = structure.introSection {
            let bodyStart  = introSec.endBar
            let outroStart = structure.outroSection?.startBar ?? frame.totalBars
            let bodyLen    = max(1, outroStart - bodyStart)
            if bodyLen >= 12 {
                cos008EvoStart = bodyStart + bodyLen / 3
                cos008EvoEnd   = bodyStart + (bodyLen * 2) / 3
            }
        }

        var wasInVariation = false

        // KOS-BASS-011: pre-select Autobahn sub-pattern per section / every 16 bars.
        // 0=Pattern D (sparse skeleton), 1=Pattern E (canonical full hook), 2=Pattern A (octave bounce), 3=Pattern F (sparse pairs)
        // Selection uses rng so it varies per song; switches fire at body-section boundaries and every 16 bars.
        var kos011Variant    = 0
        var kos011LastSwitch = -16

        // 4-bar window caching for articulation decisions.
        // Decisions are rolled once per 4-bar window and reused, so the bass feel is
        // stable for 4 bars at a time instead of changing every 1–2 bars.

        // KOS-BASS-002: articulation choices locked per 4-bar window
        var bass002WinIdx     = -1
        var bass002UseB7      = false
        var bass002DurChoice  = 0.0
        var bass002AttackStep = 0
        var bass002Velocity   = UInt8(96)
        var bass002UseApproach = false
        var bass002UseEcho    = false

        // KOS-BASS-006 (rhythmicBassLayer): hit pattern locked per 4-bar window
        var bass006WinIdx  = -1
        var bass006HitCount = 2
        var bass006Vels    = [UInt8](repeating: 84, count: 3)
        var bass006Durs    = [Int](repeating: 2, count: 3)

        // KOS-BASS-010: gate decisions locked per 4-bar window
        let moroderGateProbs: [Double] = [0.94, 0.82, 0.82, 0.65, 0.65, 0.70, 0.70, 0.94]
        var moroder4WinIdx = -1
        var modorerGates   = [Bool](repeating: true, count: 8)

        // KOS-BASS-016: BoC Loop — cell chosen once per song, evolves every 8 bars
        // Cell is an array of (scaleInterval, velocity) pairs; one note per beat.
        // shiftIdx: the current 8-bar cycle's variant, see bocLoopBar.
        var boc016Cell: [(Int, UInt8)] = []   // (semitone offset from root, velocity)
        var boc016ShiftIdx  = 0   // evolution variant: 0 plain, 1 fourth, 2 low fifth, 3 syncopated 2nd, 4 held root
        var boc016LastWin   = -1

        // KOS-BASS-014: evolution window (rolls every 8 bars)
        var smooth014VarType = 0
        var smooth014LastWin = -8

        // KOS-BASS-015: evolution window (rolls every 8 bars)
        // 0=normal, 1=colour (step-6 → b7/4th), 2=push (beat-3 root to step 9), 3=drop (step-6 omitted)
        var drift015VarType = 0
        var drift015LastWin = -8
        if ruleID == "KOS-BASS-016" {
            // Root → mode-2nd → root → 5th; Dorian 2nd = 2 semitones, 5th = 7 semitones.
            // bocLoopBar plays the 2nd as the minor 3rd where the key's 3rd above the root is minor.
            let second = 2  // major 2nd (Dorian has raised 2nd vs Aeolian)
            let fifth  = 7
            let vb     = UInt8(clamping: driftVelocityBase)
            boc016Cell = [(0, vb), (second, vb), (0, vb), (fifth, vb)]
        }

        let fallingWalk = ruleID == "KOS-BASS-018" ? oxygeneWalkDraws(rng: &rng) : nil
        // KOS-BASS-020: 30% of songs drop the b7 and pump bare octaves
        let pumpSeventh: Bool? = ruleID == "KOS-BASS-020" ? rng.nextDouble() >= 0.30 : nil
        let magneticPump = ruleID == "KOS-BASS-019" ? magneticPumpDraws(rng: &rng) : nil
        let triadWalk = ruleID == "KOS-BASS-021" ? magneticTriadDraws(rng: &rng) : nil
        // KOS-BASS-021 displaced bars: the half-bar shift, from an 8-bar point
        var triadShiftBars = Set<Int>()
        if let walk = triadWalk {
            let body = structure.sections.filter { $0.label == .A || $0.label == .B }
            let hasB = body.contains { $0.label == .B }
            for (i, sec) in body.enumerated() {
                switch walk.shift {
                case .bSections where hasB:
                    if sec.label == .B { triadShiftBars.formUnion(sec.startBar..<sec.endBar) }
                case .lastSection:
                    if i == body.count - 1, sec.lengthBars >= 8 {
                        triadShiftBars.formUnion((sec.startBar + 8)..<sec.endBar)
                    }
                default:
                    // The second half of each section of 16 bars or more, from an 8-bar point
                    if sec.lengthBars >= 16 {
                        triadShiftBars.formUnion((sec.startBar + sec.lengthBars / 16 * 8)..<sec.endBar)
                    }
                }
            }
        }
        // KOS-BASS-020 fifth-voicing bars: the turnaround of each 8-bar chord loop — a non-tonic window
        // that hands back to the tonic and ends on an 8-bar point of its section. In Oxygene 8 these are
        // the iv chord's 2 bars in every 8; here the Aeolian Cycle's iv, the Dorian Vamp's last window
        // and every second v of the Two-Chord Sway.
        var pumpFifthBars = Set<Int>()
        let firstBodyStart = structure.sections.first { $0.label == .A || $0.label == .B }?.startBar
        if pumpSeventh != nil || magneticPump != nil {
            let plan = structure.chordPlan
            for (i, window) in plan.enumerated() where window.chordRoot != "1" {
                guard let sec = structure.section(atBar: window.startBar),
                      sec.label == .A || sec.label == .B else { continue }
                let end = window.startBar + window.lengthBars
                let handsBack = i + 1 >= plan.count || plan[i + 1].chordRoot == "1"
                if handsBack && (end - sec.startBar) % 8 == 0 {
                    pumpFifthBars.formUnion(window.startBar..<end)
                }
            }
        }

        var events: [MIDIEvent] = []

        // For melody bridges, pick a bass rule that always produces an active pattern.
        // Excluded rules and reasons:
        //   001 (drone root — single whole note per bar, worst case)
        //   002 (root-fifth slow walk — 30-step hold across 2 bars = whole note × 2)
        //   003 (unevolved = 4 boring quarter-note root hits per bar)
        //   004 (Moroder drift — 14–30 step holds = whole notes)
        //   013 (sub-bass doublet — too sparse for a bridge part)
        // All included rules have max note duration ≤ 7 steps — no whole notes, no half-note ties.
        let bridgeMelodyBassRules = ["KOS-BASS-009", "KOS-BASS-010",
                                     "KOS-BASS-011", "KOS-BASS-012"]
        let bridgeMelodyBassRule = bridgeMelodyBassRules[rng.nextInt(upperBound: bridgeMelodyBassRules.count)]

        for bar in 0..<frame.totalBars {
            // Space: each bar's notes go onto the chord's scale as the bar is written.
            let barFirst = events.count
            defer { if isKosmicSpace { fitSpaceNotes(&events, from: barFirst, structure: structure, frame: frame) } }
            guard let section = structure.section(atBar: bar) else { continue }
            guard let entry = tonalMap.entry(atBar: bar) else { continue }
            let barStart = bar * 16

            // KOS-BASS-000: truly absent in body — no notes at all
            if bassAbsent && section.label != .intro && section.label != .outro { continue }

            // Intro: single sustained drone — no retriggers, no velocity ramp.
            // PlaybackEngine handles the volume fade 0→1.0 via boosts[kTrackBass].outputVolume.
            // Note 1: tonic root, full intro duration minus 2 steps.
            // Note 2 (4+ bar intros only): soft octave enters at bar 2 — one extra voice,
            //   no attack after that, pure harmonic build through the intro.
            if section.label == .intro {
                guard bar == section.startBar else { continue }
                let root      = bassRoot(entry: entry, frame: frame)
                let introSteps = (section.endBar - section.startBar) * 16
                events.append(MIDIEvent(stepIndex: barStart, note: root,
                                        velocity: 65, durationSteps: introSteps - 2))
                let introLen = section.endBar - section.startBar
                if introLen >= 4 {
                    let octaveNote = UInt8(min(127, Int(root) + 12))
                    let octaveStart = barStart + 32  // bar 2
                    let octaveDur   = introSteps - 32 - 2
                    if octaveDur > 0 {
                        events.append(MIDIEvent(stepIndex: octaveStart, note: octaveNote,
                                                velocity: 38, durationSteps: octaveDur))
                    }
                }
                continue
            }

            // Outro: single long note at body velocity — PlaybackEngine volume ramp handles fade-out.
            if section.label == .outro {
                guard bar == section.startBar else { continue }
                let root = bassRoot(entry: entry, frame: frame)
                let dur  = max(1, (section.endBar - section.startBar) * 16 - 1)
                events.append(MIDIEvent(stepIndex: barStart, note: root, velocity: 90, durationSteps: dur))
                continue
            }

            // Bridge A-1 (.bridge): ascending or descending walk across phases.
            // Direction: ascending 67% (startBar % 3 != 2), descending 33% — matches arpeggio/pads.
            // Phase pitch offsets — ascending: root→3rd→5th→oct; descending: oct→5th→3rd→root.
            // Pattern variant is chosen once per bridge (deterministic from startBar):
            //   V0 Root anchor   — phase note beat 1, root beat 3 (pedal-point feel)
            //   V1 Approach+land — chromatic approach → phase note → root (walking bass)
            //   V2 Synco push    — phase beat 1, syncopated push beat 2, root beat 3 (Kraftwerk)
            //   V3 Three-note    — root → passing → phase → root (most active figure)
            //   V4 Held + tail   — phase note held 6 steps, root staccato step 10 (spacious)
            if section.label == .bridge {
                let bridgeLen    = max(1, section.endBar - section.startBar)
                let barInBridge  = bar - section.startBar
                let phase        = min(3, barInBridge * 4 / bridgeLen)
                let ascending    = section.startBar % 3 != 2
                let root         = bassRoot(entry: entry, frame: frame)
                let rootInt      = Int(root)
                // Use mode-appropriate third: major 3rd in Ionian/Mixolydian, minor 3rd otherwise
                let thirdOff     = frame.mode.nearestInterval(4)
                let offsets      = ascending ? [0, thirdOff, 7, 12] : [12, 7, thirdOff, 0]
                let phaseNote    = UInt8(max(28, min(80, rootInt + offsets[phase])))
                let velBases     = ascending ? [75, 83, 91, 99] : [99, 91, 83, 75]
                let baseVel      = velBases[phase]
                let bassVariant  = (section.startBar / 2) % 5

                switch bassVariant {

                case 0:
                    // Root anchor: phase note on beat 1, root returns on beat 3.
                    // Pedal-point feel — the climbing note contrasts with the stable anchor.
                    events.append(MIDIEvent(stepIndex: barStart,     note: phaseNote, velocity: jitteredVelocity(baseVel,      rng: &rng), durationSteps: 3))
                    events.append(MIDIEvent(stepIndex: barStart + 8, note: root,      velocity: jitteredVelocity(baseVel - 14, rng: &rng), durationSteps: 3))

                case 1:
                    // Approach + land: chromatic approach note (1 semitone toward phase) → land.
                    // Ascending approaches from below; descending from above.
                    let appOffset  = ascending ? -1 : 1
                    let approach   = UInt8(max(28, min(80, rootInt + offsets[phase] + appOffset)))
                    events.append(MIDIEvent(stepIndex: barStart,      note: approach,  velocity: jitteredVelocity(baseVel - 10, range: 5, rng: &rng), durationSteps: 2))
                    events.append(MIDIEvent(stepIndex: barStart + 2,  note: phaseNote, velocity: jitteredVelocity(baseVel,      rng: &rng),            durationSteps: 4))
                    events.append(MIDIEvent(stepIndex: barStart + 8,  note: root,      velocity: jitteredVelocity(baseVel - 12, range: 5, rng: &rng), durationSteps: 3))

                case 2:
                    // Syncopated push: phase note beat 1, repeat on beat 2 (push), root beat 3.
                    // The repeated hit before beat 3 gives a mechanical Kraftwerk groove.
                    events.append(MIDIEvent(stepIndex: barStart,     note: phaseNote, velocity: jitteredVelocity(baseVel,      rng: &rng),            durationSteps: 3))
                    events.append(MIDIEvent(stepIndex: barStart + 4, note: phaseNote, velocity: jitteredVelocity(baseVel - 6,  range: 5, rng: &rng), durationSteps: 2))
                    events.append(MIDIEvent(stepIndex: barStart + 8, note: root,      velocity: jitteredVelocity(baseVel - 14, rng: &rng),            durationSteps: 3))

                case 3:
                    // Three-note pickup figure: root → passing → phase note → root echo.
                    // Passing tone is the semitone midpoint (min 1 step from root to avoid unison).
                    let rawMid   = offsets[phase] / 2
                    let midOff   = rawMid == 0 ? 1 : rawMid
                    let passing  = UInt8(max(28, min(80, rootInt + midOff)))
                    events.append(MIDIEvent(stepIndex: barStart,      note: root,      velocity: jitteredVelocity(baseVel - 10, range: 5, rng: &rng), durationSteps: 2))
                    events.append(MIDIEvent(stepIndex: barStart + 2,  note: passing,   velocity: jitteredVelocity(baseVel - 5,  range: 5, rng: &rng), durationSteps: 2))
                    events.append(MIDIEvent(stepIndex: barStart + 4,  note: phaseNote, velocity: jitteredVelocity(baseVel,      rng: &rng),            durationSteps: 3))
                    events.append(MIDIEvent(stepIndex: barStart + 8,  note: phaseNote, velocity: jitteredVelocity(baseVel - 6,  range: 5, rng: &rng), durationSteps: 3))
                    events.append(MIDIEvent(stepIndex: barStart + 12, note: root,      velocity: jitteredVelocity(baseVel - 16, range: 5, rng: &rng), durationSteps: 2))

                default:
                    // Held + tail: phase note held 6 steps, brief root staccato at step 10.
                    // Spacious and atmospheric — lets the escalating drums breathe.
                    events.append(MIDIEvent(stepIndex: barStart,      note: phaseNote, velocity: jitteredVelocity(baseVel,      rng: &rng),            durationSteps: 6))
                    events.append(MIDIEvent(stepIndex: barStart + 10, note: root,      velocity: jitteredVelocity(baseVel - 18, range: 5, rng: &rng), durationSteps: 2))
                }
                continue
            }

            // Bridge A-2 (.bridgeAlt): staccato double on hit bars (even), walking response on odd bars.
            // Hit bars (even): bass doubles the drum+pads hit — beat 1 staccato, then silent.
            // Response bars (odd): 2-note walking figure starting beat 3 — call-and-response texture.
            if section.label == .bridgeAlt {
                let bridgeBar = bar - section.startBar
                let root      = bassRoot(entry: entry, frame: frame)
                let rootPC    = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
                if bridgeBar % 2 == 0 {
                    // Double the synchronized hit — staccato, same step as drums
                    events.append(MIDIEvent(stepIndex: barStart, note: root, velocity: 95, durationSteps: 2))
                } else {
                    // 2-note scale walk from root: root → 2nd degree, starting beat 1
                    let intervals = frame.mode.intervals
                    let step2Int  = intervals.count > 1 ? intervals[1] : 2
                    let step2Midi = clampToRegister(36 + (rootPC + step2Int) % 12, low: 40, high: 55)
                    events.append(MIDIEvent(stepIndex: barStart,     note: root,              velocity: 85, durationSteps: 6))
                    events.append(MIDIEvent(stepIndex: barStart + 8, note: UInt8(step2Midi),  velocity: 78, durationSteps: 5))
                }
                continue
            }

            // Bridge B (.bridgeMelody): use a proper bass rule (picked once per song) rather than
            // a hardcoded root pulse. Adds variety and keeps the bridge musically interesting.
            if section.label == .bridgeMelody {
                events += primaryBassBar(ruleID: bridgeMelodyBassRule, barStart: barStart, bar: bar,
                                         entry: entry, frame: frame, rng: &rng,
                                         totalBars: frame.totalBars, isBody: true,
                                         structure: structure)
                continue
            }

            // KOS-BASS-018 Falling Walk and KOS-BASS-020 Pump, every body bar. Space has no bridges or
            // sub-layers. Both thin over the arrangement's bass stretches, whose edges are annotated as
            // "pattern evolving" through bassEvolutionBars, and both vary on the same bars: a turn in
            // the last bar before a new body section, a breath in the second bar of each 8.
            if fallingWalk != nil || pumpSeventh != nil || magneticPump != nil || triadWalk != nil {
                let thin = spaceArrangement?.bassThins(atBar: bar) == true
                if section.label == .A || section.label == .B,
                   thin != (spaceArrangement?.bassThins(atBar: bar - 1) == true) {
                    bassEvolutionBars.append(bar)
                }
                let next = structure.section(atBar: bar + 1)
                let turn = bar == section.endBar - 1 && (next?.label == .A || next?.label == .B)
                let breath = (bar - section.startBar) % 8 == 1
                if let walk = fallingWalk {
                    // A thin bar plays half the walk (steps 0, 6 and 12, held longer). The variation is
                    // lighter than the Pump's.
                    let variant: WalkVariant = turn ? .turn : breath ? .breath : .normal
                    events += oxygeneFallingWalkBar(barStart: barStart, bar: bar, entry: entry,
                                                    frame: frame, walk: walk, thin: thin, variant: variant)
                } else if let seventh = pumpSeventh {
                    // A thin bar drops the low hits. As the source does it, the Pump also takes the
                    // fifth voicing on the loop's turnaround and a late entry on the first bar of every
                    // body section after the first.
                    let variant: PumpVariant = turn ? .turn
                        : pumpFifthBars.contains(bar) ? .fifth
                        : breath ? .breath
                        : .normal
                    let lateEntry = bar == section.startBar && bar != firstBodyStart
                    events += oxygenePumpBar(barStart: barStart, entry: entry, frame: frame,
                                             seventh: seventh, thin: thin, variant: variant, lateEntry: lateEntry)
                } else if let pump = magneticPump {
                    // The Oxygene Pump's variations, and the eighths switch density over the last 8
                    // bars of a body section of 16 or more, a lift into the next.
                    let variant: PumpVariant = turn ? .turn
                        : pumpFifthBars.contains(bar) ? .fifth
                        : breath ? .breath
                        : .normal
                    events += magneticPumpBar(barStart: barStart, entry: entry, frame: frame, pump: pump,
                                              thin: thin, variant: variant,
                                              lateEntry: bar == section.startBar && bar != firstBodyStart,
                                              lift: section.lengthBars >= 16 && bar >= section.endBar - 8)
                } else if let walk = triadWalk {
                    // The displacement switches in and out at 8-bar points, so it is annotated as the
                    // bass pattern evolving, as the thin stretches are.
                    let shifted = triadShiftBars.contains(bar)
                    if shifted != triadShiftBars.contains(bar - 1), !bassEvolutionBars.contains(bar) {
                        bassEvolutionBars.append(bar)
                    }
                    let variant: TriadVariant = turn ? .turn
                        : (bar - section.startBar) % 8 == 7 ? .hold
                        : breath ? .breath
                        : .normal
                    events += magneticTriadBar(barStart: barStart, entry: entry, frame: frame, walk: walk,
                                               thin: thin, shifted: shifted,
                                               nextShifted: triadShiftBars.contains(bar + 1), variant: variant,
                                               lateEntry: bar == section.startBar && bar != firstBodyStart)
                }
                continue
            }

            // Sub-layer A: long harmonic anchor (KOS-RULE-17)
            let isBody = section.label != .intro && section.label != .outro
            let useVariation: Bool
            if ruleID == "KOS-BASS-008" {
                useVariation = bar >= cos008EvoStart && bar < cos008EvoEnd
            } else {
                useVariation = variationBars.contains(bar)
            }
            if isBody {
                if !wasInVariation && useVariation  { bassEvolutionBars.append(bar) }
                if wasInVariation  && !useVariation { bassEvolutionBars.append(bar) }
                wasInVariation = useVariation
            }
            // KOS-BASS-011: rotate sub-pattern at body section boundaries and every 16 bars
            if ruleID == "KOS-BASS-011" && isBody {
                let isNewBodySection = section.startBar == bar && !section.label.isBridge
                let bars16Elapsed    = (bar - kos011LastSwitch) >= 16
                if isNewBodySection || bars16Elapsed {
                    let r = rng.nextDouble()
                    kos011Variant    = r < 0.25 ? 0 : r < 0.60 ? 1 : 2
                    kos011LastSwitch = bar
                }
            }

            // Refresh 4-bar window caches when we cross a window boundary.
            let winIdx = bar / 4
            if ruleID == "KOS-BASS-002" && winIdx != bass002WinIdx {
                bass002WinIdx      = winIdx
                bass002UseB7       = rng.nextDouble() < 0.20
                bass002DurChoice   = rng.nextDouble()
                bass002AttackStep  = rng.nextDouble() < 0.30 ? 2 : 0
                bass002Velocity    = UInt8(88 + rng.nextInt(upperBound: 18))
                bass002UseApproach = rng.nextDouble() < 0.25
                bass002UseEcho     = rng.nextDouble() < 0.40
            }
            if useDualLayer && winIdx != bass006WinIdx {
                bass006WinIdx   = winIdx
                bass006HitCount = 2 + rng.nextInt(upperBound: 2)
                for i in 0..<3 {
                    bass006Vels[i] = UInt8(80 + rng.nextInt(upperBound: 9))
                    bass006Durs[i] = 2 + rng.nextInt(upperBound: 2)
                }
            }
            if ruleID == "KOS-BASS-010" && winIdx != moroder4WinIdx {
                moroder4WinIdx = winIdx
                modorerGates   = moroderGateProbs.map { rng.nextDouble() < $0 }
            }

            // KOS-BASS-014: roll evolution type every 8 bars
            // 0=normal, 1=color (beat-4 becomes b7/sus4), 2=syncopation (beat-2 shifted to step 5), 3=note drop (beat-3 silent)
            if ruleID == "KOS-BASS-014" {
                let win014 = bar / 8
                if win014 != smooth014LastWin {
                    smooth014LastWin = win014
                    let r = rng.nextDouble()
                    smooth014VarType = r < 0.35 ? 1 : r < 0.55 ? 2 : r < 0.75 ? 3 : 0
                }
            }

            // KOS-BASS-015: roll evolution type every 8 bars
            if ruleID == "KOS-BASS-015" {
                let win015 = bar / 8
                if win015 != drift015LastWin {
                    drift015LastWin = win015
                    let r = rng.nextDouble()
                    drift015VarType = r < 0.30 ? 1 : r < 0.45 ? 2 : r < 0.60 ? 3 : 0
                }
            }

            // KOS-BASS-016, 013 and 009: the figure evolves every 8 bars. The first 8-bar cycle of the song plays the
            // plain cell; every cycle after takes a variant different from the one before (the plain
            // cell comes back about one cycle in five), held for the 8 bars. A change in a body bar is
            // annotated as the bass pattern evolving. Zack, 2026-12-16: one note of change in 76 bars
            // was boring.
            if ruleID == "KOS-BASS-016" || ruleID == "KOS-BASS-013" || ruleID == "KOS-BASS-009" {
                let win = bar / 8
                if win != boc016LastWin {
                    boc016LastWin = win
                    let previous = boc016ShiftIdx
                    if win >= 1 {
                        var next = previous
                        while next == previous {
                            next = rng.nextDouble() < 0.20 ? 0 : 1 + rng.nextInt(upperBound: 4)
                        }
                        boc016ShiftIdx = next
                        if next != previous, section.label != .intro, section.label != .outro {
                            bassEvolutionBars.append(bar)
                        }
                    }
                }
            }

            events += primaryBassBar(ruleID: ruleID, barStart: barStart, bar: bar,
                                     sectionStartBar: section.startBar,
                                     entry: entry, frame: frame, rng: &rng,
                                     totalBars: frame.totalBars, isBody: isBody,
                                     structure: structure, useVariation: useVariation,
                                     kos011Variant: kos011Variant,
                                     bass002UseB7: bass002UseB7, bass002DurChoice: bass002DurChoice,
                                     bass002AttackStep: bass002AttackStep, bass002Velocity: bass002Velocity,
                                     bass002UseApproach: bass002UseApproach, bass002UseEcho: bass002UseEcho,
                                     modorerGates: modorerGates,
                                     driftVelocityBase: driftVelocityBase,
                                     boc016Cell: boc016Cell, boc016ShiftIdx: boc016ShiftIdx,
                                     smooth014VarType: smooth014VarType,
                                     drift015VarType: drift015VarType)

            // Sub-layer B: rhythmic staccato movement (KOS-RULE-17)
            if useDualLayer {
                events += rhythmicBassLayer(barStart: barStart, entry: entry, frame: frame,
                                            hitCount: bass006HitCount, vels: bass006Vels, durs: bass006Durs)
            }

            // Pulsating tremolo layer (KOS-RULE-23)
            // Suppressed when the primary bass rule sustains a non-chord-tone note long enough
            // to clash audibly with the tremolo's root/fifth.
            // KOS-BASS-002: when useB7=true and in upper phase (bar%8 >= 4), the b7 snaps to
            // the major 7th in Ionian modes (G→G# in A Ionian) — a semitone against the
            // tremolo root that lasts 22 steps (~2 seconds). Suppressed for the full upper window.
            // Note: approach notes (useApproach) are only 2 steps and cause no noticeable clash —
            // suppressing for an entire 4-bar window over a 2-step grace note is over-correction.
            if usePulsatingLayer {
                let bass002OnUpperPhase = bar % 8 >= 4
                let primaryOnPassingNote = ruleID == "KOS-BASS-002" &&
                    (bass002UseB7 && bass002OnUpperPhase)
                if !primaryOnPassingNote {
                    let bodyStartBar  = structure.introSection?.endBar ?? 0
                    let barInBody     = bar - bodyStartBar
                    let primaryFire   = bar % 4 == 0
                    let altFire       = barInBody >= 12 && bar % 4 == 2 && rng.nextDouble() < 0.30
                    if primaryFire || altFire {
                        events += pulsatingTremoloLayer(barStart: barStart, entry: entry, frame: frame,
                                                        barInBody: barInBody, rng: &rng)
                    }
                }
            }
        }

        // KOS-BASS-001 fifth-breath detection: the dual layer always provides root+fifth pitch
        // classes so the fingerprint detector in buildStepAnnotations can't see the transition.
        // Post-pass: compare the beat-1 note against the expected chord root; when the primary
        // drone switches to fifth (or back), record that bar explicitly.
        if ruleID == "KOS-BASS-001" {
            var prevEvenBarIsRoot: Bool? = nil
            for bar in stride(from: 0, to: frame.totalBars, by: 2) {
                guard let sec = structure.section(atBar: bar),
                      sec.label != .intro && sec.label != .outro,
                      let entry = tonalMap.entry(atBar: bar) else { continue }
                let barStart = bar * 16
                guard let beat1 = events.first(where: { $0.stepIndex == barStart }) else { continue }
                let expectedRoot = bassRoot(entry: entry, frame: frame)
                let isRoot = (beat1.note == expectedRoot)
                if let prev = prevEvenBarIsRoot, prev != isRoot {
                    bassEvolutionBars.append(bar)
                }
                prevEvenBarIsRoot = isRoot
            }
        }

        // KOS-BASS-011 Autobahn: fire evolution at every B-section entry and every 16 body bars.
        // The pattern is the same every bar, so the variationBars mechanism handles B-section
        // transitions; add extra fires every 16 bars so the log shows a sense of progression.
        if ruleID == "KOS-BASS-011" {
            var lastFireBar = -16
            for bar in 0..<frame.totalBars {
                guard let sec = structure.section(atBar: bar),
                      sec.label != .intro && sec.label != .outro else { continue }
                let isBEntry = sec.label == .B && sec.startBar == bar
                let is16Cycle = (bar - lastFireBar) >= 16
                guard isBEntry || (is16Cycle && bar % 16 == 0) else { continue }
                bassEvolutionBars.append(bar)
                lastFireBar = bar
            }
        }

        // Kosmic Space: the Berlin School drone is already sparse, so where the walk and the Pump thin
        // it drops out, and returns with the full beat under the closing fill (Zack, 2026-11-03). The
        // first drum stretch always takes the bass with it, so every drone song has one full drop.
        // Before the bridge pass, which reads B's first bass note. No draws.
        if isKosmicSpace, ruleID == "KOS-BASS-001", let arr = spaceArrangement, !arr.bassThins.isEmpty {
            events = silenceBars(events, arr.bassThins)
            for r in arr.bassThins { bassEvolutionBars += [r.lowerBound, r.upperBound] }
        }

        // Kosmic Space bridge: the breakdown holds the chord root an octave down, re-attacked every
        // 2 bars, under the breakdown's slower chords. The sequencer solo silences the bass after one
        // such root on its first bar, which marks the drop (Zack, 2026-11-03). Both end on a two-note
        // pickup on steps 12 and 14 of the last bar, walking up by scale step to the bass's first note
        // in B, under the drums' return fill. No draws.
        if isKosmicSpace, let bridge = spaceArrangement?.bridge {
            let pickupStart = bridge.pickupStep
            let returnBar = bridge.range.upperBound
            let target = events.filter { $0.stepIndex / 16 == returnBar }.min { $0.stepIndex < $1.stepIndex }
                .map { Int($0.note) }
                ?? tonalMap.entry(atBar: returnBar).map { Int(bassRoot(entry: $0, frame: frame)) }
            events = silenceBars(events, [bridge.range])
            let bridgeFirst = events.count
            let holdBars = bridge.kind == .breakdown
                ? Array(stride(from: bridge.range.lowerBound, to: bridge.range.upperBound, by: 2))
                : [bridge.range.lowerBound]
            for bar in holdBars {
                guard let entry = tonalMap.entry(atBar: bar) else { continue }
                events.append(MIDIEvent(stepIndex: bar * 16, note: bassRoot(entry: entry, frame: frame) - 12,
                                        velocity: 84, durationSteps: min(30, pickupStart - bar * 16)))
            }
            if let target {
                for (i, steps) in [-2, -1].enumerated() {
                    events.append(MIDIEvent(stepIndex: pickupStart + i * 2,
                                            note: UInt8(scaleStep(target, by: steps, scalePCs: frame.scalePCs)),
                                            velocity: UInt8(80 + i * 8), durationSteps: 2))
                }
            }
            fitSpaceNotes(&events, from: bridgeFirst, structure: structure, frame: frame)
            events.sort { $0.stepIndex < $1.stepIndex }
        }

        return events
    }

    // MARK: - KOS-BASS-018 Oxygene Falling Walk (Kosmic Space)
    // Oxygene 4 bass, both transcriptions (89 of 105 and 94 of 114 bars in the main pattern).
    // Six notes a bar, rhythm x...x.x...x.x.x. (steps 0, 4, 6, 10, 12, 14), chord tones above the
    // current root measured as octave, b7, octave, 5, b7, 5 — top, mid, top, low, mid, low — held
    // 4, 2, 4, 1, 2, 1 steps. Register MIDI 29–46, the top note an octave above the root.
    // Homage draws per song:
    //   falling set (top, mid, low) — octave/6th/5th 35%, octave/5th/3rd 35%, octave/b7/5th 30% (source)
    //   rhythm — the source 60%, or x.x.x.x...x.x.x. 40% (the second transcription's alternate)
    // Within song: in 1 bar of 8 the figure shifts up a step — 9th, octave and 6th in place of top,
    // mid and low (measured in 5 of 105 bars) — so it does not repeat for a whole song.

    struct OxygeneWalk {
        /// Scale steps above the root for top, mid and low.
        let steps: [Int]
        /// (step in bar, role 0 = top / 1 = mid / 2 = low, duration in steps)
        let hits: [(step: Int, role: Int, dur: Int)]
    }

    private static func oxygeneWalkDraws(rng: inout SeededRNG) -> OxygeneWalk {
        let sets: [(steps: [Int], name: String)] = [([7, 5, 4], "octave-6th-5th"),
                                                    ([7, 4, 2], "octave-5th-3rd"),
                                                    ([7, 6, 4], "octave-b7-5th")]
        let set = sets[rng.weightedPick([0.35, 0.35, 0.30])]
        let sourceRhythm = rng.nextDouble() < 0.60
        // The alternate rhythm has seven hits; its roles keep the same top-mid-low fall.
        let hits: [(step: Int, role: Int, dur: Int)] = sourceRhythm
            ? [(0, 0, 4), (4, 1, 2), (6, 0, 4), (10, 2, 1), (12, 1, 2), (14, 2, 1)]
            : [(0, 0, 2), (2, 1, 2), (4, 0, 2), (6, 1, 4), (10, 2, 2), (12, 1, 2), (14, 2, 1)]
        return OxygeneWalk(steps: set.steps, hits: hits)
    }

    // MARK: - KOS-BASS-020 Oxygene 8 Pump (Kosmic Space)
    // Oxygene 8 synth bass, 124 bars. Ten notes a bar, x.x.xx.xx.x.xx.x: the upper root on steps 0, 2,
    // 5, 8, 10 and 13, the low root an octave down with the b7 above it on steps 4, 7, 12 and 15.
    // Register: the upper root in MIDI 36–47. Homage draw per song: bare octaves, no b7, 30%.
    // A thin bar keeps only the upper hits.
    // Variation, measured over the source's 124 bars — the rhythm never changes except in the turn:
    //   fifth  (22 bars) — the upper hits become the 5th and octave, the low hits root and 4th; in the
    //                      source always on the iv chord, 2 bars in every 8
    //   breath (10 bars) — the last low hit, step 15, drops out; the second bar of each 8
    //   turn   (2 bars)  — x.x.xx.xx.x.x.xx, the low hits on 4, 7 and 12, then the 7th and the upper
    //                      root together on 15 leading into the next phrase; the 7th is the raised
    //                      leading tone on the tonic chord. Here the last bar before a new body section.
    //   late entry (2 bars) — the bar starts on step 2; here the first bar of each body section after
    //                      the first.

    enum PumpVariant { case normal, fifth, breath, turn }

    private static func oxygenePumpBar(
        barStart: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        seventh: Bool, thin: Bool, variant: PumpVariant = .normal, lateEntry: Bool = false
    ) -> [MIDIEvent] {
        let scalePCs = frame.scalePCs
        let rootPC = spaceChordRootPC(entry, frame: frame)
        let upper = clampToRegister(rootPC + 36, low: 36, high: 47)
        let low   = upper - 12
        let isTonic = rootPC == snapToScale(keySemitone(frame.key), scalePCs: scalePCs)
        let seventhNote = variant == .turn && isTonic ? upper - 1 : scaleStep(low, by: 6, scalePCs: scalePCs)

        let upperHits: [(step: Int, dur: Int)] = variant == .turn
            ? [(0, 1), (2, 2), (5, 2), (8, 1), (10, 2), (14, 1)]
            : [(0, 1), (2, 2), (5, 2), (8, 1), (10, 2), (13, 2)]
        let upperNotes = variant == .fifth ? [scaleStep(low, by: 4, scalePCs: scalePCs), upper] : [upper]
        var events: [MIDIEvent] = []
        for hit in upperHits where !(lateEntry && hit.step == 0) {
            for note in upperNotes {
                events.append(MIDIEvent(stepIndex: barStart + hit.step, note: UInt8(note),
                                        velocity: hit.step == 0 ? 96 : 88, durationSteps: hit.dur))
            }
        }
        guard !thin else { return events }

        // The turn and the breath have no low hit on step 15
        let lowSteps = variant == .turn || variant == .breath ? [4, 7, 12] : [4, 7, 12, 15]
        var lowNotes: [(note: Int, vel: UInt8)] = [(low, 84)]
        if variant == .fifth {
            if seventh { lowNotes.append((scaleStep(low, by: 3, scalePCs: scalePCs), 72)) }
        } else if seventh || variant == .turn {
            lowNotes.append((seventhNote, 72))
        }
        for step in lowSteps {
            for n in lowNotes {
                events.append(MIDIEvent(stepIndex: barStart + step, note: UInt8(n.note),
                                        velocity: n.vel, durationSteps: 1))
            }
        }
        if variant == .turn {
            // Step 15: the 7th and the upper root together, into the next phrase
            events.append(MIDIEvent(stepIndex: barStart + 15, note: UInt8(seventhNote), velocity: 76, durationSteps: 1))
            events.append(MIDIEvent(stepIndex: barStart + 15, note: UInt8(upper), velocity: 84, durationSteps: 1))
        }
        return events
    }

    // MARK: - KOS-BASS-019 Magnetic Fields Octave Pump (Kosmic Space)
    // The octave basses of Equinoxe and Magnetic Fields, one rule with three figures drawn per song:
    //   octave eighths (40%) — root and octave alternating on the 8ths (Equinoxe, Chronologie 2);
    //       30% of these songs run 16ths, as Magnetic Fields 4 and Arpegiator do
    //   octave pops (35%) — a root pedal on 16ths, x..xxxxxx..xxxxx, the octave on steps 4, 7, 12
    //       and 15 (Magnetic Fields 2)
    //   neighbour pedal (25%) — the octave and its lower neighbour, x..x.xxxx..x.xxx, the neighbour
    //       on steps 6 and 14 and the root on the downbeat (Magnetic Fields 1); the neighbour is a
    //       semitone below where the scale has one, else the scale step below
    // Root in MIDI 31–42, the octave above it. Variation over the song, as the Oxygene 8 Pump's: a
    // thin bar keeps the quarter notes, held; the fifth replaces the octave on the chord loop's
    // turnaround; a breath drops the last note in the second bar of each 8; a turn climbs root, 3rd,
    // 5th, octave on the last beat before a new body section; each body section after the first
    // enters late. The eighths also switch to 16ths (or back) over the last 8 bars of a long section.

    enum MagneticPumpKind { case eighths, pops, pedal }

    struct MagneticPump {
        let kind: MagneticPumpKind
        let sixteenths: Bool
    }

    private static func magneticPumpDraws(rng: inout SeededRNG) -> MagneticPump {
        let kind: MagneticPumpKind = [.eighths, .pops, .pedal][rng.weightedPick([0.40, 0.35, 0.25])]
        return MagneticPump(kind: kind, sixteenths: kind == .eighths && rng.nextDouble() < 0.30)
    }

    private static func magneticPumpBar(
        barStart: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame, pump: MagneticPump,
        thin: Bool, variant: PumpVariant, lateEntry: Bool, lift: Bool
    ) -> [MIDIEvent] {
        let scalePCs = frame.scalePCs
        let root = clampToRegister(spaceChordRootPC(entry, frame: frame) + 36, low: 31, high: 42)
        let octave = root + 12
        let upper = variant == .fifth ? scaleStep(root, by: 4, scalePCs: scalePCs) : octave
        // (step, note, duration)
        var hits: [(step: Int, note: Int, dur: Int)]
        switch pump.kind {
        case .eighths:
            hits = pump.sixteenths != lift
                ? (0..<16).map { ($0, $0 % 2 == 0 ? root : upper, 1) }
                : stride(from: 0, to: 16, by: 2).map { ($0, $0 % 4 == 0 ? root : upper, 2) }
        case .pops:
            hits = [0, 3, 4, 5, 6, 7, 8, 11, 12, 13, 14, 15].map { ($0, [4, 7, 12, 15].contains($0) ? upper : root, 1) }
        case .pedal:
            let neighbour = scalePCs.contains((octave + 11) % 12) ? octave - 1
                          : scaleStep(octave, by: -1, scalePCs: scalePCs)
            hits = [0, 3, 5, 6, 7, 8, 11, 13, 14, 15].map {
                ($0, $0 == 0 ? root : $0 == 6 || $0 == 14 ? neighbour : upper, 1)
            }
        }
        if thin {
            hits = hits.filter { $0.step % 4 == 0 }.map { ($0.step, $0.note, 4) }
        } else if variant == .breath {
            hits.removeLast()
        } else if variant == .turn {
            hits.removeAll { $0.step >= 12 }
            hits += [2, 4, 7].enumerated().map { (13 + $0.offset, scaleStep(root, by: $0.element, scalePCs: scalePCs), 1) }
            hits.insert((12, root, 1), at: hits.count - 3)
        }
        if lateEntry { hits.removeAll { $0.step == 0 } }
        return hits.map {
            MIDIEvent(stepIndex: barStart + $0.step, note: UInt8($0.note),
                      velocity: $0.step == 0 ? 96 : $0.step % 4 == 0 ? 88 : 80, durationSteps: $0.dur)
        }
    }

    // MARK: - KOS-BASS-021 Magnetic Triad Walk (Kosmic Space)
    // Magnetic Fields 5 bass: a slow triad in dotted quarters, root, 3rd and 5th on steps 0, 6 and 12
    // (6 + 6 + 4 steps), one chord a bar, about 3 notes a bar. In bars 32-49 the source displaces
    // it, the root on step 8 and the 3rd on 14 with the 5th falling on step 4, then returns. Here the
    // displaced bar keeps its own chord's tones: 5th on step 4, root on 8, 3rd on 14, each held to
    // the next. Root in MIDI 29-40. Sparse, so unlike the pumps it may play under a busy rhythm.
    // Homage draws per song:
    //   order — root, 3rd, 5th 45% (source), root, 5th, 3rd 30%, root, 5th, octave 25%
    //   shift — where the displacement plays: the B sections 40% (the second half of long sections
    //           when there is no B), the second half of each section of 16 bars or more 35%, or the
    //           last body section after its first 8 bars 25%
    // Variation over the song, as the Pumps: a thin bar holds the root; the last bar of each 8 holds
    // the root for the bar (source bar 24); a breath drops the last note in the second bar of each 8;
    // a turn climbs root, 3rd, 5th, octave before a new body section; each body section after the
    // first enters late, on step 6.

    enum TriadShift { case bSections, longSections, lastSection }
    enum TriadVariant { case normal, hold, breath, turn }

    struct MagneticTriad {
        let order: [Int]     // scale steps above the root
        let shift: TriadShift
    }

    private static func magneticTriadDraws(rng: inout SeededRNG) -> MagneticTriad {
        let order = [[0, 2, 4], [0, 4, 2], [0, 4, 7]][rng.weightedPick([0.45, 0.30, 0.25])]
        let shift: TriadShift = [.bSections, .longSections, .lastSection][rng.weightedPick([0.40, 0.35, 0.25])]
        return MagneticTriad(order: order, shift: shift)
    }

    private static func magneticTriadBar(
        barStart: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame, walk: MagneticTriad,
        thin: Bool, shifted: Bool, nextShifted: Bool, variant: TriadVariant, lateEntry: Bool
    ) -> [MIDIEvent] {
        let scalePCs = frame.scalePCs
        let root = clampToRegister(spaceChordRootPC(entry, frame: frame) + 36, low: 29, high: 40)
        let tones = walk.order.map { scaleStep(root, by: $0, scalePCs: scalePCs) }
        // (step, note, duration)
        var hits: [(step: Int, note: Int, dur: Int)]
        if thin || variant == .hold {
            hits = [(0, root, 16)]
        } else if variant == .turn {
            hits = [(0, root, 6), (6, tones[1], 4), (10, scaleStep(root, by: 4, scalePCs: scalePCs), 2), (12, root + 12, 4)]
        } else if shifted {
            // The 3rd on step 14 is held to the next displaced bar's step 4, or to the bar line
            hits = [(4, tones[2], 4), (8, tones[0], 6), (14, tones[1], nextShifted ? 6 : 2)]
        } else {
            hits = [(0, tones[0], 6), (6, tones[1], 6), (12, tones[2], 4)]
        }
        if variant == .breath && hits.count > 1 {
            hits.removeLast()
            hits[hits.count - 1].dur = 16 - hits[hits.count - 1].step
        }
        if lateEntry && hits.first?.step == 0 {
            if hits.count == 1 { hits[0] = (6, root, 10) } else { hits.removeFirst() }
        }
        return hits.map {
            MIDIEvent(stepIndex: barStart + $0.step, note: UInt8($0.note),
                      velocity: $0.step == 0 ? 96 : 88, durationSteps: $0.dur)
        }
    }

    // Walk variation (Zack, 2026-11-03: like the Pump, a little less). Deterministic, no draws:
    //   breath — the last short note, step 14, drops out
    //   turn   — step 14 plays the mid note instead of the low, lifting into the next section
    // The existing lift on the last bar of each 8 (9th, octave, 6th) still applies.
    enum WalkVariant { case normal, breath, turn }

    private static func oxygeneFallingWalkBar(
        barStart: Int, bar: Int, entry: TonalGovernanceEntry,
        frame: GlobalMusicalFrame, walk: OxygeneWalk, thin: Bool = false,
        variant: WalkVariant = .normal
    ) -> [MIDIEvent] {
        let scalePCs = frame.scalePCs
        // Root 23–34 puts the top note at 35–46; the 3rd set's lowest note can reach 26.
        let root  = clampToRegister(spaceChordRootPC(entry, frame: frame) + 24, low: 23, high: 34)
        // The lift (9th, octave, 6th) plays in the last bar of each 8; thin bars never lift.
        let degrees = walkDegrees(bar % 8 == 7 && !thin ? [8, 7, 5] : walk.steps, root: root,
                                  tones: entry.chordWindow.chordTones, scalePCs: scalePCs)
        if thin {
            // Half the walk, same pitches: the notes on steps 0, 6 and 12 (beat 1, the syncopated
            // anticipation of beat 2's off-beat, and beat 4), each held to the next. The short
            // notes on steps 2 to 4 and 10 to 14 drop out. Rhythm 6 + 6 + 4 steps.
            let lengths = [0: 6, 6: 6, 12: 4]
            return lengths.sorted { $0.key < $1.key }.compactMap { step, dur in
                guard let hit = walk.hits.first(where: { $0.step == step }) else { return nil }
                let note = scaleStep(root, by: degrees[hit.role], scalePCs: scalePCs)
                return MIDIEvent(stepIndex: barStart + step, note: UInt8(note),
                                 velocity: step == 0 ? 96 : 88, durationSteps: dur)
            }
        }
        return walk.hits.compactMap { hit in
            if hit.step == 14 && variant == .breath { return nil }
            let role = hit.step == 14 && variant == .turn ? 1 : hit.role
            let note = scaleStep(root, by: degrees[role], scalePCs: scalePCs)
            return MIDIEvent(stepIndex: barStart + hit.step, note: UInt8(note),
                             velocity: hit.step == 0 ? 96 : 88, durationSteps: hit.dur)
        }
    }

    /// The walk's top, mid and low degrees under this chord. The mid note (beats 2 and 4) and the
    /// lift bar's top note (beat 1) are held across a beat, so a semitone from a chord tone grates
    /// against the pads: the 6th set's b6 over a minor chord's 5th, the b7 set's major 7th under a
    /// major chord's root, the lift's 9th under a minor 3rd. The mid note then takes the other of
    /// 6th and 7th, and the lift's 9th becomes the 10th, so the fall and the rhythm stay as drawn.
    private static func walkDegrees(_ steps: [Int], root: Int, tones: Set<Int>,
                                    scalePCs: Set<Int>) -> [Int] {
        func rubs(_ degree: Int) -> Bool {
            Clearance.rubsChord(scaleStep(root, by: degree, scalePCs: scalePCs), tones)
        }
        var d = steps
        if d[1] == 5 || d[1] == 6, rubs(d[1]), !rubs(11 - d[1]) { d[1] = 11 - d[1] }
        if d[0] == 8, rubs(8) { d[0] = 9 }
        return d
    }

    // MARK: - Primary bass (Sub-layer A)

    private static func primaryBassBar(
        ruleID: String, barStart: Int, bar: Int, sectionStartBar: Int = 0,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        rng: inout SeededRNG, totalBars: Int, isBody: Bool,
        structure: SongStructure, useVariation: Bool = false,
        kos011Variant: Int = 0,
        // Pre-committed 4-bar window decisions
        bass002UseB7: Bool = false, bass002DurChoice: Double = 0.5,
        bass002AttackStep: Int = 0, bass002Velocity: UInt8 = 96,
        bass002UseApproach: Bool = false, bass002UseEcho: Bool = false,
        modorerGates: [Bool] = [],
        // Drift-specific
        driftVelocityBase: Int = 89,
        boc016Cell: [(Int, UInt8)] = [],
        boc016ShiftIdx: Int = -1,
        smooth014VarType: Int = 0,
        drift015VarType: Int = 0
    ) -> [MIDIEvent] {
        switch ruleID {
        case "KOS-BASS-002": return rootFifthWalkBar(barStart: barStart, bar: bar, entry: entry, frame: frame,
                                                      useB7: bass002UseB7, durChoice: bass002DurChoice,
                                                      attackStep: bass002AttackStep, velocity: bass002Velocity,
                                                      useApproach: bass002UseApproach, useEcho: bass002UseEcho)
        case "KOS-BASS-003": return pedalPulseBar(barStart: barStart, bar: bar, entry: entry, frame: frame,
                                                   structure: structure, totalBars: totalBars, rng: &rng)
        case "KOS-BASS-004": return moroderDriftBar(barStart: barStart, bar: bar, entry: entry, frame: frame)
        case "KOS-BASS-000": return droneRootBar(barStart: barStart, bar: bar, entry: entry, frame: frame,
                                                  rng: &rng, totalBars: totalBars, isBody: false)
        case "KOS-BASS-008": return hallogalloLockBar(barStart: barStart, bar: bar, entry: entry,
                                                       frame: frame, useVariation: useVariation)
        case "KOS-BASS-009": return crawlingWalkBar(barStart: barStart, bar: bar, entry: entry, frame: frame,
                                                  variant: boc016ShiftIdx)
        case "KOS-BASS-010": return moroderPulseBar(barStart: barStart, entry: entry, frame: frame,
                                                     useVariation: useVariation, gates: modorerGates)
        case "KOS-BASS-011": return kraftwerkAutobahnBar(barStart: barStart, bar: bar, entry: entry,
                                                          frame: frame, useVariation: useVariation,
                                                          subVariant: kos011Variant)
        case "KOS-BASS-012": return mccartneyPBWBar(barStart: barStart, bar: bar,
                                                     sectionStartBar: sectionStartBar,
                                                     entry: entry, frame: frame,
                                                     useVariation: useVariation, rng: &rng)
        case "KOS-BASS-013": return loscilSubBassPulseBar(barStart: barStart, bar: bar, entry: entry,
                                                           frame: frame, useVariation: useVariation,
                                                           rng: &rng, variant: boc016ShiftIdx)
        case "KOS-BASS-014": return smoothArpeggioBar(barStart: barStart, bar: bar, entry: entry,
                                                       frame: frame, velBase: driftVelocityBase,
                                                       useVariation: useVariation, varType: smooth014VarType)
        case "KOS-BASS-015": return driftGrooveBar(barStart: barStart, bar: bar, entry: entry,
                                                    frame: frame, velBase: driftVelocityBase,
                                                    useVariation: useVariation, varType: drift015VarType, rng: &rng)
        case "KOS-BASS-016": return bocLoopBar(barStart: barStart, bar: bar, entry: entry,
                                               frame: frame, cell: boc016Cell, variant: boc016ShiftIdx)
        case "KOS-BASS-017": return fourBarHoldBar(barStart: barStart, bar: bar, entry: entry,
                                                    frame: frame, velBase: driftVelocityBase)
        default:
            // Only KOS-BASS-001 Drone Root lands here; any other ID is a rule this switch forgot,
            // so debug builds and tests stop rather than quietly playing it as a drone.
            assert(ruleID == "KOS-BASS-001", "Kosmic Bass rule \(ruleID) has no case")
            return droneRootBar(barStart: barStart, bar: bar, entry: entry, frame: frame,
                                rng: &rng, totalBars: totalBars, isBody: isBody)
        }
    }

    // MARK: - KOS-BAS-001: Drone Root
    // Root held 2 bars (32 steps), re-attacks every 2 bars.
    // Minor evolution: in body sections after bar 8, ~1-in-6 two-bar windows briefly
    // breathe to the fifth then return — authentic TD behaviour for shorter pieces.
    // The drone stays on root the vast majority of the time.

    private static func droneRootBar(
        barStart: Int, bar: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        rng: inout SeededRNG, totalBars: Int, isBody: Bool
    ) -> [MIDIEvent] {
        guard bar % 2 == 0 else { return [] }

        let windowIdx = bar / 4
        let nearEnd   = bar >= totalBars - 8
        let rootPC    = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let scalePCs  = frame.scalePCs
        let root      = bassRoot(entry: entry, frame: frame)

        // B: Breathing gap — 1 in 10 windows silent (~10%), body only.
        // Slot 2 of mod-10 cycle keeps it away from the fifth/b7 slots below.
        if isBody && windowIdx % 10 == 2 { return [] }

        // D+G: Note pitch selection — deterministic per window, body only past bar 8.
        // Mod-12 cycle assigns variety without RNG so pattern is seed-stable.
        //   slot 3:  fifth — characteristic Berlin School bass breath
        //   slot 7:  b7   — Dorian colour (Bb in C Dorian)
        //   slot 10: minor third — very rare colour note (50% chance, past bar 16)
        let note: UInt8
        if isBody && bar >= 8 && !nearEnd {
            switch windowIdx % 12 {
            case 3:
                let fifthPC = snapToScale((rootPC + 7) % 12, scalePCs: scalePCs)
                note = UInt8(clampToRegister(36 + fifthPC, low: 40, high: 55))
            case 7:
                let b7PC = snapToScale((rootPC + 10) % 12, scalePCs: scalePCs)
                note = UInt8(clampToRegister(36 + b7PC, low: 40, high: 55))
            case 10 where bar >= 16:
                // G: Minor third — rare colour, 50% chance when window qualifies
                if rng.nextDouble() < 0.50 {
                    let thirdPC = snapToScale((rootPC + 3) % 12, scalePCs: scalePCs)
                    note = UInt8(clampToRegister(36 + thirdPC, low: 40, high: 55))
                } else {
                    note = root
                }
            default:
                note = root
            }
        } else {
            note = root
        }

        // C: Duration variety — medium or full hold per window (no staccato).
        // Mod-4 cycle: 25% medium hold, 75% full sustain.
        let mainDur: Int
        switch windowIdx % 4 {
        case 0:   mainDur = 16   // medium hold — creates slight release before next attack
        default:  mainDur = 30   // full Berlin School sustain
        }

        // E: Sub-bass drop — every ~10th window drops an octave for one cycle.
        // Low register (MIDI 28–42) creates deep rumble; body only past bar 12.
        let useSubBass = isBody && bar >= 12 && !nearEnd && windowIdx % 10 == 7
        let finalNote: UInt8
        if useSubBass {
            let lowPC = Int(note) % 12
            finalNote = UInt8(clampToRegister(24 + lowPC, low: 28, high: 42))
        } else {
            finalNote = note
        }

        let vel: UInt8 = useSubBass ? 72 : 65   // sub-bass slightly louder to project
        return [MIDIEvent(stepIndex: barStart, note: finalNote, velocity: vel, durationSteps: mainDur)]
    }

    // MARK: - KOS-BAS-002: Root-Fifth Slow Walk
    // Root phase (bars 0–3 of 8-bar cycle) alternating with fifth/b7 phase (bars 4–7).
    // Attacks every 2 bars; probabilistic variations on articulation, timing, approach tones,
    // and a ghost echo within long holds to avoid the mechanical sustain feel.

    private static func rootFifthWalkBar(
        barStart: Int, bar: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        useB7: Bool, durChoice: Double, attackStep: Int, velocity: UInt8,
        useApproach: Bool, useEcho: Bool
    ) -> [MIDIEvent] {
        let cycle = bar % 8

        // Only attack on even bars of the cycle
        guard cycle % 2 == 0 else { return [] }

        let rootPC_rfw = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let sPCs_rfw   = frame.scalePCs
        func bassPC_rfw(_ interval: Int) -> UInt8 {
            let raw = (rootPC_rfw + interval) % 12
            let pc  = snapToScale(raw, scalePCs: sPCs_rfw)
            return UInt8(clampToRegister(36 + pc, low: 40, high: 55))
        }
        let root  = bassPC_rfw(0)
        // useB7: pre-committed for this 4-bar window (20% chance b7 instead of fifth)
        let upper = useB7 ? bassPC_rfw(10) : bassPC_rfw(7)
        let note  = cycle < 4 ? root : upper

        // Articulation: staccato (12 steps), medium (22 steps), full hold (30 steps)
        // durChoice pre-committed for this 4-bar window
        let mainDur: Int
        switch durChoice {
        case ..<0.25: mainDur = 12   // staccato — leaves a breath before next attack
        case ..<0.55: mainDur = 22   // medium hold
        default:      mainDur = 30   // original full hold
        }

        let vel = velocity   // pre-committed for this 4-bar window (88–105)

        var events: [MIDIEvent] = []

        // Optional approach tone: pre-committed for this 4-bar window
        if useApproach && attackStep >= 2 {
            let scaleIntervals = entry.sectionMode.intervals
            let notePc = Int(note) % 12
            // Find the scale interval just below notePc
            if let belowInterval = scaleIntervals.filter({ ($0 % 12) < notePc }).last {
                let approachPC  = belowInterval % 12
                var approachNote = Int(note) - (notePc - approachPC)
                if approachNote < 36 { approachNote += 12 }
                events.append(MIDIEvent(stepIndex: barStart,
                                        note: UInt8(approachNote),
                                        velocity: UInt8(vel - 20),
                                        durationSteps: 2))
            }
        }

        // Main note
        events.append(MIDIEvent(stepIndex: barStart + attackStep,
                                note: note, velocity: vel, durationSteps: mainDur))

        // Ghost echo: pre-committed for this 4-bar window
        if mainDur >= 22 && useEcho {
            let echoStep = attackStep + 8
            let echoEnd  = attackStep + mainDur
            if echoStep < echoEnd {
                events.append(MIDIEvent(stepIndex: barStart + echoStep,
                                        note: note,
                                        velocity: UInt8(Double(vel) * 0.60),
                                        durationSteps: echoEnd - echoStep))
            }
        }

        return events
    }

    // MARK: - KOS-BAS-003: Pedal Pulse with Mid-Song Evolution
    //
    // Evolution window: bars within the middle third of body sections.
    //   Intro + body_start … body_start + bodyLen/3  → plain pedal pulse
    //   body_start + bodyLen/3 … body_start + 2*bodyLen/3 → evolved pattern
    //   body_start + 2*bodyLen/3 … outro → devolve back (plain pulse)
    //
    // Evolved pattern (KOS-BASS-003-EVO):
    //   Beat 1  → root,  vel 100, dur 3 (anchor)
    //   Beat 1+ → fifth, vel 78,  dur 2 (syncopated off-beat push, step 2)
    //   Beat 2  → root,  vel 88,  dur 3
    //   Beat 3  → fifth, vel 95,  dur 3 (harmonic lift)
    //   Beat 3+ → third, vel 72,  dur 2 (passing tone, step 10)
    //   Beat 4  → root,  vel 88,  dur 3 (return)
    //
    // The fifth and third are derived via pitch-class to respect KOS-RULE-06 range.

    private static func pedalPulseBar(
        barStart: Int, bar: Int,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        structure: SongStructure, totalBars: Int,
        rng: inout SeededRNG
    ) -> [MIDIEvent] {
        let root = bassRoot(entry: entry, frame: frame)

        // Determine body boundaries
        guard let introSection = structure.introSection else {
            return pedalPulseSimple(barStart: barStart, root: root, fifth: nil,
                                    barInBody: 0, rng: &rng)
        }
        let bodyStart = introSection.endBar
        let outroStart = structure.outroSection?.startBar ?? totalBars
        let bodyLen = max(1, outroStart - bodyStart)

        let barInBody = bar - bodyStart
        let third1  = bodyLen / 3
        let third2  = (bodyLen * 2) / 3

        // When a B section exists, enrich throughout B; otherwise use middle-third fallback
        let shouldEvolve: Bool
        if structure.hasBSection {
            shouldEvolve = structure.inBSection(atBar: bar)
        } else {
            shouldEvolve = bodyLen >= 12 && barInBody >= third1 && barInBody < third2
        }

        if shouldEvolve {
            return pedalPulseEvolved(barStart: barStart, entry: entry, frame: frame, root: root, rng: &rng)
        }

        // Compute fifth for optional tonal variation in plain sections
        let rootPC  = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let fifthPC = (rootPC + 7) % 12
        let fifthMidi = clampToRegister(36 + fifthPC, low: 40, high: 55)

        return pedalPulseSimple(barStart: barStart, root: root, fifth: UInt8(fifthMidi),
                                barInBody: barInBody, rng: &rng)
    }

    // Plain pedal pulse — four-on-the-floor root pulse with TD-style breathing:
    // ~15% rest bars, ~10% half-time (beats 1+3 only), velocity wobble ±8.
    // After 12 bars in body: ~20% chance beats 2+4 use the fifth — subtle tonal lift
    // that breaks long monotone stretches without abandoning the pedal character.
    private static func pedalPulseSimple(
        barStart: Int, root: UInt8, fifth: UInt8?,
        barInBody: Int, rng: inout SeededRNG
    ) -> [MIDIEvent] {
        // Rest bar: ~15%
        if rng.nextDouble() < 0.15 { return [] }

        // After 12 bars on same root, occasionally alternate beats 2+4 to the fifth (~20%)
        let useFifthBeats = barInBody >= 12 && fifth != nil && rng.nextDouble() < 0.20

        let baseVels: [Int] = [100, 88, 95, 88]
        var events: [MIDIEvent] = []

        // Half-time bar: ~10% — play only beats 1 and 3
        let halfTime = rng.nextDouble() < 0.10
        let steps = halfTime ? [0, 8] : [0, 4, 8, 12]

        for (i, step) in steps.enumerated() {
            let beatIndex   = halfTime ? i * 2 : i   // map back to beat 0-3
            let isOffBeat   = beatIndex == 1 || beatIndex == 3
            let note        = useFifthBeats && isOffBeat ? fifth! : root
            let baseVel     = halfTime ? baseVels[i * 2] : baseVels[i]
            // Fifth beats play slightly softer — they're colour, not anchor
            let velBase     = useFifthBeats && isOffBeat ? baseVel - 10 : baseVel
            let wobble      = rng.nextInt(upperBound: 17) - 8   // ±8
            let vel         = UInt8(max(50, min(115, velBase + wobble)))
            events.append(MIDIEvent(stepIndex: barStart + step, note: note,
                                    velocity: vel, durationSteps: 3))
        }
        return events
    }

    // Evolved pedal pulse: adds fifth and minor-third passing tones between beats, with velocity wobble.
    private static func pedalPulseEvolved(
        barStart: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame, root: UInt8,
        rng: inout SeededRNG
    ) -> [MIDIEvent] {
        // Compute fifth and minor third via pitch-class (KOS-RULE-06: MIDI 40–55)
        let rootPC  = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let fifthPC = (rootPC + 7) % 12
        let thirdPC = (rootPC + frame.mode.nearestInterval(4)) % 12  // mode-appropriate third

        let fifth = UInt8(clampToRegister(36 + fifthPC, low: 40, high: 55))
        let third = UInt8(clampToRegister(36 + thirdPC, low: 40, high: 55))

        func wobble(_ base: Int) -> UInt8 {
            UInt8(max(50, min(115, base + rng.nextInt(upperBound: 13) - 6)))
        }

        return [
            // Beat 1: root anchor
            MIDIEvent(stepIndex: barStart,      note: root,  velocity: wobble(100), durationSteps: 3),
            // Beat 1 off-beat push: fifth syncopation (step 2 = 0.5 beat after beat 1)
            MIDIEvent(stepIndex: barStart + 2,  note: fifth, velocity: wobble(78),  durationSteps: 2),
            // Beat 2: root
            MIDIEvent(stepIndex: barStart + 4,  note: root,  velocity: wobble(88),  durationSteps: 3),
            // Beat 3: fifth harmonic lift
            MIDIEvent(stepIndex: barStart + 8,  note: fifth, velocity: wobble(95),  durationSteps: 3),
            // Beat 3 off-beat: minor third passing tone (step 10)
            MIDIEvent(stepIndex: barStart + 10, note: third, velocity: wobble(72),  durationSteps: 2),
            // Beat 4: root return
            MIDIEvent(stepIndex: barStart + 12, note: root,  velocity: wobble(88),  durationSteps: 3),
        ]
    }

    // MARK: - KOS-BAS-004: Moroder Drift
    // Root 3 bars, chromatic neighbor bar 4, return.
    // Cycle:  0=root(30 steps)  1=silent  2=root(14 steps)  3=neighbor(14 steps)
    // Bar 2 MUST use 14 steps, not 30: a 30-step hold from bar 2 bleeds into bar 3
    // while the chromatic neighbour attacks there, creating a minor-2nd clash.
    // Bar 0 can still hold 30 steps because bar 1 is silent (no overlap).

    private static func moroderDriftBar(
        barStart: Int, bar: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame
    ) -> [MIDIEvent] {
        let cycle = bar % 4
        let root  = bassRoot(entry: entry, frame: frame)

        switch cycle {
        case 0:
            return [MIDIEvent(stepIndex: barStart, note: root, velocity: 100, durationSteps: 30)]
        case 1:
            // Soft ghost pulse — bass should never be silent for a full bar.
            // Short hold, low velocity — a barely-there presence under the ringing cycle-0 note.
            return [MIDIEvent(stepIndex: barStart, note: root, velocity: 48, durationSteps: 6)]
        case 2:
            // Short hold — must not bleed into bar 3's chromatic neighbour
            return [MIDIEvent(stepIndex: barStart, note: root, velocity: 100, durationSteps: 14)]
        default: // cycle == 3
            // Use a whole-tone step (root+2) instead of semitone (root+1).
            // A whole tone is still a drift but far less dissonant than a minor 2nd,
            // especially when bleed-over from bar 2 could still linger at low velocity.
            let rootPC    = Int(root)
            let neighbor  = UInt8(clamped(rootPC + 2, low: 40, high: 55))
            return [MIDIEvent(stepIndex: barStart, note: neighbor, velocity: 88, durationSteps: 14)]
        }
    }

    // MARK: - KOS-BASS-008: Hallogallo Lock (Kosmic)
    // Root beat 1 (7 steps), fifth beat 3 (6 steps) — two long notes per bar.
    // Adapted from Neu! "Hallogallo" bass character; extremely minimal and locked.
    // More active than Drone Root (every bar vs every 2 bars) but still very spacious.

    private static func hallogalloLockBar(
        barStart: Int, bar: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        useVariation: Bool = false
    ) -> [MIDIEvent] {
        let rootPC   = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let scalePCs = frame.scalePCs
        let fifthPC  = snapToScale((rootPC + 7) % 12, scalePCs: scalePCs)
        let root  = bassRoot(entry: entry, frame: frame)
        let fifth = UInt8(clampToRegister(36 + fifthPC, low: 40, high: 55))

        if useVariation {
            // B-section: add a third passing note between root and fifth.
            // Snap to scale so non-tonic roots don't produce chromatic thirds.
            let thirdPC = snapToScale((rootPC + 4) % 12, scalePCs: scalePCs)
            let third = UInt8(clampToRegister(36 + thirdPC, low: 40, high: 55))
            return [
                MIDIEvent(stepIndex: barStart,      note: root,  velocity: 90, durationSteps: 5),
                MIDIEvent(stepIndex: barStart + 5,  note: third, velocity: 76, durationSteps: 4),
                MIDIEvent(stepIndex: barStart + 10, note: fifth, velocity: 82, durationSteps: 5),
            ]
        }
        return [
            MIDIEvent(stepIndex: barStart,     note: root,  velocity: 88, durationSteps: 7),
            MIDIEvent(stepIndex: barStart + 8, note: fifth, velocity: 74, durationSteps: 6),
        ]
    }

    // MARK: - KOS-BASS-009: Crawling Walk (Kosmic)
    // 2-bar pattern with approach note chromaticism. Adapted from Motorik BAS-003
    // with Kosmic pitch range (MIDI 40–55) and lower velocities for the spacious feel.
    // Bar 1: root long → fifth at beat 2.75 → semitone approach at bar end (brief pickup)
    // Bar 2: root rearticulated short → root again → fifth holds the rest of bar

    // Evolution (2026-12-16): every 8 bars the loop takes a variant, held for the 8 bars:
    //   1  breath: bar A drops its approach pickup
    //   2  late fifth: both bars play the fifth later
    //   3  swapped: the two bars change places
    //   4  pickup every bar: bar B plays bar A
    private static func crawlingWalkBar(
        barStart: Int, bar: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        variant: Int = 0
    ) -> [MIDIEvent] {
        let keyST   = keySemitone(frame.key)
        let rootPC  = (keyST + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let fifthPC = (rootPC + 7) % 12
        // Approach: semitone below root, snapped to scale so it stays diatonic
        let scalePCs   = Set(entry.sectionMode.intervals.map { (keyST + $0) % 12 })
        let approachPC = snapToScale((rootPC + 11) % 12, scalePCs: scalePCs)

        let root     = bassRoot(entry: entry, frame: frame)
        let fifth    = UInt8(clampToRegister(36 + fifthPC,    low: 40, high: 55))
        let approach = UInt8(clampToRegister(36 + approachPC, low: 40, high: 55))

        let playA = variant == 4 ? true : (variant == 3 ? bar % 2 == 1 : bar % 2 == 0)
        if playA {
            var evs = [
                MIDIEvent(stepIndex: barStart, note: root, velocity: 85, durationSteps: variant == 2 ? 9 : 7),
                MIDIEvent(stepIndex: barStart + (variant == 2 ? 12 : 10), note: fifth, velocity: 70,
                          durationSteps: variant == 2 ? 3 : 3),
            ]
            if variant != 1 {
                evs.append(MIDIEvent(stepIndex: barStart + 15, note: approach, velocity: 58, durationSteps: 1))
            }
            return evs
        } else {
            let fifthStep = variant == 2 ? 10 : 8
            return [
                MIDIEvent(stepIndex: barStart,     note: root,  velocity: 85, durationSteps: 3),
                MIDIEvent(stepIndex: barStart + 6, note: root,  velocity: 72, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + fifthStep, note: fifth, velocity: 80,
                          durationSteps: 16 - fifthStep - 2),
            ]
        }
    }

    // MARK: - KOS-BASS-010: Moroder Pulse (Kosmic)
    // Sequential 8th-note pattern: root-root-fifth-fifth-b7-b7-root-root.
    // Adapted from Giorgio Moroder sequencer feel (as in "I Feel Love").
    // Velocity 100 flat (KOS-RULE-05). Notes in Kosmic range MIDI 40–55.
    // b7 is a natural scale tone in Dorian/Aeolian — no clash.

    private static func moroderPulseBar(
        barStart: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        useVariation: Bool = false, gates: [Bool] = []
    ) -> [MIDIEvent] {
        let rootPC   = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let fifthPC  = (rootPC + 7) % 12
        let scalePCs = frame.scalePCs
        // b7 above the chord root may be outside the song's scale when chord is non-tonic.
        // Snap to nearest scale PC to prevent out-of-scale bass notes.
        let b7PC     = snapToScale((rootPC + 10) % 12, scalePCs: scalePCs)
        // M6 (9 semitones) gives a diatonic 6th in Dorian/Aeolian — distinct from b7
        let m6raw    = (rootPC + 9) % 12
        let m6PC     = scalePCs.contains(m6raw) ? m6raw : b7PC  // fallback to snapped b7

        func midiInRange(_ pc: Int) -> UInt8 {
            UInt8(clampToRegister(36 + pc, low: 40, high: 55))
        }

        let root  = midiInRange(rootPC)
        let fifth = midiInRange(fifthPC)
        let b7    = midiInRange(b7PC)
        let m6    = midiInRange(m6PC)

        // Base: r r 5 5 b7 b7 r r
        // Variation (B sections): r r 5 5 m6 b7 r r — swaps one b7 for m6, adds new pitch class
        let sequence: [UInt8] = useVariation
            ? [root, root, fifth, fifth, m6, b7, root, root]
            : [root, root, fifth, fifth, b7,  b7, root, root]
        // Gate decisions pre-committed for this 4-bar window (anchors at index 0 and 7
        // most reliable; mid-sequence positions drop freely, analog-sequencer feel).
        // Fall back to all-open if gates array is unexpectedly empty.
        return sequence.enumerated().compactMap { i, note in
            let open = gates.indices.contains(i) ? gates[i] : true
            guard open else { return nil }
            return MIDIEvent(stepIndex: barStart + i * 2, note: note, velocity: 100, durationSteps: 2)
        }
    }

    // MARK: - KOS-BASS-011: Kraftwerk driving bass — rotates through 4 Autobahn patterns
    //
    // Sub-patterns (subVariant), all drawn from the Kraftwerk Autobahn MIDI file:
    //   0 = Pattern D — sparse 4-note skeleton (bars 175-180):
    //         step 0 root(q), step 4 octave(e), step 6 fourth(e), step 14 fifth(e)
    //   1 = Pattern E — canonical full hook (bars 122-246, the main riff):
    //         step 0 root(q), step 4 octave(e), step 6 fourth(e), step 8 fourth(dotq), step 14 fifth(e)
    //         The long held fourth at step 8 is the defining sound — tension then release to the fifth.
    //   2 = Pattern C — 8th-note octave trill (bars 21-27):
    //         all 8 eighth-note steps alternating root/octave — dense, high-energy, motorik drive
    //
    // Bar%8==7 (lock bar): root + octave only across all variants — strips scale tones, motor feel.
    // B-section variation (useVariation): in patterns D and E, b7th replaces the 4th.
    private static func kraftwerkAutobahnBar(
        barStart: Int, bar: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        useVariation: Bool = false, subVariant: Int = 0
    ) -> [MIDIEvent] {
        let rootPC_kw  = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let sPCs_kw    = frame.scalePCs
        func bassPC_kw(_ interval: Int, lo: Int, hi: Int) -> UInt8 {
            let raw = (rootPC_kw + interval) % 12
            let pc  = snapToScale(raw, scalePCs: sPCs_kw)
            return UInt8(clampToRegister(36 + pc, low: lo, high: hi))
        }
        let root   = bassPC_kw(0, lo: 40, hi: 55)
        let octave = UInt8(clamped(Int(root) + 12, low: 48, high: 67))  // octave: +12 is same PC, safe
        let fourth = bassPC_kw(5,  lo: 40, hi: 55)
        let fifth  = bassPC_kw(7,  lo: 40, hi: 55)
        let b7     = bassPC_kw(10, lo: 40, hi: 58)

        // Lock bar: root + octave only — sparse, motor-like (all patterns)
        if bar % 8 == 7 {
            return [
                MIDIEvent(stepIndex: barStart,     note: root,   velocity: 89, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 4, note: octave, velocity: 89, durationSteps: 2),
            ]
        }

        switch subVariant {

        case 1:
            // Pattern E: canonical Autobahn hook — the actual main riff.
            // Held fourth at step 8 is the defining feature (dotted quarter = 6 steps holds into beat 3).
            let midNote: UInt8 = useVariation ? b7 : fourth
            let midVel:  UInt8 = useVariation ? 82 : 86
            return [
                MIDIEvent(stepIndex: barStart,      note: root,    velocity: 89, durationSteps: 4),
                MIDIEvent(stepIndex: barStart + 4,  note: octave,  velocity: 89, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 6,  note: midNote, velocity: midVel, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 8,  note: midNote, velocity: 84, durationSteps: 6),  // long held note
                MIDIEvent(stepIndex: barStart + 14, note: fifth,   velocity: 84, durationSteps: 2),
            ]

        case 2:
            // Pattern C: 8th-note octave trill — all 8 subdivisions alternating root/octave.
            // Dense and driving; high-energy contrast to the sparser patterns.
            // Velocity alternates: on-beat slightly louder, off-beat softer for natural groove.
            return stride(from: 0, to: 16, by: 2).map { step in
                let onBeat = (step % 4 == 0)
                let note   = (step % 4 == 0) ? root : octave
                let vel    = UInt8(onBeat ? 89 : 80)
                return MIDIEvent(stepIndex: barStart + step, note: note, velocity: vel, durationSteps: 2)
            }

        default:
            // Pattern D: sparse 4-note skeleton — the current implementation (most common)
            let midNote: UInt8 = useVariation ? b7 : fourth
            let midVel:  UInt8 = useVariation ? 82 : 86
            return [
                MIDIEvent(stepIndex: barStart,      note: root,    velocity: 89, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 4,  note: octave,  velocity: 89, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 6,  note: midNote, velocity: midVel, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 14, note: fifth,   velocity: 84, durationSteps: 2),
            ]
        }
    }

    // MARK: - KOS-BAS-012: McCartney PBW — "Paperback Writer" (1966) Mixolydian riff
    // root–fifth–root–b7–fifth–root–mode3rd–root in 8 8th-notes.
    // The flat-seventh (b7) gives a blues/Mixolydian quality — diatonic in Dorian and Mixolydian,
    // which are common Kosmic modes. Falls back to fifth in pure major chord contexts.
    // The riff cycles identically each bar — becomes hypnotic at slower Kosmic tempos.

    private static func mccartneyPBWBar(
        barStart: Int, bar: Int, sectionStartBar: Int,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        useVariation: Bool = false, rng: inout SeededRNG
    ) -> [MIDIEvent] {
        // Use pitch-class arithmetic (not naive note+interval clamping) so that the
        // fifth and b7 always fall on the correct pitch class regardless of octave.
        // e.g. Eb root=51: naive +7=58 clamps to 55=G (wrong); PC approach gives Bb=46.
        let rootPC   = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let scalePCs = frame.scalePCs
        func bassPC(_ interval: Int) -> UInt8 {
            let raw = (rootPC + interval) % 12
            let pc  = snapToScale(raw, scalePCs: scalePCs)
            return UInt8(clampToRegister(36 + pc, low: 40, high: 55))
        }
        let root  = bassPC(0)

        // Use chord type (not song mode) to determine the third quality.
        // frame.mode.nearestInterval would give minor third in Dorian even when the
        // active chord is major — producing C natural against an A major chord, for example.
        let isMajorContext: Bool
        switch entry.chordWindow.chordType {
        case .major, .sus2, .sus4, .add9: isMajorContext = true
        default:                          isMajorContext = false
        }
        let fifth     = bassPC(7)
        let third     = bassPC(isMajorContext ? 4 : 3)
        let flatSeven = isMajorContext ? fifth : bassPC(10)

        let pitches: [UInt8] = [root, fifth, root, flatSeven, fifth, root, third, root]
        let vels:    [UInt8] = [100,  88,    92,   84,        86,    82,   88,    78  ]

        let posInSection = bar - sectionStartBar

        // Era-stable passing-tone substitution: rotates through three states every 8 bars.
        //   era%3 == 0: pure riff (identity)
        //   era%3 == 1: pos 3 (b7)    → second — descends one step, walking toward fifth
        //   era%3 == 2: pos 6 (third) → fourth — ascends one step, lifts the phrase end
        // Deterministic from era index (no rng) so the colour holds steady for the full 8 bars.
        var subPitches = Array(pitches)
        let eraIdx = posInSection / 8
        if eraIdx >= 1 {
            switch eraIdx % 3 {
            case 1:
                let sub = bassPC(2)  // second above root
                if sub != pitches[3] { subPitches[3] = sub }
            case 2:
                let sub = bassPC(5)  // fourth above root
                if sub != pitches[6] { subPitches[6] = sub }
            default: break
            }
        }

        // After 16 bars: ~20% of bars drop to root-only — the bass briefly breathes
        if posInSection >= 16 && rng.nextDouble() < 0.20 {
            return [MIDIEvent(stepIndex: barStart, note: root, velocity: 85, durationSteps: 4)]
        }

        // First 16 bars: play only the first 4 notes — pattern builds gradually
        let activeCount = posInSection < 16 ? 4 : pitches.count
        var evs = subPitches.prefix(activeCount).enumerated().map { i, note in
            MIDIEvent(stepIndex: barStart + i * 2, note: note, velocity: vels[i], durationSteps: 2)
        }

        // Probabilistic sequencer: once the full 8-note pattern is established, run an 8-bar
        // cycle — first 4 bars full, next 4 bars drop 1–2 random inner steps.
        // Beat 1 (index 0) is never dropped; it is the rhythmic anchor.
        if activeCount == pitches.count && (posInSection % 8) >= 4 {
            let dropCount = 1 + rng.nextInt(upperBound: 2)   // 1 or 2 drops
            var candidates = Array(1..<evs.count)
            var dropSet = Set<Int>()
            for _ in 0..<dropCount {
                guard !candidates.isEmpty else { break }
                let pick = rng.nextInt(upperBound: candidates.count)
                dropSet.insert(candidates[pick])
                candidates.remove(at: pick)
            }
            evs = evs.enumerated().filter { !dropSet.contains($0.offset) }.map { $0.element }
        }

        // B-section: add an approach note on step 14 (one 16th before next bar).
        // Search downward from root-1 for the nearest diatonic scale tone so the approach
        // always stays in key (e.g. Eb→F in F Aeolian rather than chromatic E→F).
        if useVariation {
            let rawApproachPC = (Int(root) - 1 + 12) % 12
            let approachPC: Int = {
                for d in 0...6 {
                    let pc = (rawApproachPC - d + 12) % 12
                    if scalePCs.contains(pc) && pc != rootPC { return pc }
                }
                return rawApproachPC
            }()
            let approach = UInt8(clampToRegister(36 + approachPC, low: 40, high: 55))
            evs.append(MIDIEvent(stepIndex: barStart + 14, note: approach, velocity: 68, durationSteps: 1))
        }
        return evs
    }

    // MARK: - KOS-RULE-17: Rhythmic staccato bass layer (sub-layer B)
    // Velocity 80–88, short staccato hits on off-beats.
    // Step offsets avoid beat 1 (step 0) to prevent double-attack with sub-layer A,
    // and avoid step 14 which bleeds into the next bar's primary attack.
    //
    // Only called when primary rule is NOT KOS-BASS-004, because that rule plays
    // a chromatic neighbour (root+1) on every 4th bar — combining with the staccato
    // root produces a minor-2nd clash.

    private static func rhythmicBassLayer(
        barStart: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        hitCount: Int, vels: [UInt8], durs: [Int]
    ) -> [MIDIEvent] {
        let root = bassRoot(entry: entry, frame: frame)

        // Compute fifth via pitch-class to avoid range-clamping wrong notes.
        // Scale-snap: if the raw fifth PC is non-diatonic, move to nearest in-scale PC.
        let rootPC     = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        let scalePCs   = frame.scalePCs
        let bestFifthPC = snapToScale((rootPC + 7) % 12, scalePCs: scalePCs)
        let fifth = UInt8(clampToRegister(36 + bestFifthPC, low: 40, high: 55))

        // Off-beat positions that don't collide with sub-layer A (step 0) or bleed into next bar.
        // hitCount, vels, durs pre-committed for this 4-bar window.
        let stepOffsets = [3, 8, 12]
        var evs: [MIDIEvent] = []

        for i in 0..<hitCount {
            guard i < stepOffsets.count else { break }
            let note = (i % 2 == 0) ? root : fifth
            evs.append(MIDIEvent(stepIndex: barStart + stepOffsets[i], note: note,
                                 velocity: vels[i], durationSteps: durs[i]))
        }
        return evs
    }

    // MARK: - KOS-RULE-23: Pulsating tremolo layer
    //
    // Evolves over the course of the body to break long monotone stretches:
    //   bars 0–11:  standard 16th-note flutter, root only (original character)
    //   bars 12+:   ~20% chance whole bar plays fifth instead of root (tonal lift)
    //   bars 12+:   ~30% chance 8th-note density (every 2 steps, no ghost notes) —
    //               less frantic, creates contrast with the 16th-note bars
    //   bars 20+:   ~20% chance root/fifth alternation per beat (root on 1+3, fifth on 2+4)

    private static func pulsatingTremoloLayer(
        barStart: Int, entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        barInBody: Int, rng: inout SeededRNG
    ) -> [MIDIEvent] {
        let root       = bassRoot(entry: entry, frame: frame)
        let rootPC     = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        // Scale-snap: if the raw fifth PC is non-diatonic, move to nearest in-scale PC.
        let scalePCs   = frame.scalePCs
        let bestFifthPC = snapToScale((rootPC + 7) % 12, scalePCs: scalePCs)
        let fifth = UInt8(clampToRegister(36 + bestFifthPC, low: 40, high: 55))

        // Choose tonal content for this bar
        enum ToneMode { case root, fifth, rootFifthAlt }
        let toneMode: ToneMode
        if barInBody >= 20 && rng.nextDouble() < 0.20 {
            toneMode = .rootFifthAlt  // root on beats 1+3, fifth on 2+4
        } else if barInBody >= 12 && rng.nextDouble() < 0.20 {
            toneMode = .fifth
        } else {
            toneMode = .root
        }

        // Choose rhythmic density: 16th-note (step=1) or 8th-note (step=2)
        let stepSize = barInBody >= 12 && rng.nextDouble() < 0.30 ? 2 : 1

        var evs: [MIDIEvent] = []
        var alternateHigh = true
        for step in stride(from: 0, to: 16, by: stepSize) {
            let note: UInt8
            switch toneMode {
            case .root:         note = root
            case .fifth:        note = fifth
            case .rootFifthAlt: note = (step < 4 || (step >= 8 && step < 12)) ? root : fifth
            }
            let vel: UInt8
            if stepSize == 1 {
                // 16th-note: classic alternating high/ghost pattern
                vel = alternateHigh ? 85 : 20
                alternateHigh.toggle()
            } else {
                // 8th-note: all notes are audible, slight velocity variation
                vel = UInt8(72 + rng.nextInt(upperBound: 16))  // 72–87
            }
            evs.append(MIDIEvent(stepIndex: barStart + step, note: note,
                                 velocity: vel, durationSteps: stepSize))
        }
        return evs
    }

    // MARK: - Note helpers

    // MARK: - KOS-BASS-013: Loscil Sub-Bass Pulse
    // Sub-bass register MIDI 28–43 — below KOS-RULE-06's normal 40–55 floor.
    // Doublet pulse on beat 1: primary hit + slightly quieter repeat 2 steps later.
    // Optional beat-3 note (50% chance) — creates gentle, underwater pumping feel.
    // Every 4 bars (useVariation): octave-up hit replaces beat-3 note for momentary brightness.

    private static func loscilSubBassPulseBar(
        barStart: Int, bar: Int,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        useVariation: Bool, rng: inout SeededRNG, variant: Int = 0
    ) -> [MIDIEvent] {
        let rootPC = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        // Sub-bass register: MIDI 28–43
        let subRoot = clampToRegister(24 + rootPC, low: 28, high: 43)
        let upOct = Swift.min(55, subRoot + 12)

        var evs: [MIDIEvent] = []

        // Doublet pulse: beat 1 primary hit
        let vel1 = UInt8(48 + rng.nextInt(upperBound: 15))  // 48–62
        let vel2 = UInt8(max(20, Int(vel1) - 12 - rng.nextInt(upperBound: 8)))
        let b3vel = UInt8(36 + rng.nextInt(upperBound: 12))
        let coin = rng.nextDouble()   // drawn every bar, so the draw count does not depend on the variant

        // Evolution (2026-12-16), a variant per 8-bar cycle:
        //   1  the fifth on beat 3, every bar
        //   2  the octave on beat 3, every bar
        //   3  the second pulse of the doublet moves to the "and" of beat 2
        //   4  one long root, no doublet and no beat-3 note
        switch variant {
        case 1:
            let fifth = clampToRegister(subRoot + 7, low: 28, high: 43)
            evs.append(MIDIEvent(stepIndex: barStart, note: UInt8(subRoot), velocity: vel1, durationSteps: 3))
            evs.append(MIDIEvent(stepIndex: barStart + 2, note: UInt8(subRoot), velocity: vel2, durationSteps: 2))
            evs.append(MIDIEvent(stepIndex: barStart + 8, note: UInt8(fifth), velocity: b3vel, durationSteps: 3))
            return evs
        case 2:
            evs.append(MIDIEvent(stepIndex: barStart, note: UInt8(subRoot), velocity: vel1, durationSteps: 3))
            evs.append(MIDIEvent(stepIndex: barStart + 2, note: UInt8(subRoot), velocity: vel2, durationSteps: 2))
            evs.append(MIDIEvent(stepIndex: barStart + 8, note: UInt8(upOct), velocity: b3vel, durationSteps: 3))
            return evs
        case 3:
            evs.append(MIDIEvent(stepIndex: barStart, note: UInt8(subRoot), velocity: vel1, durationSteps: 3))
            evs.append(MIDIEvent(stepIndex: barStart + 6, note: UInt8(subRoot), velocity: vel2, durationSteps: 2))
            if coin < 0.50 {
                evs.append(MIDIEvent(stepIndex: barStart + 8, note: UInt8(subRoot),
                                     velocity: UInt8(32 + Int(b3vel) % 14), durationSteps: 2))
            }
            return evs
        case 4:
            return [MIDIEvent(stepIndex: barStart, note: UInt8(subRoot), velocity: vel1, durationSteps: 12)]
        default: break
        }
        evs.append(MIDIEvent(stepIndex: barStart, note: UInt8(subRoot), velocity: vel1, durationSteps: 3))
        // Secondary repeat 2 steps later — quieter, gives the "pulse" feel
        evs.append(MIDIEvent(stepIndex: barStart + 2, note: UInt8(subRoot), velocity: vel2, durationSteps: 2))

        if useVariation {
            // Octave-up note on beat 3 — momentary brightness every variation window
            evs.append(MIDIEvent(stepIndex: barStart + 8, note: UInt8(upOct),
                                 velocity: UInt8(38 + Int(b3vel) % 12), durationSteps: 2))
        } else if coin < 0.50 {
            // Optional beat-3 sub-bass note (50% chance) — maintains pulse without being rigid
            evs.append(MIDIEvent(stepIndex: barStart + 8, note: UInt8(subRoot),
                                 velocity: UInt8(32 + Int(b3vel) % 14), durationSteps: 2))
        }
        return evs
    }

    static func bassRoot(entry: TonalGovernanceEntry, frame: GlobalMusicalFrame) -> UInt8 {
        let rawPC    = (keySemitone(frame.key) + degreeSemitone(entry.chordWindow.chordRoot)) % 12
        // Scale-snap: if the chord root is a borrowed/non-diatonic PC, move to the nearest
        // in-scale PC. Prevents clashes when the chord plan uses modal-mixture chord roots.
        let scalePCs = frame.scalePCs
        let rootPC = snapToScale(rawPC, scalePCs: scalePCs)
        // KOS-RULE-06: bass in MIDI 40–55
        return UInt8(clampToRegister(36 + rootPC, low: 40, high: 55))
    }

    private static func clamped(_ v: Int, low: Int, high: Int) -> Int {
        Swift.max(low, Swift.min(high, v))
    }

    // MARK: - KOS-BASS-014: Smooth Arpeggio (Drift)
    // Root → 3rd → 5th arpeggio across beats 1–3. Three notes per bar:
    //   Step 0: root  (6 steps — main attack with kick)
    //   Step 6: 3rd   (2 steps — short pickup connecting root to 5th)
    //   Step 8: 5th   (8 steps — lands on snare/kick beat 3)
    // Main attacks (0 and 8) are drum-aligned for all Drift patterns.
    // Step 6 ("and-of-2") is a natural pickup position — ghost snare on floating,
    // optional kick push on half-time, open on clean/lopsided — safe on all patterns.
    // This recovers the arpeggio feel while avoiding the beat-2/beat-4 attack problem.
    // varType (rolled every 8 bars):
    //   0 = normal:      step 0=root(6), step 6=3rd(2), step 8=5th(8)
    //   1 = colour:      step 0=root(6), step 6=b7(2),  step 8=3rd(8)  — warmer/darker beat 3
    //   2 = syncopation: step 0=root(6), step 7=3rd(2), step 9=5th(7)  — pickup shifted one 16th late
    //   3 = stillness:   step 0=root(8), step 8=5th(8) — no connector, maximum space
    // B-section: step 0=root(6), step 6=3rd(2), step 8=b7(8) — tension via b7 on beat 3
    private static func smoothArpeggioBar(
        barStart: Int, bar: Int,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        velBase: Int, useVariation: Bool, varType: Int = 0
    ) -> [MIDIEvent] {
        let root = bassRoot(entry: entry, frame: frame)
        // The key's 3rd above the chord root. The tonic's 3rd put an out-of-key note over other
        // roots (B natural over Ab in C Aeolian, under the pads' and Rhythm's C).
        let thirdOffset = keyThirdAbove(Int(root), scalePCs: frame.scalePCs)
        let fifthOffset = 7
        let b7Offset    = 10

        func note(_ semitones: Int) -> UInt8 {
            UInt8(clampToRegister(Int(root) + semitones, low: 38, high: 55))
        }
        let vb = UInt8(clamping: velBase)

        if useVariation {
            // B-section: root → 3rd pickup → b7 (harmonic tension on beat 3)
            return [
                MIDIEvent(stepIndex: barStart + 0, note: note(0),          velocity: vb, durationSteps: 6),
                MIDIEvent(stepIndex: barStart + 6, note: note(thirdOffset), velocity: vb, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 8, note: note(b7Offset),    velocity: vb, durationSteps: 8),
            ]
        }

        switch varType {
        case 1:
            // Colour: b7 as connector, 3rd on beat 3 — darker harmonic colour
            return [
                MIDIEvent(stepIndex: barStart + 0, note: note(0),          velocity: vb, durationSteps: 6),
                MIDIEvent(stepIndex: barStart + 6, note: note(b7Offset),    velocity: vb, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 8, note: note(thirdOffset), velocity: vb, durationSteps: 8),
            ]
        case 2:
            // Syncopation: pickup and landing both shifted one 16th late
            return [
                MIDIEvent(stepIndex: barStart + 0, note: note(0),          velocity: vb, durationSteps: 6),
                MIDIEvent(stepIndex: barStart + 7, note: note(thirdOffset), velocity: vb, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 9, note: note(fifthOffset), velocity: vb, durationSteps: 7),
            ]
        case 3:
            // Stillness: root/5th only, no connector — maximum space
            return [
                MIDIEvent(stepIndex: barStart + 0, note: note(0),          velocity: vb, durationSteps: 8),
                MIDIEvent(stepIndex: barStart + 8, note: note(fifthOffset), velocity: vb, durationSteps: 8),
            ]
        default:
            // Normal: root → 3rd pickup → 5th
            return [
                MIDIEvent(stepIndex: barStart + 0, note: note(0),          velocity: vb, durationSteps: 6),
                MIDIEvent(stepIndex: barStart + 6, note: note(thirdOffset), velocity: vb, durationSteps: 2),
                MIDIEvent(stepIndex: barStart + 8, note: note(fifthOffset), velocity: vb, durationSteps: 8),
            ]
        }
    }

    // MARK: - KOS-BASS-015: Drift Groove (Drift)
    // Root on beat 1, 5th on step 6 (and-of-2), root on beat 3.
    // Optional light 5th on step 13 (55% of bars). Locks with the loping kick groove.
    // varType (rolled every 8 bars):
    //   0 = normal
    //   1 = colour: step-6 note → b7 or 4th (instead of 5th) for harmonic variety
    //   2 = push: beat-3 root shifted from step 8 to step 9 (subtle groove push)
    //   3 = drop: step-6 note omitted — 2-hit bar (root/beat1 + root/beat3 only)
    private static func driftGrooveBar(
        barStart: Int, bar: Int,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        velBase: Int, useVariation: Bool, varType: Int = 0, rng: inout SeededRNG
    ) -> [MIDIEvent] {
        let root  = bassRoot(entry: entry, frame: frame)
        let fifth = UInt8(clampToRegister(Int(root) + 7,  low: 38, high: 55))
        let vb    = UInt8(clamping: velBase)
        let vMid  = UInt8(clamping: velBase - 10)
        let vLo   = UInt8(clamping: max(1, velBase - 15))

        // B-section variation overrides varType
        let step6Note: UInt8
        if useVariation {
            let offset = rng.nextDouble() < 0.50 ? 10 : 5  // b7 or 4th
            step6Note = UInt8(clampToRegister(Int(root) + offset, low: 38, high: 55))
        } else if varType == 1 {
            let offset = rng.nextDouble() < 0.60 ? 10 : 5  // b7 (60%) or 4th (40%)
            step6Note = UInt8(clampToRegister(Int(root) + offset, low: 38, high: 55))
        } else {
            step6Note = fifth
        }

        let beat3Step = (varType == 2) ? 9 : 8   // push: step 8 → step 9

        var evs: [MIDIEvent] = [
            MIDIEvent(stepIndex: barStart + 0,         note: root,      velocity: vb,   durationSteps: 4),
            MIDIEvent(stepIndex: barStart + beat3Step,  note: root,      velocity: vb,   durationSteps: 4),
        ]

        // Step-6 mid-beat hit (omitted in drop variant)
        if varType != 3 {
            evs.append(MIDIEvent(stepIndex: barStart + 6, note: step6Note, velocity: vMid, durationSteps: 3))
        }

        // Optional step-13 ornament (55% of bars in all variants)
        if rng.nextDouble() < 0.55 {
            evs.append(MIDIEvent(stepIndex: barStart + 13, note: fifth, velocity: vLo, durationSteps: 3))
        }
        return evs
    }

    // MARK: - KOS-BASS-016: BoC Loop (Drift)
    // Short melodic cell repeating every bar; shift one note every 4-bar window (30%).
    // Cell is precomputed in generate() as (semitoneOffset, velocity) pairs.
    private static func bocLoopBar(
        barStart: Int, bar: Int,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        cell: [(Int, UInt8)], variant: Int
    ) -> [MIDIEvent] {
        guard !cell.isEmpty else { return [] }
        let root = bassRoot(entry: entry, frame: frame)
        // The key's 3rd above the root. Where it is minor, the 2nd takes it: the 2nd sat a semitone
        // under the minor 3rd the pads and Rhythm hold, for a beat, every bar. A sus2 chord keeps
        // the 2nd, which the Rhythm plays.
        let third = keyThirdAbove(Int(root), scalePCs: frame.scalePCs)
        let takeThird = third == 3 && entry.chordWindow.chordType != .sus2

        // Evolution variants, one per 8-bar cycle (variant 0 is the plain cell):
        //   1  beat 4 falls to the 4th, the suspended turn
        //   2  beat 4's 5th drops an octave, a deeper cadence
        //   3  the 2nd moves to the "and" of beat 2, the root before it held longer
        //   4  the root holds through beats 1 and 2, the 2nd rests
        return cell.enumerated().compactMap { (i, pair) in
            var (semitones, vel) = pair
            if semitones == 2 && takeThird { semitones = 3 }
            var step = i * 4
            var dur = 4
            switch (variant, i) {
            case (1, 3): semitones = 5
            case (2, 3): semitones -= 12
            case (3, 0): dur = 6
            case (3, 1): step = 6; dur = 2
            case (4, 0): dur = 8
            case (4, 1): return nil
            default: break
            }
            let note = UInt8(clampToRegister(Int(root) + semitones, low: 38, high: 55))
            return MIDIEvent(stepIndex: barStart + step, note: note,
                             velocity: vel, durationSteps: dur)
        }
    }

    // MARK: - KOS-BASS-017: Four-Bar Hold (Drift / Dreamscape)
    // Holds the chord root for exactly 4 bars (64 steps).
    // Only fires a note on bar % 4 == 0; sustains through the next 3 bars.
    private static func fourBarHoldBar(
        barStart: Int, bar: Int,
        entry: TonalGovernanceEntry, frame: GlobalMusicalFrame,
        velBase: Int
    ) -> [MIDIEvent] {
        guard bar % 4 == 0 else { return [] }
        let root = UInt8(clampToRegister(Int(bassRoot(entry: entry, frame: frame)), low: 28, high: 48))
        let vel  = UInt8(clamping: velBase)
        let dur  = min(64, (frame.totalBars - bar) * 16 - 1)
        guard dur > 0 else { return [] }
        return [MIDIEvent(stepIndex: barStart, note: root, velocity: vel, durationSteps: dur)]
    }
}
