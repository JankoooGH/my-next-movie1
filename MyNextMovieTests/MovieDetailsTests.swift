import Foundation
import Testing

@testable import MyNextMovie

private let matrixDetailsJSON = """
    {
      "id": 603,
      "tagline": "Believe the unbelievable.",
      "runtime": 136,
      "credits": {
        "cast": [
          {"id": 6384, "name": "Keanu Reeves", "character": "Neo", "profile_path": "/keanu.jpg"},
          {"id": 1234, "name": "Actor Without Photo", "character": "Extra", "profile_path": null}
        ],
        "crew": [
          {"id": 9340, "name": "Lana Wachowski", "job": "Director"},
          {"id": 9340, "name": "Lana Wachowski", "job": "Writer"},
          {"id": 1392, "name": "Lilly Wachowski", "job": "Director"}
        ]
      },
      "videos": {
        "results": [
          {"key": "unofficial-key", "site": "YouTube", "type": "Trailer", "official": false},
          {"key": "official-key", "site": "YouTube", "type": "Trailer", "official": true},
          {"key": "other-site-key", "site": "Other", "type": "Trailer", "official": true}
        ]
      },
      "release_dates": {
        "results": [
          {"iso_3166_1": "PL", "release_dates": [
            {"certification": "", "release_date": "1999-03-31T00:00:00.000Z", "type": 3},
            {"certification": "16", "release_date": "1999-03-31T00:00:00.000Z", "type": 3}
          ]},
          {"iso_3166_1": "US", "release_dates": [
            {"certification": "R", "release_date": "1999-03-31T00:00:00.000Z", "type": 3}
          ]}
        ]
      },
      "watch/providers": {
        "results": {
          "PL": {
            "link": "https://www.themoviedb.org/movie/603/watch?locale=PL",
            "flatrate": [
              {"provider_id": 119, "provider_name": "Amazon Prime Video", "logo_path": "/prime.png"}
            ],
            "rent": [
              {"provider_id": 2, "provider_name": "Apple TV", "logo_path": "/apple.png"}
            ]
          }
        }
      },
      "recommendations": {
        "results": [{
          "id": 27205,
          "title": "Inception",
          "overview": "A thief enters dreams.",
          "release_date": "2010-07-15",
          "poster_path": "/inception.jpg",
          "vote_average": 8.4,
          "genre_ids": [28, 878]
        }]
      }
    }
    """

private let announcedMovieJSON = """
    {
      "id": 999,
      "tagline": "",
      "runtime": null,
      "credits": {"cast": [], "crew": []},
      "videos": {"results": []},
      "release_dates": {"results": []},
      "watch/providers": {"results": {}},
      "recommendations": {"results": []}
    }
    """

@MainActor
struct MovieDetailsDecodingTests {
    @Test
    func decodesTaglineAndRuntime() throws {
        let details = try decodeTMDBMovieDetails(Data(matrixDetailsJSON.utf8))

        #expect(details.id == 603)
        #expect(details.tagline == "Believe the unbelievable.")
        #expect(details.runtime == 136)
    }

    @Test
    func decodesCastWithAndWithoutPhoto() throws {
        let details = try decodeTMDBMovieDetails(Data(matrixDetailsJSON.utf8))

        #expect(details.credits.cast[0].profilePath == "/keanu.jpg")
        #expect(details.credits.cast[1].profilePath == nil)
    }

    @Test
    func decodesWatchProvidersUnderSlashKey() throws {
        let details = try decodeTMDBMovieDetails(Data(matrixDetailsJSON.utf8))
        let providers = try #require(details.watchProviders.results["PL"])

        #expect(providers.flatrate?.first?.providerName == "Amazon Prime Video")
        #expect(providers.rent?.first?.providerName == "Apple TV")
        #expect(providers.buy == nil)
    }

    @Test
    func decodesCountryCodeOfReleaseDates() throws {
        let details = try decodeTMDBMovieDetails(Data(matrixDetailsJSON.utf8))

        #expect(details.releaseDates.results.first?.countryCode == "PL")
    }

    @Test
    func decodesRecommendationsAsMovies() throws {
        let details = try decodeTMDBMovieDetails(Data(matrixDetailsJSON.utf8))

        #expect(details.recommendations.results.first?.title == "Inception")
        #expect(details.recommendations.results.first?.genreIds == [genreIdAction, genreIdScienceFiction])
    }

    @Test
    func decodesAnnouncedMovieWithoutRuntime() throws {
        let details = try decodeTMDBMovieDetails(Data(announcedMovieJSON.utf8))

        #expect(details.runtime == nil)
        #expect(formattedRuntime(details).isEmpty)
        #expect(!hasWatchProviders(watchProviders(details, regionCode: "PL")))
    }
}

