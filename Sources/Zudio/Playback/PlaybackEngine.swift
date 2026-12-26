    // PlaybackEngine.swift — AVAudioEngine + 7 AVAudioUnitSampler nodes
// Copyright (c) 2026 Zack Urlocker
// Spec §AVAudioEngine playback architecture

import AVFoundation
import AudioToolbox
#if os(macOS)
import CoreAudio
#endif
import Combine
import QuartzCore

/// Visualizer orb notes, published separately from PlaybackEngine (see activeVisualizerNotes).
@MainActor
final class VisualizerFeed: ObservableObject {
    // Plain var: the visualizer's TimelineView reads it on each 12 fps frame. Publishing it
    // re-rendered the visualizer on every flush as well, out of phase with the timeline.
    var notes: [VisualizerNote] = [] {
        didSet { if hasNotes == notes.isEmpty { hasNotes = !notes.isEmpty } }
    }
    // Changes only when the list empties or fills; drives the timeline's pause after Stop.
    @Published private(set) var hasNotes = false
}

@MainActor
final class PlaybackEngine: ObservableObject {
    // MARK: - State

    @Published var isPlaying: Bool = false
    @Published var currentBar: Int = 0
    // Plain var — objectWillChange is NOT fired on step updates (8×/sec at 120 BPM).
    // AppState's DAW-scroll and annotation subscriber uses stepPublisher instead,
    // which carries the same value without triggering per-step view re-evaluations.
    // Result: views reading playback.currentBar (PhonePlayerView, TopBarView, etc.)
    // are only re-evaluated ~0.5×/sec (once per bar) instead of 8×/sec.
    var currentStep: Int = 0
    // stepPublisher replaces the @Published $currentStep Combine publisher.
    // PassthroughSubject: no initial value emitted on subscribe (unlike @Published).
    let stepPublisher = PassthroughSubject<Int, Never>()
    // Plain var (not @Published): the playhead reads it as a fallback when stopped.
    // While stopped, a change moves the lane playheads through playheadSync.
    var displayStep: Int = 0 {
        didSet { if !isPlaying && displayStep != oldValue { playheadSync.send() } }
    }
    // Fires when the playhead's anchor changes outside a bar change: playback (re)starts its
    // clock (play, seek, tempo, Evolve pass) or the stopped position moves. The lane playheads
    // (PlayheadLayerView) re-anchor their Core Animation glide on it; no view re-renders.
    let playheadSync = PassthroughSubject<Void, Never>()
    // Orb notes live in their own ObservableObject: they change on nearly every step (drum hits
    // included), and publishing them from the engine re-rendered every view observing playback
    // (the whole iPhone player, all MIDI lanes). Only VisualizerView observes the feed.
    let visualizerFeed = VisualizerFeed()
    var activeVisualizerNotes: [VisualizerNote] {
        get { visualizerFeed.notes }
        set { visualizerFeed.notes = newValue }
    }
    // Buffer flushed into activeVisualizerNotes at most 12×/sec — collapses append+prune
    // into one @Published mutation per frame, reducing AppKit layout scans at step rate.
    private var pendingVisualizerNotes: [VisualizerNote] = []
    // Arpeggio runs for the orb x offset: last spawn time and position in the run, per track.
    private var orbRunLast = [Date](repeating: .distantPast, count: kTrackCount)
    private var orbRunIndex = [Int](repeating: 0, count: kTrackCount)
    private static let orbRunSlots: [Double] = [1, -1, 2, -2]
    private var lastVisualizerFlush: Date = .distantPast

    // MARK: - Playhead clock

    // Set by recordPlaybackStart() at the moment the scheduler fires its first step.
    // Cleared (sps → 0) by stopSchedulerOnly() so the playhead falls back to displayStep.
    // CACurrentMediaTime is monotonic and is the clock Core Animation runs on, so the track
    // playhead's glide (PlayheadHostView) and this position share one timeline.
    var playbackStartTime: CFTimeInterval = 0
    var playbackSecondsPerStep: Double = 0.0
    var playbackStartStep: Int = 0
    var playbackTotalSteps: Int = 1

    /// The playhead's fractional step at `time` (a CACurrentMediaTime value): it glides between
    /// steps instead of jumping a whole 16th at a time. displayStep when stopped.
    func playheadPosition(at time: CFTimeInterval) -> Double {
        guard isPlaying && playbackSecondsPerStep > 0 else { return Double(displayStep) }
        let pos = Double(playbackStartStep) + (time - playbackStartTime) / playbackSecondsPerStep
        return max(0, min(pos, Double(playbackTotalSteps) - 0.001))
    }

    private func recordPlaybackStart(step: Int, state: SongState) {
        playbackStartTime       = CACurrentMediaTime()
        playbackStartStep       = step
        playbackSecondsPerStep  = state.frame.secondsPerStep
        playbackTotalSteps      = state.frame.totalBars * 16
        playheadSync.send()
    }

    // MARK: - Audio graph

    private let engine   = AVAudioEngine()
    // nonisolated(unsafe): buonce in setupEngine() (main actor, before playback).
    // Read from background timer thread in onStep() — AVAudioUnitSampler is thread-safe.
    nonisolated(unsafe) private var samplers = [AVAudioUnitSampler]()
    private var boosts      = [AVAudioMixerNode]()     // outputVolume > 1 = clean gain boost; also carries pan
    private var sweepFilters = [AVAudioUnitEffect]()   // LFO-driven low-pass for Sweep effect
    private var delays      = [AVAudioUnitDelay]()
    private var comps       = [AVAudioUnitEffect]()
    private var distortions = [AVAudioUnitEffect]()    // kAudioUnitSubType_Distortion — soft-clip saturation
    private var lowEQs      = [AVAudioUnitEQ]()
    private var airEQs      = [AVAudioUnitEQ]()
    // Reverb bus architecture: two shared reverb units replace 7 per-track units.
    // Each track sends a copy of its post-EQ signal to one of the two buses via a send mixer.
    // The dry signal goes directly to the main mixer; the bus adds only wet signal (100% wet).
    private let reverbBusLarge      = AVAudioUnitReverb()   // Cathedral / LargeRoom
    private let reverbBusSmall      = AVAudioUnitReverb()   // MediumHall / MediumRoom
    private let reverbBusMixerLarge = AVAudioMixerNode()
    /// A low cut on what feeds the large bus reverb, so a big hall doesn't fill up with bass mud.
    /// Bypassed except in base Ambient (setAmbientMode).
    private let reverbLargeLowCut   = AVAudioUnitEQ(numberOfBands: 1)
    private let reverbBusMixerSmall = AVAudioMixerNode()
    private var reverbSendMixers    = [AVAudioMixerNode]()  // one per track; volume = the wet leg's gain
    private var fanMixers           = [AVAudioMixerNode]()  // V3-native fan-out source between lowEQ and dry/send split
    // The amount of reverb per track, as the insert wetDryMix it reproduces. Offline export
    // builds real insert reverbs, so this is what it needs — no conversion at the boundary.
    private var perTrackReverbWet      = Array(repeating: Float(0),  count: kTrackCount)
    /// Which bus each track's send feeds (setup wires all to small; connectSend moves them).
    private var sendOnLargeBus         = Array(repeating: false, count: kTrackCount)
    /// Coalesces the delayed bus-bypass checks scheduled by updateReverbBusBypass().
    private var busBypassToken         = 0
    // Whether each track's reverb chip is currently on. The chip is the authority: the level
    // above says how much reverb to use WHEN it is on, and this says whether it is. Without
    // this, applyMuteState() would restore the level on every song load and the chip would
    // decide nothing.
    private var reverbEnabled          = Array(repeating: false,      count: kTrackCount)
    // Per-track reverb presets recorded by each style method to match original intent. No longer read
    // by the export (2026-11-24): it takes the room from the track's bus, as live playback does.
    private var perTrackReverbPresets  = Array(repeating: AVAudioUnitReverbPreset.mediumHall, count: kTrackCount)
    private var busLargePreset: AVAudioUnitReverbPreset = .cathedral
    private var busSmallPreset: AVAudioUnitReverbPreset = .mediumHall
    private let mixer               = AVAudioMixerNode()

    // Ambient mode — set before defaultsResetToken fires so setEffect uses Ambient values
    var ambientMode: Bool = false

    // Chill pads mode — per-note audio fade-in/fade-out on kTrackPads boost node (same mechanism as Ambient)
    nonisolated(unsafe) var chillPadsMode: Bool = false
    /// Chill Soho: true when the Texture sampler plays MIDI (horns, bells) instead of base Chill's
    /// silent sampler beside an audio file. Only meaningful while chillPadsMode is on.
    nonisolated(unsafe) var chillSohoMode: Bool = false

    // Tracks with zero MIDI events in the current song — effects suppressed to avoid processing silence.
    private var emptyTrackSet: Set<Int> = []


    // Per-track Ambient delay config: wet%, feedback%, lowpassHz (-1 = delay not used on this track)
    // Texture (idx 4): 1-beat echo, 18% wet, feedback=35 → 2–3 audible repeats, rolled off at 2.5kHz
    private let ambientDelayWet:      [Float] = [40,  55, 15, 48, 18, -1, 28, -1]   // -1 = no delay
    private let ambientDelayFeedback: [Float] = [55,  50, 50, 55, 35, -1, 18,  0]  // Lead2: 65→50
    private let ambientDelayLowpass:  [Float] = [4000, 4500, 2000, 3500, 2500, -1, 3000, -1]
    // Delay times in beats: Lead1=dotted-quarter(0.75), Lead2=dotted-quarter(0.75),
    //                       Rhythm=dotted-half(1.5), Texture=1-beat, Drums=1-beat
    // Base Ambient Pads: a quiet, dark 2-beat echo so the bed blooms (Zack, 2026-11-22); Ambient
    // Piano's pads take none (ambientDelayWetTable).
    private let ambientDelayBeats:   [Double] = [0.75, 0.75, 2.0, 1.5, 1.0, 1.0, 1.0, 1.0]
    // Ambient Zen's echo (docs/Ambient-Zen-plan.md, sections 7 and 8): a long, darkening echo.
    // Feedback is the song's echo-size dial (74 to 79 percent), set in setAmbientMode. The time is
    // 2 beats (Lead 2 at 0.75 of Lead 1, Rhythm 1.5 beats), capped at AVAudioUnitDelay's 2 s.
    // Bells roll off at 2600 Hz, Pads and Texture at 1800 Hz; Bass and Drums take none.
    // Faint on purpose (Zack, 2026-11-24): AMB-1's echo is a very quiet, dark smear inside its reverb
    // (first repeat about 18 dB under the dry bell), so the bells take 14 wet, feedback 8 to 44 by echo step and
    // a 1800 Hz roll-off. Lead 2 shares Lead 1's 2-beat time so there is one echo, not two.
    private let zenDelayWet:     [Float]  = [14,   14,   15,   14,   10,   -1,  -1,  -1]
    private let zenDelayLowpass: [Float]  = [1800, 1800, 1800, 1800, 1800, -1,  -1,  -1]
    private let zenDelayBeats:   [Double] = [2.0,  2.0,  2.0,  1.5,  2.0,  1.0, 1.0, 1.0]
    /// The Ambient delay wet table in force: Zen's in an Ambient Zen song.
    /// A deep or dry echo moves the bells' wet mix (Lead 1, Lead 2, Rhythm); the usual light, medium and long steps move it -4, -3 and -2.
    private var ambientDelayWetTable: [Float] {
        guard cachedIsAmbientZen else {
            return ambientDelayWet
        }
        let shift = zenDials?.bellEchoWetShift ?? 0
        var table = zenDelayWet
        if cachedIsZenTomba { table[kTrackPads] = 45 }   // Tomba's echo, near its 50 percent wet
        guard shift != 0 else { return table }
        for t in [kTrackLead1, kTrackLead2, kTrackRhythm] where t < table.count && table[t] >= 0 { table[t] += shift }
        return table
    }

    // Per-track base volumes — persisted so applyMuteState restores the right level, not 1.0
    private var trackBaseVolume = Array(repeating: Float(1.0), count: kTrackCount)

    // Static pans applied once at load time (not in the LFO loop).
    // Kosmic: wider lead spread; Motorik: tighter. Rhythm/Texture offset for separation.
    // stopPan() restores to these values when auto-pan LFO is disabled.
    private var trackStaticPan   = Array(repeating: Float(0), count: kTrackCount)
    private var cachedSpaceStereoTwin = false
    // Tracks whether the user's +4.6 dB boost EFFECT is on — separate from boosts[i].outputVolume
    // which is also used as a dynamic animator (Chill pads fade, Kosmic/Ambient drone fades).
    private var boostEffectEnabled  = Array(repeating: false,   count: kTrackCount)
    private var airEnabled          = Array(repeating: false,   count: kTrackCount)
    // Instrument-level output gain multiplier applied via boosts[i].outputVolume.
    // Lets external SF2 pianos exceed unity gain without being clamped by AVAudioUnitSampler.volume.
    private var boostBaseMultiplier = Array(repeating: Float(1.0), count: kTrackCount)

    // Tremolo LFO
    private var tremEnabled    = Array(repeating: false,   count: kTrackCount)
    private var tremPhase      = Array(repeating: Double(0), count: kTrackCount)
    private var tremPhaseInc   = Array(repeating: Double(0.8378), count: kTrackCount)  // default 8 Hz at 60fps
    private var tremDepth      = Array(repeating: Float(0.40),  count: kTrackCount)    // default 40% depth
    // Scales the tremolo peak so it never exceeds the track's calibrated base volume.
    // Default 1.0 preserves existing behaviour; set to trackBaseVolume[i] to clamp the peak.
    private var tremBaseVolume = Array(repeating: Float(1.0), count: kTrackCount)

    // Sweep LFO (low-pass filter cutoff modulation)
    private var sweepEnabled = Array(repeating: false, count: kTrackCount)
    private var sweepPhase   = Array(repeating: Double(0), count: kTrackCount)

    // Global filter sweep (iPhone two-finger gesture): briefly opens all non-drum filters
    // together, then returns each track to its previous bypass state.
    private var globalSweepTicksRemaining: Int = 0
    private var globalSweepPhase: Double = 0
    /// True while the running global sweep is the slow Ambient tide rather than the fast Kosmic
    /// sweep. The tide runs 16 to 24 s and, unlike the fast sweep, is
    /// cancelled when playback stops so a song never starts dark.
    private var globalSweepIsTide = false
    /// True while the running tide is a tide in (dark first, then slowly brightening) rather than
    /// a tide out (slowly darkening, then back). Only meaningful with `globalSweepIsTide`.
    private var globalSweepIsTideIn = false
    /// True while the running tide is Motorik's closing tide: it closes and stays closed.
    private var globalSweepIsTideClose = false
    /// Set while the running tide is Motorik's opening tide: the dark fraction before it opens.
    private var globalSweepOpenHold: Double?
    private var slowTotalTicks = 400        // length of the slow effect now running
    private var preGlobalSweepEnabled: [Bool] = Array(repeating: false, count: kTrackCount)

    // How closed the global sweep or tide filter is, 0 (open) to 1 (fully closed). The visualizer
    // eases its colours with it. NOT @Published: Canvas reads it on TimelineView ticks.
    var filterClosedness: Double = 0

    // Pan LFO (auto-pan on boost mixer node)
    private var panEnabled   = Array(repeating: false, count: kTrackCount)
    private var panPhase     = Array(repeating: Double(0), count: kTrackCount)
    private var panPhaseInc  = Array(repeating: Double(0), count: kTrackCount)  // per-track hz baked in
    // Auto-pan swing as a fraction of full left-right. 1.0 everywhere except Kosmic Space's
    // Rhythm, which swings about ±40%.
    private var panDepth     = Array(repeating: Float(1.0), count: kTrackCount)

    // Vibrato LFO (pitch modulation via AVAudioUnitSampler.masterTuning)
    private var vibEnabled    = Array(repeating: false,    count: kTrackCount)
    private var vibPhase      = Array(repeating: Double(0), count: kTrackCount)
    private var vibPhaseInc   = Array(repeating: Double(0.5760), count: kTrackCount)  // 2π × 5.5 Hz / 60 fps
    private var vibDepth      = Array(repeating: Float(12.0),    count: kTrackCount)  // ±12 cents

    // Shared LFO timer — replaces per-effect-per-track timers.
    // Fires at 60fps (16ms); tremolo updates every tick, sweep/pan every 3rd tick (~20fps).
    private var lfoTimer:     DispatchSourceTimer? = nil
    private var lfoTickCount: Int = 0
    /// True while the shared LFO timer runs at 16 ms; false at 48 ms (see lfoNeedsFastRate).
    private var lfoFastRate: Bool = true
    // Per-track pending instrument loads — used to coalesce rapid setProgram calls on macOS.
    private var programLoadWork: [Int: DispatchWorkItem] = [:]
    private var anyLFOActive: Bool = false   // precomputed; avoids 3 O(n) contains() at 60fps

    // Guard flag: wired CarPlay fires BOTH routeChangeNotification(.newDeviceAvailable) AND
    // AVAudioEngineConfigurationChange simultaneously on the main queue, producing two sequential
    // restartAudio() calls. The second call finds the engine mid-restart and crashes when
    // loadSoundBankInstrument() or engine.start() collides with the first call's engine.stop().
    private var isRestartingAudio = false

    // Endless / Evolve callbacks — set by AppState.init(); all called on main actor.
    var onApproachingEnd:   (() -> Void)? = nil
    var onSongEndNaturally: (() -> Void)? = nil
    var onOutroStart:       (() -> Void)? = nil
    /// Evolve on a song with no Outro (Ambient Piano): the bar where pass 1 takes over, so the
    /// hand-off fires there instead of when the song ends. Nil everywhere else. AppState sets it
    /// when Evolve starts and clears it when pass 1 begins.
    var evolveHandoverBar: Int? = nil

    // Audio health callbacks — set by AppState.init(); called on main actor.
    // onAudioEngineRestarted: fired at the end of restartAudio() so AppState can re-apply
    // instrument programs (route changes invalidate sampler soundbank buffers).
    var onAudioEngineRestarted: (() -> Void)? = nil
    // onEngineError: fired when engine.start() throws so AppState can log the failure.
    // The Bool is true when the output was Bluetooth, for the Visualizer message.
    var onEngineError: ((String, Bool) -> Void)? = nil
    // onRouteSwitch: the output device changed, e.g. "Switch from WH-1000XM5 to AirPods Pro".
    var onRouteSwitch: ((String) -> Void)? = nil
    #if os(iOS)
    // Failed starts in a row. The first logs the session detail; repeats log one short line.
    private var failedStartStreak = 0
    #endif
    // onEngineRecovered: fired when the first engine.start() failed but the retry worked.
    var onEngineRecovered: ((String) -> Void)? = nil
    // onEngineDiagnostic: session state after every start attempt failed, logged beside the ERROR line.
    var onEngineDiagnostic: ((String) -> Void)? = nil
    // onMissingPatch: fired when loadSoundBankInstrument fails (preset stripped from SF2).
    var onMissingPatch: ((Int, Int) -> Void)? = nil   // (trackIndex, program)
    // onAudioInterrupted: fired on iOS when another app takes audio focus (e.g. Apple Music starts)
    // or when headphones are pulled. PlaybackEngine.stop() has already been called; AppState uses
    // this to stop audioTexture (Chill background loop) and any other non-engine audio, and to log
    // a short status-log line. The String is a short human-readable reason for that log line.
    var onAudioInterrupted: ((String) -> Void)? = nil
    // Set to true once the corresponding callback fires; reset on load(), seek(), switchToPass().
    private var approachingEndFired = false
    private var outroStartFired     = false

    // Kosmic drone fade (intro 0→1, outro 1→0 on boosts[bass] and boosts[pads])
    var kosmicStyle: Bool = false {
        didSet {
            cachedIsKosmicDrift = kosmicStyle && songState?.isKosmicDrift == true
            cachedIsKosmicSpace = kosmicStyle && songState?.isKosmicSpace == true
            if kosmicStyle && kosmicStyle != oldValue { applyKosmicAudio() }
        }
    }
    private var droneFadeTimers: [DispatchSourceTimer?] = [nil, nil]  // [intro, outro]
    // Body entrance fade: tracks with no intro notes fade in over 1 bar at the body downbeat
    private var bodyEntranceFadeTimer: DispatchSourceTimer? = nil

    // Motorik fade (intro 0→1, outro 1→0 on engine.mainMixerNode — all tracks together)
    var motorikStyle: Bool = false {
        didSet { if motorikStyle && motorikStyle != oldValue { applyMotorikAudio() } }
    }
    var chillFade: Bool = false
    private var motorikFadeTimers: [DispatchSourceTimer?] = [nil, nil]  // [intro, outro]

    // Ambient song-level outro fade (mainMixerNode 1→0 over outro or last 4 bars)
    private var ambientOutroFadeTimer: DispatchSourceTimer? = nil

    // Ambient per-note attack/decay fades on boosts[kTrackBass] and boosts[kTrackPads].
    // Each note-on triggers a ramp to 1.0; each note-off triggers a ramp to 0.0.
    // Duration is capped to 1/3 of the note's duration so short notes still sound.
    // Index: [0]=Bass, [1]=Pads. Single shared 20 Hz timer drives both channels — eliminates
    // the 1000+ DispatchSource alloc/cancel cycles that occurred with one timer per note event.
    private var ambientFadeTimer:          DispatchSourceTimer? = nil
    private var ambientNoteFadeActive:     [Bool]   = [false, false]
    private var ambientNoteFadeStartNanos: [UInt64] = [0, 0]
    private var ambientNoteFadeFromVol:    [Float]  = [0, 0]
    private var ambientNoteFadeToVol:      [Float]  = [1, 1]
    private var ambientNoteFadeDuration:   [Double] = [0.5, 0.5]   // stored at note-on; reused at note-off

    // Step-event map: built once at load time for O(1) lookup in onStep.
    // nonisolated(unsafe): written on main actor in load(), read from background timer thread.
    // Writes always happen-before reads (load() runs before play() which starts the timer).
    nonisolated(unsafe) private var stepEventMap: [Int: [(Int, MIDIEvent)]] = [:]

    // Note-off map: keyed by (stepIndex + durationSteps), value = [(trackIndex, noteNumber)].
    // Built alongside stepEventMap; fired directly in onStep — eliminates asyncAfter allocs.
    nonisolated(unsafe) private var noteOffMap: [Int: [(Int, UInt8)]] = [:]

    // Bass slides (ChillBassSlides): keyed by the whole step in which each glide starts, built
    // alongside stepEventMap (which holds the slide's two notes as one) with the seconds-per-step
    // the glide is timed in. The glide sets glideSemis on the wide bend range, so the Vibrato
    // effect rides on it as on Slow Glide; chillSlideBent sends the bend home before the next bass note.
    nonisolated(unsafe) private var bassSlideMap: [Int: BassSlide] = [:]
    nonisolated(unsafe) private var bassSlideSecondsPerStep: Double = 0.1
    nonisolated(unsafe) private var chillSlideBent = false

    // Ambient Zen Slow Glide (ZenBassGlide, AMB-BASS-009): the bass plays one held key per run and
    // bends to each new pitch. Built with stepEventMap and read on stepTimerQueue. glideSemis is the
    // bend now sounding, which the Vibrato effect adds to while the glide owns the bass's bend.
    nonisolated(unsafe) private var zenGlide: ZenBassGlide? = nil
    nonisolated(unsafe) private var glideSemis: Double = 0
    nonisolated(unsafe) private var glideToken = 0
    nonisolated(unsafe) private var glidePrimedScheduler = -1
    nonisolated(unsafe) private var bassBendRangeWide = false

    // Behind-the-beat feel (BeatFixup): seconds the bass and the drum backbeat notes are held
    // back from their grid step. Read in onStep on stepTimerQueue, written under
    // stepTimerQueue.sync by applyBeatFixup. Zero except for a Chill Soho Soul song or a Chill Blues song on an allowed bass.
    nonisolated(unsafe) private var beatBassDelay: Double = 0
    nonisolated(unsafe) private var beatBackbeatDelay: Double = 0
    private var beatFixupOffsets: (bassMs: Int, backbeatMs: Int)? = nil
    /// The Mac test switch (⌘J / ⌃G). On by default, so iPhone and iPad always get the feel.
    private(set) var beatFixupEnabled = true

    // Export tap state — allows cancelExport() to stop capture from outside the tap closure.
    // @unchecked Sendable: written on main actor, read/written from audio thread; done flag is
    // set once and only grows monotonically — no torn reads possible.
    private final class ExportTapState: @unchecked Sendable {
        var frames:        Int64 = 0
        var done:          Bool  = false
        // Fade-out: fadeStartFrame < fadeTotalFrames means a linear 0→silence fade is applied.
        // Int64.max = no fade (default for full-song export).
        var fadeStartFrame:  Int64 = Int64.max
        var fadeTotalFrames: Int64 = 0
    }
    nonisolated(unsafe) private var currentExportTap:        ExportTapState?                        = nil
    nonisolated(unsafe) private var currentExportOnComplete: (@Sendable (Error?) -> Void)?          = nil

    // Intro volume ramp timer (bass + pads: 0 → 1.0 over intro duration)
    private var kosmicIntroFadeTimer:    DispatchSourceTimer? = nil

