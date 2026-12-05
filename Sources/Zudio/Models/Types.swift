// Types.swift — all enums and track-index constants (authoritative per prototype spec)
// Copyright (c) 2026 Zack Urlocker

import Foundation

// MARK: - Track index constants
let kTrackLead1   = 0
let kTrackLead2   = 1
let kTrackPads    = 2
let kTrackRhythm  = 3
let kTrackTexture = 4
let kTrackBass    = 5
let kTrackDrums      = 6
let kTrackLeadSynth  = 7   // Kosmic only: silent Fantasia layer doubling Lead 1
let kTrackCount      = 8

let kTrackNames = ["Lead 1", "Lead 2", "Pads", "Rhythm", "Texture", "Bass", "Drums", "Lead Synth"]

// MIDI channel per track (Drums must be channel 9 for GM)
let kTrackMIDIChannels: [UInt8] = [0, 1, 2, 3, 4, 5, 9, 6]

// MARK: - Track effects

/// Which coupled group of tracks, if any, adopts Kraftwerk-flavoured rules in a base
/// Motorik song. Not a substyle — Noir and Arcade are unaffected and there is no UI change.
///
/// Track selection is deliberately COUPLED rather than per-track: a machine bass underneath a
/// busy Neu!-style drum pattern reads as a Motorik song with an odd bass, not as Kraftwerk.
/// See docs/motorik-europe-plan.md.
enum MotorikSync: String, Sendable, CaseIterable {
    case none
    case rhythmSection   // Bass + Drums + Lead 1
    case sequenceLock    // Bass + Rhythm + Texture
    case machineVoice    // Bass + Rhythm + Lead 1

    /// Tracks that adopt Kraftwerk rules. Only Bass is in all three — it is the foundation of
    /// the machine sound and has four rules written for it. Rhythm is in two, Lead 1 in two,
    /// and Drums and Texture in one each, so the groups differ in colour as well as in
    /// membership and no two sync songs draw on the same set of rules. Lead 2 is not listed
    /// here: it is decided in the generator, since it only partners when Rhythm draws a rule
    /// that expects one.
    var tracks: [Int] {
        switch self {
        case .none:          return []
        // Machine foundation with Kraftwerk lead statements over it — the Autobahn shape.
        // The only group with Drums, and the only one without Texture.
        case .rhythmSection: return [kTrackBass, kTrackDrums, kTrackLead1]
        case .sequenceLock:  return [kTrackBass, kTrackRhythm, kTrackTexture]
        // Bass joins so the doubled Rhythm/Lead 1 line has a locked foundation rather than a
        // Neu!-style rhythm section underneath it. No Texture: with it in two of three groups
        // the Kraftwerk texture rules were most of what a sync song's texture ever did, and
        // they have only one shape between them. Leaving it out here sends most sync songs
        // back to the ordinary Motorik texture pool.
        case .machineVoice:  return [kTrackBass, kTrackRhythm, kTrackLead1]
        }
    }

    /// Membership as a set, built once from `tracks` so there is still exactly one place
    /// where a group's membership is written down. `tracks` stays the ordered array — the
    /// generation log and the dropout pass both depend on its order.
    private static let trackSets: [MotorikSync: Set<Int>] = Dictionary(
        uniqueKeysWithValues: MotorikSync.allCases.map { ($0, Set($0.tracks)) })

    func includes(_ trackIndex: Int) -> Bool {
        Self.trackSets[self]?.contains(trackIndex) ?? false
    }

    var isActive: Bool { self != .none }

