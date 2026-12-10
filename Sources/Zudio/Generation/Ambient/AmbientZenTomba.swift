// AmbientZenTomba.swift — Ambient Zen: AMB-PADS-017 Tomba Drone
// Copyright (c) 2026 Zack Urlocker
//
// A Zen rule after TOMBA-1, Pour Over's evolving drone for the M-VAVE FM-1 (docs/Ambient-Zen-plan.md,
// section 17). One drone of five held parts in open fifths on Pads; every other track is empty.
// The parts change slowly and one at a time: a morph when the chord root changes, and every 35 to
// 65 seconds an evolve swap that trades one of the two upper parts for another tone above the root.
// We borrow Tomba's ideas and numbers, not its code.
//
// One generator plays a drone script (a list of targets), so the song body and both Evolve passes
// share all the note logic. Every note is a root, fifth, ninth or sixth of a diatonic root whose
// perfect fifth is in the scale, so nothing a semitone apart ever sounds together (section 6).

import Foundation

/// How a drone target stacks its parts.
enum TombaVoicing: Sendable, Equatable {
    /// Tomba's OPEN FIFTH: floor, root an octave down, its fifth, the root, the fifth on top.
    case openFifth
    /// Tomba's FIFTHS, made diatonic: floor, root an octave down, its fifth, the ninth, and the
    /// sixth (a fifth above the ninth) on top when it is in the scale.
    case stackedFifths
}

/// One place the drone moves to.
struct TombaTarget: Sendable, Equatable {
    let step: Int
    let rootPC: Int
    let voicing: TombaVoicing
    /// 3, 5 or 6 parts.
    let parts: Int
    /// The log line for the change, written only when the change moves a note.
    let logText: String?
    /// Set on a root move: the line is tagged like Zen's own ("Chord shift", "Return") and reads the
    /// chord's name, taken from the notes the drone lands on.
    var chordLogTag: String? = nil
    /// The morph's length, when not Tomba's 20 seconds (pass 2's thin and its return: 8 seconds).
    var morphSeconds: Double? = nil
    /// AMB-PADS-017 Tomba Drone low: every part but the floor an octave down. A target's own, so
    /// Evolve 1 can play the other register and Evolve 2 can come back.
    var low: Bool = false
}

/// Everything the generator plays: the targets (the first is the opening), the end, and the
/// evolve swaps' pace.
struct TombaScript: Sendable {
    let targets: [TombaTarget]
    /// Every part ends here, together.
    let endStep: Int
    /// No evolve swap starts at or after this step (the held breath, or a pass's last stretch).
    let evolveUntilStep: Int
    let evolveSeconds: ClosedRange<Double>
    let tempo: Int
    let scalePCs: Set<Int>
    /// The song body swells its parts in one at a time over the first 2 bars; an Evolve pass
    /// strikes all of them at its first step, under the outgoing drone's release.
    let staggerOpen: Bool
}

enum AmbientZenTomba {

    static let ruleID = "AMB-PADS-017"
    /// The tag on every line a Tomba drone writes to the log; regeneration and Evolve find them by it.
    static let logTag = "Tomba"
    /// The tags on the drone's step annotations: root moves use Zen's own ("Chord shift", "Return") and
    /// the other lines are untagged, so none carries the rule name. A Tomba song writes no other
    /// annotation with these tags, so a Pads regen clears the old drone's lines by them.
    static let annotationTags: Set<String> = ["", "Chord shift", "Return"]
    /// The Tomba dial's share of Zen songs: 45 percent, about 25 percent of Ambient, a little more
    /// than base Ambient (23) or Ambient Piano (22) (Zack, 2026-12-09).
    static let tombaShare = 0.45
    /// The share of Tomba songs on the low voicing: 25 percent (Zack, 2026-12-10, after a 50 percent
    /// listening test). The rule line reads "Tomba Drone low".
    static let tombaLowShare = 0.25
    /// Evolve 1 plays the other register in half of Tomba songs (low becomes high, high becomes low);
    /// Evolve 2 comes back. A coin from the anchor's seed, so both passes, a reload and the export agree.
    static func flipsRegister(seed: UInt64) -> Bool {
        var r = SeededRNG(seed: seed ^ 0x10B1_F11B_A017_5EED)
        return r.nextDouble() < 0.5
    }
    static let lowRuleDescription = "Tomba Drone low"
    /// The low drone's Pads filter: a base cutoff of 450 Hz ±15 percent sweeping up to 2500 Hz.
    static let lowBaseHz: Float = 450
    static let lowSweepTopHz: Float = 2500
    static func registerWord(low: Bool) -> String { low ? "low" : "high" }

