import Foundation
import Observation

enum TrackerError: LocalizedError {
    case notFound
    case queryFailed(Int)

    var errorDescription: String? {
        switch self {
        case .notFound: "opencode binary not found"
        case .queryFailed(let code): "opencode db exited with code \(code)"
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

        guard let opencodePath = findOpenCode() else {
            status = StatusInfo(
                isAvailable: false,
                lastRefresh: Date(),
                error: "opencode not found"
            )
            return
        }

        do {
            async let today = try queryTodayStats(opencodePath)
            async let models = try queryModelStats(opencodePath)
            async let week = try queryWeekStats(opencodePath)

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

// MARK: - Query execution

private func runQuery(_ opencodePath: String, _ query: String) async throws -> Data {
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

private func queryTodayStats(_ path: String) async throws -> TodayStats {
    let data = try await runQuery(path, todayQuery)
    let results = try JSONDecoder().decode([TodayStats].self, from: data)
    return results.first ?? TodayStats()
}

private func queryModelStats(_ path: String) async throws -> [ModelStats] {
    let data = try await runQuery(path, modelQuery)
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

private func queryWeekStats(_ path: String) async throws -> WeekStats {
    let data = try await runQuery(path, weekQuery)
    let results = try JSONDecoder().decode([WeekStats].self, from: data)
    return results.first ?? WeekStats()
}
