// ContentView.swift — root layout: top bar + song info+zoom strip + track rows + h-scroll + status box
// Copyright (c) 2026 Zack Urlocker

import SwiftUI

#if os(iOS)
/// iPad layout for every iPad, and for the unfolded iPhone Duo (regular in both size classes).
/// No other iPhone is ever regular in both, so every existing iPhone keeps PhonePlayerView.
func usesPadLayout(idiom: UIUserInterfaceIdiom,
                   h: UserInterfaceSizeClass?, v: UserInterfaceSizeClass?) -> Bool {
    idiom == .pad || (h == .regular && v == .regular)
}
#endif

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Environment(\.verticalSizeClass)   private var vSizeClass
    #endif

    private let trackLabels = ["Lead 1", "Lead 2", "Pads", "Rhythm", "Texture", "Bass", "Drums"]

    // Pinch-to-zoom state — anchor captured on first tick of each gesture
    @State private var pinchAnchorBars: Int = 16
    @State private var isPinching: Bool = false

    // Window width — measured by the root GeometryReader so it updates on every
    // resize (macOS) or orientation change (iOS). GeometryReader as the root view is
    // proposed new dimensions by the window system; .background/.overlay GeometryReaders
    // do not reliably re-evaluate on resize/rotation in SwiftUI.
    #if os(iOS)
    // Neutral initial values: UIScreen.main is ambiguous on a two-display device (iPhone Duo).
    @State private var contentWidth:  CGFloat = 1024
    @State private var contentHeight: CGFloat = 768
    #else
    @State private var contentWidth:  CGFloat = 1200  // actual value set by GeometryReader on first render
    @State private var contentHeight: CGFloat = 775   // actual value set by GeometryReader on first render
    @State private var fontSizeMonitor: Any? = nil    // NSEvent local monitor for +/= and - hotkeys
    #endif

    #if os(iOS)
    // iPad tab navigation — Visuals (default) · Log · Tracks · Songs
    private enum IPadTab: String { case visuals, log, tracks, songs }
    // Use @State so we can control what gets persisted: only visuals/tracks survive restart.
    // Log and Songs tabs reset to visuals on next launch (they're transient session views).
    @State private var iPadTab: IPadTab = {
        let stored = UserDefaults.standard.string(forKey: "iPadTabPersist") ?? ""
        return (stored == "tracks") ? .tracks : .visuals
    }()
    @State private var iPadVisualizerPaused: Bool = false
    @State private var iPadShowVisualsOffLabel = false

    // iPad canvas gesture state
    @State private var iPadDryTracks: Set<Int> = []

    // iPad haptic triggers
    @State private var iPadHapticImpactMedium = false
    @State private var iPadHapticImpactLight  = false
    @State private var iPadHapticImpactHeavy  = false
    @State private var iPadHapticImpactSoft   = false
    @State private var iPadHapticImpactRigid  = false
    @State private var iPadHapticSelection    = false
    @State private var iPadHapticSuccess      = false
    @State private var iPadHapticWarning      = false

    // iPad mini landscape: contentWidth ~1133pt (portrait mini is ~744pt).
    // iPad Air/Pro 13" portrait is ~1024pt — must not be caught by this range.
    // In this orientation there isn't enough vertical room to show all 7 track rows
    // (441pt) plus the generation log, so the log is hidden on the Tracks tab.
    private var isIPadMiniLandscape: Bool {
        contentWidth >= 1050 && contentWidth < 1150
    }

    // Short window, by size and not by model: under 660pt tall there is no room for the generation log
    // plus 7 full-height track rows, so the log is hidden and buttons, tab strip and rows are compacted.
    // The layout height is safe-area adjusted: unfolded iPhone Duo landscape is 635pt, while iPad mini
    // landscape is about 700pt (744pt screen minus insets) and stays untouched, as does every larger
    // iPad. A future small iPad, Split View or Stage Manager window that short gets the same treatment.
    private var isShortWindow: Bool { contentHeight < 660 }
    #endif

    // Brief flash feedback for the Generation Log +/- font-size buttons
    @State private var logMinusFlash: Bool = false
    @State private var logPlusFlash:  Bool = false

    // Mac log resize: dragging the Generation Log bar up grows the log over the track rows.
    // logExtraHeight is how many points of the 7 track rows the log covers (0 = default layout).
    @AppStorage("macLogExtraHeight") private var logExtraHeight: Double = 0
    @State private var logDragStartExtra: Double? = nil      // non-nil while a drag is under way
    @State private var logHoverLeft  = false                 // pointer over the label-side handle
    @State private var logHoverRight = false                 // pointer over the grip
    @State private var logCursorPushed = false
    private let trackRowsNatural: Double = 7 * 63            // 7 TrackRowViews at rowHeight 63

    #if os(macOS)
    /// Drag on the Generation Log bar: up grows the log over the track rows, down shrinks it.
    /// Global coordinates, because the bar itself moves with the drag.
    private var logResizeDrag: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if logDragStartExtra == nil {
                    // A short window already squeezes the rows: start from what is visible,
                    // so the first pixel of drag moves the bar.
                    logDragStartExtra = max(logExtraHeight, trackRowsNatural - Double(trackRowsHeight))
                    updateLogResizeCursor()
                }
                let raw = (logDragStartExtra ?? 0) - Double(value.translation.height)
                let clamped = max(0, min(trackRowsNatural, raw))
                logExtraHeight = clamped < 4 ? 0 : clamped
                NSCursor.resizeUpDown.set()   // the log's I-beam cursor rect would otherwise win mid-drag
            }
            .onEnded { _ in
                logDragStartExtra = nil
                updateLogResizeCursor()
            }
    }

    private func resetLogHeight() {
        withAnimation(.easeOut(duration: 0.2)) { logExtraHeight = 0 }
    }

    /// Up-down resize cursor while hovering the handle or dragging (the pointer can leave
    /// the handle mid-drag). Push and pop are kept paired so the cursor stack never leaks.
    private func updateLogResizeCursor() {
        let want = logHoverLeft || logHoverRight || logDragStartExtra != nil
        guard want != logCursorPushed else { return }
        if want { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
        logCursorPushed = want
    }
    #endif

    // Cross-platform accessors for macOS-only AppState properties.
    // mainContent is compiled on all platforms even though it's only called on macOS,
    // so bare references to #if os(macOS) AppState properties would fail on iOS.
    private var macShowVisualizer: Bool {
        #if os(macOS)
        return appState.macShowVisualizer
        #else
        return false
        #endif
    }
    private var macIsCompact: Bool {
        #if os(macOS)
        return appState.isWindowCompact
        #else
        return false
        #endif
    }
    private var macShowSongList: Bool {
        #if os(macOS)
        return appState.macShowSongList
        #else
        return false
        #endif
    }

    // Height of the track-rows VStack — measured via background GeometryReader.
    // Used to suppress the "Press Generate" placeholder when the grid is too short.
    @State private var trackRowsHeight: CGFloat = 0

    // Layout constants matching TrackRowView internals
    // TrackRowView: .padding(.horizontal, 8) wraps HStack(spacing:0)
    //   left panel: .frame(width:232).padding(.horizontal,6)  → 8+6+232+6 = 252 from left edge
    //   right panel: .frame(width:136).padding(.horizontal,6) → 8+6+136+6 = 156 from right edge
    private let midiLaneLeading: CGFloat = 8 + 6 + 232 + 6   // 252
    private let midiLaneTrailing: CGFloat = 8 + 6 + 136 + 6  // 156

    // MARK: - Body

    var body: some View {
        #if os(iOS)
        if !usesPadLayout(idiom: UIDevice.current.userInterfaceIdiom, h: hSizeClass, v: vSizeClass) {
            PhonePlayerView()
                .environmentObject(appState)
                .environmentObject(appState.playback)
        } else {
            // iPad — tab-based layout (Visuals · Log · Tracks · Songs)
            GeometryReader { geo in
                iPadContent
                    .onAppear      { contentWidth = geo.size.width; contentHeight = geo.size.height }
                    .onChange(of: geo.size) { size in contentWidth = size.width; contentHeight = size.height }
            }
            .modifier(ZudioHapticsModifier(
                impactMedium: iPadHapticImpactMedium,
                impactLight:  iPadHapticImpactLight,
                impactHeavy:  iPadHapticImpactHeavy,
                impactSoft:   iPadHapticImpactSoft,
                impactRigid:  iPadHapticImpactRigid,
                selection:    iPadHapticSelection,
                success:      iPadHapticSuccess,
                warning:      iPadHapticWarning
            ))
        }
        #else
        // macOS — existing layout unchanged
        GeometryReader { geo in
            mainContent
                .onAppear      { contentWidth = geo.size.width; contentHeight = geo.size.height }
                .onChange(of: geo.size) { size in
                    contentWidth = size.width
                    contentHeight = size.height
                    #if os(macOS)
                    if !appState.suppressWindowResizeSync {
                        appState.syncCompactStateFromWindow()
                    }
                    #endif
                }
        }
        .frame(minWidth: 650, minHeight: kCompactContentHeight, alignment: .top)
        #endif
    }

    // MARK: - Main layout (shared between iOS GeometryReader wrapper and macOS direct use)

    @ViewBuilder private var mainContent: some View {
        VStack(spacing: 0) {
            TopBarView(contentWidth: contentWidth)
                .fixedSize(horizontal: false, vertical: true)   // top bar never shrinks
                .layoutPriority(3)
                .zIndex(1)   // wins every hit-test over track rows + scrollbar when window is short

            // Sub-container for everything below TopBarView — receives the macOS song list overlay.
            VStack(spacing: 0) {

            // Song info + zoom slider — single combined row
            HStack(spacing: 10) {
                if let song = appState.songState {
                    Text(song.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    // Style chip always shows; a long title truncates before the chips do.
                    infoChip(song.displayStyleName)
                        .layoutPriority(1)
                        .fixedSize()
                    if contentWidth >= 950 { infoChip("Key",    "\(song.frame.key) \(song.frame.mode.rawValue)") }
                    if contentWidth >= 1100 { infoChip("BPM",    "\(song.frame.tempo)") }
                    infoChip("Length", songLength(song))
                    infoChip("Bar", String(format: "%03d", appState.playback.currentBar + 1))
                } else if !appState.isGenerating {
                    Text("No song — press Generate or Play")
                        .foregroundStyle(Color.white.opacity(0.45))
                        .font(.system(size: 12))
                }

                Spacer()

                // Zoom slider — right side of the same row; hidden in compact/minimum window
                if !macIsCompact && !macShowVisualizer && contentHeight >= 250 {
                    HStack(spacing: 5) {
                        Text("Bars:")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize()
                        Slider(
                            value: Binding(
                                get: { Double(appState.visibleBars) },
                                set: { newVal in
                                    let total = appState.songState?.frame.totalBars ?? 64
                                    appState.visibleBars = max(4, min(total, (Int(newVal) / 4) * 4))
                                }
                            ),
                            in: 4...64, step: 4
                        )
                        .frame(width: 140)
                        Text("\(appState.visibleBars)b")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color(white: 0.17))

            // Track rows (or Visualizer) + scrollbar in a single sub-VStack so the scrollbar
            // always claims its 22pt before track rows compress — at any window height.
            VStack(spacing: 0) {
            if !macIsCompact {
            if macShowVisualizer {
                VisualizerView(style: appState.selectedStyle)
                    .environmentObject(appState.playback)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { trackIndex in
                        TrackRowView(
                            trackIndex: trackIndex,
                            label: trackLabels[trackIndex],
                            events: appState.songState?.events(forTrack: trackIndex) ?? [],
                            totalBars: appState.songState?.frame.totalBars ?? 32,
                            isMuted: appState.muteState[trackIndex],
                            isSolo:  appState.soloState[trackIndex],
                            isEffectivelyMuted: appState.isEffectivelyMuted(trackIndex),
                            visibleBars: appState.visibleBars,
                            barOffset: appState.visibleBarOffset,
                            onSeek: { step in appState.seekTo(step: step) },
                            contentWidth: contentWidth
                        )
                    }
                }
                .overlayPreferenceValue(LaneBoundsKey.self) { lanes in trackPlayhead(lanes) }
                // frame(minHeight:0) + clipped() lets the VStack compress when the window is
                // made short: its row children have fixed .frame(height:63) so SwiftUI would
                // otherwise treat it as incompressible.
                // maxHeight: a dragged-up log caps the rows, top-aligned so the bottom rows
                // (Drums, then Bass...) are the ones covered; the log takes the freed space.
                // contentShape(Rectangle()) bounds the gesture-capture area to the visible
                // clipped region so MIDILaneView's DragGesture can't reach outside it.
                .frame(minHeight: 0,
                       maxHeight: logExtraHeight > 0 ? CGFloat(max(0, trackRowsNatural - logExtraHeight)) : nil,
                       alignment: logExtraHeight > 0 ? .top : .center)
                .clipped()
                .contentShape(Rectangle())
                .background(
                    GeometryReader { geo in
                        Color(white: 0.18)   // single slab behind all rows — eliminates inter-row seams
                            .onAppear      { trackRowsHeight = geo.size.height }
                            .onChange(of: geo.size.height) { h in trackRowsHeight = h }
                    }
                )
                .padding(.top, 2)
                .modifier(TrackWindowScroller(laneWidth: max(0, contentWidth - midiLaneLeading - midiLaneTrailing)))
                .gesture(
                    MagnificationGesture()
                        .onChanged { scale in
                            if !isPinching {
                                pinchAnchorBars = appState.visibleBars
                                isPinching = true
                            }
                            let total = appState.songState?.frame.totalBars ?? 64
                            let divided = scale > 0 ? Double(pinchAnchorBars) / scale : Double(total)
                            let raw = divided.isFinite ? Int(divided.rounded()) : total
                            let clamped = max(4, min(total, raw))
                            appState.visibleBars = clamped
                            // Keep offset in bounds as window shrinks or grows
                            appState.visibleBarOffset = max(0, min(appState.visibleBarOffset, total - clamped))
                        }
                        .onEnded { _ in
                            isPinching = false
                            // Snap to nearest multiple of 4 to match the zoom slider behaviour
                            let total = appState.songState?.frame.totalBars ?? 64
                            let snapped = max(4, min(total, ((appState.visibleBars + 2) / 4) * 4))
                            appState.visibleBars = snapped
                            appState.visibleBarOffset = max(0, min(appState.visibleBarOffset, total - snapped))
                        }
                )
                .overlay {
                    if appState.isGenerating {
                        ProgressView("Generating…")
                            .progressViewStyle(.circular)
                            .padding(16)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .overlayPreferenceValue(LaneBoundsKey.self) { lanes in emptySongHint(lanes, twoLines: false) }
                // Clip overlay to track-row frame so "Press Generate" text doesn't escape
                // into the top bar when track rows compress to 0px in compact window mode.
                .clipped()
            }
            } // end !macIsCompact guard — removes VisualizerView/TrackRows from hierarchy in compact mode

            // Horizontal scrollbar — always visible.
            // In tracks mode (normal): aligned with MIDI lanes, Generation Log label + ±buttons on left.
            // In visualizer or compact mode: full-width scrollbar only (no label/buttons).
            let totalBars  = appState.songState?.frame.totalBars ?? 32
            let maxOffset  = max(0, totalBars - appState.visibleBars)
            let isTracksMode = !macShowVisualizer && !macIsCompact
            // Tracks mode: scrollbar scrolls the visible window.
            // Visualizer / compact: scrollbar drags the playhead (seek).
            let macScrollBinding = isTracksMode
                ? Binding<Int>(
                    get: { appState.visibleBarOffset },
                    set: { appState.visibleBarOffset = max(0, min($0, maxOffset)) }
                  )
                : Binding<Int>(
                    get: { appState.playback.currentBar },
                    set: { newBar in appState.seekTo(step: max(0, min(newBar, totalBars - 1)) * 16) }
                  )
            HStack(spacing: 0) {
                if isTracksMode {
                    // Generation Log label + font-size buttons — MIDI lane left column
                    HStack(spacing: 4) {
                        Text("Generation Log")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            #if os(macOS)
                            .onHover { logHoverLeft = $0; updateLogResizeCursor() }
                            #endif
                        HStack(spacing: 4) {
                            Button {
                                appState.statusLogFontOffset = max(-4, appState.statusLogFontOffset - 1)
                                logMinusFlash = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { logMinusFlash = false }
                            } label: {
                                Image(systemName: "minus")
                                    .frame(width: 11, height: 11)
                                    .padding(.horizontal, 3)
                                    .padding(.vertical, 1)
                                    .background(logMinusFlash ? Color.white.opacity(0.55) : Color(white: 0.26),
                                                in: RoundedRectangle(cornerRadius: 3))
                                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color(white: 0.48), lineWidth: 0.5))
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .font(.system(size: 10, weight: .medium))
                            .help("Decrease log font size")
                            .disabled(appState.statusLogFontOffset <= -4)
                            Button {
                                appState.statusLogFontOffset = min(8, appState.statusLogFontOffset + 1)
                                logPlusFlash = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { logPlusFlash = false }
                            } label: {
                                Image(systemName: "plus")
                                    .frame(width: 11, height: 11)
                                    .padding(.horizontal, 3)
                                    .padding(.vertical, 1)
                                    .background(logPlusFlash ? Color.white.opacity(0.55) : Color(white: 0.26),
                                                in: RoundedRectangle(cornerRadius: 3))
                                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color(white: 0.48), lineWidth: 0.5))
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .font(.system(size: 10, weight: .medium))
                            .help("Increase log font size")
                            .disabled(appState.statusLogFontOffset >= 8)
                        }
                        .padding(.leading, 4)
                        // Empty space after the buttons: part of the resize handle.
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            #if os(macOS)
                            .onHover { logHoverLeft = $0; updateLogResizeCursor() }
                            #endif
                    }
                    .frame(width: midiLaneLeading - 8, alignment: .leading)
                    .contentShape(Rectangle())
                    #if os(macOS)
                    .gesture(logResizeDrag)
                    .onTapGesture(count: 2) { resetLogHeight() }
                    #endif
                }
                HStack(spacing: 6) {
                    Text("Bar 1")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .leading)
                    HorizontalScrollBar(
                        value: macScrollBinding,
                        total: totalBars,
                        visible: isTracksMode ? appState.visibleBars : 1
                    )
                    Text("Bar \(totalBars)")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }
                if isTracksMode {
                    // Grip: shows the bar can be dragged to resize the log (Mac only).
                    ZStack {
                        #if os(macOS)
                        VStack(spacing: 2) {
                            Capsule().frame(width: 18, height: 1.5)
                            Capsule().frame(width: 18, height: 1.5)
                        }
                        .foregroundStyle(Color.white.opacity(logHoverRight || logDragStartExtra != nil ? 0.65 : 0.30))
                        #endif
                    }
                    .frame(width: midiLaneTrailing + 5)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    #if os(macOS)
                    .onHover { logHoverRight = $0; updateLogResizeCursor() }
                    .gesture(logResizeDrag)
                    .onTapGesture(count: 2) { resetLogHeight() }
                    .help("Drag to resize the log, double-click to reset")
                    #endif
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .fixedSize(horizontal: false, vertical: true)   // scrollbar always gets 22pt within the group
            .background(Color(white: 0.13))
            }   // end track-rows + scrollbar sub-VStack
            .layoutPriority(1)   // whole group shrinks before status box

            // StatusBoxView — shown in tracks mode; hidden when visualizer fills the space
            if !macShowVisualizer {
                StatusBoxView(contentWidth: contentWidth)
                    .layoutPriority(0)   // status box shrinks first when window narrows
            }

            }   // end sub-container VStack
            #if os(macOS)
            .overlay(alignment: .topTrailing) {
                if appState.macShowSongList {
                    macSongListPanel
                        .frame(width: midiLaneTrailing + 10)
                        .padding(.top, 30)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            #endif

        }
        #if os(iOS)
        .frame(minHeight: 500)
        #else
        // alignment: .top ensures that when window is at minimum height and TopBarView's
        // fixedSize children cause the VStack to overflow, the overflow goes BELOW the
        // visible frame (not above), keeping the top bar and logo always visible.
        .frame(minWidth: 650, minHeight: kCompactContentHeight, alignment: .top)
        #endif
        .background(Color(white: 0.20))
        .preferredColorScheme(.dark)
        #if os(macOS)
        // Log font-size hotkeys via NSEvent local monitor.
        // SwiftUI .keyboardShortcut is unreliable for = / - because macOS system shortcuts
        // (zoom in/out) intercept them before SwiftUI sees them.
        // The monitor fires first; it passes keys through when a text field is focused.
        //   = key (with any combo of Cmd/Shift, covering =, +, Cmd-=, Cmd-+) → increase
        //   - key (plain or Cmd-) → decrease
        .onAppear {
            // Sync compact-mode arrow icon with actual window size.
            // macOS persists the frame via NSUserDefaults even with isRestorable = false,
            // so the window may launch smaller than the default. Delay lets it settle first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { appState.syncCompactStateFromWindow() }

            // onAppear can fire more than once for the same view. Installing a second monitor
            // leaks the first — which keeps firing — so every key is handled twice. For a toggle
            // that means apply-then-undo and nothing visibly happening.
            guard fontSizeMonitor == nil else { return }
            fontSizeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak appState] event in
                guard let appState else { return event }
                // A modal window (NSSavePanel, NSOpenPanel) is running — give it full keyboard control.
                guard NSApp.modalWindow == nil else { return event }
                let key  = event.charactersIgnoringModifiers ?? ""
                let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
                // Don't steal keys from focused text fields (e.g. BPM input)
                if let fr = NSApp.keyWindow?.firstResponder,
                   (fr is NSTextField || fr is NSTextView) { return event }
                // = key covers =, +, Cmd-=, Cmd-+ (shift changes = to + but same physical key)
                if key == "=" && !mods.contains(.option) && !mods.contains(.control) {
                    appState.statusLogFontOffset = min(8, appState.statusLogFontOffset + 1)
                    return nil   // consume
                }
                // - key covers -, Cmd-- (shift on - gives _, which is a different key code)
                if key == "-" && !mods.contains(.option) && !mods.contains(.control) && !mods.contains(.shift) {
                    appState.statusLogFontOffset = max(-4, appState.statusLogFontOffset - 1)
                    return nil   // consume
                }
                return event
            }
        }
        .onDisappear {
            if let monitor = fontSizeMonitor { NSEvent.removeMonitor(monitor) }
        }
        #endif
        .sheet(isPresented: $appState.showExportConfirmation) {
            ExportConfirmationView()
                .environmentObject(appState)
        }
        .overlay {
            if appState.isExportingAudio {
                // frame(maxWidth/maxHeight: .infinity) ensures the ZStack fills the full
                // overlay bounds so the dialog is centered on the complete screen.
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 18) {
                        Text(appState.exportingSeparateTracks ? "Exporting Audio Stems…" : "Exporting Audio…")
                            .font(.headline)
                            .foregroundStyle(.white)
                        ProgressView(value: appState.audioExportProgress)
                            .frame(width: 300)
                            .tint(.white)
                        Text(appState.audioExportFilename)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.55))
                        Button("Cancel") { appState.cancelExport() }
                            .buttonStyle(.bordered)
                            .foregroundStyle(.white)
                            .tint(.white)
                    }
                    .padding(32)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    /// One playhead over all the track lanes (the ▼ handle on the top lane).
    /// "Press Generate or Play" hint, centred on the MIDI lanes (not the whole row, which
    /// includes the track header and effect chips).
    private func emptySongHint(_ lanes: [Anchor<CGRect>], twoLines: Bool) -> some View {
        GeometryReader { geo in
            if appState.songState == nil && !appState.isGenerating && trackRowsHeight >= 300,
               let first = lanes.first {
                let r = lanes.dropFirst().reduce(geo[first]) { $0.union(geo[$1]) }
                Text(twoLines ? "Press Generate or Play\nto create a song" : "Press Generate or Play to create a song")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.5))
                    .position(x: r.midX, y: r.midY)
            }
        }
        .allowsHitTesting(false)
    }

    private func trackPlayhead(_ lanes: [Anchor<CGRect>]) -> some View {
        TrackPlayheadOverlay(lanes: lanes, playback: appState.playback,
                             visibleBars: appState.visibleBars, barOffset: appState.visibleBarOffset,
                             totalBars: appState.songState?.frame.totalBars ?? 32)
    }

    // MARK: - iPad Tab Layout (iOS only)

    #if os(iOS)

    /// Root content for iPad: TopBarView + song info + tab body + scrollbar + tab strip.
    @ViewBuilder private var iPadContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            TopBarView(contentWidth: contentWidth, compactHeight: isShortWindow)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(3)
                .zIndex(1)

            // Song title + info chips + zoom slider — visible in all tabs
            iPadSongInfoRow

            // Tab body — fills all remaining space
            Group {
                if iPadTab == .visuals {
                    if !iPadVisualizerPaused {
                        VisualizerView(style: appState.selectedStyle)
                            .environmentObject(appState.playback)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .overlay(iPadCanvasGestureLayer)
                    } else {
                        ZStack(alignment: .bottomLeading) {
                            Color(white: 0.04)
                            if iPadShowVisualsOffLabel {
                                Text("Visuals off")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.green.opacity(0.80))
                                    .padding(.horizontal, 14)
                                    .padding(.bottom, 12)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else if iPadTab == .log {
                    StatusBoxView(contentWidth: contentWidth, showHeader: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if iPadTab == .tracks {
                    iPadTracksBody
                } else {
                    iPadSongHistoryList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bar scrollbar — visible in all tabs; allows seeking and shows playback position
            iPadScrollbarRow

            // Bottom tab strip — always visible
            iPadTabStrip
        }
        .frame(minHeight: 500)
        .background(Color(white: 0.20))
        .preferredColorScheme(.dark)
        .onChangeCompat(of: iPadTab) { tab in
            // Only persist visuals/tracks — log and songs are session-transient
            if tab == .visuals || tab == .tracks {
                UserDefaults.standard.set(tab.rawValue, forKey: "iPadTabPersist")
            }
        }
        // OLD real-time export confirmation — disabled; fast export runs directly.
        // .sheet(isPresented: $appState.showExportConfirmation) {
        //     ExportConfirmationView().environmentObject(appState)
        // }
        // Low disk space warning before fast export
        .alert("Low Disk Space", isPresented: $appState.showLowDiskSpaceAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Export Anyway") { appState.confirmLowDiskSpaceExport() }
        } message: {
            Text("Less than 500 MB is available. The export may fail.")
        }
        // Share sheet after fast export completes (iPad)
        .onChangeCompat(of: appState.fastExportedFileURL) { url in
            guard let url else { return }
            PhonePlayerView.presentShareForFile(url: url)
            appState.fastExportedFileURL = nil
        }
        .overlay {
            if appState.isExportingAudio {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 18) {
                        Text(appState.exportingSeparateTracks ? "Exporting Audio Stems…" : "Exporting Audio…")
                            .font(.headline)
                            .foregroundStyle(.white)
                        ProgressView(value: appState.audioExportProgress)
                            .frame(width: 300)
                            .tint(.white)
                        Text(appState.audioExportFilename)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.55))
                        Button("Cancel") { appState.cancelExport() }
                            .buttonStyle(.bordered)
                            .foregroundStyle(.white)
                            .tint(.white)
                    }
                    .padding(32)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    /// Tracks tab body — MIDI grid + StatusBoxView.
    /// Song info row and scrollbar are in iPadContent and shared across all tabs.
    @ViewBuilder private var iPadTracksBody: some View {
        VStack(spacing: 0) {
            // Track rows
            VStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { trackIndex in
                    TrackRowView(
                        trackIndex: trackIndex,
                        label: trackLabels[trackIndex],
                        events: appState.songState?.events(forTrack: trackIndex) ?? [],
                        totalBars: appState.songState?.frame.totalBars ?? 32,
                        isMuted: appState.muteState[trackIndex],
                        isSolo:  appState.soloState[trackIndex],
                        isEffectivelyMuted: appState.isEffectivelyMuted(trackIndex),
                        visibleBars: appState.visibleBars,
                        barOffset: appState.visibleBarOffset,
                        onSeek: { step in appState.seekTo(step: step) },
                        contentWidth: contentWidth,
                        rowHeight: isShortWindow ? 57 : 63
                    )
                }
            }
            .overlayPreferenceValue(LaneBoundsKey.self) { lanes in trackPlayhead(lanes) }
            .frame(minHeight: 0)
            .clipped()
            .contentShape(Rectangle())
            .background(
                GeometryReader { geo in
                    Color(white: 0.18)
                        .onAppear      { trackRowsHeight = geo.size.height }
                        .onChange(of: geo.size.height) { h in trackRowsHeight = h }
                }
            )
            .padding(.top, 2)
            .layoutPriority(1)
            .modifier(TrackWindowScroller(laneWidth: max(0, contentWidth - midiLaneLeading - midiLaneTrailing)))
            .gesture(
                MagnificationGesture()
                    .onChanged { scale in
                        if !isPinching {
                            pinchAnchorBars = appState.visibleBars
                            isPinching = true
                        }
                        let total = appState.songState?.frame.totalBars ?? 64
                        let divided = scale > 0 ? Double(pinchAnchorBars) / scale : Double(total)
                        let raw = divided.isFinite ? Int(divided.rounded()) : total
                        let clamped = max(4, min(total, raw))
                        appState.visibleBars = clamped
                        appState.visibleBarOffset = max(0, min(appState.visibleBarOffset, total - clamped))
                    }
                    .onEnded { _ in
                        isPinching = false
                        let total = appState.songState?.frame.totalBars ?? 64
                        let snapped = max(4, min(total, ((appState.visibleBars + 2) / 4) * 4))
                        appState.visibleBars = snapped
                        appState.visibleBarOffset = max(0, min(appState.visibleBarOffset, total - snapped))
                    }
            )
            .overlay {
                if appState.isGenerating {
                    ProgressView("Generating…")
                        .progressViewStyle(.circular)
                        .padding(16)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            // Two lines under 700pt so it fits inside the narrower MIDI lane
            .overlayPreferenceValue(LaneBoundsKey.self) { lanes in emptySongHint(lanes, twoLines: contentWidth < 700) }
            .clipped()

            // Hide the generation log on iPad mini landscape — not enough vertical room
            // to show all 7 track rows (441pt) plus the log without clipping the grid.
            if !isIPadMiniLandscape && !isShortWindow {
                StatusBoxView(contentWidth: contentWidth, showHeader: true)
                    .layoutPriority(0)
            }
        }
    }

    /// Song title + info chips + zoom slider — shown above all tab bodies.
    private var iPadSongInfoRow: some View {
        // iPad mini portrait (<800pt): omit "Bar" chip to save horizontal space.
        let isMiniPortrait = contentWidth < 800
        return HStack(spacing: 10) {
            if let song = appState.songState {
                Text(song.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                infoChip(song.displayStyleName)
                infoChip("Key",    "\(song.frame.key) \(song.frame.mode.rawValue)")
                infoChip("BPM",    "\(song.frame.tempo)")
                infoChip("Length", songLength(song))
                if !isMiniPortrait {
                    infoChip("Bar", String(format: "%03d", appState.playback.currentBar + 1))
                }
            } else if !appState.isGenerating {
                Text("No song — press Generate or Play")
                    .foregroundStyle(Color.white.opacity(0.45))
                    .font(.system(size: 12))
            }
            Spacer()
            if iPadTab == .tracks {
                HStack(spacing: 5) {
                    Text("Bars:")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    Slider(
                        value: Binding(
                            get: { Double(appState.visibleBars) },
                            set: { newVal in
                                let total = appState.songState?.frame.totalBars ?? 64
                                appState.visibleBars = max(4, min(total, (Int(newVal) / 4) * 4))
                            }
                        ),
                        in: 4...64, step: 4
                    )
                    .frame(width: 140)
                    Text("\(appState.visibleBars)b")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Color(white: 0.17))
    }

    /// Full-width bar scrollbar — shown below all tab bodies.
    /// Tracks tab: scrolls the visible window (visibleBarOffset).
    /// Other tabs: seeks the playhead (seekTo step).
    private var iPadScrollbarRow: some View {
        let totalBars = appState.songState?.frame.totalBars ?? 32
        let maxOffset = max(0, totalBars - appState.visibleBars)
        let isTracksTab = iPadTab == .tracks
        // Tracks tab: scroll the visible window. All other tabs: seek the playhead.
        let barBinding = isTracksTab
            ? Binding<Int>(
                get: { appState.visibleBarOffset },
                set: { appState.visibleBarOffset = max(0, min($0, maxOffset)) }
              )
            : Binding<Int>(
                get: { appState.playback.currentBar },
                set: { newBar in appState.seekTo(step: max(0, min(newBar, totalBars - 1)) * 16) }
              )
        return HStack(spacing: 6) {
            Text("Bar 1")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            HorizontalScrollBar(
                value: barBinding,
                total: totalBars,
                visible: isTracksTab ? appState.visibleBars : 1
            )
            Text("Bar \(totalBars)")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 22)
        .background(Color(white: 0.13))
    }

    private var iPadTabStrip: some View {
        HStack(spacing: 0) {
            // Visuals button: tap again while on Visuals to stop animation; tap again to resume.
            Button {
                if iPadTab == .visuals {
                    iPadVisualizerPaused.toggle()
                    if iPadVisualizerPaused {
                        iPadShowVisualsOffLabel = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) {
                            withAnimation(.easeOut(duration: 0.6)) { iPadShowVisualsOffLabel = false }
                        }
                    }
                } else {
                    iPadTab = .visuals
                    iPadVisualizerPaused = false
                }
            } label: {
                iPadTabLabel("Visuals", systemImage: "sparkles")
                .frame(maxWidth: .infinity)
                .foregroundStyle(
                    iPadTab == .visuals
                        ? (iPadVisualizerPaused ? Color(white: 0.38) : Color.white)
                        : Color(white: 0.5)
                )
            }
            .buttonStyle(.plain)
            iPadTabButton("Log",    systemImage: "list.bullet",         tab: .log)
            iPadTabButton("Tracks", systemImage: "slider.horizontal.3", tab: .tracks)
            iPadTabButton("Songs",  systemImage: "music.note.list",     tab: .songs)
        }
        .frame(height: isShortWindow ? 28 : 36)
        .background(Color(white: 0.10))
    }

    /// Icon above label normally; icon beside label on the short Duo landscape window to save vertical space.
    @ViewBuilder private func iPadTabLabel(_ label: String, systemImage: String) -> some View {
        if isShortWindow {
            HStack(spacing: 5) {
                Image(systemName: systemImage).font(.system(size: 14))
                Text(label).font(.system(size: 11))
            }
        } else {
            VStack(spacing: 2) {
                Image(systemName: systemImage).font(.system(size: 14))
                Text(label).font(.system(size: 10))
            }
        }
    }

    private func iPadTabButton(_ label: String, systemImage: String, tab: IPadTab) -> some View {
        Button {
            iPadTab = tab
            if tab == .visuals { iPadVisualizerPaused = false }
        } label: {
            iPadTabLabel(label, systemImage: systemImage)
                .frame(maxWidth: .infinity)
                .foregroundStyle(iPadTab == tab ? Color.white : Color(white: 0.5))
        }
        .buttonStyle(.plain)
    }

    private var iPadSongHistoryList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // Newest at top — reverse the persisted list for display
                    ForEach(Array(appState.persistedHistory.reversed())) { song in
                        Button { appState.loadFromPersistedSong(song) } label: {
                            HStack(spacing: 8) {
                                if song.seed == appState.songState?.globalSeed {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .foregroundStyle(.green).font(.system(size: 12))
                                } else {
                                    // Invisible spacer so title stays aligned
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.system(size: 12))
                                        .hidden()
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(song.displaySubstyleName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color.white.opacity(0.50))
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .id(song.seed)
                        .buttonStyle(.plain)
                        Divider().background(Color(white: 0.25))
                    }
                }
            }
            .onAppear {
                if let seed = appState.songState?.globalSeed {
                    proxy.scrollTo(seed, anchor: .center)
                }
            }
        }
        .background(Color(white: 0.08))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - iPad canvas gesture layer

    private var iPadCanvasGestureLayer: some View {
        CanvasGestureView       (
            feed: appState.playback.visualizerFeed,
            onTapOrb:         { orbTrack in iPadHandleTapOrb(orbTrack) },
            onDoubleTapOrb:   { orbTrack in iPadHandleDoubleTapOrb(orbTrack) },
            onLongPressOrb:   { orbTrack in iPadHandleLongPressOrb(orbTrack) },
            onTapEmpty:       { iPadHandleTapEmpty() },
            onDoubleTapEmpty: { iPadHandleDoubleTapEmpty() },
            onLongPressEmpty: { iPadHandleLongPressEmpty() },
            onSwipeRight:     { iPadHandleSwipeRight() },
            onSwipeLeft:      { iPadHandleSwipeLeft() },
            onSwipeUp:        { iPadHandleSwipeUp() },
            onSwipeDown:      { iPadHandleSwipeDown() },
            onTwoFinger:      { iPadHandleTwoFinger() },
            onTapPoint:       { pt in appState.recordOrbTap(at: pt) }
        )
    }

    // MARK: - iPad gesture handlers

    private func iPadHandleTapOrb(_ trackIndex: Int) {
        appState.toggleMute(trackIndex)
        iPadHapticImpactLight.toggle()
        let bpm = Double(appState.songState?.frame.tempo ?? 120)
        let twoBarsSeconds = 2.0 * 4.0 * (60.0 / bpm)
        DispatchQueue.main.asyncAfter(deadline: .now() + twoBarsSeconds) {
            if appState.muteState[trackIndex] {
                appState.toggleMute(trackIndex)
                appState.regenInstrument(forTrack: trackIndex)
            }
        }
    }

    private func iPadHandleDoubleTapOrb(_ trackIndex: Int) {
        let wasSoloed = appState.soloState[trackIndex]
        appState.toggleSolo(trackIndex)
        iPadHapticImpactMedium.toggle()
        guard !wasSoloed else { return }
        let bpm = Double(appState.songState?.frame.tempo ?? 120)
        let twoBarsSeconds = 2.0 * 4.0 * (60.0 / bpm)
        DispatchQueue.main.asyncAfter(deadline: .now() + twoBarsSeconds) {
            if appState.soloState[trackIndex] { appState.toggleSolo(trackIndex) }
        }
    }

    private func iPadHandleLongPressOrb(_ trackIndex: Int) {
        if iPadDryTracks.contains(trackIndex) {
            appState.restoreDefaultEffects(forTrack: trackIndex)
            iPadDryTracks.remove(trackIndex)
            iPadHapticSuccess.toggle()
        } else {
            appState.clearAllEffects(forTrack: trackIndex)
            iPadDryTracks.insert(trackIndex)
            iPadHapticImpactHeavy.toggle()
        }
    }

    private func iPadHandleTapEmpty() {
        appState.triggerFilterSweep()
        iPadHapticImpactMedium.toggle()
    }

    private func iPadHandleDoubleTapEmpty() {
        appState.regenInstrument(forTrack: kTrackLead1)
        appState.regenInstrument(forTrack: kTrackRhythm)
        iPadHapticImpactLight.toggle()
    }

    private func iPadHandleLongPressEmpty() {
        appState.regenRandomNonDrumTrack()
        iPadHapticImpactHeavy.toggle()
    }

    private func iPadHandleSwipeRight() {
        appState.regenInstrument(forTrack: kTrackRhythm)
        appState.regenInstrument(forTrack: kTrackPads)
        iPadHapticSelection.toggle()
    }

    private func iPadHandleSwipeLeft() {
        appState.regenInstrument(forTrack: kTrackLead1)
        appState.regenInstrument(forTrack: kTrackLead2)
        iPadHapticImpactSoft.toggle()
    }

    private func iPadHandleSwipeUp() {
        let cur = appState.tempoOverride ?? appState.songState?.frame.tempo ?? 120
        appState.tempoOverride = max(20, min(200, cur + 5))
        iPadHapticImpactLight.toggle()
    }

    private func iPadHandleSwipeDown() {
        let cur = appState.tempoOverride ?? appState.songState?.frame.tempo ?? 120
        appState.tempoOverride = max(20, min(200, cur - 5))
        iPadHapticImpactLight.toggle()
    }

    private func iPadHandleTwoFinger() {
        appState.regenInstrument(forTrack: kTrackBass)
        appState.regenInstrument(forTrack: kTrackDrums)
        iPadHapticImpactRigid.toggle()
    }

    #endif

    // MARK: - Mac song list panel (macOS only)

    #if os(macOS)
    /// Narrow song list panel that overlays the right side of the main content area.
    /// Width is set by the caller to match midiLaneTrailing; content uses compact fonts.
    private var macSongListPanel: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Songs")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button { appState.macShowSongList = false } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(Color(white: 0.13))

            // Song rows
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(appState.persistedHistory.reversed())) { song in
                            Button {
                                appState.loadFromPersistedSong(song)
                            } label: {
                                HStack(spacing: 6) {
                                    if song.seed == appState.songState?.globalSeed {
                                        Image(systemName: "speaker.wave.2.fill")
                                            .foregroundStyle(.green)
                                            .font(.system(size: 10))
                                    } else {
                                        Image(systemName: "speaker.wave.2.fill")
                                            .font(.system(size: 10))
                                            .hidden()
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(song.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text(song.displaySubstyleName)
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color.white.opacity(0.50))
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .contentShape(Rectangle())
                            }
                            .id(song.seed)
                            .buttonStyle(.plain)
                            .disabled(appState.isGenerating)
                            Divider().background(Color(white: 0.28))
                        }
                    }
                }
                .onAppear {
                    if let seed = appState.songState?.globalSeed {
                        proxy.scrollTo(seed, anchor: .center)
                    }
                }
            }
            .background(Color(white: 0.10))
            .frame(maxHeight: .infinity)
        }
        .background(Color(white: 0.13))
    }
    #endif

    // MARK: - Helpers

    private func infoChip(_ label: String, _ value: String) -> some View {
        HStack(spacing: 3) {
            Text(label + ":")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.50))
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func infoChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func songLength(_ song: SongState) -> String {
        let seconds = Int(Double(song.frame.totalBars) * 4.0 * 60.0 / Double(song.frame.tempo))
        return "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }
}

// MARK: - Export confirmation dialog

struct ExportConfirmationView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 10) {
            Text("Export Audio")
                .font(.headline)
            VStack(spacing: 6) {
                Text("Export to an M4A Audio file will take approximately \(songMinutes).")
                    .multilineTextAlignment(.center)
                Text("Alternatively, you can save a 60 second sample.")
                    .multilineTextAlignment(.center)
            }
            .frame(width: 300)
            HStack(spacing: 12) {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    #if os(iOS)
                    .buttonStyle(.bordered)
                    #endif
                Button("Sample") {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        appState.startExport(sampleMode: true)
                    }
                }
                #if os(iOS)
                .buttonStyle(.bordered)
                #endif
                Button("Full Song") {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        appState.startExport(sampleMode: false)
                    }
                }
                .keyboardShortcut(.defaultAction)
                #if os(iOS)
                .buttonStyle(.borderedProminent)
                #endif
            }
        }
        #if os(iOS)
        .padding(.horizontal, 32)
        .padding(.vertical, 14)
        #else
        .padding(32)
        #endif
        .frame(width: 400)
        #if os(iOS)
        .presentationDetents([.height(240)])
        #endif
    }

    private var songLength: String {
        guard let song = appState.songState else { return "unknown" }
        let seconds = Int(Double(song.frame.totalBars) * 4.0 * 60.0 / Double(song.frame.tempo))
        return "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }

    private var songMinutes: String {
        guard let song = appState.songState else { return "unknown" }
        let seconds = Double(song.frame.totalBars) * 4.0 * 60.0 / Double(song.frame.tempo)
        let minutes = Int((seconds + 30) / 60)
        return minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }
}

// MARK: - Custom thin horizontal scrollbar

struct HorizontalScrollBar: View {
    @Binding var value: Int      // current offset (in bars)
    let total: Int               // total bars in song
    let visible: Int             // visible bars

    private let trackHeight: CGFloat = 6
    private let thumbMinWidth: CGFloat = 24

    // Canvas receives its correct settled size directly from SwiftUI layout with no
    // GeometryReader in the main layout path — eliminates the greedy-width inflation
    // that caused the thumb to overflow into the effects buttons area during evolve
    // transitions. The overlay GeometryReader is safe: it measures the Canvas frame
    // (already sized by frame(maxWidth:)) rather than competing for HStack space.
    var body: some View {
        let maxOffset = max(1, total - visible)
        let fraction  = min(1.0, CGFloat(visible) / CGFloat(max(1, total)))

        Canvas { ctx, size in
            let w      = size.width
            let thumbW = max(thumbMinWidth, w * fraction)
            let travel = max(0, w - thumbW)
            let thumbX = travel > 0 ? (CGFloat(value) / CGFloat(maxOffset)) * travel : 0
            let midY   = size.height / 2

            // Track
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: midY - trackHeight / 2,
                                              width: w, height: trackHeight), cornerRadius: 3),
                     with: .color(.white.opacity(0.10)))
            // Thumb
            ctx.fill(Path(roundedRect: CGRect(x: thumbX, y: midY - trackHeight / 2,
                                              width: thumbW, height: trackHeight), cornerRadius: 3),
                     with: .color(.white.opacity(0.35)))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 14)
        // Drag-to-seek: overlay GeometryReader reads the Canvas's resolved width.
        // Overlay does not affect parent layout — Canvas already claimed the space.
        .overlay {
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { drag in
                                let w      = geo.size.width
                                let thumbW = max(thumbMinWidth, w * fraction)
                                let travel = max(0, w - thumbW)
                                guard travel > 0 else { return }
                                let newThumbX = max(0, min(drag.location.x - thumbW / 2, travel))
                                let newOffset = Int((newThumbX / travel) * CGFloat(maxOffset) + 0.5)
                                value = max(0, min(newOffset, maxOffset))
                            }
                    )
            }
        }
    }
}

