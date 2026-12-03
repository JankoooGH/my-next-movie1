import SwiftData
import SwiftUI

@main
struct MyNextMovieApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(for: storedModelTypes)
        }
    }
}

private struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        AppTabs(
            viewModel: AccountViewModel(
                account: supabaseAccountService,
                syncSavedMovies: {
                    try await syncSavedMovies(modelContext, cloud: supabaseSavedMoviesCloud)
                },
                clearSavedMovies: {
                    clearSavedMovies(modelContext)
                }
            ),
            loadMovies: loadPopularMoviesWithCache,
            loadDetails: loadDetailsWithCache
        )
    }

    private func loadPopularMoviesWithCache() async throws -> [Movie] {
        return try await loadPopularMovies(cache: modelContext)
    }

    private func loadDetailsWithCache(movieId: Int) async throws -> MovieDetails {
        return try await loadTMDBMovieDetails(movieId: movieId, cache: modelContext)
    }
}

private struct AppTabs: View {
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<SavedMovie> { $0.isInCloud == false })
    private var moviesToSync: [SavedMovie]
    @Query private var removedMovies: [RemovedSavedMovie]
    @State private var viewModel: AccountViewModel

    let loadMovies: MovieLoader
    let loadDetails: MovieDetailsLoader

    init(
        viewModel: AccountViewModel,
        loadMovies: @escaping MovieLoader,
        loadDetails: @escaping MovieDetailsLoader
    ) {
        #if DEBUG
            viewModel.email = testAccountEmail
            viewModel.password = testAccountPassword
        #endif
        _viewModel = State(initialValue: viewModel)
        self.loadMovies = loadMovies
        self.loadDetails = loadDetails
    }

    private var pendingChangeCount: Int {
        moviesToSync.count + removedMovies.count
    }

    var body: some View {
        Group {
            if viewModel.isSignedIn {
                tabs
            } else {
                SignInView(viewModel: viewModel)
            }
        }
        .task {
            await viewModel.syncSavedMovies()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await viewModel.syncSavedMovies() }
            }
        }
        .onChange(of: pendingChangeCount) { oldCount, newCount in
            if newCount > oldCount {
                Task { await viewModel.syncSavedMovies() }
            }
        }
    }

    private var tabs: some View {
        TabView {
            Tab("Movies", systemImage: symbolNameMovies) {
                MovieListView(
                    viewModel: MovieListViewModel(loadMovies: loadMovies),
                    loadDetails: loadDetails
                )
            }
            Tab("Saved", systemImage: symbolNameBookmark) {
                SavedMoviesView(loadDetails: loadDetails)
            }
            Tab("Cinemas", systemImage: symbolNameCinema) {
                cinemaMap
            }
            Tab("Account", systemImage: symbolNameAccount) {
                AccountView(viewModel: viewModel)
            }
            Tab("Search", systemImage: symbolNameSearch, role: .search) {
                search
            }
        }
    }

    private var search: some View {
        let viewModel = SearchViewModel(searchMovies: searchTMDBMovies)
        let wishViewModel = WishSearchViewModel(
            parseWish: parseWishWithAI,
            searchByFilters: searchTMDBMoviesByFilters,
            searchByText: searchTMDBMovies
        )
        return SearchView(
            viewModel: viewModel,
            wishViewModel: wishViewModel,
            loadDetails: loadDetails
        )
    }

    private var cinemaMap: some View {
        let viewModel = CinemaMapViewModel(
            cinemas: wroclawCinemas,
            findUserLocation: findUserLocation,
            lastKnownLocation: lastKnownUserLocation
        )
        return CinemaMapView(
            viewModel: viewModel,
            findRoute: findMapKitRoute,
            placement: .tab
        )
    }
}
