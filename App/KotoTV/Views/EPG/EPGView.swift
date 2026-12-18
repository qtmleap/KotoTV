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

    private var style: EPGDisplayStyle {
        appState.settings.epgDisplayStyle
    }

    private var days: [EPGDayChoice] {
        EPGDayChoice.nextSevenDays()
    }

    private var availableChannelTypes: [ChannelType] {
        ChannelType.allCases.filter { type in
            appState.channels.contains { $0.type == type }
        }
    }

    private var windowRange: (start: Date, end: Date) {
        let calendar = Calendar.current
        if dayOffset == 0 {
            let start = calendar.date(byAdding: .hour, value: -1, to: .now) ?? .now
            let end = calendar.date(byAdding: .hour, value: 12, to: .now) ?? .now
            return (start, end)
        }
        let targetDay = calendar.date(byAdding: .day, value: dayOffset, to: .now) ?? .now
        let start = calendar.startOfDay(for: targetDay)
        let end = calendar.date(byAdding: .hour, value: 24, to: start) ?? start.addingTimeInterval(86_400)
        return (start, end)
    }

    private var visibleChannels: [Channel] {
        guard let selectedType else { return appState.channels }
        return appState.channels.filter { $0.type == selectedType }
    }

    private var programsByChannel: [String: [Program]] {
        Dictionary(grouping: programs, by: \.channelId)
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
                    withAnimation(.snappy(duration: 0.2)) {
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
        .sheet(item: $selectedProgram) { program in
            ProgramDetailSheet(
                program: program,
                channel: appState.channel(for: program.channelId),
            )
            .environment(appState)
        }
        .task(id: dayOffset) {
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
                jumpToken = UUID()
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if let errorMessage, programs.isEmpty {
                        errorBanner(errorMessage)
                    } else if isLoading && programs.isEmpty {
                        loadingState
                    } else {
                        ForEach(visibleChannels) { channel in
                            let channelPrograms = (programsByChannel[channel.id] ?? [])
                                .sorted { $0.startAt < $1.startAt }
                            if !channelPrograms.isEmpty {
                                channelRow(channel: channel, programs: channelPrograms)
                            }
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
            let range = windowRange
            EPG2DGridView(
                channels: visibleChannels,
                programsByChannel: programsByChannel,
                schedules: appState.schedules,
                windowStart: range.start,
                windowEnd: range.end,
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

    private func channelRow(channel: Channel, programs: [Program]) -> some View {
        let isWatchingChannel = appState.activeLiveChannel?.id == channel.id

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                KotoChannelNumberBadge(channel: channel, size: .compact)

                Text(channel.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Spacer()

                Button {
                    appState.startWatching(channel)
                } label: {
                    Label("視聴", systemImage: "play.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(KotoTheme.elevatedSurface, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, horizontalPadding)

            ScrollViewReader { scrollProxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(programs) { program in
                            let isReserved = appState.schedules.contains {
                                $0.programId == program.id && $0.status != .cancelled
                            }
                            EPGProgramCardView(
                                program: program,
                                isReserved: isReserved,
                                isCurrentlyWatching: isWatchingChannel && program.isLive(),
                            ) {
                                selectedProgram = program
                            }
                            .id(program.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .contentMargins(.horizontal, horizontalPadding, for: .scrollContent)
                .onAppear {
                    if let targetId = targetProgramId(in: programs, hour: jumpHour) {
                        scrollProxy.scrollTo(targetId, anchor: .leading)
                    }
                }
                .onChange(of: jumpToken) { _, _ in
                    if let targetId = targetProgramId(in: programs, hour: jumpHour) {
                        withAnimation(.snappy) {
                            scrollProxy.scrollTo(targetId, anchor: .leading)
                        }
                    }
                }
            }
        }
    }
}

private extension EPGView {
    func targetProgramId(in channelPrograms: [Program], hour: Int?) -> String? {
        guard let hour else {
            return channelPrograms.first(where: { $0.isLive() })?.id
                ?? channelPrograms.first(where: { $0.endAt > .now })?.id
                ?? channelPrograms.first?.id
        }
        let calendar = Calendar.current
        let baseDay = calendar.date(byAdding: .day, value: dayOffset, to: .now) ?? .now
        guard let targetDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: baseDay) else {
            return channelPrograms.first?.id
        }
        return channelPrograms.first(where: { $0.endAt > targetDate })?.id ?? channelPrograms.last?.id
    }

    func loadPrograms() async {
        let range = windowRange

        let cached = await appState.loadCachedPrograms(startAt: range.start, endAt: range.end)
        if !cached.isEmpty {
            programs = cached
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let response = try await appState.client.fetchPrograms(
                channelId: nil,
                startAt: range.start,
                endAt: range.end,
            )
            programs = response.programs
            jumpToken = UUID()
            await appState.saveCachedPrograms(response.programs, startAt: range.start, endAt: range.end)
        } catch {
            if programs.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
    }
}
