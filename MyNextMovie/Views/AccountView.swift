import SwiftUI

struct AccountView: View {
    @Bindable var viewModel: AccountViewModel

    var body: some View {
        Form {
            Section("Signed in as") {
                Text(viewModel.signedInEmail)
            }

            Section("Saved movies") {
                syncStatus
            }

            Section {
                Button("Sign Out", role: .destructive) {
                    Task { await viewModel.signOut() }
                }
                .disabled(viewModel.state == .loading)
            } footer: {
                Text("Your saved movies stay in your account and are removed from this device.")
            }
        }
        .navigationTitle("Account")
    }

    @ViewBuilder
    private var syncStatus: some View {
        switch viewModel.syncState {
        case .idle:
            Text("Not synced yet")
                .foregroundStyle(.secondary)
        case .loading:
            Label("Syncing with your account", systemImage: symbolNameSync)
        case .loaded:
            Label("In sync with your account", systemImage: "checkmark.icloud")
                .foregroundStyle(.secondary)
        case .failed:
            VStack(alignment: .leading, spacing: spacingSmall) {
                Text(viewModel.syncErrorMessage)
                    .foregroundStyle(.red)
                Button("Try again") {
                    Task { await viewModel.syncSavedMovies() }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        AccountView(viewModel: previewAccountViewModel(signedInEmail: "test@example.com"))
    }
}
