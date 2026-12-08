//
//  UpdateChecker.swift
//  Textream
//
//  Created by Fatih Kadir Akın on 9.02.2026.
//

import AppKit
import TakelineCore

/// Asks GitHub for the number of the latest Takeline release, and nothing is downloaded:
/// when a newer version is out, an alert offers its release page.
class UpdateChecker {
    static let shared = UpdateChecker()

    private enum Keys {
        static let checkedAt = "updateCheckedAt"
        static let announced = "updateAnnouncedVersion"
    }

    private enum Answer {
        case latest(String)
        case status(Int)
        case unreadable
        case failed(Error)
    }

    /// Its own session: no cookies or cache kept, and the whole exchange bounded in time.
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    private var checking = false

    private var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    /// Whether the prompter is in use: an alert now would cover it and could end up in a recording.
    private var isReading: Bool {
        let service = TextreamService.shared
        return service.launchedExternally || service.overlayController.isShowing || service.directorIsReading
    }

    /// The automatic check at launch: at most once a day, silent when nothing is new or GitHub can't be reached,
    /// each new version announced once, and never over a reading (the next launch tries again).
    func checkAtLaunch() {
        let defaults = UserDefaults.standard
        guard !checking, UpdateCheck.isDue(lastCheck: defaults.object(forKey: Keys.checkedAt) as? Date) else { return }
        checking = true
        Task {
            defer { checking = false }
            // Offline, or no readable answer: the next launch tries again.
            guard case .latest(let version) = await fetch() else { return }
            guard UpdateCheck.shouldAnnounce(version, current: currentVersion,
                                             alreadyAnnounced: defaults.string(forKey: Keys.announced)) else {
                defaults.set(Date(), forKey: Keys.checkedAt)
                return
            }
            guard !isReading else { return }
            defaults.set(Date(), forKey: Keys.checkedAt)
            defaults.set(version, forKey: Keys.announced)
            showUpdateAvailable(latestVersion: version)
        }
    }

    /// The check asked for from the menu: always says what it found.
    func checkNow() {
        guard !checking else { return }
        checking = true
        Task {
            defer { checking = false }
            switch await fetch() {
            case .latest(let version):
                UserDefaults.standard.set(Date(), forKey: Keys.checkedAt)
                if UpdateCheck.isNewer(version, than: currentVersion) {
                    UserDefaults.standard.set(version, forKey: Keys.announced)
                    showUpdateAvailable(latestVersion: version)
                } else {
                    showUpToDate()
                }
            case .status(let code):
                showError(String(localized: "GitHub answered with HTTP status \(code)."))
            case .unreadable:
                showError(String(localized: "Could not parse the release information."))
            case .failed(let error):
                showError(String(localized: "Could not check for updates.\n\(error.localizedDescription)"))
            }
        }
    }

    private func fetch() async -> Answer {
        var request = URLRequest(url: UpdateCheck.latestRelease)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (bytes, response) = try await session.bytes(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { return .status(code) }
            guard response.expectedContentLength <= Int64(UpdateCheck.maxAnswer) else { return .unreadable }
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count > UpdateCheck.maxAnswer { return .unreadable }  // never read a huge answer whole
            }
            guard let version = UpdateCheck.version(fromRelease: data) else { return .unreadable }
            return .latest(version)
        } catch {
            return .failed(error)
        }
    }

    // MARK: - Alerts

    private func showUpdateAvailable(latestVersion: String) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Update Available")
        alert.informativeText = String(localized: "Takeline \(latestVersion) is available. You are currently running \(currentVersion).")
        alert.alertStyle = .informational
        alert.addButton(withTitle: String(localized: "Download"))
        alert.addButton(withTitle: String(localized: "Later"))

        NSApp.activate()
        // The page is built from the version number, never taken from the answer.
        if alert.runModal() == .alertFirstButtonReturn, let page = UpdateCheck.page(for: latestVersion) {
            NSWorkspace.shared.open(page)
        }
    }

    private func showUpToDate() {
        let alert = NSAlert()
        alert.messageText = String(localized: "You're Up to Date")
        alert.informativeText = String(localized: "Takeline \(currentVersion) is the latest version.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: String(localized: "OK"))
        alert.runModal()
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Update Check Failed")
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "OK"))
        alert.runModal()
    }
}
