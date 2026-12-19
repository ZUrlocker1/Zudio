// VisualizerView.swift — Abstract generative visual for iPhone Player Mode.
// Copyright (c) 2026 Zack Urlocker
// Brian Eno Reflection / JMJ Eon aesthetic: per-note orbs drift and fade.
// Comet tails and sonar rings for long notes, calculated mathematically (no stored history).
// Each track's home position drifts slowly in its own direction using sinusoidal oscillation.

import SwiftUI

/// Re-evaluates `content` when the feed's `hasNotes` flips (the timeline's pause condition).
private struct VisualizerFeedObserver<Content: View>: View {
    @ObservedObject var feed: VisualizerFeed
    @ViewBuilder var content: () -> Content
    var body: some View { content() }
}

// Reusable per-frame storage — avoids heap allocations every 83ms.
private final class OrbFrameCache {
    var hx       = [Double](repeating: 0.5,  count: kTrackCount)
    var hy       = [Double](repeating: 0.5,  count: kTrackCount)
    // Eased filter closedness (0 open, 1 fully closed) and its direction (+1 opening, -1 closing)
    // for the sweep and tide colour drift. Eased per frame so the colours fade, not step.
    var sweepShade: Double = 0
    var sweepDir:   Double = 0
    // Where and when the running sweep began: the wash blooms from the tap point (canvas centre for
    // a generated sweep) and starts in the tap ring's green before settling to blue or amber.
    var sweepWasRunning = false
    var sweepStart: Date = .distantPast
    var sweepOrigin: CGPoint? = nil
    var unmuteAge = [Double](repeating: -1.0, count: kTrackCount) // -1 = no active flash
}


struct VisualizerView: View {
    @EnvironmentObject var playback: PlaybackEngine
    @EnvironmentObject var appState: AppState
    var style: MusicStyle

    // Tracks which tracks currently have effects stripped via right-click (macOS only).
    // Mirrors dryTracks in PhonePlayerView — right-click toggles dry, right-click again restores.
    @State private var macDryTracks: Set<Int> = []

    // Allocated once; hx/hy filled each frame in drawOrbs (class reference — no heap alloc per frame).
    @State private var orbCache = OrbFrameCache()

    // Keyed by trackIndex → timestamp of the most recent mute→unmute transition.
    // drawOrbs reads this to render a bright burst when the track comes back in.
    @State private var trackUnmuteFlash: [Int: Date] = [:]

    // Stamped on each new song; drives a 3 s brightness flash 4× → 0 (black).
    @State private var bgFadeStart: Date? = nil
    // Random gradient angle (radians) chosen per song — varies which direction the colour sweeps.
    @State private var bgGradientAngle: Double = .pi / 2

    // Tempo nudge overlay — shows briefly when swipe up/down changes BPM.
    @State private var tempoNudgeText: String = ""
    @State private var tempoNudgeOpacity: Double = 0
    @State private var tempoNudgeOffset: CGFloat = 0
    @State private var prevNudgeTempo: Int? = nil

    // Red flash when an ERROR is logged — jumps to full and fades out.
    @State private var errorFlashOpacity: Double = 0
    // Error toast in the bottom-left corner ("Error - see log.", or "Bluetooth error: Restart Zudio."), shown 6.5s like "Visuals off".
    @State private var errorToastVisible = false
    @State private var errorToastGeneration = 0

    var body: some View {
        // Re-render when the orb list empties or fills; the timeline reads the notes each frame.
        VisualizerFeedObserver(feed: playback.visualizerFeed) { visualizerBody }
            .overlay {
                Color.red.opacity(errorFlashOpacity).allowsHitTesting(false)
            }
            .onChangeCompat(of: appState.errorFlashToken) { (_: Int) in
                errorFlashOpacity = 0.55
                withAnimation(.easeOut(duration: 0.5)) { errorFlashOpacity = 0 }
                errorToastVisible = true
                errorToastGeneration += 1
                let generation = errorToastGeneration
                DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) {
                    guard generation == errorToastGeneration else { return }
                    withAnimation(.easeOut(duration: 0.6)) { errorToastVisible = false }
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text(appState.errorToastText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.red.opacity(0.90))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .opacity(errorToastVisible ? 1 : 0)
                    .allowsHitTesting(false)
            }
    }

