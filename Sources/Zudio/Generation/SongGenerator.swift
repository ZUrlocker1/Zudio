// SongGenerator.swift — top-level 10-step generation pipeline
// Copyright (c) 2026 Zack Urlocker
// All steps must complete in order. Outputs a fully populated SongState.

import Foundation

struct SongGenerator {

    /// Single source of truth for Ambient audio texture filenames.
    /// Referenced in both generateAmbient and regenerateTrack — add new files here only.
    static let ambientAudioFilePool: [String] = [
        "light_rain.m4a", "rain-and-thunder.m4a", "ocean_waves.m4a",
        "zen-bells.m4a", "wind-stoorm.m4a", "desert-winds.m4a",
        "long_lake_loons.m4a"
    ]

    // MARK: - Public entry points

    /// Full generation from scratch. Key/tempo overrides from UI selectors (nil = random).
    static func generate(
        keyOverride: String? = nil,
        tempoOverride: Int? = nil,
        moodOverride: Mood? = nil,
        style: MusicStyle = .kosmic,
        forceBassRuleID:      String? = nil,
        forceDrumRuleID:      String? = nil,
        forceArpRuleID:       String? = nil,
        forcePadsRuleID:      String? = nil,
        forceLeadRuleID:      String? = nil,
        forceTexRuleID:       String? = nil,
        forcePercussionStyle: PercussionStyle? = nil,
        forceBridge:          Bool    = false,
        useBrushKit:          Bool    = false,
        forceBluesVariation:  Bool    = false,
        forceSohoVariation:   Bool    = false,
        forbidSohoVariation:  Bool    = false,
        forceAmbientPianoRule: String? = nil,
        forceAmbientZen:      Bool    = false
    ) -> SongState {
        let globalSeed = UInt64.random(in: .min ... .max)
        return generate(seed: globalSeed, keyOverride: keyOverride, tempoOverride: tempoOverride,
                        moodOverride: moodOverride, style: style,
                        forceBassRuleID: forceBassRuleID, forceDrumRuleID: forceDrumRuleID,
                        forceArpRuleID: forceArpRuleID,
                        forcePadsRuleID: forcePadsRuleID, forceLeadRuleID: forceLeadRuleID,
                        forceTexRuleID: forceTexRuleID, forcePercussionStyle: forcePercussionStyle,
                        forceBridge: forceBridge,
                        useBrushKit: useBrushKit,
                        forceBluesVariation: forceBluesVariation,
                        forceSohoVariation: forceSohoVariation,
                        forbidSohoVariation: forbidSohoVariation,
                        forceAmbientPianoRule: forceAmbientPianoRule,
                        forceAmbientZen: forceAmbientZen)
    }

    /// Deterministic generation from an explicit seed (for reproducible test runs).
    static func generate(
        seed: UInt64,
        keyOverride: String? = nil,
        tempoOverride: Int? = nil,
        moodOverride: Mood? = nil,
        style: MusicStyle = .kosmic,
        forceBassRuleID:      String? = nil,
        forceDrumRuleID:      String? = nil,
        forceArpRuleID:       String? = nil,
        forcePadsRuleID:      String? = nil,
        forceLeadRuleID:      String? = nil,
        forceTexRuleID:       String? = nil,
        forcePercussionStyle: PercussionStyle? = nil,
        forceBridge:          Bool    = false,
        useBrushKit:          Bool    = false,
        forceBluesVariation:  Bool    = false,
        forceSohoVariation:   Bool    = false,
        forbidSohoVariation:  Bool    = false,
        forceAmbientPianoRule: String? = nil,
        forceAmbientZen:      Bool    = false,
        forceAmbientBase:     Bool    = false,
        forceSubstyle:        String? = nil,
        forceMotorikSync:     String? = nil,
        forceMotorikLock:     String? = nil
    ) -> SongState {
        switch style {
        case .kosmic:
            return generateKosmic(seed: seed, keyOverride: keyOverride, tempoOverride: tempoOverride,
                                  moodOverride: moodOverride,
                                  forceBassRuleID: forceBassRuleID, forceArpRuleID: forceArpRuleID,
                                  forcePadsRuleID: forcePadsRuleID, forceLeadRuleID: forceLeadRuleID,
                                  forceTexRuleID: forceTexRuleID, forcePercussionStyle: forcePercussionStyle,
                                  forceBridge: forceBridge,
                                  forceSubstyle: forceSubstyle)
        case .motorik:
            return generateMotorik(seed: seed, keyOverride: keyOverride, tempoOverride: tempoOverride,
                                   moodOverride: moodOverride,
                                   forceBassRuleID:   forceBassRuleID,
                                   forceDrumRuleID:   forceDrumRuleID,
                                   forceRhythmRuleID: forceArpRuleID,
                                   forceLeadRuleID:   forceLeadRuleID,
                                   forceSubstyle:     forceSubstyle,
                                   forceSync:         forceMotorikSync,
                                   forceLock:         forceMotorikLock)
        case .ambient:
            return generateAmbient(seed: seed, keyOverride: keyOverride, tempoOverride: tempoOverride,
                                   moodOverride: moodOverride,
                                   forceBassRuleID: forceBassRuleID, forceArpRuleID: forceArpRuleID,
                                   forcePadsRuleID: forcePadsRuleID, forceLeadRuleID: forceLeadRuleID,
                                   forceTexRuleID: forceTexRuleID, forcePercussionStyle: forcePercussionStyle,
                                   forceBridge: forceBridge,
                                   useBrushKit: useBrushKit,
                                   forceAmbientPianoRule: forceAmbientPianoRule,
                                   forceAmbientZen: forceAmbientZen,
                                   forceAmbientBase: forceAmbientBase)
        case .chill:
            return ChillBassSlides.annotated(generateChill(
                                 seed: seed, keyOverride: keyOverride, tempoOverride: tempoOverride,
                                 moodOverride: moodOverride,
                                 forceBassRuleID: forceBassRuleID,
                                 forceDrumRuleID: forceDrumRuleID,
                                 forcePadsRuleID: forcePadsRuleID,
                                 forceLeadRuleID: forceLeadRuleID,
                                 forceRhythmRuleID: forceArpRuleID,
                                 forceTexRuleID: forceTexRuleID,
                                 forceBluesVariation: forceBluesVariation,
                                 forceSohoVariation: forceSohoVariation,
                                 forbidSohoVariation: forbidSohoVariation))
        }
    }

    // MARK: - Motorik generation (original path, unchanged)

    private static func generateMotorik(
        seed: UInt64,
        keyOverride: String? = nil,
        tempoOverride: Int? = nil,
        moodOverride: Mood? = nil,
        forceBassRuleID:   String? = nil,
        forceDrumRuleID:   String? = nil,
        forceRhythmRuleID: String? = nil,
        forceLeadRuleID:   String? = nil,
        forceSubstyle:     String? = nil,
        forceSync:         String? = nil,
        forceLock:         String? = nil
    ) -> SongState {
        var rng = SeededRNG(seed: seed)

        // Motorik substyle: Noir/Arcade/base. Production split: 15/17/68. The song records the
        // result (forced["Substyle"], forced["Sync"]), so a later share change can't move it. The
        // roll is still drawn when a substyle is forced, so every later draw stays in place.
        let substyleRoll = rng.nextDouble()
        let isNoir    = forceSubstyle.map { $0 == "Noir" } ?? (substyleRoll < 0.15)
        let isArcade  = forceSubstyle.map { $0 == "Arcade" } ?? (!isNoir && substyleRoll < 0.32)
        // Bass distortion: 20% of regular (non-Noir, non-Arcade) Motorik songs get Dist. on bass by default.
        let motorikBassDistortion = !isNoir && !isArcade && rng.nextDouble() < 0.20
        // Noir distortion: 75% chance independently for Bass and Rhythm.
        let motorikNoirBassDistortion    = isNoir && rng.nextDouble() < 0.75
        let motorikNoirRhythmDistortion  = isNoir && rng.nextDouble() < 0.75

        // Kraftwerk sync — base Motorik only, never Noir or Arcade. A coupled group of
        // tracks adopts machine-like rules while the rest draw normal rotation; this is a
        // flavour within base Motorik, not a fourth substyle.
        //
        // Split of BASE songs: none 80 / rhythmSection 8 / sequenceLock 7 / machineVoice 5.
        // At the 60% base share that is roughly 12% of Motorik output overall.
        //
        // The roll uses a SEPARATE stream derived from the seed, never the shared `rng`.
        // Drawing from `rng` here would shift every subsequent draw and change what every
        // previously generated Motorik song produces from the same seed — saved songs would
        // no longer reproduce. A derived stream leaves the main sequence untouched, so this
        // change is invisible to every song that does not draw a sync.
        var syncRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 64))
        let syncRoll = syncRNG.nextDouble()
        let motorikSync: MotorikSync = {
            guard !isNoir && !isArcade else { return .none }
            if let f = forceSync, let sync = MotorikSync(rawValue: f) { return sync }
            // 32.8% of base Motorik, which is 20% of all Motorik once Noir and Arcade are
            // excluded. The three groups keep their original 8:7:5 proportions to each other.
            if syncRoll < 0.672 { return .none }
            if syncRoll < 0.803 { return .rhythmSection }
            if syncRoll < 0.916 { return .sequenceLock }
            return .machineVoice
        }()

        // Motorik Lock: a coupled flavour of base Motorik (docs/motorik-plan.md, "Motorik Lock").
        // One draw sets Drums, Bass and Lead 1 to a Neu!-leaning subset and the tempo to 128-138
        // around 132, and pulls Pads, Rhythm, Lead 2 and Texture toward their sparser rules.
        // Like the sync roll it uses its OWN stream, and every value is drawn whether or not the
        // song is a Lock song, so no other decision in any song moves. Never with a sync group,
        // Noir or Arcade. The song records the result (forced["Lock"]), so a later share change
        // cannot move it. A song that arrives with a recorded substyle but no Lock entry (saved
        // before this existed) never rolls one.
        var lockRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 77))
        let lockRoll  = lockRNG.nextDouble()
        let lockDrums = ["MOT-DRUM-001", "MOT-DRUM-003", "MOT-DRUM-002"][lockRNG.weightedPick([0.40, 0.40, 0.20])]
        let lockBass  = ["MOT-BASS-004", "MOT-BASS-002", "MOT-BASS-001"][lockRNG.weightedPick([0.40, 0.35, 0.25])]
        let lockLead  = ["MOT-LD1-001", "MOT-LD1-031", "MOT-LD1-005", "MOT-LD1-021"][lockRNG.weightedPick([0.45, 0.35, 0.10, 0.10])]
        let lockTempoU = lockRNG.nextDouble()
        let isLock: Bool = {
            guard !isNoir && !isArcade && !motorikSync.isActive else { return false }
            if let f = forceLock { return f == "true" }
            if forceSubstyle != nil { return false }
            // 18% of the sync-free base songs: about 12% of base Motorik, 8% of all Motorik
            // (base is 68% of Motorik, and 67% of base songs carry no sync).
            return lockRoll < 0.18
        }()
        // Triangular 128...138, peak 132.
        let lockTempo: Int = {
            let a = 128.0, c = 132.0, b = 138.0
            let u = lockTempoU
            let t = u < (c - a) / (b - a)
                ? a + (u * (b - a) * (c - a)).squareRoot()
                : b - ((1 - u) * (b - a) * (b - c)).squareRoot()
            return Int(t.rounded())
        }()
        let drumForce = forceDrumRuleID ?? (isLock ? lockDrums : nil)
        let bassForce = forceBassRuleID ?? (isLock ? lockBass : nil)
        let leadForce = forceLeadRuleID ?? (isLock ? lockLead : nil)
        let frameTempo = tempoOverride ?? (isLock ? lockTempo : nil)

        // Step 1 — Global musical frame
        let frame = MusicalFrameGenerator.generate(
            rng: &rng,
            keyOverride: keyOverride,
            tempoOverride: frameTempo,
            moodOverride: moodOverride,
            motorikNoir: isNoir,
            motorikArcade: isArcade, kraftwerkSync: motorikSync.isActive
        )

        // Step 2 — Song structure + chord plan
        let structure = StructureGenerator.generate(frame: frame, rng: &rng, arcade: isArcade)

        // Derived once here and passed to everyone who needs it: the Texture rules place events
        // against these bars, the drum pass marks their seams, and the dropout itself applies
        // them. Deriving it in more than one place invites the copies to drift apart.
        let syncWindows = syncDropoutWindows(sync: motorikSync, totalBars: frame.totalBars, seed: seed)

        // Step 3 — Tonal governance map
        let tonalMap = TonalGovernanceBuilder.build(frame: frame, structure: structure)

        // Steps 4–9 — Per-track MIDI event generation
        var trackEvents = [[MIDIEvent]](repeating: [], count: kTrackCount)

        // Each track gets its own deterministically-derived RNG
        var drumRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackDrums))
        var bassRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackBass))
        var padsRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackPads))
        var lead1RNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead1))
        var lead2RNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead2))
        var rhythmRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackRhythm))
        var texRNG    = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackTexture))

        // Step 4 — Drums
        var drumRules: Set<String> = []
        trackEvents[kTrackDrums]   = DrumGenerator.generate(frame: frame, structure: structure, rng: &drumRNG, usedRuleIDs: &drumRules, forceRuleID: drumForce, noirVariation: isNoir, arcadeVariation: isArcade, sync: motorikSync)

        // Step 5 — Lead 1 (generated before Bass so bass can react to melodic density)
        var lead1Rules: Set<String> = []
        var lead2Rules: Set<String> = []
        // The base Motorik breakdown windows are known before Lead 1 is written, so a hook rule can
        // lay its statements around them instead of losing them to the breakdown cut at step 12.5.
        // A hook rule has no solo range, so these are the same windows that step computes. For a
        // solo rule the cut drops a window the solo overlaps, so its short returns may keep clear
        // of a breakdown that never happens; never the reverse, as songs are long enough (96 bars
        // or more) that dropping the first window can't let a second one in.
        let earlyBreakdownBars = (!isNoir && !isArcade && !motorikSync.isActive)
            ? Set(breakdownWindows(totalBars: frame.totalBars, seed: seed, avoiding: nil).flatMap { Array($0) }) : []
        let (lead1Events, ld1Solo) = LeadGenerator.generateLead1(frame: frame, structure: structure, tonalMap: tonalMap, rng: &lead1RNG, usedRuleIDs: &lead1Rules, forceLeadRuleID: leadForce, noirVariation: isNoir, arcadeVariation: isArcade, sync: motorikSync, breakdownBars: earlyBreakdownBars)
        trackEvents[kTrackLead1] = lead1Events

        // When Lead 1 picks a dense arp rule, bias Bass and Lead 2 toward sparse/pulse roles.
        let arcadeDenseMelody = isArcade && !lead1Rules.isDisjoint(with: arcadeDenseArpRules)

        // Step 6 — Bass
        var bassRules: Set<String> = []
        trackEvents[kTrackBass]    = BassGenerator.generate(frame: frame, structure: structure, tonalMap: tonalMap, rng: &bassRNG, usedRuleIDs: &bassRules, forceRuleID: bassForce, noirVariation: isNoir, arcadeVariation: isArcade, arcadeDenseMelody: arcadeDenseMelody, sync: motorikSync)

        // Step 7 — Pads
        var padRules: Set<String> = []
        trackEvents[kTrackPads]    = PadsGenerator.generate(frame: frame, structure: structure, tonalMap: tonalMap, rng: &padsRNG, usedRuleIDs: &padRules, noirVariation: isNoir, arcadeVariation: isArcade, lock: isLock)

        // Step 8 — Lead 2
        // Noir always suppresses Lead 2 — skip generation entirely (lead2RNG is not consumed elsewhere)
        if !isNoir {
            trackEvents[kTrackLead2] = LeadGenerator.generateLead2(frame: frame, structure: structure, tonalMap: tonalMap, lead1Events: lead1Events, rng: &lead2RNG, usedRuleIDs: &lead2Rules, solo: ld1Solo, arcadeVariation: isArcade, arcadeDenseMelody: arcadeDenseMelody, lock: isLock)
        }

        // Step 8 — Rhythm
        var rhythmRules: Set<String> = []
        trackEvents[kTrackRhythm]  = RhythmGenerator.generate(frame: frame, structure: structure, tonalMap: tonalMap, rng: &rhythmRNG, usedRuleIDs: &rhythmRules, forceRuleID: forceRhythmRuleID, noirVariation: isNoir, arcadeVariation: isArcade, sync: motorikSync, lock: isLock)

        if motorikSync.includes(kTrackRhythm) {
            // Applied before Lead 2 derives from Rhythm, so the partner rules inherit the
            // variation rather than drifting out of unison with it.
            trackEvents[kTrackRhythm] = limitIdenticalBars(
                trackEvents[kTrackRhythm], trackIndex: kTrackRhythm,
                totalBars: frame.totalBars, seed: seed)
        }

        // Step 8b — Kraftwerk sync: Lead 2 is locked to Rhythm.
        //
        // Both partner rules are derived from Rhythm's ACTUAL events, so this has to run after
        // Rhythm rather than at step 8 where Lead 2 is normally generated — the earlier pass has
        // no Rhythm track to read yet, and whatever it produced is replaced here.
        //
        // It never draws a normal Motorik rule: a melodic Lead 2 over a rigid two-pitch-class
        // sequencer is exactly the incoherence the sync design exists to prevent. Variety
        // comes from presence versus absence, which is why the split is partner 65 / silent 35 —
        // doubling appears in two of the three corpus files, common but not universal.
        var syncLead2Partners = false
        if motorikSync.includes(kTrackRhythm) {
            var lead2SyncRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 67))
            lead2Rules.removeAll()
            let partner = kraftwerkLead2(rhythm: trackEvents[kTrackRhythm],
                                         rhythmIsOctaveUnison: rhythmRules.contains("MOT-RTHM-014"),
                                         totalBars: frame.totalBars, rng: &lead2SyncRNG)
            trackEvents[kTrackLead2] = partner.events
            lead2Rules.insert(partner.ruleID)
            syncLead2Partners = partner.isPartner
        }

        // Step 9 — Texture
        var texRules: Set<String> = []
        trackEvents[kTrackTexture] = TextureGenerator.generate(frame: frame, structure: structure, tonalMap: tonalMap, rng: &texRNG, usedRuleIDs: &texRules, noirVariation: isNoir, arcadeVariation: isArcade, sync: motorikSync, syncWindows: syncWindows, lock: isLock)

        // Step 10 — Collision / density simplification pass
        trackEvents = DensitySimplifier.simplify(trackEvents: trackEvents, frame: frame, structure: structure,
                                                 exemptTracks: motorikSync.isActive ? [kTrackLead2] : [])

        // Step 10.5 — Arrangement filter: spotlight rotation so 3+ melodic tracks don't all peak together
        trackEvents = ArrangementFilter.apply(trackEvents: trackEvents, frame: frame, structure: structure, seed: seed, solo: ld1Solo, arcadeVariation: isArcade, exemptTracks: motorikSync.isActive ? motorikSync.tracks + [kTrackLead2] : [],
                                              phraseTracks: lead1Rules.contains(where: HookLeadEngine.isMotorikHookRule) ? [kTrackLead1] : [],
                                              maxSilentBars: isNoir ? [:] : [kTrackLead1: LeadGenerator.maxLead1SilentBars])

        // Step 10.7 — Pads gate: when Lead 1 is on a solo rule (< 30 notes), thin pads outside
        // the solo window to avoid a dense shimmer wall with nothing cutting through it.
        // The shorter returns of the solo keep their pads and are left out of the note count, so
        // a song's gate is the one it had with the full solo alone.
        if !ld1Solo.isEmpty,
           trackEvents[kTrackLead1].filter({ ev in !ld1Solo.short.contains { $0.contains(ev.stepIndex / 16) } }).count < 30 {
            let soloBars = ld1Solo.allBars
            var padGateRNG = SeededRNG(seed: seed &+ 0xE1)
            trackEvents[kTrackPads] = trackEvents[kTrackPads].filter { ev in
                soloBars.contains(ev.stepIndex / 16) || padGateRNG.nextDouble() < 0.70
            }
        }

        // Step 11 — Harmonic filter: clash guard, register separation, velocity arc.
        // MOT-LD1-028 Chromatic Descent (retired, forced only) bypasses Pass A: its chromatic
        // passing tones are intentional and would be wiped by the avoidTones filter.
        let isLD1012 = lead1Rules.contains("MOT-LD1-028")
        // Hook rules skip Pass A as well: their held notes are already moved off avoid tones, and
        // the clash guard would cut notes out of the hook, such as Hallogallo's opening fourth.
        let isHookRule = lead1Rules.contains(where: HookLeadEngine.isMotorikHookRule)
        trackEvents = HarmonicFilter.apply(trackEvents: trackEvents, frame: frame, structure: structure,
                                           skipLead1ClashFilter: isLD1012 || isHookRule,
                                           uniformLead1Lift: isHookRule)

        // Step 11.5 — MOT-LD1-028 phrase cleanup: rest windows can strand a single held note
        // between silences. Threshold is 2 (not 3) because its phrases can be legitimately
        // short once HarmonicFilter no longer strips their chromatic notes.
        if isLD1012 {
            trackEvents[kTrackLead1] = removeIsolatedPhrases(
                trackEvents[kTrackLead1], minNotes: 2, maxGapSteps: 16)
        }

        // Step 12 — Pattern evolver: gradual bass mutation across evolution windows
        trackEvents = PatternEvolver.apply(trackEvents: trackEvents, frame: frame, structure: structure, tonalMap: tonalMap, seed: seed, skipForKraftwerkBass: !bassRules.isDisjoint(with: PatternEvolver.kraftwerkBassRules))

        // Step 12.5 — Base Motorik breakdown: Lead 1, Lead 2 and Rhythm drop out together while
        // drums, bass, pads and texture carry the groove. Applied before the drum pass so the
        // fills see it. A sync has its own dropout; Noir and Arcade take none.
        let isBaseMotorik = !isNoir && !isArcade && !motorikSync.isActive
        let breakdowns = isBaseMotorik
            ? breakdownWindows(totalBars: frame.totalBars, seed: seed, avoiding: ld1Solo.main) : []
        let breakdownSteps = breakdowns.map { ($0.lowerBound * 16)..<($0.upperBound * 16) }

        // Step 12.6 — Lead 2 gap answers (MOT-LD2-001 to 004 and 006). Written now, from the Lead 1 the
        // listener hears: after ArrangementFilter and HarmonicFilter, without the breakdown
        // windows and, in a sync that includes Lead 1, without the sync dropout windows that
        // step 13.5 cuts. Lead 2 is not in that sync, so it can answer in them. It stays out of
        // the breakdowns and a Lead 1 solo. Lead 2 was empty for DensitySimplifier and
        // ArrangementFilter, so neither thins it, and it gets its own HarmonicFilter pass.
        if let gapRule = lead2Rules.first(where: GapAnswerEngine.isGapRule) {
            var silentSteps = breakdownSteps
            if motorikSync.includes(kTrackLead1) {
                silentSteps += syncWindows.map { ($0.lowerBound * 16)..<($0.upperBound * 16) }
            }
            let lead1Heard = trackEvents[kTrackLead1].filter { ev in
                !silentSteps.contains { $0.contains(ev.stepIndex) }
            }
            let (blocked, soloBars) = GapAnswerEngine.motorikBlocking(breakdowns: breakdowns, solo: ld1Solo)
            trackEvents[kTrackLead2] = GapAnswerEngine.generate(
                ruleID: gapRule, lead1: lead1Heard, lead1RuleIDs: lead1Rules,
                frame: frame, structure: structure, tonalMap: tonalMap,
                blockedBars: blocked, soloBars: soloBars, pads: trackEvents[kTrackPads],
                band: trackEvents[kTrackBass] + trackEvents[kTrackRhythm], rng: &lead2RNG)
        }

        for track in [kTrackLead1, kTrackLead2, kTrackRhythm] {
            trackEvents[track].removeAll { ev in breakdownSteps.contains { $0.contains(ev.stepIndex) } }
        }

        // Step 13 — Drum variation engine: fills at section transitions and Lead 1 entrances,
        //            plus cymbal variations on 16+-bar identical runs
        // A fill on the bar before the sync or the breakdown leaves, and on the bar before it returns.
        let syncSeamBars = (syncWindows + breakdowns).flatMap { [$0.lowerBound - 1, $0.upperBound - 1] }
        trackEvents = DrumVariationEngine.apply(trackEvents: trackEvents, frame: frame, structure: structure, seed: seed, noirVariation: isNoir, arcadeVariation: isArcade, kraftwerkSync: motorikSync.isActive, syncBoundaryBars: syncSeamBars, syncBassIsLocked: motorikSync.includes(kTrackBass))

        // Step 13.5 — Kraftwerk sync section dropout: the whole sync leaves together for
        // two windows, while everything outside it keeps playing.
        trackEvents = applySyncDropout(trackEvents: trackEvents, sync: motorikSync,
                                       lead2Partners: syncLead2Partners,
                                       windows: syncWindows)

        // Step 13.6 — Kraftwerk sync repeat guard. Rhythm was done at step 8b.
        // EVERY track in a sync song, not only the sync's members. A non-member still
        // sits inside a Kraftwerk arrangement, and the parts most likely to run long are exactly
        // the ones left on normal rotation — a Machine Voice song's bass held 20 identical bars
        // because nothing was watching it. Drums matter doubly: the variation engine that would
        // otherwise break up a long run is skipped for every sync song.
        let guardedTracks = motorikSync.isActive ? Array(0..<kTrackCount) : []
        for track in guardedTracks where track != kTrackRhythm {
            trackEvents[track] = limitIdenticalBars(trackEvents[track], trackIndex: track,
                                                    totalBars: frame.totalBars, seed: seed)
        }

        // Title generation — Noir/Arcade titles with short words get a suffix or variant
        let title: String = {
            let raw   = TitleGenerator.generate(frame: frame, rng: &rng)
            // A Kraftwerk sync renames the song instead of taking the Noir/Arcade path —
            // those two never coexist with a sync anyway. Drawn on its own stream so adding
            // the affix does not shift the shared RNG and change the rest of the song.
            if motorikSync.isActive {
                var titleRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 65))
                return TitleGenerator.applyKraftwerkAffix(to: raw, rng: &titleRNG)
            }
            let words = raw.components(separatedBy: " ")
            let isSingleWord = words.count == 1
            if isArcade && (isSingleWord || words.contains(where: { $0.count <= 2 })) {
                let arcadeWords = ["Overdrive", "Blast", "Zap", "Warp", "1999", "Grid", "Vector", "System", "Circuit", "Level", "Zero", "2000", "4k", "Alien"]
                let prob: Double = raw.count < 12 ? 0.80 : 0.0
                if rng.nextDouble() < prob {
                    return "\(raw) \(arcadeWords[rng.nextInt(upperBound: arcadeWords.count)])"
                }
                return raw
            }
            guard isNoir && (isSingleWord || words.contains(where: { $0.count <= 2 })) else { return raw }
            let prob: Double = raw.count < 12 ? 0.75 : 0.0
            guard rng.nextDouble() < prob else { return raw }
            let appendPhrases = ["After Dark", "Apocalypse", "Midnight", "Noir"]
            let prependWords  = ["Post-Punk", "Bleak", "Darker", "Black", "Dunkel"]
            if rng.nextDouble() < 0.50 {
                return "\(raw) \(appendPhrases[rng.nextInt(upperBound: appendPhrases.count)])"
            } else {
                return "\(prependWords[rng.nextInt(upperBound: prependWords.count)]) \(raw)"
            }
        }()

        // Track suppression — drawn after title so frame/structure/title are unaffected
        if isNoir {
            // Lead 2 was already skipped above; just set the log rule
            lead2Rules = ["MOT-LD2-000"]
        }
        if isNoir && rng.nextDouble() < 0.50 {
            trackEvents[kTrackTexture] = []
            texRules = ["MOT-TEX-000"]
        }
        // Arcade: 40% texture suppression (less than Noir's 50% — still has occasional atmospheric colour)
        if isArcade && rng.nextDouble() < 0.40 {
            trackEvents[kTrackTexture] = []
            texRules = ["MOT-TEX-000"]
        }

        // Song form
        let form: SongForm = {
            if structure.bodySections.count >= 3 { return .moderateAB }
            if structure.bodySections.map({ $0.label }).contains(.B) { return .subtleAB }
            return .singleA
        }()

        // Build generation log
        let log = buildLog(
            title: title, frame: frame, structure: structure, form: form,
            drumRules: drumRules, bassRules: bassRules,
            padRules: padRules, lead1Rules: lead1Rules, lead2Rules: lead2Rules,
            rhythmRules: rhythmRules, texRules: texRules, isNoir: isNoir, isArcade: isArcade,
            sync: motorikSync, syncLead2Partners: syncLead2Partners,
            breakdown: !breakdowns.isEmpty, lock: isLock
        )

        // Base Motorik hands the log the drum pass's own fill bars, so it reports the fills that
        // were played rather than re-deriving them.
        let baseFillBars: Set<Int>? = isBaseMotorik
            ? DrumVariationEngine.computeFillBars(trackEvents: trackEvents, frame: frame, structure: structure)
                .union(syncSeamBars)
            : nil
        let stepAnnotations = buildStepAnnotations(structure: structure, trackEvents: trackEvents, frame: frame, drumRules: drumRules, solo: ld1Solo, soloRuleID: lead1Rules.sorted().first(where: LeadGenerator.isSoloRule), kraftwerkSync: motorikSync.isActive, motorikFillBars: baseFillBars, motorikBreakdowns: breakdowns)

        var forced: [String: String] = [:]
        if let r = forceBassRuleID   { forced["Bass"]   = r }
        if let r = forceDrumRuleID   { forced["Drums"]  = r }
        if let r = forceRhythmRuleID { forced["Rhythm"] = r }
        if let r = forceLeadRuleID   { forced["Lead"]   = r }
        forced["Substyle"] = isNoir ? "Noir" : isArcade ? "Arcade" : "Base"
        if !isNoir && !isArcade { forced["Sync"] = motorikSync.rawValue }
        if !isNoir && !isArcade && !motorikSync.isActive { forced["Lock"] = isLock ? "true" : "false" }

        return SongState(
            frame: frame,
            structure: structure,
            tonalMap: tonalMap,
            trackEvents: trackEvents,
            globalSeed: seed,
            trackOverrides: [:],
            title: title,
            form: form,
            style: .motorik,
            percussionStyle: .absent,
            kosmicProgFamily: .static_drone,
            generationLog: log,
            stepAnnotations: stepAnnotations,
            motorikNoirVariation: isNoir,
            motorikArcadeVariation: isArcade,
            motorikSync: motorikSync,
            motorikLock: isLock,
            motorikBassDistortion: motorikBassDistortion,
            motorikNoirBassDistortion: motorikNoirBassDistortion,
            motorikNoirRhythmDistortion: motorikNoirRhythmDistortion,
            forcedRules: forced,
            keyOverride: keyOverride,
            tempoOverride: tempoOverride,
            moodOverride: moodOverride,
            soloWindows: ld1Solo
        )
    }

    // MARK: - Kosmic generation path

    private static func generateKosmic(
        seed: UInt64,
        keyOverride: String? = nil,
        tempoOverride: Int? = nil,
        moodOverride: Mood? = nil,
        forceBassRuleID:      String? = nil,
        forceArpRuleID:       String? = nil,
        forcePadsRuleID:      String? = nil,
        forceLeadRuleID:      String? = nil,
        forceTexRuleID:       String? = nil,
        forcePercussionStyle: PercussionStyle? = nil,
        forceBridge:          Bool    = false,
        forceSubstyle:        String? = nil
    ) -> SongState {
        var rng = SeededRNG(seed: seed)

        // Step 1 — Kosmic musical frame (may activate the Drift/Dreamscape or Space sub-style)
        let (frame, percussionStylePicked, kosmicProgFamily, isKosmicDrift, isDriftDreamscape, driftVelBase, isKosmicSpace)
            = KosmicMusicalFrameGenerator.generate(
                rng: &rng,
                seed: seed,
                keyOverride: keyOverride,
                tempoOverride: tempoOverride,
                moodOverride: moodOverride,
                forceSubstyle: forceSubstyle
            )

        // Space keeps to its own drum pool: a forced base style (the curated first Kosmic song
        // forces the Electric Buddha groove) is ignored, as Drift's bass ignores forced base rules.
        let spacePercussion: Set<PercussionStyle> = [.spaceOxygenePresetBox, .minimal, .spaceOxygeneHandPercussion, .absent,
                                                       .spaceMagneticRhythmBox, .spaceBuddhaPulse]
        let percussionStyle = isKosmicSpace
            ? (forcePercussionStyle.flatMap { spacePercussion.contains($0) ? $0 : nil } ?? percussionStylePicked)
            : (forcePercussionStyle ?? percussionStylePicked)

        // Step 2 — Kosmic structure (longer sections, glacial pacing)
        // Drift: favour single_evolving heavily; Dreamscape forces single_evolving only.
        let kosmicForm: KosmicSongForm = {
            if isDriftDreamscape { return .single_evolving }
            if forceBridge {
                return rng.nextDouble() < 0.50 ? .ab : .aba
            }
            if isKosmicSpace {
                // No single_evolving: without a B section the riff never plays.
                let forms:   [KosmicSongForm] = [.ab,  .aba, .abab, .abba]
                let weights: [Double]         = [0.25, 0.30, 0.30,  0.15]
                return forms[rng.weightedPick(weights)]
            }
            if isKosmicDrift {
                // abab and abba excluded — too formally repetitive/palindromic for meditative Drift.
                // Testing: single_evolving at 30% so ~50% of songs are bridge-eligible (ab+aba).
                // For release: restore single_evolving to 40%.
                let forms:   [KosmicSongForm] = [.single_evolving, .ab,  .aba]
                let weights: [Double]         = [0.30,             0.45, 0.25]
                return forms[rng.weightedPick(weights)]
            }
            let forms:   [KosmicSongForm] = [.single_evolving, .ab,  .aba, .abab, .abba]
            let weights: [Double]         = [0.15,             0.25, 0.30, 0.18,  0.12 ]
            return forms[rng.weightedPick(weights)]
        }()
        let structure = KosmicStructureGenerator.generate(
            frame: frame,
            kosmicForm: kosmicForm,
            kosmicProgFamily: kosmicProgFamily,
            percussionStyle: percussionStyle,
            rng: &rng,
            forceBridge: forceBridge,
            isKosmicDrift: isKosmicDrift,
            isKosmicSpace: isKosmicSpace,
            seed: seed
        )

        // Step 3 — Tonal governance map (reused as-is)
        let tonalMap = TonalGovernanceBuilder.build(frame: frame, structure: structure)

        // Steps 4–9 — Per-track MIDI event generation (Kosmic generators)
        var trackEvents = [[MIDIEvent]](repeating: [], count: kTrackCount)

        var drumRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackDrums))
        var bassRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackBass))
        var padsRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackPads))
        var lead1RNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead1))
        var lead2RNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead2))
        var rhythmRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackRhythm))
        var texRNG    = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackTexture))

        // Per-song draws of the Space rules, for the log
        // Space's breaks — Lead 1 rests, the sequencer break and the fills at their edges.
        // Derived once and handed to every generator that needs it.
        let spaceArrangement = isKosmicSpace
            ? KosmicSpaceArrangement.make(structure: structure, totalBars: frame.totalBars, seed: seed)
            : nil

        // Lead 1 (must run before arpeggio so xFilesBars are known)
        var lead1Rules: Set<String> = []
        var lead1BaseRule = ""
        var xFilesBars: [Int] = []
        let kosmicLeadNotes = KosmicLeadNotes()
        trackEvents[kTrackLead1] = KosmicLeadGenerator.generateLead1(
            frame: frame, structure: structure, tonalMap: tonalMap,
            rng: &lead1RNG, usedRuleIDs: &lead1Rules, forceRuleID: forceLeadRuleID,
            lead1BaseRule: &lead1BaseRule, xFilesBars: &xFilesBars,
            isKosmicDrift: isKosmicDrift, isDriftDreamscape: isDriftDreamscape,
            driftVelocityBase: driftVelBase,
            isKosmicSpace: isKosmicSpace, spaceArrangement: spaceArrangement,
            notes: kosmicLeadNotes
        )

        // Arpeggio (rhythm slot) — the heartbeat of Kosmic
        var rhythmRules: Set<String> = []
        trackEvents[kTrackRhythm] = KosmicArpeggioGenerator.generate(
            frame: frame, structure: structure, tonalMap: tonalMap,
            rng: &rhythmRNG, usedRuleIDs: &rhythmRules, forceRuleID: forceArpRuleID,
            isKosmicDrift: isKosmicDrift,
            isKosmicSpace: isKosmicSpace, spaceArrangement: spaceArrangement
        )
        if isKosmicSpace {
            var peek = rhythmRNG
            trackEvents[kTrackRhythm] = KosmicArpeggioGenerator.spaceHoldBDensity(
                trackEvents[kTrackRhythm], structure: structure, seed: peek.next() ^ 0x0B0B_5EED_0000_0005)
        }

        // Lead 2 — always silent in Drift
        var lead2Rules: Set<String> = []
        if isKosmicDrift {
            lead2Rules.insert("KOS-LD2-000")
        } else {
            trackEvents[kTrackLead2] = KosmicLeadGenerator.generateLead2(
                frame: frame, structure: structure, tonalMap: tonalMap,
                lead1Events: trackEvents[kTrackLead1],
                rng: &lead2RNG, usedRuleIDs: &lead2Rules,
                lead1BaseRuleID: lead1BaseRule,
                xFilesBars: xFilesBars,
                isKosmicSpace: isKosmicSpace, spaceArrangement: spaceArrangement,
                rhythmEvents: trackEvents[kTrackRhythm]
            )
        }

        // Pads
        var padRules: Set<String> = []
        trackEvents[kTrackPads] = KosmicPadsGenerator.generate(
            frame: frame, structure: structure, tonalMap: tonalMap,
            kosmicProgFamily: kosmicProgFamily,
            rng: &padsRNG, usedRuleIDs: &padRules, forceRuleID: forcePadsRuleID,
            isKosmicDrift: isKosmicDrift, isKosmicSpace: isKosmicSpace,
            spaceArrangement: spaceArrangement
        )

        // Texture (lower register arpeggio, orbital motives)
        var texRules: Set<String> = []
        trackEvents[kTrackTexture] = KosmicTextureGenerator.generate(
            frame: frame, structure: structure, tonalMap: tonalMap,
            kosmicProgFamily: kosmicProgFamily,
            rng: &texRNG, usedRuleIDs: &texRules, forceRuleID: forceTexRuleID,
            isKosmicDrift: isKosmicDrift,
            isKosmicSpace: isKosmicSpace, spaceArrangement: spaceArrangement
        )

        // Bass
        var bassRules: Set<String> = []
        var bassEvolutionBars: [Int] = []
        trackEvents[kTrackBass] = KosmicBassGenerator.generate(
            frame: frame, structure: structure, tonalMap: tonalMap,
            rng: &bassRNG, usedRuleIDs: &bassRules, forceRuleID: forceBassRuleID,
            bassEvolutionBars: &bassEvolutionBars,
            isKosmicDrift: isKosmicDrift, isDriftDreamscape: isDriftDreamscape,
            driftVelocityBase: driftVelBase,
            isKosmicSpace: isKosmicSpace, spaceArrangement: spaceArrangement,
            spaceBusyRhythm: !rhythmRules.isDisjoint(with: KosmicBassGenerator.spaceBusyRhythms)
        )

        // Drums
        var drumRules: Set<String> = []
        trackEvents[kTrackDrums] = KosmicDrumGenerator.generate(
            frame: frame, structure: structure,
            percussionStyle: percussionStyle,
            rng: &drumRNG, usedRuleIDs: &drumRules,
            isKosmicDrift: isKosmicDrift, isDriftDreamscape: isDriftDreamscape,
            driftVelocityBase: driftVelBase,
            spaceArrangement: spaceArrangement,
            spaceWalkingBass: !bassRules.isDisjoint(with: KosmicDrumGenerator.spaceWalkingBasses)
        )

        // Post-processing: apply arrangement and harmonic filters
        // (DensitySimplifier and DrumVariationEngine are Motorik-specific — skip for Kosmic)
        // Kosmic Space: the sequencer is never block-silenced or thinned — the same pattern plays
        // every bar, and silence comes only from the song's form (Phase 2 breakdowns). Lead 1, Lead 2
        // and Pads are exempt too (Zack, 2026-11-03): their rests come from `KosmicSpaceArrangement`,
        // and the filter's random blocks would cut leads across section edges. It never fired on them
        // when measured, so no song changed; it guards against Phase 2's denser Lead 2.
        // A transcription hook (KOS-LD1-001, 005 or 007) is softened, never thinned or rested, and gets
        // one octave decision for the song, as the Motorik hooks do.
        let isKosmicHook = lead1Rules.contains(where: HookLeadEngine.isKosmicHookRule)
        // KOS-LD1-008 and 009 play in two or three short windows; a rested block took whole
        // windows (Polar Perihelion kept 5 Lead 1 notes), so they are never rested, only softened.
        let isKosmicWindowSolo = lead1Rules.contains("KOS-LD1-008") || lead1Rules.contains("KOS-LD1-009")
        trackEvents = ArrangementFilter.apply(trackEvents: trackEvents, frame: frame, structure: structure, seed: seed,
                                              exemptTracks: isKosmicSpace ? [kTrackRhythm, kTrackLead1, kTrackLead2, kTrackPads] : [],
                                              phraseTracks: (isKosmicHook || isKosmicWindowSolo) ? [kTrackLead1] : [])
        trackEvents = HarmonicFilter.apply(trackEvents: trackEvents, frame: frame, structure: structure,
                                           skipLead1ClashFilter: isKosmicHook,
                                           uniformLead1Lift: isKosmicHook)

        // Base Kosmic Lead 2 gap answers (KOS-LD2-002 to 004), written from the Lead 1 the listener
        // hears, after ArrangementFilter and HarmonicFilter, as Motorik's step 12.6 does. Lead 2
        // held only the bridge A-2 figure until now, so neither filter thinned an answer. The
        // answers get their own HarmonicFilter pass inside the engine.
        if let gapRule = lead2Rules.first(where: GapAnswerEngine.isKosmicGapRule) {
            trackEvents[kTrackLead2] += GapAnswerEngine.generate(
                ruleID: gapRule, lead1: trackEvents[kTrackLead1], lead1RuleIDs: lead1Rules,
                frame: frame, structure: structure, tonalMap: tonalMap,
                blockedBars: [], pads: trackEvents[kTrackPads], rng: &lead2RNG)
            trackEvents[kTrackLead2].sort { $0.stepIndex < $1.stepIndex }
        }

        // Kosmic density guard: if Rhythm is more than 2× as dense as Lead 1, thin Rhythm
        // to 65% retention to prevent it from burying the lead. Downbeats are always kept.
        let lead1Count  = trackEvents[kTrackLead1].count
        let rhythmCount = trackEvents[kTrackRhythm].count
        // Base Kosmic (not Drift) thins only under Lead 1, by metric order, borrowed from Space
        // (Zack, 2026-11-07); Drift keeps the random guard.
        if !isKosmicSpace && !isKosmicDrift && lead1Count > 0 && rhythmCount > lead1Count * 2 {
            trackEvents[kTrackRhythm] = KosmicArpeggioGenerator.baseKosmicGiveWayToLead(
                trackEvents[kTrackRhythm], lead1: trackEvents[kTrackLead1], structure: structure)
        } else if !isKosmicSpace && lead1Count > 0 && rhythmCount > lead1Count * 2 {
            var densityRNG = SeededRNG(seed: seed &+ 0xD0)
            trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter { ev in
                ev.stepIndex % 16 == 0 || densityRNG.nextDouble() < 0.65
            }
        }

        // A-B-B-A second-B variation: thin Rhythm (60% retention), drop Texture for first 8 bars,
        // and reduce Pads velocity for first half — gives the repeat B a stripped-back feel.
        let bSections = structure.sections.filter { $0.label == .B }
        if bSections.count >= 2 {
            let secondB = bSections[1]
            let halfBar = secondB.startBar + (secondB.endBar - secondB.startBar) / 2
            var varRNG = SeededRNG(seed: seed &+ 0xBB)
            trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter { ev in
                let bar = ev.stepIndex / 16
                guard !isKosmicSpace, bar >= secondB.startBar && bar < secondB.endBar else { return true }
                return ev.stepIndex % 16 == 0 || varRNG.nextDouble() < 0.60
            }
            // Texture: silent for first 8 bars of second B
            let texSilenceEnd = min(secondB.startBar + 8, secondB.endBar)
            trackEvents[kTrackTexture] = trackEvents[kTrackTexture].filter { ev in
                let bar = ev.stepIndex / 16
                return !(bar >= secondB.startBar && bar < texSilenceEnd)
            }
            // Pads: reduce velocity by ~15% in first half of second B
            trackEvents[kTrackPads] = trackEvents[kTrackPads].map { ev in
                let bar = ev.stepIndex / 16
                guard bar >= secondB.startBar && bar < halfBar else { return ev }
                return MIDIEvent(stepIndex: ev.stepIndex, note: ev.note,
                                 velocity: UInt8(max(10, Int(ev.velocity) * 85 / 100)),
                                 durationSteps: ev.durationSteps)
            }
        }

        // MARK: - Kosmic Drift sparseness filters
        // Applied after all standard Kosmic filters so they compose correctly.
        if isKosmicDrift {

            // 1. Arpeggio density gate — drop 28% of non-downbeat notes.
            // Downbeats (step 0 of each bar = stepIndex % 16 == 0) are always kept so
            // the sequencer retains its rhythmic anchor. Everything else is thinned.
            // Produces the breathing room that distinguishes CBL/BoC at slow BPM.
            var driftGateRNG = SeededRNG(seed: seed &+ 0xD7)
            trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter { ev in
                ev.stepIndex % 16 == 0 || driftGateRNG.nextDouble() > 0.28
            }

            // 2. Periodic silence windows — every 12–16 bars, both arpeggio and bass
            // go fully silent for 2–4 bars. These gaps let the pads and lead breathe
            // and create the structural "open" moments that CBL and BoC use constantly.
            // Only fires in body sections; intro and outro are untouched.
            var silenceRNG = SeededRNG(seed: seed &+ 0xD8)
            let driftBodyStart = structure.introSection?.endBar ?? 0
            let driftBodyEnd   = structure.outroSection?.startBar ?? frame.totalBars
            var silenceBars = Set<Int>()
            var silenceBar = driftBodyStart + 6 + silenceRNG.nextInt(upperBound: 8)
            while silenceBar < driftBodyEnd - 6 {
                let winLen = 2 + silenceRNG.nextInt(upperBound: 3)   // 2–4 bar window
                for b in silenceBar..<min(silenceBar + winLen, driftBodyEnd) {
                    silenceBars.insert(b)
                }
                silenceBar += winLen + 12 + silenceRNG.nextInt(upperBound: 5)  // 12–16 bars between windows
            }
            if !silenceBars.isEmpty {
                trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter { ev in
                    !silenceBars.contains(ev.stepIndex / 16)
                }
                trackEvents[kTrackBass] = trackEvents[kTrackBass].filter { ev in
                    !silenceBars.contains(ev.stepIndex / 16)
                }
            }

            // 3. Pad voice reduction — limit simultaneous attacks to 2 notes per step.
            // Regular Kosmic pads play full 3–4 note chord voicings. Drift keeps only
            // the 2 lowest-pitched notes at each step (root + one colour tone), producing
            // a sparser, more open harmonic bed. Voices that start at different steps
            // are not affected — only simultaneous attacks (same stepIndex) are thinned.
            var padByStep: [Int: [MIDIEvent]] = [:]
            for ev in trackEvents[kTrackPads] {
                padByStep[ev.stepIndex, default: []].append(ev)
            }
            // Sorted on pitch too: the Dictionary hands steps back in a different order each run,
            // and same-step notes kept that order (the notes were stable, their order was not).
            trackEvents[kTrackPads] = padByStep.flatMap { _, evs -> [MIDIEvent] in
                guard evs.count > 2 else { return evs }
                return Array(evs.sorted { $0.note < $1.note }.prefix(2))
            }.sorted { ($0.stepIndex, $0.note) < ($1.stepIndex, $1.note) }

            // 4. Drift drum dropout windows — each KOS-DRUM rule gets dropout windows
            // sized to its character. KOS-DRUM-001 (Minimal) and 003 (Absent) are skipped
            // since they're already sparse by design.
            //
            // KOS-DRUM-007 (Loping Groove): full groove disappears — dramatic.
            //   Long windows (4–8 bars), spaced far apart (16–24 bars).
            //
            // KOS-DRUM-008 (Half-Time Lope): heavy single-beat groove catches its breath.
            //   Shorter windows (2–4 bars), slightly more frequent (12–18 bars).
            //   Feels hesitant rather than fully absent.
            let dBodyStart = structure.introSection?.endBar ?? 0
            let dBodyEnd   = structure.outroSection?.startBar ?? frame.totalBars
            let drumDropoutConfig: (firstOffsetRange: Int, winMin: Int, winMax: Int, gapMin: Int, gapMax: Int)?
            if drumRules.contains("KOS-DRUM-007") {
                drumDropoutConfig = (firstOffsetRange: 9, winMin: 4, winMax: 8, gapMin: 16, gapMax: 24)
            } else if drumRules.contains("KOS-DRUM-008") {
                drumDropoutConfig = (firstOffsetRange: 6, winMin: 2, winMax: 4, gapMin: 12, gapMax: 18)
            } else {
                drumDropoutConfig = nil   // KOS-DRUM-001 Minimal and KOS-DRUM-000 Absent: no additional dropout
            }
            if let cfg = drumDropoutConfig {
                var dropoutRNG = SeededRNG(seed: seed &+ 0xD9)
                var dropoutBars = Set<Int>()
                var dBar = dBodyStart + 12 + dropoutRNG.nextInt(upperBound: cfg.firstOffsetRange)
                while dBar < dBodyEnd - cfg.winMax {
                    let winLen = cfg.winMin + dropoutRNG.nextInt(upperBound: cfg.winMax - cfg.winMin + 1)
                    for b in dBar..<min(dBar + winLen, dBodyEnd) { dropoutBars.insert(b) }
                    let gap = cfg.gapMin + dropoutRNG.nextInt(upperBound: cfg.gapMax - cfg.gapMin + 1)
                    dBar += winLen + gap
                }
                if !dropoutBars.isEmpty {
                    trackEvents[kTrackDrums] = trackEvents[kTrackDrums].filter {
                        !dropoutBars.contains($0.stepIndex / 16)
                    }
                }
            }
        }

        // MARK: - Kosmic Drift bridge implementations
        // Applied per bridge section after all other filters (`applyDriftBridges`). A Drift track
        // regen repeats it on the new track.
        let driftBridgeLabels = isKosmicDrift
            ? applyDriftBridges(&trackEvents, structure: structure, seed: seed) : [:]

        // Lead Synth — copy AFTER all filters so it mirrors exactly what Lead 1 plays.
        // (Bug fix: copying before filters caused Lead Synth to have more notes than Lead 1.)
        trackEvents[kTrackLeadSynth] = kosmicLeadSynth(trackEvents[kTrackLead1], isKosmicDrift: isKosmicDrift)

        // Title generation — Kosmic uses its own space-themed generator
        // Drift single-word titles get a prefix or suffix to signal the substyle character
        let title: String = {
            let raw = KosmicTitleGenerator.generate(frame: frame, rng: &rng, isKosmicSpace: isKosmicSpace)
            guard isKosmicDrift && !raw.contains(" ") else { return raw }
            let prefixes = ["Slow", "Dissolving", "Liminal", "Deep", "Amber", "Warm", "Spectral", "Saturated", "Duophonic", "Ambiophonic", "New Orthophonic", "Paraphonic","Polyphonic",
                    "Neon", "Electric", "Day-glo","Stereophonic", "Post-Rock", "Lo-Fi", "Hazy",
                    "Loping"]
            let suffixes = ["Sequencer", "Tape", "Drift", "Float", "Dream", "Fog", "Wave",
                            "Boogaloo", "Loop", "in Stereo", "Panorama", "Ultrasonic", "Plethora", "Echo"]
            if rng.nextDouble() < 0.50 {
                return "\(prefixes[rng.nextInt(upperBound: prefixes.count)]) \(raw)"
            } else {
                return "\(raw) \(suffixes[rng.nextInt(upperBound: suffixes.count)])"
            }
        }()

        // Song form (use standard Motorik SongForm for compatibility with existing log/UI)
        let form: SongForm = {
            switch kosmicForm {
            case .single_evolving:              return .singleA
            case .ab, .two_world:               return .subtleAB
            case .aba, .build_and_dissolve,
                 .abab, .abba:                  return .moderateAB
            }
        }()

        // Build Kosmic generation log
        var log = buildKosmicLog(
            title: title, frame: frame, structure: structure, form: form,
            percussionStyle: percussionStyle, kosmicForm: kosmicForm,
            kosmicProgFamily: kosmicProgFamily,
            drumRules: drumRules, bassRules: bassRules,
            padRules: padRules, lead1Rules: lead1Rules, lead2Rules: lead2Rules,
            rhythmRules: rhythmRules, texRules: texRules,
            isKosmicDrift: isKosmicDrift, isDriftDreamscape: isDriftDreamscape,
            isKosmicSpace: isKosmicSpace,
            spaceArrangement: spaceArrangement
        )
        // Kosmic Space Lead 1 names its per-song version beside the rule, as the Chill jazz leads
        // do: "Oxygene Falling lower top, squeezed".
        for (i, entry) in log.enumerated() {
            guard let note = kosmicLeadNotes.byRule[entry.tag], !note.isEmpty else { continue }
            log[i] = GenerationLogEntry(tag: entry.tag, description: entry.description + " " + note,
                                        isTitle: entry.isTitle)
        }

        // Space only: the drum rules name its fills and skip bars where a Space box has dropped out.
        // Base Kosmic and Drift never passed them, and their annotations stay as they were.
        var stepAnnotations = buildStepAnnotations(structure: structure, trackEvents: trackEvents,
                                                    frame: frame, drumRules: isKosmicSpace ? drumRules : [],
                                                    bassEvolutionBars: bassEvolutionBars,
                                                    rhythmRules: rhythmRules, texRules: texRules,
                                                    xFilesBars: xFilesBars,
                                                    driftBridgeLabels: driftBridgeLabels)
        // Kosmic Space: a coordinated break is called out in the playback log as it happens, e.g.
        // "Bar 071  Sequencer and Lead 2 drop out". A Lead 1 rest on its own is not — leads come
        // and go in every style — but it is in the Breaks line of the generation log.
        if let arr = spaceArrangement {
            appendSpaceBreakLines(&stepAnnotations, arr, lead2: trackEvents[kTrackLead2])
        }

        // The bridge is called out at its first bar, as Drift's are; it ends where B begins, which
        // has its own line.
        if let bridge = spaceArrangement?.bridge {
            let name = bridge.kind == .breakdown ? "Magnetic breakdown" : "Sequencer solo"
            stepAnnotations[bridge.range.lowerBound * 16, default: []].append(
                GenerationLogEntry(tag: "Bridge", description: "\(name) \(bridge.range.count) bar"))
        }

        if let arr = spaceArrangement {
            appendSpaceDrumLines(&stepAnnotations, arr, drumRules: drumRules)
        }

        var forced: [String: String] = [:]
        if let r = forceBassRuleID  { forced["Bass"]   = r }
        if let r = forceArpRuleID   { forced["Rhythm"] = r }
        if let r = forcePadsRuleID  { forced["Pads"]   = r }
        if let r = forceLeadRuleID  { forced["Lead"]   = r }
        if let r = forceTexRuleID   { forced["Tex"]    = r }
        // The substyle the shares picked, so a later share change can't move a saved song.
        forced["Substyle"] = isKosmicDrift ? "Drift" : isKosmicSpace ? "Space" : "Base"
        // forceBridge/forcePercussionStyle (curated first-song path) gate a
        // forceBridge || rng.nextDouble() short-circuit in CosmicStructureGenerator — if not
        // captured here and replayed on load, reloading re-rolls the form from scratch and can
        // silently produce a different song. Recorded via the same "Forced Rules:" round-trip.
        if forceBridge                  { forced["Bridge"]    = "true" }
        if let p = forcePercussionStyle { forced["PercStyle"] = p.rawValue }

        return SongState(
            frame: frame,
            structure: structure,
            tonalMap: tonalMap,
            trackEvents: trackEvents,
            globalSeed: seed,
            trackOverrides: [:],
            title: title,
            form: form,
            style: .kosmic,
            percussionStyle: percussionStyle,
            kosmicProgFamily: kosmicProgFamily,
            generationLog: log,
            stepAnnotations: stepAnnotations,
            isKosmicDrift: isKosmicDrift,
            isDriftDreamscape: isDriftDreamscape,
            isKosmicSpace: isKosmicSpace,
            forcedRules: forced,
            keyOverride: keyOverride,
            tempoOverride: tempoOverride,
            moodOverride: moodOverride
        )
    }

    // MARK: - Ambient generation path

    // Ambient substyle shares. Release (Zack, 2026-11-23): Piano 22, base Ambient 23, Zen 55.
    // Restored to release values 2026-11-24 after the Koln vamp testing (was Piano 60 / base 20 / Zen 20).
    // Piano is pianoRoll < share; Zen takes its fraction of the rest (55 of 78).
    static let ambientPianoShare = 0.22
    static let ambientZenShare   = 55.0 / 78.0

    /// The Ambient Piano lead rule for a roll: 35 percent Floating Buds, 30 Satin Melody, 35 Koln
    /// Winter Arc. A new song draws it from the seed; a regenerated Lead 1 draws it afresh from its
    /// own seed, so every regeneration can land on any of the three.
    static func ambientPianoRule(roll: Double) -> String {
        roll < 0.35 ? AmbientPianoRule.buds.rawValue : (roll < 0.65 ? AmbientPianoRule.satin.rawValue : AmbientPianoRule.koln.rawValue)
    }
    /// Base Ambient's colour stream (7th chords, Airports 2/1); no other style uses index 140.
    static let ambientColourIndex = 140

    /// Base Ambient's chord-cycle stream (the cycle, then its chord length).
    static let ambientCycleIndex = 141

    /// Base Ambient's low Lead 1 stream; no other style uses index 142.
    static let ambientLowLeadIndex = 142
    /// The lowest note a dropped Lead 1 may reach: Lead 1's own floor, E3.
    static let ambientLowLeadFloor = 52

    /// Base Ambient Lead 1 drops an octave for two or three passes of its loop, once or twice in
    /// about a third of songs (Zack, 2026-11-21). Each stretch is whole passes inside the body,
    /// never the first, so the figure never changes register mid-phrase; a stretch is at most 32
    /// bars, and two stretches are at least two passes apart. Drawn from the song seed on its own
    /// stream, so a Lead 1 regeneration drops at the same places. Returns step ranges.
    static func ambientLowLeadStretches(seed: UInt64, loopBars: Int, totalBars: Int,
                                        structure: SongStructure) -> [Range<Int>] {
        var rng = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: ambientLowLeadIndex))
        guard loopBars > 0, rng.nextDouble() < 0.35 else { return [] }
        let count = rng.nextDouble() < 0.6 ? 1 : 2
        let length = min(rng.nextDouble() < 0.5 ? 2 : 3, max(1, 32 / loopBars))
        let bodyStart = structure.introSection?.endBar ?? 0
        let bodyEnd = structure.outroSection?.startBar ?? totalBars
        let firstPass = max(1, (bodyStart + loopBars - 1) / loopBars)
        let lastStart = bodyEnd / loopBars - length            // the stretch ends by the outro
        guard lastStart >= firstPass else { return [] }
        var starts: [Int] = []
        let a = firstPass + rng.nextInt(upperBound: lastStart - firstPass + 1)
        starts.append(a)
        if count == 2 {
            let gap = 2
            let others = (firstPass...lastStart).filter { $0 + length + gap <= a || $0 >= a + length + gap }
            if !others.isEmpty { starts.append(others[rng.nextInt(upperBound: others.count)]) }
        }
        return starts.sorted().map { ($0 * loopBars * 16)..<(($0 + length) * loopBars * 16) }
    }

    /// Lowers every Lead 1 note that starts in a stretch by an octave. A stretch with any note
    /// that would fall under `ambientLowLeadFloor` stays up whole. Returns the lead and the
    /// stretches that dropped.
    static func ambientLowerLead(_ lead: [MIDIEvent], stretches: [Range<Int>]) -> ([MIDIEvent], [Range<Int>]) {
        var out = lead
        var dropped: [Range<Int>] = []
        for r in stretches {
            let idx = out.indices.filter { r.contains(out[$0].stepIndex) }
            guard !idx.isEmpty, idx.allSatisfy({ Int(out[$0].note) - 12 >= ambientLowLeadFloor }) else { continue }
            for i in idx {
                let e = out[i]
                out[i] = MIDIEvent(stepIndex: e.stepIndex, note: e.note - 12, velocity: e.velocity, durationSteps: e.durationSteps)
            }
            dropped.append(r)
        }
        return (out, dropped)
    }
    /// Bars a chord lasts in a base chord cycle, drawn per song (Zack, 2026-11-21): three- and
    /// four-chord cycles 8, 16 or 24 bars (40/40/20), two-chord cycles 16 or 24 (60/40).
    static let ambientCycleBars: [Int] = [8, 16, 24]
    static let ambientCycleBarWeights: [Double] = [0.40, 0.40, 0.20]
    static let ambientTwoChordBarWeights: [Double] = [0.0, 0.60, 0.40]

    /// Base Ambient chord cycles (Zack, 2026-11-21). Every chord is diatonic to its mode, the
    /// tonic comes first, and no chord is a major 7th, so the loops that follow the chord never
    /// hold a semitone. Two-chord songs draw a pair, three-chord songs a cycle of three or four.
    static func ambientCycles(_ mode: Mode, twoChord: Bool) -> [[(String, ChordType)]] {
        let M = ChordType.major, m = ChordType.minor, s = ChordType.sus2
        switch mode {
        case .Ionian:
            return twoChord ? [[("1", M), ("4", M)], [("1", M), ("6", m)], [("1", M), ("5", M)]]
                            : [[("1", M), ("4", M), ("6", m)], [("1", M), ("6", m), ("4", M), ("5", M)],
                               [("1", M), ("3", m), ("4", M)], [("1", M), ("2", m), ("4", M)], [("1", M), ("4", M), ("5", M)]]
        case .Mixolydian:
            return twoChord ? [[("1", M), ("b7", M)], [("1", M), ("4", M)], [("1", M), ("5", m)]]
                            : [[("1", M), ("b7", M), ("4", M)], [("1", M), ("5", m), ("b7", M), ("4", M)],
                               [("1", M), ("2", m), ("4", M)], [("1", M), ("4", M), ("6", m)]]
        case .Dorian:
            return twoChord ? [[("1", m), ("4", M)], [("1", m), ("b7", M)], [("1", m), ("2", m)]]
                            : [[("1", m), ("b7", M), ("4", M)], [("1", m), ("4", M), ("b7", M)],
                               [("1", m), ("b3", M), ("4", M)], [("1", m), ("5", m), ("b7", M), ("4", M)]]
        case .Aeolian:
            return twoChord ? [[("1", m), ("b6", M)], [("1", m), ("b7", M)], [("1", m), ("4", m)]]
                            : [[("1", m), ("b6", M), ("b7", M)], [("1", m), ("b7", M), ("b6", M)],
                               [("1", m), ("4", m), ("b6", M), ("b7", M)], [("1", m), ("b3", M), ("b7", M)]]
        case .MajorPentatonic:
            return twoChord ? [[("1", M), ("6", m)], [("1", M), ("5", s)], [("1", M), ("2", s)]]
                            : [[("1", M), ("5", s), ("2", s)], [("1", M), ("6", m), ("2", s), ("5", s)],
                               [("1", M), ("6", m), ("5", s)]]
        case .MinorPentatonic:
            return twoChord ? [[("1", m), ("b3", M)], [("1", m), ("4", s)], [("1", m), ("b7", s)]]
                            : [[("1", m), ("b3", M), ("4", s)], [("1", m), ("b7", s), ("b3", M)],
                               [("1", m), ("4", s), ("b7", s)]]
        default:
            return []
        }
    }

    /// Two- and three-chord base songs repeat a drawn cycle, a chord every
    /// `ambientCycleBars` (drawn per song), and end on the tonic. Single-chord families stay drones.
    /// Draws come from their own stream (trackSeed index 141), so no other draw moves.
    static func ambientChordCycle(_ s: SongStructure, frame: GlobalMusicalFrame,
                                  family: AmbientProgressionFamily, seed: UInt64) -> SongStructure {
        guard family == .droneTwo || family == .modalDrift else { return s }
        let cycles = ambientCycles(frame.mode, twoChord: family == .droneTwo)
        guard !cycles.isEmpty else { return s }
        var rng = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: ambientCycleIndex))
        let cycle = cycles[rng.nextInt(upperBound: cycles.count)]
        let barWeights = family == .droneTwo ? ambientTwoChordBarWeights : ambientCycleBarWeights
        let total = frame.totalBars, len = ambientCycleBars[rng.weightedPick(barWeights)]
        var slots: [(start: Int, length: Int, chord: (String, ChordType))] = []
        var bar = 0, k = 0
        while bar < total {
            slots.append((bar, Swift.min(len, total - bar), cycle[k % cycle.count]))
            bar += len; k += 1
        }
        // A last scrap under a bar-pair joins the chord before it; the song ends on the tonic.
        if slots.count > 1, slots[slots.count - 1].length < 4 {
            let tail = slots.removeLast()
            slots[slots.count - 1].length += tail.length
        }
        if slots.count > 1 { slots[slots.count - 1].chord = cycle[0] }
        // Neighbouring slots on one chord merge (the tonic ending after a tonic slot).
        var merged: [(start: Int, length: Int, chord: (String, ChordType))] = []
        for sl in slots {
            if let last = merged.last, last.chord.0 == sl.chord.0, last.chord.1 == sl.chord.1 {
                merged[merged.count - 1].length += sl.length
            } else { merged.append(sl) }
        }
        let plan = merged.map { sl -> ChordWindow in
            let (ct, st, at) = NotePoolBuilder.build(chordRootDegree: sl.chord.0, chordType: sl.chord.1,
                                                     key: frame.key, mode: frame.mode)
            return ChordWindow(startBar: sl.start, lengthBars: sl.length, chordRoot: sl.chord.0,
                               chordType: sl.chord.1, chordTones: ct, scaleTensions: st, avoidTones: at)
        }
        return SongStructure(sections: s.sections, chordPlan: plan,
                             introStyle: s.introStyle, outroStyle: s.outroStyle)
    }

    /// Base Ambient: the shared chord-plan builder gives Major Pentatonic a minor tonic, whose
    /// minor 3rd is outside the scale. Now that loops follow the chord, that snapped the
    /// pentatonic's major 3rd down and turned the song minor. Piano keeps the old plan.
    static func ambientPentatonicTonic(_ s: SongStructure, frame: GlobalMusicalFrame) -> SongStructure {
        guard frame.mode == .MajorPentatonic else { return s }
        let plan = s.chordPlan.map { w -> ChordWindow in
            guard w.chordRoot == "1", w.chordType == .minor else { return w }
            let (ct, st, at) = NotePoolBuilder.build(chordRootDegree: "1", chordType: .major,
                                                     key: frame.key, mode: frame.mode)
            return ChordWindow(startBar: w.startBar, lengthBars: w.lengthBars, chordRoot: "1",
                               chordType: .major, chordTones: ct, scaleTensions: st, avoidTones: at)
        }
        return SongStructure(sections: s.sections, chordPlan: plan,
                             introStyle: s.introStyle, outroStyle: s.outroStyle)
    }

    /// Base Ambient's 7th chords (Zack, 2026-11-21): each minor triad becomes a minor 7th and each
    /// major triad a dominant 7th where the mode has that 7th. Never a major 7th, whose 7th sits a
    /// semitone under the root, so no two chord tones rub. sus2 chords stay as they are.
    static func ambientSevenths(_ s: SongStructure, frame: GlobalMusicalFrame) -> SongStructure {
        let keyPC = keySemitone(frame.key) % 12
        let scale = Set(frame.mode.intervals.map { (keyPC + $0) % 12 })
        let plan = s.chordPlan.map { w -> ChordWindow in
            let rootPC = (keyPC + degreeSemitone(w.chordRoot)) % 12
            let type: ChordType
            switch w.chordType {
            case .minor: type = .min7
            case .major: type = .dom7
            default:     return w
            }
            guard scale.contains((rootPC + 10) % 12) else { return w }
            let (ct, st, at) = NotePoolBuilder.build(chordRootDegree: w.chordRoot, chordType: type,
                                                     key: frame.key, mode: frame.mode)
            return ChordWindow(startBar: w.startBar, lengthBars: w.lengthBars, chordRoot: w.chordRoot,
                               chordType: type, chordTones: ct, scaleTensions: st, avoidTones: at)
        }
        return SongStructure(sections: s.sections, chordPlan: plan,
                             introStyle: s.introStyle, outroStyle: s.outroStyle)
    }

    private static func generateAmbient(
        seed: UInt64,
        keyOverride: String? = nil,
        tempoOverride: Int? = nil,
        moodOverride: Mood? = nil,
        forceBassRuleID:       String? = nil,
        forceArpRuleID:        String? = nil,
        forcePadsRuleID:       String? = nil,
        forceLeadRuleID:       String? = nil,
        forceTexRuleID:        String? = nil,
        forcePercussionStyle:  PercussionStyle? = nil,
        forceBridge:           Bool    = false,
        useBrushKit:           Bool    = false,
        forceAmbientPianoRule: String? = nil,
        forceAmbientZen:      Bool    = false,
        forceAmbientBase:     Bool    = false
    ) -> SongState {
        var rng = SeededRNG(seed: seed)

        // Ambient Piano sub-style — drawn before frame generator to keep all other songs seed-stable.
        // pianoRuleRoll is consumed regardless so non-piano songs produce the same frame as before.
        let pianoRoll     = rng.nextDouble()
        let pianoRuleRoll = rng.nextDouble()
        // Ambient Zen reuses pianoRuleRoll, which only Piano songs read, so no new draw enters the
        // shared prefix and base Ambient and Ambient Piano songs keep their seeds. A saved Zen song
        // forces Zen on reload, so it stays Zen whatever the shares are then.
        // Every Ambient song records its substyle (Zen, Piano with its rule, or base), so a saved
        // song reloads as the same substyle whatever the shares are by then (Zack, 2026-11-22).
        let isAmbientPiano = !forceAmbientZen && !forceAmbientBase
            && (forceAmbientPianoRule != nil || pianoRoll < Self.ambientPianoShare)
        if forceAmbientZen || (!isAmbientPiano && !forceAmbientBase && pianoRuleRoll < Self.ambientZenShare) {
            return generateAmbientZen(seed: seed, rng: &rng, keyOverride: keyOverride,
                                      tempoOverride: tempoOverride, moodOverride: moodOverride)
        }
        let pianoRule: String = {
            if let f = forceAmbientPianoRule { return f }
            return ambientPianoRule(roll: pianoRuleRoll)
        }()

        // For Ambient Piano, derive a rule-appropriate tempo before frame generation so that
        // bar count is computed at the correct BPM from the start.
        // AMB-PNO-001/002: 60–75 BPM (peak 68). AMB-PNO-003 (Pendulum): 70–82 BPM (peak 76).
        let pianoTempoOverride: Int? = {
            guard isAmbientPiano else { return tempoOverride }
            // Discard any override above 92 BPM — it was almost certainly leaked from a non-Ambient
            // style (e.g. Chill Blues at 106 BPM loaded before switching to Ambient Piano).
            if let t = tempoOverride, t <= 92 { return t }
            return AmbientPianoRule(id: pianoRule) == .koln
                ? AmbientMusicalFrameGenerator.pickAmbientPianoTempoMid(rng: &rng)
                : AmbientMusicalFrameGenerator.pickAmbientPianoTempoSlow(rng: &rng)
        }()

        // Step 1 — Ambient musical frame (tempo, key, mood, loop lengths, prog family)
        let (rawFrame, percStylePicked, ambientProgFamily, loopLengths) = AmbientMusicalFrameGenerator.generate(
            rng: &rng, keyOverride: keyOverride,
            tempoOverride: isAmbientPiano ? pianoTempoOverride : tempoOverride,
            moodOverride: moodOverride, pianoFamilies: isAmbientPiano
        )
        let percussionStyle = forcePercussionStyle ?? percStylePicked

        // For Ambient Piano, replace the standard bar count with the shorter piano-specific target.
        var frame = rawFrame
        if isAmbientPiano, tempoOverride == nil {
            let pianoBars = AmbientMusicalFrameGenerator.pickAmbientPianoTotalBars(
                tempo: frame.tempo, rng: &rng)
            frame = frame.withTotalBars(pianoBars)
        }

        // Step 2 — Ambient structure (intro/body/outro + chord plan)
        var structure = AmbientStructureGenerator.generate(
            frame: frame, ambientProgFamily: ambientProgFamily, rng: &rng
        )
        // Base Ambient colour (Zack, 2026-11-21), on its own stream so no other draw moves:
        // 7th chords in 25 percent of songs, AMB-PADS-014 Airports 2/1 in 25 percent (Zack,
        // 2026-11-22: more of the pad rules that cover the song).
        var ambColourRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: Self.ambientColourIndex))
        let ambSevenths  = ambColourRNG.nextDouble() < 0.25
        let ambAirports  = ambColourRNG.nextDouble() < 0.25
        if !isAmbientPiano {
            structure = Self.ambientChordCycle(structure, frame: frame, family: ambientProgFamily, seed: seed)
            structure = Self.ambientPentatonicTonic(structure, frame: frame)
        }
        if !isAmbientPiano && ambSevenths {
            structure = Self.ambientSevenths(structure, frame: frame)
        }

        // Step 3 — Tonal governance map (same builder as Motorik/Kosmic)
        let tonalMap = TonalGovernanceBuilder.build(frame: frame, structure: structure)

        // Ambient Piano early-return — bypasses all loop-based generation and post-processing.
        // Only Lead 1 (piano) and optional Pads are generated; all other tracks stay empty.
        if isAmbientPiano {
            var trackEvents = [[MIDIEvent]](repeating: [], count: kTrackCount)
            var lead1RNG    = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead1))
            var padsRNG     = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackPads))

            var lead1Rules: Set<String> = []
            let pianoIntroEndBar = structure.introSection?.endBar ?? 0
            let reachLog = ReachLog()
            trackEvents[kTrackLead1] = AmbientLeadGenerator.generateAmbientPianoLead(
                pianoRule: pianoRule, frame: frame, totalBars: frame.totalBars,
                rng: &lead1RNG, usedRuleIDs: &lead1Rules,
                params: .init(introEndBar: pianoIntroEndBar, reachLog: reachLog))

            // Trim song to where melodic content ends — avoids bass-only or silent tails.
            // Uses only notes above MIDI 57 (A3) so LH bass doesn't extend the trim point.
            let kMelodicFloor: UInt8 = 57
            let lastMelodicEnd = trackEvents[kTrackLead1]
                .lazy.filter { $0.note >= kMelodicFloor }
                .map { $0.stepIndex + $0.durationSteps }
                .max() ?? (frame.totalBars * 16)
            let trimBars = Swift.max(8, (lastMelodicEnd / 16) + 3)
            // Where Evolve hands over to pass 1: the start of the closing, worked out from the bars
            // the rule was written for (before the trim below changes the count). Koln: its closing
            // phrase; Satin: the end of its last phrase, where the bass-only taper begins.
            let preTrimFrame = frame
            let pianoCloseBar: Int? = {
                switch AmbientPianoRule(id: pianoRule) {
                case .koln:  return KolnArc.draw(frame: frame, totalBars: frame.totalBars).closingBar
                case .satin: return Swift.min(frame.totalBars * 90 / 100, frame.totalBars - 4)
                case .buds:  return nil
                }
            }()
            if trimBars < frame.totalBars - 2 {
                frame = frame.withTotalBars(trimBars)
                trackEvents[kTrackLead1] = trackEvents[kTrackLead1]
                    .filter { $0.stepIndex < trimBars * 16 }
            }

            var padRules: Set<String> = []
            let padChance: Double
            switch pianoRule {
            case AmbientPianoRule.buds.rawValue: padChance = 1.00
            case AmbientPianoRule.koln.rawValue: padChance = 0.0    // never (Zack, 2026-11-25; was 0.15)
            default:                             padChance = 0.50
            }
            if padsRNG.nextDouble() < padChance {
                trackEvents[kTrackPads] = AmbientPadsGenerator.generateAmbientPianoPads(
                    pianoRule: pianoRule, frame: frame, tonalMap: tonalMap,
                    totalBars: frame.totalBars, rng: &padsRNG, usedRuleIDs: &padRules)
                trackEvents[kTrackLead1] = AmbientLeadGenerator.trimLeadAgainstPads(
                    trackEvents[kTrackLead1], pads: trackEvents[kTrackPads], totalSteps: frame.totalBars * 16,
                    keepGraces: AmbientPianoRule(id: pianoRule) == .koln)
            }

            let title = AmbientTitleGenerator.generate(rng: &rng)
            let log   = buildAmbientLog(
                title: title, frame: frame, structure: structure, loopLengths: loopLengths,
                percussionStyle: percussionStyle, ambientProgFamily: ambientProgFamily,
                drumRules: [], bassRules: [], padRules: padRules,
                lead1Rules: lead1Rules, lead2Rules: [], rhythmRules: [], texRules: [],
                isAmbientPiano: true, ambientPianoRule: pianoRule)
            var pianoStructure = structure
            if let close = pianoCloseBar, close >= 8, close < frame.totalBars - 1 {
                pianoStructure.evolveHandoverBar = close
            }
            var stepAnnotations = buildStepAnnotations(
                structure: structure, trackEvents: trackEvents,
                frame: frame, isAmbient: true, includeDrumFills: false)
            // The arc was written for the bar count before the trim, so the log reads it from that
            // frame; a trimmed song's Climax and Aftershock lines were a few bars off.
            for (bar, desc) in ambientPianoArcLines(rule: pianoRule, frame: preTrimFrame) where bar < frame.totalBars {
                stepAnnotations[bar * 16, default: []].append(
                    GenerationLogEntry(tag: "Arc", description: desc, isTitle: false))
            }
            // The high-note reach (Zack, 2026-11-24), on the bar where it sounds
            for rs in reachLog.steps.prefix(1) where rs / 16 * 16 < frame.totalBars * 16 {   // the first reach only
                stepAnnotations[rs / 16 * 16, default: []].append(
                    GenerationLogEntry(tag: "Arc", description: "High-note reach", isTitle: false))
            }
            var forced: [String: String] = [:]
            forced["Piano"] = pianoRule   // Piano records its rule, so it reloads as Piano (2026-11-22)
            if let p = forcePercussionStyle  { forced["PercStyle"] = p.rawValue }
            if useBrushKit                   { forced["BrushKit"] = "true" }   // see below
            return SongState(
                frame: frame, structure: pianoStructure, tonalMap: tonalMap,
                trackEvents: trackEvents, globalSeed: seed, trackOverrides: [:],
                title: title, form: .singleA, style: .ambient,
                percussionStyle: percussionStyle, kosmicProgFamily: .static_drone,
                generationLog: log, stepAnnotations: stepAnnotations,
                ambientProgFamily: ambientProgFamily, ambientLoopLengths: loopLengths,
                ambientXFilesBlockRange: nil,
                ambientUseBrushKit: useBrushKit,
                isAmbientPiano: true,
                ambientPianoRule: pianoRule,
                ambientAudioTexture: nil,
                ambientAudioTextureOffset: 0,
                forcedRules: forced,
                keyOverride: keyOverride,
                tempoOverride: tempoOverride,
                moodOverride: moodOverride
            )
        }

        // Steps 4–9 — Per-track loops then tile to full song length
        var trackEvents = [[MIDIEvent]](repeating: [], count: kTrackCount)

        var padsRNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackPads))
        var bassRNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackBass))
        var drumRNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackDrums))
        var lead1RNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead1))
        var lead2RNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead2))
        var rythmRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackRhythm))
        var texRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackTexture))

        // Dropout zone coordinator (Option C) — one 8-bar rest zone per pitched track, staggered
        // across the body so no two tracks drop out at the same time. Guarantees no track is
        // active in 100% of 4-bar windows (RELENTLESS) regardless of loop density.
        let bodyStart  = structure.introSection?.endBar   ?? 0
        let bodyEnd    = structure.outroSection?.startBar ?? frame.totalBars
        let bodyLength = bodyEnd - bodyStart
        var dropoutZones: [Int: Set<Int>] = [:]
        if bodyLength >= 40 {
            var dropRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 98))
            let zoneLen   = 8   // bars — always 8 for predictable analysis
            let nTracks   = 5
            let segment   = Swift.max(zoneLen + 4, bodyLength / nTracks)
            // Shuffle order so dropout positions rotate across different songs
            var order = [kTrackPads, kTrackBass, kTrackLead1, kTrackRhythm, kTrackTexture]
            for i in stride(from: order.count - 1, through: 1, by: -1) {
                order.swapAt(i, dropRNG.nextInt(upperBound: i + 1))
            }
            for (i, trackIdx) in order.enumerated() {
                let segStart  = bodyStart + i * segment
                let segEnd    = Swift.min(segStart + segment, bodyEnd - zoneLen)
                guard segEnd > segStart else { continue }
                let rawStart  = segStart + dropRNG.nextInt(upperBound: Swift.max(1, segEnd - segStart))
                let zoneStart = (rawStart / 4) * 4   // snap to 4-bar boundary
                let zoneEnd   = Swift.min(zoneStart + zoneLen, bodyEnd)
                dropoutZones[trackIdx] = Set(zoneStart..<zoneEnd)
            }
        }

        // Pads
        var padRules: Set<String> = []
        let padLoop = AmbientPadsGenerator.generate(frame: frame, tonalMap: tonalMap,
                                                     loopBars: loopLengths.pads, rng: &padsRNG,
                                                     usedRuleIDs: &padRules,
                                                     forceRuleID: forcePadsRuleID)
        trackEvents[kTrackPads] = AmbientLoopTiler.tile(events: padLoop,
                                                         loopBars: loopLengths.pads,
                                                         totalBars: frame.totalBars,
                                                         silentBars: dropoutZones[kTrackPads] ?? [], chords: structure.chordPlan, track: kTrackPads)
        // AMB-PADS-014 Airports 2/1 (Zack, 2026-11-21): 20 percent of base songs swap the pad loop
        // for single swelling notes on their own long loops. The pad loop above is still drawn,
        // so the pads stream and the Lead 1 fallback test stay as they were.
        if ambAirports && forcePadsRuleID == nil && !padLoop.isEmpty {
            padRules = ["AMB-PADS-014"]
            trackEvents[kTrackPads] = AmbientPadsGenerator.airportsVoices(
                frame: frame, chords: structure.chordPlan, rng: &ambColourRNG)
        }

        // Bass — rhythm template tiled at loopLengths.bass; pitch resolved from tonal map per note
        var bassRules: Set<String> = []
        trackEvents[kTrackBass] = AmbientBassGenerator.generate(frame: frame, tonalMap: tonalMap,
                                                                  rng: &bassRNG,
                                                                  loopBars: loopLengths.bass,
                                                                  usedRuleIDs: &bassRules,
                                                                  forceRuleID: forceBassRuleID,
                                                                  silentBars: dropoutZones[kTrackBass] ?? [])
        // The bass follows the chord too, so an approach note never sits a semitone from the pads.
        trackEvents[kTrackBass] = AmbientChordFollow.follow(trackEvents[kTrackBass], chords: structure.chordPlan, track: kTrackBass)

        // Drums (stochastic full-song — no tiling)
        var drumRules: Set<String> = []
        trackEvents[kTrackDrums] = AmbientDrumGenerator.generate(frame: frame, structure: structure,
                                                                   percussionStyle: percussionStyle,
                                                                   rng: &drumRNG, usedRuleIDs: &drumRules,
                                                                   useBrushKit: useBrushKit)

        // Lead 1 — if silent and pads are non-empty, force a second attempt with a real rule
        var lead1Rules: Set<String> = []
        var lead1Loop = AmbientLeadGenerator.generateLead1(frame: frame, tonalMap: tonalMap,
                                                            loopBars: loopLengths.lead1, rng: &lead1RNG,
                                                            usedRuleIDs: &lead1Rules,
                                                            forceRuleID: forceLeadRuleID,
                                                            structure: structure)
        if lead1Loop.isEmpty && !padLoop.isEmpty && forceLeadRuleID == nil {
            lead1Rules.removeAll()
            lead1Loop = AmbientLeadGenerator.generateLead1(frame: frame, tonalMap: tonalMap,
                                                            loopBars: loopLengths.lead1, rng: &lead1RNG,
                                                            usedRuleIDs: &lead1Rules,
                                                            forceNonSilent: true,
                                                            structure: structure)
        }
        // AMB-LEAD-009 and AMB-LEAD-010 return full-song events — skip the loop tiler for those.
        // Section solos are already sparse by design so dropout zones don't apply to them.
        // AMB-LEAD-001 (floating tone) and AMB-LEAD-002 (echo phrase) are minimalist by design
        // (1–3 notes per loop). Applying an 8-bar dropout zone on top makes them nearly inaudible;
        // skip the dropout zone for these rules so their intended sparsity is preserved intact.
        let isAmbSectionSolo = lead1Rules.contains("AMB-LEAD-009") || lead1Rules.contains("AMB-LEAD-010")
        let isMinimalistLead = lead1Rules.contains("AMB-LEAD-001") || lead1Rules.contains("AMB-LEAD-002")
        if isAmbSectionSolo {
            // Section solos return full-song events — skip the loop tiler, but follow the chord.
            trackEvents[kTrackLead1] = AmbientChordFollow.follow(lead1Loop, chords: structure.chordPlan, track: kTrackLead1)
        } else if isMinimalistLead {
            // Floating tone / echo phrase are already very sparse — skip the dropout zone
            // so the handful of notes they produce aren't further suppressed.
            trackEvents[kTrackLead1] = AmbientLoopTiler.tile(events: lead1Loop,
                                                              loopBars: loopLengths.lead1,
                                                              totalBars: frame.totalBars, chords: structure.chordPlan, track: kTrackLead1)
        } else {
            trackEvents[kTrackLead1] = AmbientLoopTiler.tile(events: lead1Loop,
                                                              loopBars: loopLengths.lead1,
                                                              totalBars: frame.totalBars,
                                                              silentBars: dropoutZones[kTrackLead1] ?? [], chords: structure.chordPlan, track: kTrackLead1)
        }

        // Lead 2 (AMB-LEAD-005: sparse tonal cell from Lead 1 pitch classes) — no dropout zone; already very sparse
        var lead2Rules: Set<String> = []
        let lead2Loop = AmbientLeadGenerator.generateLead2(frame: frame, tonalMap: tonalMap,
                                                            lead1Events: lead1Loop,
                                                            loopBars: loopLengths.lead2, rng: &lead2RNG,
                                                            usedRuleIDs: &lead2Rules)
        trackEvents[kTrackLead2] = AmbientLoopTiler.tile(events: lead2Loop,
                                                          loopBars: loopLengths.lead2,
                                                          totalBars: frame.totalBars, chords: structure.chordPlan, track: kTrackLead2)

        // Rhythm
        var rhythmRules: Set<String> = []
        let rythmLoop = AmbientRhythmGenerator.generate(frame: frame, tonalMap: tonalMap,
                                                         loopBars: loopLengths.rhythm, rng: &rythmRNG,
                                                         usedRuleIDs: &rhythmRules,
                                                         forceRuleID: forceArpRuleID)
        trackEvents[kTrackRhythm] = AmbientLoopTiler.tile(events: rythmLoop,
                                                            loopBars: loopLengths.rhythm,
                                                            totalBars: frame.totalBars,
                                                            silentBars: dropoutZones[kTrackRhythm] ?? [], chords: structure.chordPlan, track: kTrackRhythm)

        // Ambient audio texture: when drums are absent, replace the MIDI texture track with an
        // audio file. LP + light reverb applied by AudioTexturePlayer for Ambient style.
        let ambientAudioTexture: String? = (percussionStyle == .absent)
            ? Self.ambientAudioFilePool[texRNG.nextInt(upperBound: Self.ambientAudioFilePool.count)] : nil
        let ambientAudioTextureOffset = ambientAudioTexture != nil ? [0, 15, 30, 45][texRNG.nextInt(upperBound: 4)] : 0

        // Texture
        var texRules: Set<String> = []
        if let audioFile = ambientAudioTexture {
            // Audio texture replaces MIDI — leave track empty, mark with a per-file rule ID for the log.
            texRules.insert(Self.ambientAudioTextureRuleID(for: audioFile))
        } else {
            let texLoop = AmbientTextureGenerator.generate(frame: frame, tonalMap: tonalMap,
                                                            loopBars: loopLengths.texture, rng: &texRNG,
                                                            usedRuleIDs: &texRules)
            trackEvents[kTrackTexture] = AmbientLoopTiler.tile(events: texLoop,
                                                                 loopBars: loopLengths.texture,
                                                                 totalBars: frame.totalBars,
                                                                 silentBars: dropoutZones[kTrackTexture] ?? [], chords: structure.chordPlan, track: kTrackTexture)
        }

        // Hollow guard A: if bass, rhythm, and texture are all absent (and no audio texture),
        // the song will sound hollow — pads re-attack every 2–4 bars, leaving long empty stretches.
        // Force texture non-silent to provide movement regardless of drum presence.
        if ambientAudioTexture == nil
            && trackEvents[kTrackBass].isEmpty
            && trackEvents[kTrackRhythm].isEmpty
            && trackEvents[kTrackTexture].isEmpty {
            var texRulesH: Set<String> = []
            let texLoopH = AmbientTextureGenerator.generate(frame: frame, tonalMap: tonalMap,
                                                             loopBars: loopLengths.texture, rng: &texRNG,
                                                             usedRuleIDs: &texRulesH,
                                                             forceNonSilent: true)
            trackEvents[kTrackTexture] = AmbientLoopTiler.tile(events: texLoopH,
                                                                loopBars: loopLengths.texture,
                                                                totalBars: frame.totalBars,
                                                                silentBars: dropoutZones[kTrackTexture] ?? [], chords: structure.chordPlan, track: kTrackTexture)
            texRules.formUnion(texRulesH)
        }

        // Hollow guard B: rhythm and texture both absent — ensure bass is present.
        if trackEvents[kTrackRhythm].isEmpty
            && trackEvents[kTrackTexture].isEmpty
            && trackEvents[kTrackBass].isEmpty {
            var bassRulesH: Set<String> = []
            let bassLoopH = AmbientBassGenerator.generate(frame: frame, tonalMap: tonalMap,
                                                           rng: &bassRNG,
                                                           loopBars: loopLengths.bass,
                                                           usedRuleIDs: &bassRulesH,
                                                           forceRuleID: "AMB-BASS-001",
                                                           silentBars: dropoutZones[kTrackBass] ?? [])
            // The bass generator writes the whole song, so it is followed, not tiled
            // (tiling stacked a fresh copy every loop length).
            trackEvents[kTrackBass] = AmbientChordFollow.follow(bassLoopH, chords: structure.chordPlan, track: kTrackBass)
            bassRules.formUnion(bassRulesH)
        }

        // Hollow guard C: section solos (009/010) only play in two narrow 8-bar windows —
        // the rest of the song is nearly silent without rhythmic support.
        // If bass and rhythm are both absent and the lead is a section solo, force sparse arpeggio.
        if isAmbSectionSolo
            && trackEvents[kTrackBass].isEmpty
            && trackEvents[kTrackRhythm].isEmpty {
            rhythmRules.removeAll()
            let rythmLoopH = AmbientRhythmGenerator.generate(frame: frame, tonalMap: tonalMap,
                                                               loopBars: loopLengths.rhythm, rng: &rythmRNG,
                                                               usedRuleIDs: &rhythmRules,
                                                               forceRuleID: "AMB-RTHM-002")
            trackEvents[kTrackRhythm] = AmbientLoopTiler.tile(events: rythmLoopH,
                                                                loopBars: loopLengths.rhythm,
                                                                totalBars: frame.totalBars,
                                                                silentBars: dropoutZones[kTrackRhythm] ?? [], chords: structure.chordPlan, track: kTrackRhythm)
        }

        // Plan J: Strip Rhythm and Texture events from intro and outro bars.
        // Lets those tracks emerge with the body rather than starting from bar 1.
        let introEndStep   = (structure.introSection?.endBar   ?? 0) * 16
        let outroStartStep = (structure.outroSection?.startBar ?? frame.totalBars) * 16
        if introEndStep > 0 {
            trackEvents[kTrackRhythm]  = trackEvents[kTrackRhythm].filter  { $0.stepIndex >= introEndStep }
            trackEvents[kTrackTexture] = trackEvents[kTrackTexture].filter { $0.stepIndex >= introEndStep }
        }
        if outroStartStep < frame.totalBars * 16 {
            // For cold stop, preserve the rhythm chord stab that lands with the crash (outroEnd - 2).
            let coldStopCrashStep: Int? = {
                if case .coldStop = structure.outroStyle, let e = structure.outroSection?.endBar {
                    return (e - 2) * 16
                }
                return nil
            }()
            trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter {
                $0.stepIndex < outroStartStep || (coldStopCrashStep != nil && $0.stepIndex == coldStopCrashStep!)
            }
            trackEvents[kTrackTexture] = trackEvents[kTrackTexture].filter { $0.stepIndex < outroStartStep }
        }

        // Staggered entry/exit: when Bass, Pads, and Rhythm are all active, silence one of them
        // for the first 12 and last 12 bars of the song. The chosen instrument enters late and
        // exits early, creating a natural arrangement swell and avoiding a wall-of-sound opening.
        if frame.totalBars >= 32,
           !trackEvents[kTrackBass].isEmpty,
           !trackEvents[kTrackPads].isEmpty,
           !trackEvents[kTrackRhythm].isEmpty {
            var arrangeRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 97))
            let candidates  = [kTrackBass, kTrackPads, kTrackRhythm]
            let chosen      = candidates[arrangeRNG.nextInt(upperBound: candidates.count)]
            let headEndStep  = 12 * 16
            let tailStartStep = (frame.totalBars - 12) * 16
            trackEvents[chosen] = trackEvents[chosen].filter {
                $0.stepIndex >= headEndStep && $0.stepIndex < tailStartStep
            }
        }

        // Texture always enters at bar 16 and exits 16 bars before the end.
        // Creates a slow reveal — texture emerges from the sonic field rather than being present from the start.
        if frame.totalBars >= 40, !trackEvents[kTrackTexture].isEmpty {
            let texHeadEnd   = 16 * 16
            let texTailStart = (frame.totalBars - 16) * 16
            trackEvents[kTrackTexture] = trackEvents[kTrackTexture].filter {
                $0.stepIndex >= texHeadEnd && $0.stepIndex < texTailStart
            }
        }

        // Plan H: Coordinated breath silence — 2–4 bars of stillness in Pads + Lead 1 mid-body (40% chance).
        // Bass and texture continue through it. Creates a moment of arrival when pads return.
        var breathSilenceBar: Int? = nil
        var breathSilenceLenBars: Int = 0
        if let body = structure.bodySections.first, body.lengthBars >= 8, rng.nextDouble() < 0.40 {
            let silenceLenBars = 2 + rng.nextInt(upperBound: 3)   // 2–4 bars
            let safeStart = body.startBar + 4
            let safeEnd   = body.endBar - silenceLenBars - 4
            if safeEnd > safeStart {
                let silenceBar       = safeStart + rng.nextInt(upperBound: safeEnd - safeStart)
                let silenceStartStep = silenceBar * 16
                let silenceEndStep   = silenceStartStep + silenceLenBars * 16
                trackEvents[kTrackPads]  = clearStepRange(trackEvents[kTrackPads],
                                                           from: silenceStartStep, to: silenceEndStep)
                // Section solos (009/010) play in fixed windows — never suppress them mid-song.
                if !isAmbSectionSolo {
                    trackEvents[kTrackLead1] = clearStepRange(trackEvents[kTrackLead1],
                                                               from: silenceStartStep, to: silenceEndStep)
                }
                breathSilenceBar     = silenceBar
                breathSilenceLenBars = silenceLenBars
            }
        }

        // Plan G: Dynamic arc — scale velocity for Pads and Lead 1 across the song.
        // Intro fades up (72%→100%), body stays full, outro fades down (100%→72%).
        let totalSteps  = frame.totalBars * 16
        let introStepsD = Double((structure.introSection?.lengthBars ?? 0) * 16)
        let outroStepsD = Double((structure.outroSection?.lengthBars ?? 0) * 16)
        let arcMin: Double = 0.72
        func dynamicFactor(step: Int) -> Double {
            let s = Double(step)
            let total = Double(totalSteps)
            if introStepsD > 0 && s < introStepsD {
                return arcMin + (1.0 - arcMin) * (s / introStepsD)
            }
            if outroStepsD > 0 && s >= total - outroStepsD {
                return 1.0 - (1.0 - arcMin) * ((s - (total - outroStepsD)) / outroStepsD)
            }
            return 1.0
        }
        for track in [kTrackPads, kTrackLead1] {
            trackEvents[track] = trackEvents[track].map { ev in
                let scaled = Int((Double(ev.velocity) * dynamicFactor(step: ev.stepIndex)).rounded())
                let vel = UInt8(Swift.max(20, Swift.min(110, scaled)))
                return MIDIEvent(stepIndex: ev.stepIndex, note: ev.note,
                                 velocity: vel, durationSteps: ev.durationSteps)
            }
        }

        // Post-processing: harmonic filter only (no Density/Arrangement/PatternEvolver/DrumVariation)
        trackEvents = HarmonicFilter.apply(trackEvents: trackEvents, frame: frame, structure: structure)

        // Lead 1 down an octave for a few passes (Zack, 2026-11-21). After the harmonic filter, whose
        // register pass would lift it back above the pads; before the whistle, which stays as written.
        var lowLeadStretches: [Range<Int>] = []
        if !isAmbSectionSolo {
            (trackEvents[kTrackLead1], lowLeadStretches) = ambientLowerLead(trackEvents[kTrackLead1],
                stretches: ambientLowLeadStretches(seed: seed, loopBars: loopLengths.lead1,
                                                   totalBars: frame.totalBars, structure: structure))
        }

        // X-Files whistle — injected AFTER harmonic filter so the melody is not scale-snapped.
        // 10% chance of appearing once in the 30–60 second window (Zack, 2026-11-23; was 5).
        // Plays once, starting at bar 2 of the block; phrase spills into bar 3 (bars 1 and 4 silent).
        var ambientXFilesBars: [Int] = []
        let xFilesProb = 0.10
        if lead1RNG.nextDouble() < xFilesProb {
            let stepsPerSec = (Double(frame.tempo) / 60.0) * 4.0
            let bar30 = max(0, Int(stepsPerSec * 30.0) / 16)
            let bar60 = min(frame.totalBars - 4, Int(stepsPerSec * 60.0) / 16)
            if bar30 <= bar60 {
                let candidates = Array(bar30...bar60)
                let blockStart     = candidates[lead1RNG.nextInt(upperBound: candidates.count)]
                let blockStartStep = blockStart * 16
                let blockEndStep   = blockStartStep + 64   // 4 bars × 16 steps
                // Clear Lead 1 and Lead 2 in the 4-bar block, truncating any bleed-in notes.
                trackEvents[kTrackLead1] = clearStepRange(trackEvents[kTrackLead1],
                                                           from: blockStartStep, to: blockEndStep)
                trackEvents[kTrackLead2] = clearStepRange(trackEvents[kTrackLead2],
                                                           from: blockStartStep, to: blockEndStep)
                // Play whistle once starting at bar 2 of the block — phrase naturally spills into bar 3.
                let whistleEvents = KosmicLeadGenerator.xFilesWhistleBar(
                    bar: blockStart + 1, frame: frame, tonalMap: tonalMap, rng: &lead1RNG)
                trackEvents[kTrackLead1] = (trackEvents[kTrackLead1] + whistleEvents)
                    .sorted { $0.stepIndex < $1.stepIndex }
                // The whistle stays as written, so the bed gives way: a held note that would rub
                // against it is cut for those beats (Zack, 2026-11-22).
                for t in [kTrackPads, kTrackRhythm, kTrackTexture, kTrackBass] {
                    trackEvents[t] = clearAgainstWhistle(trackEvents[t], whistle: whistleEvents)
                }
                // AMB-XFILES-001 intentionally not logged — playback annotation "Bar N  Spooky X-Files theme" is sufficient
                ambientXFilesBars = [blockStart + 1]
            }
        }

        // Void guard: prevent extended stretches with no pitched instruments.
        // After all processing, scan body bars for runs of consecutive bars where no pitched
        // track has any note-on. Fill each void with a soft Pads reattack at the midpoint.
        // Threshold: 4+ bars when drums are absent (every silence is audible),
        //            6+ bars when drums are present (drums provide rhythmic continuity).
        if !trackEvents[kTrackPads].isEmpty {
            let vBodyStart    = structure.introSection?.endBar   ?? 0
            let vBodyEnd      = structure.outroSection?.startBar ?? frame.totalBars
            let drumsActive   = !trackEvents[kTrackDrums].isEmpty
            let voidThreshold = drumsActive ? 3 : 2
            let pitchedTracks = [kTrackLead1, kTrackLead2, kTrackPads,
                                  kTrackBass, kTrackRhythm, kTrackTexture]
            var barsWithPitch = Set<Int>()
            for track in pitchedTracks {
                for ev in trackEvents[track] {
                    let bar = ev.stepIndex / 16
                    if bar >= vBodyStart && bar < vBodyEnd { barsWithPitch.insert(bar) }
                }
            }
            var runStart: Int? = nil
            var voids: [(start: Int, length: Int)] = []
            for bar in vBodyStart..<vBodyEnd {
                if !barsWithPitch.contains(bar) {
                    if runStart == nil { runStart = bar }
                } else if let rs = runStart {
                    if bar - rs >= voidThreshold { voids.append((rs, bar - rs)) }
                    runStart = nil
                }
            }
            if let rs = runStart, vBodyEnd - rs >= voidThreshold { voids.append((rs, vBodyEnd - rs)) }

            for void in voids {
                let fillBar  = void.start + void.length / 2
                let fillStep = fillBar * 16
                guard let entry = tonalMap.entry(atBar: fillBar) else { continue }
                let pool = notesInRegister(pitchClasses: entry.chordWindow.chordTones,
                                           low: kRegisterBounds[kTrackPads]!.low,
                                           high: kRegisterBounds[kTrackPads]!.high)
                guard !pool.isEmpty else { continue }
                // Prefer a pitch already used by Pads nearby for tonal continuity, moved to the
                // nearest tone of the chord at the fill (it may come from another chord).
                let nearby: UInt8? = trackEvents[kTrackPads]
                    .min(by: { abs($0.stepIndex - fillStep) < abs($1.stepIndex - fillStep) })?.note
                var refNote: UInt8 = pool[pool.count / 2]
                if let n = nearby {
                    let target = Int(n)
                    refNote = pool.min(by: { abs(Int($0) - target) < abs(Int($1) - target) }) ?? n
                }
                // Clipped at the next chord change, so the fill never rubs against the new chord.
                let windowEnd = (entry.chordWindow.startBar + entry.chordWindow.lengthBars) * 16
                trackEvents[kTrackPads].append(
                    MIDIEvent(stepIndex: fillStep, note: refNote, velocity: 40,
                              durationSteps: Swift.max(1, Swift.min(20, windowEnd - fillStep))))
            }
            // Sort once after all void fills rather than after each insert
            if !voids.isEmpty {
                trackEvents[kTrackPads].sort { $0.stepIndex < $1.stepIndex }
            }
        }

        // Title
        let title = AmbientTitleGenerator.generate(rng: &rng)

        // Song form (Ambient is always single-section evolving)
        let form = SongForm.singleA

        // Build Ambient generation log
        let log = buildAmbientLog(
            title: title, frame: frame, structure: structure, loopLengths: loopLengths,
            percussionStyle: percussionStyle, ambientProgFamily: ambientProgFamily,
            drumRules: drumRules, bassRules: bassRules,
            padRules: padRules, lead1Rules: lead1Rules, lead2Rules: lead2Rules,
            rhythmRules: rhythmRules, texRules: texRules,
            forceBassRuleID: forceBassRuleID, forceArpRuleID: forceArpRuleID,
            forceLeadRuleID: forceLeadRuleID, forcePercussionStyle: forcePercussionStyle
        )

        var stepAnnotations = buildStepAnnotations(structure: structure, trackEvents: trackEvents,
                                                    frame: frame, xFilesBars: ambientXFilesBars,
                                                    breathSilenceBar: breathSilenceBar,
                                                    breathSilenceLenBars: breathSilenceLenBars,
                                                    isAmbient: true, includeDrumFills: false,
                                                    nameChordsOnce: true)
        for r in lowLeadStretches {
            stepAnnotations[r.lowerBound, default: []].append(GenerationLogEntry(tag: "Lead 1",
                description: "Down an octave for \(r.count / 16) bars"))
            stepAnnotations[r.upperBound, default: []].append(GenerationLogEntry(tag: "Lead 1", description: "Back up"))
        }

        // Derive the 4-bar block step range for PlaybackEngine delay muting.
        let ambientXFilesBlockRange: Range<Int>? = ambientXFilesBars.first.map {
            let s = ($0 - 1) * 16   // blockStart = firstXFilesBar - 1
            return s ..< s + 64     // 4 bars × 16 steps
        }

        var forced: [String: String] = ["Base": "true"]   // base Ambient records its substyle (2026-11-22)
        if let r = forceBassRuleID  { forced["Bass"]   = r }
        if let r = forceArpRuleID   { forced["Rhythm"] = r }
        if let r = forcePadsRuleID  { forced["Pads"]   = r }
        if let r = forceLeadRuleID  { forced["Lead"]   = r }
        if let r = forceTexRuleID   { forced["Tex"]    = r }
        if let p = forcePercussionStyle { forced["PercStyle"] = p.rawValue }
        // The Brush Kit is chosen before generation from the drum picker, and changes the drums.
        // Not recorded, every replay of a Brush Kit song played the standard kit (2026-10-16).
        if useBrushKit { forced["BrushKit"] = "true" }

        return SongState(
            frame: frame, structure: structure, tonalMap: tonalMap,
            trackEvents: trackEvents, globalSeed: seed, trackOverrides: [:],
            title: title, form: form, style: .ambient,
            percussionStyle: percussionStyle, kosmicProgFamily: .static_drone,
            generationLog: log, stepAnnotations: stepAnnotations,
            ambientProgFamily: ambientProgFamily, ambientLoopLengths: loopLengths,
            ambientXFilesBlockRange: ambientXFilesBlockRange,
            ambientUseBrushKit: useBrushKit,
            ambientAudioTexture: ambientAudioTexture,
            ambientAudioTextureOffset: ambientAudioTextureOffset,
            forcedRules: forced,
            keyOverride: keyOverride,
            tempoOverride: tempoOverride,
            moodOverride: moodOverride
        )
    }


    // MARK: - Ambient Zen generation path

    /// Ambient Zen (docs/Ambient-Zen-plan.md): an early return from generateAmbient, as Ambient
    /// Piano is. The bed: AMB-PADS-011 on Pads, AMB-TEXT-012 on Texture and AMB-BASS-007 or 008
    /// on Bass. The bells: AMB-LD1-011 on Lead 1, AMB-LD2-014 or AMB-LD2-000 on Lead 2 and AMB-RTHM-007
    /// or silence on Rhythm. Drums stay empty until phase 3.
    /// `rng` is the song stream after the two substyle rolls; only the frame and title read it.
    private static func generateAmbientZen(
        seed: UInt64, rng: inout SeededRNG,
        keyOverride: String?, tempoOverride: Int?, moodOverride: Mood?
    ) -> SongState {
        // Step 1: the dials, then the Ambient frame at the Zen tempo, so the bar count is the
        // Ambient length (180 to 315 s) at that tempo. The key comes from the frame's own draw.
        let dials    = AmbientZenDials.draw(seed: seed)
        let zenTempo = AmbientZenPlan.zenTempo(dials: dials, tempoOverride: tempoOverride)
        let (rawFrame, _, ambientProgFamily, _) = AmbientMusicalFrameGenerator.generate(
            rng: &rng, keyOverride: keyOverride, tempoOverride: zenTempo, moodOverride: moodOverride,
            pianoFamilies: true)   // the original family weights, so Zen's stored family doesn't move
        var frame = rawFrame.withMode(dials.mode)

        // Step 2: the ZenPlan, the structure (A and a 6 to 12 bar outro) and the tonal map.
        let plan      = AmbientZenPlan.make(seed: seed, key: frame.key, tempo: frame.tempo,
                                            totalBars: frame.totalBars)
        var structure = plan.structure()
        var tonalMap  = TonalGovernanceBuilder.build(frame: frame, structure: structure)

        // Step 3: the bed, each track on its own stream from the Zen block.
        var trackEvents = [[MIDIEvent]](repeating: [], count: kTrackCount)
        var padsRNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: AmbientZenPlan.padsIndex))
        // AMB-PADS-017 Tomba Drone (section 17): one drone on Pads, every other track empty, and no
        // Garden Pulse. Its own short path, so a song that isn't Tomba takes every draw it took before.
        if plan.dials.tomba {
            return generateZenTomba(seed: seed, rng: &rng, frame: frame, plan: plan, padsRNG: &padsRNG,
                                    ambientProgFamily: ambientProgFamily,
                                    keyOverride: keyOverride, tempoOverride: tempoOverride, moodOverride: moodOverride)
        }
        var pedalRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: AmbientZenPlan.pedalIndex))
        var bassRNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: AmbientZenPlan.bassIndex))
        var padRules: Set<String> = [], texRules: Set<String> = [], bassRules: Set<String> = []
        trackEvents[kTrackPads]    = AmbientZenTracks.pads(plan: plan, rng: &padsRNG, usedRuleIDs: &padRules)
        trackEvents[kTrackTexture] = AmbientZenTracks.texture(plan: plan, rng: &pedalRNG, usedRuleIDs: &texRules)
        trackEvents[kTrackBass]    = AmbientZenTracks.bass(plan: plan, rng: &bassRNG, usedRuleIDs: &bassRules)

        // Step 4: the bells (phase 2), Lead 1, Lead 2 and Rhythm, each reading the bed and the
        // bells before it for the sounding check. All of them stop before the pads' held breath.
        let bellRules = AmbientZenLoops.writeBells(plan: plan, globalSeed: seed, seeds: [:], tracks: &trackEvents)

        // Step 5: AMB-DRUM-005 Garden Pulse in the songs whose pulse dial is on (10 percent).
        var drumRules: Set<String> = ["AMB-DRUM-000"]
        if plan.dials.pulse {
            var pulseRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: AmbientZenPlan.pulseIndex))
            drumRules = []
            trackEvents[kTrackDrums] = AmbientZenTracks.gardenPulse(plan: plan, rng: &pulseRNG, usedRuleIDs: &drumRules)
        }

        // Trim to the last note of the three tracks plus the tail, as Ambient Piano trims. One
        // track holds to the end of the music by design, so this only ever cuts a song whose
        // tracks all ended early.
        let lastPadEnd = [kTrackPads, kTrackTexture, kTrackBass].flatMap { trackEvents[$0] }
            .map { $0.stepIndex + $0.durationSteps }.max() ?? 0
        let trimBars = (lastPadEnd + 15) / 16 + AmbientZenPlan.tailBars
        if lastPadEnd > 0, trimBars < frame.totalBars, trimBars > plan.outroStartBar {
            frame = frame.withTotalBars(trimBars)
            let cut = trimBars * 16
            for t in trackEvents.indices {
                trackEvents[t] = trackEvents[t].filter { $0.stepIndex < cut }.map {
                    MIDIEvent(stepIndex: $0.stepIndex, note: $0.note, velocity: $0.velocity,
                              durationSteps: Swift.min($0.durationSteps, cut - $0.stepIndex))
                }
            }
            var plan2 = AmbientZenPlan(dials: plan.dials, key: plan.key, tempo: plan.tempo,
                                       totalBars: trimBars, windows: plan.windows.compactMap { w in
                guard w.startBar < trimBars else { return nil }
                return AmbientZenPlan.makeWindow(start: w.startBar, length: Swift.min(w.endBar, trimBars) - w.startBar,
                                                 degree: w.degree, type: w.type, key: plan.key, mode: plan.mode)
            })
            plan2.swell = Array(plan.swell.prefix(trimBars))
            structure = plan2.structure()
            tonalMap  = TonalGovernanceBuilder.build(frame: frame, structure: structure)
        }

        // Zen's own Eno-joke titles (Zack, 2026-11-21); the last draw, so no note depends on it.
        let title = AmbientZenTitleGenerator.generate(rng: &rng)
        let log = buildAmbientZenLog(title: title, seed: seed, frame: frame, structure: structure, plan: plan,
                                     rulesByTrack: [kTrackLead1: bellRules[kTrackLead1] ?? [],
                                                    kTrackLead2: bellRules[kTrackLead2] ?? [],
                                                    kTrackPads: padRules,
                                                    kTrackRhythm: bellRules[kTrackRhythm] ?? [],
                                                    kTrackTexture: texRules, kTrackBass: bassRules,
                                                    kTrackDrums: drumRules])
        let stepAnnotations = buildStepAnnotations(structure: structure, trackEvents: trackEvents,
                                                   frame: frame, isAmbient: true, includeDrumFills: false)
        // Recorded so a saved Zen song reloads as Zen whatever the shares are by then.
        let forced: [String: String] = ["Zen": "true"]
        return SongState(
            frame: frame, structure: structure, tonalMap: tonalMap,
            trackEvents: trackEvents, globalSeed: seed, trackOverrides: [:],
            title: title, form: .singleA, style: .ambient,
            percussionStyle: .absent, kosmicProgFamily: .static_drone,
            generationLog: log, stepAnnotations: stepAnnotations,
            ambientProgFamily: ambientProgFamily, ambientLoopLengths: nil,
            ambientXFilesBlockRange: nil,
            ambientUseBrushKit: plan.dials.pulse,
            isAmbientPiano: false,
            isAmbientZen: true,
            ambientAudioTexture: nil,
            ambientAudioTextureOffset: 0,
            forcedRules: forced,
            keyOverride: keyOverride,
            tempoOverride: tempoOverride,
            moodOverride: moodOverride
        )
    }

    /// An Ambient Zen song on AMB-PADS-017 Tomba Drone: Pads alone. The song is still Zen (the style
    /// name, the saved file and the chips say so); only the rule differs (Zack, 2026-12-08).
    private static func generateZenTomba(
        seed: UInt64, rng: inout SeededRNG, frame: GlobalMusicalFrame, plan: AmbientZenPlan,
        padsRNG: inout SeededRNG, ambientProgFamily: AmbientProgressionFamily,
        keyOverride: String?, tempoOverride: Int?, moodOverride: Mood?
    ) -> SongState {
        // Every part ends together at the end of the music, so the song keeps its full length (the
        // music, then the 2-bar tail) and needs no trim.
        var trackEvents = [[MIDIEvent]](repeating: [], count: kTrackCount)
        var padRules: Set<String> = []
        let drone = AmbientZenTomba.body(plan: plan, rng: &padsRNG, usedRuleIDs: &padRules)
        trackEvents[kTrackPads] = drone.events
        let structure = plan.structure()
        let tonalMap  = TonalGovernanceBuilder.build(frame: frame, structure: structure)
        let title = AmbientZenTombaTitleGenerator.generate(rng: &rng)
        var log: [GenerationLogEntry] = []
        log.append(GenerationLogEntry(tag: "SONG", description: title, isTitle: true))
        let outro = structure.outroSection.map { ", \($0.lengthBars) bar outro" } ?? ""
        log.append(GenerationLogEntry(tag: "Style", description: "Ambient Zen – \(frame.tempo) bpm\(outro)"))
        log.append(GenerationLogEntry(tag: "Chords", description:
            "\(frame.key) \(frame.mode.rawValue), drifting fifths"))
        log.append(GenerationLogEntry(tag: AmbientZenTomba.ruleID, description: plan.dials.tombaLow
            ? AmbientZenTomba.lowRuleDescription : ambientRuleDescription(AmbientZenTomba.ruleID)))
        var stepAnnotations = buildStepAnnotations(structure: structure, trackEvents: trackEvents,
                                                   frame: frame, isAmbient: true, includeDrumFills: false,
                                                   droneOnly: true)
        for (step, lines) in drone.annotations { stepAnnotations[step, default: []].append(contentsOf: lines) }
        return SongState(
            frame: frame, structure: structure, tonalMap: tonalMap,
            trackEvents: trackEvents, globalSeed: seed, trackOverrides: [:],
            title: title, form: .singleA, style: .ambient,
            percussionStyle: .absent, kosmicProgFamily: .static_drone,
            generationLog: log, stepAnnotations: stepAnnotations,
            ambientProgFamily: ambientProgFamily, ambientLoopLengths: nil,
            ambientXFilesBlockRange: nil,
            ambientUseBrushKit: false,
            isAmbientPiano: false,
            isAmbientZen: true,
            ambientAudioTexture: nil,
            ambientAudioTextureOffset: 0,
            forcedRules: ["Zen": "true"],
            keyOverride: keyOverride,
            tempoOverride: tempoOverride,
            moodOverride: moodOverride
        )
    }

    /// The Ambient Zen log: the style line, the form, the key and mode, the dials in plain words,
    /// then the rules in track order. No line per chord change: no other style logs one.
    private static func buildAmbientZenLog(
        title: String, seed: UInt64, frame: GlobalMusicalFrame, structure: SongStructure, plan: AmbientZenPlan,
        rulesByTrack: [Int: Set<String>]
    ) -> [GenerationLogEntry] {
        var log: [GenerationLogEntry] = []
        log.append(GenerationLogEntry(tag: "SONG", description: title, isTitle: true))
        // The outro length rides on the Style line, as there is no Form line (Zack, 2026-11-21).
        let outro = structure.outroSection.map { ", \($0.lengthBars) bar outro" } ?? ""
        log.append(GenerationLogEntry(tag: "Style", description: "Ambient Zen – \(frame.tempo) bpm\(outro)"))
        // No Form line: every Zen song is one section and an outro, so it says nothing (Zack,
        // 2026-11-20). The key and mode sit on the Chords line only, with the pace and the way home.
        // The walk is a weighted random drift from the tonic (never the same chord twice running),
        // not a climb or a descent, so the line says "drifting" (Zack, 2026-11-20).
        // The walk always starts on the tonic, so "from I" is left out (Zack, 2026-11-21).
        // The pace and the way home are left out too: they say little from song to song (Zack, 2026-11-21).
        // A Big Ship song names its variant and the shape of its cycle (no numerals) instead: "Big Ship drift" for the
        // breathing pads (the subtler one), "Big Ship chords" for the block chords (Zack, 2026-11-21).
        switch plan.dials.cycle {
        case .none:
            log.append(GenerationLogEntry(tag: "Chords", description:
                "\(frame.key) \(frame.mode.rawValue) 7th chord drift\(plan.padColourWords)"))
        case .breathing, .block:
            let shape = plan.dials.cycle == .block
                ? "chords: 8-chord cycle"
                : "drift: slow cycle"
            log.append(GenerationLogEntry(tag: "Chords", description:
                "\(frame.key) \(frame.mode.rawValue) Big Ship \(shape)"))
        }
        let swellWords = AmbientZenPlan.swellDepthWords(seed: seed)
        // Medium dials aren't named; a song with every dial at medium says so in one phrase (Zack, 2026-11-21).
        let zenWords = [plan.dials.plainWords, swellWords == "medium" ? "" : "Swell:\(swellWords)"]
            .filter { !$0.isEmpty }.joined(separator: " ")
        log.append(GenerationLogEntry(tag: "Zen", description:
            zenWords.isEmpty ? "Breaths, Echo, Bells, Drift, Swell: medium" : zenWords))
        // In track order: Lead 1, Lead 2, Pads, Rhythm, Texture, Bass.
        for ruleID in (0..<kTrackCount).flatMap({ (rulesByTrack[$0] ?? []).sorted() }) {
            log.append(GenerationLogEntry(tag: ruleID, description: ambientRuleDescription(ruleID)))
        }
        return log
    }

    // MARK: - Per-track regenerate

    /// The held notes of the song's current tracks, for a regenerated Chill track to keep clear of
    /// (ChillClearance), as generation passes them: the stored tracks stand in for the ones
    /// generation had written at that point. Draws nothing.
    private static func regenChillBand(_ songState: SongState, _ tracks: [Int]) -> ChillClearance {
        ChillClearance(tracks.map { songState.trackEvents[$0] },
                       structure: songState.structure, scale: songState.frame.scalePCs)
    }

    /// The tracks a Chill lead listens to as it is written (ChillClearance): Lead 1 to the Pads
    /// and Bass, Lead 2 to those and Lead 1. Soho writes Rhythm before the leads, so both leads
    /// also hear it there. Generation and regen share it.
    private static func chillLeadBandTracks(lead2: Bool, soho: Bool) -> [Int] {
        [kTrackPads, kTrackBass] + (lead2 ? [kTrackLead1] : []) + (soho ? [kTrackRhythm] : [])
    }

    /// Regenerates a single track without touching any other track or the global seed.
    /// Appends regen log entries so the status box reflects the new rules used.
    /// Regenerates one track. A regeneration never leaves its track empty (Zack, 2026-11-22): when a
    /// rule comes back silent, the track is drawn again on the next seed in a fixed sequence, up to
    /// 12 times. The seed that finally plays is the one recorded in trackOverrides, so a reload
    /// replays it on the first try. Exempt: a track that is audio by design, Ambient's audio texture
    /// and base Chill and Blues Texture. A track that can't regenerate (it returns the song
    /// unchanged) is left as it is.
    static func regenerateTrack(_ trackIndex: Int, songState: SongState, overrideSeed: UInt64? = nil, passBodyBars: Int? = nil) -> SongState {
        var seed = overrideSeed ?? UInt64.random(in: .min ... .max)
        var result = regenerateTrackOnce(trackIndex, songState: songState, overrideSeed: seed, passBodyBars: passBodyBars)
        func emptyIsRight(_ s: SongState) -> Bool {
            guard trackIndex == kTrackTexture else { return false }
            return (s.style == .ambient && s.ambientAudioTexture != nil)
                || (s.style == .chill && !s.chillSohoVariation)
        }
        var tries = 0
        while tries < 12,
              result.generationLog.count > songState.generationLog.count,   // a real regeneration, not an early return
              result.trackEvents[trackIndex].isEmpty, !emptyIsRight(result) {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            result = regenerateTrackOnce(trackIndex, songState: songState, overrideSeed: seed, passBodyBars: passBodyBars)
            tries += 1
        }
        return result
    }

    private static func regenerateTrackOnce(_ trackIndex: Int, songState: SongState, overrideSeed: UInt64, passBodyBars: Int? = nil) -> SongState {
        let newTrackSeed = overrideSeed
        var rng = SeededRNG(seed: newTrackSeed)
        var usedRules: Set<String> = []
        let isSpace = songState.style == .kosmic && songState.isKosmicSpace
        let regenArrangement = isSpace
            ? KosmicSpaceArrangement.make(structure: songState.structure,
                                          totalBars: songState.frame.totalBars, seed: songState.globalSeed)
            : nil

        // Chill bass and drums pick their rule from the beat style, so a regeneration that kept the
        // song's style always came back with the same rule. It draws a fresh style from the form's
        // own pool, as generation does (Zack, 2026-11-22); the groove may drift from the other
        // tracks. Soho keeps its own latin or soul pool, which couples bass, drums and rhythm.
        let chillRegenBeatStyle = songState.chillSohoVariation ? songState.chillBeatStyle
            : ChillMusicalFrameGenerator.regenBeatStyle(blues: songState.chillBluesVariation, seed: newTrackSeed)

        var events: [MIDIEvent]
        var kosmicGapAnswers: [MIDIEvent] = []   // base Kosmic Lead 2 gap answers, joined after the regen filter
        var regenSolo: SoloWindows? = nil        // Motorik Lead 1 regenerated: its new solo windows
        var chillLead1Returns: Set<Int>? = nil   // Chill Lead 1 regenerated: its returns to form
        let isKosmic  = songState.style == .kosmic
        let isAmbient = songState.style == .ambient
        let isChill    = songState.style == .chill
        let isAmbPiano = isAmbient && songState.isAmbientPiano
        // Ambient Zen: every track but Drums rebuilds the song's ZenPlan and regenerates from it.
        // The bells after the regenerated track are rebuilt on their own seeds (zenBells below),
        // because their sounding check read the track that changed.
        let isAmbZen   = isAmbient && songState.isAmbientZen
        let zenPlan    = isAmbZen ? AmbientZenPlan.rebuild(from: songState) : nil
        // AMB-PADS-017 Tomba Drone: Pads alone. Every other track stays empty under regeneration
        // and the shuffle; a regenerated Pads track redraws the weather and the evolve swaps,
        // keeping the roots (docs/Ambient-Zen-plan.md, section 17).
        let isTomba    = zenPlan?.dials.tomba == true
        if isTomba && trackIndex != kTrackPads { return songState }
        var tombaRegenLines: [Int: [GenerationLogEntry]]? = nil
        let ambLoopLengths = songState.ambientLoopLengths
        // Motorik: the substyle and sync a generated song's passes take, so a regenerated track is
        // made and post-processed as generation makes it (found 2026-11-11: regen took no sync, so a
        // Kraftwerk song's regenerated Rhythm, Bass, Drums or Lead 1 drew ordinary rules, and no
        // regenerated track got the breakdown cut, the harmonic filter or the velocity arc).
        let isMotorik  = songState.style == .motorik
        let motNoir    = songState.motorikNoirVariation
        let motArcade  = songState.motorikArcadeVariation
        let motSync    = isMotorik ? songState.motorikSync : .none
        let motLock    = isMotorik && songState.motorikLock
        let motBase    = isMotorik && !motNoir && !motArcade && !motSync.isActive
        let motSyncWindows = motSync.isActive
            ? syncDropoutWindows(sync: motSync, totalBars: songState.frame.totalBars, seed: songState.globalSeed) : []
        // An Evolve pass (passBodyBars set) takes no breakdown: its leads are there to evolve, and
        // pass 1 nearly always spans the song's first breakdown, so the cut silenced the new leads
        // for 4 to 8 bars (Zack, 2026-11-11). The hook layout and the Lead 2 gap answers then see
        // no breakdown either.
        func motBreakdowns(_ solo: SoloWindows) -> [Range<Int>] {
            motBase && passBodyBars == nil
                ? breakdownWindows(totalBars: songState.frame.totalBars, seed: songState.globalSeed,
                                   avoiding: solo.main) : []
        }
        // The fill seams generation passes the drum pass: either side of the sync and the breakdowns.
        let motSeams = (motSyncWindows + motBreakdowns(songState.soloWindows))
            .flatMap { [$0.lowerBound - 1, $0.upperBound - 1] }
        let motArcadeDense = motArcade
            && !currentMotorikLead1Rules(songState.generationLog).isDisjoint(with: arcadeDenseArpRules)
        var motLead2IsGap = false                // Motorik Lead 2 regenerated as gap answers
        var motLead2Partner: Bool? = nil         // Kraftwerk Lead 2 regenerated: whether it doubles
        // For Ambient texture regen: may switch between audio and MIDI texture.
        var regenAmbientAudioTexture: String? = songState.ambientAudioTexture
        var regenAmbientAudioOffset:  Int     = songState.ambientAudioTextureOffset
        var ambientAudioTextureChanged = false
        // Chill Blues bass variation bars — captured here (instead of discarded) so the
        // regenerated track's own annotations replace the stale ones from whatever bass rule
        // was previously in place (see stepAnnotations rebuild below).
        var chillBassVariationRegen: [(bar: Int, kind: String)] = []
        // Chill Rhythm comping-mode switch point — same staleness concern as bass variation:
        // captured here so the regenerated track's own switch bar/rule replaces the old one.
        var chillRhythmSwitchRegen: (bar: Int, ruleID: String)? = nil
        var ambientPianoArcRegen: [(Int, String)]? = nil   // a regenerated Ambient Piano Lead 1's Arc lines
        switch trackIndex {
        case kTrackDrums:
            if let plan = zenPlan, plan.dials.pulse {
                // A Garden Pulse song regenerates its pulse; a Zen song without one stays silent.
                events = AmbientZenTracks.gardenPulse(plan: plan, rng: &rng, usedRuleIDs: &usedRules)
            } else if isAmbPiano || isAmbZen {
                return songState
            } else if isAmbient {
                let regenPercStyle = AmbientMusicalFrameGenerator.pickPercussionStyle(rng: &rng)
                events = AmbientDrumGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    percussionStyle: regenPercStyle,
                    rng: &rng, usedRuleIDs: &usedRules,
                    useBrushKit: songState.ambientUseBrushKit)
            } else if isKosmic {
                let regenPercStyle = isSpace
                    ? KosmicMusicalFrameGenerator.pickSpacePercussionStyle(rng: &rng)
                    : songState.isKosmicDrift
                    ? KosmicMusicalFrameGenerator.pickDriftPercussionStyle(tempo: songState.frame.tempo, rng: &rng)
                    : KosmicMusicalFrameGenerator.pickPercussionStyle(tempo: songState.frame.tempo, rng: &rng)
                events = KosmicDrumGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    percussionStyle: regenPercStyle,
                    rng: &rng, usedRuleIDs: &usedRules,
                    isKosmicDrift: songState.isKosmicDrift,
                    isDriftDreamscape: songState.isDriftDreamscape,
                    driftVelocityBase: 89,
                    spaceArrangement: regenArrangement,
                    spaceWalkingBass: songState.generationLog
                        .contains { KosmicDrumGenerator.spaceWalkingBasses.contains($0.tag) })
            } else if isChill {
                var ignoredFills: [Int] = []
                let regenSohoPlan: ChillDrumGenerator.SohoDrumPlan? = songState.chillSohoVariation
                    ? ChillDrumGenerator.sohoRegenPlan(beatStyle: songState.chillBeatStyle,
                                                       breakdownStyle: songState.chillBreakdownStyle,
                                                       seed: songState.globalSeed, rng: &rng)
                    : nil
                events = ChillDrumGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    beatStyle: chillRegenBeatStyle,
                    breakdownStyle: songState.chillBreakdownStyle,
                    bluesVariation: songState.chillBluesVariation,
                    sohoPlan: regenSohoPlan,
                    rng: &rng, usedRuleIDs: &usedRules, fillBars: &ignoredFills)
            } else {
                let rawDrum = DrumGenerator.generate(frame: songState.frame, structure: songState.structure, rng: &rng, usedRuleIDs: &usedRules, noirVariation: motNoir, arcadeVariation: motArcade, sync: motSync)
                var scratch = songState.trackEvents
                scratch[kTrackDrums] = rawDrum
                // The same arguments as generation's, which a later bass regen repeats to find these fills.
                events = DrumVariationEngine.apply(trackEvents: scratch, frame: songState.frame, structure: songState.structure, seed: newTrackSeed, noirVariation: motNoir, arcadeVariation: motArcade, kraftwerkSync: motSync.isActive, syncBoundaryBars: motSeams, syncBassIsLocked: motSync.includes(kTrackBass))[kTrackDrums]
            }
        case kTrackBass:
            if isAmbPiano {
                return songState
            } else if let plan = zenPlan {
                events = AmbientZenTracks.bass(plan: plan, rng: &rng, usedRuleIDs: &usedRules,
                                               ruleID: AmbientZenTracks.regenBassRule(seed: newTrackSeed))
            } else if isAmbient {
                events = AmbientBassGenerator.generate(
                    frame: songState.frame, tonalMap: songState.tonalMap,
                    rng: &rng, loopBars: songState.ambientLoopLengths?.bass ?? 11,
                    usedRuleIDs: &usedRules)
                events = AmbientChordFollow.follow(events, chords: songState.structure.chordPlan, track: kTrackBass)
            } else if isKosmic {
                var ignored: [Int] = []
                events = KosmicBassGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules,
                    bassEvolutionBars: &ignored,
                    isKosmicDrift: songState.isKosmicDrift,
                    isDriftDreamscape: songState.isDriftDreamscape,
                    driftVelocityBase: 89,
                    isKosmicSpace: isSpace, spaceArrangement: regenArrangement,
                    // The song's own Rhythm rule, from the log as generated: regen lines pile up
                    // after it, and reload replays Rhythm before Bass, so reading the whole log let
                    // a reloaded bass come back different from the one heard (found 2026-11-03).
                    spaceBusyRhythm: songState.generationLog.prefix { $0.tag != "⚡ REGEN" }
                        .contains { KosmicBassGenerator.spaceBusyRhythms.contains($0.tag) })
            } else if isChill {
                events = ChillBassGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    chillProgFamily: songState.chillProgFamily,
                    beatStyle: chillRegenBeatStyle,
                    breakdownStyle: songState.chillBreakdownStyle,
                    bluesVariation: songState.chillBluesVariation,
                    rng: &rng, usedRuleIDs: &usedRules,
                    variationAnnotations: &chillBassVariationRegen)
            } else {
                let rawBass = BassGenerator.generate(frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules, noirVariation: motNoir, arcadeVariation: motArcade, arcadeDenseMelody: motArcadeDense, sync: motSync)
                var scratch = songState.trackEvents
                scratch[kTrackBass] = rawBass
                scratch = PatternEvolver.apply(trackEvents: scratch, frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap, seed: newTrackSeed,
                                               skipForKraftwerkBass: !usedRules.isDisjoint(with: PatternEvolver.kraftwerkBassRules))
                // Locked to the fills the drums play: made from the drum track's own seed, its regen
                // override if it has one (until 2026-11-11 the song's seed even after a drum regen).
                scratch = DrumVariationEngine.lockBassToExistingFills(
                    trackEvents: scratch, frame: songState.frame, structure: songState.structure,
                    seed: songState.trackOverrides[kTrackDrums] ?? songState.globalSeed,
                    noirVariation: motNoir, arcadeVariation: motArcade, kraftwerkSync: motSync.isActive,
                    syncBoundaryBars: motSeams, syncBassIsLocked: motSync.includes(kTrackBass))
                events = scratch[kTrackBass]
            }
        case kTrackPads:
            if isAmbPiano && songState.ambientPianoRule == AmbientPianoRule.koln.rawValue {
                events = []   // Koln Winter never has pads
            } else if isAmbPiano {
                events = AmbientPadsGenerator.generateAmbientPianoPads(
                    pianoRule: songState.ambientPianoRule,
                    frame: songState.frame, tonalMap: songState.tonalMap,
                    totalBars: songState.frame.totalBars, rng: &rng, usedRuleIDs: &usedRules)
            } else if isTomba, let plan = zenPlan {
                let drone = AmbientZenTomba.body(plan: plan, rng: &rng, usedRuleIDs: &usedRules)
                events = drone.events
                tombaRegenLines = drone.annotations
            } else if let plan = zenPlan {
                events = AmbientZenTracks.pads(plan: plan, rng: &rng, usedRuleIDs: &usedRules,
                                               shell: AmbientZenTracks.regenShell(seed: newTrackSeed))
            } else if isAmbient {
                let loopBars = ambLoopLengths?.pads ?? 8
                let loop = AmbientPadsGenerator.generate(
                    frame: songState.frame, tonalMap: songState.tonalMap,
                    loopBars: loopBars, rng: &rng, usedRuleIDs: &usedRules)
                events = AmbientLoopTiler.tile(events: loop, loopBars: loopBars, totalBars: songState.frame.totalBars,
                                           chords: songState.structure.chordPlan, track: kTrackPads)
                // AMB-PADS-014 Airports 2/1 is reachable here as in a new song (25 percent), rolled
                // on a stream of its own so the pad loop's draws don't move. Without this a regenerated
                // base pad track could never bring it back (found 2026-11-22).
                var airportsRNG = SeededRNG(seed: newTrackSeed ^ 0xA127_0275_2F01_0014)
                if airportsRNG.nextDouble() < 0.25, !loop.isEmpty {
                    usedRules = ["AMB-PADS-014"]
                    events = AmbientPadsGenerator.airportsVoices(frame: songState.frame,
                                                                 chords: songState.structure.chordPlan, rng: &airportsRNG)
                }
                if let block = songState.ambientXFilesBlockRange {
                    let whistle = songState.trackEvents[kTrackLead1].filter { block.contains($0.stepIndex) }
                    events = clearAgainstWhistle(events, whistle: whistle)
                }
            } else if isKosmic {
                events = KosmicPadsGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    tonalMap: songState.tonalMap, kosmicProgFamily: songState.kosmicProgFamily,
                    rng: &rng, usedRuleIDs: &usedRules,
                    isKosmicDrift: songState.isKosmicDrift, isKosmicSpace: isSpace,
                    spaceArrangement: regenArrangement)
            } else if isChill {
                events = ChillPadsGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    breakdownStyle: songState.chillBreakdownStyle,
                    bluesVariation: songState.chillBluesVariation,
                    sohoVariation: songState.chillSohoVariation,
                    rng: &rng, usedRuleIDs: &usedRules)
            } else {
                events = PadsGenerator.generate(frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules, noirVariation: motNoir, arcadeVariation: motArcade, lock: motLock)
            }
        case kTrackLead1:
            if let plan = zenPlan {
                events = AmbientZenLoops.lead1(plan: plan, band: songState.trackEvents,
                                               density: AmbientZenLoops.regenBellDensity(seed: newTrackSeed, base: plan.dials.bellDensity),
                                               rng: &rng, usedRuleIDs: &usedRules)
            } else if isAmbPiano {
                // A fresh roll on a stream of its own, so the notes' draws don't move: any of the
                // three rules (Zack, 2026-11-22). The song's pads and tempo keep the original rule.
                var ruleRNG = SeededRNG(seed: newTrackSeed ^ 0x9150_7E40_AB1E_0001)
                let regenRule = ambientPianoRule(roll: ruleRNG.nextDouble())
                // Koln's vamp is redrawn per regen (Zack, 2026-11-24); the seed is never 0 here.
                let variation = newTrackSeed == 0 ? 1 : newTrackSeed
                let regenReach = ReachLog()
                events = AmbientLeadGenerator.generateAmbientPianoLead(
                    pianoRule: regenRule,
                    frame: songState.frame, totalBars: songState.frame.totalBars,
                    rng: &rng, usedRuleIDs: &usedRules,
                    params: .init(introEndBar: songState.structure.introSection?.endBar ?? 0,
                                  arcVariation: variation, reachLog: regenReach))
                ambientPianoArcRegen = ambientPianoArcLines(rule: regenRule, frame: songState.frame, variation: variation)
                    + regenReach.steps.prefix(1).map { ($0 / 16, "High-note reach") }
            } else if isAmbient {
                let loopBars = ambLoopLengths?.lead1 ?? 11
                var regenRules: Set<String> = []
                let loop = AmbientLeadGenerator.generateLead1(
                    frame: songState.frame, tonalMap: songState.tonalMap,
                    loopBars: loopBars, rng: &rng, usedRuleIDs: &regenRules,
                    structure: songState.structure)
                let isSectionSolo = regenRules.contains("AMB-LEAD-009") || regenRules.contains("AMB-LEAD-010")
                usedRules.formUnion(regenRules)
                events = isSectionSolo ? AmbientChordFollow.follow(loop, chords: songState.structure.chordPlan, track: kTrackLead1)
                    : AmbientLoopTiler.tile(events: loop, loopBars: loopBars, totalBars: songState.frame.totalBars,
                                           chords: songState.structure.chordPlan, track: kTrackLead1)
                // The same low stretches as the song (they come from the song seed).
                if !isSectionSolo {
                    events = ambientLowerLead(events, stretches: ambientLowLeadStretches(
                        seed: songState.globalSeed, loopBars: loopBars,
                        totalBars: songState.frame.totalBars, structure: songState.structure)).0
                }
            } else if isKosmic {
                // lead1BaseRule is read by nothing that plays. The X-Files bars matter to Lead 2,
                // which keeps out of them: a Lead 2 regen finds them by replaying Lead 1 on its seed.
                var unusedBaseRule = ""
                var unusedXFilesBars: [Int] = []
                events = KosmicLeadGenerator.generateLead1(
                    frame: songState.frame, structure: songState.structure,
                    tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules,
                    lead1BaseRule: &unusedBaseRule, xFilesBars: &unusedXFilesBars,
                    isKosmicDrift: songState.isKosmicDrift,
                    isDriftDreamscape: songState.isDriftDreamscape,
                    isKosmicSpace: isSpace, spaceArrangement: regenArrangement)
            } else if isChill {
                (events, _, _) = ChillLeadGenerator.generateLead1(
                    frame: songState.frame, structure: songState.structure,
                    leadInstrument: songState.chillLeadInstrument,
                    beatStyle: songState.chillBeatStyle,
                    breakdownStyle: songState.chillBreakdownStyle,
                    bluesVariation: songState.chillBluesVariation,
                    sohoVariation: songState.chillSohoVariation,
                    band: regenChillBand(songState, chillLeadBandTracks(lead2: false, soho: songState.chillSohoVariation)),
                    rng: &rng, usedRuleIDs: &usedRules, returns: { chillLead1Returns = $0 })
            } else {
                // The breakdown windows as generation hands them to Lead 1, so hooks and solo
                // returns lay out around them.
                let earlyBreakdownBars = Set(motBreakdowns(.none).flatMap { Array($0) })
                let lead1 = LeadGenerator.generateLead1(frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules, passBodyBars: passBodyBars, noirVariation: motNoir, arcadeVariation: motArcade, sync: motSync, breakdownBars: earlyBreakdownBars)
                events = lead1.events
                regenSolo = lead1.solo
            }
        case kTrackLead2:
            if let plan = zenPlan {
                events = AmbientZenLoops.lead2(plan: plan, band: songState.trackEvents, forcePlay: true,
                                               density: AmbientZenLoops.regenBellDensity(seed: newTrackSeed, base: plan.dials.bellDensity),
                                               rng: &rng, usedRuleIDs: &usedRules)
            } else if isAmbPiano {
                return songState
            } else if isAmbient {
                let loopBars = ambLoopLengths?.lead2 ?? 13
                let lead1Loop = Array(songState.trackEvents[kTrackLead1].filter { $0.stepIndex < loopBars * 16 })
                let loop = AmbientLeadGenerator.generateLead2(
                    frame: songState.frame, tonalMap: songState.tonalMap,
                    lead1Events: lead1Loop, loopBars: loopBars,
                    rng: &rng, usedRuleIDs: &usedRules)
                events = AmbientLoopTiler.tile(events: loop, loopBars: loopBars, totalBars: songState.frame.totalBars,
                                           chords: songState.structure.chordPlan, track: kTrackLead2)
            } else if isKosmic {
                // Drift has no Lead 2, as Noir has none (regen and Evolve's first pass gave it one
                // until 2026-11-11).
                if songState.isKosmicDrift { return songState }
                // The X-Files whistle bars of the Lead 1 playing, which Lead 2 stays silent over and
                // after. Lead 1 doesn't keep them, so they are found by replaying it on its own seed:
                // its regen override if it has one, else the song's Lead 1 stream (unchanged since
                // the regen draws nothing before it).
                var xFilesBars: [Int] = []
                if !isSpace {
                    var lead1RNG = SeededRNG(seed: songState.trackOverrides[kTrackLead1]
                        ?? SeededRNG.trackSeed(globalSeed: songState.globalSeed, trackIndex: kTrackLead1))
                    var lead1Rules: Set<String> = []
                    var lead1Base = ""
                    _ = KosmicLeadGenerator.generateLead1(
                        frame: songState.frame, structure: songState.structure,
                        tonalMap: songState.tonalMap, rng: &lead1RNG, usedRuleIDs: &lead1Rules,
                        lead1BaseRule: &lead1Base, xFilesBars: &xFilesBars)
                }
                events = KosmicLeadGenerator.generateLead2(
                    frame: songState.frame, structure: songState.structure,
                    tonalMap: songState.tonalMap, lead1Events: songState.trackEvents[kTrackLead1],
                    rng: &rng, usedRuleIDs: &usedRules, xFilesBars: xFilesBars, isKosmicSpace: isSpace,
                    spaceArrangement: regenArrangement,
                    rhythmEvents: songState.trackEvents[kTrackRhythm])
                // A gap-answer rule is written as generation writes it, from the Lead 1 now
                // playing; it is added after the regen filter below, which it has already had.
                if !isSpace, let gapRule = usedRules.first(where: GapAnswerEngine.isKosmicGapRule) {
                    kosmicGapAnswers = GapAnswerEngine.generate(
                        ruleID: gapRule, lead1: songState.trackEvents[kTrackLead1],
                        lead1RuleIDs: currentKosmicHookRules(songState.generationLog),
                        frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap,
                        blockedBars: [], pads: songState.trackEvents[kTrackPads], rng: &rng)
                }
            } else if isChill {
                let lead1Evts = songState.trackEvents[kTrackLead1]
                // Lead 1's handoff windows (where it lays out so Lead 2 can take over) are not kept
                // on the song, so they are found by replaying Lead 1 on its own seed: its regen
                // override if it has one, else the song's Lead 1 stream. Until 2026-11-11 a Lead 2
                // regen passed none and stopped filling those bars.
                var lead1RNG = SeededRNG(seed: songState.trackOverrides[kTrackLead1]
                    ?? SeededRNG.trackSeed(globalSeed: songState.globalSeed, trackIndex: kTrackLead1))
                var lead1Rules: Set<String> = []
                let handoffBars = ChillLeadGenerator.generateLead1(
                    frame: songState.frame, structure: songState.structure,
                    leadInstrument: songState.chillLeadInstrument,
                    beatStyle: songState.chillBeatStyle,
                    breakdownStyle: songState.chillBreakdownStyle,
                    bluesVariation: songState.chillBluesVariation,
                    sohoVariation: songState.chillSohoVariation,
                    band: regenChillBand(songState, chillLeadBandTracks(lead2: false, soho: songState.chillSohoVariation)),
                    rng: &lead1RNG, usedRuleIDs: &lead1Rules).handoffBars
                events = ChillLeadGenerator.generateLead2(
                    frame: songState.frame, structure: songState.structure,
                    lead1Instrument: songState.chillLeadInstrument,
                    lead1Events: lead1Evts, handoffBars: handoffBars,
                    bluesVariation: songState.chillBluesVariation,
                    sohoVariation: songState.chillSohoVariation,
                    keepInstrument: songState.chillLead2Instrument,
                    band: regenChillBand(songState, chillLeadBandTracks(lead2: true, soho: songState.chillSohoVariation)),
                    rng: &rng, usedRuleIDs: &usedRules).events
            } else if motNoir {
                // Noir has no Lead 2 (regen and Evolve's first pass gave it one until 2026-11-11).
                return songState
            } else if motSync.includes(kTrackRhythm) {
                // A Kraftwerk sync's Lead 2 is Rhythm's partner or silent, never a melodic rule.
                let partner = kraftwerkLead2(
                    rhythm: songState.trackEvents[kTrackRhythm],
                    rhythmIsOctaveUnison: !currentRules(songState.generationLog, track: kTrackRhythm) { $0 == "MOT-RTHM-014" }
                        .isEmpty,
                    totalBars: songState.frame.totalBars, rng: &rng)
                events = partner.events
                usedRules.insert(partner.ruleID)
                motLead2Partner = partner.isPartner
            } else {
                // With the song's solo windows, as generation's Lead 2 has them.
                events = LeadGenerator.generateLead2(frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap, lead1Events: songState.trackEvents[kTrackLead1], rng: &rng, usedRuleIDs: &usedRules, solo: songState.soloWindows, arcadeVariation: motArcade, arcadeDenseMelody: motArcadeDense, lock: motLock)
                // A gap-answer rule is written as generation writes it, from the Lead 1 now
                // playing, which already has its breakdowns and dropouts cut, and kept out of the
                // breakdown windows. The current Lead 1 rule comes from the log.
                if let gapRule = usedRules.first(where: GapAnswerEngine.isGapRule) {
                    motLead2IsGap = true
                    // The solo windows are the song's own, so Low bed and the breakdown windows
                    // see the same bars they did at generation.
                    let solo = songState.soloWindows
                    let (blocked, soloBars) = GapAnswerEngine.motorikBlocking(breakdowns: motBreakdowns(solo), solo: solo)
                    events = GapAnswerEngine.generate(
                        ruleID: gapRule, lead1: songState.trackEvents[kTrackLead1],
                        lead1RuleIDs: currentMotorikLead1Rules(songState.generationLog),
                        frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap,
                        blockedBars: blocked, soloBars: soloBars, pads: songState.trackEvents[kTrackPads],
                        band: songState.trackEvents[kTrackBass] + songState.trackEvents[kTrackRhythm], rng: &rng)
                }
            }
        case kTrackRhythm:
            if let plan = zenPlan {
                events = AmbientZenLoops.rhythm(plan: plan, band: songState.trackEvents, forcePlay: true,
                                                rng: &rng, usedRuleIDs: &usedRules)
            } else if isAmbPiano {
                return songState
            } else if isAmbient {
                let loopBars = ambLoopLengths?.rhythm ?? 5
                let loop = AmbientRhythmGenerator.generate(
                    frame: songState.frame, tonalMap: songState.tonalMap,
                    loopBars: loopBars, rng: &rng, usedRuleIDs: &usedRules)
                events = AmbientLoopTiler.tile(events: loop, loopBars: loopBars, totalBars: songState.frame.totalBars,
                                           chords: songState.structure.chordPlan, track: kTrackRhythm)
            } else if isKosmic {
                events = KosmicArpeggioGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules,
                    isKosmicDrift: songState.isKosmicDrift,
                    isKosmicSpace: isSpace, spaceArrangement: regenArrangement)
                if isSpace {
                    var peek = rng
                    events = KosmicArpeggioGenerator.spaceHoldBDensity(
                        events, structure: songState.structure, seed: peek.next() ^ 0x0B0B_5EED_0000_0005)
                }
            } else if isChill {
                events = ChillRhythmGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    beatStyle: songState.chillBeatStyle,
                    breakdownStyle: songState.chillBreakdownStyle,
                    bluesVariation: songState.chillBluesVariation,
                    melody: songState.chillSohoVariation ? nil
                        : regenChillBand(songState, [kTrackLead1, kTrackLead2]),
                    rng: &rng, usedRuleIDs: &usedRules,
                    switchAnnotation: &chillRhythmSwitchRegen)
            } else {
                events = RhythmGenerator.generate(frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules, noirVariation: motNoir, arcadeVariation: motArcade, sync: motSync, lock: motLock)
                if motSync.includes(kTrackRhythm) {
                    // As generation does, before anything doubles it.
                    events = limitIdenticalBars(events, trackIndex: kTrackRhythm,
                                                totalBars: songState.frame.totalBars, seed: newTrackSeed)
                }
            }
        case kTrackTexture:
            if isAmbPiano {
                return songState
            } else if let plan = zenPlan {
                // Zen's texture is always the MIDI pedal: never an audio texture.
                events = AmbientZenTracks.texture(plan: plan, rng: &rng, usedRuleIDs: &usedRules,
                                                  lowTide: AmbientZenTracks.regenLowTide(seed: newTrackSeed))
            } else if isAmbient {
                let loopBars = ambLoopLengths?.texture ?? 7
                let ambientFiles = Self.ambientAudioFilePool
                ambientAudioTextureChanged = true
                if rng.nextDouble() < 0.45 {
                    // Audio texture path (45%)
                    let file = ambientFiles[rng.nextInt(upperBound: ambientFiles.count)]
                    let offset = [0, 15, 30, 45][rng.nextInt(upperBound: 4)]
                    events = []
                    regenAmbientAudioTexture = file
                    regenAmbientAudioOffset  = offset
                    usedRules.insert(Self.ambientAudioTextureRuleID(for: file))
                } else {
                    // MIDI texture path (55%)
                    let loop = AmbientTextureGenerator.generate(
                        frame: songState.frame, tonalMap: songState.tonalMap,
                        loopBars: loopBars, rng: &rng, usedRuleIDs: &usedRules)
                    events = AmbientLoopTiler.tile(events: loop, loopBars: loopBars, totalBars: songState.frame.totalBars,
                                           chords: songState.structure.chordPlan, track: kTrackTexture)
                    regenAmbientAudioTexture = nil
                    regenAmbientAudioOffset  = 0
                }
            } else if isKosmic {
                events = KosmicTextureGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    tonalMap: songState.tonalMap,
                    kosmicProgFamily: songState.kosmicProgFamily,
                    rng: &rng, usedRuleIDs: &usedRules,
                    isKosmicDrift: songState.isKosmicDrift,
                    isKosmicSpace: isSpace, spaceArrangement: regenArrangement)
            } else if isChill && songState.chillSohoVariation {
                // Chill Soho texture is MIDI and never absent — regenerate it, re-reading the
                // song's existing drum track so the stabs still land on its crashes.
                events = ChillSohoTextureGenerator.generate(
                    frame: songState.frame, structure: songState.structure,
                    drumEvents: songState.trackEvents[kTrackDrums],
                    breakdownStyle: songState.chillBreakdownStyle,
                    leadEvents: songState.trackEvents[kTrackLead1] + songState.trackEvents[kTrackLead2],
                    rng: &rng, usedRuleIDs: &usedRules)
            } else if isChill {
                // Base Chill and Blues texture is audio-only; regen is a no-op for the MIDI track.
                events = []
            } else {
                events = TextureGenerator.generate(frame: songState.frame, structure: songState.structure, tonalMap: songState.tonalMap, rng: &rng, usedRuleIDs: &usedRules, noirVariation: motNoir, arcadeVariation: motArcade, sync: motSync, syncWindows: motSyncWindows, lock: motLock)
            }
        default:
            return songState
        }

        // Motorik: the passes generation runs on this track, in generation's order (steps 10 to 13.6),
        // against the song as it now plays. Not repeated: ArrangementFilter's spotlight, which draws
        // across all the tracks at once and would need the others as they were before it.
        var motPartnerLead2: (events: [MIDIEvent], ruleID: String)? = nil
        if isMotorik {
            let total = songState.frame.totalBars
            func cut(_ evs: [MIDIEvent], _ windows: [Range<Int>]) -> [MIDIEvent] {
                let steps = windows.map { ($0.lowerBound * 16)..<($0.upperBound * 16) }
                return steps.isEmpty ? evs : evs.filter { ev in !steps.contains { $0.contains(ev.stepIndex) } }
            }
            func simplified(_ evs: [MIDIEvent]) -> [MIDIEvent] {                       // step 10
                var scratch = songState.trackEvents
                scratch[trackIndex] = evs
                return DensitySimplifier.simplify(trackEvents: scratch, frame: songState.frame,
                                                  structure: songState.structure,
                                                  exemptTracks: motSync.isActive ? [kTrackLead2] : [])[trackIndex]
            }
            func filteredLead(_ evs: [MIDIEvent], track: Int, hook: Bool = false, skipClash: Bool = false) -> [MIDIEvent] {
                HarmonicFilter.filterLead(evs, track: track, pads: songState.trackEvents[kTrackPads],  // step 11
                                          frame: songState.frame, structure: songState.structure,
                                          skipClashFilter: skipClash || hook,
                                          bounds: kRegisterBounds[track] ?? RegisterBounds(low: 55, high: 88),
                                          uniformLift: hook)
            }
            switch trackIndex {
            case kTrackLead1:
                let isLD1012 = usedRules.contains("MOT-LD1-028")
                events = filteredLead(simplified(events), track: kTrackLead1,
                                      hook: usedRules.contains(where: HookLeadEngine.isMotorikHookRule),
                                      skipClash: isLD1012)
                if isLD1012 { events = removeIsolatedPhrases(events, minNotes: 2, maxGapSteps: 16) }  // step 11.5
            case kTrackLead2 where !motLead2IsGap:   // gap answers had their own filter pass
                events = filteredLead(simplified(events), track: kTrackLead2)
            case kTrackPads:
                // Step 10.7: a sparse solo Lead 1 has the pads thinned outside its windows.
                let solo = songState.soloWindows
                if !solo.isEmpty, songState.trackEvents[kTrackLead1]
                    .filter({ ev in !solo.short.contains { $0.contains(ev.stepIndex / 16) } }).count < 30 {
                    let soloBars = solo.allBars
                    var padGateRNG = SeededRNG(seed: newTrackSeed &+ 0xE1)
                    events = events.filter { ev in
                        soloBars.contains(ev.stepIndex / 16) || padGateRNG.nextDouble() < 0.70
                    }
                }
                events = HarmonicFilter.velocityArc(events, frame: songState.frame, structure: songState.structure)
            case kTrackRhythm, kTrackTexture:
                events = HarmonicFilter.velocityArc(events, frame: songState.frame, structure: songState.structure)
            default:
                break
            }
            // Step 12.5: the base Motorik breakdowns, around the solo now playing.
            if [kTrackLead1, kTrackLead2, kTrackRhythm].contains(trackIndex) {
                events = cut(events, motBreakdowns(regenSolo ?? songState.soloWindows))
            }
            // Step 13.5: the sync drops out together; Texture plays through, a partner Lead 2 goes too.
            if (motSync.includes(trackIndex) && trackIndex != kTrackTexture)
                || (trackIndex == kTrackLead2 && motLead2Partner == true) {
                events = cut(events, motSyncWindows)
            }
            // Step 13.6: the repeat guard on every track of a sync song (Rhythm had it above).
            if motSync.isActive && trackIndex != kTrackRhythm {
                events = limitIdenticalBars(events, trackIndex: trackIndex, totalBars: total, seed: newTrackSeed)
            }
            // A synced Rhythm's partner Lead 2 follows the new Rhythm, re-derived on Lead 2's own seed
            // so it keeps its doubling stretches and offset. Reload replays Lead 2's override before
            // Rhythm's, so this also keeps a reloaded partner in step.
            if trackIndex == kTrackRhythm && motSync.includes(kTrackRhythm) {
                let lead2Seed = songState.trackOverrides[kTrackLead2]
                var lead2RNG = SeededRNG(seed: lead2Seed
                    ?? SeededRNG.trackSeed(globalSeed: songState.globalSeed, trackIndex: 67))
                let partner = kraftwerkLead2(rhythm: events, rhythmIsOctaveUnison: usedRules.contains("MOT-RTHM-014"),
                                             totalBars: total, rng: &lead2RNG)
                var lead2 = filteredLead(partner.events, track: kTrackLead2)
                if partner.isPartner { lead2 = cut(lead2, motSyncWindows) }
                lead2 = limitIdenticalBars(lead2, trackIndex: kTrackLead2, totalBars: total,
                                           seed: lead2Seed ?? songState.globalSeed)
                motPartnerLead2 = (lead2, partner.ruleID)
            }
        }

        // A regenerated Chill lead gets the same groove passes the full generator applies.
        // Without this it reverts to raw generator output — strays back on the weak sixteenths,
        // clipped joins back in — and the song audibly changes feel mid-way. That matters most in
        // evolve mode, whose first pass regenerates exactly Lead 1 and Lead 2, but it reaches the
        // ⚡ REGEN button and the instrument-override rebuilds by the same route.
        //
        // The rhythm section is read from `songState`: the groove already playing, which is what
        // the lead has to sit against. If bass or drums are regenerated in the same batch the
        // lead is aligned to the outgoing groove, not the incoming one — today that only arises
        // when an absent bass or drum track is added to an evolve pass.
        var grooveFixupRegen: String? = nil
        if isChill, trackIndex == kTrackLead1 || trackIndex == kTrackLead2 {
            // Then the harmonic filter and the register fold, as a generated song's leads get.
            // Without them a regenerated lead skipped the clash guard, the lift above the pads
            // and the velocity arc (found 2026-10-16).
            let finished = finishedChillLead(
                events, track: trackIndex,
                lift: !(trackIndex == kTrackLead2 && usedRules.contains("CHL-LD2-002")),
                bounds: chillLeadRegister(trackIndex == kTrackLead1 ? songState.chillLeadInstrument
                                                                    : songState.chillLead2Instrument),
                band: songState.trackEvents, frame: songState.frame, structure: songState.structure)
            events = finished.events
            if finished.count > 0 {
                // L1 always first, so the row reads the same way as the generation log's.
                let n    = finished.moved
                let mine = "\(n)/\(finished.count)"
                let l1   = trackIndex == kTrackLead1 ? mine : "N/A"
                let l2   = trackIndex == kTrackLead1 ? "N/A" : mine
                grooveFixupRegen = n == 0 ? "No changes!" : "L1: \(l1), L2: \(l2) fixes"
            }
        }

        // A regenerated Kosmic lead gets the harmonic filter a generated song's leads get, the clash
        // guard, the lift above the pads and the velocity arc; regen had skipped it (found 2026-11-03).
        // A Kosmic hook Lead 1 skips the clash guard and gets one octave decision, as generation
        // gives it (found 2026-11-10). Gap answers had their own pass and join afterwards.
        if isKosmic, trackIndex == kTrackLead1 || trackIndex == kTrackLead2 {
            let hook = trackIndex == kTrackLead1 && usedRules.contains(where: HookLeadEngine.isKosmicHookRule)
            events = HarmonicFilter.filterLead(events, track: trackIndex,
                                               pads: songState.trackEvents[kTrackPads],
                                               frame: songState.frame, structure: songState.structure,
                                               skipClashFilter: hook,
                                               bounds: kRegisterBounds[trackIndex] ?? RegisterBounds(low: 55, high: 88),
                                               uniformLift: hook)
            if trackIndex == kTrackLead2 && !kosmicGapAnswers.isEmpty {
                events = (events + kosmicGapAnswers).sorted { $0.stepIndex < $1.stepIndex }
            }
        }
        // Kosmic Pads, Rhythm and Texture get the song's velocity arc, as HarmonicFilter gives them
        // in a generated song (regen had skipped it, so a regenerated intro played at full strength).
        if isKosmic, [kTrackPads, kTrackRhythm, kTrackTexture].contains(trackIndex) {
            events = HarmonicFilter.velocityArc(events, frame: songState.frame, structure: songState.structure)
        }

        // A regenerated Drift track gets its bridge treatment, as generation gives it, replayed on a
        // copy of the song so the other tracks are untouched. Lead 1's Lead Synth is rebuilt below.
        if isKosmic && songState.isKosmicDrift
            && [kTrackLead1, kTrackPads, kTrackRhythm, kTrackBass, kTrackDrums].contains(trackIndex) {
            var song = songState.trackEvents
            song[trackIndex] = events
            _ = applyDriftBridges(&song, structure: songState.structure, seed: songState.globalSeed)
            events = song[trackIndex]
        }

        // Build regen log entries for the status box
        let trackName = trackIndex < kTrackNames.count ? kTrackNames[trackIndex] : "Track \(trackIndex)"
        var regenLog: [GenerationLogEntry] = [
            GenerationLogEntry(tag: "⚡ REGEN", description: trackName, isTitle: true)
        ]
        if let g = grooveFixupRegen {
            regenLog.append(GenerationLogEntry(tag: "Groove fixup", description: g))
        }
        if usedRules.isEmpty {
            regenLog.append(GenerationLogEntry(tag: "—", description: "no rules captured"))
        } else {
            for ruleID in usedRules.sorted() {
                // No per-song draws in parentheses: the log stays short (Zack, 2026-11-02)
                var desc = ruleDescription(ruleID, trackIndex: trackIndex)
                if ruleID == AmbientZenTomba.ruleID, zenPlan?.dials.tombaLow == true { desc = AmbientZenTomba.lowRuleDescription }
                let tag  = (ruleID == "BASS-EVOL" || ruleID == "BASS-DEVOL") ? "BASS" : ambientPianoLogTag(ruleID)
                regenLog.append(GenerationLogEntry(tag: tag, description: desc))
            }
        }
        // Ambient Zen: a regenerated Lead 1 or Lead 2 re-rolls its bell density; name it.
        if zenPlan != nil, trackIndex == kTrackLead1 || trackIndex == kTrackLead2 {
            let word = AmbientZenLoops.densityWord(AmbientZenLoops.regenBellDensity(seed: newTrackSeed, base: zenPlan?.dials.bellDensity ?? 45))
            regenLog.append(GenerationLogEntry(tag: "Zen", description: "Bells:\(word)"))
        }

        // Bass regen: drop stale "Bass variation ..." annotations left over from whichever bass
        // rule was previously in place, and replace them with this regen's own (if any) — a
        // regenerated bass track's variation bars are almost certainly at different bars/kinds.
        var newStepAnnotations: [Int: [GenerationLogEntry]]? = nil
        if trackIndex == kTrackBass && isChill {
            var cleared = songState.stepAnnotations
            for key in cleared.keys {
                cleared[key]?.removeAll { $0.tag == "Bass" && $0.description.hasPrefix("variation") }
                if cleared[key]?.isEmpty == true { cleared.removeValue(forKey: key) }
            }
            for (bar, kind) in chillBassVariationRegen {
                cleared[bar * 16, default: []].append(GenerationLogEntry(tag: "Bass", description: "variation \(kind)"))
            }
            newStepAnnotations = cleared
        }

        // Rhythm regen: same staleness concern as Bass above — drop the old "Rhythm switch to
        // ..." line and replace it with this regen's own switch point (if any).
        if trackIndex == kTrackRhythm && isChill {
            var cleared = songState.stepAnnotations
            for key in cleared.keys {
                cleared[key]?.removeAll { $0.tag == "Rhythm" && $0.description.hasPrefix("switch to") }
                if cleared[key]?.isEmpty == true { cleared.removeValue(forKey: key) }
            }
            if let (bar, ruleID) = chillRhythmSwitchRegen {
                cleared[bar * 16, default: []].append(
                    GenerationLogEntry(tag: "Rhythm", description: "switch to \(chillRhythmShortName(ruleID))"))
            }
            newStepAnnotations = cleared
        }

        // Tomba Pads regen: the old drone's lines go, and the new drone's come in.
        if let lines = tombaRegenLines {
            var notes = newStepAnnotations ?? songState.stepAnnotations
            for key in notes.keys {
                notes[key]?.removeAll { AmbientZenTomba.annotationTags.contains($0.tag) }
                if notes[key]?.isEmpty == true { notes.removeValue(forKey: key) }
            }
            for (step, entries) in lines { notes[step, default: []].append(contentsOf: entries) }
            newStepAnnotations = notes
        }

        // Ambient Piano Lead 1 regen: the old rule's Arc lines go, and the new rule's come in
        // (a regen can switch rule, and Koln's vamp is redrawn).
        if let lines = ambientPianoArcRegen {
            var notes = newStepAnnotations ?? songState.stepAnnotations
            for key in notes.keys {
                notes[key]?.removeAll { $0.tag == "Arc" }
                if notes[key]?.isEmpty == true { notes.removeValue(forKey: key) }
            }
            for (bar, desc) in lines {
                notes[bar * 16, default: []].append(GenerationLogEntry(tag: "Arc", description: desc, isTitle: false))
            }
            newStepAnnotations = notes
        }

        // Kosmic Space: a regenerated drum track may be a different box, with its own fills and
        // stretches, and a regenerated Lead 2 may play where the old one did not, so their playback
        // lines are rebuilt rather than kept (found 2026-11-03).
        if let arr = regenArrangement, trackIndex == kTrackDrums || trackIndex == kTrackLead2 {
            var notes = newStepAnnotations ?? songState.stepAnnotations
            let drumLines: Set<String> = ["Drums simplify", "Drums drop out", "Drums return"]
            for key in notes.keys {
                notes[key]?.removeAll { e in
                    trackIndex == kTrackDrums
                        ? e.tag == "Drum fill" || (e.tag.isEmpty && drumLines.contains(e.description))
                        : e.tag.isEmpty && e.description.hasPrefix("Sequencer")
                }
                if notes[key]?.isEmpty == true { notes.removeValue(forKey: key) }
            }
            if trackIndex == kTrackDrums {
                appendSpaceDrumLines(&notes, arr, drumRules: usedRules)
                for (step, lines) in spaceFillLines(drums: events, drumRules: usedRules, structure: songState.structure,
                                                    totalBars: songState.frame.totalBars) {
                    notes[step, default: []] += lines
                }
            } else {
                appendSpaceBreakLines(&notes, arr, lead2: events)
            }
            newStepAnnotations = notes
        }

        // Ambient Zen: the bells after the regenerated track, rebuilt on their own seeds against
        // the new track. A bell track with an override always plays, so this is the same rebuild
        // a reload's replay makes, in whatever order the overrides replay.
        var zenBells: [[MIDIEvent]]? = nil
        if let plan = zenPlan, !isTomba, trackIndex != kTrackRhythm, trackIndex != kTrackDrums {
            var band = songState.trackEvents
            band[trackIndex] = events
            let seeds = songState.trackOverrides.filter { [kTrackLead1, kTrackLead2, kTrackRhythm].contains($0.key) }
            let from = trackIndex == kTrackLead1 ? kTrackLead2 : trackIndex == kTrackLead2 ? kTrackRhythm : kTrackLead1
            AmbientZenLoops.writeBells(plan: plan, globalSeed: songState.globalSeed, seeds: seeds,
                                       tracks: &band, from: from)
            zenBells = band
        }

        var updated = songState.replacingEvents(events, forTrack: trackIndex, appendingLog: regenLog,
                                                 replacingStepAnnotations: newStepAnnotations)
        if let bells = zenBells {
            for t in [kTrackLead1, kTrackLead2, kTrackRhythm] where t != trackIndex
                && bells[t] != songState.trackEvents[t] {
                updated = updated.replacingEvents(bells[t], forTrack: t)
            }
        }
        if ambientAudioTextureChanged {
            updated = updated.withAmbientAudioTexture(regenAmbientAudioTexture, offset: regenAmbientAudioOffset)
        }
        updated.trackOverrides[trackIndex] = newTrackSeed
        if let solo = regenSolo { updated.soloWindows = solo }
        if let partner = motPartnerLead2 {
            updated = updated.replacingEvents(partner.events, forTrack: kTrackLead2)
        }
        // Kosmic Space: a KOS-LD2-001 stereo twin follows a regenerated Rhythm, so it stays a twin.
        // Reload replays Lead 2's override before Rhythm's, so this also keeps a reloaded twin in step.
        if isSpace, trackIndex == kTrackRhythm, songState.isSpaceStereoTwin {
            updated = updated.replacingEvents(KosmicLeadGenerator.spaceStereoTwin(rhythm: events, structure: songState.structure),
                                              forTrack: kTrackLead2)
        }
        // A regenerated Kosmic Lead 1 takes its Lead Synth doubling with it; the Polysynth had kept
        // doubling the old line under the new one (found 2026-11-03).
        if isKosmic && trackIndex == kTrackLead1 {
            updated = updated.replacingEvents(kosmicLeadSynth(events, isKosmicDrift: songState.isKosmicDrift),
                                              forTrack: kTrackLeadSynth)
        }
        // A regenerated bass has its own slides; re-mark them in the log.
        if trackIndex == kTrackBass && isChill { updated = ChillBassSlides.annotated(updated) }
        // A regenerated Chill Lead 1 has its own returns to form; re-mark them.
        if let returns = chillLead1Returns {
            var notes = updated.stepAnnotations
            markReturnsToForm(&notes, returns: returns, lead1: updated.trackEvents[kTrackLead1])
            updated = updated.replacingEvents(updated.trackEvents[kTrackLead1], forTrack: kTrackLead1,
                                              appendingLog: [], replacingStepAnnotations: notes)
        }
        return updated
    }

    // MARK: - Kosmic Space playback lines
    // Built here, not inline, so a regenerated drum, Lead 2 or Rhythm track rebuilds its own lines
    // rather than keeping the old track's (found 2026-11-03).

    /// The sequencer break, naming only the parts really playing either side of it.
    static func appendSpaceBreakLines(_ notes: inout [Int: [GenerationLogEntry]],
                                      _ arr: KosmicSpaceArrangement, lead2: [MIDIEvent]) {
        guard let b = arr.sequencerBreak else { return }
        func plays(_ bars: Range<Int>) -> Bool { lead2.contains { bars.contains($0.stepIndex / 16) } }
        var leaving = ["Sequencer"], returning = ["Sequencer"]
        if plays((b.lowerBound - 4)..<b.lowerBound) { leaving.append("Lead 2") }
        if plays(b.upperBound..<(b.upperBound + 4)) { returning.append("Lead 2") }
        func line(_ parts: [String], _ one: String, _ many: String) -> String {
            parts.joined(separator: " and ") + " " + (parts.count == 1 ? one : many)
        }
        notes[b.lowerBound * 16, default: []].append(
            GenerationLogEntry(tag: "", description: line(leaving, "drops out", "drop out")))
        notes[b.upperBound * 16, default: []].append(
            GenerationLogEntry(tag: "", description: line(returning, "returns", "return")))
    }

    /// Simpler drum stretches, called out as they start and end, for the song's Space drum rule.
    /// Mini Pops drops out in its first two; Hand Percussion thins over every bass or drum stretch.
    static func appendSpaceDrumLines(_ notes: inout [Int: [GenerationLogEntry]],
                                     _ arr: KosmicSpaceArrangement, drumRules: Set<String>) {
        let calls: [(range: Range<Int>, start: String)]
        if drumRules.contains("KOS-DRUM-009") || drumRules.contains("KOS-DRUM-010") || drumRules.contains("KOS-DRUM-005") { calls = arr.drumThins.map { ($0.range, "Drums simplify") } }
        else if drumRules.contains("KOS-DRUM-001") { calls = arr.miniPopsDropouts.map { ($0, "Drums drop out") } }
        else if drumRules.contains("KOS-DRUM-012") { calls = arr.thinRanges.map { ($0, "Drums simplify") } }
        else { calls = [] }
        for c in calls {
            notes[c.range.lowerBound * 16, default: []].append(GenerationLogEntry(tag: "", description: c.start))
            notes[c.range.upperBound * 16, default: []].append(GenerationLogEntry(tag: "", description: "Drums return"))
        }
    }

    /// Kosmic Drift's bridge treatments, one per bridge section, shaping the events in its bars:
    /// Rhythm, Lead 1, Bass, Drums and Pads. Returns the log label for each bridge's first bar.
    /// Its draws come from streams on the song seed and depend on no note except the modulation
    /// bridge's Rhythm thinning, which touches Rhythm alone, so a regen can replay it for one track
    /// on a copy of the song and keep that track (found 2026-11-03: regen had skipped it).
    static func applyDriftBridges(_ trackEvents: inout [[MIDIEvent]], structure: SongStructure,
                                  seed: UInt64) -> [Int: String] {
        var driftBridgeLabels: [Int: String] = [:]   // [bridgeStartBar: logLabel]
        let bridgeSections = structure.sections.filter {
            $0.label == .bridge || $0.label == .bridgeAlt || $0.label == .bridgeMelody
        }
        if !bridgeSections.isEmpty {
            var bridgeRNG = SeededRNG(seed: seed &+ 0xDB)

            for sec in bridgeSections {
                let s = sec.startBar; let e = sec.endBar

                // Helper: is an event inside this bridge section?
                func inBridge(_ ev: MIDIEvent) -> Bool {
                    let b = ev.stepIndex / 16; return b >= s && b < e
                }

                // Pick Drift bridge type — weighted per plan
                // Harmonic Dissolution 35%, Modulation+Thin 25%, Solo Breath 20%,
                // Textural Fade 12%, Bass Exit 8%
                let bRoll = bridgeRNG.nextDouble()
                let bridgeType: Int  // 0=dissolution, 1=modulation, 2=breath, 3=fade, 4=bassExit
                if      bRoll < 0.35 { bridgeType = 0 }
                else if bRoll < 0.60 { bridgeType = 1 }
                else if bRoll < 0.80 { bridgeType = 2 }
                else if bRoll < 0.92 { bridgeType = 3 }
                else                 { bridgeType = 4 }

                switch bridgeType {

                case 0: // HARMONIC DISSOLUTION
                // Sequencer stops. Lead silent. Bass silent.
                // Pads sustain softly — the only sound is held chords dissolving into reverb.
                driftBridgeLabels[s] = "Harmonic dissolution"
                trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter { !inBridge($0) }
                trackEvents[kTrackLead1]  = trackEvents[kTrackLead1].filter  { !inBridge($0) }
                trackEvents[kTrackBass]   = trackEvents[kTrackBass].filter   { !inBridge($0) }
                trackEvents[kTrackDrums]  = trackEvents[kTrackDrums].filter  { !inBridge($0) }
                // Pads: keep but soften — they blur and sustain into the silence
                trackEvents[kTrackPads] = trackEvents[kTrackPads].map { ev in
                    guard inBridge(ev) else { return ev }
                    return MIDIEvent(stepIndex: ev.stepIndex, note: ev.note,
                                     velocity: UInt8(max(15, Int(ev.velocity) * 55 / 100)),
                                     durationSteps: ev.durationSteps)
                }

                case 1: // MODULATION + THINNED GROOVE
                // Groove strips to kick only. Sequencer thins. Pads + bass + rhythm
                // transpose by ±3 or +5 semitones. Harmonic shift with rhythmic continuity.
                let semitones = bridgeRNG.nextDouble() < 0.60 ? 3 : 5
                driftBridgeLabels[s] = "Modulation +\(semitones) semitones"
                // Drums: kick only in bridge
                let kickNote = GMDrum.kick.rawValue
                trackEvents[kTrackDrums] = trackEvents[kTrackDrums].filter { ev in
                    guard inBridge(ev) else { return true }
                    return ev.note == kickNote
                }
                // Rhythm: thin to 35% non-downbeat retention
                var modRNG = SeededRNG(seed: seed &+ 0xDC)
                trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter { ev in
                    guard inBridge(ev) else { return true }
                    return ev.stepIndex % 16 == 0 || modRNG.nextDouble() < 0.35
                }
                // Transpose melodic tracks by semitones
                for track in [kTrackRhythm, kTrackBass, kTrackPads, kTrackLead1] {
                    trackEvents[track] = trackEvents[track].map { ev in
                        guard inBridge(ev) else { return ev }
                        let newNote = Int(ev.note) + semitones
                        guard newNote >= 0 && newNote <= 127 else { return ev }
                        return MIDIEvent(stepIndex: ev.stepIndex, note: UInt8(newNote),
                                         velocity: ev.velocity, durationSteps: ev.durationSteps)
                    }
                }

                case 2: // SOLO BREATH
                // Everything drops except Lead 1 and a softened root pad.
                // No groove, no sequencer, no bass — maximum space for the lead voice.
                driftBridgeLabels[s] = "Solo breath"
                trackEvents[kTrackRhythm] = trackEvents[kTrackRhythm].filter { !inBridge($0) }
                trackEvents[kTrackDrums]  = trackEvents[kTrackDrums].filter  { !inBridge($0) }
                trackEvents[kTrackBass]   = trackEvents[kTrackBass].filter   { !inBridge($0) }
                // Pads: keep only the lowest note per step (root drone), softened
                var breathPadByStep: [Int: MIDIEvent] = [:]
                for ev in trackEvents[kTrackPads] where inBridge(ev) {
                    if let existing = breathPadByStep[ev.stepIndex] {
                        if ev.note < existing.note { breathPadByStep[ev.stepIndex] = ev }
                    } else {
                        breathPadByStep[ev.stepIndex] = ev
                    }
                }
                trackEvents[kTrackPads] = trackEvents[kTrackPads].filter { !inBridge($0) }
                    + breathPadByStep.values.map { ev in
                        MIDIEvent(stepIndex: ev.stepIndex, note: ev.note,
                                  velocity: UInt8(max(15, Int(ev.velocity) * 50 / 100)),
                                  durationSteps: ev.durationSteps)
                    }.sorted { $0.stepIndex < $1.stepIndex }

                case 3: // TEXTURAL FADE
                // All tracks fade to near-silence over the bridge span — rhythm, bass,
                // pads, drums all ramp down to ~20% velocity. Lead stays at full level
                // so it surfaces above the fading texture.
                driftBridgeLabels[s] = "Textural fade"
                let bridgeSteps = sec.lengthBars * 16
                for track in [kTrackRhythm, kTrackBass, kTrackPads, kTrackDrums] {
                    trackEvents[track] = trackEvents[track].map { ev in
                        guard inBridge(ev) else { return ev }
                        let pos = Double(ev.stepIndex - s * 16) / Double(max(1, bridgeSteps))
                        let scale = max(20, Int(100 - pos * 80))   // 100% → 20%
                        return MIDIEvent(stepIndex: ev.stepIndex, note: ev.note,
                                         velocity: UInt8(max(1, Int(ev.velocity) * scale / 100)),
                                         durationSteps: ev.durationSteps)
                    }
                }

                default: // BASS EXIT (case 4)
                // Bass drops silently for the bridge duration. Groove and sequencer
                // continue unchanged. The absence of the bass creates an unanchored,
                // floating quality. Confirmed by Roygbiv MIDI (bars 25-32).
                driftBridgeLabels[s] = "Bass exit"
                trackEvents[kTrackBass] = trackEvents[kTrackBass].filter { !inBridge($0) }

                } // end switch
            } // end for bridgeSec
        } // end if !bridgeSections.isEmpty
        return driftBridgeLabels
    }

    /// Kosmic Space's fill lines, read from the drum track itself. Its fills fall at section changes,
    /// thin-stretch ends, breaks and the bridge, which the structural fill candidates do not all
    /// cover, and its boxes drop out or fall to the kick alone, which read as fills that never
    /// played. Space fills use voices the boxes otherwise never play: snare, toms and claves, and
    /// for Hand Percussion the high bongo (60). Two or more of them make a fill (the claves accent is
    /// one), and the first gives its length. 1-beat fills are left out, as for every style.
    /// No fill plays claves now; they stay in the list for the accent.
    static func spaceFillLines(drums: [MIDIEvent], drumRules: Set<String>,
                               structure: SongStructure, totalBars: Int) -> [Int: [GenerationLogEntry]] {
        let hands = drumRules.contains("KOS-DRUM-012")
        guard hands || drumRules.contains("KOS-DRUM-001") || drumRules.contains("KOS-DRUM-009")
                || drumRules.contains("KOS-DRUM-010") || drumRules.contains("KOS-DRUM-005") else { return [:] }
        let toms = Set([GMDrum.hiTom, .hiMidTom, .lowMidTom, .highFloorTom, .lowFloorTom].map(\.rawValue))
        let voices: Set<UInt8> = hands ? [GMDrum.highBongo.rawValue]
                                       : toms.union([GMDrum.snare.rawValue, GMDrum.claves.rawValue])
        let bodyEnd = structure.outroSection?.startBar ?? totalBars
        var byBar: [Int: [MIDIEvent]] = [:]
        for ev in drums where voices.contains(ev.note) { byBar[ev.stepIndex / 16, default: []].append(ev) }
        var out: [Int: [GenerationLogEntry]] = [:]
        for (bar, hits) in byBar where hits.count >= 2 && bar < bodyEnd {
            guard let sec = structure.section(atBar: bar), sec.label != .intro && sec.label != .outro,
                  let first = hits.map({ $0.stepIndex % 16 }).min() else { continue }
            let beats = first >= 12 ? 1 : first >= 8 ? 2 : 3
            guard beats > 1 else { continue }
            let notes = Set(hits.map(\.note))
            // The kick and snare fill puts a kick on beat 4, which neither box plays
            let kickOnFour = drums.contains { $0.stepIndex == bar * 16 + 12 && $0.note == GMDrum.kick.rawValue }
            let name = hands ? "conga roll"
                : !notes.isDisjoint(with: toms) ? "tom roll"
                : kickOnFour ? "kick and snare fill" : "snare roll"
            // Fired a beat ahead of the fill, as every style's fill lines are
            out[bar * 16 + (beats == 2 ? 4 : 0)] = [GenerationLogEntry(tag: "Drum fill", description: "\(beats) beat \(name)")]
        }
        return out
    }

    /// Kosmic's hidden Lead Synth layer: Lead 1 doubled on Polysynth at 60% velocity.
    /// Drift: raised to 75% so the Polysynth doubler adds warmth and body to the sparser lead.
    static func kosmicLeadSynth(_ lead1: [MIDIEvent], isKosmicDrift: Bool) -> [MIDIEvent] {
        let scale = isKosmicDrift ? 75 : 60
        return lead1.map { ev in
            MIDIEvent(stepIndex: ev.stepIndex, note: ev.note,
                      velocity: UInt8(max(1, Int(ev.velocity) * scale / 100)),
                      durationSteps: ev.durationSteps)
        }
    }

    /// A Chill lead with bar 0 removed when the song has no intro — see generateChill.
    /// A Chill lead as it will sound: out of bar 0 when there is no intro, pulled onto the groove
    /// (read from `band`'s Drums and Bass), through the harmonic filter (clash guard, the lift
    /// above `band`'s Pads unless `lift` is off, the velocity arc) and folded into `bounds`.
    /// Generation runs it on each lead as soon as it is written, so Lead 2 and Rhythm hear Lead 1
    /// as it will sound; regen runs it on a regenerated lead. `moved` of `count` notes were
    /// moved by the groove fixup. Draws nothing.
    private static func finishedChillLead(_ lead: [MIDIEvent], track: Int, lift: Bool, bounds: RegisterBounds,
                                          band: [[MIDIEvent]], frame: GlobalMusicalFrame,
                                          structure: SongStructure) -> (events: [MIDIEvent], moved: Int, count: Int) {
        let before = chillLeadSkippingBarZero(lead, structure: structure)
        let grooveBars = grooveBarSet(structure)
        let pulse = grooveStepSupport(drums: band[kTrackDrums], bass: band[kTrackBass], bars: grooveBars)
        let grooved = grooveFixup(before, support: pulse, bars: grooveBars)
        let filtered = HarmonicFilter.filterLead(grooved, track: track, pads: band[kTrackPads],
                                                 frame: frame, structure: structure,
                                                 bounds: bounds, lift: lift)
        return (foldedIntoRegister(filtered, bounds), adjustedNoteCount(before: before, after: grooved), before.count)
    }

    /// A Chill lead sits out bar 0 when there is no intro: a lead entering on the very first
    /// downbeat lands with no runway (Zack, 2026-10-13). Applied to the finished lead rather than
    /// in the lead generators, because three paths write these notes (Soho's own rules, the base
    /// rules Soho reuses, Lead 2's call-and-response). Chill only: Ambient drifting in with no
    /// runway is what that style is.
    static func chillLeadSkippingBarZero(_ events: [MIDIEvent], structure: SongStructure) -> [MIDIEvent] {
        let hasIntroBars = structure.sections.contains { $0.label == .intro && $0.lengthBars > 0 }
        return hasIntroBars ? events : events.filter { $0.stepIndex >= 16 }
    }

    /// A Chill lead instrument's register as the harmonic filter and the fold take it.
    static func chillLeadRegister(_ instrument: ChillLeadInstrument) -> RegisterBounds {
        let r = ChillLeadGenerator.register(for: instrument)
        return RegisterBounds(low: r.low, high: r.high)
    }

    /// `events` with any note outside `bounds` folded back in by octaves.
    static func foldedIntoRegister(_ events: [MIDIEvent], _ bounds: RegisterBounds) -> [MIDIEvent] {
        events.map { e in
            let folded = bounds.fold(Int(e.note))
            guard folded != Int(e.note) else { return e }
            return MIDIEvent(stepIndex: e.stepIndex, note: UInt8(folded),
                             velocity: e.velocity, durationSteps: e.durationSteps)
        }
    }

    /// "Lead 1 return to form" on each bar where a Chill lead comes back to its original form —
    /// `010`'s hook or Avalon's opening hook exactly, or a base Chill seed — replacing any from
    /// before a regenerate. Skipped where the lead no longer sounds in that bar (a later pass
    /// removed the notes) or where the bar already says "Lead 1 steps back".
    static func markReturnsToForm(_ notes: inout [Int: [GenerationLogEntry]], returns: Set<Int>,
                                  lead1: [MIDIEvent]) {
        for key in notes.keys {
            notes[key]?.removeAll { $0.tag == "Lead 1" && $0.description == "return to form" }
            if notes[key]?.isEmpty == true { notes.removeValue(forKey: key) }
        }
        let sounding = Set(lead1.map { $0.stepIndex / 16 })
        for bar in returns.sorted() where sounding.contains(bar) {
            let key = bar * 16
            if notes[key]?.contains(where: { $0.tag == "Lead 1" && $0.description == "steps back" }) == true { continue }
            notes[key, default: []].append(GenerationLogEntry(tag: "Lead 1", description: "return to form"))
        }
    }

    /// Route a ruleID to the correct description function by trackIndex.
    /// Maps an Ambient audio texture filename to its rule ID.
    /// Single source of truth — used during both initial generation and regenerateTrack().
    private static func ambientAudioTextureRuleID(for filename: String) -> String {
        switch filename {
        case "light_rain.m4a":       return "AMB-TEXT-003"
        case "rain-and-thunder.m4a": return "AMB-TEXT-005"
        case "ocean_waves.m4a":      return "AMB-TEXT-006"
        case "zen-bells.m4a":        return "AMB-TEXT-007"
        case "wind-stoorm.m4a":      return "AMB-TEXT-008"
        case "desert-winds.m4a":     return "AMB-TEXT-009"
        case "long_lake_loons.m4a":  return "AMB-TEXT-010"
        default:                     return "AMB-TEXT-003"
        }
    }

    /// Builds the Chords log description: key + abbreviated mode + cleaned family label.
    /// Strips "Static " prefix and chord annotations (i ♭VII, sus4 etc.) from family labels.
    private static func chordsDescription(key: String, mode: Mode, familyLabel: String, keepNumerals: Bool = false) -> String {
        let modeStr: String
        switch mode {
        case .MajorPentatonic: modeStr = "Maj Pentatonic"
        case .MinorPentatonic: modeStr = "Min Pentatonic"
        default:               modeStr = mode.rawValue
        }
        var label = familyLabel.hasPrefix("Static ") ? String(familyLabel.dropFirst(7)) : familyLabel
        // Kosmic Space keeps the Roman numerals on every family (Zack, 2026-11-06).
        for token in keepNumerals ? [] : [" i ", " ♭", " sus4", " bVI", " bVII", " bII", " bIII", " bV"] {
            if let r = label.range(of: token) { label = String(label[..<r.lowerBound]); break }
        }
        // Name the mode once: drop it from the family label when the key and mode already show it.
        label = label.split(separator: " ").filter { $0 != Substring(mode.rawValue) }.joined(separator: " ")
        return "\(key) \(modeStr) \(label.trimmingCharacters(in: .whitespaces))"
    }

    /// Test hook for RetiredRuleReloadTests — the description map is private, and the tests
    /// need it to tell which rule a generated song actually used.
    static func ruleDescriptionForTest(_ ruleID: String, trackIndex: Int = kTrackBass) -> String {
        ruleDescription(ruleID, trackIndex: trackIndex)
    }

    private static func ruleDescription(_ ruleID: String, trackIndex: Int) -> String {
        if ruleID.hasPrefix("AMB-") { return ambientRuleDescription(ruleID) }
        if ruleID.hasPrefix("KOS-RTHM-") { return kosmicRthmRuleDescription(ruleID) }
        if ruleID.hasPrefix("KOS-LD1-") || ruleID.hasPrefix("KOS-LD2-") {
            return kosmicLeadRuleDescription(ruleID)
        }
        if ruleID.hasPrefix("KOS-DRUM-") { return kosmicDrumRuleDescription(ruleID) }
        if ruleID.hasPrefix("KOS-BASS-") { return kosmicBassRuleDescription(ruleID) }
        if ruleID.hasPrefix("KOS-PADS-") { return kosmicPadRuleDescription(ruleID) }
        if ruleID.hasPrefix("KOS-TEXT-") { return kosmicTexRuleDescription(ruleID) }
        if ruleID.hasPrefix("CHL-") { return chillRuleDescription(ruleID) }
        switch trackIndex {
        case kTrackDrums:   return drumRuleDescription(ruleID)
        case kTrackBass:    return bassRuleDescription(ruleID)
        case kTrackPads:    return padRuleDescription(ruleID)
        case kTrackLead1:   return lead1RuleDescription(ruleID)
        case kTrackLead2:   return lead2RuleDescription(ruleID)
        case kTrackRhythm:   return rhythmRuleDescription(ruleID)
        case kTrackTexture:  return textureRuleDescription(ruleID)
        default:             return ruleID
        }
    }

    // MARK: - Generation log builder

    /// The bars a sync leaves and returns. Computed separately from the dropout itself
    /// because the drum pass runs earlier and needs the same bars to place its seam fills.
    ///
    /// Drawn on its own stream so the schedule does not shift any other decision in the song.
    static func syncDropoutWindows(sync: MotorikSync, totalBars: Int, seed: UInt64) -> [Range<Int>] {
        guard sync.isActive else { return [] }
        var rng = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 66))

        // Never drop in the first 16 bars — the song has to establish itself before absence
        // means anything — nor in the last 8, where it would read as an early fade.
        let earliest = 16
        let latest   = totalBars - 8
        guard latest > earliest else { return [] }

        func snap8(_ bar: Int) -> Int { (bar / 8) * 8 }

        var windows: [Range<Int>] = []
        for fraction in [0.25, 0.65] {                     // the measured positions
            let length = 4 + rng.nextInt(upperBound: 11)   // 4...14 bars
            let start  = max(snap8(Int(Double(totalBars) * fraction)), earliest)
            guard start + length <= latest else { continue }
            // Keep the windows apart so they read as two events rather than one long gap.
            if let previous = windows.last, start < previous.upperBound + 8 { continue }
            windows.append(start..<(start + length))
        }
        return windows
    }

    /// The Kosmic hook rule Lead 1 plays now, from the log: KOS-LD2-003 pairs its cell with it.
    /// Only the hook IDs are read.
    private static func currentKosmicHookRules(_ log: [GenerationLogEntry]) -> Set<String> {
        currentLead1Rules(log, where: HookLeadEngine.isKosmicHookRule)
    }

    /// The Motorik Lead 1 rules now playing: the song's own, or those of the latest Lead 1 regen.
    private static func currentMotorikLead1Rules(_ log: [GenerationLogEntry]) -> Set<String> {
        currentLead1Rules(log) { $0.hasPrefix("MOT-LD1-") }
    }

    /// The Lead 1 rule IDs in the log that `isWanted` accepts, as of now.
    private static func currentLead1Rules(_ log: [GenerationLogEntry],
                                          where isWanted: (String) -> Bool) -> Set<String> {
        currentRules(log, track: kTrackLead1, where: isWanted)
    }

    /// The rule IDs in the log that `isWanted` accepts for `track`, as of now: a regen entry for that
    /// track clears those logged before it. `isWanted` must accept only that track's IDs.
    static func currentRules(_ log: [GenerationLogEntry], track: Int,
                                     where isWanted: (String) -> Bool) -> Set<String> {
        var rules: Set<String> = []
        for entry in log {
            if entry.tag == "⚡ REGEN" {
                if entry.description == kTrackNames[track] { rules = [] }
            } else if isWanted(entry.tag) {
                rules.insert(entry.tag)
            }
        }
        return rules
    }

    /// Arcade Lead 1 dense arp rules: with one of them, Bass and Lead 2 lean to sparse, pulse roles.
    static let arcadeDenseArpRules: Set<String> = ["MOT-LD1-015", "MOT-LD1-017", "MOT-LD1-018", "MOT-LD1-019"]

    /// Kraftwerk sync Lead 2 (step 8b): the partner of a synced Rhythm, derived from Rhythm's
    /// actual events. Generation draws on stream 67; a Lead 2 regen on its own seed, and a Rhythm
    /// regen re-derives it on Lead 2's seed so the double follows the new sequencer.
    static func kraftwerkLead2(rhythm rhythmEvents: [MIDIEvent], rhythmIsOctaveUnison: Bool,
                               totalBars: Int, rng: inout SeededRNG)
        -> (events: [MIDIEvent], ruleID: String, isPartner: Bool) {
        guard rng.nextDouble() < 0.65 else { return ([], "MOT-LD2-000", false) }

        // Doubling is SECTIONAL, not all-or-nothing. Applied to the whole song it was
        // either wholly absent or a rigid copy of Rhythm from end to end, and across
        // songs that one gesture was all you heard. Alternating 8-16 bar stretches turns
        // it from "a doubled line" into "a line that gets doubled at certain moments",
        // which is what the records actually do.
        var doublingBars = Set<Int>()
        var bar = 4 + rng.nextInt(upperBound: 9)      // enter after the opening
        var on = true
        while bar < totalBars {
            let run = 8 + rng.nextInt(upperBound: 9)  // 8...16 bars
            if on { for b in bar..<min(bar + run, totalBars) { doublingBars.insert(b) } }
            bar += run
            on.toggle()
        }

        // Well under Rhythm's 80. The double is a shadow of the sequencer, not a second
        // voice competing with it — at 72 it blurred the line it doubles, and 54 was
        // still too present once the two parts were heard together.
        let doubleVelocity: UInt8 = 44

        if rhythmIsOctaveUnison {
            // MOT-LD2-012 Octave Unison — generates no rhythm of its own. Strict unison,
            // no thirds and no offset: the machine quality comes from the exact lock.
            let shift = rng.nextDouble() < 0.70 ? 12 : 24
            let events = rhythmEvents
                .filter { doublingBars.contains($0.stepIndex / 16) }
                .map {
                    MIDIEvent(stepIndex: $0.stepIndex,
                              note: UInt8(min(127, Int($0.note) + shift)),
                              velocity: doubleVelocity, durationSteps: $0.durationSteps)
                }
            return (events, "MOT-LD2-012", true)
        }
        // MOT-LD2-011 Counter Sequencer — the same cell displaced. The offset is
        // drawn per song rather than fixed at 2: a half-beat, a beat and a beat and
        // a half are three distinctly different feels from the one rule.
        let offset = [2, 4, 6][rng.nextInt(upperBound: 3)]
        let lastStep = totalBars * 16
        let events: [MIDIEvent] = rhythmEvents.compactMap {
            guard doublingBars.contains($0.stepIndex / 16) else { return nil }
            let shifted = $0.stepIndex + offset
            guard shifted < lastStep else { return nil }
            return MIDIEvent(stepIndex: shifted, note: $0.note,
                             velocity: doubleVelocity, durationSteps: $0.durationSteps)
        }
        return (events, "MOT-LD2-011", true)
    }

    /// Base Motorik breakdown windows, borrowed from the Europe dropout. Half of base songs take
    /// one; each is placed near a quarter and two thirds of the way through, snapped to 8 bars,
    /// 4 to 8 bars long, never in the first 16 bars or the last 8, and never over Lead 1's solo.
    /// Drawn on its own stream so no other decision in the song shifts.
    /// A song's base Motorik breakdown windows, drawn without the solo: the same draws, so a superset
    /// of the windows generation cut (a skipped window is only ever one over the solo). Empty for any
    /// other style or substyle. Used by Evolve, which plays no breakdowns.
    static func motorikBreakdownWindows(_ song: SongState) -> [Range<Int>] {
        guard song.style == .motorik, !song.motorikNoirVariation, !song.motorikArcadeVariation,
              !song.motorikSync.isActive else { return [] }
        return breakdownWindows(totalBars: song.frame.totalBars, seed: song.globalSeed, avoiding: nil)
    }

    static func breakdownWindows(totalBars: Int, seed: UInt64, avoiding solo: Range<Int>?) -> [Range<Int>] {
        var rng = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 76))
        guard rng.nextDouble() < 0.5 else { return [] }
        var windows: [Range<Int>] = []
        for fraction in [0.25, 0.65] {
            let length = 4 + rng.nextInt(upperBound: 5)                     // 4...8 bars
            let start  = max((Int(Double(totalBars) * fraction) / 8) * 8, 16)
            let window = start..<(start + length)
            guard window.upperBound <= totalBars - 8, !(solo?.overlaps(window) ?? false) else { continue }
            if let previous = windows.last, start < previous.upperBound + 8 { continue }
            windows.append(window)
        }
        return windows
    }

    /// Sync section dropout — the most distinctive measured feature in the corpus, and it
    /// spans tracks, so it belongs to the sync rather than to any single rule.
    ///
    /// In *The Robots* the percussion voices leave at the SAME bars — around a quarter and two
    /// thirds of the way through — and come back together. That is a coordinated arrangement
    /// event, not independent per-track rests, which is why this silences the whole sync at
    /// once. Tracks OUTSIDE the sync keep playing, and that is what makes the drop read as a
    /// section change rather than as the song stopping.
    ///
    /// Runs after the drum variation engine so a fill cannot be re-added inside a silent window.

    /// Caps how many consecutive identical bars a sync track may play.
    ///
    /// The measured Kraftwerk behaviour is a figure repeated with no variation at all, and the
    /// rules implement that faithfully — which over a 128-bar song produced stretches of 30 to
    /// 50 identical bars. That is true to the source and tiring to listen to, so past twelve
    /// bars the pattern takes a slight change: one note displaced by an octave, or one note
    /// dropped. The cell is not rewritten and the groove does not move — it is the smallest
    /// perturbation that resets the ear.
    ///
    /// Empty bars reset the count rather than extending it: silence already breaks the
    /// repetition, so a dropout window does not need help from this.
    private static func limitIdenticalBars(
        _ events: [MIDIEvent],
        trackIndex: Int,
        totalBars: Int,
        seed: UInt64,
        maxIdenticalBars: Int = 12
    ) -> [MIDIEvent] {
        guard !events.isEmpty else { return events }

        var byBar: [Int: [MIDIEvent]] = [:]
        for ev in events { byBar[ev.stepIndex / 16, default: []].append(ev) }

        func signature(_ bar: Int) -> String {
            (byBar[bar] ?? [])
                .sorted { ($0.stepIndex, $0.note) < ($1.stepIndex, $1.note) }
                .map { "\($0.stepIndex % 16):\($0.note):\($0.velocity):\($0.durationSteps)" }
                .joined(separator: ",")
        }

        var rng = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 68 + trackIndex))
        let bounds = kRegisterBounds[trackIndex]
        var run = 0
        var previous = ""

        for bar in 0..<totalBars {
            let current = signature(bar)
            if current.isEmpty { run = 0; previous = ""; continue }
            if current == previous { run += 1 } else { run = 1; previous = current; continue }
            guard run > maxIdenticalBars, var barEvents = byBar[bar], !barEvents.isEmpty else { continue }

            let idx = rng.nextInt(upperBound: barEvents.count)
            // A drum "note" selects the instrument, so an octave shift would swap a hi-hat for
            // something else entirely. Percussion varies by dropping a hit instead.
            let octaveShiftAllowed = trackIndex != kTrackDrums
            if octaveShiftAllowed, rng.nextDouble() < 0.6, let bounds {
                let ev = barEvents[idx]
                let up = Int(ev.note) + 12, down = Int(ev.note) - 12
                let shifted = up <= bounds.high ? up : (down >= bounds.low ? down : Int(ev.note))
                barEvents[idx] = MIDIEvent(stepIndex: ev.stepIndex, note: UInt8(shifted),
                                           velocity: ev.velocity, durationSteps: ev.durationSteps)
            } else if barEvents.count > 1 {
                barEvents.remove(at: idx)
            } else {
                continue                      // a single-note bar: leave it rather than silence it
            }
            byBar[bar] = barEvents
            previous = signature(bar)
            run = 1
        }

        return byBar.keys.sorted()
            .flatMap { byBar[$0] ?? [] }
            .sorted { ($0.stepIndex, $0.note, $0.velocity, $0.durationSteps)
                    < ($1.stepIndex, $1.note, $1.velocity, $1.durationSteps) }
    }

    private static func applySyncDropout(
        trackEvents: [[MIDIEvent]],
        sync: MotorikSync,
        lead2Partners: Bool,
        windows: [Range<Int>]
    ) -> [[MIDIEvent]] {
        guard sync.isActive, !windows.isEmpty else { return trackEvents }

        // Texture always plays THROUGH the drop, alongside Pads and Drums. With it silenced too,
        // a five-track group leaves only two parts in the window and the drop reads as empty
        // rather than as a change. Texture does not become relentless as a result: both its
        // rules are sparse by construction — MOT-TEXT-009 leaves gaps of 14-30 steps with one
        // in six stretching to two-to-four bars, and MOT-TEXT-010 fires two or three notes and
        // then nothing for hundreds of steps — so it drops out plenty on its own, elsewhere.
        var tracks = sync.tracks.filter { $0 != kTrackTexture }
        if lead2Partners { tracks.append(kTrackLead2) }

        let silentSteps = windows.map { ($0.lowerBound * 16)..<($0.upperBound * 16) }
        var out = trackEvents
        for track in tracks where track < out.count {
            out[track] = out[track].filter { ev in
                !silentSteps.contains { $0.contains(ev.stepIndex) }
            }
        }
        return out
    }

    private static func buildLog(
        title: String,
        frame: GlobalMusicalFrame,
        structure: SongStructure,
        form: SongForm,
        drumRules: Set<String>,
        bassRules: Set<String>,
        padRules: Set<String>,
        lead1Rules: Set<String>,
        lead2Rules: Set<String>,
        rhythmRules: Set<String>,
        texRules: Set<String>,
        isNoir: Bool = false,
        isArcade: Bool = false,
        sync: MotorikSync = .none,
        syncLead2Partners: Bool = false,
        breakdown: Bool = false,
        lock: Bool = false
    ) -> [GenerationLogEntry] {
        var log: [GenerationLogEntry] = []

        // Song title
        log.append(GenerationLogEntry(tag: "SONG", description: title, isTitle: true))

        // Style / sub-style tag — always present for consistency with all other styles
        let substyleLabel = isNoir ? "Motorik Noir"
                          : isArcade ? "Motorik Arcade"
                          : sync.isActive ? "Motorik Europe" : lock ? "Motorik Lock" : "Motorik"
        log.append(GenerationLogEntry(tag: "Style", description: "\(substyleLabel) – \(frame.tempo) bpm"))

        // Logged as "Sync" rather than "Cluster": Cluster is a krautrock band and the name of
        // several existing texture rules, so the word is already taken. Lists the tracks that
        // ACTUALLY synchronised, not the group's internal name — Texture joins every one and
        // Lead 2 only when it partners with Rhythm, so membership is per-song. Nothing is
        // emitted when none fires: the absence is the signal.
        if sync.isActive {
            var names = sync.logTrackNames
            if syncLead2Partners { names.append("Ld 2") }
            // The tag carries the count — "Sync 4" — so the size of the group is visible
            // without counting the names.
            log.append(GenerationLogEntry(tag: "Sync \(names.count)",
                                          description: names.joined(separator: ", ")))
        }

        // Structure form rule
        log.append(GenerationLogEntry(tag: "Form", description: formLabel(form) + (breakdown ? " + breakdown" : "")))

        // Chord progression — key/mode + progression family
        let progLabel = progressionFamilyLabel(frame.progressionFamily)
        log.append(GenerationLogEntry(tag: "Chords", description: chordsDescription(key: frame.key, mode: frame.mode, familyLabel: progLabel)))

        // Drums
        for ruleID in drumRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: drumRuleDescription(ruleID)))
        }
        if drumRules.isEmpty {
            log.append(GenerationLogEntry(tag: "MOT-DRUM-001", description: drumRuleDescription("MOT-DRUM-001")))
        }

        // Bass
        for ruleID in bassRules.sorted() {
            let baseTag = (ruleID == "BASS-EVOL" || ruleID == "BASS-DEVOL") ? "BASS" : ruleID
            log.append(GenerationLogEntry(tag: baseTag, description: bassRuleDescription(ruleID)))
        }
        if bassRules.isEmpty {
            log.append(GenerationLogEntry(tag: "MOT-BASS-001", description: bassRuleDescription("MOT-BASS-001")))
        }

        // Pads — may be multiple rules; MOT-PADS-000 means track was suppressed
        let sortedPadRules = padRules.sorted()
        if padRules.contains("MOT-PADS-000") {
            log.append(GenerationLogEntry(tag: "MOT-PADS-000", description: "No pads"))
        } else {
            for ruleID in sortedPadRules {
                log.append(GenerationLogEntry(tag: ruleID, description: padRuleDescription(ruleID)))
            }
            if sortedPadRules.isEmpty {
                log.append(GenerationLogEntry(tag: "MOT-PADS-001",
                    description: padRuleDescription("MOT-PADS-001")))
            }
        }

        // Lead 1
        for ruleID in lead1Rules.sorted() {
            let tag = ambientPianoLogTag(ruleID)
            log.append(GenerationLogEntry(tag: tag, description: lead1RuleDescription(ruleID)))
        }
        if lead1Rules.isEmpty {
            log.append(GenerationLogEntry(tag: "MOT-LD1-000", description: "No lead 1"))
        }

        // Lead 2 — MOT-LD2-000 means track was suppressed for Noir
        if lead2Rules.contains("MOT-LD2-000") {
            log.append(GenerationLogEntry(tag: "MOT-LD2-000", description: "No lead 2"))
        } else {
            for ruleID in lead2Rules.sorted() {
                if ruleID.hasPrefix("CHL-LD2-HARM-") || ruleID.hasPrefix("CHL-LD2-UNIS-") {
                    let barStr = ruleID.components(separatedBy: "-B").last ?? "?"
                    log.append(GenerationLogEntry(tag: "Bar \(barStr)", description: lead2RuleDescription(ruleID)))
                } else {
                    log.append(GenerationLogEntry(tag: ruleID, description: lead2RuleDescription(ruleID)))
                }
            }
            if lead2Rules.isEmpty {
                log.append(GenerationLogEntry(tag: "MOT-LD2-000", description: "No lead 2"))
            }
        }

        // Rhythm — may be multiple rules
        let sortedRhythmRules = rhythmRules.sorted()
        for ruleID in sortedRhythmRules {
            log.append(GenerationLogEntry(tag: ruleID, description: rhythmRuleDescription(ruleID)))
        }
        if sortedRhythmRules.isEmpty {
            log.append(GenerationLogEntry(tag: "MOT-RTHM-001",
                description: "ostinato root-fifth"))
        }

        // Texture — MOT-TEX-000 means track was suppressed for Noir
        if texRules.contains("MOT-TEX-000") {
            log.append(GenerationLogEntry(tag: "MOT-TEX-000", description: "No texture"))
        } else {
            for ruleID in texRules.sorted() {
                log.append(GenerationLogEntry(tag: ruleID, description: textureRuleDescription(ruleID)))
            }
            if texRules.isEmpty {
                log.append(GenerationLogEntry(tag: "MOT-TEXT-001", description: "Cluster sparse"))
            }
        }

        return log
    }

    // MARK: - Log helpers

    private static func structureRuleID(form: SongForm, structure: SongStructure) -> String {
        let hasReprise = structure.bodySections.filter { $0.label == .A }.count >= 2
        switch form {
        case .singleA:    return "STR-001"
        case .subtleAB:   return "STR-002"
        case .moderateAB: return hasReprise ? "STR-004" : "STR-003"
        }
    }

    private static func buildFormDescription(form: SongForm, structure: SongStructure) -> String {
        var parts: [String] = [formLabel(form)]
        if let intro = structure.introSection {
            parts.append("intro: \(intro.lengthBars) bars")
        }
        for section in structure.bodySections {
            parts.append("\(section.label.rawValue) section: \(section.lengthBars) bars")
        }
        if let outro = structure.outroSection {
            parts.append("outro: \(outro.lengthBars) bars")
        }
        return parts.joined(separator: ", ")
    }

    private static func formLabel(_ form: SongForm) -> String {
        switch form {
        case .singleA:    return "Steady A section"
        case .subtleAB:   return "Subtle A/B"
        case .moderateAB: return "Moderate A/B"
        }
    }

    private static func introStyleLabel(_ style: IntroStyle) -> String {
        switch style {
        case .alreadyPlaying:   return "fade in"
        case .progressiveEntry: return "lock in"
        case .coldStart(_): return "cold start"
        }
    }

    /// Removes note groups with fewer than `minNotes` events that are separated from their
    /// neighbours by more than `maxGapSteps` steps on both sides. Used to clean up Lead 1
    /// orphans produced when HarmonicFilter removes a main note and the echo survives alone.
    private static func removeIsolatedPhrases(
        _ events: [MIDIEvent], minNotes: Int, maxGapSteps: Int
    ) -> [MIDIEvent] {
        guard events.count >= minNotes else { return events }
        let sorted = events.sorted { $0.stepIndex < $1.stepIndex }
        var phrases: [[MIDIEvent]] = [[sorted[0]]]
        for i in 1..<sorted.count {
            if sorted[i].stepIndex - sorted[i - 1].stepIndex > maxGapSteps {
                phrases.append([sorted[i]])
            } else {
                phrases[phrases.count - 1].append(sorted[i])
            }
        }
        return phrases.filter { $0.count >= minNotes }.flatMap { $0 }
    }

    private static func outroStyleLabel(_ style: OutroStyle) -> String {
        switch style {
        case .fade:     return "fade"
        case .dissolve: return "dissolve"
        case .coldStop: return "cold stop"
        }
    }

    /// Converts key + degree + chord type to a proper chord name (e.g. "Em", "Gmaj7", "Asus2").
    static func chordName(key: String, degree: String, type: ChordType) -> String {
        let pc = (keySemitone(key) + degreeSemitone(degree)) % 12
        let flatKeys: Set<String> = ["F", "Bb", "Eb", "Ab", "Db", "Gb"]
        let names = flatKeys.contains(key)
            ? ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
            : ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let root = names[pc]
        return root + chordTypeSuffix(type)
    }

    private static func chordTypeSuffix(_ t: ChordType) -> String {
        switch t {
        case .major:   return ""
        case .minor:   return "m"
        case .sus2:    return "sus2"
        case .sus4:    return "sus4"
        case .dom7:    return "7"
        case .min7:    return "m7"
        case .add9:    return "add9"
        case .quartal: return "4th"
        case .power:   return "5"
        case .maj7:    return "maj7"
        case .maj9:    return "maj9"
        case .min9:    return "m9"
        case .maj6:    return "6"
        case .min6:    return "m6"
        case .dom9:    return "9"
        case .min7b5:  return "m7b5"
        }
    }

    private static func progressionFamilyLabel(_ family: ProgressionFamily) -> String {
        switch family {
        case .static_tonic:             return "Static tonic I"
        case .two_chord_I_bVII:         return "Two chord I ♭VII"
        case .minor_loop_i_VII:         return "Minor loop i VII"
        case .minor_loop_i_VI:          return "Minor loop i VI"
        case .modal_cadence_bVI_bVII_I: return "Modal rock ♭VI ♭VII I"
        }
    }

    private static func drumRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "MOT-DRUM-001": return "Motorik Apache beat"
        case "MOT-DRUM-002": return "Open Pocket beat"
        case "MOT-DRUM-003": return "Dinger groove"
        case "MOT-DRUM-004": return "Mostly Motorik"
        case "MOT-DRUM-005": return "Albatross Grid"
        case "MOT-DRUM-006": return "Post-Punk March"
        case "MOT-DRUM-007": return "Inverted Beat"
        case "MOT-DRUM-008": return "Tribal"
        case "MOT-DRUM-000": return "No Drums"
        case "MOT-DRUM-009": return "Four on the Floor"
        case "MOT-DRUM-010": return "Machine Step"
        case "MOT-DRUM-011": return "Light Four"
        case "MOT-DRUM-012": return "Sparse Fills"
        case "MOT-DRUM-013": return "Kling Klang"
        case "MOT-DRUM-014": return "Sparse Accents"
        default:             return ruleID
        }
    }

    private static func bassRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "MOT-BASS-001": return "Root Anchor"
        case "MOT-BASS-002": return "Motorik Drive"
        case "MOT-BASS-003": return "Crawling Walk"
        case "MOT-BASS-004": return "Neu! Hallogallo lock"
        case "MOT-BASS-005": return "McCartney drive"
        case "MOT-BASS-006": return "LA Woman Sustain"
        case "MOT-BASS-007": return "Hook Ascent"
        case "MOT-BASS-008": return "Moroder Pulse"
        case "MOT-BASS-009": return "Vitamin Hook"
        case "MOT-BASS-010": return "Quo Arc"
        case "MOT-BASS-011": return "Quo Drive"
        case "MOT-BASS-012": return "Moroder Chase"
        case "MOT-BASS-013": return "Kraftwerk robotic bass"
        case "MOT-BASS-014": return "McCartney melodic drive"
        case "MOT-BASS-015": return "Kraftwerk driving bass"
        case "MOT-BASS-016": return "Wobble Pulse"
        case "MOT-BASS-017": return "Annalisa Riff"
        case "MOT-BASS-018": return "Wobble Theme"
        case "MOT-BASS-019": return "Religion Groove"
        case "MOT-BASS-020": return "Shadowplay Pulse"
        case "MOT-BASS-021": return "Modal Bass Walk"
        case "MOT-BASS-022": return "Chrome Walk"
        case "MOT-BASS-023": return "Acid Sweep"
        case "MOT-BASS-024": return "Arcade Drive"
        case "MOT-BASS-025": return "Electro Pump"
        case "MOT-BASS-026": return "Locked Micro-Cell"
        case "MOT-BASS-027": return "Restricted Run"
        case "BASS-EVOL":    return "Evolving pattern"
        case "BASS-DEVOL":   return "Devolving pattern"
        // Kosmic bass rules (shared lookup for regen log)
        case "KOS-BASS-001": return "Berlin School drone"
        case "KOS-BASS-002": return "Root-Fifth Slow Walk"
        case "KOS-BASS-003": return "TD pulse"
        case "KOS-BASS-004": return "Moroder Drift"
        case "KOS-BASS-000": return "No bass"
        case "KOS-BASS-006": return "Additive dual bass"
        case "KOS-BASS-007": return "Berlin school tremolo"
        case "KOS-BASS-008": return "Hallogallo Lock"
        case "KOS-BASS-009": return "Crawling Walk"
        case "KOS-BASS-010": return "Stochastic Moroder pulse"
        case "KOS-BASS-011": return "Kraftwerk driving bass"
        case "KOS-BASS-012": return "McCartney melodic drive"
        case "KOS-BASS-013": return "Loscil sub-bass pulse"
        default:             return ruleID
        }
    }

    private static func lead1RuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "MOT-LD1-004": return "Stepwise sequence"
        case "MOT-LD1-005": return "Call and answer"
        case "MOT-LD1-007": return "Vanishing solo"
        case "MOT-LD1-008": return "Visiting solo"
        case "MOT-LD1-009": return "Cold descent"
        case "MOT-LD1-010": return "Pendulum arc"
        case "MOT-LD1-011": return "No Birds turn"
        case "MOT-LD1-012": return "Tear Us Apart hook"
        case "MOT-LD1-013": return "Transmission figure"
        case "MOT-LD1-014": return "Albatross guitar"
        case "MOT-LD1-015": return "Arcade Riff"
        case "MOT-LD1-016": return "Machine Answer"
        case "MOT-LD1-017": return "Pentatonic Blitz"
        case "MOT-LD1-018": return "Octave Bounce"
        case "MOT-LD1-019": return "Triad Climb"
        case "MOT-LD1-020": return "Synth Hook"
        case "MOT-LD1-021": return "Short Statement"
        case "MOT-LD1-022": return "Long Run"
        // Retired 2026-11-14, out of every pool; forced only, to A/B against their replacements.
        case "MOT-LD1-027": return "Melodic Spiral"
        case "MOT-LD1-028": return "Chromatic Descent"
        case "MOT-LD1-029": return "Slow arc"
        case "MOT-LD1-030": return "Rising phrase"
        case "MOT-LD1-001": return "Hallogallo hook"
        case "MOT-LD1-002": return "Radioactive riff"
        case "MOT-LD1-006": return "Model riff"
        case "MOT-LD1-003": return "Tour de France riff"
        case "MOT-LD1-031": return "Pocket Calculator riff"
        default:            return ruleID
        }
    }

    private static func lead2RuleDescription(_ ruleID: String) -> String {
        if ruleID.hasPrefix("CHL-LD2-HARM-") { return "Lead 2 harmony" }
        if ruleID.hasPrefix("CHL-LD2-UNIS-") { return "Lead 2 unison" }
        switch ruleID {
        case "MOT-LD2-000": return "No lead 2"
        case "MOT-LD2-007": return "Arcade Arp"
        case "MOT-LD2-008": return "Gate Arp"
        case "MOT-LD2-009": return "Bounce Arp"
        case "MOT-LD2-010": return "Blip"
        case "MOT-LD2-011": return "Counter Sequencer"
        case "MOT-LD2-012": return "Octave Unison"
        case "MOT-LD2-001": return "Echo answer"
        case "MOT-LD2-003": return "Hook fragment"
        case "MOT-LD2-004": return "Answer cell"
        case "MOT-LD2-006": return "Statement harmony"
        case "MOT-LD2-002": return "Low bed"
        // Ambient Lead 2 rules
        case "AMB-LEAD-005": return "Tonal cell"
        case "AMB-LEAD-006": return "Descending phrase"
        default:            return ruleID
        }
    }

    private static func padRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "MOT-PADS-000": return "No pads"
        case "MOT-PADS-001": return "Harmonia sustained notes"
        case "MOT-PADS-008": return "Transmission Block"
        case "MOT-PADS-002": return "Power Drone"
        case "MOT-PADS-003": return "Pulsed"
        case "MOT-PADS-004": return "Stabs"
        case "MOT-PADS-005": return "Harmonia charleston"
        case "MOT-PADS-006": return "Half-bar Breathe"
        case "MOT-PADS-007": return "Backbeat Stabs"
        default:             return ruleID
        }
    }

    private static func rhythmRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "MOT-RTHM-001": return "8th-note Stride"
        case "MOT-RTHM-002": return "Quarter stride"
        case "MOT-RTHM-003": return "Syncopated Motorik"
        case "MOT-RTHM-004": return "2-bar Melodic Riff"
        case "MOT-RTHM-005": return "Chord Stab"
        case "MOT-RTHM-006": return "Harmonia arpeggio"
        case "MOT-RTHM-007": return "Chord Chug"
        case "MOT-RTHM-008": return "Sparse Stab"
        case "MOT-RTHM-009": return "Interleave"
        case "MOT-RTHM-010": return "Single-Note Pulse"
        case "MOT-RTHM-011": return "Three-One Stab"
        case "MOT-RTHM-012": return "Void Stab"
        case "MOT-RTHM-013": return "Levene Drop"
        case "MOT-RTHM-014": return "Two-Note Lock"
        case "MOT-RTHM-015": return "Paired Sequencer"
        default:             return ruleID
        }
    }

    private static func textureRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "MOT-TEX-000":  return "No texture"
        case "MOT-TEXT-001": return "Cluster sparse"
        case "MOT-TEXT-002": return "Transition swell"
        case "MOT-TEXT-003": return "Spatial sweep"
        case "MOT-TEXT-004": return "Shimmer hold"
        case "MOT-TEXT-005": return "Eno Cluster breath release"
        case "MOT-TEXT-006": return "High-tension touch"
        case "MOT-TEXT-007": return "Pedal drone"
        case "MOT-TEXT-008": return "Phase slip"
        case "MOT-TEXT-009": return "Wide Scatter"
        case "MOT-TEXT-010": return "Sparse Punctuation"
        // Kosmic texture rules
        case "KOS-TEXT-001": return "Orbital looping motif"
        case "KOS-TEXT-002": return "Distant Pulse"
        case "KOS-TEXT-003": return "Spatial Sweep"
        case "KOS-TEXT-004": return "Loscil Drip"
        default:             return ruleID
        }
    }

    // MARK: - Kosmic rule descriptions

    private static func kosmicDrumRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "KOS-DRUM-001": return "JMJ Mini Pops"
        case "KOS-DRUM-002": return "Basic Channel minimal dub"
        case "KOS-DRUM-000": return "No percussion"
        case "KOS-DRUM-004": return "Electric Buddha groove"
        case "KOS-DRUM-005": return "Electric Buddha Pulse"
        case "KOS-DRUM-006": return "Electric Buddha restrained"
        case "KOS-DRUM-007": return "Loping groove"
        case "KOS-DRUM-008": return "Half-time lope"
        case "KOS-DRUM-009": return "Oxygene Preset Box"
        case "KOS-DRUM-012": return "Oxygene 6 Hand Percussion"
        case "KOS-DRUM-010": return "Magnetic Gallop"
        default:                 return ruleID
        }
    }

    private static func kosmicBassRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "KOS-BASS-001":  return "Berlin School drone"
        case "KOS-BASS-002":  return "Root-Fifth Slow Walk"
        case "KOS-BASS-003":  return "Tangerine Dream pulse"
        case "KOS-BASS-004":  return "Moroder Drift"
        case "KOS-BASS-000":  return "No bass"
        case "KOS-BASS-006":  return "Additive dual bass"
        case "KOS-BASS-007":  return "Berlin school tremolo"
        case "KOS-BASS-008":  return "Hallogallo Lock"
        case "KOS-BASS-009":  return "Crawling Walk"
        case "KOS-BASS-010":  return "Stochastic Moroder pulse"
        case "KOS-BASS-011":  return "Kraftwerk driving bass"
        case "KOS-BASS-012":  return "McCartney melodic drive"
        case "KOS-BASS-013":  return "Loscil sub-bass pulse"
        case "KOS-BASS-014":  return "Root third fifth arpeggio"
        case "KOS-BASS-015":  return "Drift step-6 syncopation"
        case "KOS-BASS-016":  return "BoC loop — repeating cell"
        case "KOS-BASS-017":  return "Four-bar hold root sustain"
        case "KOS-BASS-018":  return "Oxygene Falling Walk"
        case "KOS-BASS-020":  return "Oxygene 8 Pump"
        case "KOS-BASS-019":  return "Magnetic Octave Pump"
        case "KOS-BASS-021":  return "Magnetic Triad Walk"
        case "BASS-EVOL":     return "Evolving pattern"
        case "BASS-DEVOL":    return "Devolving pattern"
        default:              return ruleID.hasPrefix("KOS-") ? ruleID : "Unknown bass rule"
        }
    }

    private static func kosmicPadRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "KOS-PADS-001":  return "Eno long drone"
        case "KOS-PADS-002":  return "Vangelis swell"
        case "KOS-PADS-003":  return "Steve Roach unsync layers"
        case "KOS-PADS-004":  return "Suspended sus4 minor"
        case "KOS-PADS-005":  return "Stacked fourths"
        case "KOS-PADS-006":  return "Electric Buddha shimmer"
        case "KOS-PADS-007":  return "Probabilistic gated chord pulse"
        case "KOS-PADS-008":  return "bIII colour chord layer"
        case "KOS-PADS-009":  return "Oxygene Anticipated Strings"
        case "KOS-PADS-010":  return "Oxygene 4 Staggered Bloom"
        default:              return ruleID
        }
    }

    private static func kosmicLeadRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "KOS-LD1-002": return "Eno floating tones"
        case "KOS-LD1-003": return "Pentatonic drift"
        case "KOS-LD1-004": return "Echo melody"
        case "KOS-LD1-006": return "JMJ evolving phrase"
        case "KOS-LD1-008": return "Caligari solo"
        case "KOS-LD1-009": return "Dark Sun solo"
        case "KOS-LD1-007": return "Blade Runner theme"
        case "KOS-LD1-001": return "Pulstar theme"
        case "KOS-LD1-005": return "Beach Scene sigh"
        case "KOS-LD1-010": return "Tycho rise and fall"
        case "KOS-LD1-011": return "Drift memory"
        case "KOS-LD1-012": return "Sigur Ros late entry float"
        case "KOS-LD1-013": return "Oxygene Falling"
        case "KOS-LD1-014": return "Oxygene See-Saw Riff"
        case "KOS-LD1-016": return "Oxygene 6 Rising Strings"
        case "KOS-LD1-015": return "Magnetic Turn Melody"
        case "KOS-LD1-018": return "Magnetic Call"
        case "KOS-LD1-019": return "Equinoxe Thirds Riff"
        case "KOS-LD1-017": return "Oxygene 8 Offbeat Climb"
        case "KOS-LD2-000":  return "No lead 2"
        case "KOS-LD2-001":  return "Magnetic Twin"
        case "KOS-LD2-002":  return "Slow echo answer"
        case "KOS-LD2-003":  return "Slow answer cell"
        case "KOS-LD2-004":  return "Gap reply melody"
        case "KOS-LD2-005":  return "Space echo reply"
        default:             return ruleID
        }
    }

    private static func kosmicRthmRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "KOS-RTHM-001": return "Stochastic TD sequencer"
        case "KOS-RTHM-002": return "Stochastic JMJ melodic hook"
        case "KOS-RTHM-003": return "JMJ oscillation"
        case "KOS-RTHM-004": return "Electric Buddha groove"
        case "KOS-RTHM-005": return "JMJ dual arpeggio"
        case "KOS-RTHM-006": return "Kraftwerk locked pulse"
        case "KOS-RTHM-007": return "TD pitch drift"
        case "KOS-RTHM-008": return "JMJ Oxygen 8-bar arc"
        case "KOS-RTHM-009": return "Craven Faults phase drift"
        case "KOS-RTHM-010": return "Craven Faults modular grit"
        case "KOS-RTHM-011": return "Chord tremolo"
        case "KOS-RTHM-012": return "Slow chord pulse"
        case "KOS-RTHM-013": return "Four-bar chord hold"
        case "KOS-RTHM-014": return "Chromatic tremolo"
        case "KOS-RTHM-015": return "Downbeat chord"
        case "KOS-RTHM-016": return "Oxygene Octave Sequencer"
        case "KOS-RTHM-017": return "Equinoxe Fifth Triplets"
        case "KOS-RTHM-018": return "Magnetic Leading-Tone Cell"
        case "KOS-RTHM-021": return "Oxygene 8 Offbeat Pedal"
        default:            return ruleID
        }
    }

    private static func kosmicTexRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        case "KOS-TEXT-001": return "Orbital looping motif"
        case "KOS-TEXT-002": return "Distant Pulse"
        case "KOS-TEXT-003": return "Spatial sweep chromatic"
        case "KOS-TEXT-004": return "Loscil Drip"
        case "KOS-TEXT-005": return "Oxygene Surf Sweep"
        default:             return ruleID
        }
    }

    private static func kosmicProgressionFamilyLabel(_ family: KosmicProgressionFamily) -> String {
        switch family {
        case .static_drone:          return "Static Drone"
        case .two_chord_pendulum:    return "Two chord pendulum i bVI"
        case .modal_drift:           return "Modal Drift i bVII bVI"
        case .suspended_resolution:  return "Sus Resolution"
        case .quartal_stack:         return "Stacked fourths"
        case .oxygeneDorianVamp:     return "Oxygene Dorian Vamp i ii"
        case .oxygeneAeolianCycle:   return "Oxygene Aeolian Cycle i bVII iv"
        case .oxygeneTwoChordSway:   return "Oxygene Two-Chord Sway i v"
        case .magneticArc:           return "Magnetic Arc i bVI iv V"
        case .magneticTurn:          return "Magnetic Turn i V bVI bVII"
        case .equinoxePhrygian:      return "Equinoxe Phrygian i iv bII"
        case .magneticDescent:       return "Magnetic Descent I vi V IV"
        case .chronologiePopLoop:    return "Chronologie Pop Loop I V ii IV"
        }
    }

    // MARK: - Kosmic generation log builder

    /// Rule IDs introduced recently — shown with a " *" suffix in the status log.
    /// Capped at 6; retire oldest when adding new ones.
    private static func buildKosmicLog(
        title: String,
        frame: GlobalMusicalFrame,
        structure: SongStructure,
        form: SongForm,
        percussionStyle: PercussionStyle,
        kosmicForm: KosmicSongForm,
        kosmicProgFamily: KosmicProgressionFamily,
        drumRules: Set<String>,
        bassRules: Set<String>,
        padRules: Set<String>,
        lead1Rules: Set<String>,
        lead2Rules: Set<String>,
        rhythmRules: Set<String>,
        texRules: Set<String>,
        isKosmicDrift: Bool = false,
        isDriftDreamscape: Bool = false,
        isKosmicSpace: Bool = false,
        spaceArrangement: KosmicSpaceArrangement? = nil
    ) -> [GenerationLogEntry] {
        var log: [GenerationLogEntry] = []

        // Song title
        log.append(GenerationLogEntry(tag: "SONG", description: title, isTitle: true))

        // Style identifier
        let styleDesc = isKosmicSpace ? "Kosmic Space"
            : isDriftDreamscape ? "Kosmic Drift — Dreamscape" : isKosmicDrift ? "Kosmic Drift" : "Kosmic"
        log.append(GenerationLogEntry(tag: "Style", description: "\(styleDesc) – \(frame.tempo) bpm"))

        // Kosmic form
        let kosmicFormLabel: String
        switch kosmicForm {
        case .single_evolving:              kosmicFormLabel = "Steady evolution"
        case .ab, .two_world:               kosmicFormLabel = "A - B"
        case .aba, .build_and_dissolve:     kosmicFormLabel = "A - B - A"
        case .abab:                         kosmicFormLabel = "A - B - A - B"
        case .abba:                         kosmicFormLabel = "A - B - B - A"
        }
        // Append bridge note if one was inserted
        let hasBridge = structure.sections.contains { $0.label == .bridge || $0.label == .bridgeAlt || $0.label == .bridgeMelody }
            || spaceArrangement?.bridge != nil
        let bridgeSuffix = hasBridge ? " + bridge" : ""
        log.append(GenerationLogEntry(tag: "Form", description: kosmicFormLabel + bridgeSuffix))


        // Chord progression — key/mode + progression family
        let progFamilyLabel = kosmicProgressionFamilyLabel(kosmicProgFamily)
        log.append(GenerationLogEntry(tag: "Chords", description: chordsDescription(key: frame.key, mode: frame.mode, familyLabel: progFamilyLabel, keepNumerals: isKosmicSpace)))

        // Arpeggio (Rhythm track)
        for ruleID in rhythmRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: kosmicRthmRuleDescription(ruleID)))
        }

        // Lead 1
        for ruleID in lead1Rules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: kosmicLeadRuleDescription(ruleID)))
        }

        // Lead 2 — skip any rule already shown under Lead 1 (same rule = Lead 2 mirrors Lead 1
        // with a timing offset; logging it twice is redundant and looks like a bug).
        for ruleID in lead2Rules.sorted() {
            guard !lead1Rules.contains(ruleID) else { continue }
            log.append(GenerationLogEntry(tag: ruleID, description: kosmicLeadRuleDescription(ruleID)))
        }

        // Pads
        for ruleID in padRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: kosmicPadRuleDescription(ruleID)))
        }

        // Texture
        for ruleID in texRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: kosmicTexRuleDescription(ruleID)))
        }

        // Bass
        for ruleID in bassRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: kosmicBassRuleDescription(ruleID)))
        }

        // Drums
        for ruleID in drumRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: kosmicDrumRuleDescription(ruleID)))
        }

        return log
    }

    // MARK: - Ambient generation log builder

    private static func ambientProgressionFamilyLabel(_ family: AmbientProgressionFamily) -> String {
        switch family {
        case .droneSingle:    return "Static drone"
        case .droneTwo:       return "Two chord drift i ♭VII"
        case .modalDrift:     return "Modal drift i ♭VII ♭VI"
        case .suspendedDrone: return "Suspended drone"
        case .dissonantHaze:  return "Dissonant haze m7"
        }
    }

    /// Removes events that start inside [from, to) and truncates any event that starts before
    /// `from` but whose duration bleeds into the range. Used by breath silence and X-Files block.
    /// Base Ambient's X-Files whistle is left unsnapped, so a bed note it overlaps a semitone, a
    /// major 7th or a minor 9th away is cut from the first such whistle note to the end of the
    /// last; a piece under a quarter on either side is dropped (Zack, 2026-11-22).
    private static func clearAgainstWhistle(_ events: [MIDIEvent], whistle: [MIDIEvent]) -> [MIDIEvent] {
        guard !whistle.isEmpty else { return events }
        return events.flatMap { e -> [MIDIEvent] in
            let s = e.stepIndex, t = s + e.durationSteps
            let rubs = whistle.filter { w in
                let d = abs(Int(w.note) - Int(e.note))
                return Swift.min(t, w.stepIndex + w.durationSteps) > Swift.max(s, w.stepIndex)
                    && (d == 1 || d == 11 || d == 13)
            }
            guard let cutS = rubs.map(\.stepIndex).min(),
                  let cutE = rubs.map({ $0.stepIndex + $0.durationSteps }).max() else { return [e] }
            var out: [MIDIEvent] = []
            if cutS - s >= 4 {
                out.append(MIDIEvent(stepIndex: s, note: e.note, velocity: e.velocity, durationSteps: cutS - s))
            }
            if t - cutE >= 4 {
                out.append(MIDIEvent(stepIndex: cutE, note: e.note, velocity: e.velocity, durationSteps: t - cutE))
            }
            return out
        }
    }

    private static func clearStepRange(_ events: [MIDIEvent], from: Int, to: Int) -> [MIDIEvent] {
        events.compactMap { ev in
            if ev.stepIndex >= from && ev.stepIndex < to { return nil }
            if ev.stepIndex < from {
                let bleed = ev.stepIndex + ev.durationSteps - from
                if bleed > 0 {
                    return MIDIEvent(stepIndex: ev.stepIndex, note: ev.note,
                                     velocity: ev.velocity,
                                     durationSteps: ev.durationSteps - bleed)
                }
            }
            return ev
        }
    }

    private static func buildAmbientLog(
        title: String,
        frame: GlobalMusicalFrame,
        structure: SongStructure,
        loopLengths: AmbientLoopLengths,
        percussionStyle: PercussionStyle,
        ambientProgFamily: AmbientProgressionFamily,
        drumRules: Set<String>,
        bassRules: Set<String>,
        padRules: Set<String>,
        lead1Rules: Set<String>,
        lead2Rules: Set<String>,
        rhythmRules: Set<String>,
        texRules: Set<String>,
        forceBassRuleID: String? = nil,
        forceArpRuleID: String? = nil,
        forceLeadRuleID: String? = nil,
        forcePercussionStyle: PercussionStyle? = nil,
        isAmbientPiano: Bool = false,
        ambientPianoRule: String = ""
    ) -> [GenerationLogEntry] {
        var log: [GenerationLogEntry] = []

        log.append(GenerationLogEntry(tag: "SONG", description: title, isTitle: true))
        log.append(GenerationLogEntry(tag: "Style", description: "\(isAmbientPiano ? "Ambient Piano" : "Ambient") – \(frame.tempo) bpm"))

        // Song form / structure shape
        let hasIntro = structure.introSection != nil
        let hasOutro = structure.outroSection != nil
        let formDesc: String
        if !hasIntro && !hasOutro {
            formDesc = "Pure drone — no intro/outro"
        } else {
            let introBars = structure.introSection.map { "\($0.lengthBars) bar intro" } ?? ""
            let outroBars = structure.outroSection.map { "\($0.lengthBars) bar outro" } ?? ""
            let parts = [introBars, outroBars].filter { !$0.isEmpty }
            formDesc = parts.joined(separator: ", ")
        }
        log.append(GenerationLogEntry(tag: "Form", description: formDesc))

        // Chord plan — key/mode + progression family
        let progLabel = ambientProgressionFamilyLabel(ambientProgFamily)
        if !isAmbientPiano && (ambientProgFamily == .droneTwo || ambientProgFamily == .modalDrift)
            && structure.chordPlan.count > 1 {
            // A base chord cycle names its chords in order, once each.
            var names: [String] = []
            for w in structure.chordPlan {
                let n = chordName(key: frame.key, degree: w.chordRoot, type: w.chordType)
                if !names.contains(n) { names.append(n) }
            }
            log.append(GenerationLogEntry(tag: "Chords", description:
                chordsDescription(key: frame.key, mode: frame.mode, familyLabel: "Chord cycle")
                + " " + names.joined(separator: " ")))
        } else {
            log.append(GenerationLogEntry(tag: "Chords", description: chordsDescription(key: frame.key, mode: frame.mode, familyLabel: progLabel)))
        }

        // Loop lengths — omitted for Ambient Piano (full-song events, no tiler)
        if !isAmbientPiano {
            let loopDesc = "Pd:\(loopLengths.pads) L1:\(loopLengths.lead1) L2:\(loopLengths.lead2) Ry:\(loopLengths.rhythm) Tx:\(loopLengths.texture) Bs:\(loopLengths.bass)"
            log.append(GenerationLogEntry(tag: "Loops", description: loopDesc))
        }

        if padRules.isEmpty && isAmbientPiano {
            log.append(GenerationLogEntry(tag: "AMB-PADS-000", description: "No pads"))
        } else {
            for ruleID in padRules.sorted() {
                log.append(GenerationLogEntry(tag: ruleID, description: ambientRuleDescription(ruleID)))
            }
        }
        for ruleID in lead1Rules.sorted() {
            let tag = ambientPianoLogTag(ruleID)
            log.append(GenerationLogEntry(tag: tag, description: ambientRuleDescription(ruleID)))
        }
        for ruleID in lead2Rules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: ambientRuleDescription(ruleID)))
        }
        for ruleID in rhythmRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: ambientRuleDescription(ruleID)))
        }
        for ruleID in texRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: ambientRuleDescription(ruleID)))
        }
        for ruleID in bassRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: ambientRuleDescription(ruleID)))
        }
        for ruleID in drumRules.sorted() {
            log.append(GenerationLogEntry(tag: ruleID, description: ambientRuleDescription(ruleID)))
        }

        return log
    }

    // MARK: - Ambient rule descriptions

    /// The "Arc" playback lines for an Ambient Piano Lead 1 rule, as (bar, text). Koln's come from
    /// its KolnArc (a regen passes its track seed as `variation`, which redraws the vamp); Satin's
    /// are fixed proportions; Floating Buds has none.
    static func ambientPianoArcLines(rule: String, frame: GlobalMusicalFrame, variation: UInt64 = 0) -> [(Int, String)] {
        var out: [(Int, String)] = []
        let bars = frame.totalBars
        if rule == AmbientPianoRule.koln.rawValue {
            let arc = KolnArc.draw(frame: frame, totalBars: bars, variation: variation)
            for pb in arc.peakBars { out.append((pb, "Smaller peak")) }
            if let v = arc.vampBars { out.append((v.lowerBound, "Two-chord vamp - \(v.count) bars")) }
            if arc.climaxBar - 4 > 5 { out.append((arc.climaxBar - 4, "Building tension")) }
            out.append((arc.climaxBar, "Climax"))
            if arc.withdrawBar + 2 < arc.closingBar - 2 { out.append((arc.withdrawBar + 2, "Aftershock")) }
        } else if rule == AmbientPianoRule.satin.rawValue {
            if bars * 38 / 100 > 3 { out.append((bars * 38 / 100, "Building tension")) }
            out.append((bars * 52 / 100, "Climax"))
            out.append((bars * 76 / 100, "Denouement"))
        }
        return out
    }

    /// Ambient Piano variants log under their parent rule's ID: the Floating Buds modes as
    /// AMB-PNO-001, Koln's jazzy improv as AMB-PNO-003 (Zack: no suffixes in the log).
    static func ambientPianoLogTag(_ ruleID: String) -> String {
        ruleID.hasPrefix("AMB-PNO-00") && ruleID.count > 11 ? String(ruleID.prefix(11)) : ruleID
    }

    private static func ambientRuleDescription(_ ruleID: String) -> String {
        switch ruleID {
        // Ambient Piano — Lead
        case AmbientPianoRule.buds.rawValue: return "Floating Buds"
        case AmbientPianoRule.Variant.budsSparse:    return "Floating Buds — Sparse"
        case AmbientPianoRule.Variant.budsChordWash: return "Floating Buds — Chord Wash"
        case AmbientPianoRule.Variant.budsPendulum:  return "Floating Buds — Pendulum"
        case AmbientPianoRule.satin.rawValue: return "Satin Melody"
        case AmbientPianoRule.koln.rawValue: return "Koln Winter Arc"
        case AmbientPianoRule.Variant.kolnLive:     return "Koln Winter Arc - jazzy improv"
        case AmbientPianoRule.Variant.kolnVamp:     return "Koln Winter Arc - vamp"
        case AmbientPianoRule.Variant.kolnVampLive: return "Koln Winter Arc - vamp, jazzy improv"
        // Ambient Piano — Pads
        case "AMB-PADS-007": return "Sparse drone"
        case "AMB-PADS-008": return "Staggered strings"
        case "AMB-PADS-009": return "Warm sustain"
        case "AMB-PADS-010": return "Halo shimmer"
        // Pads
        case "AMB-PADS-001":    return "Sustained chord layer"
        case "AMB-PADS-002":    return "Slow cascade"
        case "AMB-PADS-003":    return "Modal cloud"
        case "AMB-PADS-014":    return "Airports 2/1"
        // Bass
        case "AMB-BASS-001":  return "Loscil drone root"
        case "AMB-BASS-000":  return "No bass"
        case "AMB-BASS-003":  return "Root+fifth drone"
        case "AMB-BASS-004":  return "Drone walk"
        case "AMB-BASS-005":  return "Octave double"
        case "AMB-BASS-006":  return "Slow pendulum"
        // Ambient Zen
        case "AMB-BASS-007":  return "Airports Root"
        case "AMB-BASS-008":  return "Plateaux Octave Root"
        case "AMB-BASS-009":  return "Slow Glide"
        case "AMB-PADS-011":  return "Airports Breath"
        case "AMB-PADS-015":  return "Big Ship Block Chords"
        case "AMB-PADS-016":  return "Shell Voices"
        case "AMB-PADS-017":  return "Tomba Drone"
        case "AMB-TEXT-011":  return "Low Tide"
        case "AMB-TEXT-012":  return "Pearl Pedal"
        case "AMB-LD1-011":  return "Airports 1/1 Loop"
        case "AMB-LD2-014":  return "Airports 1/2 Answer"
        case "AMB-LD2-000":  return "No lead 2"
        case "AMB-RTHM-007":  return "Lux Glass"
        // Lead 1
        case "AMB-LEAD-001":  return "Eno floating tone"
        case "AMB-LEAD-002":  return "Echo phrase"
        case "AMB-LEAD-003":  return "Harold Budd shimmer"
        case "AMB-LEAD-007":  return "Lyric fragment"
        case "AMB-LEAD-008":  return "Returning motif"
        case "AMB-LEAD-009":  return "Magnetik solo"
        case "AMB-LEAD-010":  return "Oxygenerator solo"
        // Lead 2
        case "AMB-LEAD-005":     return "Tonal cell"
        case "AMB-LEAD-006":     return "Descending phrase"
        case "AMB-LEAD-004":    return "Echo lead phrase"
        case "AMB-XFILES-001":  return "Spooky X-Files theme"
        // Rhythm
        case "AMB-RTHM-001": return "Single-tone pulse"
        case "AMB-RTHM-002": return "Sparse arpeggio"
        case "AMB-RTHM-003": return "Stochastic phrase"
        case "AMB-RTHM-000": return "No rhythm"
        case "AMB-RTHM-005": return "Celestial phrase"
        case "AMB-RTHM-006": return "Craven Faults bell cell"
        // Texture
        case "AMB-TEXT-001": return "Orbital shimmer"
        case "AMB-TEXT-002": return "Ghost tone"
        case "AMB-TEXT-003": return "Audio: Light Rain"
        case "AMB-TEXT-000": return "No texture"
        case "AMB-TEXT-005": return "Audio: Rain & Thunder"
        case "AMB-TEXT-006": return "Audio: Ocean Waves"
        case "AMB-TEXT-007": return "Audio: Zen Bells"
        case "AMB-TEXT-008": return "Audio: Wind Storm"
        case "AMB-TEXT-009": return "Audio: Desert Winds"
        case "AMB-TEXT-010": return "Audio: Long Lake"
        // Drums
        case "AMB-DRUM-004": return "Claude hand percussion"
        case "AMB-DRUM-001": return "Sparse ride, cymbals"
        case "AMB-DRUM-002": return "Soft pulse"
        case "AMB-DRUM-000": return "No percussion"
        case "AMB-DRUM-005": return "Garden Pulse"
        default:                   return ruleID
        }
    }

    // MARK: - Step annotations (live playback feed)

    /// Builds a map of absolute step → [GenerationLogEntry] for live playback annotations.
    /// Keys are absolute step indices so each entry fires at precisely the right moment:
    /// section/spotlight/bass events fire at bar start (step 0 of bar);
    /// drum fills fire 2 beats (8 steps) before the fill region begins.
    /// Toms a Kraftwerk kit never plays, so a bar containing one is a bar a fill ran in.
    ///
    /// Crash is deliberately absent: it also lands on the first bar of a section as an accent,
    /// unrelated to any fill, and counting it both invented fills and made every one of them
    /// measure as a 3-beat cascade starting at step 0. `lowMidTom` is absent too — MOT-DRUM-013
    /// and 014 use it as their accent voice.
    private static let kraftwerkFillMarkerNotes: Set<UInt8> = [
        GMDrum.lowFloorTom.rawValue, GMDrum.highFloorTom.rawValue,
        GMDrum.hiMidTom.rawValue, GMDrum.hiTom.rawValue,
    ]

    static func buildStepAnnotations(
        structure: SongStructure,
        trackEvents: [[MIDIEvent]],
        frame: GlobalMusicalFrame,
        drumRules: Set<String> = [],
        bassEvolutionBars: [Int] = [],
        rhythmRules: Set<String> = [],
        texRules: Set<String> = [],
        xFilesBars: [Int] = [],
        breathSilenceBar: Int? = nil,
        breathSilenceLenBars: Int = 0,
        isAmbient: Bool = false,
        includeDrumFills: Bool = true,
        nameChordsOnce: Bool = false,
        solo: SoloWindows = .none,
        soloRuleID: String? = nil,
        chillBreakdownStyle: ChillBreakdownStyle? = nil,
        chillDrumFillBars: [Int] = [],
        bluesVariation: Bool = false,
        sohoVariation: Bool = false,
        bluesIVVDesc: String = "",
        chillTurnaroundBars: [Int] = [],
        driftBridgeLabels: [Int: String] = [:],
        chillRhythmSwitch: (bar: Int, ruleID: String)? = nil,
        kraftwerkSync: Bool = false,
        motorikFillBars: Set<Int>? = nil,
        motorikBreakdowns: [Range<Int>] = [],
        droneOnly: Bool = false
    ) -> [Int: [GenerationLogEntry]] {
        var out: [Int: [GenerationLogEntry]] = [:]
        let totalBars = frame.totalBars

        // Precompute bar presence: trackBars[t][bar] = true if track t has any event in that bar.
        // One pass per track (O(totalEvents) total), replaces O(totalEvents × totalBars) repeated
        // .contains calls in sectionInstruments() and the entrance-fills loop.
        let numTracks = min(trackEvents.count, 7)
        let trackBars: [[Bool]] = (0..<numTracks).map { t in
            var present = Array(repeating: false, count: totalBars)
            for ev in trackEvents[t] {
                let b = ev.stepIndex / 16
                if b >= 0 && b < totalBars { present[b] = true }
            }
            return present
        }

        // Bar-indexed event tables: one pass each, O(totalEvents).
        // Replaces repeated O(totalEvents) filter scans in hatCount/bassLocked/fillName
        // and the per-bar drum cymbal loop — all become O(eventsInThatBar) lookups.
        var drumByBar = [Int: [MIDIEvent]]()
        if kTrackDrums < trackEvents.count {
            for ev in trackEvents[kTrackDrums] {
                let b = ev.stepIndex / 16
                if b >= 0 && b < totalBars { drumByBar[b, default: []].append(ev) }
            }
        }
        var bassByBar = [Int: [MIDIEvent]]()
        if kTrackBass < trackEvents.count {
            for ev in trackEvents[kTrackBass] {
                let b = ev.stepIndex / 16
                if b >= 0 && b < totalBars { bassByBar[b, default: []].append(ev) }
            }
        }

        // fire: fires at the given absolute step index
        func fire(_ step: Int, tag: String, desc: String) {
            out[max(0, step), default: []].append(GenerationLogEntry(tag: tag, description: desc))
        }
        // fireBar: convenience — fires at the start of a bar
        func fireBar(_ bar: Int, tag: String, desc: String) {
            fire(bar * 16, tag: tag, desc: desc)
        }

        // Extended solo annotation — fires at the first bar of the solo window
        if let sr = solo.main, let ruleID = soloRuleID {
            let desc: String
            switch ruleID {
            case "MOT-LD1-007": desc = "Extended solo Vanishing solo"
            case "MOT-LD1-008": desc = "Extended solo Visiting solo"
            default:            desc = "Extended solo"
            }
            fireBar(sr.lowerBound, tag: "", desc: desc)
            for window in solo.short {
                fireBar(window.lowerBound, tag: "", desc: desc.replacingOccurrences(of: "Extended solo", with: "Short solo"))
            }
        }

        // Helper: format chord name from degree string + type, respecting flat/sharp key context
        func chordName(_ rootDegree: String, _ type: ChordType) -> String {
            let keyST = keySemitone(frame.key)
            let rootST = (keyST + degreeSemitone(rootDegree) + 12) % 12
            let flatKeys: Set<String> = ["F", "Bb", "Eb", "Ab", "Db", "Gb"]
            // Flats when the mode's key signature is flat, not only the key name: G Aeolian
            // (two flats) spells its bVI Ebmaj7, not D#maj7.
            let parentOffset: Int
            switch frame.mode {
            case .Dorian:                                       parentOffset = 2
            case .Phrygian:                                     parentOffset = 4
            case .Lydian:                                       parentOffset = 5
            case .Mixolydian:                                   parentOffset = 7
            case .Aeolian, .HarmonicMinor, .MinorPentatonic:    parentOffset = 9
            case .Ionian, .MajorPentatonic:                     parentOffset = 0
            }
            let flatParents: Set<Int> = [5, 10, 3, 8, 1, 6]   // F, Bb, Eb, Ab, Db, Gb major
            let useFlats = flatKeys.contains(frame.key)
                || flatParents.contains((keyST - parentOffset + 12) % 12)
            let names = useFlats
                ? ["C","Db","D","Eb","E","F","Gb","G","Ab","A","Bb","B"]
                : ["C","C#","D","D#","E","F","F#","G","G#","A","A#","B"]
            let root = names[rootST]
            switch type {
            case .major:   return root
            case .minor:   return root + "m"
            case .sus2:    return root + "sus2"
            case .sus4:    return root + "sus4"
            case .add9:    return root + "add9"
            case .dom7:    return root + "7"
            case .min7:    return root + "m7"
            case .quartal: return root
            case .power:   return root + "5"
            case .maj7:    return root + "maj7"
            case .maj9:    return root + "maj9"
            case .min9:    return root + "m9"
            case .maj6:    return root + "6"
            case .min6:    return root + "m6"
            case .dom9:    return root + "9"
            case .min7b5:  return root + "m7b5"
            }
        }
        // The chords played over bars from..<to, a repeated chord named once: "Abmaj7 – Bb7".
        // Chill only. Named as they sound: Pads and Rhythm snap chord notes to the scale, and a
        // third outside the mode moves to the nearest scale tone, the lower pitch class on a tie.
        // So the Blues V7 sounds as Vm7 in most keys but V7sus4 in C and C# Dorian, and the
        // Blues IVm7 as IV7sus2 (root, 9, 5, b7) in most keys but IV7 in Eb and E Dorian.
        // Chill voices sus4 with the seventh (4, 5, b7).
        let keyPC = keySemitone(frame.key)
        func turnaroundChords(_ from: Int, _ to: Int) -> String {
            var names: [String] = []
            for bar in from..<min(to, totalBars) {
                guard let w = structure.chordPlan.first(where: { $0.startBar <= bar && bar < $0.endBar })
                else { continue }
                let r = degreeSemitone(w.chordRoot)
                let thirdUp = w.chordType == .dom7 ? 4 : (w.chordType == .min7 ? 3 : 0)
                let thirdPC = (keyPC + r + thirdUp) % 12
                let snapped = thirdUp == 0 ? thirdPC : nearestScalePitchClass(thirdPC, in: frame.scalePCs)
                let sounding = (snapped - keyPC - r + 24) % 12
                let name: String
                switch (w.chordType, sounding) {
                case (.dom7, 3): name = chordName(w.chordRoot, .min7)
                case (.dom7, 5): name = chordName(w.chordRoot, .dom7) + "sus4"
                case (.min7, 4): name = chordName(w.chordRoot, .dom7)
                case (.min7, 2): name = chordName(w.chordRoot, .dom7) + "sus2"
                case (.sus4, _): name = chordName(w.chordRoot, .dom7) + "sus4"
                default:         name = chordName(w.chordRoot, w.chordType)
                }
                if names.last != name { names.append(name) }
            }
            return names.joined(separator: "–")   // "Gmaj7–A7" (Zack, 2026-11-12)
        }

        // Helper: describe which instruments are active in a section (for intro/outro labels)
        func sectionInstruments(_ section: SongSection) -> String {
            // O(sectionLength) — sections are 2–8 bars; trackBars lookup is O(1) per bar
            func active(_ t: Int) -> Bool {
                guard t < trackBars.count else { return false }
                return (section.startBar..<section.endBar).contains { trackBars[t][$0] }
            }
            let hasDrums   = active(kTrackDrums)
            let hasBass    = active(kTrackBass)
            let hasRhythm  = active(kTrackRhythm)
            let hasPads    = active(kTrackPads)
            let hasTexture = active(kTrackTexture)
            let hasLead    = active(kTrackLead1) || active(kTrackLead2)
            var parts: [String] = []
            if hasDrums   { parts.append("drums") }
            if hasBass    { parts.append("bass") }
            if hasRhythm  { parts.append("rhythm") }
            if hasPads    { parts.append("pads") }
            if hasTexture { parts.append("texture") }
            if hasLead    { parts.append("lead") }
            let instruments: String
            if parts.isEmpty        { instruments = "drums only" }
            else if parts.count == 2 { instruments = parts.joined(separator: " & ") }
            else                    { instruments = parts.joined(separator: ", ") }
            return "\(section.lengthBars) bars — \(instruments)"
        }

        // Helper: hat-event count in a step range within a bar
        func hatCount(bar: Int, fromStep: Int, toStep: Int) -> Int {
            let bs = bar * 16
            // Include ride: ride-based patterns (CHL-DRUM-004) strip ride in the fill region,
            // so ride absence = fill, just like hat absence for hat-based patterns.
            let hatNotes: Set<UInt8> = [GMDrum.closedHat.rawValue, GMDrum.pedalHat.rawValue,
                                        GMDrum.openHat.rawValue, GMDrum.ride.rawValue]
            return (drumByBar[bar] ?? []).filter {
                $0.stepIndex >= bs + fromStep && $0.stepIndex < bs + toStep && hatNotes.contains($0.note)
            }.count
        }

        // Helper: infer fill length in beats from hat-stripping signature
        func fillBeats(bar: Int) -> Int {
            // The hi-hat test below reads a fill's length from where the timekeeping stops. That
            // assumes a kit with continuous hats: MOT-DRUM-014 has no hats at all and
            // MOT-DRUM-013 often keeps time on a wood block, so every bar measured as a 3-beat
            // fill and the log filled with cascades that never played. For a sync, measure
            // the fill directly from where its own notes start.
            if kraftwerkSync {
                let steps = (drumByBar[bar] ?? [])
                    .filter { Self.kraftwerkFillMarkerNotes.contains($0.note) }
                    .map { $0.stepIndex % 16 }
                guard let first = steps.min() else { return 1 }
                return first >= 12 ? 1 : first >= 8 ? 2 : 3
            }
            if hatCount(bar: bar, fromStep: 4, toStep: 16) == 0 { return 3 }
            if hatCount(bar: bar, fromStep: 8, toStep: 16) == 0 { return 2 }
            return 1
        }

        // Helper: bass locked = no notes in back 12 steps of bar
        func bassLocked(bar: Int) -> Bool {
            let bs = bar * 16
            return (bassByBar[bar] ?? []).allSatisfy { $0.stepIndex < bs + 4 }
        }

        // Helper: identify cold start pickup fill name by examining drum notes in the last intro bar
        func coldStartFillName(bar: Int) -> String {
            let evs = drumByBar[bar] ?? []
            guard !evs.isEmpty else { return "drum fill" }
            let notes = Set(evs.map { $0.note })
            // Ride-based: Manchester atmospheric (Kosmic v3)
            if notes.contains(GMDrum.ride.rawValue) { return "Buddha atmospheric fill" }
            // All snare: crescendo roll (Kosmic v2)
            if evs.allSatisfy({ $0.note == GMDrum.snare.rawValue }) { return "crescendo roll" }
            // Has electric snare: funk snare build (Motorik v2)
            if notes.contains(GMDrum.snare2.rawValue) { return "funky fill" }
            let hasToms = notes.contains(GMDrum.hiTom.rawValue) || notes.contains(GMDrum.hiMidTom.rawValue)
                       || notes.contains(GMDrum.lowMidTom.rawValue) || notes.contains(GMDrum.highFloorTom.rawValue)
                       || notes.contains(GMDrum.lowFloorTom.rawValue)
            let hasKick = notes.contains(GMDrum.kick.rawValue)
            let hasHat  = notes.contains(GMDrum.closedHat.rawValue)
            // Hat-only (no toms, no kick): hat crescendo (Kosmic v0)
            if !hasToms && !hasKick { return "hat crescendo" }
            // Toms with hat prefix: Bonham-style (Kosmic v1 3-beat / Motorik v1 3-beat)
            if hasToms && hasHat { return "Bonham fill" }
            // Toms, kick, no hat: rock cascade (Motorik v0, or 2-beat variants)
            return "rock fill"
        }

        // Helper: identify fill name by examining drum notes in the fill region
        func fillName(bar: Int, beats: Int) -> String {
            let bs = bar * 16
            let regionStart = bs + (beats == 3 ? 4 : beats == 2 ? 8 : 12)
            let evs = (drumByBar[bar] ?? []).filter { $0.stepIndex >= regionStart && $0.stepIndex < bs + 16 }
            let notes = Set(evs.map { $0.note })
            switch beats {
            case 1:
                if notes.contains(GMDrum.sidestick.rawValue)    { return "sidestick flam" }
                if notes.contains(GMDrum.highFloorTom.rawValue) { return "floor tap" }
                let snareCount = evs.filter { $0.note == GMDrum.snare.rawValue }.count
                if snareCount >= 4                               { return "snare roll" }
                // Hat triplet cue: closed hat on step 13 (odd position flags the triplet push)
                if evs.contains(where: { $0.stepIndex == bs + 13 && $0.note == GMDrum.closedHat.rawValue }) {
                    return "hat triplet cue"
                }
                // Ghost whisper: hat still rolls on step 14 (no stripping)
                if evs.contains(where: { $0.stepIndex == bs + 14 && ($0.note == GMDrum.closedHat.rawValue || $0.note == GMDrum.pedalHat.rawValue) }) {
                    return "ghost whisper"
                }
                return "double snap"
            case 2:
                if notes.contains(GMDrum.hiTom.rawValue)  { return "Bonham tom roll" }
                if notes.contains(GMDrum.kick.rawValue)   { return "funk cross" }
                if evs.allSatisfy({ $0.note == GMDrum.snare.rawValue }) { return "double-time roll" }
                return "snare and toms"
            default: // 3 beats
                if evs.allSatisfy({ $0.note == GMDrum.snare.rawValue }) { return "crescendo roll" }
                // Alternating toms: hiMidTom and lowFloorTom interleaved
                let hiMidCount   = evs.filter { $0.note == GMDrum.hiMidTom.rawValue }.count
                let floorLowCount = evs.filter { $0.note == GMDrum.lowFloorTom.rawValue }.count
                if hiMidCount >= 3 && floorLowCount >= 3 { return "alternating toms" }
                return "tom cascade"
            }
        }

        // Compute all fill bars — replicates DrumVariationEngine.computeFillBars (deterministic part)
        var allFillBars = Set<Int>()
        // Section transition fills: bar before each new body section
        var prevLabel: SectionLabel? = nil
        for bar in 0..<totalBars {
            guard let sec = structure.section(atBar: bar) else { continue }
            if sec.label != prevLabel {
                if bar > 0, sec.label != .intro && sec.label != .outro {
                    let fillBar = bar - 1
                    if let prevSec = structure.section(atBar: fillBar), prevSec.label != .intro {
                        allFillBars.insert(fillBar)
                    }
                }
            }
            prevLabel = sec.label
        }
        // Entrance fills: non-drum track comes in after ≥2 silent bars
        for trackIdx in 0..<kTrackDrums {
            guard trackIdx < trackEvents.count else { continue }
            // O(1) per bar — uses the precomputed presence map instead of rescanning all events
            let presence = trackIdx < trackBars.count ? trackBars[trackIdx] : Array(repeating: false, count: totalBars)
            for bar in 2..<totalBars {
                guard presence[bar] && !presence[bar - 1] && !presence[bar - 2] else { continue }
                let fillBar = bar - 1
                guard let sec = structure.section(atBar: fillBar),
                      sec.label != .intro && sec.label != .outro else { continue }
                allFillBars.insert(fillBar)
            }
        }

        // A Kraftwerk sync fills only at its dropout edges, so the three sources above — which
        // mirror the normal drum pass — describe fills that were never generated. Read the drum
        // track instead: these notes are ones the two Kraftwerk kits never play, so a bar
        // containing one is a bar a fill actually ran in.
        if kraftwerkSync {
            allFillBars = Set((drumByBar.compactMap { bar, evs in
                evs.contains { Self.kraftwerkFillMarkerNotes.contains($0.note) } ? bar : nil
            }) as [Int])
        }
        if let motorikFillBars { allFillBars = motorikFillBars }

        // Turnarounds — the four-bar chord detour inside the groove. It is not a section, so
        // nothing in the structure marks it; the performance log is where it belongs (Zack,
        // 2026-10-12). Fires on the bar the turnaround is *played*, not the bar its chords
        // begin: the first two bars of the detour are still the ordinary groove, and the bass
        // only breaks from it over the last two. Marking the chord change read two bars early
        // against the ear (Zack, 2026-10-12). This mirrors ChillBassGenerator's turnaroundTreated.
        if sohoVariation {
            let turns = ChillStructureGenerator.sohoTurnarounds(frame: frame, structure: structure)
            for exit in turns.exits {
                let treatment = turns.treatments[exit] ?? .original
                // A treated turnaround is heard where the bass breaks its groove, over the last
                // two bars. An original-form one has no bass figure to hear, so it is marked
                // where its chords turn — the only cue there is.
                let detour = turns.starts.filter { $0 <= exit }.max() ?? exit
                let bar = treatment == .original ? detour : max(detour, exit - 1)
                fireBar(bar, tag: "Turnaround", desc: treatment.name)
            }
        } else if bluesVariation {
            // The 16-bar blues cycle turns around at cycle bars 12 and 13 (Vm7–IV7sus4, or the
            // modal turn's bVIImaj7–IV7). A suspended turnaround in bars 14 and 15 gets a row of
            // its own. Each row names only its own two chords, not the tonic it resolves to
            // (Zack, 2026-11-12).
            for section in structure.sections where section.label == .A || section.label == .B {
                var cycleStart = section.startBar
                while cycleStart + 12 < section.endBar {
                    fireBar(cycleStart + 12, tag: "Turnaround",
                            desc: turnaroundChords(cycleStart + 12, min(cycleStart + 14, section.endBar)))
                    let susBars = (cycleStart + 14)..<min(cycleStart + 16, section.endBar)
                    if susBars.contains(where: { bar in
                        structure.chordPlan.first { $0.startBar <= bar && bar < $0.endBar }?.chordRoot != "1"
                    }) {
                        fireBar(cycleStart + 14, tag: "Turnaround",
                                desc: turnaroundChords(susBars.lowerBound, susBars.upperBound))
                    }
                    cycleStart += 16
                }
            }
        } else {
            // Base Chill 3.0 phrase-end turnarounds: two one-bar chords back to the tonic.
            for bar in chillTurnaroundBars {
                fireBar(bar, tag: "Turnaround", desc: turnaroundChords(bar, bar + 2))
            }
        }

        // 1. Section entries — fire at bar start (the change is heard immediately)
        var seenLabels = Set<SectionLabel>()
        for section in structure.sections {
            let bar = section.startBar
            switch section.label {
            case .intro:
                let introDesc: String
                if case .coldStart(_) = structure.introStyle {
                    introDesc = "\(section.lengthBars) bar cold start"
                } else {
                    introDesc = "\(section.lengthBars) bar \(introStyleLabel(structure.introStyle))"
                }
                fireBar(bar, tag: "Intro", desc: introDesc)
            case .A:
                if !isAmbient {
                    if seenLabels.contains(.A) && chillBreakdownStyle != nil && seenLabels.contains(.bridge) {
                        fireBar(bar, tag: "Groove A", desc: "Groove returns")
                    } else if seenLabels.contains(.A) {
                        fireBar(bar, tag: "Form", desc: "Return to A section")
                    } else {
                        fireBar(bar, tag: "Section A", desc: "\(section.lengthBars) bars")
                    }
                }
            case .B:
                if chillBreakdownStyle != nil && seenLabels.contains(.bridge) {
                    // Chill: B section is always the groove return after breakdown
                    fireBar(bar, tag: "Groove B", desc: "Groove returns")
                } else if seenLabels.contains(.B) {
                    fireBar(bar, tag: "Form", desc: "Enter B section again")
                } else {
                    fireBar(bar, tag: "Form", desc: "Enter B section")
                }
            case .outro:
                fireBar(bar, tag: "Outro", desc: "\(section.lengthBars) bar \(outroStyleLabel(structure.outroStyle))")
            case .bridge:
                if let driftLabel = driftBridgeLabels[bar] {
                    fireBar(bar, tag: "Bridge", desc: driftLabel)
                } else if let bds = chillBreakdownStyle {
                    let styleLabel: String
                    switch bds {
                    case .stopTime:      styleLabel = "stop-time solo"
                    case .bassOstinato:  styleLabel = "bass ostinato"
                    case .harmonicDrone: styleLabel = "harmonic drone"
                    case .groovePocket:  styleLabel = "groove pocket"
                    case .sohoRemix:     styleLabel = "remix break"
                    case .sohoDuo:       styleLabel = "duo"
                    }
                    fireBar(bar, tag: "Breakdown", desc: "\(section.lengthBars) bars — \(styleLabel)")
                } else {
                    fireBar(bar, tag: "Form", desc: "Ascending bridge")
                }
            case .bridgeAlt:
                if let driftLabel = driftBridgeLabels[bar] {
                    fireBar(bar, tag: "Bridge", desc: driftLabel)
                } else {
                    fireBar(bar, tag: "Form", desc: "Call and response bridge")
                }
            case .bridgeMelody:
                if let driftLabel = driftBridgeLabels[bar] {
                    fireBar(bar, tag: "Bridge", desc: driftLabel)
                } else {
                    fireBar(bar, tag: "Form", desc: "Melodic bridge")
                }
            case .preRamp:
                fireBar(bar, tag: "Form", desc: "Transition")
            case .postRamp:
                fireBar(bar, tag: "Form", desc: "Returning to A section")
            }
            seenLabels.insert(section.label)
        }

        // Blues chord-change annotations: IV and V windows within groove sections.
        if bluesVariation && !bluesIVVDesc.isEmpty {
            for window in structure.chordPlan {
                guard let sec = structure.section(atBar: window.startBar),
                      sec.label == .A || sec.label == .B else { continue }
                // Keyed on the root: the Dorian IV7 chorus device makes IV a dominant seventh too.
                if window.chordRoot == "4" {
                    fireBar(window.startBar, tag: "Blues", desc: "IV chord — \(bluesIVVDesc)")
                } else if window.chordRoot == "5" && window.chordType != .sus4 {
                    fireBar(window.startBar, tag: "Blues", desc: "V chord — \(bluesIVVDesc)")
                }
            }
        }

        // Once the outro begins the song is winding down — suppress all instrument
        // annotations (fills, cymbals, spotlight, bass evolution, pattern changes).
        let outroStartBar = structure.outroSection?.startBar ?? totalBars

        // 2. Drum fills — fire 2 beats (8 steps) before the fill region begins, so the
        //    text appears just ahead of the hit rather than a full bar early.
        //    Fill region offsets: 1-beat → step 12, 2-beat → step 8, 3-beat → step 4.
        //    Fire steps:          1-beat → step 4,  2-beat → step 0,  3-beat → step 0.
        //    Skip entirely when percussion is absent (drum track empty), or for Ambient.
        let hasDrums = includeDrumFills && kTrackDrums < trackEvents.count && !trackEvents[kTrackDrums].isEmpty
        // Kosmic Space reads its fills from the drum track (spaceFillLines); drumRules is passed for
        // Space songs only.
        let spaceFills = hasDrums && kTrackDrums < trackEvents.count
            ? spaceFillLines(drums: trackEvents[kTrackDrums], drumRules: drumRules, structure: structure, totalBars: totalBars)
            : [:]
        let isSpaceKit = ["KOS-DRUM-001", "KOS-DRUM-005", "KOS-DRUM-009", "KOS-DRUM-010", "KOS-DRUM-012"].contains { drumRules.contains($0) }
        for (step, lines) in spaceFills.sorted(by: { $0.key < $1.key }) { out[step, default: []] += lines }
        for fillBar in allFillBars.sorted() where fillBar < outroStartBar && hasDrums && !isSpaceKit {
            guard let sec = structure.section(atBar: fillBar),
                  sec.label != .intro && sec.label != .outro && !sec.label.isBridge else { continue }
            let beats  = fillBeats(bar: fillBar)
            guard beats > 1 else { continue }  // 1-beat fills are too brief to clutter the log with
            let name   = fillName(bar: fillBar, beats: beats)
            let locked = bassLocked(bar: fillBar)
            let desc   = "\(beats) beat \(name)"
            // fillRegionOffset: where in the bar the fill starts; fire 1/4 bar (4 steps) before that
            let fillRegionOffset = beats == 1 ? 12 : beats == 2 ? 8 : 4
            fire(fillBar * 16 + max(0, fillRegionOffset - 4), tag: "Drum fill", desc: desc)
        }

        // 2b. Chill snare-roll fills — fired 1 beat (4 steps) before bar end so the text
        //     appears slightly ahead of the roll climax. Only fires in groove sections.
        for bar in chillDrumFillBars.sorted() where bar < outroStartBar {
            guard let sec = structure.section(atBar: bar),
                  sec.label == .A || sec.label == .B else { continue }
            fire(bar * 16 + 8, tag: "Drum fill", desc: "snare roll")
        }

        // 3. Drum cymbal variations — Kosmic/Motorik only; Ambient drums are too sparse for this.
        // DRM-003 (Ride Groove) uses ride as its baseline — skip ride annotations for it
        // since the generation log already documents this. For all other drum rules, track
        // the cymbal mode across the whole song (no reset between sections) so a transition
        // back to ride after a non-body section doesn't re-trigger.
        let isRideGroove = drumRules.contains("MOT-DRUM-003") || drumRules.contains("CHL-DRUM-004")
        if includeDrumFills && kTrackDrums < trackEvents.count {
            var prevCymbalMode: String? = nil
            var rideAnnounceCount   = 0   // suppress after 2 — rapid back-and-forth is noisy
            var hatBackAnnounceCount = 0
            for bar in 0..<totalBars {
                guard !allFillBars.contains(bar),
                      let sec = structure.section(atBar: bar),
                      sec.label == .A || sec.label == .B else { continue }
                let bs = bar * 16
                let barEvs = drumByBar[bar] ?? []
                let hasRide       = barEvs.contains { $0.note == GMDrum.ride.rawValue }
                let hasClosedHat  = barEvs.contains { $0.note == GMDrum.closedHat.rawValue }
                let hasCrashBeat1 = barEvs.contains { $0.stepIndex == bs     && $0.note == GMDrum.crash1.rawValue }
                let hasOpenHat6   = barEvs.contains { $0.stepIndex == bs + 6  && $0.note == GMDrum.openHat.rawValue }
                let hasOpenHat14  = barEvs.contains { $0.stepIndex == bs + 14 && $0.note == GMDrum.openHat.rawValue }
                let mode: String
                if hasRide && !hasClosedHat {
                    mode = "ride"
                } else if hasCrashBeat1 && hasOpenHat6 {
                    mode = "crash"
                } else if hasOpenHat14 && !hasClosedHat {
                    mode = "openHat"
                } else {
                    mode = "hat"
                }
                if mode != prevCymbalMode {
                    switch mode {
                    case "ride":
                        if !isRideGroove && rideAnnounceCount < 2 {
                            fireBar(bar, tag: "Drums", desc: "switching to ride")
                            rideAnnounceCount += 1
                        }
                    case "crash":
                        fireBar(bar, tag: "Drums", desc: "crash + open hat")
                    case "openHat":
                        fireBar(bar, tag: "Drums", desc: "open hat on & of 4")
                    case "hat":
                        if prevCymbalMode != nil && prevCymbalMode != "hat" && hatBackAnnounceCount < 2 {
                            fireBar(bar, tag: "Drums", desc: "back on hi-hat")
                            hatBackAnnounceCount += 1
                        }
                    default: break
                    }
                    prevCymbalMode = mode
                }
            }
        }

        // Base Motorik breakdown: the leads and Rhythm leave together and come back together.
        for window in motorikBreakdowns {
            fireBar(window.lowerBound, tag: "Breakdown", desc: "Leads, Rhythm drop - \(window.count) bars")
            fireBar(window.upperBound, tag: "Breakdown", desc: "Leads, Rhythm return")
        }

        // 4. Track spotlight entrances and departures.
        // Departure: fire "stepping back" at the start of a 4+ bar silence (ArrangementFilter rest/reduce).
        // Entrance: fire re-entry desc when a track returns after 3+ silent bars.
        let spotlightTracks: [(trackIdx: Int, name: String, entranceDesc: String)] = [
            (kTrackLead1,   "Lead 1",  "steps up"),
            (kTrackLead2,   "Lead 2",  "steps up"),
            (kTrackPads,    "Pads",    "is back"),
            (kTrackRhythm,  "Rhythm",  "is back"),
            (kTrackTexture, "Texture", "steps up")
        ]
        for (trackIdx, trackName, entranceDesc) in spotlightTracks {
            guard trackIdx < trackEvents.count else { continue }
            // A Tomba drone holds its notes for a whole section, so a bar with no onset is not a silent bar.
            if droneOnly && trackIdx == kTrackPads { continue }
            // trackBars[trackIdx] is already exactly this — no need to rebuild.
            let barHasNotes = trackIdx < trackBars.count ? trackBars[trackIdx]
                                                         : [Bool](repeating: false, count: totalBars)
            // Scan for silence blocks: find start and end of each contiguous silent run.
            // Thresholds are intentionally high — only flag tracks that are genuinely absent,
            // not sparse instruments with natural gaps between phrases.
            var lastAnnouncedBar: Int = -16
            let limit = min(outroStartBar, totalBars)
            var i = 0
            while i < limit {
                if !barHasNotes[i] {
                    let silenceStart = i
                    while i < limit && !barHasNotes[i] { i += 1 }
                    let silenceLen = i - silenceStart
                    // Departure: 8+ bar silence that begins after the track was active
                    if silenceLen >= 8 && silenceStart > 0 && barHasNotes[silenceStart - 1]
                       && (silenceStart - lastAnnouncedBar) >= 16 {
                        fireBar(silenceStart, tag: trackName, desc: "steps back")
                        lastAnnouncedBar = silenceStart
                    }
                    // Entrance: track re-enters after 8+ bar silence
                    if i < limit && silenceLen >= 8 && (i - lastAnnouncedBar) >= 16 {
                        fireBar(i, tag: trackName, desc: entranceDesc)
                        lastAnnouncedBar = i
                    }
                } else {
                    i += 1
                }
            }
        }

        // 5. Bass pattern evolving — fire when the bass pattern changes character.
        //
        // Two detection paths:
        // A) Explicit: generators pass bassEvolutionBars with the exact bars where the
        //    pattern variant starts/ends. Used for Kosmic patterns where the dual layer
        //    (KOS-BASS-006/007) masks fingerprint changes. Applied with 4-bar cooldown.
        // B) Fingerprint: 4-bar pitch-class window comparison + density check. Fallback
        //    for patterns not covered by explicit tracking. 8-bar cooldown.
        // Skipped for Chill Blues — the bass variation bars are now tracked explicitly (see
        // chillBassVariationAnnotations at the call site), which would otherwise double up with
        // this generic fingerprint-based detector at the same bar.
        // Skipped for Ambient and its substyles: the bass never evolves there, and the detector
        // only fired on the bass's first entrance (Zack, 2026-11-22).
        if kTrackBass < trackEvents.count && !bluesVariation && !isAmbient {
            var lastEvolvedBar: Int = -8

            if !bassEvolutionBars.isEmpty {
                // Path A: explicit bars from generator
                for bar in bassEvolutionBars.sorted() where bar < outroStartBar {
                    guard let sec = structure.section(atBar: bar),
                          sec.label == .A || sec.label == .B else { continue }
                    guard (bar - lastEvolvedBar) >= 4 else { continue }
                    fireBar(bar, tag: "Bass", desc: "pattern evolving")
                    lastEvolvedBar = bar
                }
            } else {
                // Path B: fingerprint inference (Motorik and patterns without explicit tracking)
                // Fires at most once per body section — oscillating patterns like KOS-BASS-002
                // (root ↔ fifth every 4 bars) would otherwise trigger on every window change.
                // Single-pass window: uses bassByBar so the 4-bar accumulation is O(eventsInWindow).
                func bassWindow(fromBar: Int) -> (fp: Set<UInt8>, count: Int) {
                    let windowEnd = min(fromBar + 4, totalBars)
                    // A bar at or past the last one clamps windowEnd BELOW fromBar, and the
                    // loop below then builds an invalid range and traps. The caller strides to
                    // outroStartBar and only checks that a section covers the bar, which can be
                    // true past totalBars when a section's declared range overruns the song.
                    guard fromBar < windowEnd else { return ([], 0) }
                    var pitchClasses = Set<UInt8>()
                    var count = 0
                    for b in fromBar..<windowEnd {
                        for ev in bassByBar[b] ?? [] {
                            pitchClasses.insert(ev.note % 12)
                            count += 1
                        }
                    }
                    return (pitchClasses, count)
                }
                var prevFP: Set<UInt8>? = nil
                var prevCount: Int = 0
                var lastEvolvedSectionStart: Int = -1
                for bar in stride(from: 0, to: outroStartBar, by: 4) {
                    guard let sec = structure.section(atBar: bar),
                          sec.label == .A || sec.label == .B else { continue }
                    let (fp, count) = bassWindow(fromBar: bar)
                    if let prev = prevFP, !fp.isEmpty, !prev.isEmpty,
                       (bar - lastEvolvedBar) >= 8 {
                        let union = fp.union(prev).count
                        let common = fp.intersection(prev).count
                        let jaccard = union > 0 ? Double(common) / Double(union) : 1.0
                        let n = Double(prev.count)
                        let adaptiveThreshold = prev.count <= 2 ? 0.99 :
                            min(0.88, n / (n + 1.0) + 0.03)
                        let newClasses = fp.subtracting(prev)
                        let pitchChanged = jaccard < adaptiveThreshold || (prev.count <= 2 && !newClasses.isEmpty)
                        let densityChanged = prevCount > 0 &&
                            abs(count - prevCount) > max(1, prevCount / 2)
                        if (pitchChanged || densityChanged) && sec.startBar != lastEvolvedSectionStart {
                            fireBar(bar, tag: "Bass", desc: "pattern evolving")
                            lastEvolvedBar = bar
                            lastEvolvedSectionStart = sec.startBar
                        }
                    }
                    if !fp.isEmpty {
                        prevFP = fp
                        prevCount = count
                    }
                }
            }
        }

        // 6. Pads and Rhythm pattern changes — compare step-position fingerprints between body sections.
        // PAD-001 auto-breaks to PAD-007 after 4 bars; Rhythm picks a new rule per section;
        // fingerprint comparison catches meaningful rhythmic shifts in both tracks. Rhythm is
        // skipped here when chillRhythmSwitch is provided — Chill names its own switch point and
        // target rule explicitly (see call site), which would otherwise double up with this
        // generic "pattern changes" line at the same bar.
        for (patternTrack, patternTag) in [(kTrackPads, "Pads"), (kTrackRhythm, "Rhythm")] {
            if patternTrack == kTrackRhythm && chillRhythmSwitch != nil { continue }
            guard patternTrack < trackEvents.count else { continue }
            let evs = trackEvents[patternTrack]
            var prevStepFP: Set<Int>? = nil
            for section in structure.sections {
                guard section.label == .A || section.label == .B else { prevStepFP = nil; continue }
                let steps = Set(evs
                    .filter { let b = $0.stepIndex / 16; return b >= section.startBar && b < section.endBar }
                    .map { $0.stepIndex % 16 })
                if let prev = prevStepFP, !steps.isEmpty, !prev.isEmpty {
                    let union  = steps.union(prev).count
                    let common = steps.intersection(prev).count
                    if union > 0 && Double(common) / Double(union) < 0.55 {
                        fireBar(section.startBar, tag: patternTag, desc: "pattern changes")
                    }
                }
                if !steps.isEmpty { prevStepFP = steps }
            }
        }

        // Pattern evolution annotations — KOS-TEXT-001 and KOS-RTHM-006 shift register at B section
        // boundaries when a B section exists; fall back to bar-count logic for single_evolving.
        let firstBodyBar = structure.sections
            .first(where: { $0.label != .intro && $0.label != .outro })?.startBar ?? 0
        let bSections = structure.sections.filter { $0.label == .B }

        if texRules.contains("KOS-TEXT-001") {
            if structure.hasBSection {
                for bSec in bSections {
                    fireBar(bSec.startBar, tag: "Texture", desc: "octave lift")
                    if bSec.endBar < outroStartBar {
                        fireBar(bSec.endBar, tag: "Texture", desc: "back to original")
                    }
                }
            } else {
                var b = firstBodyBar + 24
                while b < outroStartBar {
                    fireBar(b, tag: "Texture", desc: "octave lift")
                    let returnBar = b + 8
                    if returnBar < outroStartBar { fireBar(returnBar, tag: "Texture", desc: "back to original") }
                    b += 24
                }
            }
        }

        if rhythmRules.contains("KOS-RTHM-006") {
            if structure.hasBSection {
                for bSec in bSections {
                    fireBar(bSec.startBar, tag: "Rhythm", desc: "octave shift")
                    if bSec.endBar < outroStartBar {
                        fireBar(bSec.endBar, tag: "Rhythm", desc: "back to original")
                    }
                }
            } else {
                var b = firstBodyBar + 32
                while b < outroStartBar {
                    fireBar(b, tag: "Rhythm", desc: "octave shift")
                    let returnBar = b + 4
                    if returnBar < outroStartBar { fireBar(returnBar, tag: "Rhythm", desc: "back to original") }
                    b += 32
                }
            }
        }

        // X-Files theme appearances — one annotation per bridge section (first bar only)
        var annotatedBridges = Set<Int>()
        for bar in xFilesBars.sorted() {
            guard let section = structure.section(atBar: bar) else { continue }
            guard annotatedBridges.insert(section.startBar).inserted else { continue }
            fireBar(bar, tag: "Spooky", desc: "X-Files theme")
        }

        // Breath silence annotation
        if let bBar = breathSilenceBar, breathSilenceLenBars > 0 {
            fireBar(bBar, tag: "Breath", desc: "\(breathSilenceLenBars) bar\(breathSilenceLenBars == 1 ? "" : "s") more quiet")
        }

        // Ambient chord shift annotations — fire at each chord boundary after bar 0.
        // First window is the opening tonic; subsequent windows are shifts or returns.
        // A Tomba drone has no third, so the chord plan's names (Am7, Bm7b5) are not what sounds: the
        // drone's own "moves to" lines replace them.
        if isAmbient && !droneOnly && structure.chordPlan.count > 1 {
            // A base chord cycle names each chord once, the first time it comes round.
            let first = structure.chordPlan[0]
            var named: Set<String> = []
            for window in structure.chordPlan.dropFirst() {
                let name = chordName(window.chordRoot, window.chordType)
                let isReturn = window.chordRoot == first.chordRoot && window.chordType == first.chordType
                guard !nameChordsOnce || named.insert((isReturn ? "R " : "") + name).inserted else { continue }
                fireBar(window.startBar, tag: isReturn ? "Return" : "Chord shift", desc: name)
            }
        }

        // Suppress repeated identical annotations: allow at most 2 consecutive occurrences
        // of the same description with no other message between them. Any different description
        // at any intervening bar resets the streak. This reduces clutter from drum fills and
        // cymbal patterns that may repeat many times without adding new information.
        var streakDesc: String? = nil
        var streakCount = 0
        var filtered: [Int: [GenerationLogEntry]] = [:]
        for (step, entries) in out.sorted(by: { $0.key < $1.key }) {
            var kept: [GenerationLogEntry] = []
            for entry in entries {
                let desc = entry.description
                if desc == streakDesc {
                    streakCount += 1
                    if streakCount <= 2 { kept.append(entry) }
                    // 3rd+ consecutive identical: silently drop
                } else {
                    streakDesc = desc
                    streakCount = 1
                    kept.append(entry)
                }
            }
            if !kept.isEmpty { filtered[step] = kept }
        }
        return filtered
    }

    // MARK: - Chill generation path

    private static func generateChill(
        seed: UInt64,
        keyOverride: String? = nil,
        tempoOverride: Int? = nil,
        moodOverride: Mood? = nil,
        forceBassRuleID:    String? = nil,
        forceDrumRuleID:    String? = nil,
        forcePadsRuleID:    String? = nil,
        forceLeadRuleID:    String? = nil,
        forceRhythmRuleID:  String? = nil,
        forceTexRuleID:     String? = nil,
        forceBluesVariation: Bool = false,
        forceSohoVariation:  Bool = false,
        forbidSohoVariation: Bool = false
    ) -> SongState {
        var rng = SeededRNG(seed: seed)

        // Chill Soho is rolled on its own derived stream (index 90 — 64–74, 97 and 98 are taken),
        // never on `rng`. Rolling it on the main stream would shift every later draw — mode, lead
        // instrument, beat style, tempo, length — for every existing Chill song. The Blues roll
        // below is the cautionary example: `force || rng.nextDouble()` short-circuits, so a forced
        // reload consumes zero main-stream draws where the original consumed one.
        var sohoRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 90))
        // A reload of a song saved as base Chill forbids Soho (roll 1.0 never activates it), so a
        // later rise in the Soho share cannot turn it into a Soho song. Own stream: no other draw moves.
        let sohoRoll = forbidSohoVariation ? 1.0 : sohoRNG.nextDouble()

        // Derive forced beat style and lead instrument from rule IDs (best-first-song / load path).
        // CHL-DRUM-004 = stGermain four-on-the-floor; forcing the beat style also biases
        // the tempo into the stGermain upper range (108–124 BPM) and routes the bass to
        // CHL-BASS-007 (stGermainOstinato) automatically.
        let forceBeatStyle: ChillBeatStyle? = forceDrumRuleID == "CHL-DRUM-004" ? .stGermain : nil
        // Step 1 — Chill musical frame
        let (drawnFrame, drawnProgFamily, pickedLeadInstrument, chillBeatStyle, chillSwingFeel, bluesVariation,
             sohoVariation) =
            ChillMusicalFrameGenerator.generate(
                rng: &rng, keyOverride: keyOverride, tempoOverride: tempoOverride,
                moodOverride: moodOverride, forceBeatStyle: forceBeatStyle,
                forceBluesVariation: forceBluesVariation,
                sohoRoll: sohoRoll, forceSohoVariation: forceSohoVariation
            )
        let chillLeadInstrument = pickedLeadInstrument

        // Base Chill only, each on its own derived stream so no main-stream draw moves; Blues and
        // Soho are unchanged (2026-11-12).
        // - The mood brightens the mode. A Bright song is always major, a Free one half the time:
        //   Dorian becomes Mixolydian, Aeolian becomes Ionian (Zack: too many songs sounded
        //   depressing; the mood never touched the mode before). Base Chill major: 35% to about 51%.
        // - A share of static-groove and pendulum songs play a named form, the walk-down or the
        //   relative lift (ChillStructureGenerator.namedForm).
        let baseChill = !bluesVariation && !sohoVariation
        var frame = drawnFrame
        do {
            var moodRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 112))
            let half = moodRNG.nextDouble() < 0.50
            let brighten = drawnFrame.mood == .Bright || (drawnFrame.mood == .Free && half)
            let major: Mode? = drawnFrame.mode == .Dorian ? .Mixolydian
                             : drawnFrame.mode == .Aeolian ? .Ionian : nil
            if baseChill, brighten, let major {
                frame = GlobalMusicalFrame(key: drawnFrame.key, mode: major, tempo: drawnFrame.tempo,
                                           mood: drawnFrame.mood,
                                           progressionFamily: drawnFrame.progressionFamily,
                                           totalBars: drawnFrame.totalBars)
            }
        }
        // The St Germain beat of base Chill plays a vamp: static groove 70%, two-chord pendulum 30%,
        // never a named form (own derived stream 114; the frame's family draw is still made).
        let stGermainVamp = baseChill && chillBeatStyle == .stGermain
        let vampFamily: ChillProgressionFamily = {
            var r = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 114))
            return r.nextDouble() < 0.70 ? .static_groove : .two_chord_pendulum
        }()
        let structureFamily = stGermainVamp ? vampFamily : drawnProgFamily
        let chillProgFamily = stGermainVamp ? vampFamily
            : baseChill ? ChillStructureGenerator.namedForm(drawn: drawnProgFamily, seed: seed) : drawnProgFamily

        // Chill Soho drum plan — rule and percussion overlay — from its own derived stream (94),
        // decided here because the breakdown style picked just below depends on it.
        let sohoDrumPlan: ChillDrumGenerator.SohoDrumPlan? = sohoVariation
            ? ChillDrumGenerator.sohoDrumPlan(beatStyle: chillBeatStyle, seed: seed, forceRuleID: forceDrumRuleID)
            : nil

        // Pick breakdown style first — needed to set breakdown length in the structure.
        // hasBreakdown is optimistically true; if the structure uses simple form (no bridge),
        // the style value is unused.
        let baseBreakdownStyle: ChillBreakdownStyle = pickChillBreakdownStyle(
            beatStyle: chillBeatStyle, hasBreakdown: true, rng: &rng
        )
        // Chill Soho picks its own breakdown on a derived stream (95). The base draw above is still
        // made and discarded so every later main-stream draw is unchanged.
        let chillBreakdownStyle: ChillBreakdownStyle = sohoDrumPlan.map {
            pickSohoBreakdownStyle(drumPlan: $0, tempo: frame.tempo, seed: seed)
        } ?? baseBreakdownStyle

        // Step 2 — Structure (INTRO / GROOVE-A / BREAKDOWN / GROOVE-B / OUTRO)
        // Blues skips the breakdown entirely — the 16-bar cycle is self-contained form.
        // The 3.0 chord motion (base Chill B sections, turnarounds, breakdown V7sus4) draws on its
        // own derived stream (99), so the main stream is unchanged for every Chill substyle.
        let (baseStructure, baseChordMotion, baseTurnaroundBars) = ChillStructureGenerator.generateWithChordMotion(
            frame: frame, chillProgFamily: structureFamily,
            mood: frame.mood, breakdownStyle: chillBreakdownStyle,
            noBreakdown: bluesVariation, sohoVariation: sohoVariation,
            motionSeed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 99),
            formFamily: chillProgFamily, rng: &rng
        )

        // Step 2.5 — Blues chord plan: replace the structure's default chord plan with the
        // 16-bar blues cycle (Im7×8, IVm7×2, Im7×2, V7×1, IVm7×1, Im7×2) when blues is active,
        // varied chorus to chorus from the second chorus on (own derived stream, 96).
        let structure: SongStructure
        var sohoCycleLabel: String? = nil
        var sohoHasTurnaround = false
        var chordMotionLabel: String? = (bluesVariation || sohoVariation) ? nil : baseChordMotion
        if bluesVariation {
            var bluesRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 96))
            let (bluesChordPlan, bluesDevices) = buildBluesChordPlan(frame: frame, structure: baseStructure,
                                                                     rng: &bluesRNG)
            chordMotionLabel = bluesDevices
            structure = SongStructure(sections: baseStructure.sections,
                                       chordPlan: bluesChordPlan,
                                       introStyle: baseStructure.introStyle,
                                       outroStyle: baseStructure.outroStyle)
        } else if sohoVariation {
            // Chill Soho: a short non-modulating cycle, one bar per chord. See buildSohoChordPlan.
            var cycleRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 91))
            let soho = buildSohoChordPlan(frame: frame, structure: baseStructure,
                                          remix: chillBreakdownStyle == .sohoRemix,
                                          drone: chillBreakdownStyle == .harmonicDrone,
                                          duo: chillBreakdownStyle == .sohoDuo,
                                          rng: &cycleRNG)
            sohoCycleLabel = soho.label
            sohoHasTurnaround = soho.turnaround
            structure = SongStructure(sections: baseStructure.sections,
                                       chordPlan: soho.windows,
                                       introStyle: baseStructure.introStyle,
                                       outroStyle: baseStructure.outroStyle)
        } else {
            structure = baseStructure
        }

        // Step 3 — Tonal governance map
        let tonalMap = TonalGovernanceBuilder.build(frame: frame, structure: structure)

        var trackEvents = [[MIDIEvent]](repeating: [], count: kTrackCount)

        var drumRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackDrums))
        var bassRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackBass))
        var padsRNG   = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackPads))
        var rhythmRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackRhythm))
        var lead1RNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead1))
        var lead2RNG  = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: kTrackLead2))

        // Step 3 — Drums
        var drumRules: Set<String> = []
        var drumFillBars: [Int] = []
        trackEvents[kTrackDrums] = ChillDrumGenerator.generate(
            frame: frame, structure: structure, beatStyle: chillBeatStyle,
            breakdownStyle: chillBreakdownStyle, bluesVariation: bluesVariation,
            sohoPlan: sohoDrumPlan,
            rng: &drumRNG, usedRuleIDs: &drumRules, fillBars: &drumFillBars
        )

        // Step 4 — Bass
        var bassRules: Set<String> = []
        var chillBassVariationAnnotations: [(bar: Int, kind: String)] = []
        trackEvents[kTrackBass] = ChillBassGenerator.generate(
            frame: frame, structure: structure, chillProgFamily: chillProgFamily,
            beatStyle: chillBeatStyle, breakdownStyle: chillBreakdownStyle,
            bluesVariation: bluesVariation,
            rng: &bassRNG, usedRuleIDs: &bassRules,
            variationAnnotations: &chillBassVariationAnnotations
        )

        // Step 5 — Pads (sustained harmonic layer)
        var padRules: Set<String> = []
        trackEvents[kTrackPads] = ChillPadsGenerator.generate(
            frame: frame, structure: structure, breakdownStyle: chillBreakdownStyle,
            bluesVariation: bluesVariation, sohoVariation: sohoVariation,
            rng: &padsRNG, usedRuleIDs: &padRules
        )

        // Rhythm reads nothing the leads write, and each track draws on its own stream, so where
        // it is generated changes none of its notes. Chill Soho writes it here, before the leads,
        // so Soho's Lead 2 can hear it; base Chill and Blues write it after the leads (Step 7)
        // and voice it around them. See ChillClearance (2026-11-12).
        var rhythmRules: Set<String> = []
        var chillRhythmSwitchAnnotation: (bar: Int, ruleID: String)? = nil
        func writeRhythm(melody: ChillClearance?) {
            trackEvents[kTrackRhythm] = ChillRhythmGenerator.generate(
                frame: frame, structure: structure,
                beatStyle: chillBeatStyle,
                breakdownStyle: chillBreakdownStyle, bluesVariation: bluesVariation,
                melody: melody,
                rng: &rhythmRNG, usedRuleIDs: &rhythmRules,
                switchAnnotation: &chillRhythmSwitchAnnotation
            )
        }
        if sohoVariation { writeRhythm(melody: nil) }

        // Step 6 — Lead 1 (primary solo) and Lead 2 (call-and-response)
        // The soloists listen to the band as they write (ChillClearance): Lead 1 to the Pads and
        // Bass, Lead 2 to those and Lead 1. In Soho, Rhythm is written first, so both leads also
        // listen to it.
        func chillBand(lead2: Bool) -> ChillClearance {
            ChillClearance(chillLeadBandTracks(lead2: lead2, soho: sohoVariation).map { trackEvents[$0] },
                           structure: structure, scale: frame.scalePCs)
        }
        let padsAndBass = chillBand(lead2: false)
        var lead1Rules: Set<String> = []
        var lead1Returns = Set<Int>()
        let (lead1Events, lead1HandoffBars, hookTreatments) = ChillLeadGenerator.generateLead1(
            frame: frame, structure: structure, leadInstrument: chillLeadInstrument,
            beatStyle: chillBeatStyle, breakdownStyle: chillBreakdownStyle,
            bluesVariation: bluesVariation, sohoVariation: sohoVariation, forceRuleID: forceLeadRuleID,
            band: padsAndBass,
            rng: &lead1RNG, usedRuleIDs: &lead1Rules, returns: { lead1Returns = $0 }
        )
        // Lead 1 as it will sound (groove, harmonic filter, register), so Lead 2's band and
        // Rhythm hear the notes the listener hears. Lead 2's rules still read the line as written.
        let lead1Finished = finishedChillLead(lead1Events, track: kTrackLead1, lift: true,
                                              bounds: chillLeadRegister(chillLeadInstrument),
                                              band: trackEvents, frame: frame, structure: structure)
        trackEvents[kTrackLead1] = lead1Finished.events

        var lead2Rules: Set<String> = []
        let (lead2Events, chillLead2Instrument) = ChillLeadGenerator.generateLead2(
            frame: frame, structure: structure, lead1Instrument: chillLeadInstrument,
            lead1Events: lead1Events, handoffBars: lead1HandoffBars,
            bluesVariation: bluesVariation, sohoVariation: sohoVariation,
            band: chillBand(lead2: true),
            rng: &lead2RNG, usedRuleIDs: &lead2Rules
        )
        var lead2EventsFinal = lead2Events
        var harmonyStepAnnotation:  (bar: Int, isUnison: Bool, intervalSteps: Int, longNotes: Bool)? = nil
        var finaleStepAnnotation:   (bar: Int, isUnison: Bool, intervalSteps: Int, longNotes: Bool)? = nil

        // Base Chill and Soho had a harmony pass here until 2026-11-12: in 20% of songs it
        // replaced Lead 2 in a six-bar window of A and of B with a note-for-note copy of Lead 1,
        // whatever Lead 2's rule was, and the log named only that rule. Zack did not want a pass
        // that silently replaces a track; CHL-LD2-002 Shadow hold now plays a slow line under
        // Lead 1 instead. Removing it moves no other draw: lead2RNG was not read after it outside
        // Blues, which never reached it.

        // Blues harmony/unison sections — about 15% of blues songs.
        // For the longer, unhurried leads (CHL-LD1-004 Blues Lead, CHL-LD1-003 Chet Sparse Melody),
        // and the Moanin' and Cantaloupe hooks below, never when Lead 2 is a vibraphone: a
        // vibraphone doubling reads as an echo, not a second horn. A vibraphone Lead 2 plays its
        // normal part. About 27% of blues songs are eligible (measured over 791), so a 0.55 roll lands near 15%.
        // One roll decides if an eligible song gets harmony. If yes, both windows always fire:
        //   (1) second time through the 16-bar form, (2) finale = last pass (3+ passes only).
        // Each window: at most 2 phrases harmonized.
        //
        // CHL-LD1-013 Moanin' and CHL-LD1-014 Cantaloupe hook joined 2026-11-12 (Zack: in some
        // songs, only a couple of times, not the whole song): half of eligible songs, one phrase
        // of at most 4 bars per window, so twice at most. Their lines are busy, so 60% of them
        // harmonize only the notes on a beat or a quarter or longer (`longNotesOnly`); 30% of
        // CHL-LD1-003/004 songs do the same. That draw is on a stream derived from a copy of
        // lead2RNG, so the main stream moves exactly as before.
        if bluesVariation {
            let formStart  = structure.sections.first { $0.label != .intro && $0.label != .outro }?.startBar ?? 0
            let outroStart = structure.sections.first { $0.label == .outro }?.startBar ?? frame.totalBars
            let numPasses  = (outroStart - formStart) / 16

            let jazzHarmony = lead1Rules.contains("CHL-LD1-013") || lead1Rules.contains("CHL-LD1-014")
            let harmonyProb: Double = jazzHarmony ? 0.50 : 0.55
            let harmonyEligible = (lead1Rules.contains("CHL-LD1-004") || lead1Rules.contains("CHL-LD1-003")
                                   || jazzHarmony)
                && chillLead2Instrument != .vibraphone
            let harmonyStart = formStart + 16
            let harmonyEnd   = harmonyStart + 16
            var hornCopy = lead2RNG
            var hornRNG  = SeededRNG(seed: hornCopy.next() ^ 0x484F_524E_5345_4354)   // "HORNSECT"
            let longNotes = hornRNG.nextDouble() < (jazzHarmony ? 0.60 : 0.30)
            let maxPhrases = jazzHarmony ? 1 : 2
            let maxBars: Int? = jazzHarmony ? 4 : nil

            if harmonyEnd <= outroStart && lead2RNG.nextDouble() < harmonyProb && harmonyEligible {
                let useUnison     = lead2RNG.nextDouble() < 0.30
                let intervalSteps = lead2RNG.nextDouble() < 0.70 ? 2 : 5

                // Window 1 — second pass
                let harmonySet = Set(harmonyStart..<harmonyEnd)
                ChillLeadGenerator.applyBluesHarmony(
                    lead1Events: lead1Events, lead2Events: &lead2EventsFinal,
                    harmonyBars: harmonySet, useUnison: useUnison,
                    intervalSteps: intervalSteps, maxPhrases: maxPhrases,
                    maxBars: maxBars, longNotesOnly: longNotes,
                    frame: frame, band: padsAndBass, rng: &lead2RNG
                )
                // Anchor annotation to the first actual harmony note so the log fires when
                // Zack hears it, not at the (potentially silent) window start bar.
                if let firstNote = lead2EventsFinal.filter({ harmonySet.contains($0.stepIndex / 16) })
                                                    .min(by: { $0.stepIndex < $1.stepIndex }) {
                    harmonyStepAnnotation = (firstNote.stepIndex / 16, useUnison, intervalSteps, longNotes)
                    // Tag for Form "- harmony" display — only when notes actually fired
                    lead2Rules.insert(useUnison ? "CHL-LD2-UNIS-\(harmonyStart + 1)" : "CHL-LD2-HARM-\(harmonyStart + 1)")
                }

                // Window 2 — finale (last pass), when song has 3+ passes
                if numPasses >= 3 {
                    let lastFormStart = formStart + (numPasses - 1) * 16
                    let finaleSet     = Set(lastFormStart..<lastFormStart + 16)
                    ChillLeadGenerator.applyBluesHarmony(
                        lead1Events: lead1Events, lead2Events: &lead2EventsFinal,
                        harmonyBars: finaleSet, useUnison: useUnison,
                        intervalSteps: intervalSteps, maxPhrases: maxPhrases,
                        maxBars: maxBars, longNotesOnly: longNotes,
                        frame: frame, band: padsAndBass, rng: &lead2RNG
                    )
                    if let firstNote = lead2EventsFinal.filter({ finaleSet.contains($0.stepIndex / 16) })
                                                        .min(by: { $0.stepIndex < $1.stepIndex }) {
                        finaleStepAnnotation = (firstNote.stepIndex / 16, useUnison, intervalSteps, longNotes)
                    }
                }
            }
        }
        // Lead 2 as it will sound, as Lead 1 above. A song with no intro starts on the groove,
        // and a lead entering on its very first downbeat lands with no runway (Zack, 2026-10-13),
        // so both leads sit out bar 0 there; the groove fixup then pulls them onto the song's own
        // drums and bass, in every Chill song (2026-10-14); then the harmonic filter and register
        // fold. All in `finishedChillLead`, which regen shares.
        let lead2Finished = finishedChillLead(lead2EventsFinal, track: kTrackLead2,
                                              lift: !lead2Rules.contains("CHL-LD2-002"),
                                              bounds: chillLeadRegister(chillLead2Instrument),
                                              band: trackEvents, frame: frame, structure: structure)
        trackEvents[kTrackLead2] = lead2Finished.events

        // Recorded here and logged after buildChillLog, which runs later.
        var grooveFixupSummary: String? = nil
        do {
            func fixupShare(_ label: String, _ f: (events: [MIDIEvent], moved: Int, count: Int)) -> String {
                f.count > 0 ? "\(label): \(f.moved)/\(f.count)" : "\(label): N/A"
            }
            grooveFixupSummary = lead1Finished.moved + lead2Finished.moved == 0 ? "No changes!"
                : fixupShare("L1", lead1Finished) + ", " + fixupShare("L2", lead2Finished) + " fixes"
        }

        // Step 7 — Rhythm (Rhodes active comping), voiced around the leads as they will sound.
        if !sohoVariation {
            writeRhythm(melody: ChillClearance([trackEvents[kTrackLead1], trackEvents[kTrackLead2]],
                                               structure: structure, scale: frame.scalePCs))
        }

        // Texture track: audio-only for base Chill and Blues — no MIDI events generated here.
        // Chill Soho is the exception: its texture is always MIDI and never absent. It runs on its
        // own derived stream (92) and reads the finished drum track so its stabs land on the
        // drum crashes without coordinating two random streams.
        var sohoTexRules: Set<String> = []
        if sohoVariation {
            var sohoTexRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 92))
            trackEvents[kTrackTexture] = ChillSohoTextureGenerator.generate(
                frame: frame, structure: structure, drumEvents: trackEvents[kTrackDrums],
                breakdownStyle: chillBreakdownStyle,
                leadEvents: trackEvents[kTrackLead1] + trackEvents[kTrackLead2],
                rng: &sohoTexRNG, usedRuleIDs: &sohoTexRules)
        } else {
            trackEvents[kTrackTexture] = []
        }

        // Blues: conditional drum fills (post-processing — runs after all tracks are final).
        if bluesVariation {
            let snare: UInt8 = GMDrum.snare.rawValue
            let crash: UInt8 = GMDrum.crash1.rawValue

            // 1. Intro→groove transition fill: if the first note for a lead or rhythm track
            //    falls in code bars 2-5, insert an escalating snare fill at the end of the
            //    bar before that entrance to signal the band coming in.
            let candidateIntroEvents = [trackEvents[kTrackLead1], trackEvents[kTrackLead2], trackEvents[kTrackRhythm]]
            let introFillEntry = candidateIntroEvents
                .flatMap { $0 }
                .filter { let b = $0.stepIndex / 16; return b >= 2 && b <= 5 }
                .map { $0.stepIndex }
                .min()
            if let entryStep = introFillEntry {
                let entryBar = entryStep / 16
                if entryBar >= 2 {
                    let fillBase = (entryBar - 1) * 16
                    let introFillVels: [UInt8] = [58, 68, 80, 96]
                    for (i, step) in [8, 10, 12, 14].enumerated() {
                        trackEvents[kTrackDrums].append(MIDIEvent(stepIndex: fillBase + step, note: snare,
                                                                   velocity: introFillVels[i], durationSteps: 1))
                    }
                    trackEvents[kTrackDrums].append(MIDIEvent(stepIndex: fillBase + 15, note: crash,
                                                               velocity: 100, durationSteps: 1))
                }
            }

            // 2. Turnaround fills and end-of-cycle return-to-I fill in each 16-bar blues cycle.
            //   • cycle bar 11 — escalating fill just before V7 at bar 12
            //   • cycle bar 13 — escalating fill just before the final Im7 at bar 14
            //   • cycle bar 15 — stronger fill + crash into the return to I (new cycle / chorus)
            for section in structure.sections where section.label == .A || section.label == .B {
                var cycleStart = section.startBar
                while cycleStart < section.endBar {
                    // Turnaround fills (bars 11 and 13): crash lands on beat 1 of the change bar
                    for cycleBar in [11, 13] {
                        let fillBar = cycleStart + cycleBar
                        if fillBar >= section.endBar { continue }
                        let base = fillBar * 16
                        let crashStep = (fillBar + 1) * 16  // beat 1 of the bar where the chord changes
                        trackEvents[kTrackDrums].removeAll { $0.stepIndex >= base + 8 && $0.stepIndex <= base + 15 }
                        let turnaroundVels: [UInt8] = [48, 58, 70, 84]
                        for (i, step) in [8, 10, 12, 14].enumerated() {
                            trackEvents[kTrackDrums].append(MIDIEvent(stepIndex: base + step, note: snare,
                                                                       velocity: turnaroundVels[i], durationSteps: 1))
                        }
                        trackEvents[kTrackDrums].append(MIDIEvent(stepIndex: crashStep, note: crash,
                                                                   velocity: 88, durationSteps: 1))
                    }
                    // End-of-cycle fill (bar 15): crash lands on beat 1 of the new chorus
                    let cycleFillBar = cycleStart + 15
                    if cycleFillBar < section.endBar {
                        let base = cycleFillBar * 16
                        let crashStep = (cycleFillBar + 1) * 16
                        trackEvents[kTrackDrums].removeAll { $0.stepIndex >= base + 8 && $0.stepIndex <= base + 15 }
                        let cycleEndVels: [UInt8] = [60, 75, 90, 108]
                        for (i, step) in [8, 10, 12, 14].enumerated() {
                            trackEvents[kTrackDrums].append(MIDIEvent(stepIndex: base + step, note: snare,
                                                                       velocity: cycleEndVels[i], durationSteps: 1))
                        }
                        trackEvents[kTrackDrums].append(MIDIEvent(stepIndex: crashStep, note: crash,
                                                                   velocity: 110, durationSteps: 1))
                    }
                    cycleStart += 16
                }
            }

            trackEvents[kTrackDrums].sort { $0.stepIndex < $1.stepIndex }
        }

        // Post-processing: harmonic filter
        // The leads' instrument registers beat the per-track ones — see RegisterBounds.
        let leadRegisters: [Int: RegisterBounds] = [
            kTrackLead1: chillLeadRegister(chillLeadInstrument),
            kTrackLead2: chillLeadRegister(chillLead2Instrument),
        ]
        // The leads were filtered as they were written (`finishedChillLead`).
        trackEvents = HarmonicFilter.apply(trackEvents: trackEvents, frame: frame,
                                           structure: structure, filterLeads: false)
        // Belt and braces: fold anything still outside its instrument's register back in by
        // octaves. Nothing should reach here out of range, but a future pass that moves a lead
        // note would otherwise break the register silently, and the symptom — a sax playing above
        // its own ceiling — is hard to recognise as a bug. ChillLeadRegisterTests pins it.
        for (track, bounds) in leadRegisters {
            trackEvents[track] = foldedIntoRegister(trackEvents[track], bounds)
        }

        // Post-processing: drum fills + cymbal variation.
        // Only stGermain (CHL-DRUM-004) is four-on-the-floor like Motorik; other Chill
        // beat styles are sparse by design and must not have tom cascades added.
        // hipHopJazz (CHL-DRUM-005) has its own internal variation via tambourine scheduling.
        if chillBeatStyle == .stGermain {
            trackEvents = DrumVariationEngine.apply(trackEvents: trackEvents, frame: frame, structure: structure, seed: seed, chillMode: true)
        }

        // Audio texture: 60% chance of selecting one of the bundled M4A files.
        // High-tempo songs (≥100 BPM) skip harbor; low-tempo songs (≤82 BPM) skip city.
        var chillTextureFiles = ["another_bar.m4a", "another-pub.m4a", "bar_sounds.m4a",
                                  "city_at_night.m4a", "harbor.m4a",
                                  "vinyl_crackle.m4a"]
        if frame.tempo >= 100 {
            chillTextureFiles.removeAll { $0 == "harbor.m4a" }
        }
        if frame.tempo <= 82 {
            chillTextureFiles.removeAll { $0 == "city_at_night.m4a" }
        }
        // forceTexRuleID "forced" guarantees a texture is selected (used by best-first-song).
        let pickedAudioTexture: String? = (forceTexRuleID == "forced" || rng.nextDouble() < 0.55)
            ? chillTextureFiles[rng.weightedPick(Array(repeating: 1.0 / Double(chillTextureFiles.count),
                                                       count: chillTextureFiles.count))]
            : nil
        // Random start offset: 0, 15, 30, or 45 seconds into the audio file.
        let pickedTextureOffset = pickedAudioTexture != nil ? [0, 15, 30, 45][rng.nextInt(upperBound: 4)] : 0
        // Chill Soho never uses an audio texture — its Texture track is always MIDI (horns, bells),
        // generated below. The draws above are still made and then discarded, so every later
        // main-stream draw (title included) is unchanged and a saved Soho song reloads the same.
        let chillAudioTexture: String? = sohoVariation ? nil : pickedAudioTexture
        let chillAudioTextureOffset     = sohoVariation ? 0   : pickedTextureOffset

        // Title — append "Blues" suffix for blues variation songs
        let baseTitle = ChillTitleGenerator.generate(frame: frame, rng: &rng)
        // Chill Soho takes its own London / Soho / Hull / cafe / 80s titles, drawn on a derived
        // stream (93). The base title above is still drawn and then discarded, so every later
        // main-stream draw is unchanged and a saved Soho song differs only in its title.
        var sohoTitleRNG = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 93))
        let title = bluesVariation ? baseTitle + " Blues"
                  : sohoVariation  ? ChillTitleGenerator.generateSoho(rng: &sohoTitleRNG)
                  : baseTitle

        // Log
        var log = buildChillLog(
            title: title, frame: frame, structure: structure,
            chillProgFamily: chillProgFamily, chillLeadInstrument: chillLeadInstrument,
            chillBeatStyle: chillBeatStyle, chillBreakdownStyle: chillBreakdownStyle,
            chillSwingFeel: chillSwingFeel, bluesVariation: bluesVariation,
            blueNoteName: bluesVariation ? {
                // The blue note is the b5 of the key. It counts as "in the song" when Lead 1 plays
                // it at least twice, so the log reports the scale the listener actually hears.
                let pc = (frame.keySemitoneValue + 6) % 12
                let heard = trackEvents[kTrackLead1].filter { Int($0.note) % 12 == pc }.count
                return heard >= 2 ? ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"][pc] : nil
            }() : nil,
            sohoVariation: sohoVariation, sohoCycleLabel: sohoCycleLabel,
            sohoHasTurnaround: sohoHasTurnaround,
            chordMotionLabel: chordMotionLabel,
            sohoTexRules: sohoTexRules,
            chillAudioTexture: chillAudioTexture,
            drumRules: drumRules, bassRules: bassRules, padRules: padRules,
            lead1Rules: lead1Rules, lead2Rules: lead2Rules, rhythmRules: rhythmRules,
            drumFillBars: drumFillBars
        )
        // Avalon Hook draws one or two per-song treatments; naming them beside the rule is the
        // only way to tell from a log why one song's hook sounds unlike another's.
        // The jazz lick rules name their per-song version the same way ("Blues bossa filled,
        // pushed").
        if let t = hookTreatments, let i = log.firstIndex(where: {
            $0.tag == "CHL-LD1-012" || JazzCellState.variantRules.contains($0.tag) }) {
            let sep = " "
            log[i] = GenerationLogEntry(tag: log[i].tag,
                                        description: log[i].description + sep + t,
                                        isTitle: log[i].isTitle)
        }
        if let summary = grooveFixupSummary {
            log.append(GenerationLogEntry(tag: "Groove fixup", description: summary))
        }
        if let beat = BeatFixup.logDescription(style: .chill, beatStyle: chillBeatStyle, blues: bluesVariation,
                                               bassRule: BeatFixup.bassRule(in: bassRules.sorted())) {
            log.append(GenerationLogEntry(tag: "Laid back", description: beat))
        }

        let bluesIVVDesc: String = {
            if bassRules.contains("CHL-BLUES-IVV-HOLD")     { return "root hold" }
            if bassRules.contains("CHL-BLUES-IVV-APPROACH") { return "root + approach" }
            if bassRules.contains("CHL-BLUES-IVV-TWOFEEL")  { return "two-feel" }
            return ""
        }()
        var stepAnnotations = buildStepAnnotations(
            structure: structure, trackEvents: trackEvents, frame: frame,
            xFilesBars: [], breathSilenceBar: nil, breathSilenceLenBars: 0,
            isAmbient: false, includeDrumFills: true,
            chillBreakdownStyle: chillBreakdownStyle,
            chillDrumFillBars: drumFillBars,
            bluesVariation: bluesVariation,
            sohoVariation: sohoVariation,
            bluesIVVDesc: bluesIVVDesc,
            chillTurnaroundBars: (bluesVariation || sohoVariation) ? [] : baseTurnaroundBars,
            chillRhythmSwitch: chillRhythmSwitchAnnotation
        )
        // Rhythm comping-mode switch (both the natural B-section boundary and the Simple-form
        // forced mid-body switch) — names the specific rule it switches to, e.g.
        // "Rhythm switch to Moby backbeat beat", instead of a vague "evolving". Replaces the
        // generic fingerprint-based Rhythm detector for Chill (suppressed inside
        // buildStepAnnotations when chillRhythmSwitch is provided, to avoid a duplicate line).
        if let (bar, ruleID) = chillRhythmSwitchAnnotation {
            stepAnnotations[bar * 16, default: []].append(
                GenerationLogEntry(tag: "Rhythm", description: "switch to \(chillRhythmShortName(ruleID))"))
        }
        // Chill Blues: subtle bass variation once per 16-bar form repeat (bars 4-6 of the I chord).
        for (bar, kind) in chillBassVariationAnnotations {
            stepAnnotations[bar * 16, default: []].append(
                GenerationLogEntry(tag: "Bass", description: "variation \(kind)"))
        }
        func harmonyDesc(_ h: (bar: Int, isUnison: Bool, intervalSteps: Int, longNotes: Bool)) -> String {
            let kind = h.isUnison ? "unison" : h.intervalSteps == 2 ? "third" : "sixth"
            return "Lead 2 harmony - " + kind + (h.longNotes ? ", long notes" : "")
        }
        if let ha = harmonyStepAnnotation {
            stepAnnotations[ha.bar * 16, default: []].append(GenerationLogEntry(tag: "", description: harmonyDesc(ha)))
        }
        if let fa = finaleStepAnnotation {
            stepAnnotations[fa.bar * 16, default: []].append(GenerationLogEntry(tag: "", description: harmonyDesc(fa)))
        }
        markReturnsToForm(&stepAnnotations, returns: lead1Returns, lead1: trackEvents[kTrackLead1])

        var forced: [String: String] = [:]
        if let r = forceBassRuleID   { forced["Bass"]   = r }
        if let r = forceDrumRuleID   { forced["Drums"]  = r }
        if let r = forcePadsRuleID   { forced["Pads"]   = r }
        // Only persist lead rule if it belongs to Chill — discard stale Motorik/Kosmic IDs
        if let r = forceLeadRuleID, r.hasPrefix("CHL-") { forced["Lead"] = r }
        if let r = forceRhythmRuleID { forced["Rhythm"] = r }
        // The first Chill song forces its audio texture, and a forced texture skips a draw. Not
        // recorded, a replay took that draw and the rest of the song shifted (found 2026-10-16).
        if let r = forceTexRuleID    { forced["Tex"]    = r }

        return SongState(
            frame: frame, structure: structure, tonalMap: tonalMap,
            trackEvents: trackEvents, globalSeed: seed, trackOverrides: [:],
            title: title, form: .singleA, style: .chill,
            percussionStyle: .absent, kosmicProgFamily: .static_drone,
            generationLog: log, stepAnnotations: stepAnnotations,
            chillProgFamily: chillProgFamily,
            chillLeadInstrument: chillLeadInstrument,
            chillLead2Instrument: chillLead2Instrument,
            chillBeatStyle: chillBeatStyle,
            chillBreakdownStyle: chillBreakdownStyle,
            chillSwingFeel: chillSwingFeel,
            chillBluesVariation: bluesVariation,
            chillSohoVariation: sohoVariation,
            chillAudioTexture: chillAudioTexture,
            chillAudioTextureOffset: chillAudioTextureOffset,
            forcedRules: forced,
            keyOverride: keyOverride, tempoOverride: tempoOverride, moodOverride: moodOverride
        )
    }

    // MARK: - Chill breakdown style picker

    private static func pickChillBreakdownStyle(
        beatStyle: ChillBeatStyle, hasBreakdown: Bool, rng: inout SeededRNG
    ) -> ChillBreakdownStyle {
        guard hasBreakdown else { return .bassOstinato }  // no breakdown section — value unused
        // Breakdown style is independent of drum beat style (instruments are set separately).
        // stopTime 25%, bassOstinato 25%, harmonicDrone 25%, groovePocket 25%
        let r = rng.nextDouble()
        if r < 0.25 { return .stopTime }
        if r < 0.50 { return .bassOstinato }
        if r < 0.75 { return .harmonicDrone }
        return .groovePocket
    }

    /// Share of ELIGIBLE Chill Soho songs that take the Remix Break (plan: 20–25%). Eligibility
    /// needs the Latin percussion overlay, tempo above 105 and a drum rule other than Ballad
    /// Half-Time or the reused Brush Kit, which works out to roughly one Soho song in twenty.
    static let sohoRemixShareOfEligible: Double = 0.33

    /// Chill Soho breakdown style, on a derived stream (95) so it is reproducible from the seed.
    /// The Remix Break is only eligible when its pivot exists — the shaker comes with the Latin
    /// percussion overlay — when the tempo can carry four-on-the-floor (at 84 it is sluggish), and
    /// when the kit is one Soho renders itself: Ballad Half-Time is too sparse and the reused Brush
    /// Kit renders base Chill breakdowns. Otherwise the existing styles, weighted as the plan says:
    /// bass ostinato is the best fit, since the bass as a melodic voice is central here.
    private static func pickSohoBreakdownStyle(drumPlan: ChillDrumGenerator.SohoDrumPlan,
                                               tempo: Int, seed: UInt64) -> ChillBreakdownStyle {
        var r = SeededRNG(seed: SeededRNG.trackSeed(globalSeed: seed, trackIndex: 95))
        let eligible = drumPlan.overlay && tempo > 105
            && !ChillDrumGenerator.remixIneligibleRules.contains(drumPlan.ruleID)
        let remixRoll = r.nextDouble()            // drawn either way, so the pick below is stable
        if eligible && remixRoll < sohoRemixShareOfEligible { return .sohoRemix }
        // Stop-time is out: it is base Chill's own gesture and made a Soho break sound like one
        // (Zack, 2026-10-11). Bass ostinato leads because Soho's bass rules carry a break on
        // their own; harmonic drone stays because the Soho texture now answers it with horns;
        // groove pocket stays at Zack's call, with the kit keeping its groove through it.
        // The Duo (2026-10-15) took its 25% mostly from bass ostinato, the break it is closest
        // to — both expose the bass — so the two together still lead at 60%.
        let x = r.nextDouble()
        if x < 0.35 { return .bassOstinato }
        if x < 0.60 { return .sohoDuo }
        if x < 0.82 { return .groovePocket }
        return .harmonicDrone
    }

    // MARK: - Blues chord plan builder

    /// The bars of the groove (A and B) sections, where the groove fixup runs.
    private static func grooveBarSet(_ structure: SongStructure) -> Set<Int> {
        Set(structure.sections.filter { $0.label == .A || $0.label == .B }
            .flatMap { $0.startBar..<($0.startBar + $0.lengthBars) })
    }

    /// Chill Soho chord plan: one measured cycle tiled across the groove sections, one bar per
    /// chord. Cycles come from tools/soho_harmony.py — see "Harmony" in docs/chill-soho-plan.md.
    /// Returns the plan and a log label naming the cycle and the record it was measured from.
    ///
    /// The corpus is almost never triads, so these use the extended ChordTypes. Qualities are
    /// MODE-AWARE so each chord is diatonic where the measured cycle allows it: Mixolydian's I
    /// carries a b7 (so I9, not Imaj9), and Aeolian's bVII has a b7 above it (so bVII9, not
    /// bVIImaj9). Two cycles keep one deliberate borrowed chord, because that IS their sound —
    /// I-V-I-bVII mixes Ionian's V with Mixolydian's bVII. Chill's voicing code snaps any
    /// out-of-scale tone to the nearest scale tone.
    ///
    /// Your Love Is King measured as "Vmaj9 | Imaj9", but the analyser takes the tonic to be
    /// the most frequent bass root, which in a two-chord vamp can be the wrong chord. A maj7 on
    /// V is not diatonic in a major key; read in its true key it is Imaj9 | IVmaj9.
    /// How often the band's structural pulse sounds at each step-position 0..15, as a fraction of
    /// the groove bars.
    ///
    /// Only the kick, snare and rim count, plus the bass. Hats and hand percussion are excluded
    /// deliberately: the Latin grooves run shakers and congas in near-continuous sixteenths, so
    /// counting them makes every position look occupied and hides the shape entirely.
    private static func grooveStepSupport(drums: [MIDIEvent], bass: [MIDIEvent],
                                          bars: Set<Int>) -> [Double] {
        let pulseVoices: Set<UInt8> = [GMDrum.kick.rawValue, GMDrum.snare.rawValue,
                                       GMDrum.sidestick.rawValue]
        var seen = [Set<Int>](repeating: [], count: 16)
        for e in drums where pulseVoices.contains(e.note) && bars.contains(e.stepIndex / 16) {
            seen[e.stepIndex % 16].insert(e.stepIndex / 16)
        }
        for e in bass where bars.contains(e.stepIndex / 16) {
            seen[e.stepIndex % 16].insert(e.stepIndex / 16)
        }
        return (0..<16).map { Double(seen[$0].count) / Double(Swift.max(1, bars.count)) }
    }

    /// Metric strength of each sixteenth of a 4/4 bar, independent of what the band happens to
    /// play. Beat 1 is strongest, beat 3 next, beats 2 and 4 after that, then the off-eighths,
    /// then the sixteenth *before* a beat — an anticipation, which is idiomatic in samba — and
    /// last the sixteenth *after* a beat, the one that reads as dragging.
    ///
    /// This exists because attack density is not metric strength. A samba bass anticipates beat 3
    /// and ties over it, so beat 3 can carry almost no attacks while remaining the second
    /// strongest position in the bar; an earlier version of this fixup read that as a hole and
    /// dragged lead notes off beat 3 onto the anticipation (Zack, 2026-10-13).
    nonisolated static let sixteenthMetricWeight: [Double] = [
        1.00, 0.05, 0.40, 0.25,   // beat 1 · its sixteenth · the "and" · anticipation of beat 2
        0.60, 0.05, 0.40, 0.25,   // beat 2 · …
        0.80, 0.05, 0.40, 0.25,   // beat 3 · …
        0.60, 0.05, 0.40, 0.25,   // beat 4 · …
    ]

    /// Pull lead notes off weak sixteenths the band leaves empty, onto the eighth-note grid.
    ///
    /// The lead generators place notes without consulting the rhythm section, so a line can land
    /// on a sixteenth that is both metrically weak and unplayed — the note then reads as being in
    /// a different time from the band.
    ///
    /// A note moves only when BOTH tests agree it is stranded: its position is metrically weak
    /// (`weakStep` — the odd sixteenths, never a beat and never an off-eighth) AND the band
    /// almost never plays there (`holeThreshold`). The second test is what protects idiomatic
    /// anticipation: when the groove itself anticipates a beat, a lead note on that same
    /// sixteenth is in step with the band and is left where it is.
    ///
    /// The target is the neighbouring eighth-note-grid position with the greater metric weight,
    /// so a late sixteenth falls back onto its beat and a lone anticipation resolves forward onto
    /// the beat it was reaching for.
    ///
    /// Only the onset moves. Pitch, note count and phrase shape are untouched, and the duration
    /// is adjusted so the note still ends where it did. Moves stay inside the bar, because
    /// crossing a barline would put the note over a different chord, and notes held a bar or
    /// longer are left where they are — nudging them by a sixteenth buys no alignment and the
    /// fixed end point would eat the tail.
    /// Tuning for the two groove passes. `.standard` is what both the generation path and the
    /// ⌃G/⌘J test mode use; `.original` is what generation used before 2026-10-14 and exists so
    /// the change stays measurable.
    struct GrooveFixupOptions: Sendable {
        /// Highest metric weight a note may sit on and still be considered stranded. At 0.25 the
        /// sixteenths *before* a beat (anticipations) are eligible; at 0.05 only the sixteenths
        /// *after* one are, so anticipations are never moved.
        ///
        /// ON (0.05) since 2026-10-14. Measured against the six lead tracks of the source records,
        /// it is the only switch that moves Zudio's phrasing CLOSER to them — distance 32.9 to
        /// 30.6 — while halving the intervention, from 15.6% of notes moved to 11.2%. Flush joins
        /// are unchanged at ~90.5%, so it costs nothing in legato.
        ///
        /// NOTE the original rationale was wrong: anticipations are not more idiomatic than
        /// after-beat sixteenths. In the corpus they run 16.8% against 15.3% — near enough equal.
        /// The justification is the corpus distance, not that asymmetry.
        var weakStep: Double = 0.05
        /// When the best target step is already occupied by another lead note, try the other
        /// neighbour instead of abandoning the move.
        var tryAlternateTarget: Bool = false
        /// Also close a two-sixteenth hole when the pass itself opened it by moving a note later.
        ///
        /// ON since 2026-10-14. Measured alone it is the largest gain of any switch for the
        /// smallest footprint: 2.2% of notes touched, flush joins 86.0% -> 88.8%, with overlaps
        /// and same-pitch cuts unchanged. Flush joins are what make a line sound fluid.
        var closeHolesOpenedByMoves: Bool = true
        /// Rank a target the band actually plays above a metrically stronger one it ignores.
        var preferPlayedTargets: Bool = false
        /// Resolve a note still sounding when a later note of the SAME pitch starts.
        ///
        /// ON since 2026-10-14, and NOT the blanket overlap-trimming that was tried and rejected.
        /// That removed every overlap; this removes only the ones the sampler cannot play — it
        /// has one voice per pitch, so the first note's note-off lands after the second's
        /// note-on and cuts it short. Measured alone: 372 such cuts go to zero while 443 of the
        /// 814 overlaps survive, every one of them between different pitches, so the overlap
        /// character is untouched.
        var trimSamePitchCollisions: Bool = true
        /// How far a note runs PAST the next onset when the pass joins them, in sixteenths.
        ///
        /// A sampler cannot slur: `stopNote` fires the sample's release, so a note ending exactly
        /// where the next begins puts a small articulated seam on every join and the line stops
        /// reading as one phrase. A brief overlap is what sounds like legato on a flute or a sax
        /// (Zack, 2026-10-14, by ear — the measurements could not have shown this).
        ///
        /// The corpus agrees: consecutive notes overlap 15% of the time on Half a Minute's flute
        /// and 25% on Do It Again's jazz guitar. 0 restores strict flush joins.
        var legatoOverlapSteps: Int = 0

        static let standard = GrooveFixupOptions()
        /// Pre-2026-10-14 behaviour, kept as the baseline for A/B measurement.
        /// The five refinements measured on 2026-10-14. Kept for A/B; NOT the default, because
        /// by ear they lost the fluidity of the shipped build.
        static let refined = GrooveFixupOptions(weakStep: 0.05, tryAlternateTarget: true,
                                                closeHolesOpenedByMoves: true,
                                                preferPlayedTargets: true,
                                                trimSamePitchCollisions: true,
                                                legatoOverlapSteps: 1)
    }

    private static func fixupLeadsToGroove(_ events: [MIDIEvent], support: [Double],
                                               bars: Set<Int>,
                                               options: GrooveFixupOptions = .standard,
                                               holeThreshold: Double = 0.15,
                                               eighthGrid: Double = 0.40)
    -> (events: [MIDIEvent], movedLater: Set<Int>, movedEarlier: Set<Int>) {
        var taken = Set(events.map(\.stepIndex))
        var movedLater = Set<Int>(), movedEarlier = Set<Int>()
        var out: [MIDIEvent] = []
        out.reserveCapacity(events.count)
        let weight = sixteenthMetricWeight
        for e in events {
            let bar = e.stepIndex / 16, step = e.stepIndex % 16
            guard e.durationSteps < 16, bars.contains(bar),
                  weight[step] <= options.weakStep, support[step] < holeThreshold
            else { out.append(e); continue }
            // Strongest neighbour wins; on a tie the earlier one, because arriving ahead of the
            // beat is the idiom here and dragging onto it from behind is not.
            // Rank the two neighbours. Metric strength leads, but with `preferPlayedTargets`
            // a step the band never articulates is demoted below one it does: beat 2 is the
            // stronger position in theory, yet in a Latin bar where the accent is on the "and"
            // of 2 it can be all but silent, and moving a note onto silence buys little.
            let candidates = [step - 1, step + 1]
                .filter { $0 >= 0 && $0 < 16 && weight[$0] >= eighthGrid }
                .sorted {
                    if options.preferPlayedTargets {
                        let a = support[$0] >= holeThreshold, b = support[$1] >= holeThreshold
                        if a != b { return a }
                    }
                    return weight[$0] != weight[$1] ? weight[$0] > weight[$1]
                        : (support[$0] != support[$1] ? support[$0] > support[$1] : $0 < $1)
                }
            // A target already holding a lead note is no use. Without `tryAlternateTarget` the
            // move is abandoned outright, which strands notes whose preferred beat happens to be
            // occupied — measured at ~14% of one song's Lead 1 onsets.
            let usable = options.tryAlternateTarget ? candidates : Array(candidates.prefix(1))
            guard let target = usable.first(where: { !taken.contains(bar * 16 + $0) })
            else { out.append(e); continue }
            let moved = bar * 16 + target
            taken.remove(e.stepIndex)
            taken.insert(moved)
            if target > step { movedLater.insert(moved) } else { movedEarlier.insert(moved) }
            let newDur = Swift.max(1, e.durationSteps - (target - step))
            out.append(MIDIEvent(stepIndex: moved, note: e.note,
                                 velocity: e.velocity, durationSteps: newDur))
        }
        return (out.sorted { $0.stepIndex < $1.stepIndex }, movedLater, movedEarlier)
    }

    /// End a note where the next note of the SAME pitch begins.
    ///
    /// Overlap between different pitches is wanted — it is what reads as legato on a flute or a
    /// sax, and the corpus leads do it 15–25% of the time. Overlap on the same pitch is not: the
    /// sampler has one voice per pitch, so the first note's note-off lands after the second's
    /// note-on and cuts the new note short. Audible as notes that randomly vanish.
    ///
    /// The magnet creates these by moving one note later (keeping its end) and the next earlier.
    /// Measured at 543 collisions across 200 songs once blanket overlap-trimming was switched
    /// off, so this runs unconditionally rather than behind an option (Zack, 2026-10-14).
    private static func trimSamePitchOverlaps(_ events: [MIDIEvent]) -> [MIDIEvent] {
        let sorted = events.sorted { $0.stepIndex < $1.stepIndex }
        // index -> onset of the FIRST later note of the same pitch that starts while this one is
        // still sounding. Anything at or past this note's end cannot collide, so the scan stops
        // there; taking a later match instead of the first would trim to the wrong point.
        var collidesAt: [Int: Int] = [:]
        for (i, e) in sorted.enumerated() {
            let end = e.stepIndex + e.durationSteps
            var j = i + 1
            while j < sorted.count {
                let o = sorted[j]
                if o.stepIndex >= end { break }
                if o.stepIndex > e.stepIndex, o.note == e.note { collidesAt[i] = o.stepIndex; break }
                j += 1
            }
        }
        return sorted.enumerated().map { i, e in
            guard let next = collidesAt[i] else { return e }
            return MIDIEvent(stepIndex: e.stepIndex, note: e.note, velocity: e.velocity,
                             durationSteps: Swift.max(1, next - e.stepIndex))
        }
    }

    /// The groove fixup for one track: move, join, then resolve same-pitch collisions.
    ///
    /// The single place the three passes are sequenced. Generation, `regenerateTrack` and
    /// `applyGrooveFixup` all call this. They used to each spell the sequence out, and twice the
    /// copies drifted — once when a default parameter on the join outranked the options struct,
    /// and once when two switches reached the ⌘J path but not generation (2026-10-14).
    private static func grooveFixup(_ events: [MIDIEvent], support: [Double], bars: Set<Int>,
                                    options: GrooveFixupOptions = .standard) -> [MIDIEvent] {
        let pass = fixupLeadsToGroove(events, support: support, bars: bars, options: options)
        let joined = smoothLeadArticulation(
            pass.events, overlapSteps: options.legatoOverlapSteps,
            closeTwoStepHolesAt: options.closeHolesOpenedByMoves ? pass.movedLater : [])
        return options.trimSamePitchCollisions ? trimSamePitchOverlaps(joined) : joined
    }

    /// Applies the groove passes to Lead 1 and Lead 2 of `state`, **ignoring the Latin gate**,
    /// and returns the new state with a one-line summary in the generation log's format.
    ///
    /// `generateChill` runs the passes itself behind its gate; this is the ungated entry point,
    /// used by the ⌃G/⌘J test mode and by anything that later widens that gate. The pulse is read
    /// from whatever drums and bass the state carries, so a song with neither simply produces an
    /// all-zero support vector and no changes.
    ///
    /// Order matters: move, then join, then resolve same-pitch collisions — the last step runs
    /// after the join so it also catches anything the join itself could create.
    ///
    /// The passes are idempotent, so applying this to an already-fixed song reports no changes
    /// rather than moving anything twice.
    nonisolated static func applyGrooveFixup(to state: SongState,
                                            options: GrooveFixupOptions = .standard)
    -> (state: SongState, summary: String) {
        let grooveBars = grooveBarSet(state.structure)
        let pulse = grooveStepSupport(drums: state.trackEvents[kTrackDrums],
                                      bass: state.trackEvents[kTrackBass], bars: grooveBars)
        var updated = state
        var parts: [String] = []
        var changed = 0
        for (label, lead) in [("L1", kTrackLead1), ("L2", kTrackLead2)] {
            let before = updated.trackEvents[lead]
            guard !before.isEmpty else { parts.append("\(label): N/A"); continue }
            let events = grooveFixup(before, support: pulse, bars: grooveBars, options: options)
            updated = updated.replacingEvents(events, forTrack: lead)
            let n = adjustedNoteCount(before: before, after: events)
            changed += n
            parts.append("\(label): \(n)/\(before.count)")
        }
        guard changed > 0 else { return (updated, "No changes!") }
        return (updated, parts.joined(separator: ", ") + " fixes")
    }

    /// How many of a track's notes the groove passes actually changed — an onset moved, a
    /// duration lengthened, or both. Counted by comparing the finished events against the
    /// originals rather than by tallying inside each pass, so a note that was both moved and
    /// joined counts once and the number means "notes that came out different".
    private static func adjustedNoteCount(before: [MIDIEvent], after: [MIDIEvent]) -> Int {
        var remaining: [[Int]: Int] = [:]
        for e in before { remaining[[e.stepIndex, Int(e.note), e.durationSteps], default: 0] += 1 }
        var changed = 0
        for e in after {
            let key = [e.stepIndex, Int(e.note), e.durationSteps]
            if let n = remaining[key], n > 0 { remaining[key] = n - 1 } else { changed += 1 }
        }
        return changed
    }

    /// Public face of `adjustedNoteCount`, for the ⌃G/⌘J test mode's log row.
    nonisolated static func differingNoteCount(before: [MIDIEvent], after: [MIDIEvent]) -> Int {
        adjustedNoteCount(before: before, after: after)
    }

    /// Close the single-sixteenth holes inside a phrase, so the line is played rather than tapped.
    ///
    /// Measured on the Latin corpus — Smooth Operator's alto sax, Do It Again's organ and jazz
    /// guitar, Half a Minute's flute and bari sax — a note inside a phrase ends exactly where the
    /// next one begins 51–92% of the time, and for the horns and the organ 79–92%. Zudio's Latin
    /// leads managed 60%; almost all of the remainder were holes of one sixteenth, long enough to
    /// clip the note and too short to hear as a rest. That is what made the solos choppy
    /// (Zack, 2026-10-13).
    ///
    /// Only a one-step hole is closed, and only between notes less than an eighth-note-and-a-half
    /// apart. A gap of two sixteenths or more is a rest the generator meant, and a wider spacing
    /// is a phrase boundary; both are left alone. Nothing moves and nothing is added — a note
    /// only grows to meet the attack that follows it, so it can never sound over a new chord.
    private static func smoothLeadArticulation(_ events: [MIDIEvent],
                                               maxSpacing: Int = 8,
                                               // No default overlap: a default here silently
                                               // outranked GrooveFixupOptions for the generation
                                               // and regen paths, which call this positionally.
                                               overlapSteps: Int = 0,
                                               closeTwoStepHolesAt: Set<Int> = []) -> [MIDIEvent] {
        let sorted = events.sorted { $0.stepIndex < $1.stepIndex }
        let onsets = Array(Set(sorted.map(\.stepIndex))).sorted()
        var nextOnset: [Int: Int] = [:]
        for (a, b) in zip(onsets, onsets.dropFirst()) { nextOnset[a] = b }
        // Pitches starting at each onset. A note may only run past the next onset when that
        // onset is a DIFFERENT pitch: the sampler has one voice per pitch, so a note-off landing
        // after a re-attack of the same note would cut the new one short.
        var pitchesAt: [Int: Set<UInt8>] = [:]
        for e in sorted { pitchesAt[e.stepIndex, default: []].insert(e.note) }

        return sorted.map { e in
            guard let next = nextOnset[e.stepIndex], next - e.stepIndex <= maxSpacing
            else { return e }
            let hole = next - (e.stepIndex + e.durationSteps)
            // A hole of two is normally a rest the generator meant. The exception is one the
            // magnet opened itself by pushing `next` a sixteenth later, which is an artefact
            // rather than an intention.
            let joins = hole == 1 || (hole == 2 && closeTwoStepHolesAt.contains(next))
            guard joins || hole == 0 else { return e }
            let samePitchNext = pitchesAt[next]?.contains(e.note) ?? false
            let overlap = samePitchNext ? 0 : overlapSteps
            guard hole + overlap > 0 else { return e }
            return MIDIEvent(stepIndex: e.stepIndex, note: e.note, velocity: e.velocity,
                             durationSteps: e.durationSteps + hole + overlap)
        }
    }

    private static func buildSohoChordPlan(frame: GlobalMusicalFrame, structure: SongStructure,
                                           remix: Bool = false, drone: Bool = false, duo: Bool = false,
                                           rng: inout SeededRNG)
    -> (windows: [ChordWindow], label: String, turnaround: Bool) {
        let key = frame.key, mode = frame.mode
        let minorModes: Set<Mode> = [.Dorian, .Aeolian, .Phrygian, .HarmonicMinor, .MinorPentatonic]
        let tonicMaj: ChordType  = mode == .Mixolydian ? .dom9 : .maj9   // Mixolydian I has a b7
        let flatSeven: ChordType = mode == .Aeolian    ? .dom9 : .maj9   // Aeolian bVII has a b7 above

        typealias Cycle = (name: String, chords: [(String, ChordType)], weight: Double)
        let minorCycles: [Cycle] = [
            ("Smooth Operator", [("1", .min9), ("b7", flatSeven)],                         0.40),
            ("Cherish the Day", [("1", .min7), ("5", .min7)],                              0.35),
            ("Do It Again",     [("1", .min9), ("1", .min9), ("1", .min9), ("5", .min7)],  0.25),
        ]
        let majorCycles: [Cycle] = [
            ("Avalon",                 [("1", tonicMaj), ("4", .maj6)],                         0.30),
            ("Your Love Is King",      [("1", tonicMaj), ("4", .maj9)],                         0.25),
            ("You're the Best Thing",  [("1", .major), ("5", .major), ("1", .major), ("b7", .major)], 0.30),
            ("More Than This",         [("1", .maj6), ("3", .min7), ("2", .min7), ("5", .power)], 0.15),
        ]
        let pool = minorModes.contains(mode) ? minorCycles : majorCycles
        let pick = pool[rng.weightedPick(pool.map { $0.weight })]
        let cycle = pick.chords
        // The B section gets its own cycle from the same pool, so the two halves of the song
        // move differently — one vamp for 60–100 bars was the substyle's weakest point.
        // Renormalised: `weightedPick` expects weights summing to 1, and without the A cycle's
        // share the leftover fell to the last cycle in the list (Do It Again took 65% of minor B
        // sections after Smooth Operator, not 42%; fixed 2026-10-16).
        let others = pool.filter { $0.name != pick.name }
        let othersTotal = others.reduce(0) { $0 + $1.weight }
        let bCycle = others[rng.weightedPick(others.map { $0.weight / othersTotal })].chords
        let hasB = structure.sections.contains { $0.label == .B }

        // Turnaround: four bars of chord detour inside the groove — two chords stepping up and
        // back, then the resolution — while the band plays on. Measured in Your Love Is King
        // (IIm9 – IIIm7 – IIm9 – IVmaj9 back to Imaj9 in the reading used here) at phrase ends
        // roughly 10–16 bars apart. Per song: at the end of every 16-bar phrase (60%) or only
        // at the end of each section (40%), so not every song turns around on the same clock.
        let turnaroundEveryPhrase = rng.nextDouble() < 0.60
        let turnaround = sohoTurnaround(mode: mode, tonicType: cycle[0].1,
                                        bright: rng.nextDouble() < 0.50)

        let roman: [String: String] = ["1": "I", "b2": "bII", "2": "II", "b3": "bIII", "3": "III",
                                       "4": "IV", "#4": "#IV", "5": "V", "b6": "bVI", "6": "VI",
                                       "b7": "bVII", "7": "VII"]
        // The chords alone, without the record they were measured from. A chord held for more
        // than one bar is marked "×n" — the modal cycle (Im9 for three bars, then Vm7) would
        // otherwise read exactly like the one-bar Im7 – Vm7 alternation. `pick.name` is kept in
        // the table above as provenance for tuning, not for display.
        func describe(_ chords: [(String, ChordType)]) -> String {
            var runs: [(chord: String, bars: Int)] = []
            for (deg, type) in chords {
                let c = (roman[deg] ?? deg) + chordTypeSuffix(type)
                if runs.last?.chord == c { runs[runs.count - 1].bars += 1 } else { runs.append((c, 1)) }
            }
            return runs.map { $0.bars > 1 ? "\($0.chord) ×\($0.bars)" : $0.chord }.joined(separator: " – ")
        }
        // The Chords line gives the A cycle and nothing else — key, mode, chords. Everything
        // structural (a B section, its cycle, the turnaround, the breakdown) belongs on the Form
        // line, and both stay short (Zack, 2026-10-11).
        let label = describe(cycle)
        _ = hasB

        func window(_ start: Int, _ len: Int, _ root: String, _ type: ChordType) -> ChordWindow {
            let (ct, st, at) = NotePoolBuilder.build(chordRootDegree: root, chordType: type, key: key, mode: mode)
            return ChordWindow(startBar: start, lengthBars: len, chordRoot: root, chordType: type,
                               chordTones: ct, scaleTensions: st, avoidTones: at)
        }

        var windows: [ChordWindow] = []
        let tonicType = cycle[0].1
        for section in structure.sections {
            let s = section.startBar, e = s + section.lengthBars
            switch section.label {
            case .bridge where remix || duo:
                // Remix Break: the song's own cycle carries on at two bars per chord. Twelve to
                // sixteen bars on one unresolved sus4 would stall; EBTG's "Missing" remix keeps its
                // chord cycle through the house section. The Duo takes the same: a comp with one
                // held chord for eight bars has nothing to say to the bass.
                var i = 0
                var bar = s
                while bar < e {
                    let (root, type) = cycle[i % cycle.count]
                    let len = Swift.min(2, e - bar)
                    windows.append(window(bar, len, root, type))
                    bar += len; i += 1
                }
            case .bridge where drone && section.lengthBars >= 4:
                // The Harmonic Drone used to be four bars of one unresolved Isus4, which is why
                // it sat still (Zack, 2026-10-12). It now moves once, halfway: the suspension
                // either resolves onto the tonic, lifts to IV, or steps to bVII and comes back
                // unresolved into the re-entry. Two bars each, so the section is no busier.
                let half = section.lengthBars / 2
                windows.append(window(s, half, "1", .sus4))
                switch rng.weightedPick([0.40, 0.35, 0.25]) {
                case 0:
                    windows.append(window(s + half, section.lengthBars - half, "1", tonicType))
                case 1:
                    windows.append(window(s + half, section.lengthBars - half, "4",
                                          minorModes.contains(mode) ? .min9 : .maj9))
                default:
                    let step = Swift.max(1, (section.lengthBars - half) / 2)
                    windows.append(window(s + half, step, "b7", flatSeven))
                    windows.append(window(s + half + step, section.lengthBars - half - step,
                                          "1", .sus4))
                }
            case .bridge:
                windows.append(window(s, section.lengthBars, "1", .sus4))
            case .intro, .outro:
                windows.append(window(s, section.lengthBars, "1", tonicType))
            default:
                // Tile the section's cycle in 16-bar phrases, each opening on the tonic. A phrase
                // of 8 bars or more ends on the turnaround when this song turns around every
                // phrase; otherwise only the section's last phrase does. A remainder under 8 bars
                // joins the phrase before it, so the section's last phrase is never too short to
                // turn around.
                let sectionCycle = section.label == .B ? bCycle : cycle
                var phraseStart = s
                while phraseStart < e {
                    let phraseEnd = e - phraseStart < 24 ? e : phraseStart + 16
                    let turns = phraseEnd - phraseStart >= 8 && (turnaroundEveryPhrase || phraseEnd == e)
                    var i = 0
                    for bar in phraseStart..<phraseEnd {
                        if turns && bar >= phraseEnd - 4 {
                            let (root, type) = turnaround[bar - (phraseEnd - 4)]
                            windows.append(window(bar, 1, root, type))
                        } else {
                            let (root, type) = sectionCycle[i % sectionCycle.count]
                            windows.append(window(bar, 1, root, type))
                            i += 1
                        }
                    }
                    phraseStart = phraseEnd
                }
            }
        }
        // Whether any section was long enough to end on the turnaround — the Form line says so.
        let turnaroundRoots = Set(turnaround.map(\.0))
        let placed = windows.contains { w in
            guard let sec = structure.section(atBar: w.startBar) else { return false }
            return (sec.label == .A || sec.label == .B) && w.startBar >= sec.endBar - 4
                && turnaroundRoots.contains(w.chordRoot) && !cycle.contains { $0.0 == w.chordRoot }
        }
        _ = turnaroundEveryPhrase   // affects placement above, not the label
        return (windows, label, placed)
    }

    /// The four-bar Chill Soho turnaround, one chord a bar, with every chord diatonic to the mode
    /// so nothing in it needs snapping. Major keys use the measured shape from Your Love Is King;
    /// minor keys mirror it — up a step and back, then home — which is extrapolated, not measured.
    ///
    /// - Ionian:     IIm9 – IIIm7 – IIm9 – IVmaj9   (measured)
    /// - Mixolydian: IIm9 – Vm7 – IIm9 – IVmaj9     (III is half-diminished in Mixolydian)
    /// - Dorian:     IV9 – Vm7 – IV9 – Im           (IV is a dominant chord in Dorian)
    /// - Aeolian:    IVm9 – Vm7 – IVm9 – Im
    ///
    /// The middle chord is a seventh, not a ninth, as measured: in Ionian the 9th of III is a
    /// flat ninth, outside the scale.
    static func sohoTurnaround(mode: Mode, tonicType: ChordType,
                               bright: Bool = false) -> [(String, ChordType)] {
        switch mode {
        // The measured major turnaround is three minor chords out of four. The bright alternative
        // is a plain cadence with no minor chord in it: IV – V – I – V in Ionian, and in
        // Mixolydian the same shape with the flat seventh standing in for the minor v. Each song
        // takes one or the other, 50/50. (Kept when the mode weights were reverted.)
        case .Ionian:
            return bright
                ? [("4", .maj9), ("5", .dom9), ("1", .maj9), ("5", .dom9)]
                : [("2", .min9), ("3", .min7), ("2", .min9), ("4", .maj9)]
        case .Mixolydian:
            return bright
                ? [("4", .maj9), ("b7", .maj9), ("1", .dom9), ("b7", .maj9)]
                : [("2", .min9), ("5", .min7), ("2", .min9), ("4", .maj9)]
        case .Dorian:
            return [("4", .dom9), ("5", .min7), ("4", .dom9), ("1", tonicType)]
        default:
            return [("4", .min9), ("5", .min7), ("4", .min9), ("1", tonicType)]
        }
    }

    /// The four Chill Blues chorus devices (docs/chill-chords-plan.md, item 4). Each changes
    /// chords inside the 16-bar form only; the seams at positions 8, 12 and 15 stay put.
    enum BluesChorusDevice: Int, CaseIterable {
        case quickChange, dorianIV7, modalTurn, suspendedTurnaround

        var name: String {
            switch self {
            case .quickChange:         return "quick change"
            case .dorianIV7:           return "Dorian IV7"
            case .modalTurn:           return "modal turn"
            case .suspendedTurnaround: return "sus turnaround"
            }
        }
    }

    /// One chorus of the Chill Blues form, one chord per form position (0–15). Every chord is
    /// diatonic to Dorian, so Pads and Rhythm voice it as named and nothing is snapped. The plain
    /// form: Im7 ×8, IV7sus4 ×2, Im7 ×2, Vm7, IV7sus4, Im7 ×2. The minor blues's IVm7 and V7
    /// each have a note outside Dorian; snapped to the scale they sounded as a different chord
    /// in each key (Zack, 2026-11-12), so the IV is a suspended IV and the V a minor v.
    /// - Quick change: position 1 goes to the IV chord and back in position 2.
    /// - Dorian IV7: the IV bars (8, 9, 13, and 1 with a quick change) play IV7, the brighter
    ///   Dorian subdominant of soul-jazz organ blues; the sus resolves to the major third.
    /// - Modal turn: positions 12 and 13 play bVIImaj7 – IV7 in place of Vm7 – IV7sus4.
    /// - Suspended turnaround: positions 14 and 15 play IIm7 – V7sus4 back to Im7.
    static func bluesChorus(_ devices: Set<BluesChorusDevice>) -> [(String, ChordType)] {
        let iv: (String, ChordType) = devices.contains(.dorianIV7) ? ("4", .dom7) : ("4", .sus4)
        var form: [(String, ChordType)] = Array(repeating: ("1", .min7), count: 16)
        form[8] = iv; form[9] = iv
        form[12] = ("5", .min7)
        form[13] = iv
        if devices.contains(.quickChange) { form[1] = iv }
        if devices.contains(.modalTurn) {
            form[12] = ("b7", .maj7)
            form[13] = ("4", .dom7)
        }
        if devices.contains(.suspendedTurnaround) {
            form[14] = ("2", .min7)
            form[15] = ("5", .sus4)
        }
        return form
    }

    /// Tiles the 16-bar blues cycle across all song sections.
    /// Groove sections get the full cycle (Im7×8, IVm7×2, Im7×2, V7×1, IVm7×1, Im7×2).
    /// Intro and outro use Im7 throughout. Breakdown uses sus4 (single window); the Blues form
    /// has no breakdown section, so that case is defensive only.
    ///
    /// Chorus to chorus: a quick-change song (30%) plays the quick change in every chorus, the
    /// first included, as a band does once it has chosen the form (Zack, 2026-11-12). Otherwise
    /// the first chorus is plain; each song takes two of the other three devices as its
    /// vocabulary, and every later chorus plays each of them at 60%.
    /// Returns the windows and, for the Chords line, the devices the song actually played.
    private static func buildBluesChordPlan(frame: GlobalMusicalFrame,
                                             structure: SongStructure,
                                             rng: inout SeededRNG) -> ([ChordWindow], String?) {
        let key  = frame.key
        let mode = frame.mode   // always Dorian for blues
        var windows: [ChordWindow] = []

        let quickChange = rng.nextDouble() < 0.30
        var pool: [BluesChorusDevice] = [.dorianIV7, .modalTurn, .suspendedTurnaround]
        let first = pool.remove(at: rng.nextInt(upperBound: pool.count))
        let second = pool.remove(at: rng.nextInt(upperBound: pool.count))
        let vocabulary = ((quickChange ? [.quickChange] : []) + [first, second])
            .sorted { $0.rawValue < $1.rawValue }
        var played = Set<BluesChorusDevice>()
        var firstChorus = true

        for section in structure.sections {
            let s = section.startBar
            let e = s + section.lengthBars

            switch section.label {
            case .bridge:
                // Breakdown: single Im7 sus4 window
                let (ct, st, at) = NotePoolBuilder.build(chordRootDegree: "1", chordType: .sus4,
                                                          key: key, mode: mode)
                windows.append(ChordWindow(startBar: s, lengthBars: section.lengthBars,
                                           chordRoot: "1", chordType: .sus4,
                                           chordTones: ct, scaleTensions: st, avoidTones: at))
            case .intro, .outro:
                // Intro/outro: Im7 for the whole section
                let (ct, st, at) = NotePoolBuilder.build(chordRootDegree: "1", chordType: .min7,
                                                          key: key, mode: mode)
                windows.append(ChordWindow(startBar: s, lengthBars: section.lengthBars,
                                           chordRoot: "1", chordType: .min7,
                                           chordTones: ct, scaleTensions: st, avoidTones: at))
            default:
                // Groove sections: tile the 16-bar blues cycle, partial cycles allowed. Each
                // section keeps its own form clock from its first bar, as the bass and leads do.
                var chorusStart = s
                while chorusStart < e {
                    var devices = Set<BluesChorusDevice>(quickChange ? [.quickChange] : [])
                    if !firstChorus {
                        for d in vocabulary where d != .quickChange && rng.nextDouble() < 0.60 {
                            devices.insert(d)
                        }
                    }
                    firstChorus = false
                    let form = bluesChorus(devices)
                    let chorusEnd = Swift.min(e, chorusStart + 16)
                    // Count a device as played only if a bar it changes falls inside the song.
                    let plain = bluesChorus([])
                    for d in devices where (0..<(chorusEnd - chorusStart)).contains(where: { p in
                        let solo = bluesChorus([d])
                        return solo[p].0 != plain[p].0 || solo[p].1 != plain[p].1
                    }) { played.insert(d) }
                    // Consecutive equal positions merge into one window.
                    var bar = chorusStart
                    while bar < chorusEnd {
                        let (root, type_) = form[bar - chorusStart]
                        var end = bar + 1
                        while end < chorusEnd && form[end - chorusStart] == form[bar - chorusStart] { end += 1 }
                        let (ct, st, at) = NotePoolBuilder.build(chordRootDegree: root, chordType: type_,
                                                                  key: key, mode: mode)
                        windows.append(ChordWindow(startBar: bar, lengthBars: end - bar,
                                                   chordRoot: root, chordType: type_,
                                                   chordTones: ct, scaleTensions: st, avoidTones: at))
                        bar = end
                    }
                    chorusStart = chorusEnd
                }
            }
        }
        let names = vocabulary.filter { played.contains($0) }.map(\.name)
        return (windows, names.isEmpty ? nil : names.joined(separator: ", "))
    }

    // MARK: - Chill log builder

    private static func buildChillLog(
        title: String,
        frame: GlobalMusicalFrame,
        structure: SongStructure,
        chillProgFamily: ChillProgressionFamily,
        chillLeadInstrument: ChillLeadInstrument,
        chillBeatStyle: ChillBeatStyle,
        chillBreakdownStyle: ChillBreakdownStyle,
        chillSwingFeel: Bool,
        bluesVariation: Bool,
        blueNoteName: String? = nil,   // non-nil when Lead 1 plays the b5; only presence is logged
        sohoVariation: Bool = false,
        sohoCycleLabel: String? = nil,
        sohoHasTurnaround: Bool = false,
        chordMotionLabel: String? = nil,
        sohoTexRules: Set<String> = [],
        chillAudioTexture: String?,
        drumRules: Set<String>,
        bassRules: Set<String>,
        padRules: Set<String>,
        lead1Rules: Set<String>,
        lead2Rules: Set<String>,
        rhythmRules: Set<String>,
        drumFillBars: [Int]
    ) -> [GenerationLogEntry] {
        var log: [GenerationLogEntry] = []
        log.append(GenerationLogEntry(tag: "SONG",  description: title, isTitle: true))
        let styleName = bluesVariation ? "Chill Blues" : (sohoVariation ? "Chill Soho" : "Chill")
        log.append(GenerationLogEntry(tag: "Style", description: "\(styleName) – \(frame.tempo) bpm"))

        // Form — simple label matching the style of other generators
        let hasBreakdown = structure.sections.contains { $0.label == .bridge }
        let breakdownLabel: String
        switch chillBreakdownStyle {
        case .stopTime:      breakdownLabel = "stop-time"
        case .bassOstinato:  breakdownLabel = "bass ostinato"
        case .harmonicDrone: breakdownLabel = "harmonic drone"
        case .groovePocket:  breakdownLabel = "groove pocket"
        case .sohoRemix:     breakdownLabel = "remix break"
        case .sohoDuo:       breakdownLabel = "duo"
        }
        let hasHarmony = lead2Rules.contains { $0.hasPrefix("CHL-LD2-HARM-") || $0.hasPrefix("CHL-LD2-UNIS-") }
        let harmonyTag = hasHarmony ? " - harmony" : ""
        let formDesc: String
        if bluesVariation {
            formDesc = "16-bar blues I-IV-V\(harmonyTag)"
        } else if sohoVariation {
            // Short, but specific about what the song actually contains: the groove, which
            // sections are present, the kind of break, and whether it turns around.
            let groove = chillBeatStyle == .sohoLatin ? "Latin" : "Soul"
            var parts = ["\(groove) groove"]
            parts.append(structure.sections.contains { $0.label == .B } ? "A/B" : "A")
            if hasBreakdown {
                let bars = structure.sections.first { $0.label == .bridge }?.lengthBars ?? 0
                parts.append("\(breakdownLabel) \(bars)")
            }
            formDesc = parts.joined(separator: " - ") + harmonyTag
        } else {
            // The St Germain beat (drums CHL-DRUM-004, bass CHL-BASS-007) names the form whatever
            // the lead plays, as Soho names its Latin and Soul grooves.
            let groove = chillBeatStyle == .stGermain ? "St Germain Groove" : "Groove"
            formDesc = hasBreakdown ? "\(groove) - breakdown\(harmonyTag)" : "\(groove)\(harmonyTag)"
        }
        log.append(GenerationLogEntry(tag: "Form", description: formDesc))

        // Chords — key/mode + family
        let familyLabel: String
        switch chillProgFamily {
        case .static_groove:      familyLabel = "Static groove"
        case .two_chord_pendulum: familyLabel = "2 chord pendulum"
        case .minor_blues:        familyLabel = frame.mode == .Ionian || frame.mode == .Mixolydian
                                                ? "Major blues" : "Minor blues"
        case .modal_drift:        familyLabel = "Modal drift"
        case .walk_down:          familyLabel = "Walk-down"
        case .relative_lift:      familyLabel = frame.mode == .Ionian || frame.mode == .Mixolydian
                                                ? "Relative turn" : "Relative lift"
        }
        // Soho bypasses chordsDescription's truncation: that shortens base-Chill family names by
        // cutting at tokens like " bVII", which cut "Im9 – bVII9 (Smooth Operator)" to "Im9 –".
        let chordsLine: String
        if let soho = sohoCycleLabel {
            let keyMode = chordsDescription(key: frame.key, mode: frame.mode, familyLabel: "")
                .trimmingCharacters(in: .whitespaces)
            chordsLine = "\(keyMode) \(soho)"
        } else {
            // Chill Blues has its own form, not a base family (the line used to print whichever
            // base family the frame drew). The 3.0 motion follows: base Chill's B section and
            // turnaround, or the Blues chorus devices the song played.
            chordsLine = chordsDescription(key: frame.key, mode: frame.mode,
                                           familyLabel: bluesVariation ? "blues" : familyLabel)
                + (chordMotionLabel.map { " \($0)" } ?? "")   // no " - " (Zack, 2026-11-12)
                + (blueNoteName.map { _ in " - blues scale" } ?? "")
        }
        log.append(GenerationLogEntry(tag: "Chords", description: chordsLine))

        // Texture: Chill Soho is MIDI (one CHL-TEXT rule); base Chill and Blues are audio.
        if sohoVariation {
            for ruleID in sohoTexRules.sorted() {
                log.append(GenerationLogEntry(tag: ruleID, description: chillRuleDescription(ruleID)))
            }
        } else if let texName = chillAudioTexture {
            // The picker's own name, so the log matches it ("another-pub" used to print raw).
            let textureDesc = AppState.chillTextureDisplayName(texName)
            log.append(GenerationLogEntry(tag: "Texture", description: textureDesc))
        } else {
            log.append(GenerationLogEntry(tag: "CHL-TEXT-000", description: "No texture"))
        }

        // Per-track rules with descriptions
        // CHL-BLUES-IVV-* are internal data carriers — they surface as bar-level "Blues" annotations
        // in buildStepAnnotations, not as standalone rule entries.
        let displayRules = drumRules.union(bassRules).union(padRules)
                            .union(lead1Rules).union(lead2Rules).union(rhythmRules)
                            .filter { !$0.hasPrefix("CHL-BLUES-IVV-")
                                   && !$0.hasPrefix("CHL-LD2-HARM-")   // shown at playback via step annotations
                                   && !$0.hasPrefix("CHL-LD2-UNIS-") }
        for ruleID in displayRules.sorted() {
            if ruleID.hasPrefix("CHL-LD2-HARM-") || ruleID.hasPrefix("CHL-LD2-UNIS-") {
                let barStr = ruleID.components(separatedBy: "-").last ?? "?"
                log.append(GenerationLogEntry(tag: "Bar \(barStr)", description: chillRuleDescription(ruleID)))
            } else {
                log.append(GenerationLogEntry(tag: ruleID, description: chillRuleDescription(ruleID)))
            }
        }

        return log
    }

    /// Short comping-mode names for the "Rhythm switch to X" log line — drops the descriptive
    /// suffix used elsewhere (e.g. "Bosa Moon" not "Bosa Moon broken chord") so the line stays short.
    private static func chillRhythmShortName(_ ruleID: String) -> String {
        switch ruleID {
        case "CHL-RHY-001": return "St Germain"
        case "CHL-RHY-002": return "Moby Backbeat"
        case "CHL-RHY-003": return "Bosa Moon"
        case "CHL-RHY-004": return "Acid Jazz"
        case "CHL-RHY-005": return "Chord Hold"
        case "CHL-RHY-006": return "Downbeat Pulse"
        default:            return chillRuleDescription(ruleID)
        }
    }

    private static func chillRuleDescription(_ ruleID: String) -> String {
        if ruleID.hasPrefix("CHL-LD2-HARM-") { return "Lead 2 harmony" }
        if ruleID.hasPrefix("CHL-LD2-UNIS-") { return "Lead 2 unison" }
        switch ruleID {
        case "CHL-DRUM-001": return "Moby minimal syncopated"
        case "CHL-DRUM-002": return "Neo soul ghost note groove"
        case "CHL-DRUM-003": return "Jazz quarter-note pulse"
        case "CHL-DRUM-004": return "St Germain four-on-floor"
        case "CHL-DRUM-005": return "Hip-hop jazz pulse"
        case "CHL-DRUM-006": return "Blues side-stick"
        case "CHL-DRUM-007": return "Blues pushed groove"
        case "CHL-DRUM-008": return "Blues turnaround bar 16"
        case "CHL-BASS-001": return "Moby root sustain"
        case "CHL-BASS-002": return "Syncopated groove"
        case "CHL-BASS-003": return "Walking approach"
        case "CHL-BASS-004": return "Air ostinato"
        case "CHL-BASS-005": return "Breakdown root drone"
        case "CHL-BASS-006": return "Moby bass statement"
        case "CHL-BASS-007": return "St Germain ostinato"
        case "CHL-BASS-008": return "Acid jazz chord-tone groove"
        case "CHL-BASS-009": return "Blues pickup riff"
        case "CHL-BASS-010": return "Blues quarter pulse"
        case "CHL-BASS-011": return "Blues ascending riff"
        case "CHL-BASS-012": return "Rumba bass"
        // Chill Soho — see docs/chill-soho-plan.md. Rules from later slices are listed now so
        // they never reach the log as a bare ID.
        case "CHL-DRUM-009": return "Bossa clave"
        case "CHL-DRUM-010": return "Soft samba"
        case "CHL-DRUM-011": return "Latin sway"
        case "CHL-DRUM-012": return "Soft soul backbeat"
        case "CHL-DRUM-013": return "Ballad half-time"
        case "CHL-DRUM-014": return "Latin percussion"
        case "CHL-BASS-013": return "Bossa root-fifth"
        case "CHL-BASS-014": return "Best melodic bass"
        case "CHL-BASS-015": return "Syncopated pocket"
        case "CHL-BASS-016": return "Samba pickup"
        case "CHL-BASS-017": return "Stylish root pedal walk"
        case "CHL-RHY-007":  return "Chordal comp"
        case "CHL-RHY-008":  return "Single-note line"
        case "CHL-RHY-009":  return "Root-and-chord eighths"
        case "CHL-LD1-010":  return "Operator"
        case "CHL-LD1-011":  return "Sustained tone"
        case "CHL-LD1-012":  return "Avalon"
        case "CHL-PAD-007":  return "Soho chord hold"
        case "CHL-PAD-008":  return "Half-bar pad"
        case "CHL-TEXT-001": return "Freddie Hubbard riff"
        case "CHL-TEXT-002": return "Punctuation stabs"
        case "CHL-TEXT-003": return "Jimmy Cliff riff"
        case "CHL-TEXT-004": return "Cantaloop parallel riff"
        case "CHL-PAD-001":  return "Chord sustain"
        case "CHL-PAD-002":  return "Staggered entry"
        case "CHL-PAD-003":  return "Moby anchor"
        case "CHL-PAD-004":  return "Open fifth hold"
        case "CHL-PAD-005":  return "Slow chord build"
        case "CHL-PAD-006":  return "String hold"
        case "CHL-PAD-000":  return "No pads"
        case "CHL-LD1-001":  return "Chet sigh"
        case "CHL-LD1-002":  return "Miles punch"
        case "CHL-LD1-003":  return "Chet sparse melody"
        case "CHL-LD1-004":  return "Blues lead"
        case "CHL-LD1-005":  return "St Germain staccato burst"
        case "CHL-LD1-006":  return "Bright melodic solo"
        case "CHL-LD1-007":  return "Horace hook"
        case "CHL-LD1-008":  return "Blues bossa"
        case "CHL-LD1-009":  return "Jazzy blues lead"
        case "CHL-LD1-013":  return "Moanin' call and response"
        case "CHL-LD1-014":  return "Cantaloupe hook"
        case "CHL-LD1-015":  return "Blue Monk riff"
        case "CHL-LD2-001":  return "Counter-melody"
        case "CHL-LD2-002":  return "Shadow hold"
        case "CHL-LD2-003":  return "Tail riff"
        case "CHL-LD2-004":  return "Rhythm trade"
        case "CHL-LD2-005":  return "Bebop enclosure"
        case "CHL-LD2-006":  return "Question and answer"
        case "CHL-RHY-001":  return "St Germain beat"
        case "CHL-RHY-002":  return "Moby backbeat beat"
        case "CHL-RHY-003":  return "Bosa Moon broken chord"
        case "CHL-RHY-004":  return "Acid jazz off-beat stab"
        case "CHL-RHY-005":  return "Chord hold"
        case "CHL-RHY-006":  return "Downbeat pulse"
        default:             return ruleID
        }
    }
}

// MARK: - Array helper

private extension Array where Element: Equatable {
    /// Removes consecutive duplicate elements (keeps first occurrence of each run).
    func removingAdjacentDuplicates() -> [Element] {
        reduce(into: []) { result, el in
            if result.last != el { result.append(el) }
        }
    }
}
