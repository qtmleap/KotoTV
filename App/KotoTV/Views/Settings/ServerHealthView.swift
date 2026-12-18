import KotoTVCore
import SwiftUI

struct ServerHealthView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if let health = appState.health {
                healthForm(health)
            } else if appState.isLoadingHealth {
                ProgressView("ヘルス情報を取得中…")
                    .tint(.white)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "ヘルス情報を取得できませんでした",
                    systemImage: "heart.slash",
                    description: Text(appState.healthError ?? String(localized: "サーバーに接続されていません。")),
                )
                .foregroundStyle(KotoTheme.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(KotoTheme.canvas.ignoresSafeArea())
        .tint(KotoTheme.signalBlue)
        .navigationTitle("サーバーヘルス")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KotoTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .task {
            await appState.refreshHealth()
        }
    }

    private func healthForm(_ health: HealthResponse) -> some View {
        Form {
            summarySection(health)
            storageSection(health.disk)
            subsystemsSection(health)
            if !health.tuners.devices.isEmpty {
                tunerDevicesSection(health.tuners)
            }
            diagnosticsSection
        }
        #if !os(tvOS)
        .scrollContentBackground(.hidden)
        #endif
        .kotoReadableScrollWidth()
        .refreshable {
            await appState.refreshHealth()
        }
        #if !os(iOS)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    Task { await appState.refreshHealth() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
        }
        #endif
    }

    private func summarySection(_ health: HealthResponse) -> some View {
        let level = health.overallLevel
        let color = KotoTheme.statusColor(for: level)

        return Section("概要") {
            HStack {
                Text("全体ステータス")
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(color).frame(width: 8, height: 8)
                    Text(level.displayName)
                        .foregroundStyle(color)
                }
            }

            HStack {
                Text("ホスト")
                Spacer()
                Text(appState.client.endpoint.displayHost)
                    .font(.body.monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
            }

            HStack {
                Text("チューナー")
                Spacer()
                Text(formattedTunerSummary(health.tuners))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
            }
        }
        .listRowBackground(KotoTheme.surface)
    }

    private func storageSection(_ disk: DiskStatus) -> some View {
        let usedBytes = max(0, disk.breakdown.total - disk.breakdown.free)

        return Section("ストレージ") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("使用容量")
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(KotoTVFormatters.byteCount(usedBytes)) / \(KotoTVFormatters.byteCount(disk.breakdown.total))")
                        .font(.body.monospacedDigit())
                        .foregroundStyle(KotoTheme.textSecondary)
                }

                KotoProgressBar(
                    progress: disk.breakdown.usedFraction,
                    tint: KotoTheme.statusColor(for: disk.status),
                    height: 6,
                )
            }
            .padding(.vertical, 2)

            HStack {
                Text("空き容量")
                Spacer()
                Text(KotoTVFormatters.byteCount(disk.breakdown.free))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
            }

            HStack {
                Text("録画データ")
                Spacer()
                Text(KotoTVFormatters.byteCount(disk.breakdown.recordings))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
            }
        }
        .listRowBackground(KotoTheme.surface)
    }

    private func subsystemsSection(_ health: HealthResponse) -> some View {
        Section("サブシステム") {
            subsystemRow(
                name: "mirakc",
                level: health.mirakc.status,
                detail: localizedDetail(subsystem: "mirakc", status: health.mirakc.status, rawDetail: health.mirakc.detail),
            )
            subsystemRow(
                name: "PostgreSQL",
                level: health.postgres.status,
                detail: localizedDetail(
                    subsystem: "PostgreSQL",
                    status: health.postgres.status,
                    rawDetail: health.postgres.detail,
                ),
            )
            subsystemRow(
                name: "FFmpeg",
                level: health.ffmpeg.status,
                detail: localizedDetail(subsystem: "FFmpeg", status: health.ffmpeg.status, rawDetail: health.ffmpeg.detail),
            )
            HStack {
                Text("ランタイム")
                Spacer()
                Text("\(health.runtime.name) \(health.runtime.version)")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
            }
        }
        .listRowBackground(KotoTheme.surface)
    }

    private func subsystemRow(name: String, level: HealthLevel, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name)
                    .foregroundStyle(.white)
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(KotoTheme.statusColor(for: level))
                        .frame(width: 7, height: 7)
                    Text(level.displayName)
                        .font(.body)
                        .foregroundStyle(KotoTheme.statusColor(for: level))
                }
            }
            if !detail.isEmpty {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(KotoTheme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 1)
    }

    private func tunerDevicesSection(_ tuners: TunersStatus) -> some View {
        Section("チューナーデバイス") {
            ForEach(tuners.devices) { device in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name)
                            .foregroundStyle(.white)
                        Text(device.types.joined(separator: " / "))
                            .font(.footnote.monospaced())
                            .foregroundStyle(KotoTheme.textSecondary)
                    }
                    Spacer()
                    Text(device.isFree ? String(localized: "空き") : String(localized: "使用中"))
                        .font(.body)
                        .foregroundStyle(device.isFree ? KotoTheme.okGreen : KotoTheme.warnAmber)
                }
            }
        }
        .listRowBackground(KotoTheme.surface)
    }

    private var diagnosticsSection: some View {
        Section("診断") {
            NavigationLink {
                SubsystemLogsView()
            } label: {
                Text("サブシステムログ")
            }
        }
        .listRowBackground(KotoTheme.surface)
    }

    private func formattedTunerSummary(_ tuners: TunersStatus) -> String {
        if !tuners.devices.isEmpty {
            let freeCount = tuners.devices.filter(\.isFree).count
            return String(localized: "空き \(freeCount) / \(tuners.devices.count)")
        }
        return tuners.status == .ok ? String(localized: "利用可能") : String(localized: "未検出")
    }

    private func localizedDetail(subsystem: String, status: HealthLevel, rawDetail: String) -> String {
        let raw = rawDetail.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = raw.lowercased()
        if lower.contains("unreachable") || lower.contains("econnrefused") || lower.contains("fetch failed") {
            return String(localized: "\(subsystem) に接続できません（起動状態を確認してください）")
        }
        if lower == "unknown" || lower.isEmpty {
            return status == .ok ? "" : String(localized: "状態を取得できません")
        }
        if lower == "ok" || lower == "connected" || lower == "healthy" {
            return ""
        }
        return raw
    }
}