    // Tomba's numbers (section 17), in seconds.
    static let morphSeconds       = 20.0   // MORPH default
    static let swapReleaseSeconds = 3.5    // the old part's note-off after the new one starts: with the
                                           // swell presets' 4.5 s release, an 8 s crossfade
    static let thinSeconds        = 8.0    // pass 2's thin and its return
    static let bodyEvolveSeconds: ClosedRange<Double> = 35...65   // EVOLVE at 50 percent
    static let fastEvolveSeconds: ClosedRange<Double> = 18...24   // EVOLVE at 100 percent (Evolve pass 1)
    /// The least time between two drone moves, so each chord sits for a while after its morph. The
    /// chord walk alone gave gaps down to 22 s with a 20 s morph, a drone that never settled (Zack, 2026-12-09).
    static let minMoveGapSeconds = 45.0
    static let velocityRange: ClosedRange<Int> = 48...70          // Tomba's level weather, ±20 percent
    /// A part held this long is struck again under the others, so no sample sustains for minutes.
    static let restrikeBars = 24

    // The Tomba pick list (Polysynth, Halo, Warm and Glass Swell, 25 percent each) is in AppState.instrumentPickPoolStatic.

    // MARK: - Pitches

    /// The middle root of a drone: E3 to Eb4 (MIDI 52 to 63), so the floor two octaves down sits
    /// between 41 and 78 Hz. At A that is A3 (220 Hz) and a floor of A1 (55 Hz), as Tomba's.
    static func rootNote(_ pc: Int) -> Int { 52 + ((pc - 4 + 12) % 12) }

    /// A target's parts as MIDI notes, low to high.
    static func pitches(rootPC: Int, voicing: TombaVoicing, parts: Int, scale: Set<Int>, low: Bool = false) -> [Int] {
        let r = rootNote(rootPC)
        var v: [Int]
        switch voicing {
        case .openFifth:
            v = [r - 24, r - 12, r - 5, r, r + 7]
        case .stackedFifths:
            let ninthOK = scale.contains((rootPC + 2) % 12)
            let sixthOK = ninthOK && scale.contains((rootPC + 9) % 12)
            v = [r - 24, r - 12, r - 5, ninthOK ? r + 2 : r, sixthOK ? r + 9 : r + 12]
        }
        if low {
            // Every part but the floor drops an octave (the floor stays at 41 to 78 Hz, so small speakers
            // keep the root), and the old root caps the chord: open fifths r-24, r-17, r-12, r-5, r.
            var top = v[3]
            if v.dropFirst().map({ $0 - 12 }).contains(top) { top = r + 7 }
            v = Array(v.dropFirst().map { $0 - 12 }) + [top]
        }
        if parts >= 6 { v.append(v[v.count - 1] + 12) }   // a sixth part, an octave over the top
        if parts <= 3 { v = Array(v.prefix(3)) }
        return v
    }

    /// The tones an evolve swap may bring in, above the drone's middle root (Tomba's chord tones:
    /// ratios 1.5, 2, 2.25, 3 and 4).
    private static let swapTones: [(offset: Int, name: String)] = [
        (7, "5th"), (12, "octave"), (14, "9th"), (19, "12th"), (24, "2 octaves")]

    /// The drone's chord as a plain name: the root, then "sus2" when it holds the ninth, "6" when it
    /// holds the sixth, and "5" when it is only roots and fifths (the drone has no third).
    static func chordName(rootPC: Int, notes: [Int]) -> String {
        let intervals = Set(notes.map { ($0 - rootPC + 120) % 12 })
        let tail: String
        switch (intervals.contains(2), intervals.contains(9)) {
        case (true, true):  tail = "6sus2"
        case (true, false): tail = "sus2"
        case (false, true): tail = "6"
        default:            tail = "5"
        }
        return pcName(rootPC) + tail
    }

