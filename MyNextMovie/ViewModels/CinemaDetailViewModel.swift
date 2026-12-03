import MapKit
import Observation

@Observable
final class CinemaDetailViewModel {
    let cinema: Cinema
    let userLocation: UserLocation
    var travelMode = TravelMode.walking
    private(set) var route = noRoute
    private(set) var routeState = LoadState.idle
    private(set) var errorMessage = ""

    private let findRoute: CinemaRouteFinder

    init(
        cinema: Cinema,
        userLocation: UserLocation,
        findRoute: @escaping CinemaRouteFinder
    ) {
        self.cinema = cinema
        self.userLocation = userLocation
        self.findRoute = findRoute
    }

    var canFindRoute: Bool {
        userLocation.isKnown
    }

    func loadRoute() async {
        guard canFindRoute else {
            return
        }
        routeState = .loading
        errorMessage = ""
        do {
            route = try await findRoute(userLocation, cinema, travelMode)
            routeState = .loaded
        } catch {
            routeState = .failed
            errorMessage = error.localizedDescription
        }
    }

    func formattedTravelTime(_ travelTime: TimeInterval) -> String {
        let minutes = max(0, Int((travelTime / 60).rounded()))
        return "\(minutes) min"
    }

    func routeSummary(_ route: CinemaRoute) -> String {
        let travelTime = formattedTravelTime(route.travelTime)
        let distance = formattedDistance(route.distanceInMeters)
        guard !distance.isEmpty else {
            return travelTime
        }
        return travelTime + " \u{00B7} " + distance
    }
}
