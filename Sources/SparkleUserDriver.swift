import Foundation
import AppKit

enum UpdateUserChoice: Equatable {
    case install, skip, dismiss
}

enum UpdateActivity: Equatable {
    case available(version: String, infoOnly: Bool, alreadyDownloaded: Bool)
    case downloading(version: String, received: UInt64, expected: UInt64)
    case extracting(version: String, progress: Double)
    case readyToInstall(version: String)
    case installing(version: String)

    var version: String {
        switch self {
        case .available(let v, _, _),
             .downloading(let v, _, _),
             .extracting(let v, _),
             .readyToInstall(let v),
             .installing(let v):
            return v
        }
    }
}

/// Pure-Swift reply & cancellation coordinator so every Sparkle callback is invoked at most once.
@MainActor final class UpdateInteractionSession {
    private var choiceHandler: ((UpdateUserChoice) -> Void)?
    private var cancelHandler: (() -> Void)?

    var hasPendingChoice: Bool { choiceHandler != nil }
    var hasPendingCancel: Bool { cancelHandler != nil }

    func setChoiceHandler(_ handler: @escaping (UpdateUserChoice) -> Void) {
        choiceHandler = handler
        cancelHandler = nil
    }

    func setCancelHandler(_ handler: @escaping () -> Void) {
        cancelHandler = handler
        choiceHandler = nil
    }

    func clear() {
        choiceHandler = nil
        cancelHandler = nil
    }

    @discardableResult
    func respond(_ choice: UpdateUserChoice) -> Bool {
        guard let handler = choiceHandler else { return false }
        choiceHandler = nil
        handler(choice)
        return true
    }

    @discardableResult
    func cancel() -> Bool {
        guard let handler = cancelHandler else { return false }
        cancelHandler = nil
        handler()
        return true
    }

    func handleWindowClosed() {
        if !respond(.dismiss) {
            _ = cancel()
        }
    }
}

enum UpdateReleaseNotesParser {
    /// Normalizes embedded HTML release notes from Sparkle appcasts into Markdown lines
    /// compatible with `ReleaseNotesWindow`, while preserving plain Markdown as-is.
    static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        guard trimmed.contains("<") && trimmed.contains(">") else { return trimmed }

        var text = trimmed
        let blockReplacements: [(String, String)] = [
            ("(?i)<br\\s*/?>", "\n"),
            ("(?i)</p>", "\n\n"),
            ("(?i)<h1[^>]*>", "\n# "),
            ("(?i)</h1>", "\n"),
            ("(?i)<h2[^>]*>", "\n## "),
            ("(?i)</h2>", "\n"),
            ("(?i)<h3[^>]*>", "\n### "),
            ("(?i)</h3>", "\n"),
            ("(?i)<li[^>]*>", "\n- "),
            ("(?i)</li>", ""),
            ("(?i)</?(ul|ol|p|div|section|article)[^>]*>", "\n"),
            ("(?i)</?(strong|b)>", "**"),
            ("(?i)</?(em|i)>", "*"),
            ("(?i)</?code>", "`"),
            ("<[^>]+>", "")
        ]
        for (pattern, replacement) in blockReplacements {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(text.startIndex..., in: text)
                text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
            }
        }
        let entities: [(String, String)] = [
            ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " ")
        ]
        for (entity, value) in entities {
            text = text.replacingOccurrences(of: entity, with: value)
        }
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func formatBytes(_ bytes: UInt64, persian: Bool) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB]
        formatter.countStyle = .file
        let formatted = formatter.string(fromByteCount: Int64(bytes))
        guard persian else { return formatted }
        let numbers = Array("۰۱۲۳۴۵۶۷۸۹")
        return String(formatted.map { $0.wholeNumberValue.map { numbers[$0] } ?? $0 })
    }
}

#if DAL_SPARKLE
import Sparkle

@MainActor final class SparkleUserDriver: NSObject, SPUUserDriver {
    weak var services: SystemServices?
    private var currentVersion = ""
    private var expectedBytes: UInt64 = 0
    private var receivedBytes: UInt64 = 0

    init(services: SystemServices) {
        self.services = services
    }

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        let enabled = services?.updatesEnabled ?? true
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: enabled, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        guard let services else { return }
        services.interaction.setCancelHandler(cancellation)
        services.handleSparkleCheckingStarted()
    }

    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        guard let services else {
            reply(.dismiss)
            return
        }
        let version = appcastItem.displayVersionString
        currentVersion = version
        let notes = UpdateReleaseNotesParser.normalize(appcastItem.itemDescription ?? "")
        let infoURL = appcastItem.infoURL ?? SystemServices.releasesURL
        let infoOnly = appcastItem.isInformationOnlyUpdate
        let alreadyDownloaded = (state.stage == .downloaded || state.stage == .installing)

        services.interaction.setChoiceHandler { choice in
            switch choice {
            case .install: reply(infoOnly ? .dismiss : .install)
            case .skip: reply(.skip)
            case .dismiss: reply(.dismiss)
            }
        }
        services.handleSparkleUpdateFound(
            version: version,
            notes: notes,
            infoURL: infoURL,
            infoOnly: infoOnly,
            alreadyDownloaded: alreadyDownloaded,
            userInitiated: state.userInitiated
        )
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {
        let encoding = downloadData.textEncodingName
            .map { CFStringConvertIANACharSetNameToEncoding($0 as CFString) }
            .flatMap { $0 == kCFStringEncodingInvalidId ? nil : String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding($0)) }
            ?? .utf8
        if let raw = String(data: downloadData.data, encoding: encoding) {
            services?.handleSparkleReleaseNotes(UpdateReleaseNotesParser.normalize(raw))
        }
    }

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {
        // Keep embedded notes or GitHub Releases link fallback.
    }

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        services?.interaction.clear()
        services?.handleSparkleNoUpdateFound()
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        services?.interaction.clear()
        services?.handleSparkleError(error.localizedDescription)
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expectedBytes = 0
        receivedBytes = 0
        services?.interaction.setCancelHandler(cancellation)
        services?.handleSparkleActivity(.downloading(version: currentVersion, received: 0, expected: 0))
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedBytes = expectedContentLength
        services?.handleSparkleActivity(.downloading(version: currentVersion, received: receivedBytes, expected: expectedBytes))
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        receivedBytes &+= length
        services?.handleSparkleActivity(.downloading(version: currentVersion, received: receivedBytes, expected: expectedBytes))
    }

    func showDownloadDidStartExtractingUpdate() {
        services?.interaction.clear()
        services?.handleSparkleActivity(.extracting(version: currentVersion, progress: 0))
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        services?.handleSparkleActivity(.extracting(version: currentVersion, progress: min(max(progress, 0), 1)))
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        guard let services else {
            reply(.dismiss)
            return
        }
        services.interaction.setChoiceHandler { choice in
            switch choice {
            case .install: reply(.install)
            case .skip: reply(.skip)
            case .dismiss: reply(.dismiss)
            }
        }
        services.handleSparkleActivity(.readyToInstall(version: currentVersion))
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        services?.interaction.clear()
        services?.handleSparkleActivity(.installing(version: currentVersion))
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        services?.interaction.clear()
        services?.handleSparkleDismissed()
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        services?.interaction.clear()
        services?.handleSparkleDismissed()
    }

    func showUpdateInFocus() {
        services?.focusUpdateWindow()
    }
}
#endif
