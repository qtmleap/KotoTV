import KotoTVCore
import SwiftUI

struct RecordingsView: View {
    @Environment(AppState.self) private var appState
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    enum Filter: String, CaseIterable, Identifiable {
        case recorded = "録画済み"
        case schedules = "予約"

        var id: String { rawValue }
    }

    var lockedFilter: Filter?

    @State private var selectedFilter: Filter = .recorded

    private var activeFilter: Filter {
        lockedFilter ?? selectedFilter
    }

    @State private var searchText = ""
    @State private var isSearchRevealed = false
    @FocusState private var isSearchFocused: Bool
    @State private var cancelError: String?
    @State private var pendingCancelSchedule: RecordingSchedule?

    private var isCompactWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var gridColumns: [GridItem] {
        #if os(tvOS)
        [GridItem(.adaptive(minimum: 380, maximum: 480), spacing: 26)]
        #elseif os(macOS)
        [GridItem(.adaptive(minimum: 270, maximum: 360), spacing: 18)]
        #else
        [GridItem(.adaptive(minimum: 285, maximum: 380), spacing: 18)]
        #endif
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredRecordings: [Recording] {
        guard !trimmedSearch.isEmpty else { return appState.recordings }
        return appState.recordings.filter { recording in
            let channelName = appState.channel(for: recording.channelId)?.name ?? ""
            return recording.title.localizedCaseInsensitiveContains(trimmedSearch)
                || channelName.localizedCaseInsensitiveContains(trimmedSearch)
        }
    }

    private var filteredSchedules: [RecordingSchedule] {
        guard !trimmedSearch.isEmpty else { return appState.schedules }
        return appState.schedules.filter { schedule in
            let channelName = appState.channel(for: schedule.channelId)?.name ?? ""
            return schedule.title.localizedCaseInsensitiveContains(trimmedSearch)
                || channelName.localizedCaseInsensitiveContains(trimmedSearch)
        }
    }

    var body: some View {
        let recordings = filteredRecordings
        let schedules = filteredSchedules
        let channelsById = Dictionary(appState.channels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                #if os(iOS)
                if isSearchRevealed || !searchText.isEmpty {
                    KotoPullToSearchBar(
                        prompt: "録画・番組名で検索",
                        text: $searchText,
                        isFocused: $isSearchFocused,
                        onCancel: {
                            searchText = ""
                            isSearchFocused = false
                            withAnimation(.snappy(duration: 0.22)) {
                                isSearchRevealed = false
                            }
                        },
                    )
                    .frame(maxWidth: isCompactWidth ? .infinity : KotoLayout.searchBarMaxWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, horizontalPadding)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                #endif

                if lockedFilter == nil {
                    segmentBar(recordedCount: recordings.count, scheduleCount: schedules.count)
                        .padding(.horizontal, horizontalPadding)
                }

                if let cancelError {
                    Text(cancelError)
                        .font(.caption)
                        .foregroundStyle(KotoTheme.warnAmber)
                        .padding(.horizontal, horizontalPadding)
                }

                if activeFilter == .recorded {
                    recordedContent(items: recordings, channels: channelsById)
                } else {
                    schedulesContent(items: schedules, channels: channelsById)
                }
            }
            .padding(.vertical, 12)
        }
        .background(KotoTheme.canvas.ignoresSafeArea())
        .navigationTitle(navigationTitleText)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .pullToRevealSearch(
            isRevealed: $isSearchRevealed,
            isFocused: isSearchFocused,
            searchText: searchText,
        )
        #elseif os(macOS)
        .searchable(text: $searchText, prompt: "録画・番組名で検索")
        #endif
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        isSearchRevealed = true
                    }
                    isSearchFocused = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("検索")
            }
            #else
            ToolbarItem(placement: .automatic) {
                Button {
                    Task { await appState.refreshRecordings() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            #endif
        }
        .refreshable {
            await appState.refreshRecordings()
        }
        .confirmationDialog(
            "録画予約を取り消しますか？",
            isPresented: Binding(
                get: { pendingCancelSchedule != nil },
                set: { if !$0 { pendingCancelSchedule = nil } },
            ),
            titleVisibility: .visible,
            presenting: pendingCancelSchedule,
        ) { schedule in
            Button("予約を取り消す", role: .destructive) {
                cancel(schedule)
                pendingCancelSchedule = nil
            }
            Button("キャンセル", role: .cancel) {
                pendingCancelSchedule = nil
            }
        } message: { schedule in
            Text("「\(schedule.title)」の録画予約を削除します。")
        }
        .task {
            if appState.recordings.isEmpty && appState.schedules.isEmpty {
                await appState.refreshRecordings()
            }
        }
    }

    private var navigationTitleText: String {
        switch lockedFilter {
            case .recorded: String(localized: "録画済み")
            case .schedules: String(localized: "予約")
            case nil: String(localized: "録画")
        }
    }

    private var horizontalPadding: CGFloat {
        #if os(tvOS)
        48
        #elseif os(iOS)
        isCompactWidth ? KotoTheme.Metrics.gutter : KotoLayout.regularHorizontalPadding
        #else
        KotoTheme.Metrics.gutter
        #endif
    }

    private func segmentBar(recordedCount: Int, scheduleCount: Int) -> some View {
        Picker("録画フィルタ", selection: $selectedFilter) {
            Text("録画済み (\(recordedCount))").tag(Filter.recorded)
            Text("予約 (\(scheduleCount))").tag(Filter.schedules)
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: isCompactWidth ? .infinity : KotoLayout.segmentedControlMaxWidth)
        .frame(maxWidth: .infinity)
    }
}

private extension RecordingsView {
    @ViewBuilder
    func recordedContent(items: [Recording], channels: [String: Channel]) -> some View {
        if appState.isLoadingRecordings && appState.recordings.isEmpty {
            ProgressView("録画一覧を読み込み中…")
                .tint(.white)
                .foregroundStyle(KotoTheme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 200)
        } else if let error = appState.recordingsError, appState.recordings.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(KotoTheme.warnAmber)
                Text("録画一覧を取得できませんでした")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .multilineTextAlignment(.center)
                Button("再読み込み") {
                    Task { await appState.refreshRecordings() }
                }
                .buttonStyle(GlassPillButtonStyle(prominent: true))
            }
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 240)
            .padding(.horizontal, horizontalPadding)
        } else if appState.recordings.isEmpty {
            VStack(spacing: 16) {
                ContentUnavailableView(
                    "録画された番組はありません",
                    systemImage: "film.stack",
                    description: Text("番組表から録画予約した番組が\nここに表示されます。"),
                )
                .foregroundStyle(KotoTheme.textSecondary)

                Button {
                    appState.selectedTab = .epg
                } label: {
                    Label("番組表を開く", systemImage: MainTab.epg.systemImage)
                }
                .buttonStyle(GlassPillButtonStyle(prominent: true))
            }
            .frame(maxWidth: .infinity, minHeight: 260)
            .padding(.horizontal, horizontalPadding)
        } else if items.isEmpty {
            ContentUnavailableView.search(text: trimmedSearch)
                .foregroundStyle(KotoTheme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 220)
        } else if isCompactWidth {
            let lastId = items.last?.id
            LazyVStack(spacing: 0) {
                ForEach(items) { recording in
                    let channel = channels[recording.channelId]
                    let thumb = recording.thumbnailUrl.flatMap { appState.client.resolveMediaURL($0) }
                    Button {
                        appState.startWatchingRecording(recording)
                    } label: {
                        RecordingCompactRowView(recording: recording, channel: channel, thumbnailURL: thumb)
                            .padding(.horizontal, horizontalPadding)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            appState.startWatchingRecording(recording)
                        } label: {
                            Label("再生", systemImage: "play.fill")
                        }
                        if let size = recording.sizeBytes {
                            Text("サイズ: \(KotoTVFormatters.byteCount(size))")
                        }
                    }

                    if recording.id != lastId {
                        Divider()
                            .overlay(KotoTheme.hairline)
                            .padding(.leading, horizontalPadding + 132)
                    }
                }
            }
        } else {
            LazyVGrid(columns: gridColumns, spacing: 20) {
                ForEach(items) { recording in
                    let channel = channels[recording.channelId]
                    let thumb = recording.thumbnailUrl.flatMap { appState.client.resolveMediaURL($0) }
                    Button {
                        appState.startWatchingRecording(recording)
                    } label: {
                        RecordingCardView(recording: recording, channel: channel, thumbnailURL: thumb)
                    }
                    #if os(tvOS)
                    .buttonStyle(.card)
                    #else
                    .buttonStyle(.plain)
                    #endif
                }
            }
            .padding(.horizontal, horizontalPadding)
        }
    }

    @ViewBuilder
    func schedulesContent(items: [RecordingSchedule], channels: [String: Channel]) -> some View {
        if appState.schedules.isEmpty {
            VStack(spacing: 16) {
                ContentUnavailableView(
                    "録画予約はありません",
                    systemImage: "calendar.badge.clock",
                    description: Text("番組表から番組を選んで\n録画予約を追加できます。"),
                )
                .foregroundStyle(KotoTheme.textSecondary)

                Button {
                    appState.selectedTab = .epg
                } label: {
                    Label("番組表を開く", systemImage: MainTab.epg.systemImage)
                }
                .buttonStyle(GlassPillButtonStyle(prominent: true))
            }
            .frame(maxWidth: .infinity, minHeight: 260)
            .padding(.horizontal, horizontalPadding)
        } else if items.isEmpty {
            ContentUnavailableView.search(text: trimmedSearch)
                .foregroundStyle(KotoTheme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 220)
        } else {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(RecordingScheduleBucket.group(items)) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.label)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(KotoTheme.textSecondary)
                            .padding(.horizontal, horizontalPadding)
                            .padding(.bottom, 6)

                        VStack(alignment: .leading, spacing: 0) {
                            let lastScheduleId = group.items.last?.id
                            ForEach(group.items) { schedule in
                                RecordingScheduleRowView(
                                    schedule: schedule,
                                    channel: channels[schedule.channelId],
                                    showDate: group.showRowDate,
                                    onRequestCancel: { pendingCancelSchedule = schedule },
                                )
                                .padding(.horizontal, isCompactWidth ? horizontalPadding : 16)

                                if schedule.id != lastScheduleId {
                                    Divider()
                                        .overlay(KotoTheme.hairline)
                                        .padding(.leading, isCompactWidth ? horizontalPadding : 16)
                                }
                            }
                        }
                        .background {
                            if !isCompactWidth {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(KotoTheme.surface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(KotoTheme.hairline, lineWidth: 1),
                                    )
                            }
                        }
                        .padding(.horizontal, isCompactWidth ? 0 : horizontalPadding)
                    }
                    .frame(maxWidth: isCompactWidth ? .infinity : KotoLayout.readableListMaxWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    func cancel(_ schedule: RecordingSchedule) {
        cancelError = nil
        Task {
            do {
                try await appState.cancelSchedule(schedule)
            } catch {
                cancelError = error.localizedDescription
            }
        }
    }
}