    /// Indices into the EXISTING Motorik instrument pool for a sync track, or nil to keep
    /// the full pool. No pool is reordered, extended or renamed — this returns an index array
    /// through the same mechanism Arcade already uses.
    ///
    /// The problem being solved: the Rhythm pool holds three guitars and two acoustic basses,
    /// and a rigid two-pitch-class cell played on Fuzz Guitar is a guitar riff, not a
    /// sequencer. Each subset keeps only the sounds that read as machine.
    ///
    /// Lead 2 is handled by the first branch rather than by `tracks`. It partners only when
    /// Rhythm is in the sync, and the 65/35 partner-or-silent draw happens during
    /// generation — but applying the subset to both outcomes is harmless, because a silent
    /// Lead 2 has no audible instrument either way.
    func instrumentSubset(forTrack trackIndex: Int) -> [Int]? {
        // [0=Polysynth, 1=Brightness, 2=Moog, 3=Elec Guitar, 4=Square Lead, 5=Synth Lead,
        //  6=Saw Lead, 7=5th Saw Wave] — drops Elec Guitar and Brightness.
        if trackIndex == kTrackLead2 { return includes(kTrackRhythm) ? [0, 2, 4, 5, 6, 7] : nil }
        guard includes(trackIndex) else { return nil }
        switch trackIndex {
        // [0=Guitar Pulse, 1=Crunch Guitar, 2=Fuzz Guitar, 3=Doctor Solo, 4=Acoustic Bass,
        //  5=Pick Bass, 6=Synth Bass 3, 7=Charang, 8=Harpsi Pad, 9=Electric Piano 1]
        case kTrackRhythm:  return [3, 6, 9]
        // [0=Moog, 1=Lead Bass, 2=Rock Bass, 3=Elec Bass, 4=Mean Saw Bass, 5=Techno Bass, 6=Synth Bass 3]
        case kTrackBass:    return [0, 1, 4, 5, 6]
        // [0=Rock Kit, 1=Brush Kit, 2=Dance Drums, 3=Machine Kit] — electronic kits only
        case kTrackDrums:   return [2, 3]
        // [0=Mono Synth, 1=Saw Lead 3, 2=Soft Brass, 3=Polysynth, 4=Chiff Lead,
        //  5=Square Lead, 6=Synth Lead, 7=Saw Stack]
        // Excludes Soft Brass, which reads as orchestral against a rigid sequencer, and Chiff
        // Lead, whose breathy attack blurs the note placement the rules depend on.
        // Weighted by repetition, the same way the Chill pools express preference. Mono Synth
        // appears twice against three of everything else, which is a 12% share of the draw and
        // lands at about 10% of songs once the no-repeat rule below has evicted the recurrences
        // — at a 9% draw share it came out at only 4.8%, since half its appearances were
        // second-in-a-row and got replaced — it reads thin against a rigid sequencer where Polysynth and
        // Saw Stack read full, but it is not wrong, only easily overused. It is also listed
        // last: it was reaching 25% of Europe songs partly because it sits first in the
        // instrument pool and a missing override reads as index 0.
        //
        // `noRepeatInstruments` carries a matching entry, so it never plays two songs running.
        case kTrackLead1:   return [1, 1, 1, 3, 3, 3, 5, 5, 5, 6, 6, 6, 7, 7, 7, 0, 0]
        // [0=Fifths Lead, 1=Halo Pad, 2=Warm Pad, 3=FX Atmosphere, 4=FX Echoes, 5=Solar Wind,
        //  6=Interference, 7=Guitar Fdbk, 8=Metal Pad, 9=Ice Rain, 10=Mystery Pad]
        // Drops the warm sustaining pads, which suit sustain rather than scatter.
        case kTrackTexture: return [0, 3, 4, 6, 8, 9]
        default:            return nil
        }
    }

    /// Names used in the Sync log line. The leads are abbreviated to "Ld 1" / "Ld 2" because
    /// a four- or five-track line gets long. Lead 2 is appended by the caller when it partners,
    /// so the line reports what actually played rather than which group was drawn.
    var logTrackNames: [String] {
        switch self {
        case .none:          return []
        case .rhythmSection: return ["Bass", "Drums", "Ld 1"]
        case .sequenceLock:  return ["Bass", "Rhythm", "Texture"]
        case .machineVoice:  return ["Bass", "Rhythm", "Ld 1"]
        }
    }
}

enum TrackEffect: String, CaseIterable {
    case boost       = "Boost"
    case delay       = "Delay"
    case reverb      = "Reverb"
    case tremolo     = "Trem"
    case compression = "Comp"
    case lowShelf    = "Low"
    case sweep       = "Sweep"   // LFO-driven low-pass filter sweep
    case pan         = "Pan"     // LFO-driven auto-pan
    case space       = "Hall"    // Hall/chamber reverb (large acoustic space)
    case air         = "Air"     // Presence peak at 4 kHz + high shelf at 8 kHz — shimmer and openness
    case distortion  = "Dist."   // Apple kAudioUnitSubType_Distortion — soft-clip saturation
    case vibrato     = "Vibrato" // LFO pitch modulation via AVAudioUnitSampler.masterTuning
}

// MARK: - Musical enumerations

enum Mode: String, CaseIterable, Codable, Sendable {
    case Ionian, Dorian, Mixolydian, Aeolian, MinorPentatonic, MajorPentatonic, Lydian
    case Phrygian       // [0,1,3,5,7,8,10] — very dark minor, bII is characteristic chord
    case HarmonicMinor  // [0,2,3,5,7,8,11] — Aeolian + raised 7th; V7 dominant is defining sound

