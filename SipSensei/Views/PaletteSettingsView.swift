import SwiftUI

/// Settings › Drink colours: pick a palette, see which drink has which colour,
/// and change any of them. Changing a preset makes an editable copy.
struct PaletteSettingsView: View {
    private let store = PaletteStore.shared
    @Environment(\.scenePhase) private var scenePhase
    /// The palette being renamed in the alert, and the text typed so far.
    @State private var renaming: DrinkPalette?
    @State private var newName = ""
    /// The name field for your own palette; saved when you press Return or leave.
    @State private var nameDraft = ""

    private static let previewLayers = DrinkTint.allCases.map {
        FillLayer(tint: $0, fraction: 1 / Double(DrinkTint.allCases.count))
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Spacer()
                    ZStack {
                        ProgressRing(progress: 1, lineWidth: 12, layers: Self.previewLayers)
                            .frame(width: 130, height: 130)
                        NinjaDrop(progress: 1, belt: .white, layers: Self.previewLayers, mood: .calm,
                                  prestige: 0, animated: false)
                            .frame(width: 58, height: 76)
                    }
                    Spacer()
                }
                .padding(.vertical, 6)
                .accessibilityHidden(true)
            }

            Section("Palettes") {
                ForEach(store.all) { palette in
                    paletteRow(palette)
                }
                Button("New palette from \(store.active.name)", systemImage: "plus") {
                    store.addCopyOfActive()
                }
            }

            Section {
                if !store.active.isPreset {
                    TextField("Palette name", text: $nameDraft)
                        .submitLabel(.done)
                        .onSubmit(saveNameDraft)
                        .onAppear { nameDraft = store.active.name }
                        .onChange(of: store.active.id) { nameDraft = store.active.name }
                        .accessibilityIdentifier("paletteNameField")
                }
                ForEach(DrinkTint.allCases, id: \.self) { tint in
                    ColorPicker(tint.displayName, selection: colorBinding(for: tint), supportsOpacity: false)
                }
            } header: {
                InfoHeader(verbatimTitle: Text("Colours in \(store.active.name)"),
                           info: "Each drink is also named in the legend, and tapping the Stats donut names a slice.")
            } footer: {
                footerText
            }
        }
        .dojoBackground()
        .navigationTitle("Drink colours")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Rename palette", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if let palette = renaming { store.rename(palette, to: newName) }
            }
            .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            if renaming?.isPreset == true {
                Text("Built-in palettes stay as they are: this makes your own copy with the new name.")
            }
        }
        .onDisappear {
            saveNameDraft()
            store.saveCustom()
        }
        .onChange(of: scenePhase) { store.saveCustom() }
    }

    @ViewBuilder
    private func paletteRow(_ palette: DrinkPalette) -> some View {
        if palette.isPremium && !PremiumAccess.isUnlocked(.looks) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(palette.name).foregroundStyle(.secondary)
                    Spacer()
                    PremiumLink("Premium")
                }
                swatches(palette)
            }
        } else {
            unlockedRow(palette)
        }
    }

    private func unlockedRow(_ palette: DrinkPalette) -> some View {
        Button {
            store.select(palette)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(palette.name)
                        .foregroundStyle(.primary)
                    Text(palette.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    swatches(palette)
                }
                Spacer()
                if palette.id == store.active.id {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .accessibilityLabel("Selected")
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .swipeActions {
            if !palette.isPreset {
                Button("Delete", role: .destructive) { store.delete(palette) }
            }
            Button("Rename") { startRenaming(palette) }
                .tint(.indigo)
        }
        .contextMenu {
            Button("Rename", systemImage: "pencil") { startRenaming(palette) }
        }
        .accessibilityAction(named: "Rename") { startRenaming(palette) }
    }

    /// Drawn from the palette itself, not the active one, and drawn once as one layer.
    private func swatches(_ palette: DrinkPalette) -> some View {
        HStack(spacing: 3) {
            ForEach(DrinkTint.allCases, id: \.self) { tint in
                let rgb = DrinkPalette.rgb(hex: palette.hex(for: tint))
                Circle()
                    .fill(Color(red: rgb?.red ?? 0, green: rgb?.green ?? 0, blue: rgb?.blue ?? 0))
                    .frame(width: 14, height: 14)
            }
        }
        .accessibilityHidden(true)
    }

    private func startRenaming(_ palette: DrinkPalette) {
        newName = palette.isPreset ? "My \(palette.name)" : palette.name
        renaming = palette
    }

    /// An empty field keeps the old name.
    private func saveNameDraft() {
        guard !store.active.isPreset, nameDraft != store.active.name else { return }
        if !store.rename(store.active, to: nameDraft) || nameDraft != store.active.name {
            nameDraft = store.active.name
        }
    }

    @ViewBuilder
    private var footerText: some View {
        if let nudged = store.nudged {
            Text("\(nudged.tint.displayName) was almost the same colour as \(nudged.tooCloseTo.displayName), so it was changed a little. Each drink keeps its own colour.")
        } else if store.active.isPreset {
            Text("Changing a colour makes your own copy, the preset stays as it is.")
        } else if let (first, second) = store.active.greyClash() {
            Text("\(first.displayName) and \(second.displayName) look almost the same in the iPhone's Greyscale filter. Make one lighter or darker if you use it.")
        }
    }

    private func colorBinding(for tint: DrinkTint) -> Binding<Color> {
        Binding(
            get: { store.colors[tint] ?? .gray },
            set: { store.setColor(Self.hex(of: $0), for: tint) }
        )
    }

    private static func hex(of color: Color) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil)
        return DrinkPalette.hex(red: red, green: green, blue: blue)
    }
}