// MARK: - Two-finger horizontal scroll of the track window

/// Pans the visible-bar window left and right with a two-finger horizontal swipe
/// (Mac trackpad, iPad touch, iPad trackpad). Pinch zoom is untouched: this only
/// reacts to a horizontal-dominant pan and never claims a pinch.
/// Place it as a `.background` of the track rows; it never blocks hits.
struct TrackWindowScroller: ViewModifier {
    @EnvironmentObject var appState: AppState
    let laneWidth: CGFloat

    func body(content: Content) -> some View {
        content.background(
            TrackScrollCatcher { dx in
                let total = appState.songState?.frame.totalBars ?? 0
                let visible = appState.visibleBars
                guard total > visible, laneWidth > 0 else { return dx }
                let pxPerBar = laneWidth / CGFloat(max(1, visible))
                let maxOffset = total - visible
                // Content follows the fingers: swipe right shows earlier bars.
                let moved = Int((-dx / pxPerBar).rounded(.towardZero))
                guard moved != 0 else { return 0 }
                let new = max(0, min(maxOffset, appState.visibleBarOffset + moved))
                if new != appState.visibleBarOffset { appState.visibleBarOffset = new }
                return -CGFloat(moved) * pxPerBar   // points consumed; the catcher keeps the rest
            }
        )
    }
}

