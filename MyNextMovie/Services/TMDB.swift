import Foundation
import SwiftData

let tmdbScheme = "https"
let tmdbHost = "api.themoviedb.org"
let tmdbPopularPath = "/3/movie/popular"
let tmdbSearchPath = "/3/search/movie"
let tmdbDiscoverPath = "/3/discover/movie"
let tmdbPathDiscoverMovies = "/3/discover/movie"
let tmdbPathSearchPeople = "/3/search/person"
let tmdbPathSearchKeywords = "/3/search/keyword"
nonisolated let noTMDBId = 0
let tmdbMovieDetailsPathPrefix = "/3/movie/"

let tmdbAPIKeyParameter = "api_key"
nonisolated let tmdbQueryParameter = "query"
let tmdbGenreParameter = "with_genres"
let tmdbPeopleParameter = "with_people"
let tmdbKeywordsParameter = "with_keywords"
let tmdbReleaseDateGTEParameter = "primary_release_date.gte"
let tmdbReleaseDateLTEParameter = "primary_release_date.lte"
let tmdbAppendToResponseParameter = "append_to_response"
let tmdbAppendToResponseValue = "credits,videos,release_dates,watch/providers,recommendations"

let httpStatusOK = 200
let httpStatusUnauthorized = 401

private let missingTMDBAPIKeyMessage = "Missing TMDB API key. Add it to Config/Secrets.xcconfig."
private let invalidTMDBResponseMessage = "Invalid response from TMDB."
private let invalidTMDBURLMessage = "Could not create a valid TMDB URL."

nonisolated struct TMDBMoviePage: Decodable {
    let results: [Movie]
}

nonisolated struct TMDBError: LocalizedError {
    let message: String

    var errorDescription: String? { message }
}

nonisolated struct TMDBRequest: Equatable, Sendable {
    let path: String
    let parameters: [URLQueryItem]
}

typealias TMDBFetch = @MainActor (_ request: TMDBRequest) async throws -> Data

nonisolated struct TMDBIdPage: Decodable {
    let results: [TMDBIdResult]
}

nonisolated struct TMDBIdResult: Decodable {
    let id: Int
}

func tmdbURL(path: String, parameters: [URLQueryItem], apiKey: String) -> URL? {
    var components = URLComponents()
    components.scheme = tmdbScheme
    components.host = tmdbHost
    components.path = path
    components.queryItems = [URLQueryItem(name: tmdbAPIKeyParameter, value: apiKey)] + parameters
    return components.url
}

func tmdbPopularURL(apiKey: String) -> URL? {
    return tmdbURL(path: tmdbPopularPath, parameters: [], apiKey: apiKey)
}

func tmdbSearchURL(query: String, genreId: Int, apiKey: String) -> URL? {
    let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
    if !trimmedQuery.isEmpty {
        return tmdbURL(
            path: tmdbSearchPath,
            parameters: [URLQueryItem(name: tmdbQueryParameter, value: trimmedQuery)],
            apiKey: apiKey
        )
    }
    if genreId != noGenreId {
        return tmdbURL(
            path: tmdbDiscoverPath,
            parameters: [URLQueryItem(name: tmdbGenreParameter, value: String(genreId))],
            apiKey: apiKey
        )
    }
    return tmdbURL(path: tmdbDiscoverPath, parameters: [], apiKey: apiKey)
}

func tmdbMovieDetailsURL(movieId: Int, apiKey: String) -> URL? {
    return tmdbURL(
        path: tmdbMovieDetailsPathPrefix + String(movieId),
        parameters: [
            URLQueryItem(name: tmdbAppendToResponseParameter, value: tmdbAppendToResponseValue)
        ],
        apiKey: apiKey
    )
}

func decodeTMDBMovies(_ data: Data) throws -> [Movie] {
    return try tmdbDecoder().decode(TMDBMoviePage.self, from: data).results
}

func decodeTMDBMovieDetails(_ data: Data) throws -> MovieDetails {
    return try tmdbDecoder().decode(MovieDetails.self, from: data)
}

func fetchTMDBRequest(_ request: TMDBRequest) async throws -> Data {
    let apiKey = try requiredTMDBAPIKey()
    let address = tmdbURL(path: request.path, parameters: request.parameters, apiKey: apiKey)
    return try await fetchTMDBData(address)
}

func searchTMDBMoviesByFilters(_ filters: MovieFilters) async throws -> [Movie] {
    return try await searchMoviesByFilters(filters, fetch: fetchTMDBRequest)
}

func searchMoviesByFilters(
    _ filters: MovieFilters,
    fetch: @escaping TMDBFetch
) async throws -> [Movie] {
    let filters = validatedFilters(filters, currentYear: yearOfToday())
    guard hasAnyFilter(filters) else {
        return []
    }

    if !filters.title.isEmpty {
        let request = tmdbNameSearchRequest(path: tmdbSearchPath, name: filters.title)
        let data = try await fetch(request)
        return moviesMatchingFilters(try decodeTMDBMovies(data), filters)
    }

    async let personIdsTask = resolveTMDBIds(
        filters.people,
        path: tmdbPathSearchPeople,
        fetch: fetch
    )
    async let keywordIdsTask = resolveTMDBIds(
        filters.keywords,
        path: tmdbPathSearchKeywords,
        fetch: fetch
    )
    let (personIds, keywordIds) = try await (personIdsTask, keywordIdsTask)

    if !filters.people.isEmpty && personIds.contains(noTMDBId) {
        return []
    }
    if !filters.keywords.isEmpty
        && keywordIds.allSatisfy({ $0 == noTMDBId })
        && filters.genreIds.isEmpty {
        return []
    }

    let request = tmdbDiscoverRequest(filters, personIds: personIds, keywordIds: keywordIds)
    guard !request.parameters.isEmpty else {
        return []
    }
    return try decodeTMDBMovies(await fetch(request))
}

