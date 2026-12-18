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
    @Environment(\.scenePhase) private var scenePhase

    private var effectiveGridMode: Bool {
        #if os(tvOS) || os(macOS)
        true
        #else
        horizontalSizeClass == .regular ? true : appState.settings.preferChannelGrid
        #endif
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
        let snapshot = ChannelListSnapshot(
            channels: appState.channels,
            selectedType: selectedType,
            searchText: searchText,
        )
        let recent = appState.recentChannels
        return channelScroll(snapshot: snapshot, recent: recent)
            #if os(iOS)
            .navigationTitle(isCompactWidth ? "" : "KotoTV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            #elseif os(macOS)
            .searchable(text: $searchText, prompt: "チャンネル・番組名で検索")
            #endif
            .toolbar { toolbarContent }
            .task(id: isPollingActive) {
                if appState.channels.isEmpty {
                    await appState.refreshChannels()
                }
                guard isPollingActive else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: ChannelListSnapshot.nextRefreshDelay(channels: appState.channels))
                    if !Task.isCancelled {
                        await appState.refreshChannels(silent: true)
                    }
                }
            }
    }

    /// Poll only while the app is foregrounded and no live player is covering this tab.
    private var isPollingActive: Bool {
        scenePhase == .active && appState.activeLiveChannel == nil
    }

    private func channelScroll(snapshot: ChannelListSnapshot, recent: [Channel]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if recent.count >= 3 && searchText.isEmpty {
                            recentStrip(recent)
                        }

                        if let error = appState.channelsError, appState.channels.isEmpty {
                            errorCard(error)
                        } else if appState.isLoadingChannels && appState.channels.isEmpty {
                            ProgressView("チャンネルを読み込み中…")
                                .tint(.white)
                                .foregroundStyle(KotoTheme.textSecondary)
                                .frame(maxWidth: .infinity, minHeight: 200)
                        } else if snapshot.filtered.isEmpty {
                            ContentUnavailableView(
                                "該当するチャンネルがありません",
                                systemImage: "tv.slash",
                                description: Text("フィルタ条件を変更するか、サーバーとの接続状態を確認してください。"),
                            )
                            .foregroundStyle(KotoTheme.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 200)
                        } else {
                            ForEach(snapshot.grouped, id: \.type) { group in
                                sectionView(type: group.type, channels: group.channels)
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

                        if !snapshot.availableTypes.isEmpty {
                            KotoNetworkFilterBar(
                                availableTypes: snapshot.availableTypes,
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

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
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
    func recentStrip(_ recent: [Channel]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("最近見たチャンネル")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(KotoTheme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(recent) { channel in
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

    func sectionView(type: ChannelType, channels: [Channel]) -> some View {
        let lastId = channels.last?.id
        return VStack(alignment: .leading, spacing: 8) {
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
                    ForEach(channels) { channel in
                        Button {
                            appState.startWatching(channel)
                        } label: {
                            CompactChannelRowView(channel: channel)
                        }
                        .buttonStyle(.plain)

                        if channel.id != lastId {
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
                            ChannelCardView(channel: channel, compact: isCompactWidth)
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