    static func pcName(_ pc: Int) -> String {
        ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"][pc % 12]
    }

    /// A degree as a plain Roman numeral, with no chord quality (the drone has no third).
    static func roman(_ degree: String) -> String {
        let romans = ["I", "II", "III", "IV", "V", "VI", "VII"]
        let accidental = degree.hasPrefix("b") ? "b" : degree.hasPrefix("#") ? "#" : ""
        return accidental + romans[Swift.max(0, Swift.min(6, AmbientZenPlan.degreeNumber(degree) - 1))]
    }

    // MARK: - The generator

    /// The drone's notes and its log lines (step, text).
    struct Output: Sendable {
        var events: [MIDIEvent]
        var log: [(step: Int, tag: String, text: String)]
    }

    static func play(_ script: TombaScript, rng: inout SeededRNG) -> Output {
        guard let first = script.targets.first, script.endStep > first.step else { return Output(events: [], log: []) }
        let sps = Double(script.tempo) / 15.0
        func steps(_ seconds: Double) -> Int { Swift.max(1, Int((seconds * sps).rounded())) }
        let defaultMorph = steps(morphSeconds)
        /// A target's morph length: its own when it has one (pass 2's thin and return), else Tomba's 20 seconds.
        func morphLength(_ t: TombaTarget) -> Int { t.morphSeconds.map(steps) ?? defaultMorph }
        let releaseSteps = steps(swapReleaseSeconds)
        let endStep      = script.endStep

        var events: [MIDIEvent] = []
        var log: [(step: Int, tag: String, text: String)] = []
        var sounding: [Int: (start: Int, velocity: UInt8)] = [:]
        var slots: [Int] = []          // the parts' notes, low to high
        var rootPC = first.rootPC
        var low = first.low            // the register now sounding; a morph moves it

        func velocity() -> UInt8 {
            UInt8(velocityRange.lowerBound + rng.nextInt(upperBound: velocityRange.count))
        }
        /// Writes a held note, struck again every 24 bars or so. The re-strike point is staggered by
        /// pitch so the parts don't all re-strike together; a last piece under a bar joins the one before.
        func write(_ pitch: Int, from: Int, to: Int, velocity v: UInt8) {
            let maxLength = (restrikeBars + pitch % 4) * 16
            var a = from
            while a < to {
                var b = Swift.min(to, a + maxLength)
                if to - b < 16 { b = to }
                events.append(MIDIEvent(stepIndex: a, note: UInt8(pitch), velocity: v, durationSteps: b - a))
                a = b
            }
        }
        func start(_ pitch: Int, at step: Int) {
            guard step < endStep, sounding[pitch] == nil else { return }
            sounding[pitch] = (step, velocity())
        }
        func stop(_ pitch: Int, at step: Int) {
            guard let s = sounding.removeValue(forKey: pitch) else { return }
            let end = Swift.min(endStep, step)
            if end > s.start { write(pitch, from: s.start, to: end, velocity: s.velocity) }
        }

        // The opening: struck together (a pass), or swelling in one at a time, low to high.
        let opening = pitches(rootPC: first.rootPC, voicing: first.voicing, parts: first.parts, scale: script.scalePCs, low: first.low)
        for (k, p) in opening.enumerated() {
            start(p, at: first.step + (script.staggerOpen ? k * 32 / opening.count : 0))
        }
        slots = opening
        if let text = first.logText { log.append((first.step, "", text)) }

        /// A morph: shared notes hold; the new ones enter one at a time between 5 and 35 percent of the
        /// way in, and the others end one at a time between 40 and 90 percent, so old and new overlap.
        func morph(to target: TombaTarget) {
            let goal = pitches(rootPC: target.rootPC, voicing: target.voicing, parts: target.parts, scale: script.scalePCs, low: target.low)
            let morphSteps = morphLength(target)
            let leaving  = slots.filter { !goal.contains($0) }.sorted(by: >)
            let arriving = goal.filter { !slots.contains($0) }.sorted()
            rootPC = target.rootPC
            low = target.low
            guard !leaving.isEmpty || !arriving.isEmpty else { slots = goal; return }
            var leftAt: [Int: Int] = [:]
            for (k, p) in leaving.enumerated() {
                // Old parts leave in the second half, after the new ones have begun to swell in, so
                // the drone never thins out mid-morph (a 12 dB dip was heard in Eschew Obfuscation).
                let f = 0.4 + Double(k + 1) / Double(leaving.count + 1) * 0.5
                let at = target.step + Int((f * Double(morphSteps)).rounded())
                leftAt[p] = at
                stop(p, at: at)
            }
            for (k, p) in arriving.enumerated() {
                let f = arriving.count == 1 ? 0.1 : 0.05 + 0.3 * Double(k) / Double(arriving.count - 1)
                // A root a semitone away (iii to IV): a new note waits until any old note a
                // semitone or a minor 9th from it has ended, so the two never sound together.
                let clear = leftAt.filter { AmbientZenPlan.rubs($0.key, p) }.map(\.value).max() ?? 0
                start(p, at: Swift.max(target.step + Int((f * Double(morphSteps)).rounded()), clear))
            }
            slots = goal
            if let tag = target.chordLogTag {
                log.append((target.step, tag, chordName(rootPC: target.rootPC, notes: slots)))
            } else if let text = target.logText {
                log.append((target.step, "", text))
            }
        }

        /// An evolve swap: one of the two upper parts traded for another tone above the root. The
        /// new note swells in as the old one fades. The floor, the low root and its fifth never move.
        func swap(at step: Int) {
            guard slots.count >= 4 else { return }
            let r = rootNote(rootPC) - (low ? 12 : 0)
            let index = slots.count - 1 - rng.nextInt(upperBound: 2)
            let old = slots[index]
            let others = slots.enumerated().filter { $0.offset != index }.map(\.element)
            let choices = swapTones.filter { tone in
                let p = r + tone.offset
                if tone.offset == 14 && !script.scalePCs.contains((rootPC + 2) % 12) { return false }
                return !slots.contains(p) && !others.contains { AmbientZenPlan.rubs($0, p) }
            }
            guard !choices.isEmpty else { return }
            let tone = choices[rng.nextInt(upperBound: choices.count)]
            let new = r + tone.offset
            start(new, at: step)
            stop(old, at: step + releaseSteps)
            slots[index] = new
            slots.sort()
            log.append((step, "", "Swap to \(chordName(rootPC: rootPC, notes: slots))"))
        }

        func drawSwapGap() -> Int {
            let s = script.evolveSeconds
            return steps(s.lowerBound + (s.upperBound - s.lowerBound) * rng.nextDouble())
        }

        // One evolve clock for the whole script, so a swap comes every 35 to 65 seconds whatever the
        // chord pace. A swap due during a morph waits for it to settle; one that can't finish its
        // fade before the next morph waits for the morph after.
        var nextSwap = first.step + (script.staggerOpen ? 32 : 0) + drawSwapGap()
        for (i, target) in script.targets.enumerated() {
            if i > 0 { morph(to: target) }
            let settled = i == 0 ? first.step + (script.staggerOpen ? 32 : 0)
                                 : target.step + morphLength(target)
            let next    = i + 1 < script.targets.count ? script.targets[i + 1].step : endStep
            let limit   = Swift.min(next, script.evolveUntilStep) - releaseSteps
            while Swift.max(nextSwap, settled) < limit {
                let t = Swift.max(nextSwap, settled)
                swap(at: t)
                nextSwap = t + drawSwapGap()
            }
        }
        for p in sounding.keys.sorted() { stop(p, at: endStep) }
        return Output(events: AmbientZenTracks.abutSamePitch(events), log: log)
    }