    private static let compDesc = AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_DynamicsProcessor,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0, componentFlagsMask: 0
    )
    private static let lpDesc = AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_LowPassFilter,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0, componentFlagsMask: 0
    )
    private static let distDesc = AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_Distortion,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0, componentFlagsMask: 0
    )
    private static let distCompGain: Float = 0.707  // −3 dB post-distortion output compensation

    /// SoftClipGain in dB and FinalMix in percent for a track's distortion chip. Motorik Noir
    /// Rhythm gets a lighter setting than every other track: at +6 dB and 50% it was too much
    /// (Zack, 2026-11-10).
    nonisolated static func distortionSettings(noirRhythm: Bool) -> (gainDB: Float, mix: Float) {
        noirRhythm ? (3.0, 30.0) : (6.0, 50.0)
    }
    private func isNoirRhythm(_ trackIndex: Int) -> Bool {
        trackIndex == kTrackRhythm && songState?.motorikNoirVariation == true
    }
    private var scheduler: StepScheduler?

    // MARK: - Song state

    private(set) var songState: SongState? {
        didSet {
            cachedIsBuddhaPulse = songState.map {
                !SongGenerator.currentRules($0.generationLog, track: kTrackDrums) { $0 == "KOS-DRUM-005" }.isEmpty
            } ?? false
        }
    }

    // Incremented each time a new scheduler starts. onStep tasks check this to
    // reject stale callbacks queued before a stop/seek/generate.
    // nonisolated(unsafe): written on main actor, read from background note-off closures.
    // Reads may be slightly stale (one extra stopNote at worst) — acceptable trade-off.
    nonisolated(unsafe) private(set) var currentSchedulerID: Int = 0

    // X-Files delay mute: Lead 1 delay is temporarily disabled during the Ambient whistle block.
    private var xFilesDelayBlockRange: Range<Int>? = nil
    private var xFilesDelayWasEnabled = false

    // Mute/solo state indexed by trackIndex
    var muteState: [Bool] = Array(repeating: false, count: kTrackCount) {
        didSet { applyMuteState() }
    }
    var soloState: [Bool] = Array(repeating: false, count: kTrackCount) {
        didSet { anySoloActive = soloState.contains(true); applyMuteState() }
    }
    private var anySoloActive = false

    // MARK: - Init — engine starts once at launch (spec §Engine setup)

    init() {
        setupEngine()
        #if os(iOS)
        // On iOS, defer engine start to the first play() call. Starting the engine at init
        // activates AVAudioSession immediately, which makes iOS infer "audio in progress"
        // and shows ⏸ on the lock screen transport before any song has played.
        // play() calls setActive(true) + startEngine() when the user first taps Play.
        #else
        startEngine()
        #endif
        #if os(macOS)
        lastOutputName = Self.defaultOutputName()
        registerDefaultOutputListener()
        #endif
        registerAudioNotifications()
    }

    #if os(macOS)
    /// The default output device's name, read from CoreAudio; nil if it can't be read.
    private static func defaultOutputName() -> String? {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID) == noErr,
              deviceID != kAudioObjectUnknown else { return nil }
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioObjectPropertyName
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &name) == noErr,
              let value = name?.takeRetainedValue() else { return nil }
        return value as String
    }
    private var lastOutputName: String? = nil

    /// Logs a Switch line whenever the system's default output device changes. Listening to CoreAudio
    /// directly: the engine's configuration-change notification does not reliably fire for every switch.
    private func registerDefaultOutputListener() {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { [weak self] _, _ in
            guard let self else { return }
            let newName = Self.defaultOutputName()
            if let newName, let old = self.lastOutputName, newName != old {
                self.onRouteSwitch?("Switch from \(old) to \(newName)")
            }
            self.lastOutputName = newName ?? self.lastOutputName
        }
    }
    #endif

    private func registerAudioNotifications() {
        // AVAudioEngineConfigurationChange fires on both Mac and iOS when the hardware
        // config changes (e.g. Bluetooth connects and negotiates a different sample rate,
        // or a USB audio interface is plugged in). The engine auto-stops; restart it.
        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            #if os(macOS)
            // Name the output change before the restart logs, as the iOS route-change handler does.
            // A config change with the same output (a sample rate change) logs no Switch line.
            let newName = Self.defaultOutputName()
            if let newName, let old = self.lastOutputName, newName != old {
                self.onRouteSwitch?("Switch from \(old) to \(newName)")
            }
            self.lastOutputName = newName ?? self.lastOutputName
            #endif
            self.restartAudio()
        }

        #if os(iOS)
        // interruptionNotification fires when another app takes audio focus.
        // On .began: the system has already deactivated our session — stop the scheduler only;
        //   do NOT call setActive(false) (the session is already gone, and notifying others is
        //   wrong here since the interrupting app is already playing).
        // On .ended: do nothing — standard music-app behaviour is to wait for the user to press play.
        //   play() calls setActive(true) + engine restart so no action needed here.
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let typeVal = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeVal),
                  type == .began
            else { return }
            self.stopSchedulerOnly()
            self.onAudioInterrupted?("Stopped by another app")
        }

        // mediaServicesWereResetNotification: iOS restarted its audio daemon, which leaves our
        // engine and session objects stale. Diagnostic only: stop cleanly and log it, so a later
        // -50 can be tied to a reset. Nothing is rebuilt here; Play tries a normal start.
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.stopSchedulerOnly()
            self.onAudioInterrupted?("Audio services were reset by iOS")
        }

        // routeChangeNotification fires when headphones connect or disconnect.
        // Headphones pulled (.oldDeviceUnavailable): stop playback and restart the engine for the
        // new output route — iOS silences audio in this case, so running silently is pointless.
        // New device (.newDeviceAvailable): keep playing, just re-enumerate the output route.
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let reasonVal = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonVal)
            else { return }
            // Log a change of output device by name, so a later -50 can be tied to a headset handoff.
            // Changes that keep the same output write nothing.
            let previous = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let oldName = previous?.outputs.first?.portName ?? "none"
            let newName = AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName ?? "none"
            if oldName != newName { self.onRouteSwitch?("Switch from \(oldName) to \(newName)") }
            switch reason {
            case .oldDeviceUnavailable:
                // Headphones pulled — stop scheduler (don't touch session, restartAudio re-arms it)
                self.stopSchedulerOnly()
                self.onAudioInterrupted?("Stopped, disconnected")
                self.restartAudio()
            case .newDeviceAvailable:
                self.restartAudio()
            default:
                break
            }
        }
        #endif
    }

    // MARK: - Public API

    func load(_ state: SongState) {
        songState = state
        // Update cachedIsKosmicDrift here so it reflects the INCOMING song, not the previous one.
        // kosmicStyle is set before load() is called in AppState, so didSet fires with stale songState.
        cachedIsKosmicDrift = kosmicStyle && state.isKosmicDrift
        cachedIsKosmicSpace = kosmicStyle && state.isKosmicSpace
        approachingEndFired = false
        outroStartFired     = false
        activeVisualizerNotes = []
        pendingVisualizerNotes.removeAll()
        lastVisualizerFlush = .distantPast
        emptyTrackSet = Set((0..<min(state.trackEvents.count, kTrackCount)).filter {
            state.trackEvents[$0].isEmpty
        })
        buildStepEventMap(state: state)
        // Cancel any in-progress note fades before restoring volumes.
        stopAmbientNoteFades()
        stopAmbientOutroFade()
        // Restore volumes that any in-progress intro/outro fade may have left at non-unity values.
        samplers[kTrackBass].volume = trackBaseVolume[kTrackBass]
        samplers[kTrackPads].volume = trackBaseVolume[kTrackPads]
        boosts[kTrackBass].outputVolume = 1.0
        boosts[kTrackPads].outputVolume = 1.0
        engine.mainMixerNode.outputVolume = 1.0
        applyStaticPans()
        // Restore Lead 1 delay if a previous X-Files block was interrupted before its end step.
        if xFilesDelayWasEnabled {
            setEffect(.delay, enabled: true, forTrack: kTrackLead1)
            xFilesDelayWasEnabled = false
        }
        xFilesDelayBlockRange = state.ambientXFilesBlockRange
        // Re-apply mute/solo: the explicit bass/pads volume resets above would undo any
        // active solo state. Must come last so it wins over all the resets above.
        applyMuteState()
    }

    /// The per-track stereo positions for a style. Pure, so the table can be read in a test
    /// without starting an audio engine.
    /// Track order: Lead1=0, Lead2=1, Pads=2, Rhythm=3, Texture=4, Bass=5, Drums=6, LeadSynth=7.
    nonisolated static func staticPans(kosmic: Bool, motorik: Bool, ambient: Bool,
                                       chillPads: Bool, chillSoho: Bool,
                                       kosmicSpace: Bool = false, spaceStereoTwin: Bool = false,
                                       ambientZen: Bool = false, ambientPiano: Bool = false) -> [Float] {
        if ambient && ambientZen {
            // Ambient Zen's bells (docs/Ambient-Zen-plan.md, section 8): Lead 1 left, Lead 2 right
            // of centre, Rhythm further right, where its auto-pan swings around (zenRhythmPanCentred).
            return [-0.60, 0.35, 0.10, 0.60, 0, 0, 0, 0]
        } else if kosmic && kosmicSpace && spaceStereoTwin {
            // KOS-LD2-001 stereo twin: Rhythm and its twin on Lead 2 wide apart on either side, as
            // Magnetic Fields 1's two sequencers; Rhythm's auto-pan holds still.
            return [-0.10, -0.45, 0, 0.45, -0.22, 0, 0, 0]
        } else if kosmic && kosmicSpace {
            // Kosmic Space: Lead 1 about 10% off centre, Lead 2 about 20% on the side opposite
            // Rhythm's home position (Rhythm auto-pans around it), Bass and Drums hard centre,
            // Texture as base Kosmic.
            return [-0.10, -0.20, 0, 0.22, -0.22, 0, 0, 0]
        } else if kosmic {
            return [-0.15, 0.15, 0, 0.22, -0.22, 0, 0, 0]             // LeadSynth: centre
        } else if motorik {
            // Pads and Rhythm panned for separation; Texture rarely used so stays centre
            return [-0.07, 0.07, -0.20, 0.20, 0, 0, 0, 0]
        } else if ambient {
            // Texture stays 0 — auto-pan LFO controls it dynamically. Base Ambient spreads Pads
            // and Rhythm wide on opposite sides (Zack, 2026-11-22); Ambient Piano keeps its old pans.
            return ambientPiano ? [-0.20, 0.20, 0.10, -0.15, 0, 0, 0, 0]
                                : [-0.20, 0.20, 0.35, -0.40, 0, 0, 0, 0]
        } else if chillPads && chillSoho {
            // As base Chill, but the horn stabs sit right of centre — a horn section off to one
            // side of the stage, out of the way of Lead 2 and the rhythm part.
            return [-0.18, 0.20, -0.10, 0.15, 0.30, 0, 0, 0]
        } else if chillPads {
            return [-0.18, 0.20, -0.10, 0.15, 0, 0, 0, 0]
        } else {
            return [0, 0, 0, 0, 0, 0, 0, 0]
        }
    }

    private func applyStaticPans() {
        trackStaticPan = Self.staticPans(kosmic: kosmicStyle, motorik: motorikStyle,
                                         ambient: ambientMode, chillPads: chillPadsMode,
                                         chillSoho: chillSohoMode,
                                         kosmicSpace: songState?.isKosmicSpace == true,
                                         spaceStereoTwin: kosmicStyle && songState?.isSpaceStereoTwin == true,
                                         ambientZen: ambientMode && cachedIsAmbientZen,
                                         ambientPiano: ambientMode && cachedIsAmbientPiano)
        cachedSpaceStereoTwin = kosmicStyle && songState?.isSpaceStereoTwin == true
        for i in 0..<boosts.count {
            boosts[i].pan = trackStaticPan[i]
        }
    }

    private func buildStepEventMap(state: SongState) {
        var map:    [Int: [(Int, MIDIEvent)]] = [:]
        var offMap: [Int: [(Int, UInt8)]]    = [:]
        // A Slow Glide song plays the glide's held keys on the bass in place of the written notes.
        let glide = ZenBassGlide.make(for: state)
        // A Chill slide plays its two notes as one held note, bent from the first pitch to the second.
        let slides = glide == nil ? ChillBassSlides.slides(for: state) : [:]
        for trackIndex in 0..<kTrackCount {
            let events = trackIndex == kTrackBass && glide != nil ? glide!.played
                : trackIndex == kTrackBass ? ChillBassSlides.played(state.events(forTrack: trackIndex), slides: slides)
                : state.events(forTrack: trackIndex)
            for ev in events {
                map[ev.stepIndex, default: []].append((trackIndex, ev))
                offMap[ev.stepIndex + ev.durationSteps, default: []].append((trackIndex, ev.note))
            }
        }
        // Sync to stepTimerQueue so the assignment can't race with an in-flight onStep read.
        // The timer fires on stepTimerQueue (serial), so this sync waits for any running
        // tick to finish before writing, and blocks the timer until both writes are done.
        let slideStarts = Dictionary(slides.values.map { (Int($0.glideStart.rounded(.down)), $0) },
                                     uniquingKeysWith: { a, _ in a })
        stepTimerQueue.sync {
            stepEventMap = map
            noteOffMap   = offMap
            bassSlideMap = slideStarts
            bassSlideSecondsPerStep = state.frame.secondsPerStep
            // When the held keys change (a new song, or a bass regeneration mid-song), the old key's
            // note-off may not be in the new map, so the bass is released now and the next step
            // primes the new run. Any other change (another track regenerated) leaves it sounding.
            if glide?.played != zenGlide?.played {
                if glide != nil || zenGlide != nil {
                    samplers[kTrackBass].sendController(123, withValue: 0, onChannel: gmChannel(kTrackBass))
                }
                glideToken += 1             // any glide still ramping stops
                glidePrimedScheduler = -1
            }
            zenGlide = glide
            // A Chill song with slides: the wide range, so a slide of up to a fourth fits, centred.
            if glide == nil && !slides.isEmpty {
                glideToken += 1             // any slide still ramping stops
                setBassBendRange(UInt8(ChillBassSlides.bendRange))
                sendBassBend(0)
                bassBendRangeWide = true
                glideSemis = 0
                chillSlideBent = false
            }
            // Any other song: the bass's bend goes back to the GM range of 2, centred, so the
            // Vibrato effect keeps its depth.
            else if glide == nil && bassBendRangeWide {
                setBassBendRange(2)
                sendBassBend(0)
                bassBendRangeWide = false
                glideSemis = 0
            }
        }
        beatFixupOffsets = BeatFixup.offsets(for: state)
        applyBeatFixup()
    }

    func setBeatFixupEnabled(_ enabled: Bool) {
        beatFixupEnabled = enabled
        applyBeatFixup()
    }

    private func applyBeatFixup() {
        let o = beatFixupEnabled ? beatFixupOffsets : nil
        stepTimerQueue.sync {
            beatBassDelay     = Double(o?.bassMs ?? 0) / 1000
            beatBackbeatDelay = Double(o?.backbeatMs ?? 0) / 1000
        }
    }

    /// Seconds to hold a note back from its step: the bass, and the drum backbeat voices only.
    nonisolated private func beatDelay(track: Int, note: UInt8) -> Double {
        if track == kTrackBass { return beatBassDelay }
        if track == kTrackDrums && BeatFixup.backbeatNotes.contains(note) { return beatBackbeatDelay }
        return 0
    }

    func play() {
        guard !isPlaying, let state = songState else { return }
        #if os(iOS)
        // Re-activate the session (deactivated by the previous stop()) and restart the engine
        // if it was suspended when the session deactivated. setActive must precede engine.start().
        try? AVAudioSession.sharedInstance().setActive(true)
        // If every start attempt failed (already logged), stay stopped rather than advance silently.
        if !engine.isRunning && !startEngine() { return }
        #endif
        // Resume from current playhead position (currentStep already set correctly)
        isPlaying = true
        resumeSharedLFO()
        currentSchedulerID += 1
        let schedulerID = currentSchedulerID

        if kosmicStyle && currentStep == 0 {
            // Zero volumes first, then delay the scheduler start.
            // AVAudioMixerNode.outputVolume has ~1 render-cycle latency (~10 ms) before the
            // render thread sees the new value. Without the delay, the scheduler fires step-0
            // notes immediately and the first render cycle executes at the old volume (1.0),
            // producing the audible startup pop. Waiting 50 ms guarantees at least one full
            // render cycle passes at volume=0 before any note reaches the audio graph.
            boosts[kTrackBass].outputVolume = 0.0
            boosts[kTrackPads].outputVolume = 0.0
            engine.mainMixerNode.outputVolume = 0.0
            DispatchQueue.main.asyncAfter(deadline: .now() + StartGuard.introHoldSeconds) { [weak self] in
                guard let self, self.isPlaying, self.currentSchedulerID == schedulerID else { return }
                let sched = StepScheduler(engine: self, songState: state, startStep: 0, schedulerID: schedulerID)
                self.scheduler = sched
                sched.start()
                self.recordPlaybackStart(step: 0, state: state)
                self.startKosmicDroneFades(state: state)
            }
        } else if (motorikStyle || chillFade) && currentStep == 0 && state.structure.introSection != nil {
            // Same pop-prevention as Kosmic: zero master before first note fires.
            engine.mainMixerNode.outputVolume = 0.0
            DispatchQueue.main.asyncAfter(deadline: .now() + StartGuard.introHoldSeconds) { [weak self] in
                guard let self, self.isPlaying, self.currentSchedulerID == schedulerID else { return }
                let sched = StepScheduler(engine: self, songState: state, startStep: 0, schedulerID: schedulerID)
                self.scheduler = sched
                sched.start()
                self.recordPlaybackStart(step: 0, state: state)
                self.startMotorikFades(state: state)
            }
        } else {
            // Ambient: start with boost at 0 from the top so the first note fades in cleanly.
            // Not Zen: it skips the per-note boost ramp, so nothing would raise these again except
            // an abrupt jump, which the cathedral reverb and echoes would repeat as a pop.
            if ambientMode && !cachedIsAmbientZen && currentStep == 0 {
                boosts[kTrackBass].outputVolume = 0.0
                boosts[kTrackPads].outputVolume = 0.0
            }
            // Chill pads: same — start silent so the first pad note fades in rather than snapping on.
            if chillPadsMode && currentStep == 0 {
                boosts[kTrackPads].outputVolume = 0.0
            }
            // From the top of a song, wait 200 ms of silence so a loud bar-1 start is not
            // instant. Resume from mid-song starts immediately. Export uses this same path.
            let startStep = currentStep
            // Pop guard (StartGuard): master held at 0 through the gap, then the shared ramp.
            if startStep == 0 { engine.mainMixerNode.outputVolume = 0.0 }
            let launch: () -> Void = { [weak self] in
                guard let self, self.isPlaying, self.currentSchedulerID == schedulerID else {
                    // Stopped during the gap: do not leave the master at 0 for the next play or seek.
                    if let self, self.currentSchedulerID == schedulerID, !self.isPlaying {
                        self.engine.mainMixerNode.outputVolume = 1.0
                    }
                    return
                }
                let sched = StepScheduler(engine: self, songState: state, startStep: startStep, schedulerID: schedulerID)
                self.scheduler = sched
                sched.start()
                self.recordPlaybackStart(step: startStep, state: state)
                if self.kosmicStyle               { self.startKosmicDroneFades(state: state) }
                if self.motorikStyle || self.chillFade { self.startMotorikFades(state: state) }
                if self.ambientMode               { self.startAmbientOutroFade(state: state, schedulerID: schedulerID) }
                if startStep == 0 { self.startPopGuardRamp(schedulerID: schedulerID) }
            }
            if startStep == 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + StartGuard.gapSeconds, execute: launch)
            } else {
                launch()
            }
        }
    }

    /// StartGuard's ramp: master 0.15 to 1.0 in five 20 ms steps, to absorb any DSP-init transient.
    /// Called as the first notes fire, by Kosmic's intro start and by the no-intro start in play().
    private func startPopGuardRamp(schedulerID: Int) {
        engine.mainMixerNode.outputVolume = StartGuard.level(afterStep: 0)
        for i in 1...StartGuard.rampSteps {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * StartGuard.rampStepSeconds) { [weak self] in
                guard let self, self.currentSchedulerID == schedulerID else { return }
                self.engine.mainMixerNode.outputVolume = StartGuard.level(afterStep: i)
            }
        }
    }

    func stop() {
        stopSchedulerOnly()
        // AVAudioSession stays active — deactivating it on every Stop button press suspends
        // the engine and can clear AUSampler soundbank state, causing silence on the next Play.
        // The session is only deactivated by the OS when another app takes audio focus
        // (interruptionNotification .began), which is the correct trigger.
    }

    #if os(iOS)
    /// Pause the engine without releasing it (preserves AUSampler soundbank state).
    /// Called when the app backgrounds while stopped so AppState can deactivate
    /// AVAudioSession — an active session causes iOS to show ⏸ on the lock screen.
    func pauseEngine() {
        guard engine.isRunning else { return }
        engine.pause()
    }
    #endif

    /// Instantly silences master output without stopping the scheduler or resetting audio units.
    /// Use before presenting a system sheet (share, document picker) to avoid the click that
    /// reverb.reset() + allNotesOff() would cause. The scheduler keeps running silently.
    func muteOutput() { engine.mainMixerNode.outputVolume = 0 }

    /// Restores master volume after a sheet is dismissed. Ramps up over one render cycle.
    func unmuteOutput() { engine.mainMixerNode.outputVolume = 1 }

    /// Fades master volume 1→0 over `duration` seconds then stops playback.
    /// Called by the sleep timer. Uses 50 evenly-spaced main-queue dispatches —
    /// negligible CPU, same pattern as the Motorik/Ambient outro fades.
    func fadeOutAndStop(duration: TimeInterval) {
        let steps = 50
        let interval = duration / Double(steps)
        let startVolume = engine.mainMixerNode.outputVolume
        for i in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + interval * Double(i)) { [weak self] in
                guard let self else { return }
                let t = Float(i) / Float(steps)
                self.engine.mainMixerNode.outputVolume = startVolume * (1.0 - t)
                if i == steps {
                    self.stop()
                    self.engine.mainMixerNode.outputVolume = 1.0  // ready for next Play
                }
            }
        }
    }

    /// Clears the reverb and delay buffers so a tail cannot sound later, when the master volume
    /// is next raised. Call it while the master is silent or the song is stopped.
    private func clearEffectTails() {
        reverbBusLarge.reset(); reverbBusSmall.reset()
        for del in delays { del.reset() }
    }

    /// Stop the scheduler and clean up playback state without touching the AVAudioSession.
    /// Used by system-driven stop paths (interruption, headphone pull, route change) where
    /// the session is already deactivated by iOS — calling setActive(false) there is wrong.
    private func stopSchedulerOnly() {
        scheduler?.stop()
        scheduler = nil
        isPlaying = false
        playbackSecondsPerStep = 0   // the playhead falls back to displayStep
        // Leave playhead in place — user can resume from here with Play
        allNotesOff()
        stopKosmicDroneFades()
        stopMotorikFades()
        stopAmbientNoteFades()
        stopAmbientOutroFade()
        cancelFilterTide()
        // Stop any active pan LFOs so phase state doesn't bleed into the next song.
        for i in 0..<kTrackCount where panEnabled[i] { stopPan(forTrack: i) }
        stopSharedLFOIfIdle()   // no LFO wakeups while stopped (isPlaying is now false)
        scheduleVisualizerDrain()
        // Clear reverb/delay buffers so tails don't bleed through when volume
        // is restored for the next song — applies to all styles.
        clearEffectTails()
    }

    /// Stop and restart the AVAudioEngine so it re-enumerates the output device.
    /// Call this when the user connects or disconnects headphones or Bluetooth audio.
    func restartAudio() {
        // Wired CarPlay triggers BOTH routeChangeNotification(.newDeviceAvailable) AND
        // AVAudioEngineConfigurationChange on the main queue in the same event loop cycle.
        // The second call would find the engine mid-restart and crash — guard against it.
        guard !isRestartingAudio else { return }
        isRestartingAudio = true
        defer { isRestartingAudio = false }

        #if os(iOS)
        // Capture playing state before stopSchedulerOnly() clears isPlaying.
        let wasPlaying = isPlaying
        #endif
        // Stop the scheduler first — prevents startNote/stopNote calls on the stepTimerQueue
        // thread from racing with engine.stop() and loadSoundBankInstrument() below.
        // stopSchedulerOnly() calls allNotesOff() internally, so no separate call needed.
        stopSchedulerOnly()
        // Let the All Notes Off in stopSchedulerOnly() render before the engine stops: every
        // patch reloads below, and a load onto a sampler with live voices can leave one stuck
        // (see loadPatch). If the route change already stopped the engine, nothing can render.
        if engine.isRunning { Thread.sleep(forTimeInterval: Self.loadSilenceSeconds) }
        engine.stop()
        currentProgram    = Array(repeating: 255, count: kTrackCount)
        currentBankMSB    = Array(repeating: 0,   count: kTrackCount)
        cachedDrumProgram    = 255
        cachedLead1Program   = 255
        cachedLead2Program   = 255
        cachedIsAmbientPiano  = false
        cachedIsKosmicDrift   = false
        #if !os(iOS)
        // macOS: start now; setProgram() works with the engine running.
        startEngine()
        #endif
        onAudioEngineRestarted?()
        #if os(iOS)
        // iOS: restart the engine and scheduler if we were playing.
        // .oldDeviceUnavailable: stopSchedulerOnly() called before restartAudio() → wasPlaying=false
        //   → stays stopped; user must press Play to resume through the built-in speaker.
        // .newDeviceAvailable (Bluetooth, wired CarPlay): wasPlaying=true → auto-resume.
        //   play() finds engine.isRunning=true (just started) and isPlaying=false (cleared by
        //   stopSchedulerOnly()), so it skips startEngine() and goes straight to the scheduler.
        if wasPlaying, startEngine() { play() }
        #endif
    }

    /// Clears the loaded-program dedup cache so the next setProgram() call for every
    /// track forces a fresh loadSoundBankInstrument(), regardless of the previous program.
    /// Final write of cachedIsKosmicDrift — called at the end of applyCurrentInstrumentsToPlayback()
    /// so the audio thread always sees the correct value regardless of intermediate resets.
    func updateKosmicDriftCache(_ isDrift: Bool) {
        cachedIsKosmicDrift = kosmicStyle && isDrift
        cachedIsKosmicSpace = kosmicStyle && songState?.isKosmicSpace == true
    }

    /// Called on iOS before applyCurrentInstrumentsToPlayback() so that route-change engine
    /// restarts (which reset AUSampler state) are followed by a full reload of all tracks.
    func invalidateProgramCache() {
        currentProgram    = Array(repeating: 255, count: kTrackCount)
        currentBankMSB    = Array(repeating: 0,   count: kTrackCount)
        cachedDrumProgram    = 255
        cachedLead1Program   = 255
        cachedLead2Program   = 255
        cachedIsAmbientPiano  = false
        // cachedIsKosmicDrift intentionally NOT reset here — it reflects song state set in load(),
        // not instrument program cache. Resetting it here caused the Drift kick reduction to silently
        // stop working on iOS (invalidateProgramCache is called during applyCurrentInstruments).
    }

    /// Stop the engine once before a batch of setProgram() calls.
    /// On iOS, loadSoundBankInstrument() must be called while the engine is stopped to
    /// commit the soundbank — calling it while running appears to succeed but produces silence.
    /// Returns true if the engine was running and was stopped; false if already stopped.
    /// Caller must call endBatchLoad() only when this returns true.
    @discardableResult
    func beginBatchLoad() -> Bool {
        guard engine.isRunning else { return false }
        engine.stop()
        return true
    }

    /// Restart the engine after a batch of setProgram() calls initiated by beginBatchLoad().
    /// startEngine() activates the AVAudioSession before engine.start() so the engine opens
    /// onto a live audio route, not a null one.
    func endBatchLoad() {
        startEngine()
    }

    /// Resets the playhead to bar 1 without requiring a loaded song.
    func resetPlayhead() {
        currentStep = 0
        displayStep = 0
        currentBar  = 0
        activeVisualizerNotes = []
        pendingVisualizerNotes.removeAll()
        lastVisualizerFlush = .distantPast
    }

    // MARK: - Step callback (called by StepScheduler on a background queue)

    /// Thread-safe snapshot of the audio engine's last render time.
    /// StepScheduler reads this on the timer thread to anchor step deadlines
    /// to the audio hardware crystal clock rather than to mach_absolute_time alone.
    nonisolated var lastRenderTime: AVAudioTime? { engine.outputNode.lastRenderTime }

    nonisolated func onStep(_ step: Int, bar: Int, schedulerID: Int) {
        guard currentSchedulerID == schedulerID else { return }
        // Bind both maps once — eliminates 4 redundant re-lookups in the main.async block.
        let noteOffs = noteOffMap[step]   ?? []
        let noteOns  = stepEventMap[step] ?? []
        // Fire note-offs first — pre-computed at load time, no asyncAfter allocations.
        // Chill Pads note-offs are deferred: stopNote fires after the boost fade-out completes
        // (see main.async block below), so the audio has time to fade before the note cuts.
        for (trackIndex, note) in noteOffs {
            if chillPadsMode && trackIndex == kTrackPads { continue }
            // A delayed note-on needs a note-off delayed by the same amount, so the gate keeps
            // its length. Offs are submitted before ons, so at equal delay an off still lands
            // ahead of a same-pitch on at that step.
            let delay = beatDelay(track: trackIndex, note: note)
            if delay > 0 {
                stepTimerQueue.asyncAfter(deadline: .now() + delay) { [self] in
                    guard currentSchedulerID == schedulerID else { return }
                    samplers[trackIndex].stopNote(note, onChannel: gmChannel(trackIndex))
                }
                continue
            }
            samplers[trackIndex].stopNote(note, onChannel: gmChannel(trackIndex))
        }
        // Slow Glide: the bend for this step goes out before the key is struck.
        if let glide = zenGlide {
            let bassStrikes = noteOns.contains { $0.0 == kTrackBass }
            stepGlide(glide, step: step, bassStrikes: bassStrikes, schedulerID: schedulerID)
        }
        // Chill bass slide: the glide starts inside this step and lands on the target's start,
        // late by the bass's behind-the-beat delay as its notes are.
        if let slide = bassSlideMap[step] {
            let offset = (slide.glideStart - Double(step)) * bassSlideSecondsPerStep + beatDelay(track: kTrackBass, note: 0)
            startChillSlide(slide, after: offset, schedulerID: schedulerID)
        }
        // Fire note-ons — AVAudioUnitSampler.startNote() is thread-safe.
        for (trackIndex, ev) in noteOns {
            let channel = gmChannel(trackIndex)
            // 808 Kit (GM program 25): tom slots have cheesy synthesized 808 toms — substitute
            // with kick/snare/open-hat so Bonham-style cascades sound like 808-appropriate fills.
            // Low/mid toms (≤45) → kick; hiMid tom (48) → snare; hi tom (50) → open hi-hat.
            //
            // Machine Kit (program 24): its electronic tom slots produce space-age bloop/beep hits that
            // clash with Motorik Noir's cold, austere aesthetic. Remap: toms → snare, crash → ride
            // (klangy and sustained). Kosmic Space keeps the bloops, so the remap skips it.
            // Velocity: native Machine Kit kick/snare/hat fire at 88% to tame harshness. Remapped
            // toms keep their original velocity — they were already moderate and scaling makes them
            // inaudible (e.g. an intro pickup tom at vel 78 → kick at vel 68 disappears entirely).
            // The drum kits' note and velocity mapping (808 and Machine Kit toms, Machine Kit 88%,
            // Drift and Buddha Pulse snares) lives in MixAutomation.drumFire, which the export uses too.
            let fireNote: UInt8
            let fireVelocity: UInt8
            if trackIndex == kTrackDrums {
                (fireNote, fireVelocity) = MixAutomation.drumFire(
                    note: ev.note, velocity: ev.velocity, program: cachedDrumProgram,
                    kosmicSpace: cachedIsKosmicSpace, kosmicDrift: cachedIsKosmicDrift,
                    buddhaPulse: cachedIsBuddhaPulse)
            } else {
                fireNote = ev.note; fireVelocity = ev.velocity
            }
            func fire() {
                if trackLoading[trackIndex] { return }   // patch loading on this track; see loadPatch
                // After a slide the bend goes home just before the next bass note is struck.
                if trackIndex == kTrackBass && chillSlideBent {
                    glideToken += 1
                    chillSlideBent = false
                    glideSemis = 0
                    sendBassBend(0)
                }
                samplers[trackIndex].startNote(fireNote, withVelocity: fireVelocity, onChannel: channel)
            }
            let delay = beatDelay(track: trackIndex, note: ev.note)
            if delay > 0 {
                stepTimerQueue.asyncAfter(deadline: .now() + delay) { [self] in
                    guard currentSchedulerID == schedulerID else { return }
                    fire()
                }
            } else {
                fire()
            }
        }
        // Minimal main-actor hop: update @Published playhead and handle X-Files delay mute.
        // Ambient fade loops are skipped on silent steps (~75% of steps have no events).
        let hasEvents = !noteOffs.isEmpty || !noteOns.isEmpty
        DispatchQueue.main.async { [weak self] in
            guard let self, self.currentSchedulerID == schedulerID else { return }
            self.currentStep = step
            if bar != self.currentBar { self.currentBar = bar }
            // displayStep is a plain var (not @Published) — update every step so
            // the playhead has an accurate fallback when stopped.
            self.displayStep = step
            // Notify DAW-scroll and annotation subscriber (AppState) without firing
            // objectWillChange — currentStep is now a plain var, not @Published.
            self.stepPublisher.send(step)
            let sps = self.songState?.frame.secondsPerStep ?? 0.1
            // Accumulate note-ons into pending buffer; flush to @Published array at ≤12fps.
            // This collapses append + prune into one objectWillChange per frame instead of
            // firing separately on every step — eliminates AppKit layout scans at step rate.
            if !noteOns.isEmpty {
                let now = Date()
                // Notes starting together on one track get a horizontal slot (low pitch left) so
                // stacked orbs do not sit on top of each other. Computed once here, not per frame.
                self.pendingVisualizerNotes.append(contentsOf: noteOns.enumerated().map { (i, pair) in
                    let (trackIdx, ev) = pair
                    var same = 0, rank = 0
                    for (j, other) in noteOns.enumerated() where other.0 == trackIdx {
                        same += 1
                        if other.1.note < ev.note || (other.1.note == ev.note && j < i) { rank += 1 }
                    }
                    var vn = VisualizerNote(trackIndex: trackIdx, note: ev.note,
                                            velocity: ev.velocity, birthDate: now,
                                            durationSteps: ev.durationSteps,
                                            noteDurationSecs: Double(ev.durationSteps) * sps)
                    if same > 1 {
                        vn.xSlot = Double(rank) - Double(same - 1) / 2.0
                    } else if trackIdx == kTrackPads || trackIdx == kTrackRhythm {
                        // Single notes arriving within 4 steps of the last one on this track form a
                        // run (an arpeggio) and zigzag sideways; a longer gap starts a new run.
                        if now.timeIntervalSince(self.orbRunLast[trackIdx]) <= 4.0 * sps {
                            self.orbRunIndex[trackIdx] += 1
                        } else {
                            self.orbRunIndex[trackIdx] = 0
                        }
                        self.orbRunLast[trackIdx] = now
                        // The first note of a run stays centred until a second one joins it.
                        let k = self.orbRunIndex[trackIdx]
                        vn.xSlot = k == 0 ? 0 : Self.orbRunSlots[(k - 1) % Self.orbRunSlots.count]
                    }
                    return vn
                })
            }
            let flushNow = Date()
            if flushNow.timeIntervalSince(self.lastVisualizerFlush) >= (1.0 / 12.0) {
                self.lastVisualizerFlush = flushNow
                // Assign only when notes were added or pruned. The visualizer picks the list up on
                // its next frame; only an empty/non-empty change re-renders it (VisualizerFeed.hasNotes).
                let isExpired = { (n: VisualizerNote) in flushNow.timeIntervalSince(n.birthDate) > n.orbLifetime + 0.5 }
                if !self.pendingVisualizerNotes.isEmpty || self.activeVisualizerNotes.contains(where: isExpired) {
                    var notes = self.activeVisualizerNotes
                    notes.append(contentsOf: self.pendingVisualizerNotes)
                    self.pendingVisualizerNotes.removeAll(keepingCapacity: true)
                    notes.removeAll(where: isExpired)
                    if notes.count > 80 { notes.removeFirst(notes.count - 80) }
                    self.activeVisualizerNotes = notes  // single assignment
                }
            }
            // Ambient per-note attack/decay: fade boost up on note-on, down on note-off.
            // Attack duration = min(500ms, noteDuration/3) so short notes still sound.
            // The chosen duration is stored per-track and reused for the matching note-off.
            // Ambient Zen skips it on both: its pad voices and bass joins overlap, and one ramp per
            // track would duck the notes still sounding at every note-off.
            if hasEvents, self.ambientMode, !self.cachedIsAmbientZen {
                for (trackIndex, ev) in noteOns {
                    if trackIndex == kTrackBass || trackIndex == kTrackPads {
                        let noteSecs  = Double(ev.durationSteps) * sps
                        let fadeSecs  = min(0.5, max(0.03, noteSecs / 3.0))
                        let idx       = trackIndex == kTrackBass ? 0 : 1
                        self.ambientNoteFadeDuration[idx] = fadeSecs
                        self.startAmbientBoostFade(trackIndex: trackIndex, toVolume: 1.0, duration: fadeSecs)
                    }
                }
                for (trackIndex, _) in noteOffs {
                    if trackIndex == kTrackBass || trackIndex == kTrackPads {
                        let idx      = trackIndex == kTrackBass ? 0 : 1
                        let fadeSecs = self.ambientNoteFadeDuration[idx]
                        self.startAmbientBoostFade(trackIndex: trackIndex, toVolume: 0.0, duration: fadeSecs)
                    }
                }
            }
            // Chill per-note pads fade: same boost-node ramp as Ambient, Pads track only.
            // Also resets sweep phase to bottom of cycle (filter fully closed) on each note-on,
            // so every chord starts dark and sweeps upward — then back down before it ends.
            if self.chillPadsMode {
                for (trackIndex, ev) in noteOns {
                    if trackIndex == kTrackPads {
                        let noteSecs = Double(ev.durationSteps) * sps
                        let fadeSecs = min(1.0, max(0.1, noteSecs / 4.0))
                        self.ambientNoteFadeDuration[1] = fadeSecs
                        self.startAmbientBoostFade(trackIndex: kTrackPads, toVolume: 1.0, duration: fadeSecs)
                        // Sync sweep to chord: reset phase to -π/2 so filter starts at 300 Hz (fully closed)
                        // and sweeps open naturally over the chord duration.
                        if self.sweepEnabled[kTrackPads] {
                            self.sweepPhase[kTrackPads] = -1.5708
                        }
                    }
                }
                for (trackIndex, note) in noteOffs {
                    if trackIndex == kTrackPads {
                        let fadeSecs = self.ambientNoteFadeDuration[1]
                        self.startAmbientBoostFade(trackIndex: kTrackPads, toVolume: 0.0, duration: fadeSecs)
                        // Defer stopNote until after the fade completes so the audio fades rather than cuts.
                        // Capture schedulerID so a stop/seek during the fade window cancels the stale stopNote.
                        let channel    = self.gmChannel(kTrackPads)
                        let capturedID = self.currentSchedulerID
                        DispatchQueue.main.asyncAfter(deadline: .now() + fadeSecs) { [weak self] in
                            guard let self, self.currentSchedulerID == capturedID else { return }
                            self.samplers[kTrackPads].stopNote(note, onChannel: channel)
                        }
                    }
                }
            }
            // Mute Lead 1 delay at block start; restore at block end (4 bars later).
            if let range = self.xFilesDelayBlockRange {
                if step == range.lowerBound {
                    self.xFilesDelayWasEnabled = !self.delays[kTrackLead1].auAudioUnit.shouldBypassEffect
                    if self.xFilesDelayWasEnabled {
                        self.setEffect(.delay, enabled: false, forTrack: kTrackLead1)
                    }
                } else if step == range.upperBound {
                    if self.xFilesDelayWasEnabled {
                        self.setEffect(.delay, enabled: true, forTrack: kTrackLead1)
                        self.xFilesDelayWasEnabled = false
                    }
                }
            }
            // Endless: fire approaching-end 8 bars before Outro starts (or immediately for short songs).
            // approachingEndFired resets on load() and seek() so it fires exactly once per song.
            if let cb = self.onApproachingEnd, !self.approachingEndFired,
               let state = self.songState {
                let totalBars  = state.frame.totalBars
                let outroStart = state.structure.outroSection?.startBar ?? totalBars
                let triggerStep = max(0, outroStart * 16 - 192)  // 12 bars = 192 steps
                if step >= triggerStep || (step == 0 && totalBars < 16) {
                    self.approachingEndFired = true
                    cb()
                }
            }
            // Evolve: fire once when playhead first reaches the Outro section start.
            if let cb = self.onOutroStart, !self.outroStartFired,
               let outroBar = self.songState?.structure.outroSection?.startBar ?? self.evolveHandoverBar,
               bar >= outroBar {
                self.outroStartFired = true
                cb()
            }
        }
    }

    // Called by StepScheduler when song ends — leave playhead at end position so
    // atLimit closures in HoldRepeater see the final bar and stop correctly.
    // AppState.play() detects the end position and rewinds to bar 1 before playing.
    nonisolated func onSongEnd() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.scheduler?.stop()
            self.scheduler = nil
            self.isPlaying = false
            // Keep currentStep / currentBar at their last-set values (end of song)
            self.allNotesOff()
            // Motorik, Chill and Ambient fade the master mixer, which sits after the reverb and
            // delay sends, so those buffers still hold their tail while the master is at 0. The
            // stop*Fades calls below restore the master to 1.0 and would expose that tail as a
            // short hiccup after the song ends. Clear the buffers first, while the master is
            // still silent (a manual Stop does the same in stopSchedulerOnly). Kosmic fades
            // before the sends, its master stays at 1.0, and it is left exactly as before.
            if self.engine.mainMixerNode.outputVolume < 0.02 {
                self.clearEffectTails()
            }
            self.stopKosmicDroneFades()
            self.stopMotorikFades()
            self.stopAmbientNoteFades()
            self.stopAmbientOutroFade()
            self.cancelFilterTide()
            self.stopSharedLFOIfIdle()
            self.scheduleVisualizerDrain()
            self.onSongEndNaturally?()
        }
    }

    // MARK: - Seek (restart scheduler from a new position)

    func seek(toStep newStep: Int) {
        guard let state = songState else { return }
        let totalSteps = state.frame.totalBars * 16
        let clampedStep = max(0, min(newStep, totalSteps - 1))
        approachingEndFired = false
        outroStartFired     = false
        if isPlaying {
            scheduler?.stop()
            scheduler = nil
            allNotesOff()
            stopKosmicDroneFades()
            stopMotorikFades()
            stopAmbientNoteFades()
            stopAmbientOutroFade()
            cancelFilterTide()   // a rewind replays the tide from its bar; one still running would block it
            currentStep = clampedStep
            displayStep = clampedStep
            currentBar  = clampedStep / 16
            currentSchedulerID += 1
            let sched = StepScheduler(engine: self, songState: state, startStep: clampedStep, schedulerID: currentSchedulerID)
            scheduler = sched
            sched.start()
            recordPlaybackStart(step: clampedStep, state: state)
            if kosmicStyle               { startKosmicDroneFades(state: state) }
            if motorikStyle || chillFade { startMotorikFades(state: state) }
            if ambientMode               { startAmbientOutroFade(state: state, schedulerID: currentSchedulerID) }
        } else {
            currentStep = clampedStep
            displayStep = clampedStep
            currentBar  = clampedStep / 16
        }
    }

    // MARK: - Real-time tempo change

    /// Updates the step-timer interval to match a new BPM without restarting the song.
    /// If playing, the current scheduler is swapped out from the current playhead position.
    func setTempo(_ bpm: Int) {
        guard let state = songState else { return }
        let newFrame = state.frame.withTempo(bpm)
        songState = state.withFrame(newFrame)
        guard isPlaying else { return }
        scheduler?.stop()
        scheduler = nil
        allNotesOff()
        currentSchedulerID += 1
        let sched = StepScheduler(engine: self, songState: songState!, startStep: currentStep, schedulerID: currentSchedulerID)
        scheduler = sched
        sched.start()
        recordPlaybackStart(step: currentStep, state: songState!)
    }

    // MARK: - Evolve pass swap

    /// Hot-swap to an Evolve pass state without resetting audio effects or volumes.
    /// Stops the current scheduler, rebuilds the step-event map atomically, and restarts
    /// from bar 0 using the pass state's shorter totalBars. Called on main actor.
    func switchToPass(_ passState: SongState) {
        songState           = passState
        approachingEndFired = false
        outroStartFired     = false
        scheduler?.stop()
        scheduler = nil
        allNotesOff()
        buildStepEventMap(state: passState)
        currentStep = 0
        displayStep = 0
        currentBar  = 0
        activeVisualizerNotes = []
        pendingVisualizerNotes.removeAll()
        lastVisualizerFlush = .distantPast
        currentSchedulerID += 1
        // Always restart — switchToPass is called mid-Evolve; onSongEnd sets isPlaying=false
        // before the callback fires, so we can't rely on that flag here.
        isPlaying = true
        resumeSharedLFO()
        let sched = StepScheduler(engine: self, songState: passState,
                                  startStep: 0, schedulerID: currentSchedulerID)
        scheduler = sched
        sched.start()
        recordPlaybackStart(step: 0, state: passState)
    }

    /// Loads a new SongState and immediately starts playing from `startStep`.
    /// Used by Evolve mode to extend the display mid-song without resetting to bar 0.
    /// Always restarts the scheduler regardless of current isPlaying state.
    func loadAndPlay(state: SongState, fromStep startStep: Int) {
        songState           = state
        approachingEndFired = false
        outroStartFired     = false
        scheduler?.stop()
        scheduler = nil
        allNotesOff()
        stopKosmicDroneFades()
        stopMotorikFades()
        stopAmbientNoteFades()
        stopAmbientOutroFade()
        buildStepEventMap(state: state)
        let totalSteps = state.frame.totalBars * 16
        currentStep = max(0, min(startStep, totalSteps - 1))
        displayStep = currentStep
        currentBar  = currentStep / 16
        currentSchedulerID += 1
        isPlaying = true
        resumeSharedLFO()
        let sched = StepScheduler(engine: self, songState: state, startStep: currentStep,
                                  schedulerID: currentSchedulerID)
        scheduler = sched
        sched.start()
        recordPlaybackStart(step: currentStep, state: state)
        // Pass states have no intro/outro — set volume directly to full.
        engine.mainMixerNode.outputVolume = 1.0
        if ambientMode { startAmbientOutroFade(state: state, schedulerID: currentSchedulerID) }
    }

    // MARK: - Instrument program change (called from TrackRowView via AppState)

    // Cache the currently-loaded program per sampler to skip redundant loadSoundBankInstrument
    // calls. loadSoundBankInstrument is expensive (SF2 parse + audio buffer alloc), and
    // TrackRowView always resets to program index 0 on generate — the same program every time.
    private var currentProgram: [Int] = Array(repeating: 255, count: kTrackCount)   // 255 = "not yet loaded"
    private var currentBankMSB: [UInt8] = Array(repeating: 0,   count: kTrackCount)
    // Cached programs for nonisolated onStep (written on main actor in setProgram, read from timer thread)
    nonisolated(unsafe) private var cachedDrumProgram:    UInt8 = 255
    nonisolated(unsafe) private var cachedLead1Program:   UInt8 = 255
    nonisolated(unsafe) private var cachedLead2Program:   UInt8 = 255
    nonisolated(unsafe) private var cachedIsAmbientPiano:   Bool  = false
    /// The loaded song is Ambient Zen. Set only in setAmbientMode, and not cleared with the
    /// program cache: the per-note fade reads it on every step.
    nonisolated(unsafe) private var cachedIsAmbientZen:     Bool  = false
    /// The Ambient Zen song's swell curve, one value a bar (AmbientZenPlan.swellCurve); its pads'
    /// sweep follows it.
    nonisolated(unsafe) private var zenSwell: [Double] = []
    /// The Ambient Zen song's dials, drawn once in setAmbientMode (nil in any other song), so the
    /// echo table and feedback don't re-run the draw on every effect change.
    nonisolated(unsafe) private var zenDials: AmbientZenDials? = nil
    /// AMB-PADS-017 Tomba Drone: the Pads take their own echo, breathing and sweep (section 17).
    nonisolated(unsafe) private var cachedIsZenTomba: Bool = false
    /// A Tomba song's Pads sweep ranges: its own register's, and the other register's for Evolve 1's flip.
    nonisolated(unsafe) private var tombaSweepHome  = AmbientZenTomba.sweepRange(seed: 0, low: false)
    nonisolated(unsafe) private var tombaSweepOther = AmbientZenTomba.sweepRange(seed: 0, low: true)
    /// A Tomba song on the low voicing: its Pads sweep stays low and dark (AMB-PADS-017 low).
    nonisolated(unsafe) private var cachedIsZenTombaLow: Bool = false
    /// The steps where Evolve 1 plays the other Tomba register: the Pads sweep takes the other register's
    /// range there. Set by AppState as each Evolve pass begins; cleared whenever a song is loaded.
    nonisolated(unsafe) var tombaFlipSteps: Range<Int>? = nil
    nonisolated(unsafe) private var cachedIsKosmicDrift:    Bool  = false
    nonisolated(unsafe) private var cachedIsKosmicSpace:    Bool  = false
    // The song's current drum rule is KOS-DRUM-005 Electric Buddha Pulse (set with songState).
    nonisolated(unsafe) private var cachedIsBuddhaPulse:    Bool  = false
    /// True while loadPatch() loads that track's sampler: its note-ons are dropped. Written only
    /// inside stepTimerQueue.sync and read on stepTimerQueue, where every note-on fires.
    nonisolated(unsafe) private var trackLoading = Array(repeating: false, count: kTrackCount)

    /// `immediate` should be true only for batch song-start loads (applyCurrentInstrumentsToPlayback).
    /// Interactive changes (< > buttons, regen) use the default false, which debounces rapid calls
    /// and stops the Mac audio engine around the load to prevent EXC_BAD_ACCESS on the IOThread.
    func setProgram(_ program: Int, forTrack trackIndex: Int, immediate: Bool = false) {
        guard trackIndex < samplers.count else { return }
        let isDrum = (trackIndex == kTrackDrums)
        let bankMSB: UInt8 = isDrum ? 0x78 : 0x79
        // Programs >= 60000 encode external piano SF2 files: (program-60000)/1000 = file index, %1000 = preset
        // Programs >= 1000  encode non-zero GeneralUser GS banks: bank = program/1000, preset = program%1000
        let soundBankURL: URL
        let bankLSB: UInt8
        let actualProgram: UInt8
        if program >= 60000 {
            let fileIdx = (program - 60000) / 1000
            actualProgram = UInt8((program - 60000) % 1000)
            bankLSB = 0
            soundBankURL = Self.externalPianoURL(fileIndex: fileIdx) ?? gmDLSSoundBankURL()
        } else {
            bankLSB = program >= 1000 ? UInt8(program / 1000) : 0
            actualProgram = program >= 1000 ? UInt8(program % 1000) : UInt8(program)
            soundBankURL = gmDLSSoundBankURL()
        }
        // Skip if the sampler already has this exact program loaded
        if program == currentProgram[trackIndex] && bankMSB == currentBankMSB[trackIndex] { return }
        currentProgram[trackIndex] = program
        currentBankMSB[trackIndex] = bankMSB
        if trackIndex == kTrackDrums  { cachedDrumProgram  = actualProgram }
        if trackIndex == kTrackLead1  { cachedLead1Program = actualProgram }
        if trackIndex == kTrackLead2  { cachedLead2Program = actualProgram }

        // Cancel any pending debounced load for this track (covers rapid interactive changes).
        programLoadWork[trackIndex]?.cancel()
        programLoadWork[trackIndex] = nil

        #if os(macOS)
        // On macOS the AVAudioEngine stays running between songs. loadSoundBankInstrument() is
        // safe to call while the engine is running from the main thread. For interactive changes,
        // debounce 80 ms to coalesce rapid taps — the dedup check above already short-circuits
        // same-program calls. engine stop/start is NOT used here: it resets all other samplers.
        // Batch loads (immediate) come after silenceAllForLoad(), so they skip the per-load wait.
        if immediate {
            do {
                try loadPatch(trackIndex, url: soundBankURL, program: actualProgram,
                              bankMSB: bankMSB, bankLSB: bankLSB, settle: false)
            } catch { onMissingPatch?(trackIndex, program) }
        } else {
            let work = DispatchWorkItem { [weak self, soundBankURL, actualProgram, bankMSB, bankLSB, trackIndex, program] in
                guard let self else { return }
                do {
                    try self.loadPatch(trackIndex, url: soundBankURL, program: actualProgram,
                                       bankMSB: bankMSB, bankLSB: bankLSB, settle: true)
                } catch { self.onMissingPatch?(trackIndex, program) }
                self.programLoadWork[trackIndex] = nil
            }
            programLoadWork[trackIndex] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
        }
        #else
        do {
            try loadPatch(trackIndex, url: soundBankURL, program: actualProgram,
                          bankMSB: bankMSB, bankLSB: bankLSB, settle: !immediate)
        } catch { onMissingPatch?(trackIndex, program) }
        #endif
        // Per-track default volumes; tremolo overrides live sampler volume via LFO.
        // trackBaseVolume is always updated so stopTremolo restores the correct new value.
        do {
            let vol: Float
            if trackIndex == kTrackLead1 && program == 61001 {
                vol = 1.0    // Stereo Piano — gain via boostBaseMultiplier
            } else if trackIndex == kTrackLead1 && ambientMode && (program == 8014 || program == 11014) {
                vol = 1.4    // Church Bells, Bell Tower (Zen Lead 1) render about 6 dB under Vibraphone (RMS), with louder strikes; +3 dB, by ear
            } else if trackIndex == kTrackLead1 && ambientMode && program == 46 {
                vol = 1.9    // Harp on Ambient and Ambient Zen Lead 1 sat too far back at 1.35; about +3 dB (Zack, 2026-11-26); by ear
            } else if trackIndex == kTrackLead1 && program == 46 {
                vol = 1.35   // Harp runs soft in GM on Lead 1 — boost for presence
            } else if trackIndex == kTrackLead1 && program == 56 {
                vol = 1.3    // Trumpet runs soft in GM on Lead 1 — boost for presence
            } else if trackIndex == kTrackLead1 && program == 65 {
                vol = 1.3    // Alto Sax runs soft in GM on Lead 1 — boost for presence
            } else if trackIndex == kTrackLead1 && program == 59 {
                vol = 1.5    // Muted Trumpet runs soft in GM — boost for presence
            } else if trackIndex == kTrackLead2 && program == 11 {
                vol = 1.45   // Vibraphone runs soft in GM — boost for presence
            } else if trackIndex == kTrackLead2 && program == 13 {
                vol = 1.30   // Xylophone — light presence, sits back in the mix
            } else if trackIndex == kTrackLead1 && program == 13081 {
                vol = 1.3    // Saw Lead 3 runs soft on Motorik Lead 1 — boost
            } else if trackIndex == kTrackLead2 && program == 13088 {
                vol = 1.3    // Night Vision runs soft on Motorik Lead 2 — boost
            } else if trackIndex == kTrackLead2 && kosmicStyle && program == 12080 {
                vol = 0.28   // Square Lead 2 on Space Lead 2 ran loud (trimmed four times, last 2026-11-03)
            } else if trackIndex == kTrackLead2 && kosmicStyle && program == 81 {
                vol = 0.28   // Saw Lead measures about 2.5 times louder than Brightness and Synth Strings 1 on Space Lead 2 (last trimmed 2026-11-03)
            } else if trackIndex == kTrackLead1 && motorikStyle && program == 81 {
                vol = 1.10   // Mono Synth on Motorik Lead 1 — boost for presence
            } else if trackIndex == kTrackLead1 && program == 81 {
                vol = 0.88   // Mono Synth slightly hot on Lead 1 — trim
            } else if trackIndex == kTrackLead1 && kosmicStyle && program == 62 && songState?.isKosmicSpace == true {
                vol = 0.65   // Synth Brass 1 ran loud on Space Lead 1 (Zack, 2026-11-03)
            } else if trackIndex == kTrackLead1 && kosmicStyle && program == 63 {
                vol = 0.16   // Synth Brass 2 measures 4 to 10 times louder than Synth Brass 1 and the other Space leads (trimmed again 2026-11-03)
            } else if trackIndex == kTrackLead1 && kosmicStyle && program == 80 {
                vol = 0.48   // Square Lead on Kosmic Lead 1 — lower than Motorik Noir (0.68)
            } else if trackIndex == kTrackLead1 && program == 80 {
                vol = 0.68   // Square Lead — Motorik Noir Lead 1 (with tremolo)
            } else if trackIndex == kTrackBass && kosmicStyle && program == 87 {
                vol = 0.20   // Lead Bass on Kosmic bass — pull back
            } else if trackIndex == kTrackLead1 && motorikStyle && program == 83 {
                vol = 1.3    // Chiff Lead runs soft on Motorik Lead 1 — boost
            } else if trackIndex == kTrackBass && motorikStyle && program == 12038
                        && songState?.motorikNoirVariation == true {
                vol = 0.55   // Mean Saw Bass on Motorik Noir: about 3 dB under the Motorik trim (Zack, 2026-11-14)
            } else if trackIndex == kTrackBass && motorikStyle && program == 11038
                        && songState?.motorikNoirVariation == true {
                vol = 1.27   // Techno Bass on Motorik Noir: about 3 dB under the Motorik boost (Zack, 2026-11-14)
            } else if trackIndex == kTrackBass && motorikStyle && program == 12038 {
                vol = 0.78   // Mean Saw Bass runs hot on Motorik Arcade bass — pull back
            } else if trackIndex == kTrackBass && motorikStyle && program == 87 {
                vol = 0.22   // Lead Bass runs hot on Motorik bass — pull back (0.30 until 2026-11-10, then about 2.7 dB lower)
            } else if trackIndex == kTrackBass && (program == 87 || program == 14087) {
                vol = 0.56   // Lead Bass (and its Ambient Zen Swell copy) runs hot
            } else if trackIndex == kTrackLead2 && program == 86 {
                vol = 1.35   // 5th Saw Wave runs soft on Lead 2 — boost for presence
            } else if trackIndex == kTrackLead2 && motorikStyle && program == 87 {
                vol = 0.58   // Synth Lead runs hot on Motorik Lead 2 — pull back
            } else if trackIndex == kTrackLead2 && program == 80 {
                vol = 0.60   // Square Lead runs hot on Lead 2 — pull back
            } else if trackIndex == kTrackLead2 && program == 46 {
                vol = 1.30   // Harp runs soft in GM on Lead 2 — boost for presence
            } else if trackIndex == kTrackLead2 && program == 93 {
                vol = 1.8    // Metal Pad runs soft in GM — boost for Lead 2 audibility
            } else if trackIndex == kTrackLead2 && program == 0 {
                vol = 0.50   // Grand Piano runs loud on Ambient Lead 2 — pull back
            } else if trackIndex == kTrackLead2 && program == 99 {
                vol = 2.0    // FX Atmosphere runs very soft in GM
            } else if trackIndex == kTrackTexture && program == 93 {
                vol = 7.0    // Metal Pad runs very soft in GM — boost significantly for texture audibility
            } else if trackIndex == kTrackTexture && kosmicStyle && (program == 90 || program == 86) {
                vol = 0.48   // Pad 3 Poly (90) and Fifths Lead (86) run loud on Kosmic — pull back
            } else if trackIndex == kTrackTexture && (program == 90 || program == 86) {
                vol = 0.85   // Pad 3 Poly (90) and Fifths Lead (86) run loud — pull back
            } else if trackIndex == kTrackTexture && ambientMode && program == 99 {
                vol = 4.0    // FX Atmosphere very soft on Ambient Texture — boost more
            } else if trackIndex == kTrackTexture && motorikStyle && program == 99 {
                vol = 3.6    // FX Atmosphere on Motorik Texture raised from 2.6, about +3 dB (Zack, 2026-11-26); by ear
            } else if trackIndex == kTrackTexture && program == 99 {
                vol = 2.6   // FX Atmosphere runs very soft on Texture — boost
            } else if trackIndex == kTrackPads && ambientMode && program == 97 {
                vol = 0.68   // Soundtrack runs hot on Ambient Pads — pull back
            } else if trackIndex == kTrackPads && chillPadsMode && program == 89 {
                vol = 0.75   // Warm Pad runs hot on Chill Pads — pull back
            } else if trackIndex == kTrackTexture && program == 89 {
                vol = 0.9    // Warm Pad runs loud on Texture — pull back
            // Kosmic Texture specific — must sit before the general kTrackTexture catch-all below
            } else if trackIndex == kTrackTexture && kosmicStyle && program == 96 {
                vol = 0.42   // Rain (Ice Rain) runs loud on Kosmic Texture — pull back
            } else if trackIndex == kTrackTexture && kosmicStyle && program == 11089 && songState?.isKosmicSpace == true {
                vol = 0.85   // Solar Wind on Space Texture: the 0.40 trim below left it at half the level of its neighbours
            } else if trackIndex == kTrackTexture && kosmicStyle && program == 11089 {
                vol = 0.40   // Solar Wind runs loud on Kosmic Texture — pull back
            } else if trackIndex == kTrackTexture && kosmicStyle && program == 12089 {
                vol = 1.5    // Solar Wind 2 samples run about half as loud as Solar Wind's; measured, then raised
            } else if trackIndex == kTrackTexture && kosmicStyle && program == 8125 {
                vol = 0.8    // Starship runs hot at the default Texture gain — measured at about 1.7x White Noise Wave
            } else if trackIndex == kTrackTexture && kosmicStyle && program == 12126 {
                vol = 1.0    // Shooting Star 2 (Space Texture) a bit loud and uneven at the 1.4 Texture default, about 3 dB lower (Zack, 2026-12-26); by ear
            } else if trackIndex == kTrackTexture && kosmicStyle && program == 102 {
                vol = 0.50   // FX Echoes — pull back from general 1.4 Texture boost
            } else if trackIndex == kTrackBass && ambientMode && program == 14090 {
                vol = 0.75   // Polysynth Swell (Ambient Zen bass, moved from the pedal 2026-11-20) was pulled back to 0.5, then raised again (Zack, 2026-11-22); by ear
            } else if trackIndex == kTrackPads && cachedIsZenTomba && program == 14089 {
                vol = 0.33   // Warm Swell on a Tomba song measured about 10 LU over Polysynth across the 2026-12-09 test exports (-17 vs -26 LUFS, peaks near -1 dBFS)
            } else if trackIndex == kTrackPads && cachedIsZenTomba && program == 14094 {
                vol = 0.7    // Halo Swell on a Tomba song measured about 3 LU over Polysynth (same exports)
            } else if trackIndex == kTrackPads && ambientMode && program == 14092 {
                vol = 0.7    // Glass Swell (Ambient Zen pads) sat too far forward (Zack, 2026-11-22); by ear
            } else if trackIndex == kTrackTexture && ambientMode && program == 54 {
                vol = 1.4    // Synth Voice (Ambient Zen pedal) runs forward at the Texture boost of 2.0 (Zack, 2026-11-22); by ear
            } else if trackIndex == kTrackTexture && ambientMode && program == 14088 {
                vol = 0.8    // Solar Wind Swell (Ambient Zen pedal): Solar Wind runs loud, as on Kosmic Texture; by ear
            } else if trackIndex == kTrackTexture && ambientMode && program == 16 {
                vol = 0.8    // Tonewheel (Ambient Zen pedal) is loud next to the soft textures the 2.0 below lifts; by ear
            } else if trackIndex == kTrackTexture && ambientMode {
                vol = 2.0    // Ambient Texture instruments run soft — boost
            } else if trackIndex == kTrackTexture {
                vol = 1.4    // Texture pads are quiet
            } else if trackIndex == kTrackDrums && ambientMode {
                vol = 2.2    // Drums sit under heavy Ambient reverb — boost so they're audible
            } else if trackIndex == kTrackBass && ambientMode && program == 14016 {
                vol = 0.8    // Organ Swell (base Ambient bass, Tonewheel Organ): a steady drawbar tone; first guess, by ear (Zack, 2026-11-22)
            } else if trackIndex == kTrackBass && ambientMode && program == 14039 {
                vol = 1.5    // Pulse Swell (Ambient Zen bass) sat too far back at the default gain; about +3.5 dB (Zack, 2026-11-22); by ear
            } else if trackIndex == kTrackBass && ambientMode && program == 14062 {
                vol = 0.25   // FM Swell (Ambient Zen bass) still sat forward at 0.40, so about 4 dB lower (Zack, 2026-11-20); by ear
            } else if trackIndex == kTrackBass && ambientMode && program == 62 {
                vol = 0.40   // FM Synth (Synth Brass 1) runs loud on Ambient bass — pull back
            } else if trackIndex == kTrackRhythm && ambientMode && program == 8 {
                vol = 1.5    // Celesta runs soft on Ambient rhythm — boost
            } else if trackIndex == kTrackRhythm && ambientMode && program == 96 {
                vol = 0.75   // Rain runs loud on Ambient rhythm — pull back
            } else if trackIndex == kTrackRhythm && chillPadsMode && program == 4 {
                vol = 1.3    // Rhodes runs soft in GM — boost for Chill rhythm presence
            } else if trackIndex == kTrackRhythm && chillPadsMode && program == 5 {
                vol = 0.40   // Wurlitzer runs hot on Chill rhythm — pull back (0.48 until 2026-12-05, Zack: about 1.5 dB lower)
            } else if trackIndex == kTrackRhythm && chillPadsMode && program == 17 {
                vol = 0.42   // B3 Organ runs hot on Chill rhythm — pull back more (0.50 until 2026-12-05, Zack: about 1.5 dB lower)
            } else if trackIndex == kTrackRhythm && chillPadsMode && program == 16 {
                vol = 0.55   // Perc Organ runs hot on Chill rhythm — pull back
            } else if trackIndex == kTrackRhythm && chillPadsMode && program == 18 {
                vol = 0.50   // Rock Organ runs hot on Chill rhythm — pull back
            } else if trackIndex == kTrackRhythm && chillPadsMode && program == 61001 {
                vol = 1.0    // Stereo Piano on Chill Rhythm — gain via boost node
            } else if trackIndex == kTrackRhythm && kosmicStyle && program == 11039 {
                vol = 1.4    // Pulse Bass runs soft against Moog on Space Rhythm
            } else if trackIndex == kTrackBass && kosmicStyle && program == 81 {
                vol = 0.14   // Mono Synth on Kosmic bass — pull back further (0.17 to 0.14, Zack 2026-11-10)
            } else if trackIndex == kTrackLead2 && ambientMode && program == 8 {
                vol = 1.6    // Celesta runs soft on Ambient Lead 2 — boost for presence
            } else if trackIndex == kTrackLead2 && chillPadsMode {
                vol = 1.25   // Chill Lead 2 instruments run soft — boost for presence
            } else if trackIndex == kTrackLead2 && motorikStyle && program == 39 {
                vol = 1.8    // Minimoog runs soft on Lead 2 — boost
            } else if trackIndex == kTrackBass && motorikStyle && program == 11038 {
                vol = 1.8    // Techno Bass runs soft on Motorik bass — boost
            } else if trackIndex == kTrackRhythm && motorikStyle && program == 28 {
                vol = 1.2    // Guitar Pulse runs soft on Motorik rhythm — boost
            } else if trackIndex == kTrackRhythm && motorikStyle && program == 29 {
                vol = 0.62   // Crunch Guitar runs hot on Motorik rhythm — pull back
            } else if trackIndex == kTrackRhythm && motorikStyle && program == 30 {
                vol = 0.38   // Fuzz Guitar runs hotter than Crunch — pull back further
            } else if trackIndex == kTrackRhythm && motorikStyle && program == 81 {
                vol = 0.38   // Saw Lead runs hot on Motorik rhythm — pull back
            } else if trackIndex == kTrackRhythm && motorikStyle && program == 1081 {
                vol = 0.46   // Saw Wave runs hot on Motorik rhythm — pull back
            } else if trackIndex == kTrackRhythm && motorikStyle && program == 8081 {
                vol = 0.60   // Doctor Solo runs hot on Motorik rhythm — pull back
            } else if trackIndex == kTrackRhythm && kosmicStyle && program == 5 {
                vol = 0.34   // Wurlitzer runs hot on Kosmic rhythm — pull back
            } else if trackIndex == kTrackRhythm && kosmicStyle && program == 18 {
                vol = 0.60   // Rock Organ runs hot on Kosmic rhythm — pull back
            } else if trackIndex == kTrackRhythm && kosmicStyle && program == 39 && songState?.isKosmicSpace == true {
                vol = 0.38   // Moog on Space Rhythm ran loud (Zack, 2026-11-03, trimmed twice); base Kosmic keeps 0.65
            } else if trackIndex == kTrackRhythm && kosmicStyle && program == 11088 && songState?.isKosmicSpace == true {
                vol = 0.50   // Harpsi Pad on Space Rhythm ran loud (Zack, 2026-11-03); base Kosmic keeps 0.75
            } else if trackIndex == kTrackRhythm && kosmicStyle && program == 11088 {
                vol = 0.55   // Harpsi Pad on base Kosmic and Drift Rhythm, 0.75 to 0.55 (Zack, 2026-11-10); Space keeps 0.50
            } else if trackIndex == kTrackRhythm && kosmicStyle && program == 39 {
                vol = 0.65   // Moog Lead on Kosmic rhythm — pull back
            // Drift Rhythm calibrations must sit before the general kosmicStyle catch below
            } else if trackIndex == kTrackRhythm && kosmicStyle && songState?.isKosmicDrift == true && program == 88 {
                vol = 0.50   // New Age Pad on Drift Rhythm — pull back
            } else if trackIndex == kTrackRhythm && kosmicStyle && songState?.isKosmicDrift == true && program == 1098 {
                vol = 0.70   // Synth Mallet on Drift Rhythm — lower
            } else if trackIndex == kTrackRhythm && kosmicStyle && songState?.isKosmicDrift == true && program == 11098 {
                vol = 0.55   // Synth Chime on Drift Rhythm — pull back further
            } else if trackIndex == kTrackRhythm && kosmicStyle && songState?.isKosmicDrift == true && program == 11096 {
                vol = 0.65   // Mystery Pad on Drift Rhythm — lower
            } else if trackIndex == kTrackRhythm && kosmicStyle {
                vol = 0.75   // Kosmic arpeggio runs hot and overpowers leads — general fallback
            } else if trackIndex == kTrackBass && kosmicStyle {
                vol = 0.80   // Kosmic bass slightly quieter overall
            } else if trackIndex == kTrackBass && chillSohoMode && program % 1000 == 33 {
                // Chill Soho's Elec Bass sits below the other two. At the shared 0.48 it still
                // read louder, because in Soho it is the one bass with Comp under it, which lifts
                // its perceived level (Zack, 2026-10-15). About 1.6 dB down.
                vol = 0.40
            } else if trackIndex == kTrackBass && chillPadsMode {
                // Every Chill bass at the same level. Acoustic (32) and Fretless (35) were pulled
                // to 0.48 and Elec Bass (33) left at 0.58, so the electric sat 1.6 dB above the
                // other two; it is now level with them (Zack, 2026-10-13). One branch rather than
                // three, so a bass added later cannot inherit the louder default.
                vol = 0.48
            } else if trackIndex == kTrackLead1 && kosmicStyle && songState?.isKosmicDrift == true && program == 8080 {
                vol = 0.80   // Sine Wave — lower from initial guess
            } else if trackIndex == kTrackLead1 && kosmicStyle && songState?.isKosmicDrift == true && program == 76 {
                vol = 1.1    // Bottle Blow runs soft — modest boost
            } else if trackIndex == kTrackLead1 && kosmicStyle && program == 111 {
                vol = 0.72   // Shenai runs loud on Kosmic Lead 1 — pull back
            } else if trackIndex == kTrackLead1 && kosmicStyle && songState?.isKosmicDrift == true && program == 89 {
                vol = 0.25   // Warm Pad on Drift Lead 1 — pull back hard
            } else if trackIndex == kTrackLead1 && kosmicStyle && program == 89 {
                vol = 0.25   // Warm Pad runs hot on Kosmic Lead 1 — pull back hard
            } else {
                vol = 1.0
            }
            trackBaseVolume[trackIndex] = vol
            // Ambient Zen's pads and bass run a tremolo whose peak is the track's base volume, so a
            // new instrument's trim has to reach it too.
            if cachedIsAmbientZen && (trackIndex == kTrackPads || trackIndex == kTrackBass) {
                tremBaseVolume[trackIndex] = vol
            }
            if !tremEnabled[trackIndex] { samplers[trackIndex].volume = vol }
            // External SF2 pianos run soft and need gain above unity; route through the boost node
            // rather than AVAudioUnitSampler.volume, which is clamped to [0, 1] by Apple.
            if trackIndex == kTrackLead1 {
                // Stereo Piano needs boost above unity. Motorik Synth Lead and Saw Stack sat under the
                // band (Zack, 2026-11-10), and so did Polysynth: Saw Stack is already at the CC7 ceiling,
                // so the lift goes through the boost node, about +2.3 dB.
                // Synth Lead lifted from 1.3 to 1.85 and then to 2.6 (about +3 dB each time) on Motorik
                // Lead 1, base and every substyle (Zack, 2026-11-15).
                // Stereo Piano 8.0 to 10.0 (+2 dB) on Ambient Piano Lead 1: soft passages sat under Zen
                // (Zack, 2026-11-24). Chill's piano is on the Rhythm track and is untouched.
                let mult: Float = (program == 61001) ? 10.0
                                : (motorikStyle && program == 87) ? 2.6
                                : (motorikStyle && (program == 11100 || program == 90)) ? 1.3 : 1.0
                boostBaseMultiplier[kTrackLead1] = mult
                boosts[kTrackLead1].outputVolume = mult * (boostEffectEnabled[kTrackLead1] ? 1.7 : 1.0)
            } else if trackIndex == kTrackRhythm {
                // Stereo Piano needs boost. Jazz Guitar sat under the rest of the Chill rhythm pool
                // even at CC7 127 (Zack, 2026-10-15); 1.5 is about +3.5 dB. All others unity.
                // Stereo Piano cut from 2.0 to 1.4 (about -3 dB) on 2026-10-15 (Zack): too loud
                // in Chill. Applies to every Chill form — there was no per-substyle level.
                let mult: Float = program == 61001 ? 1.4
                                : (program == 26 && chillPadsMode) ? 1.5 : 1.0
                boostBaseMultiplier[kTrackRhythm] = mult
                boosts[kTrackRhythm].outputVolume = mult * (boostEffectEnabled[kTrackRhythm] ? 1.7 : 1.0)
            }
        }
        // Re-apply mute/solo state — loadSoundBankInstrument resets the sampler node
        applyMuteState()
    }

    /// Loads a patch into one sampler with that sampler silent and no note able to reach it.
    ///
    /// A patch loaded while the sampler still has voices sounding can leave one voice stuck:
    /// it ignores every note-off and plays on loud enough to clip, heard as one badly distorted
    /// instrument until a regen or instrument switch sends All Sound Off or reloads it (Zack,
    /// 2026-11-12, Mac and iPhone, since 2.7 when Evolve began switching instruments mid-play).
    /// A stress test reproduced it on Zudio.sf2: 4 stuck in 159 trials with live loads, none in
    /// 134 without. Holding notes off during the load still failed (3 in 82); only silencing
    /// first and letting the engine render that silence for about 30 ms fixed it (0 in 180).
    /// AVAudioUnitSampler.reset() would kill voices without a render but crashes mid-render.
    ///
    /// `settle` waits the 30 ms; batch loads pass false because silenceAllForLoad() already did.
    /// With the engine stopped (iOS batch loads) nothing can render, so no wait is made.
    private func loadPatch(_ trackIndex: Int, url: URL, program: UInt8,
                           bankMSB: UInt8, bankLSB: UInt8, settle: Bool) throws {
        let sampler = samplers[trackIndex]
        let ch      = gmChannel(trackIndex)
        let live    = engine.isRunning
        if live {
            stepTimerQueue.sync { trackLoading[trackIndex] = true }   // no note-on reaches it now
            sampler.sendController(120, withValue: 0, onChannel: ch)  // All Sound Off
            sampler.sendController(123, withValue: 0, onChannel: ch)  // All Notes Off
            if settle { Thread.sleep(forTimeInterval: Self.loadSilenceSeconds) }
        }
        defer {
            if live {
                sampler.sendController(120, withValue: 0, onChannel: ch)
                stepTimerQueue.sync { trackLoading[trackIndex] = false }
            }
        }
        try sampler.loadSoundBankInstrument(at: url, program: program, bankMSB: bankMSB, bankLSB: bankLSB)
    }

    /// Silences every sampler and lets the engine render it, once, before a batch of loads
    /// (song start, style change, route change). See loadPatch. A no-op while the engine is
    /// stopped. On iOS this must run before beginBatchLoad() stops the engine.
    func silenceAllForLoad() {
        guard engine.isRunning else { return }
        allNotesOff()
        Thread.sleep(forTimeInterval: Self.loadSilenceSeconds)
    }

    /// How long a silenced sampler is given to render the silence before a patch loads:
    /// about one render cycle at the iOS 23 ms IO buffer, more than two on the Mac.
    private static let loadSilenceSeconds: TimeInterval = 0.03

    /// Returns the most recently CONFIRMED loaded program for a track (255 = never successfully loaded).
    /// Used by AppState to detect whether a style-specific instrument loaded correctly.
    func loadedProgram(forTrack trackIndex: Int) -> Int {
        guard trackIndex < currentProgram.count else { return 255 }
        return currentProgram[trackIndex]
    }

    // MARK: - Offline export snapshot

    struct TrackEffectSnapshot {
        var volume: Float
        var pan: Float
        var reverbPreset: AVAudioUnitReverbPreset   // per-track preset for offline export
        var reverbWetDryMix: Float                  // 0–100, equivalent to original wetDryMix
        var reverbBypassed: Bool
        var delayTime: Double
        var delayFeedback: Float
        var delayLowPassCutoff: Float
        var delayWetDryMix: Float
        var delayBypassed: Bool
        var compBypassed: Bool
        var distortionBypassed: Bool
        var distortionGainDB: Float = 6.0           // SoftClipGain
        var distortionMix: Float = 50.0             // FinalMix %
        var lowShelfBypassed: Bool
        var airEnabled: Bool
        var hpfEnabled: Bool
        var hpfFrequency: Float
        // Sweep LFO — simulated per-block in offline export
        var sweepEnabled: Bool
        var sweepFloor: Float       // LP cutoff floor in Hz (filter fully closed)
        var sweepHalfRange: Float   // half the total cutoff range in Hz
        var sweepHz: Float          // LFO rate in Hz
        var sweepPhaseOffset: Double = 0   // where the sweep starts in its cycle (Ambient staggers its tracks)
        // Tremolo LFO — simulated per-block in offline export
        var tremoloEnabled: Bool
        var tremoloHz: Float        // LFO rate in Hz
        var tremoloDepth: Float     // modulation depth (0–1); volume swing = 1.0 → (1 - 2×depth)
        // Auto-pan LFO — simulated per-block in offline export
        var panEnabled: Bool
        var panHz: Float            // LFO rate in Hz
        var panDepth: Float = 1     // swing as a fraction of full left-right
        // Vibrato LFO — simulated per-block in offline export
        var vibratoEnabled: Bool
        var vibratoHz: Float          // LFO rate in Hz
        var vibratoDepthCents: Float  // pitch swing in cents (±)
    }

    /// Captures the current static effect settings for every track.
    /// Time-varying effects (tremolo, auto-pan, LFO sweep) are not included — the offline
    /// render applies static reverb/delay/EQ only, which covers the majority of the mix.
    func effectSnapshots() -> [TrackEffectSnapshot] {
        (0..<kTrackCount).map { i in
            // Always use trackBaseVolume — boosts[i].outputVolume is also used as a dynamic
            // animator (Chill per-note fade, Kosmic/Ambient drone intro) and may be 0.0 at
            // snapshot time even when the track should play at full volume in the export.
            // No sweep scale needed: offline export now simulates the sweep LFO per block.
            let distActive = !distortions[i].auAudioUnit.shouldBypassEffect
            let volume = (boostEffectEnabled[i] ? 1.7 : 1.0) * boostBaseMultiplier[i] * trackBaseVolume[i]
                       * (distActive ? Self.distCompGain : 1.0)

            // Sweep LFO parameters — Ambient uses per-track floor/range/rate arrays;
            // non-Ambient sweep uses standard 300–3100 Hz range at 0.07 Hz.
            // Ambient bass sweep is amplitude-coupled in live playback but approximated as
            // a standard LFO in export (the per-note fade coupling cannot be reproduced offline).
            let sFloor:     Float  = ambientMode ? ambientSweepFloorFor(i)    : 300
            let sHalfRange: Float  = ambientMode ? ambientSweepHalfRangeFor(i): 1600
            let sInc:       Double = ambientMode ? ambientSweepPhaseIncFor(i) : 0.02199
            let sweepHz:    Float  = Float(sInc * 20.0 / (2.0 * .pi))   // phaseInc is per 20fps tick

            // Tremolo Hz: slow swells (pads) update at 20fps, fast vibrato at 60fps.
            let tremUpdateRate: Double = tremPhaseInc[i] < 0.1 ? 20.0 : 60.0
            let tremoloHz: Float = Float(tremPhaseInc[i] * tremUpdateRate / (2.0 * .pi))

            // Pan Hz: panPhaseInc is always per 20fps tick.
            let panHz: Float = Float(panPhaseInc[i] * 20.0 / (2.0 * .pi))

            // Vibrato Hz: always 60fps.
            let vibHz: Float = Float(vibPhaseInc[i] * 60.0 / (2.0 * .pi))

            return TrackEffectSnapshot(
                volume:             volume,
                pan:                trackStaticPan[i],
                // The room the track really hears live: its bus's room, not the per-track table.
                reverbPreset:       sendOnLargeBus[i] ? busLargePreset : busSmallPreset,
                reverbWetDryMix:    perTrackReverbWet[i],
                reverbBypassed:     reverbSendMixers[i].outputVolume == 0,
                delayTime:          delays[i].delayTime,
                delayFeedback:      delays[i].feedback,
                delayLowPassCutoff: delays[i].lowPassCutoff,
                delayWetDryMix:     delays[i].wetDryMix,
                delayBypassed:      delays[i].auAudioUnit.shouldBypassEffect,
                compBypassed:       comps[i].auAudioUnit.shouldBypassEffect,
                distortionBypassed: distortions[i].auAudioUnit.shouldBypassEffect,
                distortionGainDB:   Self.distortionSettings(noirRhythm: isNoirRhythm(i)).gainDB,
                distortionMix:      Self.distortionSettings(noirRhythm: isNoirRhythm(i)).mix,
                lowShelfBypassed:   lowEQs[i].auAudioUnit.shouldBypassEffect,
                airEnabled:         airEnabled[i],
                hpfEnabled:        !lowEQs[i].bands[1].bypass,
                hpfFrequency:      lowEQs[i].bands[1].frequency,
                sweepEnabled:       sweepEnabled[i],
                sweepFloor:         sweepEnabled[i] ? sFloor     : 0,
                sweepHalfRange:     sweepEnabled[i] ? sHalfRange : 0,
                sweepHz:            sweepEnabled[i] ? sweepHz    : 0,
                sweepPhaseOffset:   sweepEnabled[i] && ambientMode ? ambientSweepOffset[i] : 0,
                tremoloEnabled:     tremEnabled[i],
                tremoloHz:          tremEnabled[i]  ? tremoloHz  : 0,
                tremoloDepth:       tremEnabled[i]  ? tremDepth[i]: 0,
                panEnabled:         panEnabled[i],
                panHz:              panEnabled[i]   ? panHz      : 0,
                panDepth:           panDepth[i],
                vibratoEnabled:     vibEnabled[i],
                vibratoHz:          vibEnabled[i]   ? vibHz      : 0,
                vibratoDepthCents:  vibEnabled[i]   ? vibDepth[i]: 0
            )
        }
    }

    // MARK: - Reverb bus helpers

    /// The send-leg and dry-leg gains that reproduce an insert reverb of `wetDryMix` W.
    ///
    /// Before build 124 every track had its own insert reverb, and each style carried a table
    /// of wetDryMix values (Ambient pads 72, Kosmic leads 60, and so on). The bus rewrite
    /// replaced those with send levels set to W/100 — on the assumption that a send of 0.72
    /// and a wetDryMix of 72 are the same amount of reverb. They are not, and that one
    /// assumption is the origin of every reverb discrepancy in this file's history.
    ///
    /// `AVAudioUnitReverb` blends in the power domain (measured, not documented): an insert at
    /// W outputs `sqrt(1 - W/100)` of dry plus `sqrt(W/100)` of wet. A send leaves the dry path
    /// at unity and adds wet on top, so reproducing the insert needs BOTH legs — the send at
    /// `sqrt(W/100)` and the dry leg attenuated to `sqrt(1 - W/100)`.
    ///
    /// Setting only the send and leaving dry at unity gets the wet/dry ratio right but makes
    /// the track up to 4 dB louder, worst on the wettest tracks. Doing both is level-neutral
    /// to within about 2 dB across every value the styles use, so the mix balance survives.
    nonisolated static func reverbGains(forWetDryMix wetDryMix: Float) -> (send: Float, dry: Float) {
        let w = Swift.max(0, Swift.min(100, wetDryMix)) / 100
        return (w.squareRoot(), (1 - w).squareRoot())
    }

    private enum ReverbBus { case large, small }

    /// Loads a factory preset on one or both bus reverbs and keeps the tracking variables in sync.
    /// Always pair loadFactoryPreset with this — AVAudioUnitReverb has no read-back API.
    private func setBusPresets(large: AVAudioUnitReverbPreset? = nil, small: AVAudioUnitReverbPreset? = nil) {
        if let p = large { reverbBusLarge.loadFactoryPreset(p); busLargePreset = p }
        if let p = small { reverbBusSmall.loadFactoryPreset(p); busSmallPreset = p }
    }

    /// Applies an amount of reverb to one track, driving both legs of its fan-out so the
    /// result is indistinguishable from the insert reverb this track used before build 124.
    ///
    /// The send and the dry path are separate destinations of the same fanMixer, so setting a
    /// volume on one leaves the other alone — which is exactly the split this needs.
    private func applyReverbAmount(_ trackIndex: Int, wetDryMix: Float) {
        guard trackIndex < reverbSendMixers.count else { return }
        let gains = Self.reverbGains(forWetDryMix: wetDryMix)
        reverbSendMixers[trackIndex].outputVolume = gains.send
        if trackIndex < fanMixers.count {
            fanMixers[trackIndex]
                .destination(forMixer: mixer, bus: AVAudioNodeBus(trackIndex))?
                .volume = gains.dry
        }
        updateReverbBusBypass()
    }

    /// Whether any track currently sends to each bus.
    private func reverbBusLiveness() -> (large: Bool, small: Bool) {
        var large = false, small = false
        for i in 0..<reverbSendMixers.count where reverbSendMixers[i].outputVolume > 0 {
            if i < sendOnLargeBus.count && sendOnLargeBus[i] { large = true } else { small = true }
        }
        return (large, small)
    }

    /// Bypasses a bus reverb no track sends to. A 100%-wet reverb on silent input still runs
    /// its DSP every render cycle: the large bus in every Chill and Motorik song (both route
    /// all sends to the small bus), and either bus when every chip routed to it is off.
    /// A bus comes back the moment a send goes live; it is bypassed only after its last send
    /// has been quiet for 10 s, so switching the last chip off lets the tail ring out.
    private func updateReverbBusBypass() {
        let live = reverbBusLiveness()
        if live.large { reverbBusLarge.auAudioUnit.shouldBypassEffect = false }
        if live.small { reverbBusSmall.auAudioUnit.shouldBypassEffect = false }
        guard !(live.large && live.small) else { return }
        busBypassToken += 1
        let token = busBypassToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, token == self.busBypassToken else { return }
            let now = self.reverbBusLiveness()
            if !now.large { self.reverbBusLarge.auAudioUnit.shouldBypassEffect = true }
            if !now.small { self.reverbBusSmall.auAudioUnit.shouldBypassEffect = true }
        }
    }

    /// Assigns a track's send mixer to a bus and sets its reverb amount, expressed as the
    /// insert `wetDryMix` the track used before the bus rewrite — the same numbers the
    /// per-style tables held then, so the styles read the way they always did.
    private func connectSend(_ trackIndex: Int, to bus: ReverbBus, wetDryMix: Float) {
        guard trackIndex < reverbSendMixers.count else { return }
        let busMixer = bus == .large ? reverbBusMixerLarge : reverbBusMixerSmall
        engine.disconnectNodeOutput(reverbSendMixers[trackIndex])
        engine.connect(reverbSendMixers[trackIndex], to: busMixer, format: nil)
        if trackIndex < sendOnLargeBus.count { sendOnLargeBus[trackIndex] = (bus == .large) }
        perTrackReverbWet[trackIndex] = wetDryMix
        reverbEnabled[trackIndex] = false
        // Recorded, not applied. `wetDryMix` is how much reverb this track uses WHEN ITS CHIP
        // IS ON, which is what the per-style tables have always meant: before the bus rewrite
        // every track's reverb was created at wetDryMix 0 and bypassed, and only
        // setEffect(.reverb/.space, enabled: true) raised it to the table value.
        //
        // Applying it here instead made the send live whether or not the chip was lit, so a
        // track could be audibly wet with nothing showing in the UI — Kosmic drums sat at 45
        // against Chill's 40, while only Chill lit a chip. Reverb is CPU-intensive and was
        // deliberately used sparingly, so silence is the right default and the chip decides.
        applyReverbAmount(trackIndex, wetDryMix: 0)
    }

    // MARK: - Ambient mode configuration

    /// Call before defaultsResetToken fires so all subsequent setEffect calls use Ambient values.
    func setAmbientMode(_ enabled: Bool) {
        ambientMode = enabled
        cachedIsAmbientPiano = enabled && songState?.isAmbientPiano == true
        cachedIsAmbientZen   = enabled && songState?.isAmbientZen == true
        zenDials = cachedIsAmbientZen ? songState.map { AmbientZenDials.draw(seed: $0.globalSeed) } : nil
        cachedIsZenTomba = zenDials?.tomba == true
        cachedIsZenTombaLow = zenDials?.tomba == true && zenDials?.tombaLow == true
        tombaFlipSteps   = nil
        let tombaSeed = songState?.globalSeed ?? 0
        tombaSweepHome  = AmbientZenTomba.sweepRange(seed: tombaSeed, low: cachedIsZenTombaLow)
        tombaSweepOther = AmbientZenTomba.sweepRange(seed: tombaSeed, low: !cachedIsZenTombaLow)
        reverbLargeLowCut.auAudioUnit.shouldBypassEffect = true
        if !enabled {
            for i in 0..<lowEQs.count { lowEQs[i].bands[1].bypass = true }
            applyStaticPans()
            return
        }
        // Texture on large bus (.largeRoom); all others on small bus (.mediumHall).
        setBusPresets(large: .largeRoom, small: .mediumHall)
        connectSend(kTrackLead1,     to: .small, wetDryMix: 65)
        connectSend(kTrackLead2,     to: .small, wetDryMix: 60)
        connectSend(kTrackPads,      to: .small, wetDryMix: 72)
        connectSend(kTrackRhythm,    to: .small, wetDryMix: 50)
        connectSend(kTrackTexture,   to: .large, wetDryMix: 60)
        connectSend(kTrackBass,      to: .small, wetDryMix: 45)
        connectSend(kTrackDrums,     to: .small, wetDryMix: 70)
        connectSend(kTrackLeadSynth, to: .small, wetDryMix: 0)
        // Per-track presets for offline export — original design intent preserved.
        perTrackReverbPresets[kTrackLead1]     = .mediumHall
        perTrackReverbPresets[kTrackLead2]     = .mediumHall
        perTrackReverbPresets[kTrackPads]      = .mediumHall
        perTrackReverbPresets[kTrackRhythm]    = .mediumHall
        perTrackReverbPresets[kTrackTexture]   = .largeRoom
        perTrackReverbPresets[kTrackBass]      = .mediumRoom
        perTrackReverbPresets[kTrackDrums]     = .plate
        perTrackReverbPresets[kTrackLeadSynth] = .mediumHall

        // Set Ambient delay times based on current song tempo
        let tempo = songState?.frame.tempo ?? 75
        let beatSecs = 60.0 / Double(tempo)
        for i in 0..<delays.count {
            guard i < ambientDelayBeats.count && ambientDelayWet[i] >= 0 else { continue }
            delays[i].delayTime     = Swift.min(2.0, beatSecs * ambientDelayBeats[i])
            delays[i].feedback      = ambientDelayFeedback[i]
            delays[i].lowPassCutoff = ambientDelayLowpass[i]
        }
        // Ambient Piano: moderate reverb (56 instead of 65) and a short, fixed-time
        // doubling instead of full ambient delay. The general loop above ties delayTime to the
        // song tempo (0.75 beats — audible as a distinct dotted-quarter/quarter-note repeat at
        // slow ambient tempos); a solo piano this exposed needs thickening, not an audible echo,
        // so this uses a fixed short time well under 150ms — short enough to read as room
        // reflection/doubling rather than a separate rhythmic repeat.
        if songState?.isAmbientPiano == true {
            connectSend(kTrackLead1, to: .small, wetDryMix: 56)
            delays[kTrackLead1].delayTime     = 0.09
            delays[kTrackLead1].feedback      = 0
            delays[kTrackLead1].lowPassCutoff = 2800
        }
        if !cachedIsAmbientPiano && !cachedIsAmbientZen { applyBaseAmbientSpace() }
        if cachedIsAmbientPiano { applyAmbientPianoPadSpace() }
        if cachedIsAmbientZen { applyAmbientZenAudio() }
        // Enable HPF (250 Hz) on Lead and Texture to prevent reverb low-end muddiness. Ambient
        // Zen leaves it off Texture: the pedal's fundamental is 131 to 370 Hz.
        let hpfTracks: Set<Int> = cachedIsAmbientZen ? [kTrackLead1, kTrackLead2]
                                                     : [kTrackLead1, kTrackLead2, kTrackTexture]
        for i in 0..<lowEQs.count {
            lowEQs[i].bands[1].bypass = !hpfTracks.contains(i)
            lowEQs[i].bands[1].frequency = Self.highPassFrequency(pianoLead: cachedIsAmbientPiano && i == kTrackLead1)
        }
        applyStaticPans()
        // AMB-PNO: center the piano — solo piano should not be panned.
        if songState?.isAmbientPiano == true {
            trackStaticPan[kTrackLead1] = 0.0
            boosts[kTrackLead1].pan     = 0.0
        }
    }

    /// High-pass corner on Ambient's Lead and Texture tracks. 250 Hz keeps reverb mud out, but it
    /// strips the body from low piano notes (they sounded synthetic, beta tester, 2026-11-24), so
    /// the Ambient Piano's Lead 1 keeps only a 60 Hz rumble guard. Live and export share this.
    nonisolated static func highPassFrequency(pianoLead: Bool) -> Float { pianoLead ? 60 : 250 }

    /// Base Ambient's space (Zack, 2026-11-22: more spacey and grand). Pads, both leads, Rhythm and
    /// Texture share a Cathedral on the large bus, with the lows cut from what feeds it so the
    /// sends can run wetter without mud; Bass and Drums stay on the Medium Hall. Ambient Piano and
    /// Ambient Zen keep their own spaces.
    private func applyBaseAmbientSpace() {
        setBusPresets(large: .cathedral)
        reverbLargeLowCut.auAudioUnit.shouldBypassEffect = false
        connectSend(kTrackPads,    to: .large, wetDryMix: 80)
        connectSend(kTrackLead1,   to: .large, wetDryMix: 72)
        connectSend(kTrackLead2,   to: .large, wetDryMix: 68)
        connectSend(kTrackRhythm,  to: .large, wetDryMix: 55)
        connectSend(kTrackTexture, to: .large, wetDryMix: 55)
        for t in [kTrackPads, kTrackLead1, kTrackLead2, kTrackRhythm, kTrackTexture] {
            perTrackReverbPresets[t] = .cathedral
        }
    }

    /// Ambient Piano's pads take the same grand space as base Ambient's (Zack, 2026-11-22): the
    /// Cathedral on the large bus with its low cut, a deeper send and the pads' quiet echo. The
    /// piano, on Lead 1, keeps its own small-bus space; only the pads and Texture ride the large bus.
    private func applyAmbientPianoPadSpace() {
        setBusPresets(large: .cathedral)
        reverbLargeLowCut.auAudioUnit.shouldBypassEffect = false
        connectSend(kTrackPads, to: .large, wetDryMix: 80)
        perTrackReverbPresets[kTrackPads] = .cathedral
    }

    /// Ambient Zen's space (docs/Ambient-Zen-plan.md, section 7): a long hall on the large bus for
    /// everything but the bass and drums, a near-dry centred bass on the small bus, and a long,
    /// darkening echo. Existing settings with new values only.
    private func applyAmbientZenAudio() {
        // Cathedral with the large bus low cut, for a grander hall that stays clear (Zack, 2026-11-22).
        setBusPresets(large: .cathedral, small: .mediumHall)
        reverbLargeLowCut.auAudioUnit.shouldBypassEffect = false
        if let s = songState, let d = zenDials { zenSwell = d.tomba ? [] : AmbientZenPlan.swell(for: s, dials: d) }
        connectSend(kTrackPads,      to: .large, wetDryMix: 75)
        connectSend(kTrackLead1,     to: .large, wetDryMix: 68)
        connectSend(kTrackLead2,     to: .large, wetDryMix: 68)
        connectSend(kTrackRhythm,    to: .large, wetDryMix: 70)
        connectSend(kTrackTexture,   to: .large, wetDryMix: 55)
        connectSend(kTrackBass,      to: .small, wetDryMix: 10)
        connectSend(kTrackDrums,     to: .small, wetDryMix: 35)
        connectSend(kTrackLeadSynth, to: .small, wetDryMix: 0)
        perTrackReverbPresets[kTrackLead1]     = .cathedral
        perTrackReverbPresets[kTrackLead2]     = .cathedral
        perTrackReverbPresets[kTrackPads]      = .cathedral
        perTrackReverbPresets[kTrackRhythm]    = .cathedral
        perTrackReverbPresets[kTrackTexture]   = .cathedral
        perTrackReverbPresets[kTrackBass]      = .mediumHall
        perTrackReverbPresets[kTrackDrums]     = .mediumHall
        perTrackReverbPresets[kTrackLeadSynth] = .mediumHall
        let tempo    = songState?.frame.tempo ?? 72
        let beatSecs = 60.0 / Double(tempo)
        let feedback = zenDials?.echoFeedbackPercent ?? 22
        for i in 0..<Swift.min(delays.count, zenDelayWet.count) where zenDelayWet[i] >= 0 {
            delays[i].delayTime     = Swift.min(2.0, beatSecs * zenDelayBeats[i])
            delays[i].feedback      = feedback
            delays[i].lowPassCutoff = zenDelayLowpass[i]
        }
        // AMB-PADS-017 Tomba Drone: the echo is half of Tomba's sound, about three times Zen's faint
        // one: 0.75 beats (Tomba's dotted eighth), 42 percent feedback, a 4.5 kHz roll-off. The wet
        // mix (45) is in ambientDelayWetTable.
        if cachedIsZenTomba {
            delays[kTrackPads].delayTime     = Swift.min(2.0, beatSecs * 0.75)
            delays[kTrackPads].feedback      = 42
            delays[kTrackPads].lowPassCutoff = 4500
        }
    }

    /// Set Chill pads mode — enables per-note audio fade-in/fade-out on the Pads boost node.
    /// Call before defaultsResetToken fires, same as setAmbientMode.
    func setChillMode(_ enabled: Bool, bluesVariation: Bool = false, sohoVariation: Bool = false) {
        chillPadsMode = enabled
        chillSohoMode = enabled && sohoVariation
        if !enabled {
            stopAmbientNoteFades()  // reuse the same stop/cleanup as Ambient
            applyStaticPans()
            return
        }
        // All active tracks on the small bus (.mediumHall).
        // Texture sampler is unused in Chill (AudioTexturePlayer handles it) — zero send.
        setBusPresets(small: .mediumHall)
        // Leads and drums all cut to 22 on 2026-10-13 (Zack), from 45 / 40 / 40. The leads sat
        // too wet for a sustained sax or flute, and the drums were washing out: Chill Soho's
        // Latin grooves run ~25 drum hits a bar against a ~1.9 s hall tail, so roughly twenty
        // tails overlap at any moment and the reverb stops reading as a room. Applies to every
        // Chill form — these levels were never per-substyle.
        connectSend(kTrackLead1,     to: .small, wetDryMix: 22)
        connectSend(kTrackLead2,     to: .small, wetDryMix: 22)
        connectSend(kTrackPads,      to: .small, wetDryMix: 55)
        connectSend(kTrackRhythm,    to: .small, wetDryMix: 40)
        // Base Chill: the texture sampler is unused (AudioTexturePlayer handles texture) — zero send.
        // Chill Soho: the texture sampler carries the horn stabs and halo notes and needs a real
        // send level; the reverb chip still decides whether it is heard.
        connectSend(kTrackTexture,   to: .small, wetDryMix: chillSohoMode ? 45 : 0)
        connectSend(kTrackBass,      to: .small, wetDryMix: 35)
        connectSend(kTrackDrums,     to: .small, wetDryMix: 22)
        connectSend(kTrackLeadSynth, to: .small, wetDryMix: 0)
        perTrackReverbPresets[kTrackLead1]     = .mediumHall
        perTrackReverbPresets[kTrackLead2]     = .mediumHall
        perTrackReverbPresets[kTrackPads]      = .mediumHall
        perTrackReverbPresets[kTrackRhythm]    = .mediumHall
        perTrackReverbPresets[kTrackTexture]   = .mediumHall
        perTrackReverbPresets[kTrackBass]      = .mediumRoom
        perTrackReverbPresets[kTrackDrums]     = .mediumHall
        perTrackReverbPresets[kTrackLeadSynth] = .mediumHall
        // kTrackTexture sampler is unused in Chill — suppress its effect chain.
        // (setEffect guards against re-enabling it; this covers the init low-shelf which is always on.)
        lowEQs[kTrackTexture].auAudioUnit.shouldBypassEffect  = true
        delays[kTrackTexture].auAudioUnit.shouldBypassEffect  = true
        // Tempo-synced delay for Chill Lead 1 (dotted-quarter) and Lead 2 (quarter note).
        // Blues bypasses delay on both leads — dry saxophone/clarinet tone is more authentic.
        let tempo    = songState?.frame.tempo ?? 80
        let beatSecs = 60.0 / Double(tempo)
        if bluesVariation {
            setEffect(.delay, enabled: false, forTrack: kTrackLead1)
            setEffect(.delay, enabled: false, forTrack: kTrackLead2)
        } else {
            delays[kTrackLead1].delayTime     = Swift.min(2.0, beatSecs * 0.75)  // dotted-quarter
            delays[kTrackLead1].feedback      = 35   // 2–3 audible echoes (was 55 → too many repeats)
            delays[kTrackLead1].lowPassCutoff = 3000 // darker echoes — shadows, not copies (was 5000)
            setEffect(.delay, enabled: true, forTrack: kTrackLead1)
            delays[kTrackLead2].delayTime     = Swift.min(2.0, beatSecs * 0.5)   // quarter note
            delays[kTrackLead2].feedback      = 40
            delays[kTrackLead2].lowPassCutoff = 5500
            setEffect(.delay, enabled: true, forTrack: kTrackLead2)
        }
        applyStaticPans()
    }

    private func applyMotorikAudio() {
        // All tracks on the small bus (.mediumHall); bass a little drier than the rest.
        setBusPresets(small: .mediumHall)
        connectSend(kTrackLead1,     to: .small, wetDryMix: 55)
        connectSend(kTrackLead2,     to: .small, wetDryMix: 50)
        connectSend(kTrackPads,      to: .small, wetDryMix: 50)
        connectSend(kTrackRhythm,    to: .small, wetDryMix: 45)
        connectSend(kTrackTexture,   to: .small, wetDryMix: 50)
        connectSend(kTrackBass,      to: .small, wetDryMix: 40)
        connectSend(kTrackDrums,     to: .small, wetDryMix: 45)
        connectSend(kTrackLeadSynth, to: .small, wetDryMix: 55)
        perTrackReverbPresets[kTrackLead1]     = .mediumHall
        perTrackReverbPresets[kTrackLead2]     = .mediumHall
        perTrackReverbPresets[kTrackPads]      = .mediumHall
        perTrackReverbPresets[kTrackRhythm]    = .mediumHall
        perTrackReverbPresets[kTrackTexture]   = .mediumHall
        perTrackReverbPresets[kTrackBass]      = .mediumRoom
        perTrackReverbPresets[kTrackDrums]     = .mediumHall
        perTrackReverbPresets[kTrackLeadSynth] = .mediumHall
        // Tempo-synced delays: Lead 1 = 16th note (tight doubling), Rhythm = 8th note (syncopated echo)
        let tempo    = songState?.frame.tempo ?? 120
        let beatSecs = 60.0 / Double(tempo)
        delays[kTrackLead1].delayTime     = Swift.min(2.0, beatSecs * 0.25) // 16th note
        delays[kTrackLead1].feedback      = 35
        delays[kTrackLead1].lowPassCutoff = 4000
        delays[kTrackRhythm].delayTime    = Swift.min(2.0, beatSecs * 0.5)  // 8th note
        delays[kTrackRhythm].feedback     = 30
        delays[kTrackRhythm].lowPassCutoff = 3500
        applyStaticPans()
    }

    private func applyKosmicAudio() {
        // Large bus (.cathedral): Pads, Leads, Bass, LeadSynth (mirrors Lead1, currently dry).
        // Small bus (.mediumHall): Texture, Rhythm, Drums.
        setBusPresets(large: .cathedral, small: .mediumHall)
        connectSend(kTrackLead1,     to: .large, wetDryMix: 60)
        connectSend(kTrackLead2,     to: .large, wetDryMix: 55)
        connectSend(kTrackPads,      to: .large, wetDryMix: 62)
        connectSend(kTrackBass,      to: .large, wetDryMix: 45)
        connectSend(kTrackLeadSynth, to: .large, wetDryMix: 0)
        connectSend(kTrackTexture,   to: .small, wetDryMix: 55)
        connectSend(kTrackRhythm,    to: .small, wetDryMix: 50)
        connectSend(kTrackDrums,     to: .small, wetDryMix: 45)
        // Per-track presets for offline export — original per-track design intent.
        perTrackReverbPresets[kTrackLead1]     = .largeHall
        perTrackReverbPresets[kTrackLead2]     = .largeHall
        perTrackReverbPresets[kTrackPads]      = .cathedral
        perTrackReverbPresets[kTrackTexture]   = .mediumHall
        perTrackReverbPresets[kTrackBass]      = .largeHall
        perTrackReverbPresets[kTrackRhythm]    = .mediumHall
        perTrackReverbPresets[kTrackDrums]     = .mediumHall
        perTrackReverbPresets[kTrackLeadSynth] = .largeHall
        // Tempo-synced delays
        let tempo    = songState?.frame.tempo ?? 110
        let beatSecs = 60.0 / Double(tempo)
        delays[kTrackLead1].delayTime      = Swift.min(2.0, beatSecs * 0.75)  // dotted quarter
        delays[kTrackLead1].feedback       = 38
        delays[kTrackLead1].lowPassCutoff  = 4000
        delays[kTrackPads].delayTime       = Swift.min(2.0, beatSecs * 2.0)   // half note
        delays[kTrackPads].feedback        = 25
        delays[kTrackPads].lowPassCutoff   = 3000
        delays[kTrackTexture].delayTime    = Swift.min(2.0, beatSecs * 0.75)  // dotted quarter
        delays[kTrackTexture].feedback     = 28
        delays[kTrackTexture].lowPassCutoff = 3500
        delays[kTrackRhythm].delayTime     = Swift.min(2.0, beatSecs * 0.5)   // 8th note
        delays[kTrackRhythm].feedback      = 30
        delays[kTrackRhythm].lowPassCutoff = 4000
        applyStaticPans()
    }

    // MARK: - Per-track effect toggle

    func setEffect(_ effect: TrackEffect, enabled: Bool, forTrack trackIndex: Int) {
        guard trackIndex < samplers.count else { return }
        // Chill: kTrackTexture sampler never receives MIDI events (AudioTexturePlayer handles texture).
        // Suppress its entire effect chain — no signal flows through it. Chill Soho is the exception:
        // its texture IS MIDI, so its effects must reach the sampler.
        if chillPadsMode && !chillSohoMode && trackIndex == kTrackTexture { return }
        // Ambient: suppress reverb and delay on tracks with no events — eliminates DSP on silence.
        if ambientMode && emptyTrackSet.contains(trackIndex) {
            switch effect {
            case .reverb, .space, .delay: return
            default: break
            }
        }
        switch effect {
        case .boost:
            boostEffectEnabled[trackIndex]  = enabled
            boosts[trackIndex].outputVolume = boostBaseMultiplier[trackIndex] * (enabled ? 1.7 : 1.0)  // 1.7 ≈ +4.6 dB
        case .delay:
            if chillPadsMode && songState?.chillBluesVariation == true
               && (trackIndex == kTrackLead1 || trackIndex == kTrackLead2) {
                delays[trackIndex].auAudioUnit.shouldBypassEffect = true
                delays[trackIndex].wetDryMix = 0
                break
            }
            delays[trackIndex].auAudioUnit.shouldBypassEffect = !enabled
            // Kosmic Space Rhythm echoes on three 16ths against its steady eighths and
            // sixteenths, the cross-rhythm of Jarre's sequencers; base Kosmic keeps the 8th.
            if kosmicStyle && trackIndex == kTrackRhythm && songState?.isKosmicSpace == true {
                let beatSecs = 60.0 / Double(songState?.frame.tempo ?? 120)
                delays[trackIndex].delayTime = Swift.min(2.0, beatSecs * 0.75)
            }
            let wetTable = ambientMode ? ambientDelayWetTable : []
            if ambientMode, trackIndex < wetTable.count, wetTable[trackIndex] >= 0 {
                let wet: Float = (trackIndex == kTrackLead1 && songState?.isAmbientPiano == true)
                    ? 14   // piano needs a touch of thickening, not an audible repeating echo
                    : wetTable[trackIndex]
                delays[trackIndex].wetDryMix = enabled ? wet : 0
            } else if chillPadsMode && trackIndex == kTrackLead1 {
                delays[trackIndex].wetDryMix = enabled ? 30 : 0  // St. Germain echo: subtle shadow
            } else if motorikStyle && trackIndex == kTrackLead1 {
                delays[trackIndex].wetDryMix = enabled ? 35 : 0  // tight doubling — present but behind dry
            } else if kosmicStyle && trackIndex == kTrackLead1 {
                delays[trackIndex].wetDryMix = enabled ? 35 : 0  // spacious echo — present but diffuse
            } else {
                delays[trackIndex].wetDryMix = enabled ? 40 : 0
            }
        case .sweep:
            if enabled { startSweep(forTrack: trackIndex) }
            else       { stopSweep(forTrack: trackIndex) }
        case .pan:
            if enabled {
                let hz: Double
                if ambientMode && cachedIsAmbientZen && trackIndex == kTrackPads {
                    // Ambient Zen's pads drift across the room, one full sweep about every 30 s.
                    hz = 1.0 / 30.0
                } else if ambientMode && cachedIsAmbientZen && trackIndex == kTrackRhythm {
                    // Ambient Zen's bell Rhythm: one slow sweep every 8 bars.
                    hz = Double(songState?.frame.tempo ?? 72) / (240.0 * 8.0)
                } else if (ambientMode || kosmicStyle) && trackIndex == kTrackTexture {
                    // 1 full sweep per 4 bars (Space: 2, 4 or 8) — tempo-aware, slow and meditative.
                    // Ambient: ~12.8s at 75 BPM. Kosmic Drift: ~10.6s at 90 BPM.
                    let bpm = Double(songState?.frame.tempo ?? 75)
                    // Kosmic Space draws 2, 4 or 8 bars per sweep per song (a bar is 240 / bpm seconds).
                    let bars = songState?.isKosmicSpace == true
                        ? Double(KosmicMusicalFrameGenerator.spaceTexturePanBars(seed: songState?.globalSeed ?? 0))
                        : 4.0
                    hz = bpm / (240.0 * bars)
                } else {
                    hz = 0.5
                }
                startPan(forTrack: trackIndex, hz: hz)
            } else { stopPan(forTrack: trackIndex) }
        case .tremolo:
            if enabled { startTremolo(forTrack: trackIndex) }
            else       { stopTremolo(forTrack: trackIndex) }
        case .vibrato:
            if enabled { startVibrato(forTrack: trackIndex) }
            else       { stopVibrato(forTrack: trackIndex) }
        case .compression:
            comps[trackIndex].auAudioUnit.shouldBypassEffect = !enabled
        case .distortion:
            if enabled {
                let d = Self.distortionSettings(noirRhythm: isNoirRhythm(trackIndex))
                AudioUnitSetParameter(distortions[trackIndex].audioUnit, 14, kAudioUnitScope_Global, 0, d.gainDB, 0)
                AudioUnitSetParameter(distortions[trackIndex].audioUnit, 15, kAudioUnitScope_Global, 0, d.mix, 0)
            }
            distortions[trackIndex].auAudioUnit.shouldBypassEffect = !enabled
            // Post-distortion gain reduction on the V3-native fanMixer (sits after dist in chain).
            // Compensates for the loudness increase from soft-clip harmonic generation.
            fanMixers[trackIndex].outputVolume = enabled ? Self.distCompGain : 1.0
        case .lowShelf:
            // Ambient Zen's bass takes a gentler +3 dB of floor under the bed (Zack, 2026-11-22).
            lowEQs[trackIndex].bands[0].gain = Self.lowShelfGain(zenBass: ambientMode && cachedIsAmbientZen && trackIndex == kTrackBass)
            lowEQs[trackIndex].auAudioUnit.shouldBypassEffect = !enabled
        case .air:
            airEnabled[trackIndex] = enabled
            // Ambient wants a soft top-end sheen, not the presence bite the Air chip gives leads
            // elsewhere: no 4 kHz peak, a 3.5 dB shelf from 10 kHz (Zack, 2026-11-22).
            let gentleAir = ambientMode
            airEQs[trackIndex].bands[0].bypass    = gentleAir
            airEQs[trackIndex].bands[1].frequency = gentleAir ? 10000 : 8000
            airEQs[trackIndex].bands[1].gain      = gentleAir ? 3.5 : 7.5
            airEQs[trackIndex].auAudioUnit.shouldBypassEffect = !enabled
        case .reverb, .space:
            // Zero reverb restores the dry leg to unity too, so switching it off makes the
            // track dry rather than quiet.
            reverbEnabled[trackIndex] = enabled
            applyReverbAmount(trackIndex, wetDryMix: enabled ? perTrackReverbWet[trackIndex] : 0)
        }
    }

    // MARK: - Shared LFO timer
    // One 16ms DispatchSource drives all tremolo/sweep/pan updates.
    // Fast tremolos (phaseInc ≥ 0.1, i.e. ≥2 Hz) update every tick (60fps).
    // Slow tremolos (phaseInc < 0.1, e.g. Chill/Ambient pads at 0.15 Hz) update every 3rd tick (~20fps).
    // Sweep and pan always update every 3rd tick (~20fps).
    // One timer for all effects, on the main queue, regardless of how many are active.
    // With no vibrato and no fast tremolo on, every 60fps-only tick did nothing, so the timer
    // then runs at 48 ms and every tick is a 20fps tick: same updates, same phase steps, two
    // thirds fewer main-thread wakeups (iPhone battery).

    /// Vibrato and fast tremolos (Rhythm guitar, Rhodes) update every 16 ms tick; everything
    /// else (slow tremolo, sweep, pan, the iPhone gesture sweep) only every third.
    private func lfoNeedsFastRate() -> Bool {
        if vibEnabled.contains(true) { return true }
        for i in 0..<kTrackCount where tremEnabled[i] && tremPhaseInc[i] >= 0.1 { return true }
        return false
    }

    /// Re-times the running timer when an effect change moves it between 16 ms and 48 ms.
    private func updateSharedLFORate() {
        guard let timer = lfoTimer else { return }
        let fast = lfoNeedsFastRate()
        guard fast != lfoFastRate else { return }
        lfoFastRate  = fast
        lfoTickCount = 0
        let interval: DispatchTimeInterval = .milliseconds(fast ? 16 : 48)
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(2))
    }

    private func startSharedLFO() {
        // Runs only while playing (or during an iPhone gesture sweep, which must finish to
        // restore its filters). Effects enabled while stopped start it from resumeSharedLFO().
        guard lfoTimer == nil, isPlaying || globalSweepTicksRemaining > 0 else { return }
        lfoTickCount = 0
        lfoFastRate  = lfoNeedsFastRate()
        // The timer fires on the main queue because lfoTick() is main-actor isolated and
        // touches main-actor state — the phase accumulators, and the sampler/boost nodes that
        // setEffect() and the mute/solo pass also write. Running it on a private queue
        // compiled without complaint (the event handler is not @Sendable, so the closure is
        // inferred main-actor and nothing checks it) but executed on a background thread,
        // racing the main thread 60 times a second.
        //
        // assumeIsolated documents and checks that: if this timer is ever moved off the main
        // queue again it traps here rather than silently corrupting state.
        let src = DispatchSource.makeTimerSource(queue: .main)
        src.schedule(deadline: .now(), repeating: .milliseconds(lfoFastRate ? 16 : 48), leeway: .milliseconds(2))
        src.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.lfoTick() }
        }
        src.resume()
        lfoTimer = src
    }

    private func stopSharedLFOIfIdle() {
        let anyActive = tremEnabled.contains(true) || sweepEnabled.contains(true)
                     || panEnabled.contains(true) || vibEnabled.contains(true)
        anyLFOActive = anyActive
        // Keep ticking while an effect is live during playback, or a gesture sweep is unfinished.
        guard !(anyActive && isPlaying), globalSweepTicksRemaining == 0 else { return }
        lfoTimer?.cancel()
        lfoTimer     = nil
        lfoTickCount = 0
    }

    /// Notes are pruned only in onStep, so after a stop the orb list never empties and the
    /// visualizer keeps redrawing at 12 fps indefinitely. Prune once after the last orb fades;
    /// the empty list pauses VisualizerView's TimelineView. Harmless if playback has resumed.
    private func scheduleVisualizerDrain() {
        pendingVisualizerNotes.removeAll()
        let now = Date()
        guard let lastExpiry = activeVisualizerNotes.map({ $0.birthDate.timeIntervalSince(now) + $0.orbLifetime + 0.5 }).max()
        else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, lastExpiry) + 0.1) { [weak self] in
            guard let self else { return }
            let t = Date()
            let kept = self.activeVisualizerNotes.filter { t.timeIntervalSince($0.birthDate) <= $0.orbLifetime + 0.5 }
            if kept.count != self.activeVisualizerNotes.count { self.activeVisualizerNotes = kept }
        }
    }

    /// Restarts the shared LFO timer after playback starts if any effect is enabled.
    private func resumeSharedLFO() {
        anyLFOActive = tremEnabled.contains(true) || sweepEnabled.contains(true)
                    || panEnabled.contains(true) || vibEnabled.contains(true)
        if anyLFOActive { startSharedLFO() }
    }

    private func lfoTick() {
        // Guard against route-change engine restarts: restartAudio() stops the engine
        // without cancelling lfoTimer, so this tick can fire while the engine is down.
        guard engine.isRunning else { return }
        // Skip all work if no effect is currently running — handles the brief window
        // between an effect being disabled and the timer being cancelled.
        guard anyLFOActive || globalSweepTicksRemaining > 0 else { return }

        lfoTickCount += 1
        let do20fps   = !lfoFastRate || (lfoTickCount % 3 == 0)   // at 48 ms every tick is one
        let anySolo   = anySoloActive

        // Tremolo — 60fps for fast tremolos (phaseInc ≥ 0.1), 20fps for slow swells (phaseInc < 0.1)
        for i in 0..<kTrackCount where tremEnabled[i] {
            if !do20fps && tremPhaseInc[i] < 0.1 { continue }
            tremPhase[i] += tremPhaseInc[i]
            let muted = muteState[i] || (anySolo && !soloState[i])
            let tremVol = tremBaseVolume[i] * Float(1.0 - Double(tremDepth[i]) * (1.0 + sin(tremPhase[i])))
            samplers[i].volume = muted ? 0.0 : tremVol
        }

        // Vibrato — 60fps pitch modulation via MIDI pitch bend (±200 cents default range)
        for i in 0..<kTrackCount where vibEnabled[i] {
            vibPhase[i] += vibPhaseInc[i]
            let cents   = Double(vibDepth[i]) * sin(vibPhase[i])
            // A Slow Glide bass: the wobble rides on the glide's bend, at the glide's ±12 range.
            let bend14  = i == kTrackBass && bassBendRangeWide
                ? ZenBassGlide.bendValue(semitones: glideSemis + cents / 100.0)
                : max(0, min(16383, Int(8192.0 + cents / 200.0 * 8192.0)))
            let ch      = kTrackMIDIChannels[i]
            samplers[i].sendMIDIEvent(0xE0 | ch, data1: UInt8(bend14 & 0x7F), data2: UInt8(bend14 >> 7))
        }

        guard do20fps else { return }

        // Sweep — ~20fps, all active tracks (skipped for tracks overridden by global sweep)
        for i in 0..<kTrackCount where sweepEnabled[i] && globalSweepTicksRemaining == 0 {
            let cutoff: Float
            if ambientMode && cachedIsAmbientZen && i == kTrackPads && !zenSwell.isEmpty {
                // Ambient Zen pads brighten with the song's swell (Zack, 2026-11-22): about 1 kHz
                // at a swell of -0.5, 4.5 kHz at 0.9, interpolated across the bar.
                let pos  = Double(currentStep) / 16.0
                let bar  = Swift.max(0, Swift.min(zenSwell.count - 1, Int(pos)))
                let next = Swift.min(zenSwell.count - 1, bar + 1)
                let frac = Swift.max(0, Swift.min(1, pos - Double(bar)))
                cutoff = Self.zenPadCutoff(swell: zenSwell[bar] + (zenSwell[next] - zenSwell[bar]) * frac)
            } else if ambientMode && i == kTrackBass && !cachedIsAmbientZen {
                // Amplitude-coupled: cutoff tracks the boost node volume (300 Hz closed → 3500 Hz open).
                // Not in Ambient Zen, which has no per-note fade: its bass sweep is an ordinary LFO.
                cutoff = 300 + 3200 * boosts[kTrackBass].outputVolume
            } else {
                let inc:   Double
                let floor: Float
                let half:  Float
                if ambientMode {
                    (inc, floor, half) = (ambientSweepPhaseIncFor(i), ambientSweepFloorFor(i), ambientSweepHalfRangeFor(i))
                } else {
                    (inc, floor, half) = (0.02199, 300, 1600)
                }
                sweepPhase[i] += inc
                cutoff = floor + half * Float(1 + sin(sweepPhase[i]))
            }
            AudioUnitSetParameter(sweepFilters[i].audioUnit, 0, kAudioUnitScope_Global, 0, cutoff, 0)
        }

        // Global filter sweep (tap-empty gesture, Kosmic automatic sweeps, Ambient tide) — one
        // unified phase across all tracks
        if globalSweepTicksRemaining > 0 {
            globalSweepTicksRemaining -= 1
            if globalSweepIsTide {
                // Slow effect on a log frequency scale in smoothstep steps. A tide out closes over
                // the first 40%, holds 20%, reopens over the last 40%. A tide in is the other way
                // round: the water is over the sound at once (first 10%), holds 20%, then the
                // brightness comes back slowly over the last 70%. Resonance stays at the static
                // 3 dB; the fast sweep's wah boost would ring in Ambient's long echoes.
                let p = 1.0 - Double(globalSweepTicksRemaining) / Double(slowTotalTicks)
                let cutoff = globalSweepIsTideClose ? MixAutomation.closeCutoff(progress: p)
                    : globalSweepOpenHold.map { MixAutomation.openCutoff(progress: p, hold: $0) }
                    ?? MixAutomation.tideCutoff(progress: p, tideIn: globalSweepIsTideIn)
                for i in 0..<kTrackCount where i != kTrackDrums {
                    AudioUnitSetParameter(sweepFilters[i].audioUnit, 0, kAudioUnitScope_Global, 0, cutoff, 0)
                }
                filterClosedness = log(6000.0 / Double(cutoff)) / log(6000.0 / Double(MixAutomation.tideFloorHz))
            } else {
                globalSweepPhase += 0.052   // ~0.33 Hz → full open-close cycle in ~6 seconds
                let cutoff = MixAutomation.fastSweepCutoff(phase: globalSweepPhase)
                for i in 0..<kTrackCount where i != kTrackDrums {
                    AudioUnitSetParameter(sweepFilters[i].audioUnit, 0, kAudioUnitScope_Global, 0, cutoff, 0)
                }
                filterClosedness = log(6000.0 / Double(cutoff)) / log(6000.0 / 300.0)
            }
            if globalSweepTicksRemaining == 0 { restoreFiltersAfterGlobalSweep() }
        }

        // Pan — ~20fps, all active tracks.
        // Skip Bass when the Kosmic intro bass pan is running — it owns that node.
        for i in 0..<kTrackCount where panEnabled[i] {
            panPhase[i] += panPhaseInc[i]
            // A Space stereo twin's Rhythm holds its side: the pair is the stereo image.
            if i == kTrackRhythm && cachedSpaceStereoTwin { boosts[i].pan = trackStaticPan[i]; continue }
            // Ambient Zen's Rhythm swings around its home at +0.6 rather than the centre.
            let centre: Float = i == kTrackRhythm && ambientMode && cachedIsAmbientZen ? trackStaticPan[i] : 0
            boosts[i].pan = centre + Float(sin(panPhase[i])) * panDepth[i]
        }

    }

    // MARK: - Ambient Zen Slow Glide

    /// One step of the Slow Glide, on stepTimerQueue before the step's note-ons. A new scheduler
    /// (play, seek, tempo change, pass) primes first: a step inside a run strikes the run's key at
    /// the bend of the note in force, at once, so a seek never lands on a silent or off-pitch bass.
    nonisolated private func stepGlide(_ glide: ZenBassGlide, step: Int, bassStrikes: Bool, schedulerID: Int) {
        if glidePrimedScheduler != schedulerID {
            glidePrimedScheduler = schedulerID
            glideToken += 1
            setBassBendRange(12)
            bassBendRangeWide = true
            if glide.runStarts.contains(step) {
                glideSemis = 0
                sendBassBend(0)
            } else if let seg = glide.segment(at: step) {
                glideSemis = seg.bend
                sendBassBend(seg.bend)
                if !bassStrikes && !trackLoading[kTrackBass] {
                    samplers[kTrackBass].startNote(seg.key, withVelocity: seg.velocity, onChannel: gmChannel(kTrackBass))
                }
            }
            return
        }
        if glide.runStarts.contains(step) {
            // A new run: its key is struck at its own pitch. The last run's tail has long died
            // away in the sit-out, so the centred bend moves nothing still sounding.
            glideToken += 1
            setBassBendRange(12)
            glideSemis = 0
            sendBassBend(0)
        }
        if let target = glide.bends[step] { startGlide(to: target, schedulerID: schedulerID) }
    }

    /// A one-pole approach from the bend now sounding to `target`, sent every 16 ms over 4 time
    /// constants, then exactly on target. A newer glide, a new run or a new scheduler stops it.
    nonisolated private func startGlide(to target: Double, schedulerID: Int) {
        glideToken += 1
        let token = glideToken
        let from  = glideSemis
        let tau   = ZenBassGlide.tau
        let total = 4 * tau
        let ticks = Int(total / 0.016)
        for k in 1...ticks {
            let t = total * Double(k) / Double(ticks)
            stepTimerQueue.asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, self.currentSchedulerID == schedulerID, self.glideToken == token else { return }
                let value = k == ticks ? target : target - (target - from) * exp(-t / tau)
                self.glideSemis = value
                self.sendBassBend(value)
            }
        }
    }

    /// The bass's bend, in semitones at the glide's ±12 range. The Vibrato effect, when on, adds
    /// its own wobble to glideSemis every frame.
    nonisolated private func sendBassBend(_ semitones: Double) {
        let v  = ZenBassGlide.bendValue(semitones: semitones)
        let ch = gmChannel(kTrackBass)
        samplers[kTrackBass].sendMIDIEvent(0xE0 | ch, data1: UInt8(v & 0x7F), data2: UInt8(v >> 7))
    }

    /// RPN 0 (pitch-bend range) on the bass channel, then the null RPN so no stray data entry
    /// changes it. The sampler keeps it across patch loads (checked 2026-11-21).
    nonisolated private func setBassBendRange(_ semitones: UInt8) {
        let ch = gmChannel(kTrackBass)
        let sampler = samplers[kTrackBass]
        sampler.sendController(101, withValue: 0, onChannel: ch)
        sampler.sendController(100, withValue: 0, onChannel: ch)
        sampler.sendController(6, withValue: semitones, onChannel: ch)
        sampler.sendController(38, withValue: 0, onChannel: ch)
        sampler.sendController(101, withValue: 127, onChannel: ch)
        sampler.sendController(100, withValue: 127, onChannel: ch)
    }

    /// A Chill bass slide: the held note (the slide's first note, already sounding) bends to the
    /// target's pitch on ChillBassSlides.progress, starting `delay` seconds from now and arriving
    /// on the target's start, in 8 ms ticks on stepTimerQueue. A new scheduler (stop, seek) or the
    /// next bass note stops it; that next note sends the bend home first (chillSlideBent).
    nonisolated private func startChillSlide(_ slide: BassSlide, after delay: Double, schedulerID: Int) {
        glideToken += 1
        let token   = glideToken
        let target  = Double(slide.semitones)
        let seconds = slide.glideSteps * bassSlideSecondsPerStep
        let ticks   = Swift.max(4, Int(seconds / 0.008))
        let start   = Swift.max(0, delay)
        for k in 0...ticks {
            stepTimerQueue.asyncAfter(deadline: .now() + start + seconds * Double(k) / Double(ticks)) { [weak self] in
                guard let self, self.currentSchedulerID == schedulerID, self.glideToken == token else { return }
                let value = target * ChillBassSlides.progress(Double(k) / Double(ticks))
                self.chillSlideBent = true
                self.glideSemis = value
                self.sendBassBend(value)
            }
        }
    }

    // MARK: - Tremolo LFO

    /// True for any guitar patch. GM reserves programs 24–31 for the guitar family, and Zudio
    /// encodes a non-zero soundfont bank as `bank * 1000 + program`, so the modulo recovers the
    /// GM number for a bank variant such as 8026 (Hawaiian Guitar) too.
    nonisolated static func isGuitarProgram(_ program: Int) -> Bool {
        (24...31).contains(program % 1000)
    }

    /// True for the Rhodes (GM 4, Electric Piano 1). A Rhodes tremolo is the amp's, slow and
    /// shallow like a guitar's, not an organ's Leslie.
    /// The low shelf's lift at 80 Hz: +5 dB, or +3 dB on the Ambient Zen bass.
    nonisolated static func lowShelfGain(zenBass: Bool) -> Float { zenBass ? 3.0 : 5.0 }

    nonisolated static func isRhodesProgram(_ program: Int) -> Bool {
        program % 1000 == 4
    }


    private func startTremolo(forTrack i: Int) {
        if ambientMode && cachedIsZenTomba && i == kTrackPads {
            // Tomba pads: 0.05 Hz at depth 0.25, standing in for Tomba's partial breaths (9 to 37 s cycles).
            tremPhaseInc[i]   = 0.015708   // 2π × 0.05 Hz / 20 fps
            tremDepth[i]      = 0.25
            tremBaseVolume[i] = trackBaseVolume[i]
        } else if ambientMode && cachedIsAmbientZen && i == kTrackPads {
            // Ambient Zen pads: a slow 0.06 Hz swell (a 17 s cycle) at depth 0.30.
            tremPhaseInc[i]   = 0.018850   // 2π × 0.06 Hz / 20 fps
            tremDepth[i]      = 0.30
            tremBaseVolume[i] = trackBaseVolume[i]   // the instrument's trim (Glass Swell 0.7); 1.0 for the rest
        } else if ambientMode && cachedIsAmbientZen && i == kTrackBass {
            // Ambient Zen bass: a slow, shallow 0.08 Hz movement under the bed, never above the
            // track's calibrated volume. A sine bass wants some motion (by ear, 2026-11-20).
            tremPhaseInc[i]   = 0.025133   // 2π × 0.08 Hz / 20 fps
            tremDepth[i]      = 0.15
            tremBaseVolume[i] = trackBaseVolume[i]
        } else if (ambientMode || chillPadsMode) && i == kTrackPads {
            tremPhaseInc[i]   = 0.047124   // 2π × 0.15 Hz / 20 fps — one swell per ~6.5 seconds (runs at 20fps via lfoTick guard)
            tremDepth[i]      = 0.38       // 38% depth: volume swells 1.0 → 0.24, clearly audible
            tremBaseVolume[i] = 1.0
        } else if Self.isGuitarProgram(loadedProgram(forTrack: i))
                    || Self.isRhodesProgram(loadedProgram(forTrack: i)) {
            // A guitar is not a Leslie cabinet. 8 Hz at 40% is the organ setting and reads as a
            // fast heavy wobble on a plucked string; an early Fender amp's tremolo sat around
            // 3 Hz and much shallower (Zack, 2026-10-13). Keyed on the GM program family, so any
            // guitar patch added to any pool gets it without another edit here.
            // Volume swings from full down to (1 - 2 × depth): 0.32 dips to 36%, clearly audible
            // but well short of the organ's 0.40, which drops to 20% and nearly disappears.
            // 3 Hz at 0.20 only dipped to 60% and was too subtle (Zack, 2026-10-13).
            // A Rhodes takes the same setting: its tremolo is the Suitcase amp's, not a Leslie's.
            tremPhaseInc[i]   = 0.4189     // 2π × 4 Hz / 60 fps
            tremDepth[i]      = 0.32
            tremBaseVolume[i] = 1.0
        } else if kosmicStyle && i == kTrackBass {
            // Drift bass: 5 Hz (slower than 8 Hz lead vibrato), 25% depth.
            // At 75 BPM: ~4 cycles per beat — audible flutter within each note.
            // tremBaseVolume clamps the peak to the track's calibrated base volume (no volume raise).
            tremPhaseInc[i]   = 0.5236     // 2π × 5 Hz / 60 fps
            tremDepth[i]      = 0.25
            tremBaseVolume[i] = trackBaseVolume[i]   // peak never exceeds calibrated volume
        } else {
            tremPhaseInc[i]   = 0.8378     // 2π × 8 Hz / 60 fps
            tremDepth[i]      = 0.40
            tremBaseVolume[i] = 1.0
        }
        tremEnabled[i] = true
        tremPhase[i]   = 0.0
        anyLFOActive   = true
        startSharedLFO()
        updateSharedLFORate()
    }

    private func stopTremolo(forTrack i: Int) {
        tremEnabled[i]    = false
        tremPhase[i]      = 0.0
        tremBaseVolume[i] = 1.0
        samplers[i].volume = trackBaseVolume[i]
        stopSharedLFOIfIdle()
        updateSharedLFORate()
    }

    // MARK: - Vibrato LFO

    private func startVibrato(forTrack i: Int) {
        vibPhaseInc[i] = 0.5760   // 2π × 5.5 Hz / 60 fps
        vibDepth[i]    = 12.0     // ±12 cents
        vibEnabled[i]  = true
        vibPhase[i]    = 0.0
        anyLFOActive   = true
        startSharedLFO()
        updateSharedLFORate()
    }

    private func stopVibrato(forTrack i: Int) {
        vibEnabled[i] = false
        vibPhase[i]   = 0.0
        let ch = kTrackMIDIChannels[i]
        if i == kTrackBass && bassBendRangeWide {
            sendBassBend(glideSemis)   // a Slow Glide bass keeps the glide's bend
        } else {
            samplers[i].sendMIDIEvent(0xE0 | ch, data1: 0x00, data2: 0x40)  // reset pitch bend to center
        }
        stopSharedLFOIfIdle()
        updateSharedLFORate()
    }

    // MARK: - Sweep LFO
    // Ambient phase offsets (radians): Lead1=0°, Lead2=90°, Pads=180°, Texture=90°, Bass=270°
    // Staggered so tracks never all open/close simultaneously.
    private let ambientSweepOffset:    [Double] = [0.0,    1.5708, 3.1416, 0.0,    1.5708, 4.7124, 0.0, 0.0]
    // Pads/Texture: high-shelf sweep (1500–7000 Hz, 0.035 Hz) — body intact, only shimmer breathes.
    // Leads/Bass/Rhythm: full sweep (300–3500 Hz, 0.07 Hz).
    private let ambientSweepFloor:     [Float]  = [300,    300,    1500,   300,    1500,   300,    300, 300]
    private let ambientSweepHalfRange: [Float]  = [1600,   1600,   2750,   1600,   2750,   1600,   1600, 1600]
    private let ambientSweepPhaseInc:  [Double] = [0.02199,0.02199,0.011,  0.02199,0.011,  0.02199,0.02199, 0.02199]
    /// Ambient Zen's Pads sweep runs 1000 to 3000 Hz; every other track keeps the Ambient table.
    /// A Tomba song's Pads sweep runs from its weathered base cutoff to about 9 kHz at 0.03 Hz,
    /// after Tomba's FILTER knob (AMB-PADS-017).
    /// A Tomba song's Pads sweep range: its register's, or the other register's inside Evolve 1's flip window.
    private func tombaPadSweep() -> (floor: Float, half: Float) {
        tombaFlipSteps?.contains(currentStep) == true ? tombaSweepOther : tombaSweepHome
    }
    private func ambientSweepFloorFor(_ i: Int) -> Float {
        if cachedIsZenTomba && i == kTrackPads { return tombaPadSweep().floor }
        return cachedIsAmbientZen && i == kTrackPads ? 1000 : ambientSweepFloor[i]
    }
    private func ambientSweepHalfRangeFor(_ i: Int) -> Float {
        if cachedIsZenTomba && i == kTrackPads { return tombaPadSweep().half }
        return cachedIsAmbientZen && i == kTrackPads ? 1000 : ambientSweepHalfRange[i]
    }
    private func ambientSweepPhaseIncFor(_ i: Int) -> Double {
        if cachedIsZenTomba && i == kTrackPads { return 2 * Double.pi * AmbientZenTomba.sweepHz / 20 }
        return ambientSweepPhaseInc[i]
    }

    /// Ambient Zen's pad cutoff for a swell value: 1000 Hz at -0.5, 4500 Hz at 0.9, exponential,
    /// held between 800 and 5000 Hz.
    nonisolated static func zenPadCutoff(swell: Double) -> Float {
        Float(Swift.max(800, Swift.min(5000, 1000 * pow(4.5, (swell + 0.5) / 1.4))))
    }

    private func startSweep(forTrack i: Int) {
        sweepEnabled[i] = true
        sweepPhase[i]   = ambientMode ? ambientSweepOffset[i] : 0.0
        sweepFilters[i].auAudioUnit.shouldBypassEffect = false
        anyLFOActive   = true
        startSharedLFO()
    }

    private func stopSweep(forTrack i: Int) {
        sweepEnabled[i] = false
        sweepPhase[i]   = 0.0
        sweepFilters[i].auAudioUnit.shouldBypassEffect = true
        AudioUnitSetParameter(sweepFilters[i].audioUnit, 0, kAudioUnitScope_Global, 0, 6000, 0)
        stopSharedLFOIfIdle()
    }

    /// Puts every non-drum filter back to its pre-sweep state and the static 3 dB resonance.
    private func restoreFiltersAfterGlobalSweep() {
        globalSweepIsTide = false
        filterClosedness = 0
        for i in 0..<kTrackCount where i != kTrackDrums {
            AudioUnitSetParameter(sweepFilters[i].audioUnit, 1, kAudioUnitScope_Global, 0, 3.0, 0) // restore from 10 dB
            if preGlobalSweepEnabled[i] {
                // Track had its own sweep running — let sweepEnabled[] loop resume next tick
            } else {
                sweepFilters[i].auAudioUnit.shouldBypassEffect = true
                AudioUnitSetParameter(sweepFilters[i].audioUnit, 0, kAudioUnitScope_Global, 0, 6000, 0)
            }
        }
        stopSharedLFOIfIdle()
    }

    /// Ends a running Ambient tide at once and reopens the filters. Called when playback stops or
    /// the song ends, so the next song does not start dark. The fast sweep is left alone.
    private func cancelFilterTide() {
        guard globalSweepIsTide, globalSweepTicksRemaining > 0 else { return }
        globalSweepTicksRemaining = 0
        restoreFiltersAfterGlobalSweep()
    }

    /// Slow Ambient version of the global sweep: 16 to 24 s, the filters close to 600 Hz, hold,
    /// then reopen. Same filters and restore path as the fast sweep, but no resonance boost.
    /// Re-triggering while a tide runs does nothing, so a double tap cannot restart it.
    func triggerSlowFilterTide(tideIn: Bool = false, seconds: Int = 19, closing: Bool = false, openHold: Double? = nil) {
        guard !isGlobalSweepRunning else { return }
        preGlobalSweepEnabled = sweepEnabled
        globalSweepIsTide = true
        globalSweepIsTideIn = tideIn
        globalSweepIsTideClose = closing
        globalSweepOpenHold = openHold
        slowTotalTicks = seconds * 20   // 20 ticks a second
        globalSweepTicksRemaining = slowTotalTicks
        for i in 0..<kTrackCount where i != kTrackDrums {
            sweepFilters[i].auAudioUnit.shouldBypassEffect = false
            AudioUnitSetParameter(sweepFilters[i].audioUnit, 0, kAudioUnitScope_Global, 0, 6000, 0)
        }
        startSharedLFO()
    }

    /// Triggers a global filter sweep across all non-drum tracks (~3 seconds, open→close→open).
    /// Re-triggerable — a second call restarts from fully open so the effect is always audible.
    /// Resonance is boosted to 15 dB during the sweep for a dramatic Moog-style wah character,
    /// then restored to the 3 dB static value when the sweep completes.
    var isGlobalSweepRunning: Bool { globalSweepTicksRemaining > 0 }

    func triggerGlobalFilterSweep() {
        globalSweepIsTide = false
        preGlobalSweepEnabled = sweepEnabled
        globalSweepPhase = .pi / 2    // start at maximum cutoff (6000 Hz — fully open)
        globalSweepTicksRemaining = 60 // 60 × 50ms (20fps) ≈ 3 seconds (open → close → open)
        for i in 0..<kTrackCount where i != kTrackDrums {
            sweepFilters[i].auAudioUnit.shouldBypassEffect = false
            // Boost resonance from 3 dB (static) to 10 dB for an audible resonant wah peak.
            // 15 dB caused EXC_BAD_ACCESS on the IO thread: the resonant peak (Q≈5.6) fed into
            // delay feedback loops (up to 65% in Ambient mode) producing ~16× signal accumulation
            // that overwhelmed the dynamics processor / reverb on the render thread.
            // 10 dB (Q≈3.2) is clearly audible and dramatic without blowing up the feedback chain.
            AudioUnitSetParameter(sweepFilters[i].audioUnit, 1, kAudioUnitScope_Global, 0, 10.0, 0)
        }
        startSharedLFO()
    }

    // MARK: - Pan LFO (sine, sweeps −1.0 to +1.0)
    // Default 0.5 Hz (~2s cycle); Ambient Texture uses 0.05 Hz (~20s cycle)

    private func startPan(forTrack i: Int, hz: Double = 0.5) {
        panEnabled[i]  = true
        panPhase[i]    = 0.0
        panPhaseInc[i] = 2.0 * Double.pi * hz / 20.0  // increment per 20fps tick
        panDepth[i]    = (kosmicStyle && i == kTrackRhythm && songState?.isKosmicSpace == true) ? 0.4
                       : (ambientMode && cachedIsAmbientZen && i == kTrackRhythm) ? 0.35
                       : (ambientMode && cachedIsZenTomba && i == kTrackPads) ? 0.8   // Tomba's grains reach ±0.8
                       : (ambientMode && cachedIsAmbientZen && i == kTrackPads) ? 0.6 : 1.0
        anyLFOActive   = true
        startSharedLFO()
    }

    private func stopPan(forTrack i: Int) {
        panEnabled[i]  = false
        panPhase[i]    = 0.0
        panPhaseInc[i] = 0.0
        boosts[i].pan  = trackStaticPan[i]   // restore static position, not hard centre
        stopSharedLFOIfIdle()
    }

    // MARK: - Kosmic Drone Fade (intro/outro continuous note with boost volume ramp)
    // Uses boosts[kTrackBass/kTrackPads].outputVolume (separate from sampler mute volume).
    // Intro: 0 → 1 over the intro section duration.
    // Outro: 1 → 0 over the outro section duration.

    /// Shared linear fade-ramp using a DispatchSource timer (100 ms ticks).
    /// Sets `engine.mainMixerNode.outputVolume = startProgress × linearFade` on each tick.
    /// Calls `onTick(linearFade)` every tick for style-specific side effects.
    /// Calls `onComplete()` once when linearFade reaches 0 and cancels the source.
    /// Returns the live DispatchSourceTimer — caller must retain it and cancel on stop.
    private func makeLinearFadeTimer(
        startProgress: Float,
        remainingSecs: Double,
        schedulerID: Int,
        onTick: @escaping (Float) -> Void,
        onComplete: @escaping () -> Void
    ) -> DispatchSourceTimer {
        let startNanos = DispatchTime.now().uptimeNanoseconds
        engine.mainMixerNode.outputVolume = startProgress
        let src = DispatchSource.makeTimerSource(queue: .main)
        src.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(10))
        src.setEventHandler { [weak self] in
            guard let self, self.currentSchedulerID == schedulerID else { return }
            let elapsed    = Double(DispatchTime.now().uptimeNanoseconds - startNanos) / 1_000_000_000.0
            let linearFade = Float(max(0.0, 1.0 - elapsed / max(0.001, remainingSecs)))
            self.engine.mainMixerNode.outputVolume = startProgress * linearFade
            onTick(linearFade)
            if linearFade <= 0.0 { onComplete() }
        }
        src.resume()
        return src
    }

    private func startKosmicDroneFades(state: SongState) {
        // Cancel timers only — do NOT call stopKosmicDroneFades(), which would flash
        // volumes to 1.0 right as notes begin and cause the startup pop.
        droneFadeTimers[0]?.cancel();   droneFadeTimers[0]   = nil
        droneFadeTimers[1]?.cancel();   droneFadeTimers[1]   = nil
        kosmicIntroFadeTimer?.cancel(); kosmicIntroFadeTimer  = nil
        bodyEntranceFadeTimer?.cancel(); bodyEntranceFadeTimer = nil

        let schedulerID   = currentSchedulerID
        let intro         = state.structure.introSection
        let introEndStep  = (intro?.endBar ?? 0) * 16
        let inIntro       = intro != nil && currentStep < introEndStep

        // --- Volume setup: depends on where the playhead is ---
        if currentStep == 0, intro != nil {
            // Song start: zero everything; a master ramp + intro boost ramp will open audio.
            boosts[kTrackBass].outputVolume      = 0.0
            boosts[kTrackPads].outputVolume      = 0.0
            startPopGuardRamp(schedulerID: schedulerID)
        } else if inIntro {
            // Mid-intro seek: jump to the proportional volume so the fade continues smoothly.
            let startProg = Float(currentStep) / Float(max(1, introEndStep))
            boosts[kTrackBass].outputVolume   = startProg
            boosts[kTrackPads].outputVolume   = startProg
            engine.mainMixerNode.outputVolume = 1.0
        } else {
            // Body or outro seek: full volume immediately — no ramp.
            boosts[kTrackBass].outputVolume   = 1.0
            boosts[kTrackPads].outputVolume   = 1.0
            engine.mainMixerNode.outputVolume = 1.0
        }

        // --- Intro boost ramp (only when playhead is inside the intro) ---
        if inIntro, let intro = intro {
            let longIntroFloor: Float = intro.lengthBars >= 4 ? 0.15 : 0.0
            let startProg    = (currentStep == 0) ? longIntroFloor : Float(currentStep) / Float(max(1, introEndStep))
            let remSteps     = max(1, introEndStep - currentStep)
            // 8-bar intro: complete the fade in the first 4 bars so audio is fully up at the midpoint
            let fadeBars     = intro.lengthBars >= 8 ? intro.lengthBars / 2 : intro.lengthBars
            let fadeSteps    = min(remSteps, fadeBars * 16)
            let durationSecs = Double(fadeSteps) * state.frame.secondsPerStep
            let startNanos   = DispatchTime.now().uptimeNanoseconds

            let fadeSrc = DispatchSource.makeTimerSource(queue: .main)
            fadeSrc.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(10))
            fadeSrc.setEventHandler { [weak self] in
              MainActor.assumeIsolated {
                guard let self, self.currentSchedulerID == schedulerID else { return }
                let elapsed  = Double(DispatchTime.now().uptimeNanoseconds - startNanos) / 1_000_000_000.0
                let fraction = Float(min(1.0, elapsed / max(0.001, durationSecs)))
                let progress = startProg + fraction * (1.0 - startProg)
                let anySolo  = self.anySoloActive
                let bassMuted = self.muteState[kTrackBass] || (anySolo && !self.soloState[kTrackBass])
                let padsMuted = self.muteState[kTrackPads] || (anySolo && !self.soloState[kTrackPads])
                self.boosts[kTrackBass].outputVolume = bassMuted ? 0.0 : progress
                self.boosts[kTrackPads].outputVolume = padsMuted ? 0.0 : progress
                if progress >= 1.0 {
                    self.kosmicIntroFadeTimer?.cancel()
                    self.kosmicIntroFadeTimer = nil
                }
              }
            }
            fadeSrc.resume()
            kosmicIntroFadeTimer = fadeSrc

            // At body boundary: stop intro effects and start body entrance fade.
            let stepsUntilBody = max(0, introEndStep - currentStep)
            let delayToBody    = Double(stepsUntilBody) * state.frame.secondsPerStep
            DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delayToBody) {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.isPlaying, self.currentSchedulerID == schedulerID else { return }
                    self.startBodyEntranceFade(state: state, schedulerID: schedulerID)
                }
            }
        }

        startOutroDroneFade(state: state, schedulerID: schedulerID)
    }

    private func startOutroDroneFade(state: SongState, schedulerID: Int) {
        guard let outro = state.structure.outroSection else { return }
        let outroStartStep = outro.startBar * 16
        let outroEndStep   = outro.endBar   * 16
        let totalSteps     = outroEndStep - outroStartStep
        guard totalSteps > 0, currentStep < outroEndStep else { return }

        let sps             = state.frame.secondsPerStep
        let stepsUntilStart = max(0, outroStartStep - currentStep)
        let delaySeconds    = Double(stepsUntilStart) * sps

        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delaySeconds) { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isPlaying, self.currentSchedulerID == schedulerID else { return }
                guard self.droneFadeTimers[1] == nil else { return }

                let elapsedInOutro = max(0, self.currentStep - outroStartStep)
                let startProgress  = Float(1.0 - Double(elapsedInOutro) / Double(totalSteps))
                let remainingSecs  = Double(totalSteps - elapsedInOutro) * sps
                let startNanos     = DispatchTime.now().uptimeNanoseconds

                self.boosts[kTrackBass].outputVolume = startProgress
                self.boosts[kTrackPads].outputVolume = startProgress

                let src = DispatchSource.makeTimerSource(queue: .main)
                src.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(10))
                src.setEventHandler { [weak self] in
                  MainActor.assumeIsolated {
                    guard let self, self.currentSchedulerID == schedulerID else { return }
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - startNanos) / 1_000_000_000.0
                    let linearFade = Float(max(0.0, 1.0 - elapsed / max(0.001, remainingSecs)))
                    let vol = startProgress * linearFade
                    let anySolo = self.anySoloActive
                    for trackIdx in [kTrackBass, kTrackPads] {
                        let muted = self.muteState[trackIdx] || (anySolo && !self.soloState[trackIdx])
                        self.boosts[trackIdx].outputVolume = muted ? 0.0 : vol
                    }
                    if linearFade <= 0.0 {
                        self.droneFadeTimers[1]?.cancel()
                        self.droneFadeTimers[1] = nil
                    }
                  }
                }
                src.resume()
                self.droneFadeTimers[1] = src
            }
        }
    }

    private func stopKosmicDroneFades() {
        droneFadeTimers[0]?.cancel()
        droneFadeTimers[0] = nil
        droneFadeTimers[1]?.cancel()
        droneFadeTimers[1] = nil
        bodyEntranceFadeTimer?.cancel()
        bodyEntranceFadeTimer = nil
        // Restore volumes that the intro/outro ramp may have left at non-unity values
        boosts[kTrackBass].outputVolume = 1.0
        boosts[kTrackPads].outputVolume = 1.0
        engine.mainMixerNode.outputVolume = 1.0
        applyMuteState()
    }

    // MARK: - Motorik fade (intro 0→1, outro 1→0 on mainMixerNode — all tracks)
    // Unlike Kosmic (which fades per-track boosts for bass+pads only), Motorik fades all
    // tracks together via the master mixer node, since every track participates in intro/outro.
    // The same 4-case position logic as Kosmic is used to prevent the seek-silence bug.

    private func startMotorikFades(state: SongState) {
        // Cancel existing timers inline — no volume restore (position-based setup below handles it)
        motorikFadeTimers[0]?.cancel(); motorikFadeTimers[0] = nil
        motorikFadeTimers[1]?.cancel(); motorikFadeTimers[1] = nil

        let schedulerID    = currentSchedulerID
        let intro          = state.structure.introSection
        let introEndStep   = (intro?.endBar ?? 0) * 16
        let inIntro        = intro != nil && currentStep < introEndStep
        let outro          = state.structure.outroSection
        let totalBars      = state.frame.totalBars
        let outroStartStep = (outro?.startBar ?? totalBars) * 16   // Int.max would overflow × 16
        let outroEndStep   = (outro?.endBar   ?? totalBars) * 16
        let inOutro        = outro != nil && currentStep >= outroStartStep && currentStep < outroEndStep

        // --- Volume setup: depends on where the playhead is ---
        if currentStep == 0, intro != nil {
            // Song start: already zeroed in play(); confirm 0 here for safety.
            engine.mainMixerNode.outputVolume = 0.0
        } else if inIntro {
            // Mid-intro seek: jump to proportional volume so the fade continues smoothly.
            let startProg = Float(currentStep) / Float(max(1, introEndStep))
            engine.mainMixerNode.outputVolume = startProg
        } else if inOutro, let outro = outro {
            // In outro: set to the proportional remaining volume.
            let totalOutroSteps = outro.endBar * 16 - outroStartStep
            let elapsed         = currentStep - outroStartStep
            engine.mainMixerNode.outputVolume = Float(max(0.0, 1.0 - Double(elapsed) / Double(max(1, totalOutroSteps))))
        } else {
            // Body (past intro, before outro) or no intro/outro: full volume.
            engine.mainMixerNode.outputVolume = 1.0
        }

        // --- Intro ramp timer ---
        if inIntro, let intro = intro {
            let startProg    = (currentStep == 0) ? Float(0) : Float(currentStep) / Float(max(1, introEndStep))
            let remSteps     = max(1, introEndStep - currentStep)
            let durationSecs = Double(remSteps) * state.frame.secondsPerStep
            let startNanos   = DispatchTime.now().uptimeNanoseconds

            let fadeSrc = DispatchSource.makeTimerSource(queue: .main)
            fadeSrc.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(10))
            fadeSrc.setEventHandler { [weak self] in
                guard let self, self.currentSchedulerID == schedulerID else { return }
                let elapsed  = Double(DispatchTime.now().uptimeNanoseconds - startNanos) / 1_000_000_000.0
                let fraction = Float(min(1.0, elapsed / max(0.001, durationSecs)))
                let progress = startProg + fraction * (1.0 - startProg)
                self.engine.mainMixerNode.outputVolume = progress
                if progress >= 1.0 {
                    self.motorikFadeTimers[0]?.cancel()
                    self.motorikFadeTimers[0] = nil
                }
            }
            fadeSrc.resume()
            motorikFadeTimers[0] = fadeSrc
        }

        startMotorikOutroFade(state: state, schedulerID: schedulerID)
    }

    private func startMotorikOutroFade(state: SongState, schedulerID: Int) {
        guard let outro = state.structure.outroSection else { return }
        let outroStartStep = outro.startBar * 16
        let outroEndStep   = outro.endBar   * 16
        let totalSteps     = outroEndStep - outroStartStep
        guard totalSteps > 0, currentStep < outroEndStep else { return }

        let sps             = state.frame.secondsPerStep
        let stepsUntilStart = max(0, outroStartStep - currentStep)
        let delaySeconds    = Double(stepsUntilStart) * sps

        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delaySeconds) { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isPlaying, self.currentSchedulerID == schedulerID else { return }
                guard self.motorikFadeTimers[1] == nil else { return }

                let elapsedInOutro = max(0, self.currentStep - outroStartStep)
                let startProgress  = Float(1.0 - Double(elapsedInOutro) / Double(totalSteps))
                let remainingSecs  = Double(totalSteps - elapsedInOutro) * sps
                let startNanos     = DispatchTime.now().uptimeNanoseconds

                self.motorikFadeTimers[1] = self.makeLinearFadeTimer(
                    startProgress: startProgress, remainingSecs: remainingSecs,
                    schedulerID: schedulerID,
                    onTick: { _ in },
                    onComplete: {
                        self.motorikFadeTimers[1]?.cancel()
                        self.motorikFadeTimers[1] = nil
                        self.allNotesOff()
                        self.clearEffectTails()
                    }
                )
            }
        }
    }

    private func stopMotorikFades() {
        motorikFadeTimers[0]?.cancel()
        motorikFadeTimers[0] = nil
        motorikFadeTimers[1]?.cancel()
        motorikFadeTimers[1] = nil
        engine.mainMixerNode.outputVolume = 1.0
        applyMuteState()
    }

    // MARK: - Ambient per-note attack/decay fades

    /// Smoothly ramps boosts[trackIndex].outputVolume to `toVolume` over `duration` seconds.
    /// Called on the main actor (from the onStep main.async block).
    /// Updates fade state for the channel and starts the shared timer if not already running —
    /// no DispatchSource is created or cancelled per note event.
    private func startAmbientBoostFade(trackIndex: Int, toVolume: Float, duration: Double) {
        let idx = trackIndex == kTrackBass ? 0 : 1
        ambientNoteFadeFromVol[idx]    = boosts[trackIndex].outputVolume
        ambientNoteFadeToVol[idx]      = toVolume
        ambientNoteFadeDuration[idx]   = max(0.001, duration)
        ambientNoteFadeStartNanos[idx] = DispatchTime.now().uptimeNanoseconds
        ambientNoteFadeActive[idx]     = true

        // Start shared timer only if not already running
        guard ambientFadeTimer == nil else { return }
        let src = DispatchSource.makeTimerSource(queue: .main)
        src.schedule(deadline: .now(), repeating: .milliseconds(50), leeway: .milliseconds(10))
        src.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.tickAmbientFades() }
        }
        src.resume()
        ambientFadeTimer = src
    }

    /// 20 Hz tick: advances all active ambient fade channels, stops timer when all complete.
    private func tickAmbientFades() {
        let now = DispatchTime.now().uptimeNanoseconds
        var anyActive = false
        for idx in 0..<2 {
            guard ambientNoteFadeActive[idx] else { continue }
            let trackIndex = idx == 0 ? kTrackBass : kTrackPads
            let startNanos = ambientNoteFadeStartNanos[idx]
            let elapsed = startNanos <= now ? Double(now - startNanos) / 1_000_000_000.0 : 0.0
            let t       = Float(min(1.0, elapsed / ambientNoteFadeDuration[idx]))
            let vol     = ambientNoteFadeFromVol[idx] + t * (ambientNoteFadeToVol[idx] - ambientNoteFadeFromVol[idx])
            let muted   = muteState[trackIndex] || (anySoloActive && !soloState[trackIndex])
            boosts[trackIndex].outputVolume = muted ? 0.0 : vol
            if t >= 1.0 { ambientNoteFadeActive[idx] = false } else { anyActive = true }
        }
        if !anyActive {
            ambientFadeTimer?.cancel()
            ambientFadeTimer = nil
        }
    }

    private func stopAmbientNoteFades() {
        ambientFadeTimer?.cancel()
        ambientFadeTimer = nil
        ambientNoteFadeActive = [false, false]
        boosts[kTrackBass].outputVolume = 1.0
        boosts[kTrackPads].outputVolume = 1.0
    }

    // MARK: - Ambient song-level outro fade

    /// Fades engine.mainMixerNode.outputVolume 1→0 over the declared outro section,
    /// or over the last 4–6 bars when no outro exists (pureDrone form).
    private func startAmbientOutroFade(state: SongState, schedulerID: Int) {
        ambientOutroFadeTimer?.cancel()
        ambientOutroFadeTimer = nil

        let totalBars = state.frame.totalBars
        // Use the structural outro when present (extended states have one anchored to the
        // real ending bars).  For plain ambient songs started from step 0 with no structural
        // outro, fall back to a 4–6 bar heuristic (scaled to song length).  For pass states
        // (phase 1 / phase 2) that start mid-song and have no outro section, skip the fade
        // entirely — the single fade on the final extended state covers the ending.
        let outroStart: Int
        if let outroSection = state.structure.outroSection {
            outroStart = outroSection.startBar
        } else if currentStep == 0 {
            let fadeBars = min(6, max(4, totalBars / 10))
            outroStart = max(0, totalBars - fadeBars)
        } else {
            return
        }
        let outroStartStep = outroStart * 16
        let outroEndStep   = totalBars * 16
        let totalSteps     = outroEndStep - outroStartStep
        guard totalSteps > 0, currentStep < outroEndStep else { return }

        let sps             = state.frame.secondsPerStep
        let stepsUntilStart = max(0, outroStartStep - currentStep)
        let delaySeconds    = Double(stepsUntilStart) * sps

        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + delaySeconds) { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isPlaying, self.currentSchedulerID == schedulerID else { return }
                guard self.ambientOutroFadeTimer == nil else { return }

                let elapsedInOutro = max(0, self.currentStep - outroStartStep)
                let startProgress  = Float(1.0 - Double(elapsedInOutro) / Double(totalSteps))
                let remainingSecs  = Double(totalSteps - elapsedInOutro) * sps
                let startNanos     = DispatchTime.now().uptimeNanoseconds

                // Fire allNotesOff() early so Ambient release envelopes (up to 2s) complete
                // and the reverb drains before the fade reaches 0.
                var notesOffFired = false
                self.ambientOutroFadeTimer = self.makeLinearFadeTimer(
                    startProgress: startProgress, remainingSecs: remainingSecs,
                    schedulerID: schedulerID,
                    onTick: { fade in
                        if fade <= 0.15 && !notesOffFired {
                            notesOffFired = true
                            self.allNotesOff()
                        }
                    },
                    onComplete: {
                        self.ambientOutroFadeTimer?.cancel()
                        self.ambientOutroFadeTimer = nil
                        self.clearEffectTails()
                    }
                )
            }
        }
    }

    private func stopAmbientOutroFade() {
        ambientOutroFadeTimer?.cancel()
        ambientOutroFadeTimer = nil
        engine.mainMixerNode.outputVolume = 1.0
    }

    // MARK: - Kosmic body entrance fade
    // Tracks that have no events in the intro section enter cold at the body downbeat.
    // This fades their sampler volume 0→1 over 1 bar so the entrance is smooth, not a slam.

    private func startBodyEntranceFade(state: SongState, schedulerID: Int) {
        guard let intro = state.structure.introSection else { return }
        let introEndStep = intro.endBar * 16

        // Identify tracks with no intro events — they're "cold entrants" at the body start.
        var tracksToFade: [Int] = []
        for i in 0..<kTrackCount {
            guard i != kTrackBass && i != kTrackPads else { continue }  // drone tracks handled separately
            let hasIntroNotes = state.trackEvents[i].contains { $0.stepIndex < introEndStep }
            if !hasIntroNotes { tracksToFade.append(i) }
        }
        guard !tracksToFade.isEmpty else { return }

        // Silence them now; the timer will ramp them up.
        for i in tracksToFade { samplers[i].volume = 0.0 }

        let fadeSecs  = Double(8) * state.frame.secondsPerStep  // half bar — quick entrance, not a slam
        let startNanos = DispatchTime.now().uptimeNanoseconds

        let src = DispatchSource.makeTimerSource(queue: .main)
        src.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(10))
        src.setEventHandler { [weak self] in
            guard let self, self.currentSchedulerID == schedulerID else { return }
            let elapsed  = Double(DispatchTime.now().uptimeNanoseconds - startNanos) / 1_000_000_000.0
            let progress = min(1.0, elapsed / max(0.001, fadeSecs))
            let curved   = Float(Foundation.sqrt(progress))
            let anySolo  = self.anySoloActive
            for i in tracksToFade {
                let muted = self.muteState[i] || (anySolo && !self.soloState[i])
                self.samplers[i].volume = muted ? 0.0 : curved * self.trackBaseVolume[i]
            }
            if progress >= 1.0 {
                self.bodyEntranceFadeTimer?.cancel()
                self.bodyEntranceFadeTimer = nil
                self.applyMuteState()  // restore authoritative mute/solo volumes
            }
        }
        src.resume()
        bodyEntranceFadeTimer = src
    }

    // MARK: - Channel volume (CC7)

    func setChannelVolume(_ volume: Int, forTrack trackIndex: Int) {
        guard trackIndex < samplers.count else { return }
        let value = UInt8(clamping: volume)
        samplers[trackIndex].sendController(7, withValue: value, onChannel: gmChannel(trackIndex))
    }

    // MARK: - All-notes-off (used by stop())

    private func allNotesOff() {
        for (i, sampler) in samplers.enumerated() {
            let ch = gmChannel(i)
            // CC 120 = All Sound Off, CC 123 = All Notes Off
            sampler.sendController(120, withValue: 0, onChannel: ch)
            sampler.sendController(123, withValue: 0, onChannel: ch)
        }
    }

    // MARK: - Private setup

    private func setupEngine() {
        #if os(iOS)
        // Exclusive playback category: activating our session interrupts other apps (Apple Music,
        // Audible, etc.) and they can interrupt us — the correct behaviour for a music app.
        // Must be set before engine.start() so the session is configured before audio routes open.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        #endif

        engine.attach(mixer)
        engine.connect(mixer, to: engine.mainMixerNode, format: nil)

        // Reverb buses: 100% wet — each bus adds only the reverb tail; dry signal bypasses via fan-out.
        reverbBusLarge.loadFactoryPreset(busLargePreset)
        reverbBusLarge.wetDryMix = 100
        reverbBusSmall.loadFactoryPreset(busSmallPreset)
        reverbBusSmall.wetDryMix = 100

        engine.attach(reverbBusMixerLarge)
        engine.attach(reverbBusMixerSmall)
        engine.attach(reverbBusLarge)
        engine.attach(reverbBusSmall)
        reverbLargeLowCut.bands[0].filterType = .highPass
        reverbLargeLowCut.bands[0].frequency  = 300
        reverbLargeLowCut.bands[0].bypass     = false
        reverbLargeLowCut.auAudioUnit.shouldBypassEffect = true
        engine.attach(reverbLargeLowCut)
        engine.connect(reverbBusMixerLarge, to: reverbLargeLowCut, format: nil)
        engine.connect(reverbLargeLowCut, to: reverbBusLarge, format: nil)
        engine.connect(reverbBusMixerSmall, to: reverbBusSmall, format: nil)
        // Return the two buses on input buses ABOVE the track range, explicitly.
        //
        // These used to connect with the default "next available" bus, which handed them
        // inputs 0 and 1 because nothing else was connected to `mixer` yet. The per-track
        // loop below then claims buses 0...kTrackCount-1 explicitly, and claiming a bus
        // replaces whatever was on it — silently displacing both reverb returns. The sends
        // still fed the buses, the buses still produced reverb, and none of it reached the
        // mixer. Playback had no bus reverb at all; offline export, which builds its own
        // per-track reverbs, was unaffected, which is why exports sounded far wetter.
        //
        // `ReverbBusRoutingTests` pins the returns against this.
        engine.connect(reverbBusLarge, to: [
            AVAudioConnectionPoint(node: mixer, bus: AVAudioNodeBus(kTrackCount))
        ], fromBus: 0, format: nil)
        engine.connect(reverbBusSmall, to: [
            AVAudioConnectionPoint(node: mixer, bus: AVAudioNodeBus(kTrackCount + 1))
        ], fromBus: 0, format: nil)

        for i in 0..<kTrackCount {
            let sampler      = AVAudioUnitSampler()
            let boost        = AVAudioMixerNode()   // outputVolume > 1 = boost; pan = auto-pan
            let sweepFilter  = AVAudioUnitEffect(audioComponentDescription: Self.lpDesc)
            let delay        = AVAudioUnitDelay()
            let comp         = AVAudioUnitEffect(audioComponentDescription: Self.compDesc)
            let distortion   = AVAudioUnitEffect(audioComponentDescription: Self.distDesc)
            let lowEQ        = AVAudioUnitEQ(numberOfBands: 2)
            let sendMixer    = AVAudioMixerNode()   // reverb send tap — volume = wet gain (0 until style set)
            let fanMixer     = AVAudioMixerNode()   // V3-native pass-through; fan-out source to dry path + send

            // Boost: unity gain, centre pan by default
            boost.outputVolume = 1.0
            boost.pan          = 0.0

            // Sweep filter: high cutoff (open), slight resonance for Moog character, bypassed until enabled
            AudioUnitSetParameter(sweepFilter.audioUnit, 0, kAudioUnitScope_Global, 0, 6000, 0) // cutoff Hz
            AudioUnitSetParameter(sweepFilter.audioUnit, 1, kAudioUnitScope_Global, 0,  3.0, 0) // resonance dB
            sweepFilter.auAudioUnit.shouldBypassEffect = true

            // Delay: 16th-note echo, rolled off above 6kHz
            delay.delayTime     = 0.125
            delay.feedback      = 40
            delay.lowPassCutoff = 6000
            delay.wetDryMix     = 0
            delay.auAudioUnit.shouldBypassEffect = true

            // Comp: threshold -15 dB, fast attack (2 ms), moderate release (80 ms), +4 dB makeup
            AudioUnitSetParameter(comp.audioUnit, 0, kAudioUnitScope_Global, 0, -15.0, 0)
            AudioUnitSetParameter(comp.audioUnit, 1, kAudioUnitScope_Global, 0,   5.0, 0)
            AudioUnitSetParameter(comp.audioUnit, 2, kAudioUnitScope_Global, 0,   1.0, 0)
            AudioUnitSetParameter(comp.audioUnit, 4, kAudioUnitScope_Global, 0, 0.002, 0)
            AudioUnitSetParameter(comp.audioUnit, 5, kAudioUnitScope_Global, 0,  0.08, 0)
            AudioUnitSetParameter(comp.audioUnit, 6, kAudioUnitScope_Global, 0,   4.0, 0)
            comp.auAudioUnit.shouldBypassEffect = true

            // Distortion: soft-clip saturation — SoftClipGain +6 dB, FinalMix 50%; bypassed until enabled
            AudioUnitSetParameter(distortion.audioUnit, 14, kAudioUnitScope_Global, 0,  6.0, 0) // SoftClipGain dB
            AudioUnitSetParameter(distortion.audioUnit, 15, kAudioUnitScope_Global, 0, 50.0, 0) // FinalMix %
            distortion.auAudioUnit.shouldBypassEffect = true

            // Low shelf: +5 dB at 80 Hz, bypassed until enabled
            lowEQ.bands[0].filterType = .lowShelf
            lowEQ.bands[0].frequency  = 80
            lowEQ.bands[0].gain       = 5.0
            lowEQ.bands[0].bypass     = false
            // High-pass: 250 Hz, -12 dB/oct — enabled for Lead/Texture in Ambient mode to
            // prevent reverb muddiness; bypassed by default and in Kosmic/Motorik
            lowEQ.bands[1].filterType = .highPass
            lowEQ.bands[1].frequency  = 250
            lowEQ.bands[1].bypass     = true
            lowEQ.auAudioUnit.shouldBypassEffect = true

            // Send mixer: starts silent; style methods set the level and bus assignment.
            sendMixer.outputVolume = 0

            engine.attach(sampler)
            engine.attach(boost)
            engine.attach(sweepFilter)
            engine.attach(delay)
            engine.attach(comp)
            engine.attach(distortion)
            let airEQ = AVAudioUnitEQ(numberOfBands: 2)
            airEQ.bands[0].filterType = .parametric  // presence peak: upper-mid bite (Fender presence zone)
            airEQ.bands[0].frequency  = 4000
            airEQ.bands[0].gain       = 5.0
            airEQ.bands[0].bandwidth  = 1.5          // broad, natural-sounding peak
            airEQ.bands[0].bypass     = false
            airEQ.bands[1].filterType = .highShelf   // air shelf: opens up top end
            airEQ.bands[1].frequency  = 8000
            airEQ.bands[1].gain       = 7.5
            airEQ.bands[1].bypass     = false
            airEQ.auAudioUnit.shouldBypassEffect = true  // bypassed until Air chip is enabled

            engine.attach(lowEQ)
            engine.attach(airEQ)
            engine.attach(sendMixer)
            engine.attach(fanMixer)

            // Chain: sampler → boost → sweep → delay → comp → dist → lowEQ → airEQ → fanMixer ─┬→ mixer (dry)
            //                                                                                     └→ sendMixer → small bus (default)
            // fanMixer is a V3-native AVAudioMixerNode inserted between the V2-bridged airEQ and the
            // fan-out destinations. Fanning out from a V2 unit directly caused recursive render loops
            // on macOS 26 after extended runtime (crash: EXC_BAD_ACCESS on com.apple.audio.IOThread.client).
            engine.connect(sampler,     to: boost,       format: nil)
            engine.connect(boost,       to: sweepFilter, format: nil)
            engine.connect(sweepFilter, to: delay,       format: nil)
            engine.connect(delay,       to: comp,        format: nil)
            engine.connect(comp,        to: distortion,  format: nil)
            engine.connect(distortion,  to: lowEQ,       format: nil)
            engine.connect(lowEQ,       to: airEQ,       format: nil)
            engine.connect(airEQ,       to: fanMixer,    format: nil)
            engine.connect(fanMixer, to: [
                AVAudioConnectionPoint(node: mixer,     bus: AVAudioNodeBus(i)),
                AVAudioConnectionPoint(node: sendMixer, bus: 0)
            ], fromBus: 0, format: nil)
            engine.connect(sendMixer, to: reverbBusMixerSmall, format: nil)

            samplers.append(sampler)
            boosts.append(boost)
            sweepFilters.append(sweepFilter)
            delays.append(delay)
            comps.append(comp)
            distortions.append(distortion)
            lowEQs.append(lowEQ)
            airEQs.append(airEQ)
            reverbSendMixers.append(sendMixer)
            fanMixers.append(fanMixer)
        }
        loadGMPrograms()
    }

    #if os(iOS)
    /// Activates the shared session and returns the failure, if any, so a start error can say
    /// whether the session was the problem.
    private func activateSession() -> NSError? {
        do { try AVAudioSession.sharedInstance().setActive(true); return nil }
        catch { return error as NSError }
    }

    /// Seconds to wait before each retry after a failed first start. The wait grows because a
    /// Bluetooth route that was idle can take a second or two to wake. After the last one we give up.
    private static let startRetryGaps: [TimeInterval] = [0.3, 0.5, 1.0, 2.0]

    /// True when the current output is a Bluetooth route (A2DP, HFP or LE).
    private func outputIsBluetooth() -> Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains {
            $0.portType == .bluetoothA2DP || $0.portType == .bluetoothHFP || $0.portType == .bluetoothLE
        }
    }

    /// One short line for the log: the current output and the session's sample rate, the engine's
    /// own output rate (0 Hz while the session has a rate means a stale engine), the activation
    /// result and whether another app is playing.
    private func sessionSummary(activateError: NSError?) -> String {
        let session = AVAudioSession.sharedInstance()
        let out = session.currentRoute.outputs.first?.portName ?? "No output"
        let act = activateError.map { "activate \($0.code)" } ?? "activate ok"
        let engineOut = Int(engine.outputNode.outputFormat(forBus: 0).sampleRate)
        let other = session.isOtherAudioPlaying ? "yes" : "no"
        return "\(out) at \(Int(session.sampleRate)) Hz, engine \(engineOut) Hz, \(act), other audio \(other)"
    }
    #endif

    /// Starts the engine. Returns false when every attempt failed (the failure is already logged),
    /// so play() can stay stopped instead of advancing the song in silence.
    @discardableResult
    private func startEngine() -> Bool {
        #if os(iOS)
        // Session must be active before the engine starts — starting on an inactive session
        // causes the engine to open onto a dead route, producing silence even though isRunning=true.
        // Re-assert the preferred buffer duration here in case it was cleared by an interruption.
        try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(0.023)
        var activateError = activateSession()
        #endif
        do {
            try engine.start()
            #if os(iOS)
            failedStartStreak = 0
            #endif
            return true
        }
        catch {
            var lastError = error as NSError
            #if os(iOS)
            let firstCode = lastError.code
            var tries = 1
            // Retry with a growing wait (0.3, 0.5, 1, 2 s). The first retry is a plain restart on a
            // freshly reactivated session (a route still switching, e.g. a multipoint headset just
            // handed to another device, can fail the first start with -50). Later retries rebuild:
            // the engine's output connection was made under an earlier route and can no longer
            // match the hardware, so reset the engine, drop and re-make the main mixer to output
            // connection so it takes the current hardware format, and cycle the session.
            for (index, gap) in Self.startRetryGaps.enumerated() {
                let rebuild = index > 0
                engine.stop()
                if rebuild {
                    engine.reset()
                    engine.disconnectNodeOutput(engine.mainMixerNode)
                    try? AVAudioSession.sharedInstance().setActive(false)
                }
                Thread.sleep(forTimeInterval: gap)   // let the route settle; only runs after a failure
                activateError = activateSession()
                if rebuild {
                    // Use the hardware format explicitly: format nil would reuse the mixer's stale one.
                    // A dead route reports 0 Hz, and connecting with that raises, so fall back to nil then.
                    // Always reconnect: leaving the mixer unplugged would make a later start play silence.
                    let hwFormat = engine.outputNode.outputFormat(forBus: 0)
                    let usable = hwFormat.sampleRate > 0 && hwFormat.channelCount > 0
                    engine.connect(engine.mainMixerNode, to: engine.outputNode, format: usable ? hwFormat : nil)
                }
                tries += 1
                do {
                    try engine.start()
                    let what = rebuild ? "rebuilt" : "restarted"
                    onEngineRecovered?("Audio engine \(what) after error \(firstCode), try \(tries)")
                    failedStartStreak = 0
                    return true
                } catch { lastError = error as NSError }
            }
            failedStartStreak += 1
            let bluetooth = outputIsBluetooth()
            if failedStartStreak == 1 {
                let detail = sessionSummary(activateError: activateError)
                print(detail)
                onEngineDiagnostic?(detail)
                // The route is stated as a fact; -50 is a generic parameter error, so it is not called a cause.
                let route = bluetooth ? ", Bluetooth out" : ""
                let msg = "Audio engine fail (\(lastError.code)\(route))"
                print(msg)
                onEngineError?(msg, bluetooth)
            } else {
                // The detail is already in the log above; a repeat only says it is still stuck.
                onEngineError?("Audio still stuck (press \(failedStartStreak))", bluetooth)
            }
            return false
            #else
            let msg = "Audio engine fail (\(lastError.code))"
            print(msg)
            onEngineError?(msg, false)
            return false
            #endif
        }
    }

