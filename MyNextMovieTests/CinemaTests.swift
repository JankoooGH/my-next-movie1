import CoreLocation
import MapKit
import Testing

@testable import MyNextMovie

@MainActor
struct CinemaTests {
    @Test
    func sortsCinemasClosestFirst() {
        let cinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        #expect(namesOf(cinemas) == [
            "DCF",
            "Kino Nowe Horyzonty",
            "Multikino Pasaż Grunwaldzki",
            "Helios Magnolia",
        ])
    }

    @Test
    func measuresDistanceOfEveryCinema() {
        let cinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        #expect(cinemas.allSatisfy { $0.distanceInMeters >= 0 })
        #expect(cinemas.first?.distanceInMeters == distanceInMeters(
            from: userCoordinate(testUserLocation),
            to: cinemaCoordinate(testCinemaDCF)
        ))
    }

    @Test
    func sortsCinemasAtTheSameDistanceByName() {
        let first = Cinema(
            id: "first",
            name: "Cinema B",
            address: "",
            phoneNumber: "",
            website: "",
            latitude: testCinemaDCF.latitude,
            longitude: testCinemaDCF.longitude,
            distanceInMeters: 100
        )
        let second = Cinema(
            id: "second",
            name: "Cinema A",
            address: "",
            phoneNumber: "",
            website: "",
            latitude: testCinemaDCF.latitude,
            longitude: testCinemaDCF.longitude,
            distanceInMeters: 100
        )

        #expect([first, second].sorted(by: isCloser).map(\.name) == ["Cinema A", "Cinema B"])
    }

    @Test
    func findsPositionOfCinema() {
        #expect(positionOfCinema(testCinemas, cinemaId: testCinemaDCF.id) == 2)
        #expect(positionOfCinema(testCinemas, cinemaId: "missing") == cinemaNotFound)
        #expect(containsCinema(testCinemas, cinemaId: testCinemaDCF.id))
        #expect(!containsCinema(testCinemas, cinemaId: "missing"))
    }

    @Test
    func unknownDistanceIsEmptyText() {
        #expect(formattedDistance(unknownDistance).isEmpty)
        #expect(formattedDistance(850) == "850 m")
        #expect(formattedDistance(2_400) == "2.4 km")
    }

    @Test
    func phoneLinkHasOnlyDigits() throws {
        let url = try #require(phoneURL(testCinemaNoweHoryzonty))
        let phone = String(url.absoluteString.dropFirst("tel:".count))

        #expect(url.scheme == "tel")
        #expect(phone.allSatisfy { $0.isNumber || $0 == "+" })
    }

    @Test
    func noPhoneOrWebsiteMeansNoLink() {
        #expect(phoneURL(testCinemaDCF) == nil)
        #expect(websiteURL(testCinemaDCF) == nil)
        #expect(!hasPhoneNumber(testCinemaDCF))
        #expect(!hasWebsite(testCinemaDCF))
    }
}

@MainActor
struct WroclawCinemasTests {
    @Test
    func everyCinemaIsOnTheStartMap() {
        #expect(wroclawCinemas.allSatisfy {
            isInRegion(cinemaCoordinate($0), wroclawMapRegion)
        })
    }

    @Test
    func idsAreUnique() {
        #expect(Set(wroclawCinemas.map(\.id)).count == wroclawCinemas.count)
    }

    @Test
    func everyCinemaHasAddressAndWebsite() {
        #expect(wroclawCinemas.allSatisfy { !$0.address.isEmpty && hasWebsite($0) })
    }

    @Test
    func pointOutsideRegionIsNotOnTheMap() {
        let outsidePoint = CLLocationCoordinate2D(latitude: 52.0, longitude: 19.0)

        #expect(!isInRegion(outsidePoint, wroclawMapRegion))
    }
}

@MainActor
struct MapKitConversionTests {
    @Test
    func mapItemForCinemaKeepsNameAndPosition() {
        let mapItem = mapItemForCinema(testCinemaDCF)

        #expect(mapItem.name == testCinemaDCF.name)
        #expect(mapItem.location.coordinate.latitude == testCinemaDCF.latitude)
        #expect(mapItem.location.coordinate.longitude == testCinemaDCF.longitude)
    }

    @Test
    func travelModeBecomesMapKitTransportType() {
        #expect(transportTypeForMapKit(.walking) == .walking)
        #expect(transportTypeForMapKit(.driving) == .automobile)
    }
}
