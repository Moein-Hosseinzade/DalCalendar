import SwiftUI
import ServiceManagement

enum GitHubUpdateStatus: Equatable {
    case idle, checking, available(String), current, noRelease, failed

    private struct Release: Decodable {
        let tag_name: String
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

@MainActor final class SystemServices: ObservableObject {
    static let shared = SystemServices()
    static let releasesURL = URL(string:"https://github.com/mrkheradmand/DalCalendar/releases")!
    private static let latestReleaseURL = URL(string:"https://api.github.com/repos/mrkheradmand/DalCalendar/releases/latest")!
    private static let updatePreference = "SUEnableAutomaticChecks"

    @Published var loginStatus = SMAppService.mainApp.status
    @Published var errorText: String?
    @Published private(set) var updatesEnabled = UserDefaults.standard.object(forKey:updatePreference) as? Bool ?? true
    @Published private(set) var updateStatus: GitHubUpdateStatus = .idle
    @Published private(set) var lastUpdateCheck: Date?
    var onUpdateAvailable: ((String) -> Void)?
    private var lastPromptedVersion: String?
    private var updateTimer: Timer?
    private var updateTask: Task<Void,Never>?

    static func shouldPrompt(for status: GitHubUpdateStatus, manual: Bool, lastPromptedVersion: String?) -> String? {
        guard case .available(let version) = status else { return nil }
        return manual || lastPromptedVersion != version ? version : nil
    }

    func start() {
        guard updatesEnabled, updateTimer == nil else { return }
        check(manual:false)
        updateTimer = Timer.scheduledTimer(withTimeInterval:86400,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.check(manual:false) }
        }
    }

    func check(manual: Bool = false) {
        guard updatesEnabled, updateTask == nil else { return }
        updateStatus = .checking
        updateTask = Task {
            let result: GitHubUpdateStatus
            do {
                var request = URLRequest(url:Self.latestReleaseURL,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
                request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
                let (data,response) = try await URLSession.shared.data(for:request)
                result = GitHubUpdateStatus.result(data:data,statusCode:(response as? HTTPURLResponse)?.statusCode ?? 0,
                                                   installedVersion:shortVersion)
            } catch {
                result = .failed
            }
            guard !Task.isCancelled else { return }
            updateTask = nil
            lastUpdateCheck = Date()
            updateStatus = result
            if let version = Self.shouldPrompt(for:result,manual:manual,lastPromptedVersion:lastPromptedVersion) {
                lastPromptedVersion = version
                onUpdateAvailable?(version)
            }
        }
    }

    func setUpdatesEnabled(_ enabled: Bool) {
        updatesEnabled = enabled
        UserDefaults.standard.set(enabled,forKey:Self.updatePreference)
        if enabled {
            start()
        } else {
            updateTimer?.invalidate()
            updateTimer = nil
            updateTask?.cancel()
            updateTask = nil
            updateStatus = .idle
            lastUpdateCheck = nil
            lastPromptedVersion = nil
        }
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
}
