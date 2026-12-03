import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

@MainActor
struct SavedMoviesSyncTests {
    @Test
    func movieSavedOnDeviceGoesToAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let cloud = TestCloud()
        let movie = testMovies[0]
        context.insert(SavedMovie(movie: movie, savedAt: testDate(1), isInCloud: false))

        try await syncSavedMovies(context, cloud: cloud.service)

        #expect(cloud.movies.map(\.id) == [movie.id])
        #expect(fetchSavedMovies(context, movieId: movie.id).first?.isInCloud == true)
    }

    @Test
    func movieIsSentOnlyOnce() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let cloud = TestCloud()
        let movie = testMovies[0]
        context.insert(SavedMovie(movie: movie, savedAt: testDate(1), isInCloud: false))

        try await syncSavedMovies(context, cloud: cloud.service)
        try await syncSavedMovies(context, cloud: cloud.service)

        #expect(cloud.uploadCount == 1)
        #expect(cloud.movies.count == 1)
    }

    @Test
    func movieFromAccountComesToDevice() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let cloud = TestCloud(movies: [cloudMovie(testMovies[0], savedAt: testDate(1))])

        try await syncSavedMovies(context, cloud: cloud.service)

        let savedMovie = try #require(fetchSavedMovies(context, movieId: testMovies[0].id).first)
        #expect(movieFromSaved(savedMovie) == testMovies[0])
        #expect(savedMovie.savedAt == testDate(1))
        #expect(savedMovie.isInCloud)
    }

    @Test
    func deviceAndAccountListsAreMerged() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let deviceMovie = testMovies[0]
        let accountMovie = testMovies[1]
        let cloud = TestCloud(movies: [cloudMovie(accountMovie, savedAt: testDate(2))])
        context.insert(SavedMovie(movie: deviceMovie, savedAt: testDate(1), isInCloud: false))

        try await syncSavedMovies(context, cloud: cloud.service)

        let deviceIds = try context.fetch(FetchDescriptor<SavedMovie>()).map(\.movieId)
        #expect(Set(deviceIds) == Set([deviceMovie.id, accountMovie.id]))
        #expect(Set(cloud.movies.map(\.id)) == Set([deviceMovie.id, accountMovie.id]))
    }

    @Test
    func movieRemovedOnDeviceIsRemovedFromAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        let cloud = TestCloud(movies: [cloudMovie(movie, savedAt: testDate(1))])
        context.insert(SavedMovie(movie: movie, savedAt: testDate(1), isInCloud: true))
        toggleSavedMovie(context, movie, now: testDate(2))

        try await syncSavedMovies(context, cloud: cloud.service)

        #expect(cloud.movies.isEmpty)
        #expect(fetchRemovedSavedMovies(context, movieId: movie.id).isEmpty)
        #expect(fetchSavedMovies(context, movieId: movie.id).isEmpty)
    }

    @Test
    func movieRemovedOnAnotherDeviceIsRemovedHere() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        context.insert(SavedMovie(movie: movie, savedAt: testDate(1), isInCloud: true))

        try await syncSavedMovies(context, cloud: TestCloud().service)

        #expect(fetchSavedMovies(context, movieId: movie.id).isEmpty)
    }

    @Test
    func changesMadeOfflineAreSentWithTheNextSync() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let removedMovie = testMovies[0]
        let addedMovie = testMovies[1]
        let cloud = TestCloud(movies: [cloudMovie(removedMovie, savedAt: testDate(1))])
        context.insert(SavedMovie(movie: removedMovie, savedAt: testDate(1), isInCloud: true))
        toggleSavedMovie(context, removedMovie, now: testDate(2))
        context.insert(SavedMovie(movie: addedMovie, savedAt: testDate(3), isInCloud: false))
        cloud.isOffline = true

        await #expect(throws: NoConnection.self) {
            try await syncSavedMovies(context, cloud: cloud.service)
        }
        #expect(cloud.movies.map(\.id) == [removedMovie.id])

        cloud.isOffline = false
        try await syncSavedMovies(context, cloud: cloud.service)

        #expect(cloud.movies.map(\.id) == [addedMovie.id])
        #expect(fetchRemovedSavedMovies(context, movieId: removedMovie.id).isEmpty)
        #expect(fetchSavedMovies(context, movieId: addedMovie.id).first?.isInCloud == true)
    }

    @Test
    func movieRemovedAndSavedAgainOfflineStays() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        let originalSavedAt = testDate(1)
        let newSavedAt = testDate(2)
        let cloud = TestCloud(movies: [cloudMovie(movie, savedAt: originalSavedAt)])
        context.insert(SavedMovie(movie: movie, savedAt: originalSavedAt, isInCloud: true))
        toggleSavedMovie(context, movie, now: newSavedAt)
        toggleSavedMovie(context, movie, now: newSavedAt)

        try await syncSavedMovies(context, cloud: cloud.service)

        #expect(cloud.movies.count == 1)
        #expect(cloud.movies.first?.savedAt == newSavedAt)
        #expect(fetchRemovedSavedMovies(context, movieId: movie.id).isEmpty)
        #expect(fetchSavedMovies(context, movieId: movie.id).first?.isInCloud == true)
    }
}

@MainActor
struct CloudSavedMovieTests {
    @Test
    func encodesColumnNamesInSnakeCase() throws {
        let cloudMovie = cloudMovie(testMovies[0], savedAt: testDate(1))
        let data = try JSONEncoder().encode(cloudMovie)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(json["release_date"] != nil)
        #expect(json["poster_path"] != nil)
        #expect(json["vote_average"] != nil)
        #expect(json["genre_ids"] != nil)
        #expect(json["saved_at"] != nil)
    }

    @Test
    func cloudCopyKeepsEveryMovieField() {
        let savedMovie = SavedMovie(movie: testMovies[0], savedAt: testDate(1), isInCloud: false)

        #expect(movieFromCloud(cloudMovieFromSaved(savedMovie)) == testMovies[0])
    }
}

@MainActor
private final class TestCloud {
    var movies: [CloudSavedMovie]
    var isOffline = false
    var uploadCount = 0

    init(movies: [CloudSavedMovie] = []) {
        self.movies = movies
    }

    var service: SavedMoviesCloud {
        SavedMoviesCloud(
            fetchMovies: {
                if self.isOffline {
                    throw NoConnection()
                }
                return self.movies.sorted { $0.savedAt > $1.savedAt }
            },
            uploadMovies: { cloudMovies in
                if self.isOffline {
                    throw NoConnection()
                }
                self.uploadCount += 1
                for cloudMovie in cloudMovies where !self.movies.contains(where: { $0.id == cloudMovie.id }) {
                    self.movies.append(cloudMovie)
                }
            },
            removeMovie: { movieId in
                if self.isOffline {
                    throw NoConnection()
                }
                self.movies.removeAll { $0.id == movieId }
            }
        )
    }
}

private func cloudMovie(_ movie: Movie, savedAt: Date) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: movie.id,
        title: movie.title,
        overview: movie.overview,
        releaseDate: movie.releaseDate,
        posterPath: movie.posterPath,
        voteAverage: movie.voteAverage,
        genreIds: movie.genreIds,
        savedAt: savedAt
    )
}

private func testDate(_ minute: Int) -> Date {
    return Date(timeIntervalSince1970: TimeInterval(minute * 60))
}
