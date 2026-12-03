import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

@MainActor
struct SavedMovieTests {
    @Test
    func toggleSavesThenRemoves() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        let now = Date(timeIntervalSince1970: 60)

        toggleSavedMovie(context, movie, now: now)

        #expect(isMovieSaved(context, movieId: movie.id))
        #expect(fetchSavedMovies(context, movieId: movie.id).first?.savedAt == now)

        toggleSavedMovie(context, movie, now: now.addingTimeInterval(60))

        #expect(!isMovieSaved(context, movieId: movie.id))
    }

    @Test
    func savedCopyKeepsEveryField() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]

        toggleSavedMovie(context, movie, now: Date(timeIntervalSince1970: 60))

        #expect(moviesFromSaved(fetchSavedMovies(context, movieId: movie.id)) == [movie])
    }

    @Test
    func removingMovieTheAccountHasLeavesAMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        context.insert(SavedMovie(movie: movie, savedAt: dateAtMinute(1), isInCloud: true))

        toggleSavedMovie(context, movie, now: dateAtMinute(2))

        #expect(fetchSavedMovies(context, movieId: movie.id).isEmpty)
        #expect(fetchRemovedSavedMovies(context, movieId: movie.id).count == 1)
    }

    @Test
    func removingMovieOnlyOnDeviceLeavesNoMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        context.insert(SavedMovie(movie: movie, savedAt: dateAtMinute(1), isInCloud: false))

        toggleSavedMovie(context, movie, now: dateAtMinute(2))

        #expect(fetchSavedMovies(context, movieId: movie.id).isEmpty)
        #expect(fetchRemovedSavedMovies(context, movieId: movie.id).isEmpty)
    }

    @Test
    func clearRemovesMoviesAndMarks() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        context.insert(SavedMovie(movie: testMovies[0], savedAt: dateAtMinute(1), isInCloud: false))
        context.insert(RemovedSavedMovie(movieId: testMovies[1].id))

        clearSavedMovies(context)

        #expect(try context.fetch(FetchDescriptor<SavedMovie>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<RemovedSavedMovie>()).isEmpty)
    }
}

@MainActor
struct SearchHistoryTests {
    @Test
    func newestSearchComesFirst() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: dateAtMinute(1))
        recordSearch(context, query: "alien", now: dateAtMinute(2))

        #expect(recentSearches(context).map(\.query) == ["alien", "matrix"])
    }

    @Test
    func repeatedSearchMovesToTop() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: dateAtMinute(1))
        recordSearch(context, query: "alien", now: dateAtMinute(2))
        recordSearch(context, query: "matrix", now: dateAtMinute(3))

        #expect(recentSearches(context).map(\.query) == ["matrix", "alien"])
    }

    @Test
    func emptyAndSpacesAreNotRecorded() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "", now: dateAtMinute(1))
        recordSearch(context, query: "   ", now: dateAtMinute(2))
        recordSearch(context, query: "  dune  ", now: dateAtMinute(3))

        #expect(recentSearches(context).map(\.query) == ["dune"])
    }

    @Test
    func keepsOnlyRecentSearches() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        for minute in 0..<13 {
            recordSearch(context, query: "search \(minute)", now: dateAtMinute(minute))
        }

        let searches = recentSearches(context)
        #expect(searches.count == maxSearchHistoryCount)
        #expect(searches.first?.query == "search 12")
    }

    @Test
    func clearRemovesEverything() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: dateAtMinute(1))
        recordSearch(context, query: "alien", now: dateAtMinute(2))
        clearSearchHistory(context)

        #expect(recentSearches(context).isEmpty)
    }
}

@MainActor
struct ResponseCacheTests {
    @Test
    func missingKeyGivesEmptyData() throws {
        let container = try makeTestContainer()

        #expect(cachedResponseData(container.mainContext, key: "missing").isEmpty)
    }

    @Test
    func storingAgainReplacesData() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let firstData = Data("first".utf8)
        let replacementData = Data("replacement".utf8)

        storeCachedResponse(context, key: "popular", data: firstData, now: dateAtMinute(1))
        storeCachedResponse(context, key: "popular", data: replacementData, now: dateAtMinute(2))

        #expect(cachedResponseData(context, key: "popular") == replacementData)
        let cachedCount = try context.fetchCount(FetchDescriptor<CachedResponse>())
        #expect(cachedCount == 1)
    }

    @Test
    func freshAnswerIsReturnedAndCached() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let response = Data(#"{"results":[]}"#.utf8)

        let result = try await fetchWithCacheFallback(context, key: "popular") {
            response
        }

        #expect(result == response)
        #expect(cachedResponseData(context, key: "popular") == response)
    }

    @Test
    func cachedAnswerIsReturnedWhenOffline() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let response = Data(#"{"cached":true}"#.utf8)
        storeCachedResponse(context, key: "popular", data: response, now: dateAtMinute(1))

        let result = try await fetchWithCacheFallback(context, key: "popular") {
            throw NoConnection()
        }

        #expect(result == response)
    }

    @Test
    func errorIsRethrownWhenNothingCached() async throws {
        let container = try makeTestContainer()

        await #expect(throws: NoConnection.self) {
            try await fetchWithCacheFallback(container.mainContext, key: "popular") {
                throw NoConnection()
            }
        }
    }
}

@MainActor
func makeTestContainer() throws -> ModelContainer {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    return try ModelContainer(for: Schema(storedModelTypes), configurations: [configuration])
}

private func dateAtMinute(_ minute: Int) -> Date {
    return Date(timeIntervalSince1970: 60 * Double(minute))
}