    @ViewBuilder private var visualizerBody: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12,
                                paused: !playback.isPlaying && !playback.visualizerFeed.hasNotes)) { tl in
            Canvas { ctx, size in
                updateSweepShade(now: tl.date)
                drawBackground(ctx: &ctx, size: size, now: tl.date)
                drawOrbs(ctx: &ctx, size: size, now: tl.date)
            }
        }
        #if os(macOS)
        .overlay {
            MacVisualizerGestureView(
                feed: playback.visualizerFeed,
                onClickOrb:         { handleClickOrb($0) },
                onDoubleClickOrb:   { handleDoubleClickOrb($0) },
                onClickEmpty:       { handleClickEmpty() },
                onDoubleClickEmpty: { handleDoubleClickEmpty() },
                onRightClickOrb:    { handleRightClickOrb($0) },
                onRightClickEmpty:  { handleRightClickEmpty() },
                onTapPoint:         { appState.recordOrbTap(at: $0) },
                onSwipeRight:       { appState.triggerVisualizerFlash(trackIndex: kTrackRhythm)
                                      appState.triggerVisualizerFlash(trackIndex: kTrackPads)
                                      appState.regenTrackAndInstrument(kTrackRhythm)
                                      appState.regenTrackAndInstrument(kTrackPads) },
                onSwipeLeft:        { appState.triggerVisualizerFlash(trackIndex: kTrackLead1)
                                      appState.triggerVisualizerFlash(trackIndex: kTrackLead2)
                                      appState.regenTrackAndInstrument(kTrackLead1)
                                      appState.regenTrackAndInstrument(kTrackLead2) },
                onSwipeUp:          { let cur = appState.tempoOverride ?? appState.songState?.frame.tempo ?? 120
                                      appState.tempoOverride = max(20, min(200, cur + 5)) },
                onSwipeDown:        { let cur = appState.tempoOverride ?? appState.songState?.frame.tempo ?? 120
                                      appState.tempoOverride = max(20, min(200, cur - 5)) },
                onRegenBassDrums:   { appState.triggerVisualizerFlash(trackIndex: kTrackBass)
                                      appState.triggerVisualizerFlash(trackIndex: kTrackDrums)
                                      appState.regenTrackAndInstrument(kTrackBass)
                                      appState.regenTrackAndInstrument(kTrackDrums) }
            )
        }
        #endif
        .overlay(alignment: .bottomLeading) {
            Text("Sleep timer ended playback")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.green.opacity(0.80))
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .opacity(appState.sleepTimerEndedVisible ? 1 : 0)
                .allowsHitTesting(false)
        }
        // Detect mute → unmute transitions; stamp a flash date so drawOrbs can burst that track.
        .onChangeCompat(of: appState.muteState) { oldMute, newMute in
            let now = Date()
            for i in 0..<min(oldMute.count, newMute.count) {
                if oldMute[i] && !newMute[i] {
                    trackUnmuteFlash[i] = now
                }
            }
        }
        .onChangeCompat(of: appState.defaultsResetToken) { _ in
            bgFadeStart = Date()
            bgGradientAngle = Double.random(in: 0 ..< .pi * 2)
        }
        .onChangeCompat(of: appState.evolvePhaseToken) { _ in
            bgFadeStart = Date()
            bgGradientAngle = Double.random(in: 0 ..< .pi * 2)
        }
        .onChangeCompat(of: appState.tempoOverride) { newVal in
            guard let bpm = newVal else { return }
            let prev = prevNudgeTempo ?? appState.songState?.frame.tempo ?? bpm
            let goingUp = bpm >= prev
            tempoNudgeText = goingUp ? "↑" : "↓"
            prevNudgeTempo = bpm
            if tempoNudgeOpacity < 0.1 { tempoNudgeOffset = 0 }
            tempoNudgeOpacity = 0.88
            withAnimation(.easeOut(duration: 0.65)) {
                tempoNudgeOpacity = 0
                tempoNudgeOffset  = goingUp ? -40 : 40
            }
        }
        .overlay(alignment: .center) {
            Text(tempoNudgeText)
                .font(.system(size: 60, weight: .bold))
                .foregroundStyle(Color.white)
                .shadow(color: .black.opacity(0.6), radius: 4, x: 0, y: 2)
                .opacity(tempoNudgeOpacity)
                .offset(y: tempoNudgeOffset)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Mac gesture handlers (mirrors iPhone tap/double-tap-orb, tap-empty)
    #if os(macOS)
    private func handleClickOrb(_ trackIndex: Int) {
        // Single click → 2-bar mute + full track regen (new rule + events) on release
        appState.toggleMute(trackIndex)
        let twoBars = 2.0 * 4.0 * (60.0 / Double(appState.songState?.frame.tempo ?? 120))
        DispatchQueue.main.asyncAfter(deadline: .now() + twoBars) {
            if appState.muteState[trackIndex] {
                appState.toggleMute(trackIndex)
                appState.regenTrackAndInstrument(trackIndex)
            }
        }
    }

    private func handleDoubleClickOrb(_ trackIndex: Int) {
        // Double click → 2-bar auto-releasing solo
        let wasSoloed = appState.soloState[trackIndex]
        appState.toggleSolo(trackIndex)
        guard !wasSoloed else { return }
        let twoBars = 2.0 * 4.0 * (60.0 / Double(appState.songState?.frame.tempo ?? 120))
        DispatchQueue.main.asyncAfter(deadline: .now() + twoBars) {
            if appState.soloState[trackIndex] { appState.toggleSolo(trackIndex) }
        }
    }

    private func handleClickEmpty() {
        // Filter sweep — same as iPhone tap-empty
        appState.triggerFilterSweep()
    }

    private func handleDoubleClickEmpty() {
        appState.triggerVisualizerFlash(trackIndex: kTrackLead1)
        appState.triggerVisualizerFlash(trackIndex: kTrackRhythm)
        appState.regenerateTrack(kTrackLead1)
        appState.regenerateTrack(kTrackRhythm)
    }

    private func handleRightClickOrb(_ trackIndex: Int) {
        // Dry/wet toggle — same as iPhone long-press-orb
        if macDryTracks.contains(trackIndex) {
            appState.restoreDefaultEffects(forTrack: trackIndex)
            macDryTracks.remove(trackIndex)
        } else {
            appState.clearAllEffects(forTrack: trackIndex)
            macDryTracks.insert(trackIndex)
        }
    }

    private func handleRightClickEmpty() {
        // Regen random non-drum track — same as iPhone long-press-empty
        appState.regenRandomNonDrumTrack()
    }
    #endif

    // MARK: - Background

    private func drawBackground(ctx: inout GraphicsContext, size: CGSize, now: Date) {
        let mult: Double
        if let start = bgFadeStart {
            let t = min(now.timeIntervalSince(start) / 3.0, 1.0)
            mult = 2.5 * (1.0 - t)   // 2.5× → 0 (black) over 3 seconds
        } else {
            mult = 0.0
        }
        guard mult > 0.001 else {
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            drawSweepWash(ctx: &ctx, size: size, now: now)
            return
        }
        // Random gradient direction — angle chosen per song in onChange(defaultsResetToken).
        let cx = size.width / 2, cy = size.height / 2
        let startPoint = CGPoint(x: cx - cos(bgGradientAngle) * cx, y: cy - sin(bgGradientAngle) * cy)
        let endPoint   = CGPoint(x: cx + cos(bgGradientAngle) * cx, y: cy + sin(bgGradientAngle) * cy)
        ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(Gradient(colors: bgColors(mult: mult)),
                startPoint: startPoint, endPoint: endPoint)
        )
    }

    /// Eases the shared shade toward the engine's filter closedness (one read a frame, no timers).
    /// Direction follows the change: closing drifts cool and dark, opening drifts warm and bright.
    private func updateSweepShade(now: Date) {
        let running = playback.isGlobalSweepRunning
        if running && !orbCache.sweepWasRunning {
            orbCache.sweepStart = now
            // A sweep begun by a tap blooms from that tap; a generated one from the centre.
            orbCache.sweepOrigin = now.timeIntervalSince(appState.lastTapDate) < 0.6 ? appState.lastTapPoint : nil
        }
        orbCache.sweepWasRunning = running
        let target = playback.filterClosedness
        let delta = target - orbCache.sweepShade
        orbCache.sweepShade += delta * 0.18
        let want: Double = delta > 0.002 ? -1 : (delta < -0.002 ? 1 : orbCache.sweepDir)
        orbCache.sweepDir += (want - orbCache.sweepDir) * 0.15
        if orbCache.sweepShade < 0.002 && target == 0 { orbCache.sweepShade = 0; orbCache.sweepDir = 0 }
    }

    /// The wash behind the orbs while a sweep or tide runs. It blooms outward from the tap point
    /// (canvas centre for a generated sweep) in the tap ring's green, then settles to cool blue as
    /// the filter closes or purple as it opens. One radial gradient fill, only while showing.
    private func drawSweepWash(ctx: inout GraphicsContext, size: CGSize, now: Date) {
        let age = now.timeIntervalSince(orbCache.sweepStart)
        let green = age < 1.4 ? 1.0 - age / 1.4 : 0.0        // 1 at the tap, 0 after 1.4 s
        let c = max(orbCache.sweepShade, 0.55 * green)
        guard c > 0.004 else { return }
        let warm = max(0.0, orbCache.sweepDir), cool = max(0.0, -orbCache.sweepDir)
        let w = warm / max(0.001, warm + cool)
        let settledHue = 0.60 + 0.18 * w
        let g = green * green * (3.0 - 2.0 * green)           // smoothstep: green holds, then yields
        let tint = Color(hue: settledHue + (0.38 - settledHue) * g, saturation: 0.85,
                         brightness: 0.75 + 0.25 * w * (1.0 - g) + 0.20 * g)
        let origin = orbCache.sweepOrigin ?? CGPoint(x: size.width / 2, y: size.height / 2)
        let far = max(hypot(origin.x, origin.y), hypot(size.width - origin.x, origin.y),
                      hypot(origin.x, size.height - origin.y),
                      hypot(size.width - origin.x, size.height - origin.y))
        let bloom = min(1.0, age / 1.6)
        let eased = 1.0 - (1.0 - bloom) * (1.0 - bloom)       // ease-out
        let reach = max(8.0, far * eased)
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .radialGradient(
                    Gradient(stops: [
                        .init(color: tint.opacity(0.60 * c), location: 0),
                        .init(color: tint.opacity(0.35 * c), location: 0.6),
                        .init(color: tint.opacity((bloom >= 1.0 ? 0.22 : 0.22 * bloom) * c), location: 1)]),
                    center: origin, startRadius: 0, endRadius: reach))
    }

    /// Track colors with the sweep drift applied: hue slides toward blue and brightness dips as
    /// the filter closes. Seven colors a frame, only while a sweep or tide shows.
    private func driftedTrackColors() -> [Color] {
        let c = orbCache.sweepShade
        guard c > 0.004 else { return Self.kTrackColors }
        return Self.kTrackHSB.map { t in
            Color(hue: t.h + (0.62 - t.h) * 0.30 * c, saturation: t.s,
                  brightness: t.b * (1.0 - 0.28 * c))
        }
    }

    private func bgColors(mult: Double) -> [Color] {
        func c(_ h: Double, _ s: Double, _ b: Double) -> Color {
            Color(hue: h, saturation: s, brightness: min(b * mult, 1.0))
        }
        switch style {
        case .ambient:  return [c(0.54, 0.85, 0.11), c(0.54, 0.65, 0.03)]
        case .chill:    return [c(0.02, 0.85, 0.10), c(0.02, 0.70, 0.04)]
        case .kosmic:   return [c(0.75, 0.90, 0.08), c(0.78, 0.70, 0.02)]
        case .motorik:  return [c(0.60, 0.90, 0.14), c(0.60, 0.70, 0.05)]
        }
    }

    // MARK: - Track colors (static — one Color per track, not one per orb per frame)

    private static let kTrackHSB: [(h: Double, s: Double, b: Double)] = [
        (0.02, 0.85, 0.95), // Lead1: pure red
        (0.06, 0.85, 0.95), // Lead2: orange-red
        (0.60, 0.75, 0.90), // Pads: soft blue (slow float)
        (0.54, 0.80, 0.88), // Rhythm: cyan-blue (tight)
        (0.66, 0.70, 0.92), // Texture: indigo (wide lateral)
        (0.78, 0.70, 0.90), // Bass: purple
        (0.14, 0.85, 0.98), // Drums: yellow
    ]
    private static let kTrackColors: [Color] = kTrackHSB.map { Color(hue: $0.h, saturation: $0.s, brightness: $0.b) }

    // MARK: - Orbs

    private func drawOrbs(ctx: inout GraphicsContext, size: CGSize, now: Date) {
        let anySolo  = appState.isAnySolo
        let muteSnap = appState.muteState   // snapshot once — avoids per-orb observation overhead
        let soloSnap = appState.soloState
        let wallTime = now.timeIntervalSinceReferenceDate
        let trackColors = driftedTrackColors()

        // Fill reusable home-position cache once per frame — avoids redundant sin/cos for
        // comet-tail ghost passes (each long note calls orbPosition 3–4× per frame).
        for i in 0..<kTrackCount {
            let h = trackHome(trackIndex: i, wallTime: wallTime)
            orbCache.hx[i] = h.x; orbCache.hy[i] = h.y
            // Snapshot unmuteFlash ages — array index in the hot loop is cheaper than dict lookup.
            if let fd = trackUnmuteFlash[i] {
                let a = now.timeIntervalSince(fd)
                orbCache.unmuteAge[i] = a < 0.6 ? a : -1.0
            } else {
                orbCache.unmuteAge[i] = -1.0
            }
        }
        // Read after filling — CoW: shares the buffer without a copy (neither alias is mutated below).
        let hx = orbCache.hx, hy = orbCache.hy, unmuteAge = orbCache.unmuteAge

        // Limit Pads to 2 visible orbs at any time — skip oldest, keep newest 2.
        // Pre-count avoids birthDate grouping, which fails for arpeggiated chords
        // (each note fires on a different step and gets a different birthDate).
        var activePadsCount = 0
        for n in playback.activeVisualizerNotes where n.trackIndex == kTrackPads {
            if now.timeIntervalSince(n.birthDate) < n.orbLifetime { activePadsCount += 1 }
        }
        var padsToSkip = max(0, activePadsCount - 2)

        for orb in playback.activeVisualizerNotes {
            let age = now.timeIntervalSince(orb.birthDate)
            let lifetime = orb.orbLifetime
            guard age < lifetime else { continue }

            if orb.trackIndex == kTrackPads && padsToSkip > 0 { padsToSkip -= 1; continue }

            let isLong     = orb.durationSteps >= 8
            let isVeryLong = orb.durationSteps >= 32

            // Cosine fade: 1.0 at birth → 0 at lifetime end
            let t       = age / lifetime
            let opacity = 0.5 * (1.0 + cos(t * .pi))

            // Skip nearly-invisible orbs — at opacity < 4% the halo is ~0.9% visible,
            // indistinguishable from black. Saves all fill calls for the final ~8% of lifetime.
            guard opacity > 0.04 else { continue }

            // Direct mute ghosts at 6%; solo-out ghosts at 5%.
            let directlyMuted = muteSnap[orb.trackIndex]
            let soloedOut     = anySolo && !soloSnap[orb.trackIndex]
            let muteScale: Double = directlyMuted ? 0.10 : (soloedOut ? 0.10 : 1.0)

            // Compute radius and color once — reused for all ghost passes and the live orb.
            let radius = orbRadius(orb)
            let color  = trackColors[min(orb.trackIndex, trackColors.count - 1)]
            let ox = hx[orb.trackIndex], oy = hy[orb.trackIndex]

            // Comet tail: 1 ghost pass for all long notes regardless of length.
            if isLong && muteScale > 0.1 {
                let ghostCount = 1
                for g in 1...ghostCount {
                    let ghostAge = max(0, age - Double(g) * 0.08)
                    let pos = orbPos(orb: orb, age: ghostAge, size: size, hx: ox, hy: oy)
                    let ghostRadius = radius * (1.0 - Double(g) * 0.15)
                    let ghostOp = opacity * (0.3 / Double(g)) * muteScale
                    ctx.fill(Path(ellipseIn: orbRect(pos, ghostRadius)),
                             with: .color(color.opacity(ghostOp)))
                }
            }

            // Sonar ring — skip on muted/soloed-out orbs.
            if isVeryLong && muteScale > 0.1 {
                let ringProgress = age / lifetime
                let ringRadius   = radius * (1.0 + ringProgress * 3.0)
                let ringOp       = opacity * 0.4 * (1.0 - ringProgress) * muteScale
                let ringWidth: CGFloat = 1.5
                let pos   = orbPos(orb: orb, age: age, size: size, hx: ox, hy: oy)
                var ring  = Path(ellipseIn: orbRect(pos, ringRadius))
                ring.addEllipse(in: orbRect(pos, ringRadius - ringWidth))
                ctx.fill(ring, with: .color(color.opacity(ringOp)))
            }

            // Live orb: single radial gradient replaces separate halo + core fills (2 → 1).
            // Gradient: bright at centre → dim at coreR → transparent at haloR.
            let pos = orbPos(orb: orb, age: age, size: size, hx: ox, hy: oy)

            let fa = unmuteAge[orb.trackIndex]
            let flashBoost = fa >= 0 ? 0.5 * (1.0 + cos(fa / 0.6 * .pi)) : 0.0

            let haloR    = radius * (1.5 + flashBoost * 2.5)
            let coreR    = radius * (1.0 + flashBoost * 0.45)
            let coreOp   = opacity * (0.85 + flashBoost * 0.60) * muteScale
            let haloOp   = opacity * (0.22 + flashBoost * 0.55) * muteScale
            let coreStop = haloR > 0 ? coreR / haloR : 0.45
            ctx.fill(
                Path(ellipseIn: orbRect(pos, haloR)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: color.opacity(coreOp), location: 0.0),
                        .init(color: color.opacity(haloOp), location: coreStop),
                        .init(color: .clear,                location: 1.0)
                    ]),
                    center: pos, startRadius: 0, endRadius: haloR
                )
            )
        }

        // Flash rings — reuse the cached home positions computed above.
        for (trackIndex, flashDate) in appState.visualizerFlashEvents {
            let flashAge = now.timeIntervalSince(flashDate)
            guard flashAge < 0.5, trackIndex < kTrackCount else { continue }
            let fp     = flashAge / 0.5
            let center = CGPoint(x: size.width * hx[trackIndex], y: size.height * hy[trackIndex])
            let flashR  = 16.0 + fp * 56.0
            let flashOp = (1.0 - fp) * 0.85
            let rw: CGFloat = 2.5
            var ring = Path(ellipseIn: orbRect(center, flashR + rw))
            ring.addEllipse(in: orbRect(center, max(0, flashR - rw)))
            ctx.fill(ring, with: .color(Color.white.opacity(flashOp)))
        }

        // Tap-point flash rings — immediate green ring at the exact click/tap position.
        appState.orbTapFlashes.removeAll { now.timeIntervalSince($0.date) >= $0.duration }
        for flash in appState.orbTapFlashes {
            let flashAge = now.timeIntervalSince(flash.date)
            guard flashAge < flash.duration else { continue }
            let fp      = flashAge / flash.duration
            let flashR  = 10.0 + fp * (flash.maxRadius - 10.0)
            let flashOp = (1.0 - fp) * flash.maxOpacity
            let rw: CGFloat = 2.0
            var ring = Path(ellipseIn: orbRect(flash.pos, flashR + rw))
            ring.addEllipse(in: orbRect(flash.pos, max(0, flashR - rw)))
            ctx.fill(ring, with: .color(Color(hue: 0.38, saturation: 0.85, brightness: 0.95).opacity(flashOp)))
        }
    }

    /// Canvas-path variant of orbPosition that takes pre-cached home coordinates.
    /// Avoids redundant trackHome() sin/cos calls in the 12fps draw loop.
    /// The original orbPosition(orb:age:size:now:) is preserved for the Mac gesture
    /// Coordinator, which is only called on click — not on the hot draw path.
    private func orbPos(orb: VisualizerNote, age: Double, size: CGSize,
                        hx: Double, hy: Double) -> CGPoint {
        let pitchNorm   = clamp((Double(orb.note) - 36.0) / 60.0, 0.0, 1.0)
        let pitchOffset = (0.5 - pitchNorm) * (orb.trackIndex == kTrackDrums ? 0.24 : 0.40)
        let (driftX, driftY): (Double, Double)
        switch orb.trackIndex {
        case kTrackPads:
            driftX = sin(Double(orb.note % 7) * 0.9) * age * 5.0
            driftY = -age * 2.5
        case kTrackRhythm:
            driftX = sin(Double(orb.note % 5) * 1.1) * age * 2.5
            driftY = cos(Double(orb.velocity % 5) * 0.8) * age * 1.5
        case kTrackTexture:
            driftX = (Double(orb.note % 7) - 3.0) * age * 8.0
            driftY = sin(Double(orb.velocity % 3) * 1.2) * age * 3.0
        default:
            driftX = (Double(orb.note % 7) - 3.0) * 0.03 * age * 10.0
            driftY = (Double(orb.velocity % 5) - 2.0) * 0.02 * age * 8.0 - age * 3.0
        }
        let x = size.width  * clamp(hx + (driftX + orb.xSlot * orbRadius(orb)) / size.width,  0.02, 0.98)
        let y = size.height * clamp(hy + pitchOffset + driftY / size.height, 0.06, 0.94)
        return CGPoint(x: x, y: y)
    }

    // MARK: - Radius (half notes and whole notes 2x)

    func orbRadius(_ orb: VisualizerNote) -> Double {
        let base = 12.0 + Double(orb.velocity) / 127.0 * 16.0  // 12–28pt (floor up from 8)
        switch orb.durationSteps {
        case ...4:  return base           // spark     1.0×
        case ...8:  return base * 1.4    // medium    1.4×
        case ...16: return base * 1.8    // comet     1.8×
        default:    return base * 2.2    // sustained 2.2×
        }
    }

    // MARK: - Track home position (slow sinusoidal drift, unique per track)

    /// Each track's anchor drifts in its own direction on a ~25-60s timescale.
    /// Uses two independent sin/cos oscillations on X and Y so the path never repeats quickly.
    func trackHome(trackIndex: Int, wallTime wallTimeRaw: Double) -> (x: Double, y: Double) {
        let wallTime = wallTimeRaw * visualizerDriftSpeed(trackIndex)
        switch trackIndex {
        case kTrackLead1:   // ~32s X, ~43s Y — upper-mid area
            return (0.30 + sin(wallTime * 0.196 + 0.0) * 0.22,
                    0.30 + cos(wallTime * 0.146 + 1.2) * 0.18)
        case kTrackLead2:   // ~36s X, ~26s Y — overlaps Lead1 loosely
            return (0.70 + sin(wallTime * 0.173 + 2.1) * 0.20,
                    0.35 + cos(wallTime * 0.239 + 0.8) * 0.17)
        case kTrackPads:    // ~60s X, ~70s Y — large slow sweep across mid
            return (0.50 + sin(wallTime * 0.105 + 4.2) * 0.28,
                    0.48 + cos(wallTime * 0.089 + 3.5) * 0.24)
        case kTrackRhythm:  // ~25s X, ~33s Y — tighter faster motion
            return (0.80 + sin(wallTime * 0.251 + 1.7) * 0.18,
                    0.52 + cos(wallTime * 0.188 + 5.1) * 0.16)
        case kTrackTexture: // ~43s X, ~23s Y — wide lateral range
            return (0.20 + sin(wallTime * 0.148 + 3.3) * 0.28,
                    0.45 + cos(wallTime * 0.271 + 2.7) * 0.20)
        case kTrackBass:    // ~52s X, ~31s Y — stays lower on screen
            return (0.38 + sin(wallTime * 0.120 + 5.5) * 0.24,
                    0.70 + cos(wallTime * 0.201 + 4.0) * 0.12)
        case kTrackDrums:   // ~26s X, ~46s Y — lower-right region
            return (0.62 + sin(wallTime * 0.238 + 0.5) * 0.20,
                    0.68 + cos(wallTime * 0.136 + 6.2) * 0.14)
        default:
            return (0.50, 0.50)
        }
    }

    // MARK: - Position (home drift + pitch offset + age-based personality drift)

    func orbPosition(orb: VisualizerNote, age: Double, size: CGSize, now: Date) -> CGPoint {
        let wallTime = now.timeIntervalSinceReferenceDate
        let (homeX, homeY) = trackHome(trackIndex: orb.trackIndex, wallTime: wallTime)

        // Pitch adds ±15% vertical offset around home (high pitch = up)
        let pitchNorm   = clamp((Double(orb.note) - 36.0) / 60.0, 0.0, 1.0)
        let pitchOffset = (0.5 - pitchNorm) * (orb.trackIndex == kTrackDrums ? 0.24 : 0.40)

        // Per-track age drift personality
        let (driftX, driftY): (Double, Double)
        switch orb.trackIndex {
        case kTrackPads:    // slow large upward float
            driftX = sin(Double(orb.note % 7) * 0.9) * age * 5.0
            driftY = -age * 2.5
        case kTrackRhythm:  // tight oscillating fade
            driftX = sin(Double(orb.note % 5) * 1.1) * age * 2.5
            driftY = cos(Double(orb.velocity % 5) * 0.8) * age * 1.5
        case kTrackTexture: // wide lateral spread
            driftX = (Double(orb.note % 7) - 3.0) * age * 8.0
            driftY = sin(Double(orb.velocity % 3) * 1.2) * age * 3.0
        default:            // gentle jittered float
            driftX = (Double(orb.note % 7) - 3.0) * 0.03 * age * 10.0
            driftY = (Double(orb.velocity % 5) - 2.0) * 0.02 * age * 8.0 - age * 3.0
        }

        let x = size.width  * clamp(homeX + (driftX + orb.xSlot * orbRadius(orb)) / size.width,  0.02, 0.98)
        let y = size.height * clamp(homeY + pitchOffset + driftY / size.height, 0.06, 0.94)
        return CGPoint(x: x, y: y)
    }

    // MARK: - Helpers

    private func orbRect(_ center: CGPoint, _ radius: Double) -> CGRect {
        CGRect(x: center.x - radius, y: center.y - radius,
               width: radius * 2, height: radius * 2)
    }


    func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        max(lo, min(hi, v))
    }
}

