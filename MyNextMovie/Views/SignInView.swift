import SwiftUI

struct SignInView: View {
    @Bindable var viewModel: AccountViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacingLarge) {
                header
                credentials
                actions
                feedback
            }
            .padding(spacingExtraLarge)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: spacingSmall) {
            Image(systemName: symbolNameMovies)
                .font(.largeTitle)
                .foregroundStyle(.tint)
            Text("My Next Movie")
                .font(.system(.largeTitle, design: .serif, weight: .bold))
            Text("Sign in to keep your saved movies in sync across devices.")
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, spacingLarge)
    }

    private var credentials: some View {
        VStack(spacing: spacingMedium) {
            TextField("Email", text: $viewModel.email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)

            SecureField("Password", text: $viewModel.password)
                .textContentType(.password)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    Task { await viewModel.signIn() }
                }
        }
    }

    private var actions: some View {
        VStack(spacing: spacingSmall) {
            Button("Sign In") {
                Task { await viewModel.signIn() }
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)
            .disabled(!viewModel.canSignIn)

            Button("Create Account") {
                Task { await viewModel.signUp() }
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .disabled(!viewModel.canSignUp)
        }
    }

    @ViewBuilder
    private var feedback: some View {
        if viewModel.state == .loading {
            ProgressView()
                .frame(maxWidth: .infinity)
        } else if viewModel.state == .failed {
            Text(viewModel.errorMessage)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if viewModel.isWaitingForEmailConfirmation {
            Text("Check your email and click the confirmation link before signing in.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("Your password must be at least \(minimumPasswordLength) characters to create an account.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

#Preview {
    SignInView(viewModel: previewAccountViewModel(signedInEmail: ""))
}
