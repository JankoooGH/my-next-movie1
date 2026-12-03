import SwiftData
import SwiftUI

struct SavedMoviesView: View {
    @Query(sort: \SavedMovie.savedAt, order: .reverse) private var savedMovies: [SavedMovie]
    let loadDetails: MovieDetailsLoader

    init(loadDetails: @escaping MovieDetailsLoader) {
        self.loadDetails = loadDetails
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Saved")
                .navigationDestination(for: Movie.self) {
                    MovieDetailView(movie: $0, loadDetails: loadDetails)
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if savedMovies.isEmpty {
            ContentUnavailableView(
                "No saved movies",
                systemImage: symbolNameBookmark,
                description: Text("Save a movie with the bookmark on its details screen.")
            )
        } else {
            MovieGrid(title: "Watch Later", movies: moviesFromSaved(savedMovies))
        }
    }
}

struct SaveMovieButton: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var savedCopies: [SavedMovie]

    private let movie: Movie

    init(movie: Movie) {
        self.movie = movie
        let movieId = movie.id
        _savedCopies = Query(
            filter: #Predicate { savedMovie in savedMovie.movieId == movieId }
        )
    }

    private var isSaved: Bool {
        !savedCopies.isEmpty
    }

    var body: some View {
        Button {
            toggleSavedMovie(modelContext, movie, now: .now)
        } label: {
            Image(systemName: isSaved ? symbolNameBookmarkFill : symbolNameBookmark)
        }
        .accessibilityLabel(isSaved ? "Remove from Saved" : "Save movie")
    }
}

#Preview {
    SavedMoviesView(loadDetails: fetchMovieDetails)
        .modelContainer(for: storedModelTypes, inMemory: true)
}