    // Scale degrees as semitones above root
    var intervals: [Int] {
        switch self {
        case .Ionian:          return [0, 2, 4, 5, 7, 9, 11]
        case .Dorian:          return [0, 2, 3, 5, 7, 9, 10]
        case .Mixolydian:      return [0, 2, 4, 5, 7, 9, 10]
        case .Aeolian:         return [0, 2, 3, 5, 7, 8, 10]
        case .MinorPentatonic: return [0, 3, 5, 7, 10]
        case .MajorPentatonic: return [0, 2, 4, 7, 9]
        case .Lydian:          return [0, 2, 4, 6, 7, 9, 11]
        case .Phrygian:        return [0, 1, 3, 5, 7, 8, 10]
        case .HarmonicMinor:   return [0, 2, 3, 5, 7, 8, 11]
        }
    }

    /// True for Ionian, Mixolydian, Lydian, MajorPentatonic; false for minor-flavored modes.
    var isMajorFlavored: Bool {
        switch self {
        case .Ionian, .Mixolydian, .Lydian, .MajorPentatonic:     return true
        case .Aeolian, .Dorian, .MinorPentatonic,
             .Phrygian, .HarmonicMinor:                            return false
        }
    }

    /// Parallel-mode complement — same root, opposite quality.
    var complementaryMode: Mode {
        switch self {
        case .Ionian:          return .Aeolian
        case .Aeolian:         return .Ionian
        case .Mixolydian:      return .Dorian
        case .Dorian:          return .Mixolydian
        case .Lydian:          return .Aeolian
        case .Phrygian:        return .Lydian
        case .HarmonicMinor:   return .Ionian
        case .MajorPentatonic: return .MinorPentatonic
        case .MinorPentatonic: return .MajorPentatonic
        }
    }

    /// Snaps `semitones` to the nearest interval present in this mode's scale.
    /// Use for diatonic scale degrees (3rd, 6th, 7th) that differ between modes.
    /// Purely chromatic passing tones (tritone, neighbour notes) should not use this.
    ///
    /// Examples:
    ///   Ionian.nearestInterval(4)  → 4  (major 3rd stays major)
    ///   Aeolian.nearestInterval(4) → 3  (snaps to minor 3rd)
    ///   Aeolian.nearestInterval(9) → 8  (major 6th snaps to minor 6th)
    ///   Ionian.nearestInterval(10) → 9  (b7 snaps to major 6th — closest scale tone)
    func nearestInterval(_ semitones: Int) -> Int {
        intervals.min(by: { abs($0 - semitones) < abs($1 - semitones) }) ?? semitones
    }
}

enum Mood: String, CaseIterable, Codable, Sendable {
    case Bright, Deep, Dream, Free

    var primaryMode: Mode {
        switch self {
        case .Bright: return .Ionian
        case .Deep:   return .Aeolian
        case .Dream:  return .Dorian
        case .Free:   return .Aeolian
        }
    }
}

enum SectionLabel: String, Codable, Sendable {
    case intro, A, B, outro
    case bridge        // Archetype A-1: escalating drum bridge (Mister Mosca style)
    case bridgeAlt     // Archetype A-2: sparse hit + call-and-response (Caligari Drop style)
    case bridgeMelody  // Archetype B: melody-driven long bridge (Dark Sun style)
    case preRamp       // 4-8 bar transition INTO bridgeMelody
    case postRamp      // 4-8 bar transition OUT OF bridgeMelody back to A

    /// True for any bridge variant (all three archetypes). Rhythm/Texture/Lead2 are silent here.
    var isBridge: Bool {
        self == .bridge || self == .bridgeAlt || self == .bridgeMelody
    }
}

enum SectionIntensity: String, Codable, Sendable, Comparable {
    case low, medium, high

    private var order: Int {
        switch self { case .low: return 0; case .medium: return 1; case .high: return 2 }
    }

    /// The velocity offset the hook and gap-answer engines give a bar of this intensity.
    var velocityLift: Int {
        switch self { case .low: return -6; case .medium: return 0; case .high: return 5 }
    }

    static func < (lhs: SectionIntensity, rhs: SectionIntensity) -> Bool {
        lhs.order < rhs.order
    }

    func stepped(by delta: Int) -> SectionIntensity {
        let clamped = max(0, min(2, order + delta))
        switch clamped { case 0: return .low; case 2: return .high; default: return .medium }
    }
}

enum ChordType: String, Codable, Sendable {
    case major, minor, sus2, sus4, add9, dom7, min7, quartal, power
    // Extended chords, added for Chill Soho: its corpus is almost never triads (Imaj9, Im9, IV6,
    // Vmaj9 dominate). Standard formulas; the 9th is written as 14 to match add9.
    case maj7    // 1 3 5 7
    case maj9    // 1 3 5 7 9
    case min9    // 1 b3 5 b7 9
    case maj6    // 1 3 5 6
    case min6    // 1 b3 5 6
    case dom9    // 1 3 5 b7 9
    case min7b5  // 1 b3 b5 b7 (half-diminished)