#if os(macOS)
struct TrackScrollCatcher: NSViewRepresentable {
    /// Receives accumulated horizontal points; returns the points consumed.
    let onScroll: (CGFloat) -> CGFloat

    func makeNSView(context: Context) -> CatcherView {
        let v = CatcherView()
        v.onScroll = onScroll
        return v
    }
    func updateNSView(_ v: CatcherView, context: Context) { v.onScroll = onScroll }
    static func dismantleNSView(_ v: CatcherView, coordinator: ()) { v.removeMonitor() }

    final class CatcherView: NSView {
        var onScroll: ((CGFloat) -> CGFloat)?
        private var monitor: Any?
        private var pending: CGFloat = 0

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
                self?.handle(e) ?? e
            }
        }

        func removeMonitor() {
            if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        }

        private func handle(_ e: NSEvent) -> NSEvent? {
            guard e.window === window, e.hasPreciseScrollingDeltas else { return e }
            let p = convert(e.locationInWindow, from: nil)
            guard bounds.contains(p) else { return e }
            let dx = e.scrollingDeltaX, dy = e.scrollingDeltaY
            // Horizontal-dominant only; vertical scrolls pass through untouched.
            guard abs(dx) > abs(dy) else { return e }
            if e.phase == .began { pending = 0 }
            pending += dx
            if let used = onScroll?(pending) { pending -= used }   // keep the sub-bar remainder
            return nil
        }
    }
}
#else
struct TrackScrollCatcher: UIViewRepresentable {
    let onScroll: (CGFloat) -> CGFloat

