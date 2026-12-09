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
            let moves = s.stepAnnotations.filter { $0.value.contains { $0.description.hasPrefix("moves to") || $0.description.hasPrefix("returns to") } }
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
