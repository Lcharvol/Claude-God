// UpdateChecker.swift
// Checks GitHub releases for updates and provides install functionality

import Foundation
import AppKit

class UpdateChecker: ObservableObject {

    @Published var updateAvailable = false
    @Published var latestVersion = ""
    @Published var downloadURL: URL?

    static let currentVersion: String = Bundle.main.object(
        forInfoDictionaryKey: "CFBundleShortVersionString"
    ) as? String ?? "1.0.0"

    /// How often a long-running app re-checks for a release on its own.
    static let periodicCheckInterval: TimeInterval = 6 * 60 * 60
    /// Minimum gap between two checks, so opening the popover repeatedly doesn't
    /// hit the unauthenticated GitHub API (60 requests/hour per IP) every time.
    static let minimumCheckInterval: TimeInterval = 60 * 60

    /// When the last check was started. Main thread only.
    private var lastCheckStartedAt: Date?

    /// Whether a check is due, given when the last one started.
    static func isCheckDue(lastCheckStartedAt: Date?, now: Date, minimumInterval: TimeInterval) -> Bool {
        lastCheckStartedAt.map { now.timeIntervalSince($0) >= minimumInterval } ?? true
    }

    /// Checks for a release unless one was checked recently. Call on the main thread.
    func checkIfDue(now: Date = Date()) {
        guard Self.isCheckDue(lastCheckStartedAt: lastCheckStartedAt, now: now, minimumInterval: Self.minimumCheckInterval) else { return }
        check(now: now)
    }

    /// Checks for a release unconditionally. Call on the main thread.
    func check(now: Date = Date()) {
        guard let url = URL(string: "https://api.github.com/repos/Lcharvol/Claude-God/releases/latest") else { return }
        lastCheckStartedAt = now

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        NetworkSession.uncached.dataTask(with: request) { [weak self] data, _, error in
            guard let data = data, error == nil else {
                print("[ClaudeGod] Update check failed: \(error?.localizedDescription ?? "no data")")
                return
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String,
                  let assets = json["assets"] as? [[String: Any]] else {
                print("[ClaudeGod] Update check: unexpected response from GitHub releases API")
                return
            }

            let remoteVersion = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName

            DispatchQueue.main.async {
                guard Self.isNewer(remote: remoteVersion, current: Self.currentVersion) else { return }

                self?.latestVersion = remoteVersion
                self?.updateAvailable = true

                if let dmgAsset = assets.first(where: { ($0["name"] as? String)?.hasSuffix(".dmg") == true }),
                   let urlString = dmgAsset["browser_download_url"] as? String {
                    self?.downloadURL = URL(string: urlString)
                }
            }
        }.resume()
    }

    func install() {
        guard let url = downloadURL else { return }
        NSWorkspace.shared.open(url)
    }

    static func isNewer(remote: String, current: String) -> Bool {
        let r = remote.split(separator: ".").compactMap { Int($0) }
        let c = current.split(separator: ".").compactMap { Int($0) }
        for i in 0..<max(r.count, c.count) {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv > cv { return true }
            if rv < cv { return false }
        }
        return false
    }
}
