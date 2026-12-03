import MapKit
import Testing

@testable import MyNextMovie

@MainActor
struct CinemaMapViewModelTests {
    @Test
    func showsCinemasAtOnceByName() {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation }
        )

        #expect(namesOf(viewModel.cinemas) == [
            "DCF",
            "Helios Magnolia",
            "Kino Nowe Horyzonty",
            "Multikino Pasaż Grunwaldzki",
        ])
        #expect(viewModel.visibleRegion.center.latitude == wroclawMapRegion.center.latitude)
    }

    @Test
    func sortsByDistanceOnceUserIsFound() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { testUserLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
        #expect(viewModel.cinemas.first?.id == testCinemaDCF.id)
    }

    @Test
    func lastKnownLocationIsUsedWhenNoFreshOneComes() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation },
            lastKnownLocation: { testUserLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
        #expect(viewModel.cinemas.first?.id == testCinemaDCF.id)
    }

    @Test
    func freshLocationReplacesLastKnownOne() async {
        let lastKnownLocation = UserLocation(latitude: 51.14, longitude: 17.08, isKnown: true)
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { testUserLocation },
            lastKnownLocation: { lastKnownLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
    }

    @Test
    func saysWhenLocationIsUnavailable() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation }
        )

        #expect(!viewModel.isLocationUnavailable)
        await viewModel.locateUser()
        #expect(viewModel.isLocationUnavailable)
    }

    @Test
    func asksForLocationOnlyOnce() async {
        var locationRequestCount = 0
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: {
                locationRequestCount += 1
                return testUserLocation
            }
        )

        await viewModel.locateUserIfNeeded()
        await viewModel.locateUserIfNeeded()

        #expect(locationRequestCount == 1)
    }

    @Test
    func togglesSelection() {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation }
        )

        viewModel.toggleCinema(testCinemaDCF)
        #expect(viewModel.selectedCinemaId == testCinemaDCF.id)
        viewModel.toggleCinema(testCinemaDCF)
        #expect(viewModel.selectedCinemaId == noCinemaSelected)
    }
}

@MainActor
struct CinemaDetailViewModelTests {
    @Test
    func findsNoRouteWithoutLocation() async {
        var routeRequestCount = 0
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: fallbackUserLocation,
            findRoute: { _, _, _ in
                routeRequestCount += 1
                return noRoute
            }
        )

        await viewModel.loadRoute()

        #expect(!viewModel.canFindRoute)
        #expect(routeRequestCount == 0)
        #expect(viewModel.routeState == .idle)
    }

    @Test
    func findsRouteForSelectedTravelMode() async {
        var requestedTravelModes: [TravelMode] = []
        let route = testRoute(distance: 950, travelTime: 720)
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, travelMode in
                requestedTravelModes.append(travelMode)
                return route
            }
        )
        viewModel.travelMode = .driving

        await viewModel.loadRoute()

        #expect(requestedTravelModes == [.driving])
        #expect(viewModel.routeState == .loaded)
        #expect(viewModel.route.distanceInMeters == 950)
    }

    @Test
    func showsErrorWhenRouteFails() async {
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, _ in throw NoRouteFound() }
        )

        await viewModel.loadRoute()

        #expect(viewModel.routeState == .failed)
        #expect(viewModel.errorMessage == "Maps found no way to this cinema.")
    }

    @Test
    func routeSummaryHasTimeAndDistance() {
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, _ in noRoute }
        )

        #expect(viewModel.routeSummary(testRoute(distance: 950, travelTime: 720)) == "12 min · 950 m")
    }
}

@MainActor
private func testRoute(distance: CLLocationDistance, travelTime: TimeInterval) -> CinemaRoute {
    let coordinates = [
        CLLocationCoordinate2D(latitude: 51.0983, longitude: 17.0368),
        CLLocationCoordinate2D(latitude: 51.1031, longitude: 17.0285),
    ]
    return CinemaRoute(
        line: MKPolyline(coordinates: coordinates, count: coordinates.count),
        distanceInMeters: distance,
        travelTime: travelTime
    )
}
