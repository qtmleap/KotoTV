import KotoTVCore
import SwiftUI

struct ChannelListView: View {
    @Environment(AppState.self) private var appState
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    @State private var selectedType: ChannelType?
    @State private var searchText = ""
    @State private var isSearchRevealed = false
    @FocusState private var isSearchFocused: Bool

    private var availableTypes: [ChannelType] {
        ChannelType.allCases.filter { type in
            appState.channels.contains { $0.type == type }
        }
    }

    private var effectiveGridMode: Bool {
        #if os(tvOS) || os(macOS)
        true
        #else
        horizontalSizeClass == .regular ? true : appState.settings.preferChannelGrid
        #endif
    }

    private var filteredChannels: [Channel] {
        appState.channels.filter { channel in
            let matchesType = selectedType == nil || channel.type == selectedType
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if query.isEmpty {
                return matchesType
            }
            let inName = channel.name.localizedCaseInsensitiveContains(query)
            let inTitle = channel.currentProgram?.title.localizedCaseInsensitiveContains(query) ?? false
            let inNext = channel.nextProgram?.title.localizedCaseInsensitiveContains(query) ?? false
            let inNumber = channel.displayChannelNumber.localizedCaseInsensitiveContains(query)
            return matchesType && (inName || inTitle || inNext || inNumber)
        }
    }

    private var groupedChannels: [(type: ChannelType, channels: [Channel])] {
        if let selectedType {
            let items = filteredChannels.filter { $0.type == selectedType }
            return items.isEmpty ? [] : [(selectedType, items)]
        }
        return ChannelType.allCases.compactMap { type in
            let items = filteredChannels.filter { $0.type == type }
            return items.isEmpty ? nil : (type, items)
        }
    }

    private var isCompactWidth: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var gridColumns: [GridItem] {
        #if os(tvOS)
        [GridItem(.adaptive(minimum: 360, maximum: 460), spacing: 24)]
        #elseif os(macOS)
        [GridItem(.adaptive(minimum: 250, maximum: 340), spacing: 14)]
        #else
        if isCompactWidth {
            [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
            ]
        } else {
            [GridItem(.adaptive(minimum: 255, maximum: 350), spacing: 14)]
        }
        #endif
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

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            if appState.recentChannels.count >= 3 && searchText.isEmpty {
                                recentStrip
                            }

                            if let error = appState.channelsError, appState.channels.isEmpty {
                                errorCard(error)
                            } else if appState.isLoadingChannels && appState.channels.isEmpty {
                                ProgressView("チャンネルを読み込み中…")
                                    .tint(.white)
                                    .foregroundStyle(KotoTheme.textSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 200)
                            } else if filteredChannels.isEmpty {
                                ContentUnavailableView(
                                    "該当するチャンネルがありません",
                                    systemImage: "tv.slash",
                                    description: Text("フィルタ条件を変更するか、サーバーとの接続状態を確認してください。"),
                                )
                                .foregroundStyle(KotoTheme.textSecondary)
                                .frame(maxWidth: .infinity, minHeight: 200)
                            } else {
                                ForEach(groupedChannels, id: \.type) { group in
                                    sectionView(type: group.type, channels: group.channels, now: context.date)
                                }
                            }
                        }
                        .padding(.horizontal, horizontalPadding)
                        .padding(.top, 12)
                        .padding(.bottom, 28)
                    } header: {
                        VStack(spacing: 0) {
                            #if os(iOS)
                            if isSearchRevealed || !searchText.isEmpty {
                                KotoPullToSearchBar(
                                    prompt: "チャンネル・番組名で検索",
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
                                .padding(.top, 8)
                                .padding(.bottom, 6)
                                .transition(.move(edge: .top).combined(with: .opacity))
                            }
                            #endif

                            if !availableTypes.isEmpty {
                                KotoNetworkFilterBar(
                                    availableTypes: availableTypes,
                                    selectedType: $selectedType,
                                )
                                .padding(.horizontal, horizontalPadding)
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                                }
                            }
                        }
                        .background(KotoTheme.canvas)
                    }
                }
            }
            .refreshable {
                await appState.refreshChannels()
            }
            #if os(iOS)
            .pullToRevealSearch(
                isRevealed: $isSearchRevealed,
                isFocused: isSearchFocused,
                searchText: searchText,
            )
            #endif
            .background(KotoTheme.canvas.ignoresSafeArea())
        }
        #if os(iOS)
        .navigationTitle(isCompactWidth ? "" : "KotoTV")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #elseif os(macOS)
        .searchable(text: $searchText, prompt: "チャンネル・番組名で検索")
        #endif
        .toolbar {
            #if os(iOS)
            if isCompactWidth {
                ToolbarItem(placement: .principal) {
                    brandHeader
                }
            } else if appState.settings.isDemoMode {
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .topBarLeading) {
                        demoBadge
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        demoBadge
                    }
                }
            }
            #elseif os(macOS)
            ToolbarItem(placement: .navigation) {
                brandHeader
            }
            #else
            ToolbarItem(placement: .automatic) {
                brandHeader
            }
            #endif

            #if os(iOS)
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        isSearchRevealed = true
                    }
                    isSearchFocused = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("検索")

                if isCompactWidth {
                    layoutToggleButton
                }
            }
            #else
            ToolbarItemGroup(placement: .automatic) {
                Button {
                    Task { await appState.refreshChannels() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("チャンネル情報を更新")
            }
            #endif
        }
        .task {
            if appState.channels.isEmpty {
                await appState.refreshChannels()
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled {
                    await appState.refreshChannels()
                }
            }
        }
    }

    private var layoutToggleButton: some View {
        Button {
            withAnimation(.snappy) {
                appState.settings.preferChannelGrid.toggle()
            }
        } label: {
            Image(systemName: effectiveGridMode ? "list.bullet" : "square.grid.2x2")
        }
        .accessibilityLabel(
            effectiveGridMode ? String(localized: "リスト表示に切替") : String(localized: "グリッド表示に切替"),
        )
    }

    private var brandHeader: some View {
        HStack(spacing: 8) {
            Text("KotoTV")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)

            if appState.settings.isDemoMode {
                demoBadge
            }
        }
    }

    private var demoBadge: some View {
        Text("DEMO")
            .font(.caption2.weight(.heavy).monospaced())
            .foregroundStyle(KotoTheme.signalBlue)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(KotoTheme.signalBlue.opacity(0.18), in: Capsule())
            .fixedSize()
    }
}

