import Testing

@testable import MyNextMovie

@MainActor
struct AccountViewModelTests {
    @Test
    func startsSignedOut() {
        let account = TestAccount()
        let viewModel = makeAccountViewModel(account)

        #expect(!viewModel.isSignedIn)
        #expect(viewModel.signedInEmail.isEmpty)
    }

    @Test
    func newAccountNeedsLongEnoughPassword() {
        let viewModel = makeAccountViewModel(TestAccount())
        viewModel.email = "person@example.com"
        viewModel.password = "short"

        #expect(viewModel.canSignIn)
        #expect(!viewModel.canSignUp)

        viewModel.password = "long-enough"
        #expect(viewModel.canSignUp)
    }

    @Test
    func signInTrimsEmailClearsPasswordAndSyncs() async {
        let account = TestAccount()
        let viewModel = makeAccountViewModel(account)
        viewModel.email = "  person@example.com  "
        viewModel.password = "correct-password"

        await viewModel.signIn()

        #expect(viewModel.signedInEmail == "person@example.com")
        #expect(viewModel.password.isEmpty)
        #expect(account.syncCount == 1)
        #expect(viewModel.syncState == .loaded)
    }

    @Test
    func showsErrorWhenSignInFails() async {
        let account = TestAccount()
        account.isOffline = true
        let viewModel = makeAccountViewModel(account)
        viewModel.email = "person@example.com"
        viewModel.password = "correct-password"

        await viewModel.signIn()

        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage == "No connection")
        #expect(!viewModel.isSignedIn)
    }

    @Test
    func signUpSignsInWhenNoConfirmationIsNeeded() async {
        let account = TestAccount()
        let viewModel = makeAccountViewModel(account)
        viewModel.email = "new@example.com"
        viewModel.password = "long-enough"

        await viewModel.signUp()

        #expect(viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == "new@example.com")
        #expect(!viewModel.isWaitingForEmailConfirmation)
        #expect(account.syncCount == 1)
    }

    @Test
    func signUpWaitsForEmailConfirmation() async {
        let account = TestAccount()
        account.needsEmailConfirmation = true
        let viewModel = makeAccountViewModel(account)
        viewModel.email = "new@example.com"
        viewModel.password = "long-enough"

        await viewModel.signUp()

        #expect(viewModel.isWaitingForEmailConfirmation)
        #expect(!viewModel.isSignedIn)
        #expect(account.syncCount == 0)
    }

    @Test
    func userFromLastTimeIsSignedInAtOnce() {
        let account = TestAccount()
        account.signedInEmail = "returning@example.com"

        let viewModel = makeAccountViewModel(account)

        #expect(viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == "returning@example.com")
    }

    @Test
    func doesNotSyncWhenSignedOut() async {
        let account = TestAccount()
        let viewModel = makeAccountViewModel(account)

        await viewModel.syncSavedMovies()

        #expect(account.syncCount == 0)
        #expect(viewModel.syncState == .idle)
    }

    @Test
    func showsErrorWhenSyncFails() async {
        let account = TestAccount()
        account.signedInEmail = "person@example.com"
        account.isOffline = true
        let viewModel = makeAccountViewModel(account)

        await viewModel.syncSavedMovies()

        #expect(viewModel.syncState == .failed)
        #expect(viewModel.syncErrorMessage == "No connection")
    }

    @Test
    func syncWorksAgainAfterFailure() async {
        let account = TestAccount()
        account.signedInEmail = "person@example.com"
        account.isOffline = true
        let viewModel = makeAccountViewModel(account)

        await viewModel.syncSavedMovies()
        account.isOffline = false
        await viewModel.syncSavedMovies()

        #expect(account.syncCount == 2)
        #expect(viewModel.syncState == .loaded)
        #expect(viewModel.syncErrorMessage.isEmpty)
    }

    @Test
    func signOutSyncsThenClearsDevice() async {
        let account = TestAccount()
        account.signedInEmail = "person@example.com"
        let viewModel = makeAccountViewModel(account)

        await viewModel.signOut()

        #expect(account.events == ["sync", "signOut", "clear"])
        #expect(!viewModel.isSignedIn)
        #expect(account.clearCount == 1)
    }
}

@MainActor
private final class TestAccount {
    var signedInEmail = ""
    var isOffline = false
    var needsEmailConfirmation = false
    var syncCount = 0
    var clearCount = 0
    var events: [String] = []
}

@MainActor
private func makeAccountViewModel(_ testAccount: TestAccount) -> AccountViewModel {
    let accountService = AccountService(
        signedInEmail: { testAccount.signedInEmail },
        signIn: { email, _ in
            guard !testAccount.isOffline else {
                throw NoConnection()
            }
            testAccount.signedInEmail = email
            return email
        },
        signUp: { email, _ in
            guard !testAccount.isOffline else {
                throw NoConnection()
            }
            guard !testAccount.needsEmailConfirmation else {
                return ""
            }
            testAccount.signedInEmail = email
            return email
        },
        signOut: {
            testAccount.events.append("signOut")
            testAccount.signedInEmail = ""
        }
    )
    return AccountViewModel(
        account: accountService,
        syncSavedMovies: {
            testAccount.events.append("sync")
            testAccount.syncCount += 1
            guard !testAccount.isOffline else {
                throw NoConnection()
            }
        },
        clearSavedMovies: {
            testAccount.events.append("clear")
            testAccount.clearCount += 1
        }
    )
}
