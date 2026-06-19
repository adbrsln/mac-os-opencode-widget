import Foundation
import Observation

enum TrackerError: LocalizedError {
    case notFound
    case queryFailed(Int)
    case dbNotFound(String)
    case customPathNotSet

    var errorDescription: String? {
        switch self {
        case .notFound: "opencode binary not found"
        case .queryFailed(let code): "query exited with code \(code)"
        case .dbNotFound(let path): "DB not found: \(path)"
        case .customPathNotSet: "No database path configured"
        }
    }
}

@Observable
class StatsProvider {
    var todayStats: TodayStats?
    var modelStats: [ModelStats] = []
    var weekStats: WeekStats?
    var status = StatusInfo()
    var isLoading = false

    private var pollingTask: Task<Void, Never>?

    var customDbPath: String {
        UserDefaults.standard.string(forKey: "customDbPath") ?? ""
    }

    var resolvedDbPath: String {
        let custom = customDbPath.trimmingCharacters(in: .whitespaces)
        if !custom.isEmpty { return custom }
        return NSString(string: "~/.local/share/opencode/opencode.db").expandingTildeInPath
    }

    var isCustomPath: Bool {
        !customDbPath.trimmingCharacters(in: .whitespaces).isEmpty
    }

    deinit {
        stopPolling()
    }

    func startPolling(interval: TimeInterval = 300) {
        pollingTask?.cancel()
        pollingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                await self.refresh()
            }
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }

        if isCustomPath {
            await refreshCustomPath()
        } else {
            await refreshDefaultPath()
        }
    }

    private func refreshDefaultPath() async {
        guard let opencodePath = findOpenCode() else {
            status = StatusInfo(
                isAvailable: false,
                lastRefresh: Date(),
                error: TrackerError.notFound.errorDescription
            )
            return
        }
        await runQueries { query in
            try await runOpenCodeQuery(opencodePath, query)
        }
    }

    private func refreshCustomPath() async {
        let dbPath = resolvedDbPath
        guard FileManager.default.fileExists(atPath: dbPath) else {
            status = StatusInfo(
                isAvailable: false,
                lastRefresh: Date(),
                error: TrackerError.dbNotFound(dbPath).errorDescription
            )
            return
        }
        await runQueries { query in
            try await runSqliteQuery(dbPath, query)
        }
    }

    private func runQueries(_ runner: @escaping (String) async throws -> Data) async {
        do {
            async let today = try queryTodayStats(runner)
            async let models = try queryModelStats(runner)
            async let week = try queryWeekStats(runner)

            todayStats = try await today
            modelStats = try await models
            weekStats = try await week

            status = StatusInfo(
                isAvailable: true,
                lastRefresh: Date(),
                error: nil
            )
        } catch {
            status = StatusInfo(
                isAvailable: false,
                lastRefresh: Date(),
                error: error.localizedDescription
            )
        }
    }
}

// MARK: - Binary discovery

private func findOpenCode() -> String? {
    if let envPath = ProcessInfo.processInfo.environment["OPENCODE_PATH"],
       FileManager.default.isExecutableFile(atPath: envPath) {
        return envPath
    }

    let paths = [
        "/opt/homebrew/bin/opencode",
        "/usr/local/bin/opencode",
    ]
    for path in paths {
        if FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
    }

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["which", "opencode"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let found = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let found, !found.isEmpty, FileManager.default.isExecutableFile(atPath: found) {
            return found
        }
    } catch {}

    return nil
}

// MARK: - Query runners

private func runOpenCodeQuery(_ opencodePath: String, _ query: String) async throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: opencodePath)
    process.arguments = ["db", query, "--format", "json"]

    let stdout = Pipe()
    let stderr = Pipe()
    process.standardOutput = stdout
    process.standardError = stderr

    try process.run()
    process.waitUntilExit()

    guard process.terminationStatus == 0 else {
        let _ = stderr.fileHandleForReading.readDataToEndOfFile()
        throw TrackerError.queryFailed(Int(process.terminationStatus))
    }

    return stdout.fileHandleForReading.readDataToEndOfFile()
}

private func runSqliteQuery(_ dbPath: String, _ query: String) async throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = ["-json", dbPath, query]

    let stdout = Pipe()
    let stderr = Pipe()
    process.standardOutput = stdout
    process.standardError = stderr

    try process.run()
    process.waitUntilExit()

    guard process.terminationStatus == 0 else {
        let _ = stderr.fileHandleForReading.readDataToEndOfFile()
        throw TrackerError.queryFailed(Int(process.terminationStatus))
    }

    return stdout.fileHandleForReading.readDataToEndOfFile()
}

// MARK: - Queries

private let todayQuery = """
SELECT
  COUNT(*) AS session_count,
  COALESCE(SUM(cost), 0) AS total_cost,
  COALESCE(SUM(tokens_input), 0) AS total_input,
  COALESCE(SUM(tokens_output), 0) AS total_output,
  COALESCE(SUM(tokens_cache_read), 0) AS total_cache_read,
  COALESCE(SUM(tokens_cache_write), 0) AS total_cache_write
FROM session
WHERE time_created >= (CAST(STRFTIME('%s', 'now', 'start of day') * 1000 AS INTEGER))
"""

private let weekQuery = """
SELECT
  COUNT(*) AS session_count,
  COALESCE(SUM(cost), 0) AS total_cost,
  COALESCE(AVG(tokens_input + tokens_output), 0) AS avg_tokens
FROM session
WHERE time_created >= (CAST(STRFTIME('%s', 'now', '-7 days', 'start of day') * 1000 AS INTEGER))
"""

private let modelQuery = """
SELECT
  model,
  COUNT(*) AS session_count,
  COALESCE(SUM(cost), 0) AS total_cost,
  COALESCE(SUM(tokens_input), 0) AS total_input,
  COALESCE(SUM(tokens_output), 0) AS total_output
FROM session
WHERE time_created >= (CAST(STRFTIME('%s', 'now', 'start of day') * 1000 AS INTEGER))
GROUP BY model
ORDER BY total_cost DESC
"""

private func queryTodayStats(_ runner: (String) async throws -> Data) async throws -> TodayStats {
    let data = try await runner(todayQuery)
    let results = try JSONDecoder().decode([TodayStats].self, from: data)
    return results.first ?? TodayStats()
}

private func queryModelStats(_ runner: (String) async throws -> Data) async throws -> [ModelStats] {
    let data = try await runner(modelQuery)
    let raw = try JSONDecoder().decode([ModelStats].self, from: data)
    return mergeModelStats(raw)
}

private func mergeModelStats(_ stats: [ModelStats]) -> [ModelStats] {
    var merged: [String: ModelStats] = [:]
    for stat in stats {
        let key = stat.id
        if var existing = merged[key] {
            existing.sessionCount += stat.sessionCount
            existing.totalCost += stat.totalCost
            existing.totalInput += stat.totalInput
            existing.totalOutput += stat.totalOutput
            merged[key] = existing
        } else {
            merged[key] = stat
        }
    }
    return merged.values.sorted { $0.totalCost > $1.totalCost }
}

private func queryWeekStats(_ runner: (String) async throws -> Data) async throws -> WeekStats {
    let data = try await runner(weekQuery)
    let results = try JSONDecoder().decode([WeekStats].self, from: data)
    return results.first ?? WeekStats()
}
