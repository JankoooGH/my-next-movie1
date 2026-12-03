import MapKit
import Observation

@Observable
final class CinemaMapViewModel {
    private(set) var cinemas: [Cinema]
    private(set) var userLocation: UserLocation
    private(set) var isLocating = false
    var selectedCinemaId = noCinemaSelected
    var visibleRegion = wroclawMapRegion

    private let findUserLocation: UserLocationFinder
    private var hasRequestedUserLocation = false
    private var hasFinishedUserLocationRequest = false

    init(
        cinemas: [Cinema],
        findUserLocation: @escaping UserLocationFinder,
        lastKnownLocation: @escaping LastKnownLocationReader = { fallbackUserLocation }
    ) {
        self.findUserLocation = findUserLocation
        let lastKnownUserLocation = lastKnownLocation()
        userLocation = lastKnownUserLocation
        self.cinemas = cinemasSortedByDistance(cinemas, from: lastKnownUserLocation)
    }

    var isLocationUnavailable: Bool {
        hasFinishedUserLocationRequest && !userLocation.isKnown
    }

    func locateUser() async {
        hasRequestedUserLocation = true
        isLocating = true
        let freshLocation = await findUserLocation()
        if freshLocation.isKnown || !userLocation.isKnown {
            userLocation = freshLocation
        }
        cinemas = cinemasSortedByDistance(cinemas, from: userLocation)
        hasFinishedUserLocationRequest = true
        isLocating = false
    }

    func locateUserIfNeeded() async {
        guard !hasRequestedUserLocation else {
            return
        }
        await locateUser()
    }

    func toggleCinema(_ cinema: Cinema) {
        if selectedCinemaId == cinema.id {
            selectedCinemaId = noCinemaSelected
        } else {
            selectedCinemaId = cinema.id
        }
    }

    func selectCinema(_ cinemaId: String?) {
        selectedCinemaId = cinemaId ?? noCinemaSelected
    }
}
