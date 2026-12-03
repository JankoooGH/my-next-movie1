import Foundation
import Testing

@testable import MyNextMovie

@MainActor
struct FilteredSearchTests {
    @Test
    func emptyFiltersDoNotFetchPopularMovies() async throws {
        let fetcher = TMDBFetchRecorder { _ in
            Issue.record("An empty filter set must not make a TMDB request.")
            return try movieResponse([])
        }

        let results = try await searchMoviesByFilters(noMovieFilters, fetch: fetcher.search)

        #expect(results.isEmpty)
        #expect(fetcher.requests.isEmpty)
    }

    @Test
    func namesBecomeIdsInOneDiscoverRequest() async throws {
        let fetcher = TMDBFetchRecorder { request in
            switch request.path {
            case tmdbPathSearchPeople:
                return idResponse(6384)
            case tmdbPathSearchKeywords:
                return idResponse(123)
            case tmdbPathDiscoverMovies:
                return try movieResponse([testMovies[0]])
            default:
                Issue.record("Unexpected TMDB path: \(request.path)")
                return try movieResponse([])
            }
        }

        let results = try await searchMoviesByFilters(
            movieFilters(genreIds: [genreIdAction], people: ["Keanu Reeves"], keywords: ["matrix"]),
            fetch: fetcher.search
        )

        #expect(results == [testMovies[0]])
        #expect(fetcher.requests.filter { $0.path == tmdbPathDiscoverMovies }.count == 1)
        let discover = try #require(fetcher.requests.first { $0.path == tmdbPathDiscoverMovies })
        #expect(requestValue(discover, named: tmdbGenreParameter) == String(genreIdAction))
        #expect(requestValue(discover, named: tmdbPeopleParameter) == "6384")
        #expect(requestValue(discover, named: tmdbKeywordsParameter) == "123")
    }

    @Test
    func looksUpEveryNameAtOnce() async throws {
        let fetcher = TMDBFetchRecorder { request in
            if request.path == tmdbPathDiscoverMovies {
                return try movieResponse([])
            }
            if request.path == tmdbPathSearchPeople {
                return idResponse(requestValue(request, named: "query") == "Actor One" ? 1 : 2)
            }
            return idResponse(requestValue(request, named: "query") == "heist" ? 3 : 4)
        }
        let filters = movieFilters(
            genreIds: [genreIdComedy],
            people: ["Actor One", "Actor Two"],
            keywords: ["heist", "time travel"]
        )

        _ = try await searchMoviesByFilters(filters, fetch: fetcher.search)

        let nameLookups = fetcher.requests.filter { $0.path != tmdbPathDiscoverMovies }
        #expect(nameLookups.count == 4)
        #expect(Set(nameLookups.compactMap { requestValue($0, named: "query") }) == [
            "Actor One",
            "Actor Two",
            "heist",
            "time travel",
        ])
    }

    @Test
    func unknownPersonFindsNothing() async throws {
        let fetcher = TMDBFetchRecorder { _ in idResponse(nil) }

        let results = try await searchMoviesByFilters(
            movieFilters(genreIds: [genreIdComedy], people: ["Unknown Person"]),
            fetch: fetcher.search
        )

        #expect(results.isEmpty)
        #expect(!fetcher.requests.contains { $0.path == tmdbPathDiscoverMovies })
    }

    @Test
    func onlyUnknownKeywordsFindNothing() async throws {
        let fetcher = TMDBFetchRecorder { _ in idResponse(nil) }

        let results = try await searchMoviesByFilters(
            movieFilters(keywords: ["unknown topic"]),
            fetch: fetcher.search
        )

        #expect(results.isEmpty)
        #expect(!fetcher.requests.contains { $0.path == tmdbPathDiscoverMovies })
    }

    @Test
    func unknownKeywordsDoNotTriggerDiscoverForYearOnly() async throws {
        let fetcher = TMDBFetchRecorder { _ in idResponse(nil) }

        let results = try await searchMoviesByFilters(
            movieFilters(fromYear: 2000, keywords: ["unknown topic"]),
            fetch: fetcher.search
        )

        #expect(results.isEmpty)
        #expect(!fetcher.requests.contains { $0.path == tmdbPathDiscoverMovies })
    }

    @Test
    func unknownKeywordNextToGenreStillSearches() async throws {
        let fetcher = TMDBFetchRecorder { request in
            if request.path == tmdbPathSearchKeywords {
                return idResponse(nil)
            }
            return try movieResponse([testMovies[5]])
        }

        let results = try await searchMoviesByFilters(
            movieFilters(genreIds: [genreIdComedy], keywords: ["unknown topic"]),
            fetch: fetcher.search
        )

        #expect(results == [testMovies[5]])
        let discover = try #require(fetcher.requests.first { $0.path == tmdbPathDiscoverMovies })
        #expect(requestValue(discover, named: tmdbGenreParameter) == String(genreIdComedy))
        #expect(requestValue(discover, named: tmdbKeywordsParameter) == nil)
    }

    @Test
    func unknownKeywordNextToKnownKeywordUsesOnlyKnownId() async throws {
        let fetcher = TMDBFetchRecorder { request in
            guard request.path == tmdbPathSearchKeywords else {
                return try movieResponse([testMovies[0]])
            }
            return requestValue(request, named: "query") == "known topic"
                ? idResponse(123)
                : idResponse(nil)
        }

        let results = try await searchMoviesByFilters(
            movieFilters(keywords: ["unknown topic", "known topic"]),
            fetch: fetcher.search
        )

        #expect(results == [testMovies[0]])
        let discover = try #require(fetcher.requests.first { $0.path == tmdbPathDiscoverMovies })
        #expect(requestValue(discover, named: tmdbKeywordsParameter) == "123")
    }

    @Test
    func titleSearchKeepsYearsAndGenres() async throws {
        let fetcher = TMDBFetchRecorder { request in
            #expect(request.path == tmdbSearchPath)
            #expect(requestValue(request, named: "query") == "Matrix")
            return try movieResponse([testMovies[0], testMovies[1]])
        }
        let filters = MovieFilters(
            genreIds: [genreIdAction],
            fromYear: 1990,
            toYear: 2000,
            people: [],
            keywords: [],
            title: " Matrix "
        )

        let results = try await searchMoviesByFilters(filters, fetch: fetcher.search)

        #expect(results == [testMovies[0]])
        #expect(fetcher.requests.count == 1)
    }
}

