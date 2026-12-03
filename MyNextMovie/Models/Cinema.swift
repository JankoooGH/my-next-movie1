import CoreLocation
import Foundation

/// Distance of a cinema before the app knows where the user is.
nonisolated let unknownDistance: CLLocationDistance = -1
nonisolated let noCinemaSelected = ""
nonisolated let cinemaNotFound = -1

nonisolated let fallbackCoordinate = CLLocationCoordinate2D(
    latitude: 51.1100,
    longitude: 17.0320
)

/// A cinema in Wrocław, a plain struct,
/// so the views and tests do not depend on `MKMapItem`.
nonisolated struct Cinema: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let address: String  // empty when unknown
    let phoneNumber: String  // empty when unknown
    let website: String  // empty when unknown
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    var distanceInMeters = unknownDistance
}

/// Where the user is. `isKnown` is false when the app does not know it.
nonisolated struct UserLocation: Equatable, Sendable {
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    let isKnown: Bool
}

nonisolated let fallbackUserLocation = UserLocation(
    latitude: fallbackCoordinate.latitude,
    longitude: fallbackCoordinate.longitude,
    isKnown: false
)

func cinemaCoordinate(_ cinema: Cinema) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(latitude: cinema.latitude, longitude: cinema.longitude)
}

func userCoordinate(_ userLocation: UserLocation) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(latitude: userLocation.latitude, longitude: userLocation.longitude)
}

func distanceInMeters(
    from firstCoordinate: CLLocationCoordinate2D,
    to secondCoordinate: CLLocationCoordinate2D
) -> CLLocationDistance {
    let firstLocation = CLLocation(
        latitude: firstCoordinate.latitude,
        longitude: firstCoordinate.longitude
    )
    let secondLocation = CLLocation(
        latitude: secondCoordinate.latitude,
        longitude: secondCoordinate.longitude
    )
    return firstLocation.distance(from: secondLocation)
}

func cinemasSortedByDistance(_ cinemas: [Cinema], from userLocation: UserLocation) -> [Cinema] {
    guard userLocation.isKnown else {
        return cinemas
            .map { cinema in
                var cinema = cinema
                cinema.distanceInMeters = unknownDistance
                return cinema
            }
            .sorted { $0.name < $1.name }
    }

    let coordinate = userCoordinate(userLocation)
    let cinemasWithDistances = cinemas.map { cinema in
        var cinema = cinema
        cinema.distanceInMeters = distanceInMeters(from: coordinate, to: cinemaCoordinate(cinema))
        return cinema
    }
    return cinemasWithDistances.sorted(by: isCloser)
}

func isCloser(_ firstCinema: Cinema, _ secondCinema: Cinema) -> Bool {
    let firstDistanceUnknown = firstCinema.distanceInMeters == unknownDistance
    let secondDistanceUnknown = secondCinema.distanceInMeters == unknownDistance
    if firstDistanceUnknown != secondDistanceUnknown {
        return !firstDistanceUnknown
    }
    if firstCinema.distanceInMeters != secondCinema.distanceInMeters {
        return firstCinema.distanceInMeters < secondCinema.distanceInMeters
    }
    return firstCinema.name < secondCinema.name
}

func positionOfCinema(_ cinemas: [Cinema], cinemaId: String) -> Int {
    return cinemas.firstIndex { $0.id == cinemaId } ?? cinemaNotFound
}

func containsCinema(_ cinemas: [Cinema], cinemaId: String) -> Bool {
    return positionOfCinema(cinemas, cinemaId: cinemaId) != cinemaNotFound
}

func formattedDistance(_ distanceInMeters: CLLocationDistance) -> String {
    guard distanceInMeters >= 0 else {
        return ""
    }
    if distanceInMeters < 1_000 {
        return "\(Int(distanceInMeters.rounded())) m"
    }
    let kilometers = distanceInMeters / 1_000
    return String(
        format: "%.1f km",
        locale: Locale(identifier: "en_US_POSIX"),
        kilometers
    )
}

func phoneURL(_ cinema: Cinema) -> URL? {
    let phoneNumber = String(
        cinema.phoneNumber.filter { $0.isNumber || $0 == "+" }
    )
    guard !phoneNumber.isEmpty else {
        return nil
    }
    return URL(string: "tel:\(phoneNumber)")
}

func hasPhoneNumber(_ cinema: Cinema) -> Bool {
    return phoneURL(cinema) != nil
}

func websiteURL(_ cinema: Cinema) -> URL? {
    guard let url = URL(string: cinema.website),
          url.scheme == "https" || url.scheme == "http"
    else {
        return nil
    }
    return url
}

func hasWebsite(_ cinema: Cinema) -> Bool {
    return websiteURL(cinema) != nil
}
