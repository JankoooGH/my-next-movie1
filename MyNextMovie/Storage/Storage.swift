import Foundation
import SwiftData

let maxSearchHistoryCount = 10

func fetchSavedMovies(_ context: ModelContext, movieId: Int) -> [SavedMovie] {
    var descriptor = FetchDescriptor<SavedMovie>(
        predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
    )
    descriptor.fetchLimit = 1
    do {
        return try context.fetch(descriptor)
    } catch {
        assertionFailure("Could not fetch saved movie: \(error.localizedDescription)")
        return []
    }
}

func isMovieSaved(_ context: ModelContext, movieId: Int) -> Bool {
    return !fetchSavedMovies(context, movieId: movieId).isEmpty
}

func toggleSavedMovie(_ context: ModelContext, _ movie: Movie, now: Date) {
    let savedMovies = fetchSavedMovies(context, movieId: movie.id)
    if savedMovies.isEmpty {
        for removedMovie in fetchRemovedSavedMovies(context, movieId: movie.id) {
            context.delete(removedMovie)
        }
        context.insert(SavedMovie(movie: movie, savedAt: now, isInCloud: false))
    } else {
        for savedMovie in savedMovies {
            if savedMovie.isInCloud
                && fetchRemovedSavedMovies(context, movieId: movie.id).isEmpty
            {
                context.insert(RemovedSavedMovie(movieId: movie.id))
            }
            context.delete(savedMovie)
        }
    }
}

func clearSavedMovies(_ context: ModelContext) {
    do {
        for savedMovie in try context.fetch(FetchDescriptor<SavedMovie>()) {
            context.delete(savedMovie)
        }
        for removedMovie in try context.fetch(FetchDescriptor<RemovedSavedMovie>()) {
            context.delete(removedMovie)
        }
    } catch {
        assertionFailure("Could not clear saved movies: \(error.localizedDescription)")
    }
}

func movieFromSaved(_ savedMovie: SavedMovie) -> Movie {
    return Movie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds
    )
}

func moviesFromSaved(_ savedMovies: [SavedMovie]) -> [Movie] {
    return savedMovies.map(movieFromSaved)
}

func recordSearch(_ context: ModelContext, query: String, now: Date) {
    let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
    guard !trimmedQuery.isEmpty else {
        return
    }

    let descriptor = FetchDescriptor<SearchHistoryEntry>(
        predicate: #Predicate { entry in entry.query == trimmedQuery }
    )
    do {
        if let existingEntry = try context.fetch(descriptor).first {
            existingEntry.searchedAt = now
        } else {
            context.insert(SearchHistoryEntry(query: trimmedQuery, searchedAt: now))
        }
    } catch {
        assertionFailure("Could not record search history: \(error.localizedDescription)")
        return
    }
    removeOldSearches(context)
}

func recentSearches(_ context: ModelContext) -> [SearchHistoryEntry] {
    var descriptor = FetchDescriptor<SearchHistoryEntry>(
        sortBy: [SortDescriptor(\.searchedAt, order: .reverse)]
    )
    descriptor.fetchLimit = maxSearchHistoryCount
    do {
        return try context.fetch(descriptor)
    } catch {
        assertionFailure("Could not fetch search history: \(error.localizedDescription)")
        return []
    }
}

func clearSearchHistory(_ context: ModelContext) {
    do {
        for entry in try context.fetch(FetchDescriptor<SearchHistoryEntry>()) {
            context.delete(entry)
        }
    } catch {
        assertionFailure("Could not clear search history: \(error.localizedDescription)")
    }
}

private func removeOldSearches(_ context: ModelContext) {
    let descriptor = FetchDescriptor<SearchHistoryEntry>(
        sortBy: [SortDescriptor(\.searchedAt, order: .reverse)]
    )
    do {
        let searches = try context.fetch(descriptor)
        for (index, search) in searches.enumerated() where index >= maxSearchHistoryCount {
            context.delete(search)
        }
    } catch {
        assertionFailure("Could not trim search history: \(error.localizedDescription)")
    }
}

func fetchRemovedSavedMovies(_ context: ModelContext, movieId: Int) -> [RemovedSavedMovie] {
    let descriptor = FetchDescriptor<RemovedSavedMovie>(
        predicate: #Predicate { removedMovie in removedMovie.movieId == movieId }
    )
    do {
        return try context.fetch(descriptor)
    } catch {
        assertionFailure("Could not fetch removed saved movie: \(error.localizedDescription)")
        return []
    }
}

func storeCachedResponse(_ context: ModelContext, key: String, data: Data, now: Date) {
    let descriptor = FetchDescriptor<CachedResponse>(
        predicate: #Predicate { response in response.key == key }
    )
    do {
        if let cachedResponse = try context.fetch(descriptor).first {
            cachedResponse.data = data
            cachedResponse.fetchedAt = now
        } else {
            context.insert(CachedResponse(key: key, data: data, fetchedAt: now))
        }
    } catch {
        assertionFailure("Could not store cached response: \(error.localizedDescription)")
    }
}

func cachedResponseData(_ context: ModelContext, key: String) -> Data {
    let descriptor = FetchDescriptor<CachedResponse>(
        predicate: #Predicate { response in response.key == key }
    )
    do {
        return try context.fetch(descriptor).first?.data ?? Data()
    } catch {
        assertionFailure("Could not fetch cached response: \(error.localizedDescription)")
        return Data()
    }
}

func fetchWithCacheFallback(
    _ context: ModelContext,
    key: String,
    fetch: () async throws -> Data
) async throws -> Data {
    do {
        let data = try await fetch()
        storeCachedResponse(context, key: key, data: data, now: .now)
        return data
    } catch {
        let cachedData = cachedResponseData(context, key: key)
        guard !cachedData.isEmpty else {
            throw error
        }
        return cachedData
    }
}
