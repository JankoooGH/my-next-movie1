import Foundation
import Testing

@testable import MyNextMovie

@MainActor
struct MovieFiltersValidationTests {
    @Test
    func keepsValidFilters() {
        let filters = MovieFilters(
            genreIds: [genreIdComedy, genreIdDrama],
            fromYear: 1990,
            toYear: 1999,
            people: ["Keanu Reeves"],
            keywords: ["time travel"],
            title: " Matrix "
        )

        #expect(validatedFilters(filters, currentYear: 2025) == MovieFilters(
            genreIds: [genreIdComedy, genreIdDrama],
            fromYear: 1990,
            toYear: 1999,
            people: ["Keanu Reeves"],
            keywords: ["time travel"],
            title: "Matrix"
        ))
    }

    @Test
    func dropsUnknownAndRepeatedGenres() {
        let filters = filtersWith(genreIds: [genreIdComedy, 999, genreIdComedy, genreIdDrama])

        #expect(validatedFilters(filters, currentYear: 2025).genreIds == [
            genreIdComedy,
            genreIdDrama,
        ])
    }

    @Test
    func keepsAtMostThreeOfEach() {
        let filters = MovieFilters(
            genreIds: [genreIdAction, genreIdComedy, genreIdDrama, genreIdCrime],
            fromYear: noYear,
            toYear: noYear,
            people: ["A", "B", "C", "D"],
            keywords: ["one", "two", "three", "four"],
            title: ""
        )
        let validated = validatedFilters(filters, currentYear: 2025)

        #expect(validated.genreIds == [genreIdAction, genreIdComedy, genreIdDrama])
        #expect(validated.people == ["A", "B", "C"])
        #expect(validated.keywords == ["one", "two", "three"])
    }

    @Test
    func dropsYearsOutOfRange() {
        let filters = MovieFilters(
            genreIds: [],
            fromYear: 1879,
            toYear: 2031,
            people: [],
            keywords: [],
            title: ""
        )

        let validated = validatedFilters(filters, currentYear: 2025)

        #expect(validated.fromYear == noYear)
        #expect(validated.toYear == noYear)
    }

    @Test
    func swapsYearsInWrongOrder() {
        let filters = MovieFilters(
            genreIds: [],
            fromYear: 2000,
            toYear: 1990,
            people: [],
            keywords: [],
            title: ""
        )

        let validated = validatedFilters(filters, currentYear: 2025)

        #expect(validated.fromYear == 1990)
        #expect(validated.toYear == 2000)
    }

    @Test
    func trimsAndDropsEmptyOrRepeatedNames() {
        let filters = MovieFilters(
            genreIds: [],
            fromYear: noYear,
            toYear: noYear,
            people: ["  Keanu Reeves ", "", "keanu reeves", "\nLana Wachowski\n"],
            keywords: [" time travel ", "time travel", "  "],
            title: ""
        )

        let validated = validatedFilters(filters, currentYear: 2025)

        #expect(validated.people == ["Keanu Reeves", "Lana Wachowski"])
        #expect(validated.keywords == ["time travel"])
    }

    @Test
    func emptyFiltersHaveNoFilter() {
        #expect(!hasAnyFilter(noMovieFilters))
    }

    @Test
    func onlyUnknownGenresLeaveNoFilter() {
        #expect(!hasAnyFilter(filtersWith(genreIds: [999])))
        #expect(!hasAnyFilter(validatedFilters(
            filtersWith(genreIds: [999]),
            currentYear: 2025
        )))
    }

    private func filtersWith(genreIds: [Int]) -> MovieFilters {
        return MovieFilters(
            genreIds: genreIds,
            fromYear: noYear,
            toYear: noYear,
            people: [],
            keywords: [],
            title: ""
        )
    }
}

