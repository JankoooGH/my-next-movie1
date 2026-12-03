import SwiftUI

struct PopularMoviesPreview<Content: View>: View {
    let content: ([Movie]) -> Content

    @State private var state = LoadState.idle
    @State private var movies: [Movie] = []
    @State private var errorMessage = ""

    init(@ViewBuilder content: @escaping ([Movie]) -> Content) {
        self.content = content
    }

    var body: some View {
        Group {
            switch state {
            case .idle, .loading:
                ProgressView()
            case .loaded:
                content(movies)
            case .failed:
                ContentUnavailableView(
                    "Could not load preview",
                    systemImage: symbolNameError,
                    description: Text(errorMessage)
                )
            }
        }
        .task { await loadMovies() }
    }

    private func loadMovies() async {
        state = .loading
        do {
            movies = try await fetchPopularMovies()
            state = .loaded
        } catch {
            errorMessage = error.localizedDescription
            state = .failed
        }
    }
}