// MARK: - Mac gesture overlay

#if os(macOS)
import AppKit

/// Transparent NSView overlay that handles clicks, right-clicks, and cursor changes
/// on the Mac visualizer canvas. Mirrors iOS CanvasGestureView hit-test logic.
private struct MacVisualizerGestureView: NSViewRepresentable {
    // Read at hit-test time so clicks see the live orbs; the host view does not re-render per flush.
    let feed: VisualizerFeed
    var onClickOrb:         (Int) -> Void
    var onDoubleClickOrb:   (Int) -> Void
    var onClickEmpty:       ()    -> Void
    var onDoubleClickEmpty: ()    -> Void
    var onRightClickOrb:    (Int) -> Void
    var onRightClickEmpty:  ()    -> Void
    var onTapPoint:         (CGPoint) -> Void
    var onSwipeRight:       ()    -> Void
    var onSwipeLeft:        ()    -> Void
    var onSwipeUp:          ()    -> Void
    var onSwipeDown:        ()    -> Void
    var onRegenBassDrums:   ()    -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeNSView(context: Context) -> MacGestureNSView {
        let v = MacGestureNSView()
        v.coordinator = context.coordinator
        let pinch = NSMagnificationGestureRecognizer(target: context.coordinator,
                                                     action: #selector(Coordinator.handlePinch(_:)))
        v.addGestureRecognizer(pinch)
        return v
    }
    func updateNSView(_ v: MacGestureNSView, context: Context) {
        context.coordinator.parent = self
    }

    // MARK: Coordinator — hit-testing + dispatch

    @MainActor final class Coordinator: NSObject {
        var parent: MacVisualizerGestureView
        init(parent: MacVisualizerGestureView) { self.parent = parent }

        func fireTapPoint(at pt: CGPoint) { parent.onTapPoint(pt) }
        func fireSwipeRight()     { parent.onSwipeRight() }
        func fireSwipeLeft()      { parent.onSwipeLeft() }
        func fireSwipeUp()        { parent.onSwipeUp() }
        func fireSwipeDown()      { parent.onSwipeDown() }
        func fireRegenBassDrums() { parent.onRegenBassDrums() }

        @objc func handlePinch(_ gr: NSMagnificationGestureRecognizer) {
            guard gr.state == .began else { return }
            parent.onRegenBassDrums()
        }

        func dispatchSingle(at pt: CGPoint, size: CGSize) {
            if let t = hitOrb(at: pt, size: size) { parent.onClickOrb(t) }
            else { parent.onClickEmpty() }
        }
        func dispatchDouble(at pt: CGPoint, size: CGSize) {
            if let t = hitOrb(at: pt, size: size) { parent.onDoubleClickOrb(t) }
            else { parent.onDoubleClickEmpty() }
        }
        func dispatchRightClick(at pt: CGPoint, size: CGSize) {
            if let t = hitOrb(at: pt, size: size) { parent.onRightClickOrb(t) }
            else { parent.onRightClickEmpty() }
        }

        /// Returns the trackIndex of the topmost orb under `point`, or nil if empty space.
        /// Internal so MacGestureNSView can call it for cursor updates.
        func hitOrb(at point: CGPoint, size: CGSize) -> Int? {
            let now = Date()
            for orb in parent.feed.notes.reversed() {
                let age = now.timeIntervalSince(orb.birthDate)
                guard age < orb.orbLifetime else { continue }
                let pos    = orbPosition(orb: orb, age: age, size: size, now: now)
                let radius = orbRadius(orb) * 1.5   // generous hit target
                let dx = point.x - pos.x
                let dy = point.y - pos.y
                if dx*dx + dy*dy <= radius*radius { return orb.trackIndex }
            }
            return nil
        }

        // -- Position helpers kept in sync with VisualizerView --

        private func orbRadius(_ orb: VisualizerNote) -> Double {
            let base = 12.0 + Double(orb.velocity) / 127.0 * 16.0
            switch orb.durationSteps {
            case ...4:  return base
            case ...8:  return base * 1.4
            case ...16: return base * 1.8
            default:    return base * 2.2
            }
        }
        private func trackHome(_ idx: Int, wallTime wallTimeRaw: Double) -> (Double, Double) {
            let wallTime = wallTimeRaw * visualizerDriftSpeed(idx)
            switch idx {
            case kTrackLead1:   return (0.30 + sin(wallTime*0.196+0.0)*0.22, 0.30 + cos(wallTime*0.146+1.2)*0.18)
            case kTrackLead2:   return (0.70 + sin(wallTime*0.173+2.1)*0.20, 0.35 + cos(wallTime*0.239+0.8)*0.17)
            case kTrackPads:    return (0.50 + sin(wallTime*0.105+4.2)*0.28, 0.48 + cos(wallTime*0.089+3.5)*0.24)
            case kTrackRhythm:  return (0.80 + sin(wallTime*0.251+1.7)*0.18, 0.52 + cos(wallTime*0.188+5.1)*0.16)
            case kTrackTexture: return (0.20 + sin(wallTime*0.148+3.3)*0.28, 0.45 + cos(wallTime*0.271+2.7)*0.20)
            case kTrackBass:    return (0.38 + sin(wallTime*0.120+5.5)*0.24, 0.70 + cos(wallTime*0.201+4.0)*0.12)
            case kTrackDrums:   return (0.62 + sin(wallTime*0.238+0.5)*0.20, 0.68 + cos(wallTime*0.136+6.2)*0.14)
            default:            return (0.50, 0.50)
            }
        }
        private func orbPosition(orb: VisualizerNote, age: Double, size: CGSize, now: Date) -> CGPoint {
            let wt = now.timeIntervalSinceReferenceDate
            let (homeX, homeY) = trackHome(orb.trackIndex, wallTime: wt)
            let pitchNorm   = max(0, min((Double(orb.note) - 36.0) / 60.0, 1.0))
            let pitchOffset = (0.5 - pitchNorm) * (orb.trackIndex == kTrackDrums ? 0.24 : 0.40)
            let (driftX, driftY): (Double, Double)
            switch orb.trackIndex {
            case kTrackPads:    driftX = sin(Double(orb.note % 7) * 0.9) * age * 5.0
                                driftY = -age * 2.5
            case kTrackRhythm:  driftX = sin(Double(orb.note % 5) * 1.1) * age * 2.5
                                driftY = cos(Double(orb.velocity % 5) * 0.8) * age * 1.5
            case kTrackTexture: driftX = (Double(orb.note % 7) - 3.0) * age * 8.0
                                driftY = sin(Double(orb.velocity % 3) * 1.2) * age * 3.0
            default:            driftX = (Double(orb.note % 7) - 3.0) * 0.03 * age * 10.0
                                driftY = (Double(orb.velocity % 5) - 2.0) * 0.02 * age * 8.0 - age * 3.0
            }
            let x = size.width  * max(0.02, min(homeX + (driftX + orb.xSlot * orbRadius(orb)) / size.width,  0.98))
            let y = size.height * max(0.06, min(homeY + pitchOffset + driftY / size.height, 0.94))
            return CGPoint(x: x, y: y)
        }
    }
}

/// Transparent NSView backing MacVisualizerGestureView.
/// isFlipped = true makes y=0 at the top, matching SwiftUI Canvas coordinates.
private final class MacGestureNSView: NSView {
    weak var coordinator: MacVisualizerGestureView.Coordinator?
    private var pendingClick: DispatchWorkItem?
    // Cache last hit-tested position — skip the orb scan if cursor hasn't moved > 1pt.
    private var lastHitTestPoint: CGPoint = .init(x: -999, y: -999)
    private var lastHitTestResult: Bool = false
    private var lastSwipeDate: Date = .distantPast

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    // MARK: Tracking area — enables mouseMoved events for cursor changes

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        let pt   = convert(event.locationInWindow, from: nil)
        let dx   = pt.x - lastHitTestPoint.x
        let dy   = pt.y - lastHitTestPoint.y
        guard dx*dx + dy*dy > 1.0 else { return }   // skip scan if moved < 1pt
        lastHitTestPoint = pt
        let size = CGSize(width: bounds.width, height: bounds.height)
        let onOrb = coordinator?.hitOrb(at: pt, size: size) != nil
        guard onOrb != lastHitTestResult else { return }  // skip cursor set if unchanged
        lastHitTestResult = onOrb
        if onOrb { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
    }

