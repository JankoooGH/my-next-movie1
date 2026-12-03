import SwiftData

func syncSavedMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    try await removeCloudDeletions(context, cloud: cloud)
    try await mergeCloudAndDeviceMovies(context, cloud: cloud)
    try await uploadLocalMovies(context, cloud: cloud)
}

func cloudMovieFromSaved(_ savedMovie: SavedMovie) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds,
        savedAt: savedMovie.savedAt
    )
}

func movieFromCloud(_ cloudMovie: CloudSavedMovie) -> Movie {
    return Movie(
        id: cloudMovie.id,
        title: cloudMovie.title,
        overview: cloudMovie.overview,
        releaseDate: cloudMovie.releaseDate,
        posterPath: cloudMovie.posterPath,
        voteAverage: cloudMovie.voteAverage,
        genreIds: cloudMovie.genreIds
    )
}

private func removeCloudDeletions(
    _ context: ModelContext,
    cloud: SavedMoviesCloud
) async throws {
    let removedMovieIds = try context.fetch(FetchDescriptor<RemovedSavedMovie>())
        .map(\.movieId)

    for movieId in removedMovieIds {
        try await cloud.removeMovie(movieId)
        let marks = try context.fetch(
            FetchDescriptor<RemovedSavedMovie>(
                predicate: #Predicate { removedMovie in removedMovie.movieId == movieId }
            )
        )
        for mark in marks {
            context.delete(mark)
        }
    }
}

private func mergeCloudAndDeviceMovies(
    _ context: ModelContext,
    cloud: SavedMoviesCloud
) async throws {
    let pendingCloudReplacements = try await fetchAndMergeCloudMovies(context, cloud: cloud)
    for movieId in pendingCloudReplacements {
        do {
            try await cloud.removeMovie(movieId)
        } catch {
            let currentMovies = try context.fetch(
                FetchDescriptor<SavedMovie>(
                    predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
                )
            )
            let currentMarks = try context.fetch(
                FetchDescriptor<RemovedSavedMovie>(
                    predicate: #Predicate { removedMovie in removedMovie.movieId == movieId }
                )
            )
            if currentMovies.isEmpty && currentMarks.isEmpty {
                context.insert(RemovedSavedMovie(movieId: movieId))
            }
            throw error
        }

        _ = try context.fetch(
            FetchDescriptor<SavedMovie>(
                predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
            )
        )
        _ = try context.fetch(
            FetchDescriptor<RemovedSavedMovie>(
                predicate: #Predicate { removedMovie in removedMovie.movieId == movieId }
            )
        )
    }
}

private func fetchAndMergeCloudMovies(
    _ context: ModelContext,
    cloud: SavedMoviesCloud
) async throws -> [Int] {
    let cloudMovies = try await cloud.fetchMovies()
    return try reconcileCloudMovies(context, cloudMovies: cloudMovies)
}

private func reconcileCloudMovies(
    _ context: ModelContext,
    cloudMovies: [CloudSavedMovie]
) throws -> [Int] {
    let cloudMovieIds = Set(cloudMovies.map(\.id))
    let deviceMovies = try context.fetch(FetchDescriptor<SavedMovie>())
    let removedMovieIds = Set(try context.fetch(FetchDescriptor<RemovedSavedMovie>()).map(\.movieId))

    for movie in deviceMovies where movie.isInCloud && !cloudMovieIds.contains(movie.movieId) {
        context.delete(movie)
    }

    var pendingCloudReplacements: [Int] = []
    for cloudMovie in cloudMovies {
        let movieId = cloudMovie.id
        if removedMovieIds.contains(movieId) {
            continue
        }
        if let deviceMovie = deviceMovies.first(where: { $0.movieId == movieId }) {
            if !deviceMovie.isInCloud {
                pendingCloudReplacements.append(movieId)
            }
        } else {
            context.insert(
                SavedMovie(movie: movieFromCloud(cloudMovie), savedAt: cloudMovie.savedAt, isInCloud: true)
            )
        }
    }
    return pendingCloudReplacements
}

private func uploadLocalMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    let cloudMoviesToUpload = try pendingCloudMovies(context)
    guard !cloudMoviesToUpload.isEmpty else {
        return
    }
    let movieIds = cloudMoviesToUpload.map(\.id)
    let savedAtByMovieId = Dictionary(
        uniqueKeysWithValues: cloudMoviesToUpload.map { ($0.id, $0.savedAt) }
    )

    do {
        try await cloud.uploadMovies(cloudMoviesToUpload)
    } catch {
        for movieId in movieIds {
            let currentMovies = try context.fetch(
                FetchDescriptor<SavedMovie>(
                    predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
                )
            )
            let currentMarks = try context.fetch(
                FetchDescriptor<RemovedSavedMovie>(
                    predicate: #Predicate { removedMovie in removedMovie.movieId == movieId }
                )
            )
            if currentMovies.isEmpty && currentMarks.isEmpty {
                context.insert(RemovedSavedMovie(movieId: movieId))
            }
        }
        throw error
    }

    for movieId in movieIds {
        let currentMovies = try context.fetch(
            FetchDescriptor<SavedMovie>(
                predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
            )
        )
        let currentMarks = try context.fetch(
            FetchDescriptor<RemovedSavedMovie>(
                predicate: #Predicate { removedMovie in removedMovie.movieId == movieId }
            )
        )
        if let currentMovie = currentMovies.first {
            if currentMovie.savedAt == savedAtByMovieId[movieId] {
                currentMovie.isInCloud = true
            }
        } else if currentMarks.isEmpty {
            context.insert(RemovedSavedMovie(movieId: movieId))
        }
    }
}

private func pendingCloudMovies(_ context: ModelContext) throws -> [CloudSavedMovie] {
    let localMovies = try context.fetch(FetchDescriptor<SavedMovie>())
    return localMovies.filter { !$0.isInCloud }.map(cloudMovieFromSaved)
}
