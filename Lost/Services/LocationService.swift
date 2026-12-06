import Foundation
import CoreLocation
import Observation

/// GPS + compass. Both work with no internet: GPS only listens to satellites.
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var auth: CLAuthorizationStatus = .notDetermined
    var location: CLLocation?
    var heading: Double?           // degrees from north, nil when there's no compass (simulator)
    var onUpdate: ((CLLocation) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 3
        manager.headingFilter = 3
        manager.activityType = .fitness
        auth = manager.authorizationStatus
    }

    var granted: Bool { auth == .authorizedWhenInUse || auth == .authorizedAlways }

    func request() {
        if auth == .notDetermined { manager.requestWhenInUseAuthorization() } else { start() }
    }

    func start() {
        guard granted else { return }
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
    }

    /// Ask for one fresh fix (the "I'm here" button).
    func refresh() { manager.requestLocation() }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        auth = m.authorizationStatus
        if granted { start() }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let l = locs.last, l.horizontalAccuracy >= 0 else { return }
        location = l
        onUpdate?(l)
    }

    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        guard h.headingAccuracy >= 0 else { return }
        heading = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
}
