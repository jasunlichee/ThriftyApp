import Foundation
import Darwin

/// Independent of Purchase, ThriftyUser, auth, and Firebase. No promotion-to-ledger API.
/// File locking covers concurrent Shortcuts runs as well as foreground app access.
final class ChasePOCStore: @unchecked Sendable {
    enum Source: String, Codable { case synthetic, shortcut }
    struct Entry: Codable, Identifiable, Equatable {
        let id: UUID
        let merchant: String
        let amountMinor: Int
        let currency: String
        let receivedAt: Date  // Receipt time, not a claimed bank transaction date.
        let source: Source
        let duplicateKey: String
    }
    struct ShortcutRun: Codable, Equatable {
        let receivedAt: Date
        let outcome: Outcome  // Only static disposition codes; never raw notification text.
    }
    struct Snapshot: Codable {
        var captureEnabled = false
        var entries: [Entry] = []
        // Optional so existing test inboxes decode without a reset.
        var lastShortcutRun: ShortcutRun?
        var recentShortcutRuns: [ShortcutRun]?
    }
    enum Outcome: Codable, Equatable {
        case queued, possibleDuplicate, captureDisabled
        case ignored(ChaseNotificationParser.Reason)
        case needsReview(ChaseNotificationParser.Reason)

        var message: String {
            switch self {
            case .queued: return "Queued in the local test inbox only. Real purchases unchanged."
            case .possibleDuplicate: return "Possible duplicate within 10 minutes. No second entry saved."
            case .captureDisabled: return "Local test capture is off. Enable it in Thrifty’s Chase test screen first."
            case .ignored(let reason), .needsReview(let reason): return reason.message
            }
        }
    }
    enum StoreError: LocalizedError {
        case unavailable
        var errorDescription: String? {
            "The local test inbox is unavailable. After a restart, unlock your iPhone once and open this screen. Failed runs are not automatically retried. Nothing was sent to the cloud."
        }
    }

    static let shared = ChasePOCStore(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(ProcessInfo.processInfo.arguments.contains("--chase-poc-ui-fixtures") ? "ChaseNotificationPOC-UITests" : "ChaseNotificationPOC", isDirectory: true))
    let directory: URL
    private var dataURL: URL { directory.appendingPathComponent("pending-tests.json") }

    init(directory: URL) { self.directory = directory }

    func snapshot() throws -> Snapshot { try withLock { try read() } }

    func setCaptureEnabled(_ enabled: Bool) throws {
        try withLock {
            var state = try read()
            state.captureEnabled = enabled
            try write(state)
        }
    }

    func process(_ rawText: String, source: Source, receivedAt: Date = Date(),
                 title: String? = nil, subtitle: String? = nil) throws -> Outcome {
        try withLock {
            var state = try read()
            guard source == .synthetic || state.captureEnabled else { return .captureDisabled }
            let outcome: Outcome
            switch ChaseNotificationParser.parse(rawText, title: title, subtitle: subtitle) {
            case .ignored(let reason): outcome = .ignored(reason)
            case .needsReview(let reason): outcome = .needsReview(reason)
            case .purchase(let candidate):
                // Heuristic only: same-amount repeat purchases can match too.
                let duplicate = state.entries.contains {
                    $0.source == source && $0.duplicateKey == candidate.duplicateKey &&
                    abs(receivedAt.timeIntervalSince($0.receivedAt)) <= 600
                }
                if duplicate {
                    outcome = .possibleDuplicate
                } else {
                    state.entries.append(Entry(id: UUID(), merchant: candidate.merchant,
                                               amountMinor: candidate.amountMinor, currency: candidate.currency,
                                               receivedAt: receivedAt, source: source, duplicateKey: candidate.duplicateKey))
                    state.entries = Array(state.entries.suffix(200))
                    outcome = .queued
                }
            }
            if source == .shortcut {
                var history = state.recentShortcutRuns ?? state.lastShortcutRun.map { [$0] } ?? []
                let run = ShortcutRun(receivedAt: receivedAt, outcome: outcome)
                history.append(run)
                state.recentShortcutRuns = Array(history.suffix(20))
                state.lastShortcutRun = run
            }
            if source == .shortcut || outcome == .queued { try write(state) }
            return outcome
        }
    }

    func clear(source: Source) throws {
        try withLock {
            var state = try read()
            state.entries.removeAll { $0.source == source }
            try write(state)
        }
    }

    func reset() throws { try withLock { try write(Snapshot()) } }

    private func read() throws -> Snapshot {
        guard FileManager.default.fileExists(atPath: dataURL.path) else { return Snapshot() }
        // Fail closed on corrupt data; never silently replace it or enable capture.
        guard let data = try? Data(contentsOf: dataURL),
              let state = try? JSONDecoder().decode(Snapshot.self, from: data),
              state.entries.count <= 200, (state.recentShortcutRuns?.count ?? 0) <= 20 else { throw StoreError.unavailable }
        return state
    }

    private func write(_ state: Snapshot) throws {
        let data = try JSONEncoder().encode(state)
        try data.write(to: dataURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func withLock<T>(_ operation: () throws -> T) throws -> T {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            // createDirectory doesn't update an existing directory. Explicitly migrate it.
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                  ofItemAtPath: directory.path)
            var resource = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try resource.setResourceValues(values)
            let descriptor = open(directory.appendingPathComponent("inbox.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
            guard descriptor >= 0 else { throw StoreError.unavailable }
            defer { close(descriptor) }
            guard flock(descriptor, LOCK_EX) == 0 else { throw StoreError.unavailable }
            defer { flock(descriptor, LOCK_UN) }
            // Migrate the old fully-protected files while the upgraded app is first opened
            // unlocked. Until then a locked first run can fail; there is no hidden retry queue.
            for url in [directory.appendingPathComponent("inbox.lock"), dataURL] {
                if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                          ofItemAtPath: url.path)
                }
            }
            return try operation()
        } catch {
            // Do not expose file contents or input through errors or diagnostics.
            throw StoreError.unavailable
        }
    }
}
