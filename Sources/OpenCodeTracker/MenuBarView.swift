import SwiftUI

struct MenuBarView: View {
    @Environment(StatsProvider.self) var stats

    @AppStorage("displayFormat") private var displayFormat: String = AppDisplayFormat.costOnly.rawValue

    var body: some View {
        let format = AppDisplayFormat(rawValue: displayFormat) ?? .costOnly

        Group {
            if !stats.status.isAvailable {
                errorLabel
            } else {
                statsLabel(format: format)
            }
        }
    }

    @ViewBuilder
    private var errorLabel: some View {
        if let error = stats.status.error {
            if error == "opencode not found" {
                Text("OC ?")
                    .foregroundStyle(.secondary)
            } else {
                Text("OC !")
                    .foregroundStyle(.orange)
            }
        } else {
            Text("OC")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func statsLabel(format: AppDisplayFormat) -> some View {
        let today = stats.todayStats

        switch format {
        case .compact:
            let sessions = today?.sessionCount ?? 0
            let tokens = today.map { formatTokens($0.totalInput + $0.totalOutput) } ?? "0"
            let cost = today.map { formatCost($0.totalCost) } ?? "$0.00"
            Text("\(sessions) / \(tokens) / \(cost)")
                .font(.system(size: 12, weight: .medium, design: .monospaced))

        case .text:
            let sessions = today?.sessionCount ?? 0
            let cost = today.map { formatCost($0.totalCost) } ?? "$0.00"
            Text("\(sessions) sessions · \(cost)")
                .font(.system(size: 12, weight: .medium))

        case .costOnly:
            let cost = today.map { formatCost($0.totalCost) } ?? "$0.00"
            Text(cost)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
        }
    }
}
