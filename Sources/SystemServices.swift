import SwiftUI
import ServiceManagement
#if DAL_SPARKLE
import Sparkle
#endif
import UserNotifications

@MainActor final class SystemServices: ObservableObject {
    static let shared = SystemServices()
    #if DAL_SPARKLE
    private var controller: SPUStandardUpdaterController?
    #endif
    @Published var loginStatus = SMAppService.mainApp.status
    @Published var errorText: String?
    @Published var automatic: Bool = UserDefaults.standard.object(forKey:"SUEnableAutomaticChecks") as? Bool ?? true
    @Published var install: Bool = UserDefaults.standard.bool(forKey:"SUAutomaticallyUpdate")
    var configured: Bool {
        #if DAL_SPARKLE
        return controller != nil
        #else
        return false
        #endif
    }
    func start() {
        #if DAL_SPARKLE
        guard controller == nil, let raw = Bundle.main.object(forInfoDictionaryKey:"SUFeedURL") as? String,
              URL(string:raw)?.scheme == "https",
              let key = Bundle.main.object(forInfoDictionaryKey:"SUPublicEDKey") as? String,
              Data(base64Encoded:key)?.count == 32 else { return }
        controller = SPUStandardUpdaterController(startingUpdater:true,updaterDelegate:nil,userDriverDelegate:nil)
        automatic = controller?.updater.automaticallyChecksForUpdates ?? automatic
        install = controller?.updater.automaticallyDownloadsUpdates ?? install
        #endif
    }
    func check() {
        #if DAL_SPARKLE
        controller?.checkForUpdates(nil)
        #endif
    }
    func setAutomatic(_ value: Bool) {
        automatic = value
        UserDefaults.standard.set(value,forKey:"SUEnableAutomaticChecks")
        #if DAL_SPARKLE
        controller?.updater.automaticallyChecksForUpdates = value
        #endif
    }
    func setInstall(_ value: Bool) {
        install = value
        UserDefaults.standard.set(value,forKey:"SUAutomaticallyUpdate")
        #if DAL_SPARKLE
        controller?.updater.automaticallyDownloadsUpdates = value
        #endif
    }
    func login(_ enable: Bool) {
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { errorText = error.localizedDescription }
        loginStatus = SMAppService.mainApp.status
    }
    var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] ?? "—") (\(info["CFBundleVersion"] ?? "—"))"
    }
}
