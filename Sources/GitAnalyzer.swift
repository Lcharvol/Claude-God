// GitAnalyzer.swift
// Parses git log output to extract commit data for ROI analysis

import Foundation

// MARK: - Data models

struct GitCommit {
    let hash: String
    let date: Date
    let message: String
    let linesAdded: Int
    let linesDeleted: Int
    let projectPath: String

    var totalLinesChanged: Int { linesAdded + linesDeleted }
}

struct ProjectROI: Identifiable {
    let id = UUID()
    let projectName: String
    let totalCost: Double
    let assistedCommits: Int
    let totalLinesChanged: Int
    let costPerCommit: Double
    let costPerLine: Double
    let modelBreakdown: [(model: String, cost: Double, commits: Int)]
}

struct ROIStats {
    let period: Int
    let totalCost: Double
    let totalAssistedCommits: Int
    let totalLinesChanged: Int
    let costPerCommit: Double
    let costPerLine: Double
    let byProject: [ProjectROI]
    let dailyTrend: [(date: Date, cost: Double, commits: Int)]
    let byModel: [(model: String, cost: Double, avgCostPerCommit: Double)]

    static let empty = ROIStats(
        period: 30, totalCost: 0, totalAssistedCommits: 0,
        totalLinesChanged: 0, costPerCommit: 0, costPerLine: 0,
        byProject: [], dailyTrend: [], byModel: []
    )
}

// MARK: - Git analyzer

enum GitAnalyzer {

    /// Check if git is available on the system
    static func isGitAvailable() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = ["git"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// Shortest user.name used as an author pattern; shorter names match too many people.
    private static let minimumAuthorNameLength = 6

    /// Patterns identifying the user's commits: configured emails and names, repo and global.
    /// Names are included because the same person commits under several emails
    /// (work, personal, GitHub squash merges), while the name usually stays the same.
    static func authorPatterns(in repoPath: String) -> [String] {
        let emails = ["user.email", "--global user.email"].compactMap { gitConfigValue($0, in: repoPath) }
        let names = ["user.name", "--global user.name"]
            .compactMap { gitConfigValue($0, in: repoPath) }
            .filter { $0.count >= minimumAuthorNameLength }
        return Array(Set(emails + names)).sorted()
    }

    /// Value of a git config key ("user.email", or "--global user.email") as seen from a repo
    private static func gitConfigValue(_ key: String, in repoPath: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", repoPath, "config"] + key.split(separator: " ").map(String.init)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .flatMap { $0.isEmpty ? nil : $0 }
        } catch {
            print("[ClaudeGod] git config \(key) failed for \(repoPath): \(error)")
            return nil
        }
    }

    /// Convert a Claude projects directory name to an actual filesystem path
    /// e.g. "-Users-lucascharvolin-Projects-BeeTime" -> "/Users/lucascharvolin/Projects/BeeTime"
    /// Handles hyphens in real directory names by greedily matching existing paths.
    static func actualPath(from dirName: String) -> String? {
        let cleaned = dirName.hasPrefix("-") ? String(dirName.dropFirst()) : dirName
        let parts = cleaned.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard !parts.isEmpty else { return nil }

        let fm = FileManager.default
        return resolvePathParts(parts, currentPath: "", fm: fm)
    }

    /// Recursively resolve path segments, joining with "-" when a directory contains hyphens
    private static func resolvePathParts(_ parts: [String], currentPath: String, fm: FileManager) -> String? {
        guard !parts.isEmpty else {
            return currentPath.isEmpty ? nil : currentPath
        }

        // Try joining progressively more segments with hyphens
        for endIdx in (1...parts.count) {
            let candidate = parts[0..<endIdx].joined(separator: "-")
            let fullPath = currentPath + "/" + candidate
            let remaining = Array(parts[endIdx...])

            if remaining.isEmpty {
                // Last segment — accept if path exists or as best effort
                if fm.fileExists(atPath: fullPath) { return fullPath }
            } else if fm.fileExists(atPath: fullPath) {
                // This segment exists as a directory, try to resolve the rest
                if let resolved = resolvePathParts(remaining, currentPath: fullPath, fm: fm) {
                    return resolved
                }
            }
        }

        // Fallback: simple replacement (won't match, but fileExists check downstream will filter)
        return nil
    }

    /// Find the git root for a given path (walks up to find .git)
    static func gitRoot(for path: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", path, "rev-parse", "--show-toplevel"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
    }

