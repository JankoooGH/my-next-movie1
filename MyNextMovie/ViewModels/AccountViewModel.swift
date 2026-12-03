import Foundation
import Observation

@Observable
final class AccountViewModel {
    var email = ""
    var password = ""

    private(set) var signedInEmail: String
    private(set) var state = LoadState.idle
    private(set) var errorMessage = ""
    private(set) var isWaitingForEmailConfirmation = false
    private(set) var syncState = LoadState.idle
    private(set) var syncErrorMessage = ""

    private let account: AccountService
    private let performSync: () async throws -> Void
    private let clearSavedMovies: @MainActor () -> Void
    private var isSyncing = false
    private var syncRequested = false
    private var syncWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        account: AccountService,
        syncSavedMovies: @escaping () async throws -> Void,
        clearSavedMovies: @escaping @MainActor () -> Void
    ) {
        self.account = account
        performSync = syncSavedMovies
        self.clearSavedMovies = clearSavedMovies
        signedInEmail = account.signedInEmail()
    }

    var isSignedIn: Bool {
        !signedInEmail.isEmpty
    }

    var canSignIn: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
            && state != .loading
    }

    var canSignUp: Bool {
        canSignIn && password.count >= minimumPasswordLength
    }

    func signIn() async {
        guard canSignIn else {
            return
        }
        await submit(account.signIn)
    }

    func signUp() async {
        guard canSignUp else {
            return
        }
        await submit(account.signUp, waitsForEmailConfirmation: true)
    }

    func syncSavedMovies() async {
        guard isSignedIn else {
            return
        }
        if isSyncing {
            syncRequested = true
            await withCheckedContinuation { continuation in
                syncWaiters.append(continuation)
            }
            return
        }

        isSyncing = true
        repeat {
            syncRequested = false
            syncState = .loading
            do {
                try await performSync()
                syncState = .loaded
                syncErrorMessage = ""
            } catch {
                syncState = .failed
                syncErrorMessage = error.localizedDescription
            }
        } while syncRequested && isSignedIn

        isSyncing = false
        let waiters = syncWaiters
        syncWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
        }
    }

    func signOut() async {
        guard isSignedIn else {
            return
        }

        await syncSavedMovies()
        state = .loading
        do {
            try await account.signOut()
            signedInEmail = ""
            password = ""
            isWaitingForEmailConfirmation = false
            state = .idle
            clearSavedMovies()
        } catch {
            state = .failed
            errorMessage = error.localizedDescription
        }
    }

    private func submit(
        _ request: AccountRequest,
        waitsForEmailConfirmation: Bool = false
    ) async {
        let submittedEmail = email.trimmingCharacters(in: .whitespaces)
        let submittedPassword = password
        state = .loading
        errorMessage = ""
        isWaitingForEmailConfirmation = false

        do {
            let resultEmail = try await request(submittedEmail, submittedPassword)
            password = ""
            if resultEmail.isEmpty {
                isWaitingForEmailConfirmation = waitsForEmailConfirmation
                state = .loaded
                return
            }

            signedInEmail = resultEmail
            state = .loaded
            await syncSavedMovies()
        } catch {
            state = .failed
            errorMessage = error.localizedDescription
        }
    }
}

func previewAccountViewModel(signedInEmail: String) -> AccountViewModel {
    let previewAccount = AccountService(
        signedInEmail: { signedInEmail },
        signIn: { email, _ in email },
        signUp: { email, _ in email },
        signOut: {}
    )
    return AccountViewModel(
        account: previewAccount,
        syncSavedMovies: {},
        clearSavedMovies: {}
    )
}
