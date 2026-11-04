import Foundation
import SwiftData

/// Automatic backups (approved 4 Nov, plan from 2 Nov): the user picks a folder
/// once (ideally iCloud Drive or another cloud folder in Files). When the app
/// opens and the last backup is a week old, the same file as "Export backup" is
/// written there. The newest three automatic files are kept. Manual exports
/// and other files in the folder are never touched.
///
/// iOS can't reliably run this on a schedule in the background, so it runs
/// when the app is opened. A failure is recorded and shown in Settings.
enum AutoBackup {
    nonisolated static let interval: TimeInterval = 7 * 86400
    nonisolated static let keep = 3
    nonisolated static let prefix = "SipSensei-auto-"

    enum Outcome: Equatable {
        case off, noFolder, notDue, done, failed
    }

    // MARK: Pure rules

    /// Never backed up, a week or more ago, or a date in the future (clock changed).
    nonisolated static func isDue(lastSuccess: Date?, now: Date) -> Bool {
        guard let last = lastSuccess else { return true }
        let age = now.timeIntervalSince(last)
        return age >= interval || age < 0
    }

    /// "SipSensei-auto-2026-11-04-0905.json": sorts by time.
    nonisolated static func fileName(now: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        return prefix + String(format: "%04d-%02d-%02d-%02d%02d.json", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }

    /// Automatic files beyond the newest `keep`. Other files are never listed.
    nonisolated static func filesToDelete(names: [String], keep: Int = keep) -> [String] {
        // Case-insensitive: files from before the name was spelled SipSensei
        // ("Sipsensei-auto-…", 4 Nov) count too. Sorted by the time in the name.
        let auto = names.filter { $0.lowercased().hasPrefix(prefix.lowercased()) && $0.hasSuffix(".json") }
            .sorted { $0.dropFirst(prefix.count) < $1.dropFirst(prefix.count) }
        return Array(auto.dropLast(keep))
    }

    /// Where the folder is, for the "On My iPhone" hint.
    enum FolderKind: Equatable {
        case iCloud, thisApp, other

        /// iCloud Drive lives under "Mobile Documents". "On My iPhone › SipSensei"
        /// is the app's own Documents folder, which is deleted with the app.
        nonisolated static func of(path: String, appDocumentsPath: String) -> FolderKind {
            if path.contains("/Mobile Documents/") { return .iCloud }
            let docs = appDocumentsPath.replacingOccurrences(of: "/private", with: "")
            if path.replacingOccurrences(of: "/private", with: "").hasPrefix(docs) { return .thisApp }
            return .other
        }
    }

    // MARK: Folder access

    /// Saved once when the user picks the folder, so access survives restarts.
    static func bookmark(for folder: URL) throws -> Data {
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        return try folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    static func lastSuccess(_ defaults: UserDefaults = .standard) -> Date? {
        (defaults.object(forKey: SettingsKey.autoBackupLastSuccess) as? Double).map(Date.init(timeIntervalSince1970:))
    }

    static func folderKind(defaults: UserDefaults = .standard) -> FolderKind? {
        guard let data = defaults.data(forKey: SettingsKey.autoBackupBookmark) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return nil }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
        return FolderKind.of(path: url.path, appDocumentsPath: docs)
    }

    // MARK: Running

    /// Called when the app opens (BackgroundJobs) and by "Back up now" (`force`).
    @MainActor
    @discardableResult
    static func runIfDue(context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now,
                         force: Bool = false) -> Outcome {
        guard defaults.bool(forKey: SettingsKey.autoBackupEnabled) else { return .off }
        guard let data = defaults.data(forKey: SettingsKey.autoBackupBookmark) else { return .noFolder }
        guard force || isDue(lastSuccess: lastSuccess(defaults), now: now) else { return .notDue }
        do {
            var stale = false
            let folder = try URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale)
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            if stale, let fresh = try? folder.bookmarkData() {
                defaults.set(fresh, forKey: SettingsKey.autoBackupBookmark)
            }
            try write(context: context, defaults: defaults, to: folder, now: now)
            defaults.set(now.timeIntervalSince1970, forKey: SettingsKey.autoBackupLastSuccess)
            defaults.removeObject(forKey: SettingsKey.autoBackupError)
            return .done
        } catch {
            let when = now.formatted(date: .abbreviated, time: .shortened)
            defaults.set(String(localized: "The last automatic backup failed (\(when)): the folder can't be reached. Choose the folder again."),
                         forKey: SettingsKey.autoBackupError)
            return .failed
        }
    }

    /// Writes one backup into `folder` and removes automatic files beyond the
    /// newest three. Returns the new file's name.
    @MainActor
    @discardableResult
    static func write(context: ModelContext, defaults: UserDefaults, to folder: URL, now: Date,
                      calendar: Calendar = .current) throws -> String {
        let data = try Backup.encode(Backup.make(context: context, defaults: defaults, now: now))
        let name = fileName(now: now, calendar: calendar)
        let target = folder.appendingPathComponent(name)
        // Cloud folders (iCloud Drive, Google Drive …) need coordinated writes.
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing, error: &coordinationError) { url in
            do { try data.write(to: url, options: .atomic) } catch { writeError = error }
        }
        if let error = coordinationError ?? writeError { throw error }

        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for old in filesToDelete(names: names) {
            let url = folder.appendingPathComponent(old)
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: nil) { url in
                try? FileManager.default.removeItem(at: url)
            }
        }
        return name
    }
}
