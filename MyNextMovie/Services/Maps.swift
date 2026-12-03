import CoreLocation
import MapKit

typealias UserLocationFinder = () async -> UserLocation
typealias LastKnownLocationReader = () -> UserLocation

enum TravelMode: String, CaseIterable, Hashable, Sendable {
    case walking
    case driving
}

struct CinemaRoute {
    let line: MKPolyline
    let distanceInMeters: CLLocationDistance
    let travelTime: TimeInterval
}

let noRoute = CinemaRoute(
    line: MKPolyline(coordinates: [CLLocationCoordinate2D](), count: 0),
    distanceInMeters: unknownDistance,
    travelTime: 0
)

struct NoRouteFound: LocalizedError, Sendable {
    var errorDescription: String? { "Maps found no way to this cinema." }
}

typealias CinemaRouteFinder =
    @MainActor (UserLocation, Cinema, TravelMode) async throws -> CinemaRoute

func findMapKitRoute(
    userLocation: UserLocation,
    cinema: Cinema,
    travelMode: TravelMode
) async throws -> CinemaRoute {
    let request = MKDirections.Request()
    request.source = MKMapItem(location: CLLocation(
        latitude: userLocation.latitude,
        longitude: userLocation.longitude
    ), address: nil)
    request.destination = mapItemForCinema(cinema)
    request.transportType = transportTypeForMapKit(travelMode)

    let response = try await MKDirections(request: request).calculate()
    guard let route = response.routes.first else {
        throw NoRouteFound()
    }
    return CinemaRoute(
        line: route.polyline,
        distanceInMeters: route.distance,
        travelTime: route.expectedTravelTime
    )
}

func mapItemForCinema(_ cinema: Cinema) -> MKMapItem {
    let address = cinema.address.isEmpty
        ? nil
        : MKAddress(fullAddress: cinema.address, shortAddress: nil)
    let mapItem = MKMapItem(location: CLLocation(
        latitude: cinema.latitude,
        longitude: cinema.longitude
    ), address: address)
    mapItem.name = cinema.name
    return mapItem
}

func transportTypeForMapKit(_ travelMode: TravelMode) -> MKDirectionsTransportType {
    switch travelMode {
    case .walking:
        return .walking
    case .driving:
        return .automobile
    }
}

func openCinemaInMaps(_ cinema: Cinema, travelMode: TravelMode) {
    let directionsMode: String
    switch travelMode {
    case .walking:
        directionsMode = MKLaunchOptionsDirectionsModeWalking
    case .driving:
        directionsMode = MKLaunchOptionsDirectionsModeDriving
    }
    _ = mapItemForCinema(cinema).openInMaps(
        launchOptions: [MKLaunchOptionsDirectionsModeKey: directionsMode]
    )
}

func findLookAroundScene(_ cinema: Cinema) async -> MKLookAroundScene? {
    do {
        return try await MKLookAroundSceneRequest(mapItem: mapItemForCinema(cinema)).scene
    } catch {
        return nil
    }
}
