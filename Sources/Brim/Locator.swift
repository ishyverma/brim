import CoreLocation
import Observation

/// Finds the town you are in, once, when asked. Only the town's name is kept.
@Observable final class Locator: NSObject, CLLocationManagerDelegate {
    static let shared = Locator()
    private(set) var looking = false
    @ObservationIgnored private let manager = CLLocationManager()

    func find() {
        guard !Demo.isOn, !looking else { return }
        if [.denied, .restricted].contains(manager.authorizationStatus) { return System.openSettings("com.apple.preference.security?Privacy_LocationServices") }
        looking = true
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
    }
    nonisolated func locationManager(_: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let here = l.last else { return }
        Task { @MainActor in
            let town = (try? await CLGeocoder().reverseGeocodeLocation(here))?.first?.locality
            Locator.shared.looking = false
            if let town { Prefs.shared.city = town; Weather.shared.refresh(force: true) }
        }
    }
    nonisolated func locationManager(_: CLLocationManager, didFailWithError _: any Error) { Task { @MainActor in Locator.shared.looking = false } }
}
