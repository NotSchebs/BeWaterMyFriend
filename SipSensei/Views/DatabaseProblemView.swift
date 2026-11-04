import SwiftUI

/// Shown instead of the app when the database can't be opened, because crashing
/// at launch would give no way to save anything. Nothing runs and nothing is
/// changed here: a later app update can usually open the data again.
struct DatabaseProblemView: View {
    var details: String

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .font(.system(size: 50))
                    .foregroundStyle(Dojo.seal)
                    .accessibilityHidden(true)
                Text("Your drinks couldn't be opened")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text("Nothing was deleted, they're still on this phone. An app update can usually fix this.")
                    .multilineTextAlignment(.center)
                Text("Please don't delete the app: that would delete your drinks too.")
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)

                let files = DrinkDatabase.storeFiles()
                if !files.isEmpty {
                    ShareLink("Save a copy of the database", items: files)
                        .buttonStyle(.borderedProminent)
                        .padding(.top, 8)
                }

                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .dojoBackground()
    }
}

#Preview {
    DatabaseProblemView(details: "unknownDataStoreSchema")
}
