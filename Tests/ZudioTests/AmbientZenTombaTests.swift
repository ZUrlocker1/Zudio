// AmbientZenTombaTests.swift — AMB-PADS-017 Tomba Drone (docs/Ambient-Zen-plan.md, section 17).
//
// Run with:
//   swift test --filter AmbientZenTombaTests
//
// A Tomba song plays Pads alone, in the scale, with nothing a semitone or a minor ninth apart
// sounding together, and every part ends by the end of the song. The same holds for both Evolve passes.

import Testing
import Foundation
@testable import Zudio

@Suite struct AmbientZenTombaTests {

    /// Tomba songs from consecutive seeds (the dial is about 45 percent of Zen songs).
    private func tombaSongs(_ count: Int) -> [SongState] {
        var songs: [SongState] = []
        var seed: UInt64 = 5_000
        while songs.count < count, seed < 5_000 + 2_000 {
            let s = SongGenerator.generate(seed: seed, style: .ambient, forceAmbientZen: true)
            if s.isZenTomba { songs.append(s) }
            seed += 1
        }
        return songs
    }

    /// The pitch classes of the song's key and mode.
    private func scale(_ s: SongState) -> Set<Int> { AmbientZenTomba.scale(of: s) }

    private func check(_ events: [MIDIEvent], scale: Set<Int>, endStep: Int, _ label: String) {
        for e in events {
            #expect(scale.contains(Int(e.note) % 12), "\(label): note \(e.note) is not in the scale")
            #expect(e.stepIndex + e.durationSteps <= endStep, "\(label): a note runs past the end")
        }
        for a in events {
            for b in events where a.stepIndex < b.stepIndex + b.durationSteps && b.stepIndex < a.stepIndex + a.durationSteps {
                #expect(!AmbientZenPlan.rubs(Int(a.note), Int(b.note)), "\(label): \(a.note) and \(b.note) sound together")
            }
        }
    }

    @Test func songBodyIsPadsOnlyAndClean() {
        let songs = tombaSongs(12)
        #expect(songs.count == 12)
        for s in songs {
            for t in 0..<kTrackCount where t != kTrackPads {
                #expect(s.trackEvents[t].isEmpty, "seed \(s.globalSeed): track \(t) is not empty")
            }
            #expect(!s.trackEvents[kTrackPads].isEmpty)
            check(s.trackEvents[kTrackPads], scale: scale(s), endStep: s.frame.totalBars * 16, "seed \(s.globalSeed)")
        }
    }

    /// The low drone and the Evolve register flip: low is about a quarter of Tomba songs, the flip is half,
    /// Evolve 1 names the register it plays only when it flips, and Evolve 2 names the one it returns to.
    @Test func lowDroneAndEvolveFlip() {
        let songs = tombaSongs(40)
        let low = songs.filter(\.isZenTombaLow).count
        #expect(low > 3 && low < 20, "low songs: \(low) of 40")
        var flips = 0
        for s in songs {
            let flip = AmbientZenTomba.flipsRegister(seed: s.globalSeed)
            if flip { flips += 1 }
            let p1 = AmbientZenTomba.evolvePass(anchor: s, pass: 1, passBars: 36).generationLog[0].description
            let p2 = AmbientZenTomba.evolvePass(anchor: s, pass: 2, passBars: 18).generationLog[0].description
            let p1Word = flip ? (s.isZenTombaLow ? "high" : "low") : nil
            let p2Word = flip ? (s.isZenTombaLow ? "low" : "high") : nil
            for (text, word) in [(p1, p1Word), (p2, p2Word)] {
                for w in ["low", "high"] { #expect(text.contains(w) == (w == word), "seed \(s.globalSeed): \(text)") }
            }
        }
        #expect(flips > 8 && flips < 32, "flips: \(flips) of 40")
        // A low voicing keeps the floor, stays ascending with no repeated note, and sits under the high one.
        let scalePCs: Set<Int> = [0, 2, 4, 5, 7, 9, 11]
        for pc in 0..<12 {
            for v in [TombaVoicing.openFifth, .stackedFifths] {
                let hi = AmbientZenTomba.pitches(rootPC: pc, voicing: v, parts: 5, scale: scalePCs)
                let lo = AmbientZenTomba.pitches(rootPC: pc, voicing: v, parts: 5, scale: scalePCs, low: true)
                #expect(lo.count == 5 && lo == lo.sorted() && Set(lo).count == 5, "pc \(pc): \(lo)")
                #expect(lo[0] == hi[0] && lo.last! <= hi.last!, "pc \(pc): \(lo) vs \(hi)")
            }
        }
    }

    @Test func evolvePassesAreCleanAndLogOnce() {
        for s in tombaSongs(8) {
            for (pass, bars) in [(1, 36), (2, 18)] {
                let p = AmbientZenTomba.evolvePass(anchor: s, pass: pass, passBars: bars)
                for t in 0..<kTrackCount where t != kTrackPads { #expect(p.trackEvents[t].isEmpty) }
                #expect(!p.trackEvents[kTrackPads].isEmpty)
                check(p.trackEvents[kTrackPads], scale: scale(s), endStep: bars * 16, "seed \(s.globalSeed) pass \(pass)")
                #expect(p.generationLog.count == 1 && p.generationLog[0].tag == AmbientZenTomba.logTag)
                #expect(!p.generationLog[0].description.contains("bars)"), "the headline carries no details")
            }
        }
    }

    @Test func chordMovesKeepTheirGap() {
        for s in tombaSongs(8) {
            let moves = s.stepAnnotations.filter { $0.value.contains { $0.tag == "Chord shift" || $0.tag == "Return" } }
                .keys.sorted()
            let gap = Int((AmbientZenTomba.minMoveGapSeconds * Double(s.frame.tempo) / 15.0).rounded())
            for (a, b) in zip(moves, moves.dropFirst()) {
                #expect(b - a >= gap - 16, "seed \(s.globalSeed): moves \(b - a) steps apart")   // annotations sit on the bar
            }
        }
    }

    @Test func sameSeedSamePlayAndFixedShare() {
        let a = tombaSongs(2), b = tombaSongs(2)
        #expect(a.map { $0.trackEvents[kTrackPads].map(\.stepIndex) } == b.map { $0.trackEvents[kTrackPads].map(\.stepIndex) })
        #expect(AmbientZenTomba.tombaShare == 0.45)
    }
}
