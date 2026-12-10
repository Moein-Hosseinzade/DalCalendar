import SwiftUI
import AppKit
import ServiceManagement
#if DAL_SPARKLE
import Sparkle
#endif

struct GitHubReleaseInfo: Equatable {
    let version: String
    let notes: String
    let url: URL
}

enum GitHubUpdateStatus: Equatable {
    case idle, checking, available(String), current, noRelease, failed

    private struct Release: Decodable {
        let tag_name: String
        let body: String?
        let html_url: String?
    }

    static func result(data: Data, statusCode: Int, installedVersion: String) -> Self {
        if statusCode == 404 { return .noRelease }
        guard statusCode == 200,
              let release = try? JSONDecoder().decode(Release.self,from:data),
              release.tag_name.hasPrefix("v"),
              let remote = versionParts(String(release.tag_name.dropFirst())),
              let installed = versionParts(installedVersion) else { return .failed }
        return installed.lexicographicallyPrecedes(remote)
            ? .available(String(release.tag_name.dropFirst())) : .current
    }

    static func releaseInfo(data: Data, statusCode: Int) -> GitHubReleaseInfo? {
        guard statusCode == 200,
              let release = try? JSONDecoder().decode(Release.self,from:data),
              release.tag_name.hasPrefix("v") else { return nil }
        let version = String(release.tag_name.dropFirst())
        guard versionParts(version) != nil else { return nil }
        let notes = release.body?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
        let url = release.html_url.flatMap(URL.init(string:)) ?? SystemServices.releasesURL
        return GitHubReleaseInfo(version:version,notes:notes,url:url)
    }

    private static func versionParts(_ version: String) -> [Int]? {
        let parts = version.split(separator:".",omittingEmptySubsequences:false)
        guard parts.count == 3 else { return nil }
        let numbers = parts.compactMap { part -> Int? in
            guard let number = Int(part), number >= 0, String(number) == part else { return nil }
            return number
        }
        return numbers.count == 3 ? numbers : nil
    }
}

@MainActor final class SystemServices: NSObject, ObservableObject {
    static let shared = SystemServices()
    nonisolated static let releasesURL = URL(string:"https://github.com/mrkheradmand/DalCalendar/releases")!
    nonisolated static let repositoryURL = URL(string:"https://github.com/mrkheradmand/DalCalendar")!
    nonisolated static let feedbackEmail = "info@massivecoda.com"
    nonisolated static let feedbackMailtoURL = URL(string:"mailto:info@massivecoda.com")!
    private static let latestReleaseURL = URL(string:"https://api.github.com/repos/mrkheradmand/DalCalendar/releases/latest")!
    private static let updatePreference = "SUEnableAutomaticChecks"
    private static let skippedPromptVersionKey = "skippedUpdatePromptVersion"

    @Published var loginStatus = SMAppService.mainApp.status
    @Published var errorText: String?
    @Published private(set) var updatesEnabled = UserDefaults.standard.object(forKey:updatePreference) as? Bool ?? true
    @Published private(set) var automaticDownloadsEnabled = false
    @Published private(set) var sparkleActive = false
    @Published private(set) var updateStatus: GitHubUpdateStatus = .idle
    @Published private(set) var updateActivity: UpdateActivity?
    @Published private(set) var updateErrorKind: UpdateErrorKind?
    @Published private(set) var lastUpdateCheck: Date?
    @Published private(set) var latestReleaseNotes = ""
    @Published private(set) var latestReleaseURL = SystemServices.releasesURL

    let interaction = UpdateInteractionSession()
    var onUpdateAvailable: ((String) -> Void)?
    var onDismissUpdateWindow: (() -> Void)?
    var onFocusUpdateWindow: (() -> Void)?

    private var lastPromptedVersion: String?
    private var updateTimer: Timer?
    private var updateTask: Task<Void,Never>?

    #if DAL_SPARKLE
    private var sparkleDriver: SparkleUserDriver?
    private var sparkleUpdater: SPUUpdater?
    #endif

    var skippedPromptVersion: String? {
        UserDefaults.standard.string(forKey:Self.skippedPromptVersionKey)
    }

    func setPromptSkipped(_ skipped: Bool, for version: String) {
        if skipped {
            UserDefaults.standard.set(version,forKey:Self.skippedPromptVersionKey)
        } else if skippedPromptVersion == version {
            UserDefaults.standard.removeObject(forKey:Self.skippedPromptVersionKey)
        }
    }

    static func shouldPrompt(
        for status: GitHubUpdateStatus,
        manual: Bool,
        lastPromptedVersion: String?,
        skippedVersion: String? = nil
    ) -> String? {
        guard case .available(let version) = status else { return nil }
        if manual { return version }
        return (skippedVersion == version || lastPromptedVersion == version) ? nil : version
    }

    func start() {
        #if DAL_SPARKLE
        if startSparkleIfConfigured() {
            return
        }
        #endif
        startGitHubFallback()
    }