@MainActor
struct MovieFiltersTextTests {
    @Test
    func summaryListsEveryFilter() {
        let filters = MovieFilters(
            genreIds: [genreIdComedy],
            fromYear: 1990,
            toYear: 1999,
            people: ["Keanu Reeves"],
            keywords: ["time travel"],
            title: "The Matrix"
        )

        #expect(filtersSummary(filters) == "Comedy · 1990–1999 · Keanu Reeves · time travel · The Matrix")
    }

    @Test
    func yearRangeTextCoversEveryCase() {
        #expect(yearRangeText(fromYear: 1990, toYear: 1999) == "1990–1999")
        #expect(yearRangeText(fromYear: 1990, toYear: noYear) == "1990 or later")
        #expect(yearRangeText(fromYear: noYear, toYear: 1999) == "up to 1999")
        #expect(yearRangeText(fromYear: noYear, toYear: noYear) == "Any year")
    }

    @Test
    func decodesAnswerOfTheFunction() throws {
        let json = """
            {"genreIds":[35],"fromYear":1990,"toYear":1999,
             "people":["Keanu Reeves"],"keywords":[],"title":""}
            """

        let filters = try JSONDecoder().decode(MovieFilters.self, from: Data(json.utf8))

        #expect(filters.genreIds == [genreIdComedy])
        #expect(filters.fromYear == 1990)
        #expect(filters.people == ["Keanu Reeves"])
    }

    @Test
    func errorAnswerShowsItsMessage() {
        let message = functionErrorMessage(
            statusCode: 429,
            data: Data(#"{"message":"Try again tomorrow."}"#.utf8)
        )

        #expect(message == "Try again tomorrow.")
        #expect(functionErrorMessage(statusCode: 503, data: Data("{}".utf8)).contains("503"))
    }
}

@MainActor
struct DiscoverRequestTests {
    @Test
    func withoutFiltersHasNoParameters() {
        let request = tmdbDiscoverRequest(noMovieFilters, personIds: [], keywordIds: [])

        #expect(request.path == tmdbPathDiscoverMovies)
        #expect(request.parameters.isEmpty)
    }

    @Test
    func anyGenreAndKeywordButEveryPerson() {
        let filters = MovieFilters(
            genreIds: [genreIdComedy, genreIdDrama],
            fromYear: noYear,
            toYear: noYear,
            people: [],
            keywords: [],
            title: ""
        )

        let request = tmdbDiscoverRequest(
            filters,
            personIds: [1, 2],
            keywordIds: [10, 20]
        )

        #expect(requestValue(request, named: tmdbGenreParameter) == "35|18")
        #expect(requestValue(request, named: tmdbPeopleParameter) == "1,2")
        #expect(requestValue(request, named: tmdbKeywordsParameter) == "10|20")
    }

    @Test
    func yearsCoverWholeYears() {
        let filters = MovieFilters(
            genreIds: [],
            fromYear: 1990,
            toYear: 1999,
            people: [],
            keywords: [],
            title: ""
        )

        let request = tmdbDiscoverRequest(filters, personIds: [], keywordIds: [])

        #expect(requestValue(request, named: tmdbReleaseDateGTEParameter) == "1990-01-01")
        #expect(requestValue(request, named: tmdbReleaseDateLTEParameter) == "1999-12-31")
    }

    @Test
    func nameSearchSendsTheName() {
        let request = tmdbNameSearchRequest(path: tmdbPathSearchPeople, name: "Keanu Reeves")

        #expect(request.path == tmdbPathSearchPeople)
        #expect(request.parameters.first?.name == "query")
        #expect(request.parameters.first?.value == "Keanu Reeves")
    }

    @Test
    func firstIdIsTheBestMatch() throws {
        let json = Data(#"{"results":[{"id":6384},{"id":42}]}"#.utf8)

        #expect(try decodeFirstTMDBId(json) == 6384)
        #expect(try decodeFirstTMDBId(Data(#"{"results":[]}"#.utf8)) == noTMDBId)
    }

    private func requestValue(_ request: TMDBRequest, named name: String) -> String? {
        return request.parameters.first(where: { $0.name == name })?.value
    }
}