    // Semitone intervals from chord root
    var intervals: [Int] {
        switch self {
        case .major:   return [0, 4, 7]
        case .minor:   return [0, 3, 7]
        case .sus2:    return [0, 2, 7]
        case .sus4:    return [0, 5, 7]
        case .add9:    return [0, 4, 7, 14]
        case .dom7:    return [0, 4, 7, 10]
        case .min7:    return [0, 3, 7, 10]
        case .quartal: return [0, 5, 10]
        case .power:   return [0, 7, 12]
        case .maj7:    return [0, 4, 7, 11]
        case .maj9:    return [0, 4, 7, 11, 14]
        case .min9:    return [0, 3, 7, 10, 14]
        case .maj6:    return [0, 4, 7, 9]
        case .min6:    return [0, 3, 7, 9]
        case .dom9:    return [0, 4, 7, 10, 14]
        case .min7b5:  return [0, 3, 6, 10]
        }
    }

    // Pitch classes (mod 12)
    var pitchClasses: Set<Int> { Set(intervals.map { $0 % 12 }) }

    /// The chord's own 3rd: 4 (major), 3 (minor), or nil for a chord without one (sus, power,
    /// quartal). No chord type holds both.
    var third: Int? { intervals.first { $0 == 3 || $0 == 4 } }

    /// The 3rd Chill voices for this chord: major for the major family, the 4th for a sus4,
    /// minor otherwise. Pads and bass share it so the bass's 3rd is the one the pads hold.
    var chillThird: Int {
        switch self {
        case .major, .dom7, .add9, .maj7, .maj9, .maj6, .dom9: return 4
        case .sus4:                                             return 5
        default:                                                return 3
        }
    }

    /// The 7th Chill voices for this chord (Chill plays every chord as a 7th chord): major 7th
    /// for the major family, the 6th for sixth chords (they have no 7th), flat 7th otherwise.
    var chillSeventh: Int {
        switch self {
        case .major, .maj7, .maj9: return 11
        case .maj6, .min6:         return 9
        default:                   return 10
        }
    }

    /// True for chord types that imply a major harmonic context in bass patterns.
    /// Used to decide whether b7 / flatSeven slots use the mode's b7 or a neutral replacement.
    var isMajorContext: Bool {
        switch self {
        case .major, .sus2, .sus4, .add9, .maj7, .maj9, .maj6: return true
        default:                           return false
        }
    }

    /// True for sparse chord types that contain fewer than 3 distinct intervals —
    /// chromatic passing tones read as dissonance rather than jazz colour against these.
    var isSparse: Bool {
        switch self {
        case .sus2, .sus4, .power, .quartal: return true
        default:                              return false
        }
    }
}

enum ProgressionFamily: String, Codable, Sendable {
    case static_tonic
    case two_chord_I_bVII
    case minor_loop_i_VII
    case minor_loop_i_VI
    case modal_cadence_bVI_bVII_I
}

// MARK: - Music style

enum MusicStyle: String, CaseIterable, Codable, Sendable {
    case motorik = "Motorik"
    case kosmic  = "Kosmic"
    case ambient = "Ambient"
    case chill   = "Chill"
}

enum SleepTimerDuration: String, CaseIterable {
    case twentyFiveMin = "25 min"
    case oneHour    = "1 hour"
    case ninetyMin  = "90 min"
    case twoHours   = "2 hours"
    case never      = "Never"

    var minutes: Double? {
        switch self {
        case .twentyFiveMin: return 25
        case .oneHour:       return 60
        case .ninetyMin:     return 90
        case .twoHours:      return 120
        case .never:         return nil
        }
    }
}

// MARK: - Chill progression families

enum ChillProgressionFamily: String, Codable, Sendable {
    case static_groove       // One chord throughout (35%)
    case two_chord_pendulum  // Two chords alternating every 4–8 bars (30%)
    case minor_blues         // 12-bar blues tile in groove sections (20%)
    case modal_drift         // 2–3 slow chord changes over the full song (15%)
    // 3.0: never drawn by the frame. A share of static-groove and pendulum songs become one of
    // these on a derived stream (ChillStructureGenerator.namedForm), so no main-stream draw moves.
    case walk_down           // after Song for My Father: 1, b7, 6, 5 in the bass, 8-bar halves
    case relative_lift       // after Blue Bossa: 8 bars home, 8 lifting to the relative key
}

// MARK: - Chill lead instrument