private extension ChannelListView {
    var recentStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("最近見たチャンネル")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(KotoTheme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(appState.recentChannels) { channel in
                        Button {
                            appState.startWatching(channel)
                        } label: {
                            RecentChannelChipView(channel: channel)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    func sectionView(type: ChannelType, channels: [Channel], now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if selectedType == nil {
                HStack(spacing: 6) {
                    Circle()
                        .fill(KotoTheme.badgeColor(for: type))
                        .frame(width: 7, height: 7)
                    Text(type.displayName)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KotoTheme.textSecondary)
                    Text("\(channels.count)局")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(KotoTheme.textTertiary)
                    Spacer()
                }
                .padding(.top, 4)
            }

            if !effectiveGridMode {
                LazyVStack(spacing: 0) {
                    ForEach(Array(channels.enumerated()), id: \.element.id) { index, channel in
                        Button {
                            appState.startWatching(channel)
                        } label: {
                            CompactChannelRowView(channel: channel, now: now)
                        }
                        .buttonStyle(.plain)

                        if index < channels.count - 1 {
                            Divider()
                                .overlay(KotoTheme.hairline)
                                .padding(.leading, 58)
                        }
                    }
                }
            } else {
                LazyVGrid(columns: gridColumns, spacing: isCompactWidth ? 10 : 14) {
                    ForEach(channels) { channel in
                        Button {
                            appState.startWatching(channel)
                        } label: {
                            ChannelCardView(channel: channel, now: now, compact: isCompactWidth)
                        }
                        #if os(tvOS)
                        .buttonStyle(.card)
                        #else
                        .buttonStyle(.plain)
                        #endif
                    }
                }
            }
        }
    }

    func errorCard(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.title)
                .foregroundStyle(KotoTheme.warnAmber)
            Text("チャンネルを取得できませんでした")
                .font(.headline)
                .foregroundStyle(.white)
            Text(message)
                .font(.footnote)
                .foregroundStyle(KotoTheme.textSecondary)
                .multilineTextAlignment(.center)
            Button("再試行") {
                Task { await appState.refreshChannels() }
            }
            .buttonStyle(GlassPillButtonStyle(prominent: true))
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(KotoTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