    // MARK: - The song body

    /// The song body's script: Zen's chord walk supplies the roots, but only root changes count,
    /// and a window whose root has no perfect fifth in the scale (a half-diminished chord) leaves the
    /// drone where it is. The tonic comes home before the held breath, and every part ends together
    /// at the end of the music; the tail is the room ringing out.
    static func bodyScript(plan: AmbientZenPlan) -> TombaScript {
        let scale = Set(plan.mode.intervals.map { (plan.tonicPC + $0) % 12 })
        let morph = Int((morphSeconds * plan.stepsPerSecond).rounded())
        let minGap = Int((minMoveGapSeconds * plan.stepsPerSecond).rounded())
        let endStep  = plan.musicEndBar * 16
        let holdStep = plan.heldBreathStartBar * 16
        let tonic = plan.tonicPC
        let low = plan.dials.tombaLow
        var targets = [TombaTarget(step: 0, rootPC: tonic, voicing: .openFifth, parts: 5,
                                   logText: nil, low: low)]   // the rule line and Chords line already say it
        for w in plan.windows.dropFirst().dropLast() {
            let step = w.startBar * 16
            guard let last = targets.last, w.fifthInterval == 7, w.rootPC != last.rootPC,
                  step >= last.step + minGap, step + morph <= holdStep else { continue }
            targets.append(TombaTarget(step: step, rootPC: w.rootPC, voicing: .openFifth, parts: 5,
                                       logText: nil, chordLogTag: "Chord shift", low: low))
        }
        // Home: the tonic voicing by the held breath, even when the last root was already the tonic
        // (an evolve swap may have moved an upper part).
        let lastStart = (plan.windows.last?.startBar ?? plan.outroStartBar) * 16
        let lastStep  = targets.last?.step ?? 0
        let homeStep  = Swift.max(lastStep + minGap, Swift.min(lastStart, holdStep - morph))
        if homeStep < endStep {
            targets.append(TombaTarget(step: homeStep, rootPC: tonic, voicing: .openFifth, parts: 5,
                                       logText: nil, chordLogTag: "Return", low: low))
        }
        return TombaScript(targets: targets, endStep: endStep, evolveUntilStep: homeStep,
                           evolveSeconds: bodyEvolveSeconds, tempo: plan.tempo, scalePCs: scale,
                           staggerOpen: true)
    }

