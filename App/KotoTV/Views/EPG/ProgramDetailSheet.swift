import KotoTVCore
import SwiftUI

struct ProgramDetailSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    let program: Program
    let channel: Channel?

    @State private var isScheduling = false
    @State private var scheduledSuccess = false
    @State private var errorMessage: String?
    @State private var showCancelConfirmation = false

    private var existingSchedule: RecordingSchedule? {
        appState.schedules.first { $0.programId == program.id && $0.status != .cancelled }
    }

    private var trimmedDescription: String? {
        guard let raw = program.description?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty
        else { return nil }
        return raw
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    heroHeader

                    VStack(alignment: .leading, spacing: 16) {
                        if !program.genres.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(program.genres, id: \.self) { genre in
                                        Text(genre)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(
                                                KotoTheme.genreAccent(genre).opacity(0.28),
                                                in: Capsule(),
                                            )
                                            .overlay(
                                                Capsule()
                                                    .strokeBorder(KotoTheme.genreAccent(genre).opacity(0.6), lineWidth: 1),
                                            )
                                    }
                                }
                            }
                        }

                        actionButtons

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(KotoTheme.warnAmber)
                        }

                        if let description = trimmedDescription {
                            Divider()
                                .overlay(KotoTheme.hairline)
                                .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 8) {
                                Text("番組内容")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(KotoTheme.textTertiary)

                                Text(description)
                                    .font(.body)
                                    .foregroundStyle(.white.opacity(0.88))
                                    .lineSpacing(5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, KotoTheme.Metrics.gutter)
                }
                .padding(.bottom, 28)
            }
            .ignoresSafeArea(edges: .top)
            .background(KotoTheme.canvas.ignoresSafeArea())
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if #available(iOS 26.0, macOS 26.0, tvOS 26.0, *) {
                        Button(role: .close) { dismiss() }
                    } else {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.body.weight(.bold))
                        }
                        .accessibilityLabel("閉じる")
                    }
                }
            }
            .tint(.white)
        }
        .confirmationDialog(
            "録画予約を取り消しますか？",
            isPresented: $showCancelConfirmation,
            titleVisibility: .visible,
        ) {
            if let existing = existingSchedule {
                Button("予約を取り消す", role: .destructive) {
                    cancelSchedule(existing)
                }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("「\(program.title)」の録画予約を削除します。")
        }
        #if os(iOS)
        .modifier(ProgramDetailPresentationModifier(isRegularWidth: horizontalSizeClass == .regular))
        #elseif os(macOS)
        .frame(minWidth: 520, minHeight: 520)
        #endif
    }

    private var heroHeader: some View {
        ZStack(alignment: .bottomLeading) {
            KotoStationBackdrop(type: channel?.type ?? .gr)

            LinearGradient(
                colors: [.clear, KotoTheme.canvas.opacity(0.65), KotoTheme.canvas],
                startPoint: .top,
                endPoint: .bottom,
            )

            // LIVE badge / remaining time / progress stay fresh while the sheet is open.
            TimelineView(.everyMinute) { context in
                heroInfo(now: context.date)
            }
        }
        .frame(minHeight: 192)
    }

    private func heroInfo(now: Date) -> some View {
        let isLive = program.isLive(at: now)
        let dateLabel = KotoTVFormatters.shortDate(program.startAt)
        let timeLabel = KotoTVFormatters.timeRange(start: program.startAt, end: program.endAt)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if isLive {
                    LiveDotBadge()
                }
                if let channel {
                    Text("\(channel.type.shortLabel) \(channel.displayChannelNumber) · \(channel.name)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
            }

            Text(program.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)

            HStack(spacing: 8) {
                Text(isLive ? timeLabel : String(localized: "\(dateLabel) \(timeLabel)（\(program.durationMinutes)分）"))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)

                Spacer(minLength: 4)

                if isLive {
                    let remaining = max(1, Int(ceil(program.endAt.timeIntervalSince(now) / 60)))
                    KotoRemainingTimeLabel(minutes: remaining)
                }
            }

            if isLive {
                KotoProgressBar(progress: program.progress(at: now))
            }
        }
        .padding(.horizontal, KotoTheme.Metrics.gutter)
        .padding(.top, 68)
        .padding(.bottom, 12)
    }

    private var actionButtons: some View {
        // "今すぐ視聴" / "今から録画" availability follows the clock while the sheet is open.
        TimelineView(.everyMinute) { context in
            actionButtons(now: context.date)
        }
    }

    private func actionButtons(now: Date) -> some View {
        let isLive = program.isLive(at: now)
        let canRecord = program.endAt > now && (program.isRecordable || program.startAt > now || isLive)
        let isRecordingNow = existingSchedule?.status == .recording

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if isLive, let channel {
                    Button {
                        dismiss()
                        appState.startWatching(channel)
                    } label: {
                        Label("今すぐ視聴", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlassPillButtonStyle(prominent: true))
                }

                if let existing = existingSchedule, existing.status != .recording {
                    Button(role: .destructive) {
                        showCancelConfirmation = true
                    } label: {
                        Label("予約を取り消す", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlassPillButtonStyle(prominent: false))
                } else if existingSchedule == nil, canRecord {
                    Button {
                        schedule()
                    } label: {
                        HStack(spacing: 8) {
                            if isScheduling {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(isLive ? .white : .black)
                            } else {
                                Image(systemName: scheduledSuccess ? "checkmark" : "record.circle")
                            }
                            Text(
                                scheduledSuccess
                                    ? String(localized: "予約しました")
                                    : (isLive ? String(localized: "今から録画") : String(localized: "録画予約")),
                            )
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlassPillButtonStyle(prominent: !isLive))
                    .disabled(isScheduling || scheduledSuccess)
                }
            }

            if isRecordingNow {
                HStack(spacing: 8) {
                    LiveDotBadge(label: String(localized: "録画中"))
                    Text("現在録画しています")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(KotoTheme.textSecondary)
                }
            }
        }
    }

    private func cancelSchedule(_ schedule: RecordingSchedule) {
        errorMessage = nil
        Task {
            do {
                try await appState.cancelSchedule(schedule)
                scheduledSuccess = false
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func schedule() {
        isScheduling = true
        errorMessage = nil
        Task {
            do {
                _ = try await appState.scheduleRecording(for: program)
                scheduledSuccess = true
            } catch {
                errorMessage = error.localizedDescription
            }
            isScheduling = false
        }
    }
}

#if os(iOS)
private struct ProgramDetailPresentationModifier: ViewModifier {
    let isRegularWidth: Bool

    func body(content: Content) -> some View {
        if isRegularWidth {
            if #available(iOS 18.0, *) {
                content
                    .presentationSizing(.form)
                    .presentationDragIndicator(.hidden)
                    .presentationBackground(KotoTheme.canvas)
            } else {
                content
                    .presentationDragIndicator(.hidden)
                    .presentationBackground(KotoTheme.canvas)
            }
        } else {
            content
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(KotoTheme.canvas)
        }
    }
}
#endif
