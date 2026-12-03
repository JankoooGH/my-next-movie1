import Foundation
import Testing

@testable import MyNextMovie

@MainActor
struct TMDBTests {
    @Test
    func decodesSnakeCaseKeys() throws {
        let json = """
            {
              "results": [{
                "id": 603,
                "title": "The Matrix",
                "overview": "A hacker.",
                "release_date": "1999-03-31",
                "poster_path": "/matrix.jpg",
                "vote_average": 8.2,
                "genre_ids": [28, 878]
              }]
            }
            """

        let movies = try decodeTMDBMovies(Data(json.utf8))

        #expect(movies.count == 1)
        #expect(movies[0].releaseDate == "1999-03-31")
        #expect(movies[0].posterPath == "/matrix.jpg")
        #expect(movies[0].voteAverage == 8.2)
        #expect(movies[0].genreIds == [genreIdAction, genreIdScienceFiction])
    }

    @Test
    func decodesMissingPosterAsNil() throws {
        let json = """
            {"results":[{"id":1,"title":"Test","overview":"","release_date":"","poster_path":null,
            "vote_average":0,"genre_ids":[]}]}
            """

        let movies = try decodeTMDBMovies(Data(json.utf8))

        #expect(movies.first?.posterPath == nil)
    }

    @Test
    func decodingFailsForOtherJSON() {
        let json = Data(#"{"status_code":7}"#.utf8)

        #expect(throws: DecodingError.self) {
            try decodeTMDBMovies(json)
        }
    }

    @Test
    func popularURLHasAPIKey() throws {
        let url = try #require(tmdbPopularURL(apiKey: "test-key"))

        #expect(url.absoluteString == "https://api.themoviedb.org/3/movie/popular?api_key=test-key")
    }

    @Test
    func searchWithTextUsesSearchEndpoint() throws {
        let url = try #require(tmdbSearchURL(query: "matrix", genreId: noGenreId, apiKey: "test"))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect(url.path() == tmdbSearchPath)
        #expect(components.queryItems?.first(where: { $0.name == tmdbQueryParameter })?.value == "matrix")
    }

    @Test
    func searchWithGenreOnlyUsesDiscoverEndpoint() throws {
        let url = try #require(
            tmdbSearchURL(query: "", genreId: genreIdAnimation, apiKey: "test")
        )
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect(url.path() == tmdbDiscoverPath)
        #expect(
            components.queryItems?.first(where: { $0.name == tmdbGenreParameter })?.value
                == String(genreIdAnimation)
        )
    }

    @Test
    func searchTextIsPercentEncoded() throws {
        let url = try #require(tmdbSearchURL(query: "pan tadeusz", genreId: noGenreId, apiKey: "test"))

        #expect(url.absoluteString.contains("query=pan%20tadeusz"))
    }

    @Test
    func detailsURLAppendsEveryPart() throws {
        let url = try #require(tmdbMovieDetailsURL(movieId: 603, apiKey: "test"))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect(url.path() == "/3/movie/603")
        #expect(
            components.queryItems?.first(where: { $0.name == tmdbAppendToResponseParameter })?.value
                == "credits,videos,release_dates,watch/providers,recommendations"
        )
    }

    @Test
    func okResponsePasses() throws {
        let url = try #require(URL(string: "https://api.themoviedb.org"))
        let response = try #require(
            HTTPURLResponse(url: url, statusCode: httpStatusOK, httpVersion: nil, headerFields: nil)
        )

        try checkTMDBResponse(response)
    }

    @Test
    func unauthorizedResponseMentionsAPIKey() throws {
        let url = try #require(URL(string: "https://api.themoviedb.org"))
        let response = try #require(
            HTTPURLResponse(
                url: url,
                statusCode: httpStatusUnauthorized,
                httpVersion: nil,
                headerFields: nil
            )
        )

        let thrownError = #expect(throws: TMDBError.self) {
            try checkTMDBResponse(response)
        }
        #expect(thrownError?.message.contains("API key") == true)
    }

    @Test
    func otherErrorResponseShowsStatus() throws {
        let url = try #require(URL(string: "https://api.themoviedb.org"))
        let response = try #require(
            HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)
        )

        let thrownError = #expect(throws: TMDBError.self) {
            try checkTMDBResponse(response)
        }
        #expect(thrownError?.message.contains("404") == true)
    }
}