enum ChillLeadInstrument: String, Codable, Sendable, CaseIterable {
    case flute         // GM 73 — Lead 2 default
    case mutedTrumpet  // GM 59 — Deep/Dream primary
    case vibraphone    // GM 11 — Lead 2 default
    case saxophone     // GM 65 — Alto Sax; Lead 1
    case tenorSax      // GM 66 — warmer, lower than alto; Lead 1
    case sopranoSax    // GM 64 — brighter reed; Lead 2
    case trumpet       // GM 56 — open horn; Lead 1
    case trombone      // GM 57 — warm low brass; Lead 2
    case clarinet      // GM 71 — chalumeau register; Lead 1 (blues/jazz)
    case synthBrass    // GM 62 — Synth Brass 1; Chill Soho Lead 2 only
    case recorder      // GM 74 — wooden and soft; Chill Soho Lead 1 only

    var gmProgram: UInt8 {
        switch self {
        case .flute:        return 73
        case .recorder:     return 74
        case .mutedTrumpet: return 59
        case .vibraphone:   return 11
        case .saxophone:    return 65
        case .tenorSax:     return 66
        case .sopranoSax:   return 64
        case .trumpet:      return 56
        case .trombone:     return 57
        case .clarinet:     return 71
        case .synthBrass:   return 62
        }
    }
}

// MARK: - Chill beat style

enum ChillBeatStyle: String, Codable, Sendable {
    case electronic   // 808 kit, syncopated hip-hop feel (Deep/Dream)
    case neoSoul      // programmed but warm, ghost notes (Bright/Free)
    case brushKit     // acoustic brushed jazz kit (Bright/Free)
    case stGermain    // four-on-the-floor kick + 8th-note ride, St Germain style (Bright/Free)
    case hipHopJazz   // CHL-DRUM-005: kick 1+3, snare 2+4, steady 8th hat, tambourine texture
    // Chill Soho only. One value per song, read by drums, bass and rhythm to pick their pools,
    // so a soul bass line can never land under a bossa clave. See docs/chill-soho-plan.md.
    case sohoLatin    // bossa / sway / samba pool (CHL-DRUM-009..011, CHL-BASS-012/013/015)
    case sohoSoul     // soft backbeat / ballad pool (CHL-DRUM-012/013/003, CHL-BASS-014/015/...)

    var isSoho: Bool { self == .sohoLatin || self == .sohoSoul }
}

// MARK: - Chill breakdown style

enum ChillBreakdownStyle: String, Codable, Sendable {
    case stopTime       // Unison stabs on beat 1 of every other bar; lead plays freely in the gaps
    case bassOstinato   // Syncopated bass riff only; drums and harmonic instruments silent
    case harmonicDrone  // Beat continues at full density; bass simplifies to root pulse; lead plays over drone
    case groovePocket   // Bass and leads drop; pads/rhythm/texture hold; drums play full groove with fills every 2 bars
    /// Chill Soho only — the Remix Break. 12–16 bars mid-song: the shaker carries straight through
    /// while the kit switches to four-on-the-floor, bass drops to a root-octave figure, Rhythm to
    /// offbeat stabs, Lead 1 rests. Measured from EBTG's "Missing" remix, whose continuous shaker is
    /// the same device as Soft Samba's — so the break is a kit swap over a constant percussion bed,
    /// not a genre switch. Eligible only when the Latin percussion overlay is on, tempo > 105, and
    /// the drum rule is not Ballad Half-Time or the reused Brush Kit. See docs/chill-soho-plan.md.
    case sohoRemix
    /// Chill Soho only — the Duo. 8 or 12 bars where the band leaves Rhythm and Bass alone to
    /// talk: the bass keeps its own groove, the comp plays rootless voicings through every bar,
    /// the song's cycle continues at two bars a chord, and the kit drops to one soft timekeeper
    /// (shaker under a Latin groove, closed hats under Soul, ride under the Brush Kit). Pads and
    /// leads sit out; the horns reply sparingly. See docs/chill-soho-plan.md.
    case sohoDuo
}

// MARK: - Percussion style (Kosmic + future Ambient)

