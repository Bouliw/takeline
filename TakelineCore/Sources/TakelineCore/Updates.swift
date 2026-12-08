import Foundation

/// Whether a newer Takeline is published on GitHub, and whether to say so.
///
/// The answer from GitHub is trusted for one thing only: the version number in the release's tag, kept when it is
/// plain digits and dots. The page the user is sent to is always built here from that number, on github.com.
public enum UpdateCheck {
    /// GitHub's latest published release (drafts and pre-releases are never returned).
    public static let latestRelease = URL(string: "https://api.github.com/repos/Bouliw/takeline/releases/latest")!
    public static let releasesPage = "https://github.com/Bouliw/takeline/releases"
    /// Automatic checks happen at most once a day.
    public static let interval: TimeInterval = 86_400
    /// The answer is a few kilobytes; anything much larger is not read.
    public static let maxAnswer = 512 * 1024

    /// "0.2.0" from the tag "v0.2.0" or "0.2.0"; nil for anything that is not one to four numbers.
    public static func version(fromTag tag: String) -> String? {
        let number = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let parts = number.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count),
              parts.allSatisfy({ part in (1...6).contains(part.utf8.count) && part.utf8.allSatisfy { (48...57).contains($0) } })
        else { return nil }
        return number
    }

    /// The version of the release GitHub answered with, or nil when the answer is not a published release.
    public static func version(fromRelease data: Data) -> String? {
        guard data.count <= maxAnswer,
              let release = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              release["draft"] as? Bool != true, release["prerelease"] as? Bool != true,
              let tag = release["tag_name"] as? String
        else { return nil }
        return version(fromTag: tag)
    }

    /// Whether `version` comes after `current`, number by number ("0.10.0" after "0.9.1"; "1.0" equals "1.0.0").
    public static func isNewer(_ version: String, than current: String) -> Bool {
        let new = version.split(separator: ".").map { Int($0) ?? 0 }
        let old = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(new.count, old.count) {
            let a = i < new.count ? new[i] : 0
            let b = i < old.count ? old[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    /// The release page of `version`, or nil when it is not a plain version number.
    public static func page(for version: String) -> URL? {
        guard let number = self.version(fromTag: version) else { return nil }
        return URL(string: "\(releasesPage)/tag/v\(number)")
    }

    /// Whether an automatic check is due: never done, a day old, or the clock went back.
    public static func isDue(lastCheck: Date?, now: Date = Date()) -> Bool {
        guard let lastCheck else { return true }
        let elapsed = now.timeIntervalSince(lastCheck)
        return elapsed >= interval || elapsed < 0
    }

    /// Whether an automatic check should show `latest`: newer than this copy, and not already shown once.
    /// A check asked for from the menu always shows what it finds.
    public static func shouldAnnounce(_ latest: String, current: String, alreadyAnnounced: String?) -> Bool {
        isNewer(latest, than: current) && latest != alreadyAnnounced
    }
}
