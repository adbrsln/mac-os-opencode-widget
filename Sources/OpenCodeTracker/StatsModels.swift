import Foundation

struct TodayStats: Codable {
    var sessionCount: Int = 0
    var totalCost: Double = 0
    var totalInput: Int = 0
    var totalOutput: Int = 0
    var totalCacheRead: Int = 0
    var totalCacheWrite: Int = 0

    enum CodingKeys: String, CodingKey {
        case sessionCount = "session_count"
        case totalCost = "total_cost"
        case totalInput = "total_input"
        case totalOutput = "total_output"
        case totalCacheRead = "total_cache_read"
        case totalCacheWrite = "total_cache_write"
    }
}

struct ModelInfo: Codable {
    var id: String
    var providerID: String
    var variant: String?

    init?(jsonString: String) {
        guard let data = jsonString.data(using: .utf8),
              let info = try? JSONDecoder().decode(ModelInfo.self, from: data)
        else { return nil }
        self = info
    }
}

struct ModelStats: Identifiable {
    var modelRaw: String?
    var modelInfo: ModelInfo?
    var sessionCount: Int = 0
    var totalCost: Double = 0
    var totalInput: Int = 0
    var totalOutput: Int = 0

    var id: String { modelInfo?.id ?? modelRaw ?? "unknown" }
    var displayName: String { modelInfo?.id ?? "unknown" }
}

extension ModelStats: Codable {
    enum CodingKeys: String, CodingKey {
        case modelRaw = "model"
        case sessionCount = "session_count"
        case totalCost = "total_cost"
        case totalInput = "total_input"
        case totalOutput = "total_output"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decodeIfPresent(String.self, forKey: .modelRaw)
        modelRaw = raw
        modelInfo = raw.flatMap { ModelInfo(jsonString: $0) }
        sessionCount = try container.decodeIfPresent(Int.self, forKey: .sessionCount) ?? 0
        totalCost = try container.decodeIfPresent(Double.self, forKey: .totalCost) ?? 0
        totalInput = try container.decodeIfPresent(Int.self, forKey: .totalInput) ?? 0
        totalOutput = try container.decodeIfPresent(Int.self, forKey: .totalOutput) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(modelRaw, forKey: .modelRaw)
        try container.encode(sessionCount, forKey: .sessionCount)
        try container.encode(totalCost, forKey: .totalCost)
        try container.encode(totalInput, forKey: .totalInput)
        try container.encode(totalOutput, forKey: .totalOutput)
    }
}

struct WeekStats: Codable {
    var sessionCount: Int = 0
    var totalCost: Double = 0
    var avgTokens: Double = 0

    enum CodingKeys: String, CodingKey {
        case sessionCount = "session_count"
        case totalCost = "total_cost"
        case avgTokens = "avg_tokens"
    }
}

struct StatusInfo {
    var isAvailable: Bool = false
    var lastRefresh: Date?
    var error: String?
}

enum AppDisplayFormat: String, CaseIterable {
    case compact = "Compact"
    case text = "Text"
    case costOnly = "Cost only"

    var userDefaultsKey: String { "displayFormat" }
}

func formatTokens(_ tokens: Int) -> String {
    if tokens >= 1_000_000 { return String(format: "%.1fM", Double(tokens) / 1_000_000) }
    if tokens >= 1_000 { return String(format: "%.1fK", Double(tokens) / 1_000) }
    return "\(tokens)"
}

func formatCost(_ cost: Double) -> String {
    String(format: "$%.2f", cost)
}

func formatTimeAgo(from date: Date) -> String {
    let interval = Int(Date().timeIntervalSince(date))
    if interval < 60 { return "just now" }
    if interval < 3600 { return "\(interval / 60)m ago" }
    return "\(interval / 3600)h ago"
}