    private func startGitHubFallback() {
        guard updatesEnabled, updateTimer == nil else { return }
        check(manual:false)
        updateTimer = Timer.scheduledTimer(withTimeInterval:86400,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.check(manual:false) }
        }
    }

    static func allowsUpdateCheck(updatesEnabled: Bool, manual: Bool) -> Bool {
        updatesEnabled || manual
    }

    static func resolvedAutomaticDownloads(updatesEnabled: Bool, requested: Bool) -> Bool {
        updatesEnabled && requested
    }

    func check(manual: Bool = false) {
        #if DAL_SPARKLE
        if sparkleActive, let updater = sparkleUpdater {
            guard Self.allowsUpdateCheck(updatesEnabled:updatesEnabled,manual:manual) else { return }
            updateErrorKind = nil
            if manual {
                guard updater.canCheckForUpdates else {
                    focusUpdateWindow()
                    return
                }
                updateStatus = .checking
                updater.checkForUpdates()
            } else if updater.automaticallyChecksForUpdates, !updater.sessionInProgress {
                updater.checkForUpdatesInBackground()
            }
            return
        }
        #endif
        checkGitHubFallback(manual:manual)
    }

    private func checkGitHubFallback(manual: Bool) {
        guard Self.allowsUpdateCheck(updatesEnabled:updatesEnabled,manual:manual), updateTask == nil else { return }
        updateErrorKind = nil
        updateStatus = .checking
        updateTask = Task {
            let result: GitHubUpdateStatus
            var info: GitHubReleaseInfo?
            do {
                var request = URLRequest(url:Self.latestReleaseURL,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
                request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
                let (data,response) = try await URLSession.shared.data(for:request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                result = GitHubUpdateStatus.result(data:data,statusCode:code,installedVersion:shortVersion)
                info = GitHubUpdateStatus.releaseInfo(data:data,statusCode:code)
            } catch {
                result = .failed
            }
            guard !Task.isCancelled else { return }
            updateTask = nil
            lastUpdateCheck = Date()
            if let info {
                latestReleaseNotes = info.notes
                latestReleaseURL = info.url
            }
            updateStatus = result
            if let version = Self.shouldPrompt(for:result,manual:manual,
                                               lastPromptedVersion:lastPromptedVersion,
                                               skippedVersion:skippedPromptVersion) {
                lastPromptedVersion = version
                updateActivity = .available(version:version,infoOnly:true,alreadyDownloaded:false)
                onUpdateAvailable?(version)
            }
        }
    }

    func setUpdatesEnabled(_ enabled: Bool) {
        updatesEnabled = enabled
        UserDefaults.standard.set(enabled,forKey:Self.updatePreference)
        #if DAL_SPARKLE
        if sparkleActive, let updater = sparkleUpdater {
            updater.automaticallyChecksForUpdates = enabled
            if !enabled {
                updater.automaticallyDownloadsUpdates = false
                updateStatus = .idle
                updateErrorKind = nil
            }
            automaticDownloadsEnabled = Self.resolvedAutomaticDownloads(
                updatesEnabled:enabled,
                requested:updater.automaticallyDownloadsUpdates
            )
            return
        }
        #endif
        if enabled {
            startGitHubFallback()
        } else {
            automaticDownloadsEnabled = false
            updateTimer?.invalidate()
            updateTimer = nil
            updateTask?.cancel()
            updateTask = nil
            updateStatus = .idle
            updateActivity = nil
            updateErrorKind = nil
            lastUpdateCheck = nil
            lastPromptedVersion = nil
        }
    }

    func setAutomaticDownloadsEnabled(_ enabled: Bool) {
        let effective = Self.resolvedAutomaticDownloads(updatesEnabled:updatesEnabled,requested:enabled)
        #if DAL_SPARKLE
        if sparkleActive, let updater = sparkleUpdater {
            updater.automaticallyDownloadsUpdates = effective
            automaticDownloadsEnabled = Self.resolvedAutomaticDownloads(
                updatesEnabled:updatesEnabled,
                requested:updater.automaticallyDownloadsUpdates
            )
            return
        }
        #endif
        automaticDownloadsEnabled = false
    }

    func installOrDownloadUpdate() {
        if case .available(_, let infoOnly, _) = updateActivity, infoOnly {
            NSWorkspace.shared.open(latestReleaseURL)
            _ = interaction.respond(.dismiss)
            updateActivity = nil
            onDismissUpdateWindow?()
            return
        }
        if sparkleActive {
            if !interaction.respond(.install) {
                check(manual:true)
            }
        } else {
            NSWorkspace.shared.open(latestReleaseURL)
            updateActivity = nil
            onDismissUpdateWindow?()
        }
    }

    func deferUpdate(skipVersion: Bool) {
        if let version = updateActivity?.version {
            setPromptSkipped(skipVersion,for:version)
        }
        if sparkleActive {
            _ = interaction.respond(skipVersion ? .skip : .dismiss)
        }
        updateActivity = nil
        onDismissUpdateWindow?()
    }

    func cancelUpdateDownload() {
        if interaction.cancel() {
            updateActivity = nil
            if updateStatus == .checking { updateStatus = .idle }
            onDismissUpdateWindow?()
        }
    }

    func handleUpdateWindowClosed() {
        interaction.handleWindowClosed()
        updateActivity = nil
    }

    func presentAvailableUpdateIfNeeded() {
        if let activity = updateActivity {
            onUpdateAvailable?(activity.version)
            return
        }
        if case .available(let version) = updateStatus {
            if sparkleActive {
                check(manual:true)
            } else {
                updateActivity = .available(version:version,infoOnly:true,alreadyDownloaded:false)
                onUpdateAvailable?(version)
            }
        }
    }

    func focusUpdateWindow() {
        onFocusUpdateWindow?()
    }

    func login(_ enable: Bool) {
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { errorText = error.localizedDescription }
        loginStatus = SMAppService.mainApp.status
    }

    var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"
    }

    var version: String {
        "\(shortVersion) (\(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") ?? "—"))"
    }

    // MARK: - Sparkle Driver Callbacks

    func handleSparkleCheckingStarted() {
        updateErrorKind = nil
        updateStatus = .checking
    }

    func handleSparkleUpdateFound(
        version: String,
        notes: String,
        infoURL: URL,
        infoOnly: Bool,
        alreadyDownloaded: Bool,
        userInitiated: Bool
    ) {
        updateErrorKind = nil
        latestReleaseNotes = notes
        latestReleaseURL = infoURL
        updateStatus = .available(version)
        updateActivity = .available(version:version,infoOnly:infoOnly,alreadyDownloaded:alreadyDownloaded)
        #if DAL_SPARKLE
        lastUpdateCheck = sparkleUpdater?.lastUpdateCheckDate ?? Date()
        #endif
        onUpdateAvailable?(version)
    }

    func handleSparkleReleaseNotes(_ notes: String) {
        if !notes.isEmpty {
            latestReleaseNotes = notes
        }
    }

    func handleSparkleNoUpdateFound() {
        updateErrorKind = nil
        updateStatus = .current
        updateActivity = nil
        #if DAL_SPARKLE
        lastUpdateCheck = sparkleUpdater?.lastUpdateCheckDate ?? Date()
        #endif
        onDismissUpdateWindow?()
    }

    func handleSparkleError(_ kind: UpdateErrorKind) {
        updateErrorKind = kind
        updateStatus = .failed
        updateActivity = nil
        #if DAL_SPARKLE
        lastUpdateCheck = sparkleUpdater?.lastUpdateCheckDate ?? Date()
        #endif
        onDismissUpdateWindow?()
    }

    func handleSparkleActivity(_ activity: UpdateActivity) {
        updateErrorKind = nil
        updateActivity = activity
        onUpdateAvailable?(activity.version)
    }

    func handleSparkleDismissed() {
        updateActivity = nil
        if updateStatus == .checking { updateStatus = .idle }
        onDismissUpdateWindow?()
    }
}