@MainActor
struct MoviesMatchingFiltersTests {
    @Test
    func withoutGenresAndYearsAllMatch() {
        #expect(moviesMatchingFilters(testMovies, noMovieFilters) == testMovies)
    }

    @Test
    func anyOfTheGenresMatches() {
        let filters = movieFilters(genreIds: [genreIdAction, genreIdComedy])
        let results = moviesMatchingFilters(testMovies, filters)

        #expect(results.map(\.id) == [603, 27205, 546554])
    }

    @Test
    func movieWithoutYearDoesNotMatchYears() {
        let movie = Movie(
            id: 1,
            title: "Unknown year",
            overview: "",
            releaseDate: "",
            posterPath: nil,
            voteAverage: 0,
            genreIds: []
        )
        let filters = movieFilters(fromYear: 1990)

        #expect(moviesMatchingFilters([movie], filters).isEmpty)
    }

    @Test
    func yearsIncludeBothEnds() {
        let filters = movieFilters(fromYear: 1994, toYear: 1999)

        #expect(moviesMatchingFilters(testMovies, filters).map(\.id) == [603, 680, 597])
    }
}

@MainActor
private final class TMDBFetchRecorder {
    private let response: @MainActor (TMDBRequest) throws -> Data
    private(set) var requests: [TMDBRequest] = []

    init(response: @escaping @MainActor (TMDBRequest) throws -> Data) {
        self.response = response
    }

    func search(_ request: TMDBRequest) async throws -> Data {
        requests.append(request)
        return try response(request)
    }
}

@MainActor
private func movieFilters(
    genreIds: [Int] = [],
    fromYear: Int = noYear,
    toYear: Int = noYear,
    people: [String] = [],
    keywords: [String] = [],
    title: String = ""
) -> MovieFilters {
    return MovieFilters(
        genreIds: genreIds,
        fromYear: fromYear,
        toYear: toYear,
        people: people,
        keywords: keywords,
        title: title
    )
}

@MainActor
private func requestValue(_ request: TMDBRequest, named name: String) -> String? {
    return request.parameters.first(where: { $0.name == name })?.value
}

private func idResponse(_ id: Int?) -> Data {
    if let id {
        return Data(#"{"results":[{"id":\#(id)}]}"#.utf8)
    }
    return Data(#"{"results":[]}"#.utf8)
}

private func movieResponse(_ movies: [Movie]) throws -> Data {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return try encoder.encode(MovieResponse(results: movies))
}

nonisolated struct MovieResponse: Encodable {
    let results: [Movie]
}
