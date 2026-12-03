import Foundation

nonisolated struct MovieDetails: Decodable {
    let id: Int
    let tagline: String
    let runtime: Int?
    let credits: Credits
    let videos: VideoList
    let releaseDates: ReleaseDateList
    let watchProviders: WatchProviderList
    let recommendations: TMDBMoviePage

    enum CodingKeys: String, CodingKey {
        case id
        case tagline
        case runtime
        case credits
        case videos
        case releaseDates
        case watchProviders = "watch/providers"
        case recommendations
    }
}

nonisolated struct Credits: Decodable {
    let cast: [CastMember]
    let crew: [CrewMember]
}

nonisolated struct CastMember: Decodable, Identifiable {
    let id: Int
    let name: String
    let character: String
    let profilePath: String?
}

nonisolated struct CrewMember: Decodable {
    let id: Int
    let name: String
    let job: String
}

nonisolated struct VideoList: Decodable {
    let results: [Video]
}

nonisolated struct Video: Decodable {
    let key: String
    let site: String
    let type: String
    let official: Bool
}

nonisolated struct ReleaseDateList: Decodable {
    let results: [CountryReleaseDates]
}

nonisolated struct CountryReleaseDates: Decodable {
    let countryCode: String
    let releaseDates: [ReleaseDate]

    enum CodingKeys: String, CodingKey {
        case countryCode = "iso31661"
        case releaseDates
    }
}

nonisolated struct ReleaseDate: Decodable {
    let certification: String
    let releaseDate: String
    let type: Int
}

nonisolated struct WatchProviderList: Decodable {
    let results: [String: CountryWatchProviders]
}

nonisolated struct CountryWatchProviders: Decodable {
    let link: String
    let flatrate: [WatchProvider]?
    let rent: [WatchProvider]?
    let buy: [WatchProvider]?
}

nonisolated struct WatchProvider: Decodable, Identifiable {
    let providerId: Int
    let providerName: String
    let logoPath: String?

    var id: Int { return providerId }
}

let emptyMovieDetails = MovieDetails(
    id: 0,
    tagline: "",
    runtime: nil,
    credits: Credits(cast: [], crew: []),
    videos: VideoList(results: []),
    releaseDates: ReleaseDateList(results: []),
    watchProviders: WatchProviderList(results: [:]),
    recommendations: TMDBMoviePage(results: [])
)

let noWatchProviders = CountryWatchProviders(link: "", flatrate: nil, rent: nil, buy: nil)

let watchRegionCode = Locale.current.region?.identifier ?? "PL"
let releaseTypeTheatricalLimited = 2
let releaseTypeTheatrical = 3
let typicalCinemaRunInDays = 42

func isInCinemas(_ details: MovieDetails, regionCode: String, today: Date) -> Bool {
    guard let countryDates = details.releaseDates.results.first(where: { $0.countryCode == regionCode })
    else {
        return false
    }
    return countryDates.releaseDates.contains { release in
        guard release.type == releaseTypeTheatricalLimited
            || release.type == releaseTypeTheatrical
        else {
            return false
        }
        let daysSinceRelease = daysSinceReleaseDay(release.releaseDate, today: today)
        return (0...typicalCinemaRunInDays).contains(daysSinceRelease)
    }
}

func daysSinceReleaseDay(_ releaseDate: String, today: Date) -> Int {
    let releaseDay = String(releaseDate.prefix(10))
    guard releaseDay.count == 10,
          let parsedReleaseDay = try? Date.ISO8601FormatStyle().year().month().day().parse(releaseDay)
    else {
        return -1
    }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let startOfReleaseDay = calendar.startOfDay(for: parsedReleaseDay)
    let startOfToday = calendar.startOfDay(for: today)
    guard let days = calendar.dateComponents([.day], from: startOfReleaseDay, to: startOfToday).day,
          days >= 0
    else {
        return -1
    }
    return days
}

private let youtubeWatchURL = "https://www.youtube.com/watch"
private let castProfileBaseURL = "https://image.tmdb.org/t/p/w185"
private let providerLogoBaseURL = "https://image.tmdb.org/t/p/w92"

func formattedRuntime(_ details: MovieDetails) -> String {
    guard let runtime = details.runtime, runtime > 0 else {
        return ""
    }
    let hours = runtime / 60
    let minutes = runtime % 60
    if hours == 0 {
        return "\(minutes)m"
    }
    return "\(hours)h \(minutes)m"
}

func directorNames(_ details: MovieDetails) -> String {
    var names: [String] = []
    var seenNames: Set<String> = []
    for member in details.credits.crew {
        if member.job == "Director" && seenNames.insert(member.name).inserted {
            names.append(member.name)
        }
    }
    return names.joined(separator: ", ")
}

func ageCertification(_ details: MovieDetails, regionCode: String) -> String {
    guard let countryDates = details.releaseDates.results.first(where: { $0.countryCode == regionCode })
    else {
        return ""
    }
    for releaseDate in countryDates.releaseDates {
        if !releaseDate.certification.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return releaseDate.certification
        }
    }
    return ""
}

func trailerKey(_ details: MovieDetails) -> String {
    let trailers = details.videos.results.filter { $0.site == "YouTube" && $0.type == "Trailer" }
    if let officialTrailer = trailers.first(where: \.official) {
        return officialTrailer.key
    }
    return trailers.first?.key ?? ""
}

func trailerURL(_ details: MovieDetails) -> URL? {
    let key = trailerKey(details)
    guard !key.isEmpty,
          var components = URLComponents(string: youtubeWatchURL)
    else {
        return nil
    }
    components.queryItems = [URLQueryItem(name: "v", value: key)]
    return components.url
}

func hasTrailer(_ details: MovieDetails) -> Bool {
    return trailerURL(details) != nil
}

func movieFactsLine(_ movie: Movie, _ details: MovieDetails, regionCode: String) -> String {
    var parts = [yearAndRating(movie)]
    let runtime = formattedRuntime(details)
    let certification = ageCertification(details, regionCode: regionCode)
    if !runtime.isEmpty {
        parts.append(runtime)
    }
    if !certification.isEmpty {
        parts.append(certification)
    }
    return parts.joined(separator: textSeparator)
}

func watchProviders(_ details: MovieDetails, regionCode: String) -> CountryWatchProviders {
    return details.watchProviders.results[regionCode] ?? noWatchProviders
}

func hasWatchProviders(_ countryProviders: CountryWatchProviders) -> Bool {
    return !(countryProviders.flatrate ?? []).isEmpty
        || !(countryProviders.rent ?? []).isEmpty
        || !(countryProviders.buy ?? []).isEmpty
}

func profileURL(_ castMember: CastMember) -> URL? {
    guard let profilePath = castMember.profilePath, !profilePath.isEmpty else {
        return nil
    }
    return URL(string: castProfileBaseURL + profilePath)
}

func logoURL(_ provider: WatchProvider) -> URL? {
    guard let logoPath = provider.logoPath, !logoPath.isEmpty else {
        return nil
    }
    return URL(string: providerLogoBaseURL + logoPath)
}
