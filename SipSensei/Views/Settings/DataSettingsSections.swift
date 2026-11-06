import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Settings › Data & Health additions (6 Nov 2026): CSV export (Premium) and
/// Delete all data.

// MARK: CSV export

/// Its own section, so it has its own file exporter (one per view works reliably).
struct CSVExportSection: View {
    @Environment(\.modelContext) private var context
    @State private var document: CSVDocument?
    @State private var showExporter = false
    @State private var message: String?

    private var unlocked: Bool { PremiumAccess.isUnlocked(.csvExport) }

    var body: some View {
        Section {
            Button {
                // Fetched only on tap: the whole history is needed here, nowhere else.
                let entries = (try? context.fetch(FetchDescriptor<DrinkEntry>())) ?? []
                document = CSVDocument(text: DrinkCSV.make(entries: entries))
                showExporter = true
            } label: {
                HStack {
                    Label("Export drinks (CSV)", systemImage: "tablecells")
                    Spacer()
                    PremiumLock()
                }
            }
            .disabled(!unlocked)
            .accessibilityIdentifier("exportCSV")
            if let message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        } footer: {
            Text("Premium. Every drink with date, time, type, amount, caffeine and alcohol, for a spreadsheet.")
        }
        .fileExporter(isPresented: $showExporter, document: document, contentType: .commaSeparatedText,
                      defaultFilename: DrinkCSV.fileName()) { result in
            if case .success = result { message = String(localized: "CSV saved.") }
        }
    }
}

/// Read and written by SwiftUI off the main thread, hence nonisolated.
nonisolated struct CSVDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

// MARK: Delete all data

struct DeleteAllDataSection: View {
    @State private var showFlow = false

    var body: some View {
        Section {
            Button("Delete all data", systemImage: "trash", role: .destructive) { showFlow = true }
                .foregroundStyle(.red)
                .accessibilityIdentifier("deleteAllData")
                // On the row: a sheet on a Form section didn't open.
                .sheet(isPresented: $showFlow) { DeleteAllDataFlow() }
        } footer: {
            Text("Drinks already in Apple Health stay there.")
        }
    }
}

/// A backup offer, then three questions from the Sip Sensei. Cancel works at every step.
struct DeleteAllDataFlow: View {
    private enum Step: Int { case backup, sure, reallySure, lastWarning }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.dojoBelt) private var beltRaw = 0
    @State private var step = Step.backup
    @State private var backup: BackupDocument?
    @State private var showExporter = false
    @State private var backupSaved = false
    @State private var errorText: String?

    private var defaults: UserDefaults { AppEnvironment.isUITest ? AppEnvironment.testDefaults : .standard }
    private var domain: String { AppEnvironment.isUITest ? "SipSensei-UITests" : (Bundle.main.bundleIdentifier ?? "") }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HStack(alignment: .center, spacing: 12) {
                        NinjaDrop(progress: 0.6, belt: Belt(rawValue: beltRaw) ?? .white, mood: .calm, animated: false)
                            .frame(width: 64, height: 82)
                            .accessibilityHidden(true)
                        SpeechBubble(text: line)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("deleteStep\(step.rawValue)")

                    if step == .backup || step == .lastWarning { whatHappens }
                    buttons
                    if let errorText {
                        Text(errorText).font(.footnote).foregroundStyle(.red)
                    }
                }
                .padding()
            }
            .dojoBackground()
            .navigationTitle("Delete all data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("deleteCancel")
                }
            }
        }
        .interactiveDismissDisabled(step == .lastWarning)
        .fileExporter(isPresented: $showExporter, document: backup, contentType: .json,
                      defaultFilename: Backup.fileName()) { result in
            if case .success = result {
                backupSaved = true
                step = .sure
            }
        }
    }

    private var line: String {
        switch step {
        case .backup: String(localized: "Before we start: do you want to make a backup first?")
        case .sure: String(localized: "Are you sure?")
        case .reallySure: String(localized: "Are you really sure?")
        case .lastWarning: String(localized: "Last warning: do you want to delete all your data?")
        }
    }

    private var whatHappens: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("This deletes all drinks, presets, goals, belts and progress, and every setting. The app starts again like new.",
                  systemImage: "trash")
            Label("Drinks already written to Apple Health are not deleted. To remove them: open the Health app, tap your profile picture, then Apps › SipSensei › Delete All Data from “SipSensei”.",
                  systemImage: "heart.text.square")
            if backupSaved {
                Label("Backup saved.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 14))
    }

    @ViewBuilder
    private var buttons: some View {
        VStack(spacing: 10) {
            switch step {
            case .backup:
                wideButton("Make a backup first", prominent: true, id: "deleteMakeBackup") { makeBackup() }
                wideButton("Continue without backup", id: "deleteNext") { step = .sure }
            case .sure:
                wideButton("Yes, continue", id: "deleteNext") { step = .reallySure }
            case .reallySure:
                wideButton("Yes, I'm really sure", id: "deleteNext") { step = .lastWarning }
            case .lastWarning:
                Button(role: .destructive) { deleteEverything() } label: {
                    Text("Delete all data").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .accessibilityIdentifier("deleteConfirm")
            }
            Button("Cancel") { dismiss() }
                .padding(.top, 4)
                .accessibilityIdentifier("deleteCancelStep")
        }
    }

    private func wideButton(_ title: LocalizedStringKey, prominent: Bool = false, id: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(ProminenceStyle(prominent: prominent))
        .controlSize(.large)
        .accessibilityIdentifier(id)
    }

    private func makeBackup() {
        do {
            backup = BackupDocument(data: try Backup.encode(Backup.make(context: context)))
            showExporter = true
        } catch {
            errorText = String(localized: "Couldn't create the backup: \(error.localizedDescription)")
        }
    }

    private func deleteEverything() {
        do {
            try DataWipe.deleteAll(context: context, defaults: defaults, domain: domain,
                                   widgetStore: AppEnvironment.isUITest ? nil : WidgetStore.shared)
        } catch {
            errorText = String(localized: "Couldn't delete everything: \(error.localizedDescription)")
            return
        }
        // Everything that keeps settings in memory reads them again.
        PaletteStore.shared.reload()
        UnitStore.shared.reload()
        if !AppEnvironment.isUITest {
            WidgetBridge.publish(context: context)
            Task { await ReminderScheduler.shared.reschedule(context: context) }
        }
        dismiss()
    }
}

/// Bordered or bordered-prominent, chosen at run time.
private struct ProminenceStyle: PrimitiveButtonStyle {
    var prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        if prominent {
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(.borderedProminent)
        } else {
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(.bordered)
        }
    }
}
