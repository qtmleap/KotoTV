import Combine
import KotoTVCore
import SwiftUI

struct EPGView: View {
    @Environment(AppState.self) private var appState
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var dayOffset = 0
    @State private var selectedType: ChannelType?
    @State private var programs: [Program] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var selectedProgram: Program?
    @State private var jumpHour: Int?
    @State private var jumpToken = UUID()
    @State private var days = EPGDayChoice.nextSevenDays()
    /// Window the current `programs` were fetched for (fixed at load time, never re-derived from `.now`).
    @State private var loadedWindow: EPGLoadedWindow?
    /// Render-ready model, rebuilt only when its inputs change (never per `body`).
    @State private var layout = EPGGridLayout.empty(metrics: .make(isRegularWidth: false))
    @State private var layoutRevision = 0
    @State private var timelineTargets: [String: String] = [:]
    @State private var positionTracker = EPGTimelinePositionTracker()
    @State private var loadGeneration = 0

    private var style: EPGDisplayStyle {
        appState.settings.epgDisplayStyle
    }

    private var isRegularWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .regular
        #else
        true
        #endif
    }

    /// Inputs (other than `programs`, which `loadPrograms` applies directly) that require a layout rebuild.
    private var layoutInputs: EPGLayoutInputs {
        EPGLayoutInputs(
            channels: appState.channels,
            schedules: appState.schedules,
            selectedType: selectedType,
            isRegularWidth: isRegularWidth,
        )
    }

    private var availableChannelTypes: [ChannelType] {
        ChannelType.allCases.filter { type in
            appState.channels.contains { $0.type == type }
        }
    }

    private var visibleChannels: [Channel] {
        guard let selectedType else { return appState.channels }
        return appState.channels.filter { $0.type == selectedType }
    }

    private var horizontalPadding: CGFloat {
        #if os(tvOS)
        48
        #elseif os(iOS)
        horizontalSizeClass == .regular ? KotoLayout.regularHorizontalPadding : KotoTheme.Metrics.gutter
        #else
        KotoTheme.Metrics.gutter
        #endif
    }

    var body: some View {
        Group {
            if style == .grid2D {
                gridBody
            } else {
                timelineBody
            }
        }
        .background(KotoTheme.canvas.ignoresSafeArea())
        .navigationTitle("番組表")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    // No implicit animation: diffing thousands of EPG cells inside an animation
                    // transaction is expensive and produces stray layout animations.
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        appState.settings.epgDisplayStyle = style == .grid2D ? .timeline : .grid2D
                    }
                } label: {
                    Image(systemName: style == .grid2D ? "list.bullet.below.rectangle" : "square.grid.3x3")
                }
                .accessibilityLabel(
                    style == .grid2D ? String(localized: "タイムライン表示に切替") : String(localized: "2Dグリッド表示に切替"),
                )
            }

            #if !os(iOS)
            ToolbarItem(placement: .automatic) {
                Button {
                    Task { await loadPrograms() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            #endif
        }
        .onChange(of: dayOffset) { _, _ in
            jumpHour = nil
        }
        .onChange(of: layoutInputs, initial: true) { _, _ in
            rebuildLayout()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            refreshDaysIfNeeded()
        }
        .sheet(item: $selectedProgram) { program in
            ProgramDetailSheet(
                program: program,
                channel: appState.channel(for: program.channelId),
            )
            .environment(appState)
        }
        .task(id: EPGLoadTrigger(dayOffset: dayOffset, epgRevision: appState.epgRevision)) {
            refreshDaysIfNeeded()
            if appState.channels.isEmpty {
                await appState.refreshChannels()
            }
            await loadPrograms()
        }
    }

    private var timelineBody: some View {
        VStack(spacing: 0) {
            EPGTimelineHeaderBar(
                days: days,
                availableTypes: availableChannelTypes,
                horizontalPadding: horizontalPadding,
                dayOffset: $dayOffset,
                selectedType: $selectedType,
                jumpHour: $jumpHour,
            ) { hour in
                jumpHour = hour
                timelineTargets = layout.timelineTargets(hour: hour)
                jumpToken = UUID()
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if let errorMessage, programs.isEmpty {
                        errorBanner(errorMessage)
                    } else if isLoading && programs.isEmpty {
                        loadingState
                    } else {
                        let watchingId = appState.activeLiveChannel?.id
                        ForEach(layout.timelineColumns) { column in
                            EPGTimelineChannelRow(
                                column: column,
                                isWatchingChannel: watchingId == column.id,
                                horizontalPadding: horizontalPadding,
                                jumpToken: jumpToken,
                                targetProgramId: timelineTargets[column.id],
                                tracker: positionTracker,
                                onWatch: { appState.startWatching(column.channel) },
                                onSelectProgram: { selectedProgram = $0 },
                            )
                        }
                    }
                }
                .padding(.vertical, 14)
            }
            .refreshable {
                await loadPrograms()
            }
        }
    }

    @ViewBuilder
    private var gridBody: some View {
        if let errorMessage, programs.isEmpty {
            VStack {
                Spacer()
                errorBanner(errorMessage)
                Spacer()
            }
        } else if isLoading && programs.isEmpty {
            loadingState
        } else {
            EPG2DGridView(
                layout: layout,
                days: days,
                availableTypes: availableChannelTypes,
                horizontalPadding: horizontalPadding,
                dayOffset: $dayOffset,
                selectedType: $selectedType,
                onSelectProgram: { selectedProgram = $0 },
            )
        }
    }

    private var loadingState: some View {
        ProgressView("番組表を読み込み中…")
            .tint(.white)
            .foregroundStyle(KotoTheme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 240)
    }

    private func errorBanner(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.largeTitle)
                .foregroundStyle(KotoTheme.warnAmber)
            Text("番組表を取得できませんでした")
                .font(.headline)
                .foregroundStyle(.white)
            Text(message)
                .font(.caption)
                .foregroundStyle(KotoTheme.textSecondary)
            Button("再読み込み") {
                Task { await loadPrograms() }
            }
            .buttonStyle(GlassPillButtonStyle(prominent: true))
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(KotoTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, horizontalPadding)
    }
}

