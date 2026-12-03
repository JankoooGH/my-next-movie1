import MapKit

let wroclawMapRegion = MKCoordinateRegion(
    center: CLLocationCoordinate2D(latitude: 51.0956, longitude: 17.0230),
    latitudinalMeters: 15_500,
    longitudinalMeters: 14_000
)

func regionMoved(_ region: MKCoordinateRegion, to center: CLLocationCoordinate2D) -> MKCoordinateRegion {
    return MKCoordinateRegion(center: center, span: region.span)
}

func isInRegion(_ coordinate: CLLocationCoordinate2D, _ region: MKCoordinateRegion) -> Bool {
    let latitudeRadius = abs(region.span.latitudeDelta) / 2
    let longitudeRadius = abs(region.span.longitudeDelta) / 2
    return abs(coordinate.latitude - region.center.latitude) <= latitudeRadius
        && abs(coordinate.longitude - region.center.longitude) <= longitudeRadius
}