    /// AMB-PADS-017 on a song body: the notes and the step annotations.
    static func body(plan: AmbientZenPlan, rng: inout SeededRNG,
                     usedRuleIDs: inout Set<String>) -> (events: [MIDIEvent], annotations: [Int: [GenerationLogEntry]]) {
        usedRuleIDs.insert(ruleID)
        let out = play(bodyScript(plan: plan), rng: &rng)
        return (out.events, annotations(out.log))
    }

    static func annotations(_ log: [(step: Int, tag: String, text: String)]) -> [Int: [GenerationLogEntry]] {
        var result: [Int: [GenerationLogEntry]] = [:]
        for line in log {
            result[line.step / 16 * 16, default: []].append(GenerationLogEntry(tag: line.tag, description: line.text))
        }
        return result
    }

    // MARK: - Evolve (section 17.1)

    /// Pass 1's neighbour root, 50/50 from two roots whose perfect fifth is in the scale. Drawn from
    /// the anchor's seed, so pass 2 knows where pass 1 went.
    static func neighbour(of anchor: SongState) -> (pc: Int, degree: String) {
        let choices: [String]
        switch anchor.frame.mode {
        case .Lydian: choices = ["2", "5"]   // not IV: the raised 4th's fifth is out of the scale
        case .Dorian, .Mixolydian, .Aeolian: choices = ["4", "b7"]
        default: choices = ["4", "5"]
        }
        var r = SeededRNG(seed: anchor.globalSeed ^ 0x7E0B_A2E1_6B0E_A017)
        let degree = choices[r.nextInt(upperBound: 2)]
        return ((keySemitone(anchor.frame.key) + degreeSemitone(degree)) % 12, degree)
    }

    static func scale(of anchor: SongState) -> Set<Int> {
        let key = keySemitone(anchor.frame.key) % 12
        return Set(anchor.frame.mode.intervals.map { (key + $0) % 12 })
    }