#if DAL_SPARKLE
extension SystemServices: SPUUpdaterDelegate {
    private func startSparkleIfConfigured() -> Bool {
        guard sparkleUpdater == nil else { return sparkleActive }
        let publicKey = (Bundle.main.object(forInfoDictionaryKey:"SUPublicEDKey") as? String)?
            .trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
        guard !publicKey.isEmpty else { return false }

        let driver = SparkleUserDriver(services:self)
        let updater = SPUUpdater(
            hostBundle:.main,
            applicationBundle:.main,
            userDriver:driver,
            delegate:self
        )
        do {
            try updater.start()
        } catch {
            return false
        }
        sparkleDriver = driver
        sparkleUpdater = updater
        sparkleActive = true
        updatesEnabled = updater.automaticallyChecksForUpdates
        if !updatesEnabled && updater.automaticallyDownloadsUpdates {
            updater.automaticallyDownloadsUpdates = false
        }
        automaticDownloadsEnabled = Self.resolvedAutomaticDownloads(
            updatesEnabled:updatesEnabled,
            requested:updater.automaticallyDownloadsUpdates
        )
        lastUpdateCheck = updater.lastUpdateCheckDate
        if updatesEnabled {
            updater.checkForUpdatesInBackground()
        }
        return true
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        if let override = ProcessInfo.processInfo.environment["DAL_UPDATE_FEED"]?
            .trimmingCharacters(in:.whitespacesAndNewlines),
           !override.isEmpty {
            return override
        }
        return nil
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        let notes = UpdateReleaseNotesParser.normalize(item.itemDescription ?? "")
        if !notes.isEmpty { latestReleaseNotes = notes }
        if let url = item.infoURL { latestReleaseURL = url }
        updateStatus = .available(version)
        lastUpdateCheck = updater.lastUpdateCheckDate ?? Date()
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        updateStatus = .current
        lastUpdateCheck = updater.lastUpdateCheckDate ?? Date()
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        lastUpdateCheck = updater.lastUpdateCheckDate ?? Date()
    }
}
#endif