private func loadGMPrograms() {
        let bankURL = gmDLSSoundBankURL()
        for i in 0..<kTrackCount {
            let program = kDefaultGMPrograms[i] ?? 0
            let isDrum  = (i == kTrackDrums)
            // bankMSB: 0x79 = melodic GM, 0x78 = percussion (GM drum channel 10)
            let bankMSB: UInt8 = isDrum ? 0x78 : 0x79
            // Texture pads tend to be quiet — boost their default volume
            if i == kTrackTexture { samplers[i].volume = 1.4 }
            try? samplers[i].loadSoundBankInstrument(
                at: bankURL, program: program, bankMSB: bankMSB, bankLSB: 0
            )
            // Seed the cache so setProgram() skips redundant reloads of the startup defaults
            currentProgram[i] = Int(program)
            currentBankMSB[i] = bankMSB
        }
    }


    /// Single source of truth for external piano SF2 URLs — also used by OfflineExport.
    nonisolated static func externalPianoURL(fileIndex: Int) -> URL? {
        fileIndex == 1 ? Bundle.main.url(forResource: "SC55 Piano_V2", withExtension: "sf2") : nil
    }

    private func gmDLSSoundBankURL() -> URL {
        // Prefer Zudio.sf2 (stripped GeneralUser GS), fall back to full GU, then Apple DLS.
        if let sf2 = Bundle.main.url(forResource: "Zudio", withExtension: "sf2") { return sf2 }
        if let sf2 = Bundle.main.url(forResource: "GeneralUser_GS_v1.471", withExtension: "sf2") { return sf2 }
        return URL(fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")
    }

    /// Spec: MIDI channel assignment — drums must use channel 9 (GM drums).
    nonisolated private func gmChannel(_ trackIndex: Int) -> UInt8 {
        trackIndex == kTrackDrums ? 9 : UInt8(trackIndex)
    }

    /// Spec §Mute and Solo: set sampler output volume to 0; keep dispatching events for sync.
    /// Lead Synth (kTrackLeadSynth) is invisible to the user — it always mirrors Lead 1's mute/solo state.
    private func applyMuteState() {
        let anySolo = anySoloActive
        for i in 0..<samplers.count {
            let effectiveSolo = (i == kTrackLeadSynth) ? soloState[kTrackLead1] : soloState[i]
            let effectiveMute = (i == kTrackLeadSynth) ? muteState[kTrackLead1] : muteState[i]
            let muted = effectiveMute || (anySolo && !effectiveSolo)
            samplers[i].volume = muted ? 0.0 : trackBaseVolume[i]
            // Zero the reverb send when muted so the shared bus tail doesn't continue from a muted track.
            applyReverbAmount(i, wetDryMix: (muted || !reverbEnabled[i]) ? 0 : perTrackReverbWet[i])
        }
    }

    // MARK: - Audio export (real-time tap capture)

    /// Records the song by tapping the main mixer output during live playback.
    /// Captures exactly what the user hears — all effects, reverb, and samplers are live.
    ///
    /// A 500 ms pre-delay is inserted after stop() before the tap starts — this lets reverb
    /// tails from prior playback drain to silence so they never bleed into the recorded file.
    ///
    /// Full-song mode adds a 2.5-second reverb tail after the last bar.
    /// Sample mode captures up to 60 seconds with a 5-second linear fade-out at the end.
    func exportAudio(
        url: URL,
        state: SongState,
        sampleMode: Bool = false,
        onProgress: @escaping @Sendable (Double) -> Void,
        onComplete: @escaping @Sendable (Error?) -> Void
    ) {
        stop()
        // Increment schedulerID to invalidate any pending onStep async blocks from the
        // previous playback session — they check this ID before writing currentStep and
        // would otherwise race to overwrite the 0 we set here.
        currentSchedulerID += 1
        currentStep = 0
        displayStep = 0
        currentBar  = 0

        // Store callback now so cancelExport() works even during the pre-delay window.
        currentExportOnComplete = onComplete

        // 500 ms silence: lets cathedral/chamber reverb tails from prior playback decay
        // before the tap opens. The engine keeps running; samplers are silent via allNotesOff.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.currentExportOnComplete != nil else { return }
            self.installExportTap(url: url, state: state, sampleMode: sampleMode,
                                  onProgress: onProgress, onComplete: onComplete)
        }
    }

    private func installExportTap(
        url: URL,
        state: SongState,
        sampleMode: Bool,
        onProgress: @escaping @Sendable (Double) -> Void,
        onComplete: @escaping @Sendable (Error?) -> Void
    ) {
        let mixerNode       = engine.mainMixerNode
        let tapFormat       = mixerNode.outputFormat(forBus: 0)
        let sr              = tapFormat.sampleRate
        let sps             = state.frame.secondsPerStep
        let songMusicFrames = Int64(Double(state.frame.totalBars * 16) * sr * sps)

        let musicFrames:    Int64
        let totalFrames:    Int64
        let fadeStartFrame: Int64

        if sampleMode {
            musicFrames    = min(songMusicFrames, Int64(60.0 * sr))
            totalFrames    = musicFrames
            fadeStartFrame = max(0, musicFrames - Int64(5.0 * sr))
        } else {
            musicFrames    = songMusicFrames
            totalFrames    = musicFrames + Int64(sr * 2.7)   // 2.5 s tail + 0.2 s start gap
            fadeStartFrame = Int64.max
        }

        let outputSettings: [String: Any] = [
            AVFormatIDKey:         kAudioFormatMPEG4AAC,
            AVSampleRateKey:       sr,
            AVNumberOfChannelsKey: tapFormat.channelCount,
            AVEncoderBitRateKey:   128_000
        ]
        let audioFile: AVAudioFile
        do {
            audioFile = try AVAudioFile(forWriting: url, settings: outputSettings)
        } catch {
            currentExportOnComplete = nil
            onComplete(error)
            return
        }

        let tapState = ExportTapState()
        tapState.fadeStartFrame  = fadeStartFrame
        tapState.fadeTotalFrames = totalFrames
        currentExportTap        = tapState

        // Silence the first 100 ms of captured audio regardless of mixer volume state.
        // This is a belt-and-suspenders guard against any DSP-init transient that slips
        // through between the time outputVolume is set to 0 and the render thread picks it up.
        let silenceFrames = Int64(0.100 * sr)

        mixerNode.installTap(onBus: 0, bufferSize: 4096, format: tapFormat) { [weak self] buf, _ in
            guard !tapState.done else { return }
            let remaining = totalFrames - tapState.frames
            guard remaining > 0 else { return }
            if Int64(buf.frameLength) > remaining {
                buf.frameLength = AVAudioFrameCount(remaining)
            }

            // Zero the first 100 ms of the captured audio to suppress any startup transient.
            let bufStart = tapState.frames
            if bufStart < silenceFrames, let channelData = buf.floatChannelData {
                let nch     = Int(buf.format.channelCount)
                let zeroEnd = min(silenceFrames - bufStart, Int64(buf.frameLength))
                for ch in 0..<nch { memset(channelData[ch], 0, Int(zeroEnd) * MemoryLayout<Float>.size) }
            }

            // Linear fade-out for sample mode.

            let fadeLen  = tapState.fadeTotalFrames - tapState.fadeStartFrame
            if fadeLen > 0 && bufStart + Int64(buf.frameLength) > tapState.fadeStartFrame,
               let channelData = buf.floatChannelData {
                let nch = Int(buf.format.channelCount)
                for i in 0..<Int(buf.frameLength) {
                    let absFrame = bufStart + Int64(i)
                    if absFrame >= tapState.fadeStartFrame {
                        let t      = Float(absFrame - tapState.fadeStartFrame) / Float(fadeLen)
                        let factor = max(0.0, 1.0 - t)
                        for ch in 0..<nch { channelData[ch][i] *= factor }
                    }
                }
            }

            do {
                try audioFile.write(from: buf)
            } catch {
                tapState.done = true
                Task { @MainActor [weak self] in
                    self?.finishExport(onComplete: onComplete, error: error)
                }
                return
            }
            tapState.frames += Int64(buf.frameLength)
            onProgress(min(1.0, Double(tapState.frames) / Double(musicFrames)))
            if tapState.frames >= totalFrames {
                tapState.done = true
                Task { @MainActor [weak self] in
                    self?.finishExport(onComplete: onComplete, error: nil)
                }
            }
        }

        load(state)
        play()
    }

    /// Cancels an in-progress export (including during the pre-delay window before the tap opens).
    /// AppState is responsible for deleting the partial file on cancel.
    func cancelExport() {
        if let ts = currentExportTap, !ts.done {
            // Tap is installed — stop it.
            ts.done = true
            currentExportTap = nil
            let cb = currentExportOnComplete
            currentExportOnComplete = nil
            engine.mainMixerNode.removeTap(onBus: 0)
            stop()
            cb?(CancellationError())
        } else if let cb = currentExportOnComplete {
            // Cancel during pre-delay — tap not yet installed, no file written yet.
            currentExportOnComplete = nil
            cb(CancellationError())
        }
    }

    private func finishExport(onComplete: @Sendable (Error?) -> Void, error: Error?) {
        currentExportTap        = nil
        currentExportOnComplete = nil
        engine.mainMixerNode.removeTap(onBus: 0)
        stop()
        onComplete(error)
    }
}