private extension EPGView {
    static func window(for dayOffset: Int, now: Date = .now) -> EPGLoadedWindow {
        let calendar = Calendar.current
        if dayOffset == 0 {
            let start = calendar.date(byAdding: .hour, value: -1, to: now) ?? now
            let end = calendar.date(byAdding: .hour, value: 12, to: now) ?? now
            return EPGLoadedWindow(start: start, end: end, dayOffset: 0)
        }
        let targetDay = calendar.date(byAdding: .day, value: dayOffset, to: now) ?? now
        let start = calendar.startOfDay(for: targetDay)
        let end = calendar.date(byAdding: .hour, value: 24, to: start) ?? start.addingTimeInterval(86_400)
        return EPGLoadedWindow(start: start, end: end, dayOffset: dayOffset)
    }

    func refreshDaysIfNeeded() {
        guard let first = days.first, !Calendar.current.isDateInToday(first.date) else { return }
        days = EPGDayChoice.nextSevenDays()
    }

    /// Recomputes the render model. `refreshTargets` recomputes Timeline row targets for new data;
    /// `jump` additionally moves already-visible rows (initial load / day change only).
    func rebuildLayout(refreshTargets: Bool = false, jump: Bool = false) {
        layoutRevision += 1
        layout = EPGGridLayout.build(
            revision: layoutRevision,
            programs: programs,
            channels: visibleChannels,
            schedules: appState.schedules,
            window: loadedWindow ?? Self.window(for: dayOffset),
            metrics: .make(isRegularWidth: isRegularWidth),
        )
        guard refreshTargets else { return }
        timelineTargets = layout.timelineTargets(hour: jumpHour)
        if jump {
            jumpToken = UUID()
        }
    }

    func apply(_ newPrograms: [Program], window: EPGLoadedWindow) {
        // Refreshes of the same day (pull-to-refresh, EPG sync) must not yank rows the user scrolled.
        let isNewDay = loadedWindow?.dayOffset != window.dayOffset
        programs = newPrograms
        loadedWindow = window
        rebuildLayout(refreshTargets: true, jump: isNewDay)
    }

    func loadPrograms() async {
        loadGeneration += 1
        let generation = loadGeneration
        let window = Self.window(for: dayOffset)
        // Drop results superseded by a newer load (e.g. fast day switching) or a cancelled task.
        var isStale: Bool {
            Task.isCancelled || generation != loadGeneration
        }

        let cached = await appState.loadCachedPrograms(startAt: window.start, endAt: window.end)
        guard !isStale else { return }
        if !cached.isEmpty {
            apply(cached, window: window)
        }

        isLoading = true
        errorMessage = nil
        defer {
            // Only the latest load owns the spinner (a superseded load must not end the newer one's).
            if generation == loadGeneration { isLoading = false }
        }

        do {
            let response = try await appState.client.fetchPrograms(
                channelId: nil,
                startAt: window.start,
                endAt: window.end,
            )
            guard !isStale else { return }
            apply(response.programs, window: window)
            await appState.saveCachedPrograms(response.programs, startAt: window.start, endAt: window.end)
        } catch {
            guard !isStale else { return }
            if programs.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct EPGLoadTrigger: Equatable {
    let dayOffset: Int
    let epgRevision: Int
}

struct EPGLayoutInputs: Equatable {
    let channels: [Channel]
    let schedules: [RecordingSchedule]
    let selectedType: ChannelType?
    let isRegularWidth: Bool
}