    /// Pass 1, "Drift": the home voicing struck at step 0, 4 bars, then a morph to the neighbour
    /// root; stacked fifths from about halfway; faster evolve swaps (18 to 24 s).
    static func pass1Script(anchor: SongState, passBars: Int) -> (script: TombaScript, headline: String) {
        let tonic = keySemitone(anchor.frame.key) % 12
        let n     = neighbour(of: anchor)
        let morph = Int((morphSeconds * Double(anchor.frame.tempo) / 15.0).rounded())
        let end   = passBars * 16
        let drift = 4 * 16
        let stack = Swift.max(drift + morph, passBars / 2 * 16)
        let flips = flipsRegister(seed: anchor.globalSeed)
        let low   = anchor.isZenTombaLow != flips          // the register pass 1 plays
        var targets = [TombaTarget(step: 0, rootPC: tonic, voicing: .openFifth, parts: 5, logText: nil, low: low),
                       TombaTarget(step: drift, rootPC: n.pc, voicing: .openFifth, parts: 5,
                                   logText: nil, chordLogTag: "Chord shift", low: low)]
        if stack + morph < end {
            targets.append(TombaTarget(step: stack, rootPC: n.pc, voicing: .stackedFifths, parts: 5,
                                       logText: "Stack fifths", low: low))
        }
        let script = TombaScript(targets: targets, endStep: end, evolveUntilStep: end,
                                 evolveSeconds: fastEvolveSeconds, tempo: anchor.frame.tempo,
                                 scalePCs: scale(of: anchor), staggerOpen: false)
        // A flip names the register it plays: "Evolve 1: drifting to Bb high".
        return (script, "Evolve 1: drifting to \(pcName(n.pc))" + (flips ? " " + registerWord(low: low) : ""))
    }

    /// Pass 2, "Weather": struck on pass 1's last voicing, home to the tonic's open fifths in the
    /// first 20 seconds, then thin (the two upper parts rest through the middle third of what is left,
    /// back at least 3 bars before the outro join) or thicken (a sixth part on top), 50/50.
    static func pass2Script(anchor: SongState, passBars: Int, rng: inout SeededRNG) -> (script: TombaScript, headline: String) {
        let tonic = keySemitone(anchor.frame.key) % 12
        let n     = neighbour(of: anchor)
        let morph = Int((morphSeconds * Double(anchor.frame.tempo) / 15.0).rounded())
        let end   = passBars * 16
        let home  = 16
        let settled = home + morph
        // Pass 2 opens in the register pass 1 played and comes home to the song's own.
        let flips   = flipsRegister(seed: anchor.globalSeed)
        let songLow   = anchor.isZenTombaLow
        var targets = [TombaTarget(step: 0, rootPC: n.pc, voicing: .stackedFifths, parts: 5, logText: nil, low: songLow != flips),
                       TombaTarget(step: home, rootPC: tonic, voicing: .openFifth, parts: 5, logText: nil, low: songLow)]
        // The thin and its return cross over 8 seconds (an evolve swap's crossfade), not 20: a pass 2
        // of 16 to 20 bars has no room for two more 20-second morphs after the home one.
        let quick = Int((thinSeconds * Double(anchor.frame.tempo) / 15.0).rounded())
        let thin = rng.nextDouble() < 0.5
        let back = end - 3 * 16 - quick            // the upper parts' return settles 3 bars before the join
        let rest = settled + (back - settled) / 3
        var density = "thickening"
        if thin, back - rest >= quick {
            targets.append(TombaTarget(step: rest, rootPC: tonic, voicing: .openFifth, parts: 3,
                                       logText: "Thin to three parts", morphSeconds: thinSeconds, low: songLow))
            targets.append(TombaTarget(step: Swift.max(rest + quick, settled + 2 * (back - settled) / 3), rootPC: tonic,
                                       voicing: .openFifth, parts: 5, logText: "Swell back in",
                                       morphSeconds: thinSeconds, low: songLow))
            density = "thinning"
        } else if settled < end - 16 {
            targets.append(TombaTarget(step: settled, rootPC: tonic, voicing: .openFifth, parts: 6,
                                       logText: "Add a top part", low: songLow))
        }
        let script = TombaScript(targets: targets, endStep: end, evolveUntilStep: end - 4 * 16,
                                 evolveSeconds: bodyEvolveSeconds, tempo: anchor.frame.tempo,
                                 scalePCs: scale(of: anchor), staggerOpen: false)
        // A flip names the register it comes back to: "Evolve 2: home high, thinning".
        let headline = "Evolve 2: home" + (flips ? " " + registerWord(low: songLow) : "") + ", \(density)"
        return (script, headline)
    }

