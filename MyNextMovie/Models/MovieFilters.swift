import Foundation

nonisolated struct MovieFilters: Codable, Equatable, Sendable {
    let genreIds: [Int]
    let fromYear: Int
    let toYear: Int
    let people: [String]
    let keywords: [String]
    let title: String
}

let noYear = 0
let earliestMovieYear = 1880
let yearsAheadOfToday = 5
let maxFilterValues = 3

let noMovieFilters = MovieFilters(
    genreIds: [],
    fromYear: noYear,
    toYear: noYear,
    people: [],
    keywords: [],
    title: ""
)

func yearOfToday() -> Int {
    return Calendar.current.component(.year, from: .now)
}

func validatedFilters(_ filters: MovieFilters, currentYear: Int) -> MovieFilters {
    let validGenreIds = Set(genreTable.map(\.id))
    var seenGenreIds: Set<Int> = []
    let genreIds = filters.genreIds
        .filter { validGenreIds.contains($0) && seenGenreIds.insert($0).inserted }
        .prefix(maxFilterValues)

    let latestMovieYear = currentYear + yearsAheadOfToday
    var fromYear = validatedYear(filters.fromYear, latestMovieYear: latestMovieYear)
    var toYear = validatedYear(filters.toYear, latestMovieYear: latestMovieYear)
    if fromYear != noYear && toYear != noYear && fromYear > toYear {
        swap(&fromYear, &toYear)
    }

    return MovieFilters(
        genreIds: Array(genreIds),
        fromYear: fromYear,
        toYear: toYear,
        people: cleanedFilterNames(filters.people),
        keywords: cleanedFilterNames(filters.keywords),
        title: filters.title.trimmingCharacters(in: .whitespacesAndNewlines)
    )
}

func hasAnyFilter(_ filters: MovieFilters) -> Bool {
    let hasKnownGenre = filters.genreIds.contains {
        positionInGenreTable($0) != genreNotInTable
    }
    return hasKnownGenre
        || filters.fromYear != noYear
        || filters.toYear != noYear
        || filters.people.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        || filters.keywords.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        || !filters.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}

func moviesMatchingFilters(_ movies: [Movie], _ filters: MovieFilters) -> [Movie] {
    return movies.filter { movie in
        let matchesGenre = filters.genreIds.isEmpty
            || movie.genreIds.contains { filters.genreIds.contains($0) }
        guard matchesGenre else {
            return false
        }

        guard filters.fromYear != noYear || filters.toYear != noYear else {
            return true
        }
        guard let year = Int(releaseYear(movie)) else {
            return false
        }
        if filters.fromYear != noYear && year < filters.fromYear {
            return false
        }
        if filters.toYear != noYear && year > filters.toYear {
            return false
        }
        return true
    }
}

func filtersSummary(_ filters: MovieFilters) -> String {
    var parts: [String] = []
    if !filters.genreIds.isEmpty {
        parts.append(filters.genreIds.map(genreName).joined(separator: ", "))
    }
    if filters.fromYear != noYear || filters.toYear != noYear {
        parts.append(yearRangeText(fromYear: filters.fromYear, toYear: filters.toYear))
    }
    if !filters.people.isEmpty {
        parts.append(filters.people.joined(separator: ", "))
    }
    if !filters.keywords.isEmpty {
        parts.append(filters.keywords.joined(separator: ", "))
    }
    if !filters.title.isEmpty {
        parts.append(filters.title)
    }
    return parts.joined(separator: " \u{00B7} ")
}

func yearRangeText(fromYear: Int, toYear: Int) -> String {
    if fromYear != noYear && toYear != noYear {
        return "\(fromYear)\u{2013}\(toYear)"
    }
    if fromYear != noYear {
        return "\(fromYear) or later"
    }
    if toYear != noYear {
        return "up to \(toYear)"
    }
    return "Any year"
}

private func validatedYear(_ year: Int, latestMovieYear: Int) -> Int {
    guard year == noYear || (earliestMovieYear...latestMovieYear).contains(year) else {
        return noYear
    }
    return year
}

private func cleanedFilterNames(_ names: [String]) -> [String] {
    var seenNames: Set<String> = []
    return names.compactMap { name in
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return nil
        }
        let comparisonName = trimmedName.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        guard seenNames.insert(comparisonName).inserted else {
            return nil
        }
        return trimmedName
    }
    .prefix(maxFilterValues)
    .map { $0 }
}
