import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Export a backup file and import it again (new phone, reinstall).
struct BackupSection: View {
    @Environment(\.modelContext) private var context
    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    /// One file picker for the section: SwiftUI handles only one reliably.
    /// Kept apart from `showImporter`: SwiftUI sets that to false before the
    /// result arrives, so the result must not depend on it.
    @State private var importTarget = ImportTarget.backupFile
    @State private var showImporter = false
    @State private var message: String?

    private enum ImportTarget { case backupFile, folder }

    var body: some View {
        Section {
            Button {
                do {
                    exportDocument = BackupDocument(data: try Backup.encode(Backup.make(context: context)))
                    showExporter = true
                } catch {
                    message = String(localized: "Couldn't create the backup: \(error.localizedDescription)")
                }
            } label: {
                Label("Export backup", systemImage: "square.and.arrow.up")
            }
            Button {
                importTarget = .backupFile
                showImporter = true
            } label: {
                Label("Import backup", systemImage: "square.and.arrow.down")
            }
            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            AutoBackupRows {
                importTarget = .folder
                showImporter = true
            }
        } header: {
            InfoHeader("Backup", info: "Export a backup (e.g. to Files or iCloud Drive) to move to a new phone or restore after reinstalling. Importing adds what's missing and never deletes anything. Automatic backups are written when you open the app, once a week, and the newest \(AutoBackup.keep) are kept.")
        } footer: {
            Text("Your drinks live only on this phone.")
        }
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json,
                      defaultFilename: Backup.fileName()) { result in
            if case .success = result { message = String(localized: "Backup saved.") }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: importTarget == .folder ? [.folder] : [.json]) { result in
            if importTarget == .folder {
                AutoBackup.useFolder(result, context: context)
                return
            }
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let file = try Backup.decode(Data(contentsOf: url))
                let r = try Backup.restore(file, into: context)
                PaletteStore.shared.reload()
                UnitStore.shared.reload()
                let drinks = String(localized: "\(r.addedDrinks) drinks")
                let presets = String(localized: "\(r.addedPresets) presets")
                message = r.skippedDrinks > 0
                    ? String(localized: "Imported \(drinks) and \(presets) (\(r.skippedDrinks) already here).")
                    : String(localized: "Imported \(drinks) and \(presets).")
            } catch BackupError.newerVersion {
                message = String(localized: "This backup comes from a newer version of SipSensei. Update the app, then import it again.")
            } catch BackupError.tooLarge {
                message = String(localized: "That file is too large to be a SipSensei backup. Nothing was imported.")
            } catch {
                message = String(localized: "That file isn't a SipSensei backup, or its data is damaged. Nothing was imported.")
            }
        }
    }
}