    /// An Evolve pass as a SongState: notes on Pads only, the pass's headline as its one log line,
    /// and its changes as step annotations (0-based within the pass). Seeds are random per pass.
    static func evolvePass(anchor: SongState, pass: Int, passBars: Int) -> SongState {
        var rng = SeededRNG(seed: UInt64.random(in: .min ... .max))
        let built = pass == 1 ? pass1Script(anchor: anchor, passBars: passBars)
                              : pass2Script(anchor: anchor, passBars: passBars, rng: &rng)
        let out = play(built.script, rng: &rng)
        var events = Array(repeating: [MIDIEvent](), count: kTrackCount)
        events[kTrackPads] = out.events
        let structure = SongStructure(sections: [], chordPlan: [],
                                      introStyle: anchor.structure.introStyle,
                                      outroStyle: anchor.structure.outroStyle)
        return SongState(frame: anchor.frame.withTotalBars(passBars), structure: structure,
                         trackEvents: events,
                         generationLog: [GenerationLogEntry(tag: logTag, description: built.headline)],
                         stepAnnotations: annotations(out.log),
                         copyingStyleFieldsFrom: anchor)
    }

    /// The filter tides at Evolve's joins: in as pass 1 begins, out ahead of pass 2 (section 17.1, item 8).
    /// `boundaries` are the tide steps in order; the first is pass 1's.
    static func boundaryTideIsIn(step: Int, boundaries: [Int]) -> Bool {
        boundaries.first == step
    }

    /// Pass 2's tide out starts this many bars before pass 2 (Zack, 2026-12-09; it started on the join, then 4 bars, trimmed to 3), so
    /// the filter is darkest as the Pads colour swaps and reopens onto the new pass. At 72 bpm three bars is
    /// 10 seconds, so a 16 to 24 second tide is dark through its hold (40 to 60 percent of its length)
    /// around the join. Pass 1's tide in stays on its join: it is dark at once, so a lead would only
    /// step dark in the middle of the drone.
    static let tideLeadBars = 3

    // MARK: - The space

    /// The song's base cutoff for the Pads sweep: 1500 Hz ±15 percent, Tomba's filter weather. A pure
    /// function of the seed, so live playback and export agree.
    static func baseCutoff(seed: UInt64, low: Bool = false) -> Float {
        var r = SeededRNG(seed: seed ^ 0x70B8_A017_CE11_F17E)
        return (low ? lowBaseHz : 1500) * Float(0.85 + 0.30 * r.nextDouble())
    }
    /// The sweep's top, after Tomba's FILTER knob.
    static let sweepTopHz: Float = 9000
    /// The Pads sweep's floor and half range for a register: playback and export both read it, so
    /// Evolve 1's flipped window sweeps the same in each.
    static func sweepRange(seed: UInt64, low: Bool) -> (floor: Float, half: Float) {
        let floor = baseCutoff(seed: seed, low: low)
        return (floor, ((low ? lowSweepTopHz : sweepTopHz) - floor) / 2)
    }
    /// The sweep's rate: one slow cycle about every 33 seconds.
    static let sweepHz: Double = 0.03
}

extension SongState {
    /// An Ambient Zen song whose Tomba dial is set (AMB-PADS-017): one drone on Pads, every other
    /// track empty. Computed from the seed, so no copy method changes and a reload gives the same
    /// answer. It draws the dials, so read it once per song, never in the playback tick.
    var isZenTomba: Bool { isAmbientZen && AmbientZenDials.draw(seed: globalSeed).tomba }
    /// A Tomba song on the low voicing (AMB-PADS-017 "Tomba Drone low").
    var isZenTombaLow: Bool {
        guard isAmbientZen else { return false }
        let d = AmbientZenDials.draw(seed: globalSeed)
        return d.tomba && d.tombaLow
    }
}
