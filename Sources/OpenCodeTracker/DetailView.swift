import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DetailView: View {
    @Environment(StatsProvider.self) var stats

    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            Divider()
                .padding(.horizontal)

            if showSettings {
                TrackerSettingsView()
            } else if stats.isLoading && stats.todayStats == nil {
                loadingView
            } else if stats.status.isAvailable, let today = stats.todayStats {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        todaySection(today)
                        divider
                        weekSection(stats.weekStats)
                        divider
                        modelsSection(stats.modelStats)
                        divider
                        footerView
                    }
                    .padding(.horizontal)
                }
            } else {
                errorView
            }
        }
        .frame(width: 340)
        .frame(minHeight: 200, maxHeight: 650)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text(showSettings ? "Settings" : "OpenCode Tracker")
                .font(.headline)

            Spacer()

            Button {
                Task { await stats.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .disabled(stats.isLoading)
            .help("Refresh now")

            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: showSettings ? "xmark" : "gearshape")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .help(showSettings ? "Close settings" : "Settings")
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    // MARK: - Loading

    private var loadingView: some View {
        HStack {
            Spacer()
            ProgressView()
                .controlSize(.small)
            Spacer()
        }
        .padding(.vertical, 40)
    }

    // MARK: - Error

    private var errorView: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(.orange)

            if let error = stats.status.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button("Retry") {
                Task { await stats.refresh() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }

    // MARK: - Today

    private func todaySection(_ today: TodayStats) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Today")

            StatRow(label: "Sessions", value: "\(today.sessionCount)")
            StatRow(label: "Input", value: formatTokens(today.totalInput) + " tok")
            StatRow(label: "Output", value: formatTokens(today.totalOutput) + " tok")
            StatRow(label: "Cache read", value: formatTokens(today.totalCacheRead) + " tok")
            StatRow(
                label: "Cost",
                value: formatCost(today.totalCost),
                valueColor: today.totalCost > 0 ? Color.accentColor : .secondary
            )
        }
        .padding(.vertical, 8)
    }

    // MARK: - Week

    private func weekSection(_ week: WeekStats?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("This Week")

            if let week {
                StatRow(label: "Sessions", value: "\(week.sessionCount)")
                StatRow(label: "Total cost", value: formatCost(week.totalCost))
                StatRow(label: "Avg / session", value: formatTokens(Int(week.avgTokens)) + " tok")
            } else {
                Text("No data")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - Models

    private func modelsSection(_ models: [ModelStats]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Models")

            if models.isEmpty {
                Text("No sessions today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                let maxCost = models.map(\.totalCost).max() ?? 1

                ForEach(models) { model in
                    HStack(spacing: 8) {
                        Text(model.displayName)
                            .font(.caption)
                            .lineLimit(1)
                            .frame(width: 144, alignment: .leading)

                        barView(
                            fraction: maxCost > 0 ? model.totalCost / maxCost : 0,
                            label: "\(model.sessionCount) msg",
                            cost: formatCost(model.totalCost)
                        )
                    }
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func barView(fraction: Double, label: String, cost: String) -> some View {
        HStack(spacing: 4) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.quaternary)
                    .frame(height: 12)

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.accentColor)
                    .frame(width: max(CGFloat(fraction) * 120, 4), height: 12)
            }
            .frame(width: 120)

            Text("\(label) / \(cost)")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Footer

    private var footerView: some View {
        HStack {
            if let lastRefresh = stats.status.lastRefresh {
                Text("Refreshed \(formatTimeAgo(from: lastRefresh))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            Button("Refresh") {
                Task { await stats.refresh() }
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(Color.accentColor)
        }
        .padding(.vertical, 8)
    }

    // MARK: - Shared views

    private var divider: some View {
        Divider()
            .padding(.vertical, 2)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
    }
}

// MARK: - Settings content

struct TrackerSettingsView: View {
    @Environment(StatsProvider.self) var stats

    @AppStorage("displayFormat") private var displayFormat: String = AppDisplayFormat.costOnly.rawValue
    @AppStorage("refreshInterval") private var refreshInterval: Int = 300
    @AppStorage("customDbPath") private var customDbPath: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Menu bar format")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("", selection: $displayFormat) {
                    ForEach(AppDisplayFormat.allCases, id: \.rawValue) { format in
                        Text(format.rawValue).tag(format.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Refresh interval")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("", selection: $refreshInterval) {
                    Text("1m").tag(60)
                    Text("5m").tag(300)
                    Text("15m").tag(900)
                    Text("30m").tag(1800)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Database path")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                TextField("", text: $customDbPath, prompt: defaultPathPrompt)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11, design: .monospaced))
                    .autocorrectionDisabled()

                HStack(spacing: 8) {
                    Button("Browse...") {
                        browseForDb()
                    }
                    .controlSize(.small)

                    if !customDbPath.trimmingCharacters(in: .whitespaces).isEmpty {
                        Button("Reset default") {
                            customDbPath = ""
                            Task { await stats.refresh() }
                        }
                        .controlSize(.small)
                    }
                }
            }
            .onChange(of: customDbPath) { _, _ in
                Task { await stats.refresh() }
            }

            Spacer()
        }
        .padding(12)
    }

    private var defaultPathPrompt: Text {
        let defaultPath = NSString(string: "~/.local/share/opencode/opencode.db").expandingTildeInPath
        return Text("Default: \(defaultPath)")
    }

    private func browseForDb() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.database, .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Select OpenCode Database"
        panel.message = "Choose an opencode.db file"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        customDbPath = url.path
        Task { await stats.refresh() }
    }
}

// MARK: - Stat row

struct StatRow: View {
    let label: String
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 84, alignment: .leading)

            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(valueColor)
        }
    }
}
