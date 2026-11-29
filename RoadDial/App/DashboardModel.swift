import CoreLocation
import SwiftUI

final class DashboardModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var feed = SpeedFeed()
    @Published private(set) var message: String?
    @Published private(set) var navigationFix: NavigationFix?
    @Published private(set) var compass: (degrees: Double, date: Date)?
    let monitor: TeslaProbe
    private let preferences: UserDefaults
    private var sessionStart = Date()
    private var latestFixTime: Date?
    private var headingOrientation: CLDeviceOrientation = .portrait
    private var gps: CLLocationManager?

    func currentPoint(at now: Date) -> RoadPoint? {
        guard foreground, let fix = navigationFix, NavigationFix.isFresh(fix.date, at: now) else { return nil }
        return fix.point
    }

    func direction(at now: Date) -> MapDirection? {
        if currentPoint(at: now) != nil, let course = navigationFix?.course {
            return MapDirection(degrees: course, source: .course)
        }
        if foreground, let compass, NavigationFix.isFresh(compass.date, at: now) {
            return MapDirection(degrees: compass.degrees, source: .compass)
        }
        return nil
    }

    func demoFraction(for route: DashboardRoute) -> Double {
        DemoDrive.progress(elapsed: ProcessInfo.processInfo.systemUptime - demoStart, distance: route.distance)
    }

    func setHeadingOrientation(_ orientation: CLDeviceOrientation) {
        headingOrientation = orientation
        gps?.headingOrientation = orientation
    }

    private func clearPosition() {
        navigationFix = nil
        compass = nil
        latestFixTime = nil
        sessionStart = Date()
    }
    private var foreground = false
    private var movementObserved = false
    private var demoStart = ProcessInfo.processInfo.systemUptime

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        monitor = TeslaProbe(preferences: preferences)
        super.init()
        let lastSource = preferences.string(forKey: "dashboard.source").flatMap(InputSource.init(rawValue:))
        restoreSource = InputSource(rawValue: preferences.string(forKey: "dashboard.sourceBeforeDemo") ?? "") ?? .monitor
        feed.reset(to: lastSource ?? .monitor, at: Date())
    }

    private var restoreSource: InputSource = .monitor

    func mayOpenSetup(at date: Date) -> Bool {
        if feed.source == .demo { return !movementObserved }
        if let gear = signals(at: date).gear, gear.rawValue != "P" { return false }
        if case let .live(speed) = reading(at: date) { return speed < 0.5 }
        return !movementObserved
    }

    func observeMovement(at date: Date) {
        guard feed.source != .demo, case let .live(speed) = reading(at: date) else { return }
        movementObserved = speed >= 0.5 || signals(at: date).gear.map { $0.rawValue != "P" } == true
    }

    func exitDemo() { choose(monitor.hasSavedVehicle && restoreSource != .demo ? restoreSource : .monitor) }

    func choose(_ source: InputSource) {
        guard source != feed.source else { return }
        observeMovement(at: Date())
        if source == .demo {
            restoreSource = feed.source
            preferences.set(restoreSource.rawValue, forKey: "dashboard.sourceBeforeDemo")
        }
        preferences.set(source.rawValue, forKey: "dashboard.source")
        reset(source)
    }

    func setForeground(_ active: Bool) {
        guard foreground != active else { return }
        foreground = active
        reset(feed.source)
    }

    private func reset(_ source: InputSource) {
        monitor.suspend()
        gps?.delegate = nil
        gps?.stopUpdatingLocation()
        gps?.stopUpdatingHeading()
        clearPosition()
        gps = nil
        message = nil
        feed.reset(to: source, at: Date())
        demoStart = ProcessInfo.processInfo.systemUptime
        guard foreground, source != .demo else { return }
        if source == .monitor { monitor.activate(); return }
        let manager = CLLocationManager()
        gps = manager
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.headingOrientation = headingOrientation
        manager.delegate = self
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        updatePermission(manager)
    }

    private func updatePermission(_ manager: CLLocationManager) {
        guard gps === manager, foreground else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            message = nil
            manager.startUpdatingLocation()
            if CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
        case .denied, .restricted:
            manager.stopUpdatingLocation()
            manager.stopUpdatingHeading()
            clearPosition()
            feed.reset(to: feed.source, at: Date())
            message = "Location access unavailable"
        case .notDetermined:
            message = "Waiting for location access"
        @unknown default:
            feed.reset(to: feed.source, at: Date())
            message = "Location unavailable"
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        updatePermission(manager)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === gps, foreground,
              manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways,
              let fix = locations.max(by: { $0.timestamp < $1.timestamp }) else { return }
        let now = Date()
        guard (fix.timestamp >= sessionStart || NavigationFix.isFresh(fix.timestamp, at: now)), fix.timestamp <= now,
              latestFixTime.map({ fix.timestamp > $0 }) ?? true else { return }
        latestFixTime = fix.timestamp
        navigationFix = NavigationFix(point: RoadPoint(fix.coordinate), date: fix.timestamp,
                                      accuracy: fix.horizontalAccuracy, course: fix.course,
                                      courseAccuracy: fix.courseAccuracy, speed: fix.speed)
        if navigationFix == nil {
            message = manager.accuracyAuthorization == .reducedAccuracy ? "Enable Precise Location for the position marker." : "Waiting for a more accurate iPhone location."
        } else { message = nil }
        let speed = SpeedFeed.gpsSpeed(fix.speed, speedAccuracy: fix.speedAccuracy,
                                       horizontalAccuracy: fix.horizontalAccuracy)
        feed.accept(speed, measuredAt: fix.timestamp, now: Date(), from: feed.source)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading heading: CLHeading) {
        guard manager === gps, foreground, heading.timestamp >= sessionStart,
              heading.timestamp <= Date(),
              compass.map({ heading.timestamp >= $0.date }) ?? true else { return }
        guard (0...45).contains(heading.headingAccuracy), (0..<360).contains(heading.trueHeading) else {
            compass = nil
            return
        }
        compass = (heading.trueHeading, heading.timestamp)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === gps else { return }
        if (error as? CLError)?.code == .headingFailure {
            compass = nil
            return
        }
        clearPosition()
        feed.reset(to: feed.source, at: Date())
        message = (error as? CLError)?.code == .denied ? "Location access unavailable" : "GPS signal unavailable"
    }

    var speedNotice: String? {
        guard feed.source == .monitor else { return message }
        if monitor.status == "Vehicle Monitor connected." { return nil }
        return monitor.status == "Ready" ? "Connect while parked in Settings." : monitor.status
    }

    func signals(at now: Date) -> DashboardSignals {
        guard foreground else { return DashboardSignals() }
        switch feed.source {
        case .demo: return .demo(at: now)
        case .gps: return DashboardSignals()
        case .monitor: return monitor.readings.signals(at: now)
        }
    }

    func reading(at now: Date) -> SpeedReading {
        guard foreground else { return .waiting }
        if feed.source == .demo {
            return .live(DemoDrive.metersPerSecond)
        }
        if feed.source == .monitor { return monitor.readings.speedReading(at: now) }
        return feed.reading(at: now)
    }
}
