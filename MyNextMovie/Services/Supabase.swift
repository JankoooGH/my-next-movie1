import Foundation
import Supabase

let savedMoviesTable = "saved_movies"
let savedMovieIdColumn = "id"
let savedMovieSavedAtColumn = "saved_at"
let savedMoviesConflictKey = "user_id,id"
let minimumPasswordLength = 6
let testAccountEmail = "test@test.test"
let testAccountPassword = "test"
let supabaseFunctionMovieFilters = "movie-filters"

private let missingSupabaseKeysMessage =
    "Missing Supabase keys. Add them to Config/Secrets.xcconfig."

nonisolated struct SupabaseError: LocalizedError {
    let message: String

    var errorDescription: String? { message }
}

nonisolated struct CloudSavedMovie: Codable, Equatable {
    let id: Int
    let title: String
    let overview: String
    let releaseDate: String
    let posterPath: String?
    let voteAverage: Double
    let genreIds: [Int]
    let savedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case overview
        case releaseDate = "release_date"
        case posterPath = "poster_path"
        case voteAverage = "vote_average"
        case genreIds = "genre_ids"
        case savedAt = "saved_at"
    }
}

nonisolated struct MovieWishRequest: Encodable, Sendable {
    let wish: String
}

nonisolated struct FunctionErrorResponse: Decodable {
    let message: String?
}

private var supabaseClient: SupabaseClient?

private func requireSupabaseClient() throws -> SupabaseClient {
    if let supabaseClient {
        return supabaseClient
    }

    let address = supabaseURL().trimmingCharacters(in: .whitespacesAndNewlines)
    let anonKey = supabaseAnonKey()
    guard let url = URL(string: address),
          (url.scheme == "https" || url.scheme == "http"),
          url.host != nil,
          !anonKey.isEmpty
    else {
        throw SupabaseError(message: missingSupabaseKeysMessage)
    }

    let client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)
    supabaseClient = client
    return client
}

func supabaseSignedInEmail() -> String {
    guard let client = try? requireSupabaseClient() else {
        return ""
    }
    return client.auth.currentUser?.email ?? ""
}

func signInToSupabase(email: String, password: String) async throws -> String {
    let client = try requireSupabaseClient()
    let session = try await client.auth.signIn(email: email, password: password)
    return session.user.email ?? email
}

func signUpToSupabase(email: String, password: String) async throws -> String {
    let client = try requireSupabaseClient()
    let response = try await client.auth.signUp(email: email, password: password)
    return response.session?.user.email ?? ""
}

func signOutOfSupabase() async throws {
    guard let client = try? requireSupabaseClient() else {
        return
    }
    try? await client.auth.signOut()
}

func fetchCloudSavedMovies() async throws -> [CloudSavedMovie] {
    let client = try requireSupabaseClient()
    let cloudMovies: [CloudSavedMovie] = try await client
        .from(savedMoviesTable)
        .select()
        .order(savedMovieSavedAtColumn, ascending: false)
        .execute()
        .value
    return cloudMovies
}

func uploadCloudSavedMovies(_ cloudMovies: [CloudSavedMovie]) async throws {
    guard !cloudMovies.isEmpty else {
        return
    }
    let client = try requireSupabaseClient()
    _ = try await client
        .from(savedMoviesTable)
        .upsert(
            cloudMovies,
            onConflict: savedMoviesConflictKey,
            returning: .minimal,
            ignoreDuplicates: true
        )
        .execute()
}

func removeCloudSavedMovie(movieId: Int) async throws {
    let client = try requireSupabaseClient()
    _ = try await client
        .from(savedMoviesTable)
        .delete(returning: .minimal)
        .eq(savedMovieIdColumn, value: movieId)
        .execute()
}

func parseWishWithAI(_ wish: String) async throws -> MovieFilters {
    let client = try requireSupabaseClient()
    let options = FunctionInvokeOptions(body: MovieWishRequest(wish: wish))
    do {
        return try await client.functions.invoke(
            supabaseFunctionMovieFilters,
            options: options
        )
    } catch FunctionsError.httpError(let status, let data) {
        throw SupabaseError(
            message: functionErrorMessage(statusCode: status, data: data)
        )
    }
}

func functionErrorMessage(statusCode: Int, data: Data) -> String {
    if let response = try? JSONDecoder().decode(FunctionErrorResponse.self, from: data),
       let message = response.message?.trimmingCharacters(in: .whitespacesAndNewlines),
       !message.isEmpty
    {
        return message
    }
    return "The AI search failed with HTTP status \(statusCode)."
}

let supabaseAccountService = AccountService(
    signedInEmail: supabaseSignedInEmail,
    signIn: signInToSupabase,
    signUp: signUpToSupabase,
    signOut: signOutOfSupabase
)

let supabaseSavedMoviesCloud = SavedMoviesCloud(
    fetchMovies: fetchCloudSavedMovies,
    uploadMovies: uploadCloudSavedMovies,
    removeMovie: removeCloudSavedMovie
)
