import KotoTVCore
import SwiftUI

/// One channel row of the Timeline EPG mode (header + horizontally scrolling program cards).
///
/// Rows are recycled by the parent `LazyVStack` while scrolling vertically. A row only jumps to
/// its target program once per `jumpToken` (initial load / explicit time jump); a recycled row
/// restores the position the user left it at instead of being yanked back to the target.
struct EPGTimelineChannelRow: View {
    let column: EPGChannelColumnModel
    let isWatchingChannel: Bool
    let horizontalPadding: CGFloat
    let jumpToken: UUID
    let targetProgramId: String?
    let tracker: EPGTimelinePositionTracker
    let onWatch: () -> Void
    let onSelectProgram: (Program) -> Void

    /// Token this row instance last positioned for. Survives when SwiftUI keeps the row's state
    /// (its horizontal scroll offset is then intact too); resets when the row is rebuilt.
    @State private var positionedToken: UUID?

    private var channel: Channel {
        column.channel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                KotoChannelNumberBadge(channel: channel, size: .compact)

                Text(channel.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Spacer()

                Button(action: onWatch) {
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
                        ForEach(column.cells) { cell in
                            EPGProgramCardView(
                                program: cell.program,
                                isReserved: cell.isReserved,
                                isOnWatchedChannel: isWatchingChannel,
                            ) {
                                onSelectProgram(cell.program)
                            }
                            .id(cell.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 2)
                }
                .contentMargins(.horizontal, horizontalPadding, for: .scrollContent)
                .onScrollTargetVisibilityChange(idType: String.self, threshold: 0.5) { visibleIDs in
                    // Ignore reports from a freshly rebuilt row (offset 0) until it has positioned itself.
                    guard positionedToken == jumpToken else { return }
                    tracker.recordVisible(visibleIDs.first, for: channel.id)
                }
                .onAppear {
                    positionOnAppear(scrollProxy)
                }
                .onChange(of: jumpToken) { _, newToken in
                    positionedToken = newToken
                    tracker.markPositioned(channel.id, for: newToken)
                    guard let targetProgramId else { return }
                    withAnimation(.snappy) {
                        scrollProxy.scrollTo(targetProgramId, anchor: .leading)
                    }
                }
            }
        }
    }

    private func positionOnAppear(_ scrollProxy: ScrollViewProxy) {
        // Row re-appeared with its state (and scroll offset) intact: leave it exactly where it was.
        guard positionedToken != jumpToken else { return }
        positionedToken = jumpToken
        if tracker.isPositioned(channel.id, for: jumpToken) {
            // Rebuilt row: restore where the user left it (no forced jump to the target).
            let restoreId = tracker.lastVisibleProgramID(for: channel.id)
            if let restoreId, column.cells.contains(where: { $0.id == restoreId }) {
                scrollProxy.scrollTo(restoreId, anchor: .leading)
            }
            return
        }
        tracker.markPositioned(channel.id, for: jumpToken)
        if let targetProgramId {
            scrollProxy.scrollTo(targetProgramId, anchor: .leading)
        }
    }
}
