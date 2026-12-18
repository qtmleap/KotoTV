import KotoTVCore
import SwiftUI

/// Traditional Japanese 2D TV program guide (horizontal channels × vertical time axis)
/// with sticky channel headers and a sticky time axis.
///
/// Performance notes:
/// - This view's `body` never reads the scroll offset. `onScrollGeometryChange` only writes into
///   `EPGScrollOffsetStore`, which is observed exclusively by the small sticky overlays.
/// - Program cells live in `EPGProgramGridLayer` (`.equatable()`, keyed on the precomputed layout
///   revision + a minute tick), so neither scrolling nor unrelated updates rebuild them.
struct EPG2DGridView: View {
    let layout: EPGGridLayout
    let days: [EPGDayChoice]
    let availableTypes: [ChannelType]
    let horizontalPadding: CGFloat
    @Binding var dayOffset: Int
    @Binding var selectedType: ChannelType?
    let onSelectProgram: (Program) -> Void

    @State private var offsetStore = EPGScrollOffsetStore()
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var pendingScrollToNow = false

    private var metrics: EPGGridMetrics {
        layout.metrics
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                ZStack(alignment: .topLeading) {
                    // Program columns (re-evaluated at most once per minute or on data change)
                    TimelineView(.everyMinute) { context in
                        EPGProgramGridLayer(
                            layout: layout,
                            now: context.date,
                            onSelectProgram: onSelectProgram,
                        )
                        .equatable()
                    }
                    .padding(.leading, metrics.timeAxisWidth)
                    .padding(.top, metrics.headerHeight)

                    // Current time line
                    EPGNowLineOverlay(layout: layout)
                        .zIndex(1)

                    // Sticky left time axis
                    EPGTimeAxisOverlay(store: offsetStore, hourLabels: layout.hourLabels, metrics: metrics)
                        .zIndex(2)

                    // Sticky top channel header row
                    EPGChannelHeaderStrip(
                        store: offsetStore,
                        channels: layout.channels,
                        revision: layout.revision,
                        metrics: metrics,
                    )
                    .zIndex(3)

                    // Sticky top-left corner cell
                    EPGCornerOverlay(store: offsetStore, metrics: metrics)
                        .zIndex(4)
                }
                .frame(
                    width: layout.totalGridWidth,
                    height: metrics.headerHeight + layout.totalGridHeight,
                    alignment: .topLeading,
                )
            }
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: CGPoint.self) { geometry in
                CGPoint(
                    x: max(0, geometry.contentOffset.x + geometry.contentInsets.leading),
                    y: max(0, geometry.contentOffset.y + geometry.contentInsets.top),
                )
            } action: { [offsetStore] _, newOffset in
                offsetStore.update(newOffset)
            }
            .onChange(of: layout.revision) { _, _ in
                guard pendingScrollToNow, layout.dayOffset == 0 else { return }
                pendingScrollToNow = false
                scrollToNow()
            }
            .onChange(of: dayOffset) { _, newValue in
                if newValue != 0 { pendingScrollToNow = false }
            }
            .background(KotoTheme.canvas)
        }
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            KotoNetworkFilterBar(availableTypes: availableTypes, selectedType: $selectedType)
                .padding(.horizontal, horizontalPadding)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(KotoTheme.hairline).frame(height: 1)
                }

            HStack(spacing: 12) {
                EPGDateMenuButton(days: days, dayOffset: $dayOffset)
                Spacer(minLength: 8)
                Button {
                    if dayOffset != 0 {
                        dayOffset = 0
                        // Scroll once today's programs have been laid out.
                        pendingScrollToNow = true
                    }
                    scrollToNow()
                } label: {
                    Text("今へ移動")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KotoTheme.signalBlue)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, horizontalPadding)
            .background(KotoTheme.surface.opacity(0.55))
            .overlay(alignment: .bottom) {
                Rectangle().fill(KotoTheme.hairline).frame(height: 1)
            }
        }
    }

    private func scrollToNow() {
        scrollPosition.scrollTo(y: max(0, (layout.nowOffsetY(at: .now) ?? 0) - 48))
    }
}