/// The automatic backup switch, its folder and status (AutoBackup).
struct AutoBackupRows: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.autoBackupEnabled) private var enabled = false
    @AppStorage(SettingsKey.autoBackupFolderName) private var folderName = ""
    @AppStorage(SettingsKey.autoBackupLastSuccess) private var lastSuccess = 0.0
    @AppStorage(SettingsKey.autoBackupError) private var errorText = ""
    var chooseFolder: () -> Void
    @State private var kind: AutoBackup.FolderKind?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The (i) sits next to the switch, not inside its label: a button in a
        // Toggle's label can swallow the taps meant for the switch.
        // At accessibility text sizes the switch gets its own line, so the
        // label doesn't break in the middle of a word.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            HStack(spacing: 6) {
                Text("Automatic backup")
                InfoButton("Choose a folder in iCloud Drive or another cloud service in Files. A folder \"On My iPhone\" is lost together with the phone, and the app's own folder is deleted when you delete the app.",
                           accessibilityLabel: "About automatic backups")
            }
            if !typeSize.isAccessibilitySize { Spacer() }
            Toggle("Automatic backup", isOn: $enabled)
                .labelsHidden()
                .accessibilityIdentifier("autoBackupToggle")
        }
        .task(id: folderName) { kind = AutoBackup.folderKind() }
        .onChange(of: enabled) { _, on in
            if on && folderName.isEmpty { chooseFolder() }
        }
        if enabled {
            Button {
                chooseFolder()
            } label: {
                LabeledContent(folderName.isEmpty ? "Choose folder" : "Folder") {
                    Text(AutoBackup.folderLabel(name: folderName, kind: kind))
                }
            }
            if kind == .thisApp {
                Label("This folder is deleted with the app. Choose iCloud Drive or another cloud folder.", systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if !folderName.isEmpty {
                LabeledContent("Last backup", value: lastSuccess > 0
                               ? Date(timeIntervalSince1970: lastSuccess).formatted(date: .abbreviated, time: .shortened)
                               : String(localized: "Not yet"))
                Button("Back up now", systemImage: "arrow.clockwise") {
                    AutoBackup.runIfDue(context: context, force: true)
                }
            }
            if !errorText.isEmpty {
                Label(errorText, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
    }
}

/// `nonisolated`: SwiftUI reads and writes documents on a background thread.
/// As main-actor code (the app's default) that could stop the app, like the
/// colour crash on 29 Oct. It only holds `Data`, so it's safe anywhere.
nonisolated struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#if DEBUG
/// Test mode (only in builds from Xcode): jump through belts, Dan ranks and
/// prestige without real goal days, then restore the real progress.
struct DojoTestSection: View {
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.dojoBelt) private var awardedBelt = 0
    @AppStorage(SettingsKey.prestigeLevel) private var prestigeLevel = 0
    @AppStorage(SettingsKey.prestigeBaseGoalDays) private var prestigeBase = 0
    @AppStorage("debugSnapshot") private var snapshot = ""

    var body: some View {
        Section {
            LabeledContent("Goal days counted", value: "\(bestGoalDays - prestigeBase)")
            Button("+1 goal day") { change { bestGoalDays += 1 } }
            Button("+10 goal days") { change { bestGoalDays += 10 } }
            Button("Jump to black belt (100)") { change { bestGoalDays = prestigeBase + 100 } }
            Button("Jump to 10th Dan (1,000)") { change { bestGoalDays = prestigeBase + 1000 } }
            if !snapshot.isEmpty {
                Button("Restore my real progress", role: .destructive) { restore() }
            }
        } header: {
            Text("Dojo test mode")
        } footer: {
            Text("Only in test builds from Xcode, never in a release. Your real progress is saved before the first change and can be restored.")
        }
    }

    private func change(_ action: () -> Void) {
        if snapshot.isEmpty {
            snapshot = [bestGoalDays, awardedBelt, prestigeLevel, prestigeBase].map(String.init).joined(separator: ",")
        }
        action()
    }

    private func restore() {
        let values = snapshot.split(separator: ",").compactMap { Int($0) }
        guard values.count == 4 else { return }
        bestGoalDays = values[0]
        awardedBelt = values[1]
        prestigeLevel = values[2]
        prestigeBase = values[3]
        snapshot = ""
    }
}
#endif

extension AutoBackup {
    /// The folder as Files shows it: the app's own folder is "Documents" inside but
    /// shown with the app's name; the iCloud Drive root is really "com~apple~CloudDocs".
    static func folderLabel(name: String, kind: FolderKind?) -> String {
        kind == .thisApp ? String(localized: "SipSensei (on this iPhone)") : name == "com~apple~CloudDocs" ? "iCloud Drive" : name
    }

    /// The folder picked for automatic backups (Settings and the tutorial).
    static func useFolder(_ result: Result<URL, Error>, context: ModelContext) {
        let defaults = UserDefaults.standard
        guard case .success(let url) = result else {
            // Cancelled without a folder: the switch goes back off.
            if defaults.string(forKey: SettingsKey.autoBackupFolderName)?.isEmpty ?? true {
                defaults.set(false, forKey: SettingsKey.autoBackupEnabled)
            }
            return
        }
        do {
            defaults.set(try AutoBackup.bookmark(for: url), forKey: SettingsKey.autoBackupBookmark)
            defaults.set(url.lastPathComponent, forKey: SettingsKey.autoBackupFolderName)
            // Write one right away, so a folder without write access shows up now.
            AutoBackup.runIfDue(context: context, defaults: defaults, force: true)
        } catch {
            defaults.set(String(localized: "Couldn't use that folder. Try another one."), forKey: SettingsKey.autoBackupError)
        }
    }
}