enum PercussionStyle: String, Codable, Sendable {
    case absent
    case sparse
    case minimal
    case motorikGrid               // Electric Buddha groove — 8th-note hi-hat + varied rock kick/snare (KOS-DRUM-004)
    case electricBuddhaPulse       // Electric Buddha pulse — quarter-note hi-hat + half-time kick/snare (KOS-DRUM-005)
    case electricBuddhaRestrained  // Electric Buddha restrained — ride+clap+4-on-floor kick, periodic dropouts (KOS-DRUM-006)
    case handPercussion              // Ambient: congas, bongos, shakers (AMB-DRUM-004)
    case textural                    // Ambient: sparse brush/ride (AMB-DRUM-001)
    case softPulse                   // Ambient: gentle kick + hat (AMB-DRUM-002)
    case driftLopingGroove           // Drift: doubled kick + snare variant (clean/lopsided/floating) (KOS-DRUM-007)
    case driftHalfTimeLope           // Drift: snare on beat 3 only, sparse hat, BPM ≤ 78 (KOS-DRUM-008)
    case spaceOxygenePresetBox       // Space: the Oxygene 4 Minipops pattern, unvarying (KOS-DRUM-009)
    case spaceOxygeneHandPercussion  // Space: the Oxygene 6 hand percussion, no kick or hats (KOS-DRUM-012)
    case spaceMagneticRhythmBox      // Space: the Magnetic Fields rhythm box, 16th ride or hats (KOS-DRUM-010)
    case spaceBuddhaPulse            // Space: Electric Buddha Pulse, quarter hats and a half-time or backbeat snare (KOS-DRUM-005)
}

// MARK: - Kosmic song forms

enum KosmicSongForm: String, Codable, Sendable {
    case single_evolving    // A only — one long evolving section
    case ab                 // A → B
    case aba                // A → B → A
    case abab               // A → B → A → B (two full cycles)
    case abba               // A → B → B → A (double B, TD-like)
    // Legacy names kept for any persisted state
    case two_world          // alias for ab
    case build_and_dissolve // alias for aba
}

// MARK: - Kosmic progression families

enum KosmicProgressionFamily: String, Codable, Sendable {
    case static_drone
    case two_chord_pendulum
    case modal_drift
    case suspended_resolution
    case quartal_stack
    // Kosmic Space (appended — raw values of the cases above never change).
    // Each is a chord cycle looped through body sections; see KosmicStructureGenerator.spaceCycle.
    case oxygeneDorianVamp      // Oxygene 4: i ×4, ii ×2, then i, bIII or IV ×2. Dorian.
    case oxygeneAeolianCycle    // Oxygene 8: i ×4, bVII ×2, iv ×2 (alternate last: bVI). Aeolian.
    case oxygeneTwoChordSway    // Oxygene 3: i ×2, v ×2. Aeolian or Dorian.
    case magneticArc            // Magnetic Fields 1: i, bVI, iv, V ×4 each. Aeolian, V major.
    case magneticTurn           // Magnetic Fields 2: i, V, bVI, bVII ×2 each. Aeolian, V major.
    case equinoxePhrygian       // Equinoxe: i ×8, iv, bII, bvii, i ×2 each. Phrygian.
    case magneticDescent        // Magnetic Fields 4: I, vi, V, IV ×2 each. Ionian.
    case chronologiePopLoop     // Chronologie 4: I, V, ii, IV ×2 each. Ionian.
}

// MARK: - Ambient progression families

enum AmbientProgressionFamily: String, Codable, Sendable {
    case droneSingle    // Single root drone throughout
    case droneTwo       // Two-chord pendulum, very slow movement
    case modalDrift     // Gradual mode drift over the song
    case suspendedDrone // Sus2/sus4 chord as drone base
    case dissonantHaze  // Minor sync with min7 tension
}

// MARK: - Ambient tempo style

enum AmbientTempoStyle: String, Codable, Sendable {
    case beatless   // 62–78 BPM
    case slowPulse  // 72–92 BPM
    case midPulse   // 95–110 BPM
}

// MARK: - Ambient loop lengths (co-prime primes, one per track)

struct AmbientLoopLengths: Sendable {
    let lead1: Int
    let lead2: Int
    let pads: Int
    let rhythm: Int
    let texture: Int
    let bass: Int

    func loopBars(forTrack trackIndex: Int) -> Int {
        switch trackIndex {
        case kTrackLead1:   return lead1
        case kTrackLead2:   return lead2
        case kTrackPads:    return pads
        case kTrackRhythm:  return rhythm
        case kTrackTexture: return texture
        case kTrackBass:    return bass
        default:            return pads
        }
    }
}

enum SongForm: String, Sendable {
    case singleA
    case subtleAB
    case moderateAB
}

/// How the song enters from silence.
enum IntroStyle: Equatable, Sendable {
    /// Neu!/Harmonia style — full groove present from bar 1 at ~55% velocity, ramping to full.
    /// Bass plays its actual pattern. Pads present throughout. "Already in motion."
    case alreadyPlaying
    /// Can style — full Motorik groove from bar 0, actual bass rule at reduced velocity, pads enter last bar.
    case progressiveEntry
    /// Cold start — pickup fill launches the song, then full groove enters on the next downbeat.
    /// drumsOnly: true = bar 0 is drums alone (bass and pads silent); false = bass grounds the pickup.
    case coldStart(drumsOnly: Bool)
}

