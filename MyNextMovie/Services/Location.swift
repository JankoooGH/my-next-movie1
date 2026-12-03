import CoreLocation

private let locationRequestTimeout: Duration = .seconds(10)

func findUserLocation() async -> UserLocation {
    let session = CLServiceSession(authorization: .whenInUse)
    defer { session.invalidate() }

    return await withTaskGroup(of: UserLocation?.self, returning: UserLocation.self) { group in
        group.addTask {
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if update.authorizationDenied
                        || update.authorizationDeniedGlobally
                        || update.authorizationRestricted
                    {
                        return nil
                    }
                    if let location = update.location {
                        return UserLocation(
                            latitude: location.coordinate.latitude,
                            longitude: location.coordinate.longitude,
                            isKnown: true
                        )
                    }
                }
            } catch {
                return nil
            }
            return nil
        }

        group.addTask {
            try? await Task.sleep(for: locationRequestTimeout)
            return nil
        }

        let result = await group.next() ?? nil
        group.cancelAll()
        return result ?? fallbackUserLocation
    }
}

func lastKnownUserLocation() -> UserLocation {
    guard let location = CLLocationManager().location else {
        return fallbackUserLocation
    }
    return UserLocation(
        latitude: location.coordinate.latitude,
        longitude: location.coordinate.longitude,
        isKnown: true
    )
}