func tmdbDiscoverRequest(
    _ filters: MovieFilters,
    personIds: [Int],
    keywordIds: [Int]
) -> TMDBRequest {
    var parameters: [URLQueryItem] = []
    if !filters.genreIds.isEmpty {
        parameters.append(
            URLQueryItem(
                name: tmdbGenreParameter,
                value: filters.genreIds.map { String($0) }.joined(separator: "|")
            )
        )
    }
    if !personIds.isEmpty {
        parameters.append(
            URLQueryItem(
                name: tmdbPeopleParameter,
                value: personIds.map { String($0) }.joined(separator: ",")
            )
        )
    }
    let validKeywordIds = keywordIds.filter { $0 != noTMDBId }
    if !validKeywordIds.isEmpty {
        parameters.append(
            URLQueryItem(
                name: tmdbKeywordsParameter,
                value: validKeywordIds.map { String($0) }.joined(separator: "|")
            )
        )
    }
    if filters.fromYear != noYear {
        parameters.append(
            URLQueryItem(
                name: tmdbReleaseDateGTEParameter,
                value: "\(filters.fromYear)-01-01"
            )
        )
    }
    if filters.toYear != noYear {
        parameters.append(
            URLQueryItem(
                name: tmdbReleaseDateLTEParameter,
                value: "\(filters.toYear)-12-31"
            )
        )
    }
    return TMDBRequest(path: tmdbPathDiscoverMovies, parameters: parameters)
}

nonisolated func tmdbNameSearchRequest(path: String, name: String) -> TMDBRequest {
    return TMDBRequest(
        path: path,
        parameters: [URLQueryItem(name: tmdbQueryParameter, value: name)]
    )
}

nonisolated func decodeFirstTMDBId(_ data: Data) throws -> Int {
    let page = try JSONDecoder().decode(TMDBIdPage.self, from: data)
    return page.results.first?.id ?? noTMDBId
}

private func resolveTMDBIds(
    _ names: [String],
    path: String,
    fetch: @escaping TMDBFetch
) async throws -> [Int] {
    var resolvedIds = [Int](repeating: noTMDBId, count: names.count)
    try await withThrowingTaskGroup(of: (Int, Int).self) { group in
        for (index, name) in names.enumerated() {
            group.addTask {
                let request = tmdbNameSearchRequest(path: path, name: name)
                let data = try await fetch(request)
                return (index, try decodeFirstTMDBId(data))
            }
        }
        for try await (index, id) in group {
            resolvedIds[index] = id
        }
    }
    return resolvedIds
}

func checkTMDBResponse(_ response: URLResponse) throws {
    guard let httpResponse = response as? HTTPURLResponse else {
        throw TMDBError(message: invalidTMDBResponseMessage)
    }
    if httpResponse.statusCode == httpStatusOK {
        return
    }
    if httpResponse.statusCode == httpStatusUnauthorized {
        throw TMDBError(message: "TMDB API key is invalid. Check Config/Secrets.xcconfig.")
    }
    throw TMDBError(message: "TMDB request failed with HTTP status \(httpResponse.statusCode).")
}

func fetchPopularMovies() async throws -> [Movie] {
    let apiKey = try requiredTMDBAPIKey()
    let data = try await fetchTMDBData(tmdbPopularURL(apiKey: apiKey))
    return try decodeTMDBMovies(data)
}

func searchTMDBMovies(query: String, genreId: Int) async throws -> [Movie] {
    let apiKey = try requiredTMDBAPIKey()
    let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
    let data = try await fetchTMDBData(
        tmdbSearchURL(query: trimmedQuery, genreId: genreId, apiKey: apiKey)
    )
    let movies = try decodeTMDBMovies(data)
    return filterMovies(movies, query: "", genreId: genreId)
}

func fetchMovieDetails(movieId: Int) async throws -> MovieDetails {
    let apiKey = try requiredTMDBAPIKey()
    let data = try await fetchTMDBData(tmdbMovieDetailsURL(movieId: movieId, apiKey: apiKey))
    return try decodeTMDBMovieDetails(data)
}

func loadPopularMovies(cache: ModelContext) async throws -> [Movie] {
    let data = try await fetchWithCacheFallback(cache, key: "popular") {
        let apiKey = try requiredTMDBAPIKey()
        return try await fetchTMDBData(tmdbPopularURL(apiKey: apiKey))
    }
    return try decodeTMDBMovies(data)
}

func loadTMDBMovieDetails(movieId: Int, cache: ModelContext) async throws -> MovieDetails {
    let data = try await fetchWithCacheFallback(cache, key: "movie/" + String(movieId)) {
        let apiKey = try requiredTMDBAPIKey()
        return try await fetchTMDBData(tmdbMovieDetailsURL(movieId: movieId, apiKey: apiKey))
    }
    return try decodeTMDBMovieDetails(data)
}

private func requiredTMDBAPIKey() throws -> String {
    let apiKey = tmdbAPIKey()
    guard !apiKey.isEmpty else {
        throw TMDBError(message: missingTMDBAPIKeyMessage)
    }
    return apiKey
}

private func fetchTMDBData(_ address: URL?) async throws -> Data {
    guard let address else {
        throw TMDBError(message: invalidTMDBURLMessage)
    }
    let (data, response) = try await URLSession.shared.data(from: address)
    try checkTMDBResponse(response)
    return data
}

private func tmdbDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}