/// How the song exits to silence.
enum OutroStyle: Equatable, Sendable {
    /// Full groove with velocity fading to near-silence over all outro bars.
    case fade
    /// Drums strip back progressively; pads/texture hold all the way to the final bar.
    case dissolve
    /// Full groove until the final bar, which is a big closing fill → complete silence.
    case coldStop
}

// MARK: - Scale-snapping utilities

/// Snaps `pc` to the nearest pitch class present in `scalePCs`, using circular semitone distance.
/// Returns `pc` unchanged if it is already in the scale.
///
/// DETERMINISM: iterate `sorted()`, never the Set itself. `min(by:)` returns the first
/// element it encounters at the minimum distance, and Swift perturbs hashing per storage
/// instance — so two identically-built Sets iterate in different orders within one process.
/// A chromatic `pc` sits a semitone from two scale tones, so ties are common, and iterating
/// the Set directly made the snapped pitch differ between two runs of the same seed. Because
/// this consumes no RNG, rhythm and dynamics stayed identical and only pitches moved, which
/// is what made the bug so hard to place. Sorting costs nothing at this size and makes a tie
/// resolve to the lower pitch class every time.
func nearestScalePitchClass(_ pc: Int, in scalePCs: Set<Int>) -> Int {
    guard !scalePCs.contains(pc) else { return pc }
    func distance(_ x: Int) -> Int { min(abs(x - pc), 12 - abs(x - pc)) }
    return scalePCs.sorted().min(by: { distance($0) < distance($1) }) ?? pc
}

/// Snaps a semitone offset above a chord root onto the nearest offset that is diatonic,
/// keeping its octave.
///
/// Rules built from fixed intervals — root, fifth, octave, third — are not scale-aware on their
/// own: a minor third above the chord root is G natural in E Lydian, where the scale has G#, and
/// a perfect fifth is diminished above some roots. This keeps the intervallic shape as close as
/// the scale allows while guaranteeing the note belongs.
func snapDegreeToScale(_ degree: Int, rootPC: Int, scale: Set<Int>) -> Int {
    let octave  = (degree / 12) * 12
    let within  = degree % 12
    let snapped = nearestScalePitchClass((rootPC + within) % 12, in: scale)
    return octave + (((snapped - rootPC) % 12) + 12) % 12
}

// MARK: - Key semitone table

/// Maps a key name string to its semitone offset from C (0–11).
func keySemitone(_ key: String) -> Int {
    switch key {
    case "C":        return 0
    case "C#", "Db": return 1
    case "D":        return 2
    case "D#", "Eb": return 3
    case "E":        return 4
    case "F":        return 5
    case "F#", "Gb": return 6
    case "G":        return 7
    case "G#", "Ab": return 8
    case "A":        return 9
    case "A#", "Bb": return 10
    case "B":        return 11
    default:         return 0
    }
}

let kAllKeys = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

// MARK: - Degree string to semitone table

func degreeSemitone(_ degree: String) -> Int {
    switch degree {
    case "1":        return 0
    case "b2":       return 1
    case "2":        return 2
    case "b3":       return 3
    case "3":        return 4
    case "4":        return 5
    case "#4", "b5": return 6
    case "5":        return 7
    case "b6":       return 8
    case "6":        return 9
    case "b7":       return 10
    case "7":        return 11
    default:         return 0
    }
}

// MARK: - MIDI note formula

/// Converts key + degree + octave offset to an absolute MIDI note number.
/// midiNote = 60 + keySemitone + degreeSemitone + (oct * 12)
func midiNote(key: String, degree: String, oct: Int) -> Int {
    return 60 + keySemitone(key) + degreeSemitone(degree) + (oct * 12)
}

// MARK: - GM drum notes

enum GMDrum: UInt8 {
    case kick2         = 35
    case kick          = 36
    case sidestick     = 37
    case snare         = 38
    case clap          = 39
    case snare2        = 40
    case lowFloorTom   = 41
    case closedHat     = 42
    case highFloorTom  = 43
    case pedalHat      = 44
    case lowMidTom     = 45
    case openHat       = 46
    case hiMidTom      = 48
    case hiTom         = 50
    case crash1        = 49
    case ride          = 51
    case rideBell      = 53
    case tambourine    = 54
    case crash2        = 57
    case cowbell       = 56
    case highAgogo     = 67
    case claves        = 75
    // Hand percussion (KOS-DRUM-012 Oxygene 6 Hand Percussion)
    case highBongo     = 60
    case lowBongo      = 61
    case muteHighConga = 62
    case openHighConga = 63
    case lowConga      = 64
    case maracas       = 70
    case longGuiro     = 74
    case shaker        = 82
    case castanets     = 85
}