@MainActor
struct MovieDetailsTests {
    @Test
    func runtimeInHoursAndMinutes() {
        #expect(formattedRuntime(makeMovieDetails(runtime: 136)) == "2h 16m")
        #expect(formattedRuntime(makeMovieDetails(runtime: 120)) == "2h 0m")
    }

    @Test
    func runtimeUnderAnHourHasOnlyMinutes() {
        #expect(formattedRuntime(makeMovieDetails(runtime: 45)) == "45m")
    }

    @Test
    func runtimeIsEmptyWhenUnknown() {
        #expect(formattedRuntime(makeMovieDetails(runtime: nil)).isEmpty)
        #expect(formattedRuntime(makeMovieDetails(runtime: 0)).isEmpty)
    }

    @Test
    func directorsAreListedOnceEach() {
        let details = makeMovieDetails(
            crew: [
                CrewMember(id: 1, name: "Lana Wachowski", job: "Director"),
                CrewMember(id: 1, name: "Lana Wachowski", job: "Writer"),
                CrewMember(id: 2, name: "Lilly Wachowski", job: "Director")
            ]
        )

        #expect(directorNames(details) == "Lana Wachowski, Lilly Wachowski")
    }

    @Test
    func directorsAreEmptyWithoutDirector() {
        let details = makeMovieDetails(
            crew: [CrewMember(id: 1, name: "Lana Wachowski", job: "Writer")]
        )

        #expect(directorNames(details).isEmpty)
    }

    @Test
    func certificationSkipsEmptyOnes() {
        let details = makeMovieDetails(
            releaseDates: [
                CountryReleaseDates(
                    countryCode: "PL",
                    releaseDates: [
                        ReleaseDate(
                            certification: "",
                            releaseDate: "1999-03-31T00:00:00.000Z",
                            type: releaseTypeTheatrical
                        ),
                        ReleaseDate(
                            certification: "16",
                            releaseDate: "1999-03-31T00:00:00.000Z",
                            type: releaseTypeTheatrical
                        )
                    ]
                ),
                CountryReleaseDates(
                    countryCode: "US",
                    releaseDates: [
                        ReleaseDate(
                            certification: "R",
                            releaseDate: "1999-03-31T00:00:00.000Z",
                            type: releaseTypeTheatrical
                        )
                    ]
                )
            ]
        )

        #expect(ageCertification(details, regionCode: "PL") == "16")
        #expect(ageCertification(details, regionCode: "US") == "R")
    }

    @Test
    func certificationIsEmptyForOtherCountry() {
        #expect(ageCertification(makeMovieDetails(), regionCode: "GB").isEmpty)
    }

    @Test
    func officialTrailerWins() {
        let details = makeMovieDetails(
            videos: [
                Video(key: "unofficial", site: "YouTube", type: "Trailer", official: false),
                Video(key: "official", site: "YouTube", type: "Trailer", official: true)
            ]
        )

        #expect(trailerKey(details) == "official")
    }

    @Test
    func unofficialTrailerWhenNoOfficial() {
        let details = makeMovieDetails(
            videos: [
                Video(key: "unofficial", site: "YouTube", type: "Trailer", official: false)
            ]
        )

        #expect(trailerKey(details) == "unofficial")
    }

    @Test
    func trailerOnOtherSiteIsSkipped() {
        let details = makeMovieDetails(
            videos: [
                Video(key: "other-site", site: "Vimeo", type: "Trailer", official: true)
            ]
        )

        #expect(trailerKey(details).isEmpty)
        #expect(!hasTrailer(details))
    }

    @Test
    func trailerURLPointsToYouTube() {
        let details = makeMovieDetails(
            videos: [Video(key: "trailer-key", site: "YouTube", type: "Trailer", official: true)]
        )

        #expect(trailerURL(details) == URL(string: "https://www.youtube.com/watch?v=trailer-key"))
    }

    @Test
    func factsLineAddsRuntimeAndCertification() {
        let details = makeMovieDetails(
            runtime: 136,
            releaseDates: [
                CountryReleaseDates(
                    countryCode: "PL",
                    releaseDates: [
                        ReleaseDate(
                            certification: "16",
                            releaseDate: "1999-03-31T00:00:00.000Z",
                            type: releaseTypeTheatrical
                        )
                    ]
                )
            ]
        )

        #expect(movieFactsLine(testMovies[0], details, regionCode: "PL") == "1999 · ★ 8.2 · 2h 16m · 16")
    }

