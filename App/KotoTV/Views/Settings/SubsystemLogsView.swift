import KotoTVCore
import SwiftUI

/// Dedicated subsystem log viewer with timestamps, level coloring, deduplication, and ShareLink export.
struct SubsystemLogsView: View {
    @Environment(AppState.self) private var appState

    @State private var selectedSubsystem: LogSubsystem = .mirakc
    @State private var logLines: [LogLine] = []
    @State private var collapsedEntries: [CollapsedEntry] = []
    @State private var exportText = ""
    @State private var isLoadingLogs = false
    @State private var loadError: String?

    private struct CollapsedEntry: Identifiable {
        let id: String
        let ts: String
        let level: String
        let message: String
        let count: Int
    }

    private static func collapse(_ lines: [LogLine]) -> [CollapsedEntry] {
        var result: [CollapsedEntry] = []
        for line in lines.suffix(60) {
            if let last = result.last, last.level == line.level, last.message == line.message {
                result[result.count - 1] = CollapsedEntry(
                    id: last.id,
                    ts: line.ts,
                    level: last.level,
                    message: last.message,
                    count: last.count + 1,
                )
            } else {
                result.append(
                    CollapsedEntry(id: line.id, ts: line.ts, level: line.level, message: line.message, count: 1),
                )
            }
        }
        return result
    }

    private func makeExportText(_ entries: [CollapsedEntry]) -> String {
        entries.map { entry in
            let suffix = entry.count > 1 ? " (×\(entry.count))" : ""
            return "[\(shortTimestamp(entry.ts))] [\(entry.level.uppercased())] \(entry.message)\(suffix)"
        }
        .joined(separator: "\n")
    }

    private func applyLogLines(_ lines: [LogLine]) {
        logLines = lines
        let entries = Self.collapse(lines)
        collapsedEntries = entries
        exportText = makeExportText(entries)
    }

    var body: some View {
        List {
            Section {
                Picker("サブシステム", selection: $selectedSubsystem) {
                    ForEach(LogSubsystem.allCases) { subsystem in
                        Text(subsystem.displayName).tag(subsystem)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            }

            if isLoadingLogs && logLines.isEmpty {
                Section {
                    HStack {
                        Spacer()
                        ProgressView("ログを読み込み中…")
                            .tint(.white)
                            .foregroundStyle(KotoTheme.textSecondary)
                        Spacer()
                    }
                    .padding(.vertical, 32)
                }
                .listRowBackground(Color.clear)
            } else if let loadError {
                Section {
                    VStack(spacing: 10) {
                        Text("ログを取得できませんでした")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(loadError)
                            .font(.footnote)
                            .foregroundStyle(KotoTheme.warnAmber)
                            .multilineTextAlignment(.center)
                        Button("再読み込み") {
                            Task { await loadLogs() }
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
                .listRowBackground(KotoTheme.surface)
            } else if collapsedEntries.isEmpty {
                Section {
                    ContentUnavailableView(
                        "ログ出力はありません",
                        systemImage: "doc.text",
                        description: Text("\(selectedSubsystem.displayName) の直近ログはありません。"),
                    )
                    .foregroundStyle(KotoTheme.textSecondary)
                }
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(collapsedEntries) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(entry.level.uppercased())
                                    .font(.caption2.weight(.bold).monospaced())
                                    .foregroundStyle(levelColor(entry.level))
                                Text(shortTimestamp(entry.ts))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(KotoTheme.textTertiary)
                                Spacer()
                                if entry.count > 1 {
                                    Text("×\(entry.count)")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(KotoTheme.textSecondary)
                                }
                            }

                            Text(entry.message)
                                .font(.footnote.monospaced())
                                .foregroundStyle(.white.opacity(0.92))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 2)
                        .listRowBackground(KotoTheme.surface)
                    }
                }
            }
        }
        #if !os(tvOS)
        .scrollContentBackground(.hidden)
        #endif
        .kotoReadableScrollWidth(maxWidth: KotoLayout.readableLogsMaxWidth)
        .background(KotoTheme.canvas.ignoresSafeArea())
        .navigationTitle("サブシステムログ")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .toolbar {
            if !collapsedEntries.isEmpty {
                ToolbarItem(placement: .automatic) {
                    ShareLink(item: exportText) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("ログを共有")
                }
            }
        }
        .task(id: selectedSubsystem) {
            await loadLogs()
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level.lowercased() {
            case "error", "fatal": KotoTheme.liveCrimson
            case "warn", "warning": KotoTheme.warnAmber
            default: KotoTheme.textTertiary
        }
    }

    private func shortTimestamp(_ ts: String) -> String {
        if let tIndex = ts.firstIndex(of: "T") {
            let afterT = ts[ts.index(after: tIndex)...]
            return String(afterT.prefix(8))
        }
        return String(ts.prefix(19))
    }

    private func loadLogs() async {
        isLoadingLogs = true
        loadError = nil
        defer { isLoadingLogs = false }
        do {
            let response = try await appState.client.fetchHealthLogs(subsystem: selectedSubsystem)
            applyLogLines(response.lines)
        } catch {
            applyLogLines([])
            loadError = error.localizedDescription
        }
    }
}