// MARK: - Register boundaries (MIDI note ranges per track)

struct RegisterBounds {
    let low: Int
    let high: Int

    func clamp(_ note: Int) -> Int { max(low, min(high, note)) }

    /// Folds a note into the register by octaves, keeping its pitch class.
    ///
    /// Clamping a melody squashes it onto the boundary and turns a line into a repeated note;
    /// folding moves it by octaves, so the figure survives. Use this for melodic tracks and
    /// `clamp` only where the exact pitch does not matter.
    func fold(_ note: Int) -> Int {
        guard high - low >= 12 else { return clamp(note) }
        var n = note
        while n > high { n -= 12 }
        while n < low  { n += 12 }
        return n
    }
}

/// Per-track registers. **Only the Lead 1 and Lead 2 entries are enforced.** They are read by
/// `GlobalMusicalFrame.clampToRegister` and by `HarmonicFilter`'s octave lift; every generator
/// calls `clampToRegister` with its own explicit low and high instead of consulting this table.
///
/// The rest are nominal, and the music deliberately exceeds them — audited 2026-10-14:
///
/// - **Bass** reads 40–64 but genuinely plays down to **28**. Samba Pickup and Bossa Root-Fifth
///   drop an octave below the root (`root - 12 >= 28`) and to the fifth below (`root - 5 >= 33`),
///   which is what a samba surdo does. Do not "fix" the bass to 40 — that deletes the device.
/// - **Pads** read 48–84 and reach 95 on CHL-PAD-002's staggered entry voicings.
/// - **Drums** hold percussion key numbers, not pitches. GM runs to 87, so the bounds are
///   meaningless there and nothing should fold a drum note into them.
///
/// Chill's leads ALSO have a per-instrument register in `ChillLeadGenerator.register(for:)`,
/// which is narrower and is the one that matters there — a tenor sax tops out well below Lead 1's
/// track ceiling, while a flute reaches past it. Where both apply the instrument wins; see
/// `ChillLeadRegisterTests`.

let kRegisterBounds: [Int: RegisterBounds] = [
    kTrackLead1:      RegisterBounds(low: 52, high: 79),
    kTrackLead2:      RegisterBounds(low: 55, high: 81),
    kTrackPads:       RegisterBounds(low: 48, high: 84),
    kTrackRhythm:     RegisterBounds(low: 45, high: 76),
    kTrackTexture:    RegisterBounds(low: 36, high: 96),
    kTrackBass:       RegisterBounds(low: 40, high: 64),
    kTrackDrums:      RegisterBounds(low: 35, high: 81),
    kTrackLeadSynth:  RegisterBounds(low: 60, high: 88),
]

// MARK: - Visualizer

/// A note event captured during playback for the iPhone abstract visualizer.
struct VisualizerNote: Identifiable, Sendable {
    let id             = UUID()
    let trackIndex:    Int
    let note:          UInt8   // MIDI pitch 0–127
    let velocity:      UInt8   // 0–127 → drives orb size/brightness
    let birthDate:     Date    // wall-clock spawn time
    let durationSteps: Int     // gate length → drives orb shape (comet tail, sonar ring)
    let noteDurationSecs: Double // actual gate duration in wall-clock seconds
    /// Horizontal slot among notes starting together on the same track, centred on 0 and ordered
    /// low to high pitch. The draw code shifts x by xSlot * radius (adjacent orbs half a diameter apart).
    var xSlot: Double = 0

    /// How long the orb stays visible. Single source of truth used by both the draw loop and pruning.
    var orbLifetime: Double {
        if durationSteps <= 4  { return 1.6 }
        if durationSteps <= 8  { return 3.0 }
        if durationSteps <= 16 { return 5.0 }
        return min(max(7.0, noteDurationSecs + 2.0), 32.0)
    }
}

// MARK: - GM program numbers per track (v1 defaults)

let kDefaultGMPrograms: [Int: UInt8] = [
    kTrackLead1:      80,  // Square Lead
    kTrackLead2:      90,  // Polysynth
    kTrackPads:       89,  // Warm Pad
    kTrackRhythm:     28,  // Guitar Pulse
    kTrackTexture:    86,  // Fifths Lead
    kTrackBass:       39,  // Moog Bass
    kTrackDrums:      8,   // Rock Kit
    kTrackLeadSynth:  90,  // Polysynth — Kosmic lead doubling layer
]