    @Test
    func factsLineBeforeDetailsLoad() {
        #expect(
            movieFactsLine(testMovies[0], emptyMovieDetails, regionCode: "PL") == "1999 · ★ 8.2"
        )
    }

    @Test
    func profileURLIsNilWithoutPhoto() {
        let member = CastMember(id: 1, name: "Actor", character: "Role", profilePath: nil)
        let memberWithPhoto = CastMember(
            id: 2,
            name: "Actor",
            character: "Role",
            profilePath: "/profile.jpg"
        )

        #expect(profileURL(member) == nil)
        #expect(profileURL(memberWithPhoto) == URL(string: "https://image.tmdb.org/t/p/w185/profile.jpg"))
    }

    @Test
    func watchProvidersAreSelectedByCountry() {
        let provider = WatchProvider(providerId: 119, providerName: "Prime", logoPath: "/prime.png")
        let details = makeMovieDetails(watchProviders: ["PL": CountryWatchProviders(
            link: "https://example.com",
            flatrate: [provider],
            rent: nil,
            buy: nil
        )])

        #expect(
            watchProviders(details, regionCode: "PL").flatrate?.first?.providerName == "Prime"
        )
        #expect(hasWatchProviders(watchProviders(details, regionCode: "PL")))
        #expect(!hasWatchProviders(watchProviders(details, regionCode: "US")))
        #expect(logoURL(provider) == URL(string: "https://image.tmdb.org/t/p/w92/prime.png"))
    }
}

@MainActor
struct InCinemasTests {
    private let today = Date(timeIntervalSince1970: 1_793_923_200)

    @Test
    func recentCinemaPremiereIsInCinemas() {
        let details = releaseDetails(date: "2026-10-25T00:00:00.000Z", type: releaseTypeTheatrical)

        #expect(isInCinemas(details, regionCode: "PL", today: today))
    }

    @Test
    func limitedReleaseCountsToo() {
        let details = releaseDetails(
            date: "2026-11-01T00:00:00.000Z",
            type: releaseTypeTheatricalLimited
        )

        #expect(isInCinemas(details, regionCode: "PL", today: today))
    }

    @Test
    func oldPremiereIsNotInCinemas() {
        let details = releaseDetails(date: "2026-09-24T00:00:00.000Z", type: releaseTypeTheatrical)

        #expect(!isInCinemas(details, regionCode: "PL", today: today))
    }

    @Test
    func futurePremiereIsNotInCinemasYet() {
        let details = releaseDetails(date: "2026-11-07T00:00:00.000Z", type: releaseTypeTheatrical)

        #expect(!isInCinemas(details, regionCode: "PL", today: today))
    }

    @Test
    func digitalReleaseIsNotCinema() {
        let details = releaseDetails(date: "2026-11-01T00:00:00.000Z", type: 4)

        #expect(!isInCinemas(details, regionCode: "PL", today: today))
    }

    @Test
    func premiereInAnotherCountryDoesNotCount() {
        let details = releaseDetails(
            date: "2026-11-01T00:00:00.000Z",
            type: releaseTypeTheatrical,
            countryCode: "US"
        )

        #expect(!isInCinemas(details, regionCode: "PL", today: today))
    }

    @Test
    func unreadableDateIsNotInCinemas() {
        let details = releaseDetails(date: "not-a-date", type: releaseTypeTheatrical)

        #expect(daysSinceReleaseDay("not-a-date", today: today) == -1)
        #expect(!isInCinemas(details, regionCode: "PL", today: today))
    }

    private func releaseDetails(
        date: String,
        type: Int,
        countryCode: String = "PL"
    ) -> MovieDetails {
        return makeMovieDetails(
            releaseDates: [
                CountryReleaseDates(
                    countryCode: countryCode,
                    releaseDates: [
                        ReleaseDate(certification: "", releaseDate: date, type: type)
                    ]
                )
            ]
        )
    }
}

private func makeMovieDetails(
    runtime: Int? = nil,
    crew: [CrewMember] = [],
    videos: [Video] = [],
    releaseDates: [CountryReleaseDates] = [],
    watchProviders: [String: CountryWatchProviders] = [:]
) -> MovieDetails {
    return MovieDetails(
        id: 603,
        tagline: "",
        runtime: runtime,
        credits: Credits(cast: [], crew: crew),
        videos: VideoList(results: videos),
        releaseDates: ReleaseDateList(results: releaseDates),
        watchProviders: WatchProviderList(results: watchProviders),
        recommendations: TMDBMoviePage(results: [])
    )
}