    /// Parse git log for a repository over the last N days
    static func commits(in repoPath: String, sinceDaysAgo days: Int = 30) -> [GitCommit] {
        let authors = authorPatterns(in: repoPath)
        guard !authors.isEmpty else {
            Log.warn("Could not get git user.email or user.name for \(repoPath)")
            return []
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = [
            "-C", repoPath, "log",
            "--all", // include worktree branches that aren't merged into HEAD yet
            "--fixed-strings" // emails and names contain regex metacharacters (".", "+")
        ] + authors.map { "--author=\($0)" } // repeated --author flags are OR-ed
        + [
            "--since=\(days) days ago",
            "--format=COMMIT_START%H|%aI|%s",
            "--numstat"
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return []
        }

        // Read pipe BEFORE waitUntilExit to avoid deadlock when output > pipe buffer (~64KB)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return [] }
        guard let output = String(data: data, encoding: .utf8), !output.isEmpty else { return [] }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]

        var commits: [GitCommit] = []
        var currentHash = ""
        var currentDate: Date?
        var currentMessage = ""
        var currentAdded = 0
        var currentDeleted = 0

        output.enumerateLines { line, _ in
            if line.hasPrefix("COMMIT_START") {
                // Save previous commit if exists
                if !currentHash.isEmpty, let date = currentDate {
                    commits.append(GitCommit(
                        hash: currentHash, date: date, message: currentMessage,
                        linesAdded: currentAdded, linesDeleted: currentDeleted,
                        projectPath: repoPath
                    ))
                }
                let content = String(line.dropFirst("COMMIT_START".count))
                let parts = content.split(separator: "|", maxSplits: 2)
                guard parts.count >= 2 else { return }
                currentHash = String(parts[0])
                currentDate = isoFormatter.date(from: String(parts[1]))
                currentMessage = parts.count >= 3 ? String(parts[2]) : ""
                currentAdded = 0
                currentDeleted = 0
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                // numstat line: "added\tdeleted\tfilename"
                let fields = line.split(separator: "\t")
                if fields.count >= 2 {
                    currentAdded += Int(fields[0]) ?? 0
                    currentDeleted += Int(fields[1]) ?? 0
                }
            }
        }
        // Don't forget last commit
        if !currentHash.isEmpty, let date = currentDate {
            commits.append(GitCommit(
                hash: currentHash, date: date, message: currentMessage,
                linesAdded: currentAdded, linesDeleted: currentDeleted,
                projectPath: repoPath
            ))
        }

        return commits
    }

    /// Map each Claude projects directory name to the main repository root of the path it encodes.
    /// Directories that don't resolve to an existing path or aren't in a git repo are omitted.
    static func gitRootsByDirectory() -> [String: String] {
        let fm = FileManager.default
        guard let projectDirs = try? fm.contentsOfDirectory(
            at: SessionAnalyzer.projectsDir,
            includingPropertiesForKeys: nil
        ) else {
            print("[ClaudeGod] Could not list \(SessionAnalyzer.projectsDir.path) for git roots")
            return [:]
        }

        let pairs = projectDirs.compactMap { projectDir -> (String, String)? in
            let dirName = projectDir.lastPathComponent
            let candidate = recordedWorkingDirectory(in: projectDir) ?? actualPath(from: dirName)
            guard let path = candidate.flatMap({ existingPath(for: $0, fm: fm) }),
                  let root = repositoryRoot(for: path)
            else { return nil }
            return (dirName, root)
        }
        return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
    }

    private static let worktreesMarker = "/.claude/worktrees/"
    private static let cwdHeadBytes = 64 * 1024

    /// The working directory Claude Code recorded in a session file of this project directory.
    /// The encoded directory name can't be decoded reliably: "/" and "." both become "-",
    /// so "/repo/.claude/worktrees/x" turns into "-repo--claude-worktrees-x".
    static func recordedWorkingDirectory(in projectDir: URL) -> String? {
        let fm = FileManager.default
        guard let sessionFile = (try? fm.contentsOfDirectory(at: projectDir, includingPropertiesForKeys: nil))?
            .first(where: { $0.pathExtension == "jsonl" }),
              let handle = try? FileHandle(forReadingFrom: sessionFile)
        else { return nil }
        defer { try? handle.close() }
        let head = handle.readData(ofLength: cwdHeadBytes)
        return String(data: head, encoding: .utf8).flatMap(workingDirectory(inJSONL:))
    }

    /// First `"cwd"` value found in JSONL text.
    static func workingDirectory(inJSONL text: String) -> String? {
        guard let match = text.range(of: #""cwd":"[^"]+""#, options: .regularExpression) else { return nil }
        return String(text[match])
            .dropFirst(#""cwd":""#.count)
            .dropLast()
            .replacingOccurrences(of: #"\/"#, with: "/")
    }

    /// The path itself if it exists; for a removed Claude Code worktree, the repository it belonged to.
    static func existingPath(for path: String, fm: FileManager) -> String? {
        if fm.fileExists(atPath: path) { return path }
        guard let marker = path.range(of: worktreesMarker) else { return nil }
        let parent = String(path[..<marker.lowerBound])
        return fm.fileExists(atPath: parent) ? parent : nil
    }

    /// Root of the main working tree, so every worktree of a repository shares one root
    /// (`--show-toplevel` would return each worktree's own directory).
    static func repositoryRoot(for path: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let commonDir = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                  !commonDir.isEmpty
            else { return nil }
            let commonURL = URL(fileURLWithPath: commonDir)
            // Non-standard layouts (bare repos, submodules) fall back to the worktree's top level
            return commonURL.lastPathComponent == ".git"
                ? commonURL.deletingLastPathComponent().standardizedFileURL.path
                : gitRoot(for: path)
        } catch {
            print("[ClaudeGod] git rev-parse failed for \(path): \(error)")
            return nil
        }
    }

    /// Fetch commits from each distinct git root
    static func commits(inRoots roots: Set<String>, sinceDaysAgo days: Int = 30) -> [GitCommit] {
        roots.flatMap { uniqueCommits(commits(in: $0, sinceDaysAgo: days)) }
    }

    /// Drop rebased/cherry-picked copies, which `--all` lists once per branch.
    /// They keep the author date and subject but get a new hash.
    static func uniqueCommits(_ commits: [GitCommit]) -> [GitCommit] {
        let groups = Dictionary(grouping: commits) { "\($0.projectPath)|\($0.date.timeIntervalSince1970)|\($0.message)" }
        return groups.values.compactMap(\.first).sorted { $0.date > $1.date }
    }

    /// Fetch commits from all known Claude project directories
    static func allCommits(sinceDaysAgo days: Int = 30) -> [GitCommit] {
        commits(inRoots: Set(gitRootsByDirectory().values), sinceDaysAgo: days)
    }
}