    override func mouseExited(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    // MARK: Left click — single (delayed) vs double; cmd+click routes to right-click handler

    override func mouseDown(with event: NSEvent) {
        let pt   = convert(event.locationInWindow, from: nil)
        let size = CGSize(width: bounds.width, height: bounds.height)
        // Immediate visual feedback at the tap point (fires for every left click).
        coordinator?.fireTapPoint(at: pt)
        // Cmd+click acts identically to right-click (dry/wet on orb, regen on empty).
        if event.modifierFlags.contains(.command) {
            pendingClick?.cancel()
            pendingClick = nil
            coordinator?.dispatchRightClick(at: pt, size: size)
            return
        }
        // Option+click on empty canvas → regen Bass & Drums.
        if event.modifierFlags.contains(.option) {
            pendingClick?.cancel()
            pendingClick = nil
            if coordinator?.hitOrb(at: pt, size: size) == nil {
                coordinator?.fireRegenBassDrums()
            }
            return
        }
        if event.clickCount == 2 {
            pendingClick?.cancel()
            pendingClick = nil
            coordinator?.dispatchDouble(at: pt, size: size)
        } else {
            pendingClick?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.coordinator?.dispatchSingle(
                    at: pt,
                    size: CGSize(width: self.bounds.width, height: self.bounds.height)
                )
            }
            pendingClick = work
            DispatchQueue.main.asyncAfter(
                deadline: .now() + NSEvent.doubleClickInterval,
                execute: work
            )
        }
    }

