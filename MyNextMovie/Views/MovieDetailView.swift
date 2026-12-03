import SwiftData
import SwiftUI

private let backdropHeight: CGFloat = 440
private let backdropBlurRadius: CGFloat = 40
private let posterWidthOnBackdrop: CGFloat = 200
private let posterShadowColor = Color.black.opacity(0.35)
private let posterShadowRadius: CGFloat = 20
private let posterShadowOffset: CGFloat = 10

struct MovieDetailView: View {
    let movie: Movie
    @State private var viewModel: MovieDetailViewModel
    @State private var isShowingCinemas = false

    init(movie: Movie, loadDetails: @escaping MovieDetailsLoader) {
        self.movie = movie
        _viewModel = State(
            initialValue: MovieDetailViewModel(movieId: movie.id, loadDetails: loadDetails)
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacingExtraLarge) {
                MovieBackdrop(movie: movie)
                MovieInfo(movie: movie, details: viewModel.details).padding(.horizontal)
                nowInCinemasButton.padding(.horizontal)
                detailContent.padding(.horizontal)
            }
            .padding(.bottom, spacingHuge)
        }
        .ignoresSafeArea(edges: .top)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            SaveMovieButton(movie: movie)
        }
        .task { await viewModel.loadIfNeeded() }
        .sheet(isPresented: $isShowingCinemas) {
            let cinemaMapViewModel = CinemaMapViewModel(
                cinemas: wroclawCinemas,
                findUserLocation: findUserLocation,
                lastKnownLocation: lastKnownUserLocation
            )
            CinemaMapView(
                viewModel: cinemaMapViewModel,
                findRoute: findMapKitRoute,
                placement: .sheet
            )
        }
    }

    @ViewBuilder
    private var nowInCinemasButton: some View {
        if isInCinemas(viewModel.details, regionCode: watchRegionCode, today: .now) {
            Button {
                isShowingCinemas = true
            } label: {
                VStack(alignment: .leading, spacing: spacingSmall) {
                    Label("Now in Cinemas", systemImage: symbolNameCinema)
                        .font(.headline)
                    Text("See the cinemas near you. Showtimes are on each cinema's website.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(spacingLarge)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: posterCornerRadius))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, spacingLarge)
        case .loaded:
            MovieDetailSections(details: viewModel.details)
        case .failed:
            ErrorView(title: "Could not load movie details", message: viewModel.errorMessage) {
                Task { await viewModel.load() }
            }
        }
    }
}

/// The poster, sharp, on top of itself stretched to the screen width and blurred.
private struct MovieBackdrop: View {
    let movie: Movie

    var body: some View {
        GeometryReader { geometry in
            BlurredPoster(movie: movie, backdropSize: geometry.size)
        }
        .frame(height: backdropHeight)
        .clipped()
        .overlay { fadeToBackground }
        .overlay(alignment: .bottom) { sharpPoster }
    }

    private var fadeToBackground: some View {
        LinearGradient(
            colors: [.clear, Color(.systemBackground)],
            startPoint: .center,
            endPoint: .bottom
        )
    }

    private var sharpPoster: some View {
        PosterView(movie: movie)
            .frame(width: posterWidthOnBackdrop)
            .shadow(color: posterShadowColor, radius: posterShadowRadius, y: posterShadowOffset)
    }
}

private struct BlurredPoster: View {
    let movie: Movie
    let backdropSize: CGSize

    var body: some View {
        PosterView(movie: movie, cornerRadius: 0)
            .frame(width: backdropSize.width)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: backdropSize.width, height: backdropSize.height)
            .blur(radius: backdropBlurRadius, opaque: true)
    }
}

/// Title, year and rating, genres and overview under the backdrop.
private struct MovieInfo: View {
    let movie: Movie
    let details: MovieDetails

    var body: some View {
        VStack(alignment: .leading, spacing: spacingLarge) {
            heading
            GenreRow(genreIds: knownGenreIds(movie))
            overview
            director
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: spacingSmall) {
            Text(movie.title)
                .font(.system(.largeTitle, design: .serif, weight: .bold))
            if !details.tagline.isEmpty {
                Text(details.tagline)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
            }
            Text(movieFactsLine(movie, details, regionCode: watchRegionCode))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var overview: some View {
        if !movie.overview.isEmpty {
            VStack(alignment: .leading, spacing: spacingSmall) {
                Text("Overview")
                    .font(.headline)
                Text(movie.overview)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var director: some View {
        let names = directorNames(details)
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: spacingSmall) {
                Text("Directed by")
                    .font(.headline)
                Text(names)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Genre chips in one row that scrolls sideways when they do not fit.
private struct GenreRow: View {
    let genreIds: [Int]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: spacingSmall) {
                ForEach(genreIds, id: \.self) { genreId in
                    GenreChip(genreId: genreId)
                }
            }
        }
        .scrollClipDisabled()
    }
}

#Preview {
    PopularMoviesPreview { movies in
        if let movie = movies.first {
            NavigationStack {
                MovieDetailView(movie: movie, loadDetails: fetchMovieDetails)
            }
        } else {
            ContentUnavailableView("No movies", systemImage: symbolNameMovies)
        }
    }
    .modelContainer(for: storedModelTypes, inMemory: true)
}
