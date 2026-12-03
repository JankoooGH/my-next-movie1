import Foundation
import Observation

let maxWishUnicodeScalars = 200

@Observable
final class WishSearchViewModel {
    var wish = ""
    private(set) var state = LoadState.idle
    private(set) var movies: [Movie] = []
    private(set) var errorMessage = ""
    private(set) var filters = noMovieFilters
    private(set) var plainSearchReason = ""

    private let parseWish: MovieWishParser
    private let searchByFilters: FilteredMovieSearch
    private let searchByText: MovieSearch
    private let currentYear: Int

    init(
        parseWish: @escaping MovieWishParser,
        searchByFilters: @escaping FilteredMovieSearch,
        searchByText: @escaping MovieSearch,
        currentYear: Int = yearOfToday()
    ) {
        self.parseWish = parseWish
        self.searchByFilters = searchByFilters
        self.searchByText = searchByText
        self.currentYear = currentYear
    }

    var isPlainSearch: Bool {
        !plainSearchReason.isEmpty
    }

    var canSearch: Bool {
        !wish.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && wish.unicodeScalars.count <= maxWishUnicodeScalars
            && !isLoading
    }

    func search() async {
        let trimmedWish = wish.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedWish.isEmpty else {
            movies = []
            errorMessage = ""
            filters = noMovieFilters
            plainSearchReason = ""
            state = .idle
            return
        }
        guard wish.unicodeScalars.count <= maxWishUnicodeScalars else {
            movies = []
            errorMessage = "Your description must be 200 characters or fewer."
            filters = noMovieFilters
            plainSearchReason = ""
            state = .failed
            return
        }

        wish = trimmedWish
        state = .loading
        errorMessage = ""
        filters = noMovieFilters
        plainSearchReason = ""

        do {
            do {
                let parsedFilters = try await parseWish(trimmedWish)
                filters = validatedFilters(parsedFilters, currentYear: currentYear)
            } catch {
                plainSearchReason = "AI search failed: \(error.localizedDescription). Showing text results."
            }

            if hasAnyFilter(filters) {
                movies = try await searchByFilters(filters)
            } else {
                if plainSearchReason.isEmpty {
                    plainSearchReason = "No movie filters were found. Showing text results."
                }
                movies = try await searchByText(trimmedWish, noGenreId)
            }
            state = .loaded
        } catch {
            errorMessage = error.localizedDescription
            state = .failed
        }
    }

    private var isLoading: Bool {
        if case .loading = state {
            return true
        }
        return false
    }
}