    // MARK: Scroll — horizontal swipe → regen gestures; vertical swipe → tempo ±5 BPM

    override func scrollWheel(with event: NSEvent) {
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        guard abs(dx) > 10 || abs(dy) > 10 else { return }
        guard Date().timeIntervalSince(lastSwipeDate) > 0.5 else { return }
        lastSwipeDate = Date()
        // Prefer the dominant axis so diagonal swipes pick one action only.
        if abs(dy) > abs(dx) {
            // NSEvent scrollingDeltaY > 0 means content moves DOWN (finger moves down).
            if dy > 0 { coordinator?.fireSwipeDown() }
            else      { coordinator?.fireSwipeUp() }
        } else {
            if dx > 0 { coordinator?.fireSwipeRight() }
            else      { coordinator?.fireSwipeLeft() }
        }
    }

    // MARK: Right click — dry/wet toggle on orb, regen on empty

    override func rightMouseDown(with event: NSEvent) {
        let pt   = convert(event.locationInWindow, from: nil)
        let size = CGSize(width: bounds.width, height: bounds.height)
        coordinator?.dispatchRightClick(at: pt, size: size)
    }
}
#endif


/// Per-track multiplier on the home-drift clock. A constant factor keeps the motion smooth.
/// Lead 1 +25%, Lead 2 +50%, Texture +100%, Bass -25%; the rest stay at 1.0.
func visualizerDriftSpeed(_ trackIndex: Int) -> Double {
    switch trackIndex {
    case kTrackLead1:   return 1.25
    case kTrackLead2:   return 1.5
    case kTrackTexture: return 2.0
    case kTrackBass:    return 0.75
    default:            return 1.0
    }
}