    func makeUIView(context: Context) -> CatcherView {
        let v = CatcherView()
        v.onScroll = onScroll
        return v
    }
    func updateUIView(_ v: CatcherView, context: Context) { v.onScroll = onScroll }
    static func dismantleUIView(_ v: CatcherView, coordinator: ()) { v.detach() }

    final class CatcherView: UIView, UIGestureRecognizerDelegate {
        var onScroll: ((CGFloat) -> CGFloat)?
        private var pan: UIPanGestureRecognizer?
        private weak var host: UIView?
        private var pending: CGFloat = 0
        private var lastX: CGFloat = 0

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard let w = window else { return }
            let g = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            g.minimumNumberOfTouches = 2        // one finger stays with the lanes (seek/edit)
            g.maximumNumberOfTouches = 2
            g.allowedScrollTypesMask = .continuous   // trackpad two-finger scroll
            g.cancelsTouchesInView = false
            g.delegate = self
            w.addGestureRecognizer(g)
            pan = g
            host = w
        }

        func detach() {
            if let g = pan { host?.removeGestureRecognizer(g) }
            pan = nil
        }

        override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard g === pan, let g = g as? UIPanGestureRecognizer, window != nil else {
                return super.gestureRecognizerShouldBegin(g)
            }
            guard bounds.contains(g.location(in: self)) else { return false }
            let v = g.velocity(in: self)
            return abs(v.x) > abs(v.y)
        }

        func gestureRecognizer(_ a: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }

        @objc private func handlePan(_ g: UIPanGestureRecognizer) {
            switch g.state {
            case .began:
                pending = 0; lastX = 0
            case .changed:
                let x = g.translation(in: self).x
                pending += x - lastX
                lastX = x
                if let used = onScroll?(pending) { pending -= used }
            default: break
            }
        }
    }
}
#endif
