import Testing

@testable import MyNextMovie

@MainActor
struct WishSearchViewModelTests {
    @Test
    func searchesWithTheFiltersOfTheModel() async {
        let expectedFilters = validWishFilters()
        var receivedFilters: MovieFilters?
        let viewModel = WishSearchViewModel(
            parseWish: { _ in expectedFilters },
            searchByFilters: { filters in
                receivedFilters = filters
                return [testMovies[0]]
            },
            searchByText: { _, _ in
                Issue.record("Text search should not be used when filters were found.")
                return []
            },
            currentYear: 2025
        )
        viewModel.wish = "  something with Keanu  "

        await viewModel.search()

        #expect(receivedFilters == expectedFilters)
        #expect(viewModel.movies == [testMovies[0]])
        #expect(viewModel.state == .loaded)
        #expect(!viewModel.isPlainSearch)
        #expect(viewModel.plainSearchReason.isEmpty)
    }

    @Test
    func checksTheModelAnswerBeforeSearching() async {
        let untrustedFilters = MovieFilters(
            genreIds: [999, genreIdComedy],
            fromYear: 1870,
            toYear: 2031,
            people: ["  Keanu Reeves ", "keanu reeves"],
            keywords: [],
            title: ""
        )
        var receivedFilters: MovieFilters?
        let viewModel = WishSearchViewModel(
            parseWish: { _ in untrustedFilters },
            searchByFilters: { filters in
                receivedFilters = filters
                return []
            },
            searchByText: { _, _ in
                Issue.record("Valid filters should use filtered search.")
                return []
            },
            currentYear: 2025
        )
        viewModel.wish = "comedies with Keanu"

        await viewModel.search()

        #expect(receivedFilters?.genreIds == [genreIdComedy])
        #expect(receivedFilters?.fromYear == noYear)
        #expect(receivedFilters?.toYear == noYear)
        #expect(receivedFilters?.people == ["Keanu Reeves"])
    }

    @Test
    func fallsBackToTextSearchWhenTheModelFails() async {
        var receivedQuery = ""
        var receivedGenre = -1
        let viewModel = WishSearchViewModel(
            parseWish: { _ in throw SupabaseError(message: "AI unavailable") },
            searchByFilters: { _ in
                Issue.record("Failed parsing should use text search.")
                return []
            },
            searchByText: { query, genreId in
                receivedQuery = query
                receivedGenre = genreId
                return [testMovies[0]]
            },
            currentYear: 2025
        )
        viewModel.wish = "  matrix  "

        await viewModel.search()

        #expect(receivedQuery == "matrix")
        #expect(receivedGenre == noGenreId)
        #expect(viewModel.movies == [testMovies[0]])
        #expect(viewModel.isPlainSearch)
        #expect(viewModel.plainSearchReason.contains("AI unavailable"))
    }

    @Test
    func fallsBackToTextSearchWithoutFilters() async {
        var receivedQuery = ""
        let viewModel = WishSearchViewModel(
            parseWish: { _ in noMovieFilters },
            searchByFilters: { _ in
                Issue.record("Empty filters should use text search.")
                return []
            },
            searchByText: { query, _ in
                receivedQuery = query
                return testMovies
            },
            currentYear: 2025
        )
        viewModel.wish = "a film"

        await viewModel.search()

        #expect(receivedQuery == "a film")
        #expect(viewModel.movies == testMovies)
        #expect(viewModel.isPlainSearch)
        #expect(!viewModel.plainSearchReason.isEmpty)
    }

    @Test
    func showsErrorWhenTheMovieSearchFails() async {
        let viewModel = WishSearchViewModel(
            parseWish: { _ in validWishFilters() },
            searchByFilters: { _ in throw TMDBError(message: "TMDB is offline") },
            searchByText: { _, _ in [] },
            currentYear: 2025
        )
        viewModel.wish = "something funny"

        await viewModel.search()

        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage == "TMDB is offline")
    }

    @Test
    func emptyWishDoesNothing() async {
        var parseCount = 0
        var searchCount = 0
        let viewModel = WishSearchViewModel(
            parseWish: { _ in
                parseCount += 1
                return noMovieFilters
            },
            searchByFilters: { _ in
                searchCount += 1
                return []
            },
            searchByText: { _, _ in
                searchCount += 1
                return []
            },
            currentYear: 2025
        )
        viewModel.wish = " \n\t "

        await viewModel.search()

        #expect(parseCount == 0)
        #expect(searchCount == 0)
        #expect(viewModel.state == .idle)
    }

    @Test
    func emptyWishClearsPreviousResults() async {
        let viewModel = WishSearchViewModel(
            parseWish: { _ in noMovieFilters },
            searchByFilters: { _ in [] },
            searchByText: { _, _ in [testMovies[0]] },
            currentYear: 2025
        )
        viewModel.wish = "a film"
        await viewModel.search()
        #expect(viewModel.movies == [testMovies[0]])

        viewModel.wish = " \n\t "
        await viewModel.search()

        #expect(viewModel.movies.isEmpty)
        #expect(viewModel.state == .idle)
        #expect(viewModel.errorMessage.isEmpty)
    }

    @Test
    func wishOver200UnicodeScalarsDoesNotCallAIOrSearch() async {
        var parseCount = 0
        var searchCount = 0
        let viewModel = WishSearchViewModel(
            parseWish: { _ in
                parseCount += 1
                return noMovieFilters
            },
            searchByFilters: { _ in
                searchCount += 1
                return []
            },
            searchByText: { _, _ in
                searchCount += 1
                return []
            },
            currentYear: 2025
        )
        viewModel.wish = String(repeating: "😀", count: 201)

        await viewModel.search()

        #expect(parseCount == 0)
        #expect(searchCount == 0)
        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage.contains("200"))
    }

    @Test
    func wishWith200UnicodeScalarsCanBeSearched() async {
        var receivedQuery = ""
        let viewModel = WishSearchViewModel(
            parseWish: { _ in noMovieFilters },
            searchByFilters: { _ in
                Issue.record("Empty filters should use text search.")
                return []
            },
            searchByText: { query, _ in
                receivedQuery = query
                return []
            },
            currentYear: 2025
        )
        viewModel.wish = String(repeating: "😀", count: 200)

        await viewModel.search()

        #expect(receivedQuery.unicodeScalars.count == 200)
        #expect(viewModel.state == .loaded)
    }

    @Test
    func nextSearchForgetsThePlainSearchReason() async {
        var parseCount = 0
        let viewModel = WishSearchViewModel(
            parseWish: { _ in
                parseCount += 1
                if parseCount == 1 {
                    throw SupabaseError(message: "AI unavailable")
                }
                return validWishFilters()
            },
            searchByFilters: { _ in [testMovies[0]] },
            searchByText: { _, _ in [testMovies[1]] },
            currentYear: 2025
        )
        viewModel.wish = "first wish"

        await viewModel.search()
        #expect(viewModel.isPlainSearch)

        viewModel.wish = "second wish"
        await viewModel.search()

        #expect(!viewModel.isPlainSearch)
        #expect(viewModel.plainSearchReason.isEmpty)
        #expect(viewModel.movies == [testMovies[0]])
    }

    private func validWishFilters() -> MovieFilters {
        return MovieFilters(
            genreIds: [genreIdComedy],
            fromYear: 1990,
            toYear: 1999,
            people: ["Keanu Reeves"],
            keywords: [],
            title: ""
        )
    }
}
