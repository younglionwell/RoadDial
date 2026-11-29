import Foundation

#if !ROADDIAL_PORTABLE
import XCTest
#if SWIFT_PACKAGE
@testable import RoadDialCore
#else
@testable import RoadDial
#endif
#endif

private struct Mismatch: Error, CustomStringConvertible {
    let description: String
}

private func equal<T: Equatable>(_ actual: T, _ expected: T, line: Int = #line) throws {
    guard actual == expected else {
        throw Mismatch(description: "line \(line): expected \(expected), got \(actual)")
    }
}

private typealias Scenario = (inout SpeedFeed, Date) throws -> Void
private let scenarios: [(String, Scenario)] = [
    ("NoMeasurementAndStationaryAreDifferent", { feed, start in
        try equal(feed.reading(at: start), .waiting)
        feed.accept(0, measuredAt: start, now: start, from: .gps)
        try equal(feed.reading(at: start), .live(0))
    }),
    ("AgeIsBasedOnMeasurementTime", { feed, start in
        let delivered = start.addingTimeInterval(3)
        feed.accept(12, measuredAt: start, now: delivered, from: .gps)
        try equal(feed.reading(at: delivered), .live(12))
        try equal(feed.reading(at: delivered.addingTimeInterval(0.01)), .stale)
    }),
    ("BadNewMeasurementClearsSpeed", { feed, start in
        feed.accept(12, measuredAt: start, now: start, from: .gps)
        let next = start.addingTimeInterval(0.5)
        feed.accept(nil, measuredAt: next, now: next, from: .gps)
        try equal(feed.reading(at: next), .invalid)
    }),
    ("OutOfOrderAndDuplicateCannotReplaceNewerValue", { feed, start in
        let now = start.addingTimeInterval(2)
        feed.accept(8, measuredAt: now, now: now, from: .gps)
        feed.accept(18, measuredAt: start, now: now, from: .gps)
        feed.accept(nil, measuredAt: now, now: now, from: .gps)
        try equal(feed.reading(at: now), .live(8))
    }),
    ("FutureFixDoesNotPoisonFeed", { feed, start in
        feed.accept(80, measuredAt: start.addingTimeInterval(90), now: start, from: .gps)
        try equal(feed.reading(at: start), .waiting)
        feed.accept(5, measuredAt: start, now: start, from: .gps)
        try equal(feed.reading(at: start), .live(5))
    }),
    ("ClockRollbackHidesReading", { feed, start in
        feed.accept(12, measuredAt: start, now: start, from: .gps)
        try equal(feed.reading(at: start.addingTimeInterval(-0.1)), .stale)
    }),
    ("ResetRejectsPreviousSessionAndSource", { feed, start in
        let next = start.addingTimeInterval(1)
        feed.reset(to: .demo, at: next)
        feed.accept(12, measuredAt: next, now: next, from: .gps)
        feed.accept(40, measuredAt: start, now: next, from: .demo)
        try equal(feed.reading(at: next), .waiting)
    }),
    ("UnknownSpeedsAndAccuracy", { feed, start in
        for invalid in [-1, Double.nan, Double.infinity] {
            try equal(SpeedFeed.gpsSpeed(invalid, speedAccuracy: 1, horizontalAccuracy: 4), nil)
        }
        for accuracy in [-1, 4.1, Double.nan] {
            try equal(SpeedFeed.gpsSpeed(5, speedAccuracy: accuracy, horizontalAccuracy: 4), nil)
        }
        for accuracy in [-1, 66, Double.infinity] {
            try equal(SpeedFeed.gpsSpeed(5, speedAccuracy: 1, horizontalAccuracy: accuracy), nil)
        }
        try equal(SpeedFeed.gpsSpeed(0, speedAccuracy: 0, horizontalAccuracy: 0), 0)
    }),
    ("LocationQualityAndExpiry", { _, start in
        let point = RoadPoint(latitude: 31, longitude: 121)
        let fix = NavigationFix(point: point, date: start, accuracy: 5, course: 90, courseAccuracy: 2, speed: 10)
        try equal(fix?.course, 90)
        try equal(NavigationFix.isFresh(start, at: start.addingTimeInterval(10)), true)
        try equal(NavigationFix.isFresh(start, at: start.addingTimeInterval(10.1)), false)
        try equal(NavigationFix.isFresh(start, at: start.addingTimeInterval(-1)), false)
        try equal(NavigationFix(point: point, date: start, accuracy: -1, course: 0, courseAccuracy: 1, speed: 1), nil)
        try equal(RoadPoint(latitude: 91, longitude: 121).isValid, false)
    }),
    ("StoppedOrUnmeasuredCourseIsUnavailable", { _, start in
        let p = RoadPoint(latitude: 31, longitude: 121)
        let stopped = NavigationFix(point: p, date: start, accuracy: 1, course: 90, courseAccuracy: 1, speed: 0)
        try equal(stopped?.course, nil)
        let uncertain = NavigationFix(point: p, date: start, accuracy: 1, course: 90, courseAccuracy: -1, speed: 4)
        try equal(uncertain?.course, nil)
        try equal(MapDirection(degrees: 359, source: .compass).cardinal, "N")
        try equal(MapDirection(degrees: 90, source: .course).cardinal, "E")
    }),
    ("DemoProgressUsesRouteLength", { _, _ in
        let length = DemoDrive.metersPerSecond * 24
        try equal(DemoDrive.progress(elapsed: -1, distance: length), 0)
        try equal(DemoDrive.progress(elapsed: 12, distance: length), 0.5)
        try equal(DemoDrive.progress(elapsed: 24, distance: length), 0)
        try equal(DemoDrive.progress(elapsed: 4, distance: 0), 0)
    }),
    ("VehicleDriveRequiresFreshExplicitGearAndSignedPower", { _, start in
        var data = VehicleReadings()
        let t = start.timeIntervalSince1970
        for gear in Gear.allCases {
            data.accept(MonitorEvent(kind: "drive", time: t, mph: 0, gear: gear.rawValue, kw: -24), at: start)
            try equal(data.signals(at: start).gear, gear)
            try equal(data.signals(at: start).power, -24)
            try equal(data.speedReading(at: start), .live(0))
        }
        try equal(data.signals(at: start.addingTimeInterval(3.1)).gear, nil)
        for missing in [nil, "H", "SNA"] as [String?] {
            data.accept(MonitorEvent(kind: "drive", time: t, gear: missing), at: start)
            try equal(data.signals(at: start).gear, nil)
            try equal(data.signals(at: start).power, nil)
        }
        data.accept(MonitorEvent(kind: "drive", time: t + 20, mph: 20, gear: "P"), at: start)
        try equal(data.signals(at: start).gear, nil)
        data.accept(MonitorEvent(kind: "drive", time: t, mph: 50, gear: "R", kw: 0), at: start)
        try equal(data.speedReading(at: start), .live(50 * 0.44704))
        try equal(data.signals(at: start).power, 0)
    }),
    ("TireAgeIsPerWheelAndChargeIsIndependent", { _, _ in
        var data = VehicleReadings()
        let t = 1000.0
        let now = Date(timeIntervalSince1970: t)
        data.accept(MonitorEvent(kind: "charge", time: t, percent: 0), at: now)
        data.accept(MonitorEvent(kind: "tires", time: t, wheels: [
            "fl": .init(time: t, bar: 2.8), "fr": .init(time: t-301, bar: 2.8),
            "rl": .init(time: t+1, bar: 2.8), "rr": .init(time: 0, bar: 2.8)]), at: now)
        try equal(data.signals(at: now).pressures.mapValues { $0.bar }, [.fl: 2.8])
        try equal(data.signals(at: now).battery, 0)
        try equal(data.signals(at: now.addingTimeInterval(61)).battery, nil)
        try equal(data.signals(at: now.addingTimeInterval(301)).pressures.isEmpty, true)
        data.accept(MonitorEvent(kind: "charge", time: t, percent: 101), at: now)
        try equal(data.signals(at: now).battery, nil)
    }),
    ("PressureHistoryIsMonotonicAndSeparatesLiveFromLastKnown", { _, _ in
        let now = Date(timeIntervalSince1970: 1000)
        let good = MonitorEvent.Pressure(time: 996, bar: 2.6)
        let other = MonitorEvent.Pressure(time: 690, bar: 2.9)
        var feed = VehicleReadings()
        feed.accept(MonitorEvent(kind: "tires", wheels: ["fl": good, "fr": other]), at: now)
        try equal(feed.signals(at: now).pressures, [.fl: good])
        try equal(feed.signals(at: now).lastKnownPressures, [.fr: other])
        let invalids: [MonitorEvent.Pressure] = [.init(time: 996, bar: 1), .init(time: 995, bar: 1),
                                                .init(time: 0, bar: 1), .init(time: 997, bar: -1),
                                                .init(time: 998, bar: .nan), .init(time: 1100, bar: 2)]
        for invalid in invalids {
            feed.accept(MonitorEvent(kind: "tires", wheels: ["fl": invalid]), at: now)
            try equal(feed.lastPressures, [.fl: good, .fr: other])
            try equal(feed.signals(at: now).pressures.isEmpty, true)
        }
        feed.accept(MonitorEvent(kind: "tires", wheels: [:], readFailed: true), at: now)
        try equal(feed.signals(at: now).lastKnownPressures, [.fl: good, .fr: other])
        feed = VehicleReadings(history: feed.lastPressures)
        try equal(feed.signals(at: now).pressures.isEmpty, true)
        try equal(feed.signals(at: now).lastKnownPressures, [.fl: good, .fr: other])
        feed.accept(MonitorEvent(kind: "tires", wheels: ["fl": good]), at: now)
        try equal(feed.signals(at: now).pressures, [.fl: good])
        try equal(feed.signals(at: now.addingTimeInterval(301)).lastKnownPressures, [.fl: good, .fr: other])
    }),
    ("Units", { feed, start in
        try equal(SpeedUnit.metric.number(for: 10), "36")
        try equal(SpeedUnit.imperial.number(for: 10), "22")
        try equal(SpeedUnit.metric.number(for: 0), "0")
    }),
    ("DemoSpeedUsesSelectedUnit", { _, _ in
        try equal(SpeedUnit.metric.number(for: DemoDrive.metersPerSecond), "68")
        try equal(SpeedUnit.imperial.number(for: DemoDrive.metersPerSecond), "42")
    })
]

private func exercise(_ scenario: Scenario) throws {
    let start = Date(timeIntervalSince1970: 100)
    var feed = SpeedFeed()
    feed.reset(to: .gps, at: start)
    try scenario(&feed, start)
}

#if ROADDIAL_PORTABLE
@main
private enum CoreChecks {
    static func main() throws {
        for (name, scenario) in scenarios {
            do {
                try exercise(scenario)
                print("PASS \(name)")
            } catch {
                throw Mismatch(description: "\(name): \(error)")
            }
        }
        print("\(scenarios.count) core scenarios passed")
    }
}
#else
final class SpeedFeedTests: XCTestCase {
    func testSpeedFeedScenarios() {
        for (name, scenario) in scenarios {
            XCTAssertNoThrow(try exercise(scenario), name)
        }
    }
}
#endif

#if canImport(UIKit) && !SWIFT_PACKAGE && !ROADDIAL_PORTABLE
import SwiftUI
import Vision

final class DialRenderingTests: XCTestCase {
    @MainActor
    func testThreeDigitsRenderInsideDial() throws {
        for size in [CGSize(width: 320, height: 282), CGSize(width: 360, height: 325)] {
            let cluster = SpeedCluster(reading: .live(188 / 3.6), source: .demo, message: nil, unit: .metric, night: true)
                .frame(width: size.width, height: size.height)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: cluster)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.cgImage)
            let attachment = XCTAttachment(image: UIImage(cgImage: image))
            attachment.name = "Three-digit dial " + String(Int(size.width))
            attachment.lifetime = .keepAlways
            add(attachment)

            // Read the speed digits within the dial. This catches truncation of any digit.
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.regionOfInterest = CGRect(x: 0.30, y: 0.24, width: 0.40, height: 0.54)
            try VNImageRequestHandler(cgImage: image).perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            XCTAssertTrue(text.contains("188"), "Recognized \(text)")
        }
    }
}
#endif

#if canImport(UIKit) && !SWIFT_PACKAGE && !ROADDIAL_PORTABLE
import MapKit

final class TripSummaryTests: XCTestCase {
    #if targetEnvironment(simulator)
    @MainActor
    func testSummaryPanelKeepsOnlyPhoneMarkerThroughCancellation() async throws {
        let now = Date()
        var readings = VehicleReadings()
        let sample = MonitorEvent(kind: "drive", time: now.timeIntervalSince1970, destination: "Fixture Station",
                                  remainingMiles: 5.2, remainingMinutes: 15.4)
        readings.accept(sample, at: now)
        let position = RoadPoint(DashboardRoute.demoOrigin)
        func panel(_ trip: VehicleTrip?) -> RouteCard {
            RouteCard(route: nil, point: position, direction: .init(degrees: 90, source: .course),
                      demo: false, demoStatus: .ready, offline: false, status: nil, unit: .metric,
                      night: true, follow: .constant(true), navigationMode: .constant(true), trip: trip)
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 415, height: 310)
        let host = UIHostingController(rootView: panel(readings.signals(at: now).trip))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKey() }
        func nativeMap(in view: UIView) -> MKMapView? {
            if let map = view as? MKMapView { return map }
            for child in view.subviews {
                if let map = nativeMap(in: child) { return map }
            }
            return nil
        }
        func verifyPanel(hasTrip: Bool) async throws {
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(900))
            let map = try XCTUnwrap(nativeMap(in: host.view))
            XCTAssertTrue(map.overlays.compactMap { $0 as? MKPolyline }.isEmpty)
            let annotations = map.annotations.compactMap { $0 as? MKPointAnnotation }
            XCTAssertEqual(annotations.count, 1)
            XCTAssertEqual(try XCTUnwrap(annotations.first).coordinate.latitude, position.latitude, accuracy: 0.00001)
            XCTAssertGreaterThan(map.camera.pitch, 5)
            let screenshot = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: XCTUnwrap(screenshot.cgImage)).perform([request])
            let labels = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            XCTAssertEqual(labels.contains("Fixture Station"), hasTrip, labels)
            let attachment = XCTAttachment(image: screenshot)
            attachment.name = hasTrip ? "Simulated BLE trip on native iPhone map" : "Simulated cancellation on native iPhone map"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        try await verifyPanel(hasTrip: true)
        let canceledAt = now.addingTimeInterval(1)
        readings.accept(MonitorEvent(kind: "drive", time: canceledAt.timeIntervalSince1970), at: canceledAt)
        host.rootView = panel(readings.signals(at: canceledAt).trip)
        try await verifyPanel(hasTrip: false)
    }
    #endif

    func testPartialChangingAndCanceledDriveSamples() throws {
        var readings = VehicleReadings()
        func feed(_ fields: [String: Any], _ time: Int, at received: Int? = nil) throws -> VehicleTrip? {
            var payload = fields
            payload["kind"] = "drive"
            payload["time"] = time
            let data = try JSONSerialization.data(withJSONObject: payload)
            let event = try JSONDecoder().decode(MonitorEvent.self, from: data)
            let now = Date(timeIntervalSince1970: Double(received ?? time))
            readings.accept(event, at: now)
            return readings.signals(at: now).trip
        }
        let full = try XCTUnwrap(feed(["destination":"Fixture West","remainingMiles":5.25,"remainingMinutes":15.4], 100))
        XCTAssertEqual(full.miles, 5.25)
        XCTAssertEqual(full.minutes, 15.4)
        XCTAssertNil(readings.signals(at: Date(timeIntervalSince1970:103.1)).trip)
        let changed = try XCTUnwrap(feed(["destination":"Fixture East","remainingMinutes":0], 101))
        XCTAssertEqual(changed.destination, "Fixture East")
        XCTAssertNil(changed.miles)
        XCTAssertEqual(changed.minutes, 0)
        let part = try XCTUnwrap(feed(["remainingMiles":2,"remainingMinutes":-1], 102))
        XCTAssertNil(part.destination)
        XCTAssertEqual(part.miles, 2)
        XCTAssertNil(part.minutes)
        XCTAssertNil(try feed(["destination":"","remainingMiles":2], 103))
        XCTAssertNil(try feed(["destination":"Old"], 102, at: 103))
        XCTAssertNil(try feed(["destination":"Conflicting"], 103))
        XCTAssertNil(try feed(["remainingMiles":0,"remainingMinutes":0], 104))
        XCTAssertNil(try feed(["remainingMiles":-1,"remainingMinutes":500000], 105))
        XCTAssertNil(try feed(["destination":"Future"], 200, at: 106))
        XCTAssertNotNil(try feed(["destination":"Fixture"], 107))
        XCTAssertNil(VehicleReadings(history: readings.lastPressures).signals(at: Date(timeIntervalSince1970:107)).trip)
        XCTAssertNil(try feed([:], 108))
        XCTAssertNil(DashboardSignals.demo(at: Date()).trip)
    }

    @MainActor
    func testRenderedFixtureBadgeConvertsOnlyPresentFields() throws {
        let fixture = MonitorEvent(kind: "drive", destination: "Fixture Station", remainingMiles: 5.2, remainingMinutes: 15.4)
        let trip = try XCTUnwrap(VehicleTrip(fixture))
        for (unit, expected) in [(SpeedUnit.metric, "8.4 km"), (.imperial, "5.2 mi")] {
            let badge = VehicleTripBadge(trip: trip, unit: unit)
                .frame(width: 330, height: 110).background(Color.black)
            let renderer = ImageRenderer(content: badge)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.cgImage)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: image).perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            XCTAssertTrue(text.contains("Fixture Station") && text.contains(expected) && text.contains("16 min"), text)
            let attachment = XCTAttachment(image: UIImage(cgImage: image))
            attachment.name = "Synthetic Bluetooth trip summary"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}

final class DemoRouteTests: XCTestCase {

    private func point(_ east: Double, _ north: Double) -> MKMapPoint {
        let base = MKMapPoint(DashboardRoute.demoOrigin)
        let scale = MKMapPointsPerMeterAtLatitude(base.coordinate.latitude)
        return MKMapPoint(x: base.x + east * scale, y: base.y - north * scale)
    }

    private func step(_ instruction: String, _ p: MKMapPoint...) -> RouteProgress.Step {
        .init(instruction: instruction, line: MKPolyline(points: p, count: p.count))
    }

    func testNextManeuverUsesStepStartAndAlongRoadDistance() throws {
        let route = RouteProgress(steps: [
            step("Start", point(0, 0), point(0, 100), point(100, 100)),
            step("Turn left onto North Street", point(100, 100), point(100, 260)),
            step("右转进入东路", point(100, 260), point(250, 260))
        ])
        func next(_ x: Double, _ y: Double, _ course: Double, accuracy: Double = 3) -> RouteProgress.Cue? {
            route.next(at: RoadPoint(point(x, y).coordinate), accuracy: accuracy, course: course)
        }
        let first = try XCTUnwrap(next(0, 35, 0))
        let remaining = point(0, 35).distance(to: point(0, 100)) + point(0, 100).distance(to: point(100, 100))
        XCTAssertEqual(first.meters, remaining, accuracy: 0.1)
        XCTAssertEqual(first.instruction, "Turn left onto North Street")
        XCTAssertEqual(first.symbol, "arrow.turn.up.left")
        let second = try XCTUnwrap(next(100, 130, 0))
        XCTAssertEqual(second.meters, point(100, 130).distance(to: point(100, 260)), accuracy: 0.1)
        XCTAssertEqual(second.symbol, "arrow.turn.up.right")
        XCTAssertNil(next(167, 260, 90))
        XCTAssertNil(next(100, 100, 90))
        XCTAssertNil(next(0, 35, 180))
        XCTAssertNil(next(50, 40, 0))
        XCTAssertNil(next(0, 35, .nan))
        XCTAssertNil(next(0, 35, 0, accuracy: 65))
        XCTAssertEqual(RouteProgress.Cue(instruction: "Keep going past Left St", meters: 32).symbol, "map")
    }

    func testAmbiguousOverlapsCrossingsAndDisconnectedStepsHideCue() {
        let route = RouteProgress(steps: [
            step("Start", point(0, 0), point(200, 0)),
            step("Turn left", point(200, 0), point(200, 120), point(100, 120), point(100, -100)),
            step("Turn right", point(100, -100), point(0, -100), point(0, 0), point(175, 0))
        ])
        XCTAssertNil(route.next(at: RoadPoint(point(100, 0).coordinate), accuracy: 3, course: 180))
        XCTAssertNil(route.next(at: RoadPoint(point(50, 0).coordinate), accuracy: 3, course: 90))
        let gap = RouteProgress(steps: [
            step("Start", point(0, 0), point(0, 100)), step("Turn left", point(35, 120), point(-80, 120))
        ])
        XCTAssertNil(gap.next(at: RoadPoint(point(0, 40).coordinate), accuracy: 4, course: 0))
    }

    func testPositionHeadingAndSummaryUseTheSameLine() throws {
        let start = MKMapPoint(DashboardRoute.demoOrigin)
        let corner = MKMapPoint(x: start.x + 1000, y: start.y)
        let end = MKMapPoint(x: corner.x, y: corner.y - 1000)
        let line = MKPolyline(points: [start, corner, end], count: 3)
        let length = start.distance(to: corner) + corner.distance(to: end)
        let route = try XCTUnwrap(DashboardRoute.demoRoute(polyline: line, distance: length))
        let east = route.demoPose(fraction: 0.25)
        let north = route.demoPose(fraction: 0.75)
        XCTAssertEqual(east.1.degrees, 90, accuracy: 0.01)
        XCTAssertEqual(north.1.degrees, 0, accuracy: 0.01)
        XCTAssertEqual(MKMapPoint(east.0.coordinate).y, start.y, accuracy: 0.01)
        XCTAssertEqual(MKMapPoint(north.0.coordinate).x, corner.x, accuracy: 0.01)
        XCTAssertEqual(route.demoPose(fraction: 1).0.latitude, route.endpoint.latitude, accuracy: 0.000001)
        XCTAssertEqual(route.demoPose(fraction: 1).0.longitude, route.endpoint.longitude, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(route.plannedDuration) * DemoDrive.metersPerSecond, length, accuracy: 0.01)
    }

    @MainActor
    func testOfflineAndLoadingSketchesDiscloseMissingBasemap() throws {
        let route = DashboardRoute.demoSketch
        let pose = route.demoPose(fraction: 0.5)
        for (offline, status, word) in [(true, RoutePlanner.DemoStatus.ready, "offline"),
                                        (false, .loading, "loading"), (false, .unavailable, "unavailable")] {
            let panel = DemoMapPanel(route: route, point: pose.0, direction: pose.1, routeStatus: status,
                                     offline: offline, ice: .cyan, panel: .black)
                .frame(width: 380, height: 210)
                .foregroundStyle(.white)
                .environment(\.locale, Locale(identifier: "en_US"))
            let renderer = ImageRenderer(content: panel)
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.cgImage)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: image).perform([request])
            let words = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: " ").lowercased()
            XCTAssertTrue(words.contains(word) && words.contains("sketch") && words.contains("no basemap"), words)
        }
    }
}
#endif


#if targetEnvironment(simulator) && !SWIFT_PACKAGE
import Security
import CryptoKit

@MainActor
final class SavedVehicleTests: XCTestCase {
    // All fixture VINs and keys are synthetic and live only in the simulator test host.
    private func fixture() throws -> (vin: String, id: Data, reference: Data, prefs: UserDefaults) {
        let vin = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(17))
        let raw = P256.KeyAgreement.PrivateKey().rawRepresentation
        let original: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.roaddial.local.dashboard.VehicleMonitor",
            kSecAttrAccount as String: vin, kSecValueData as String: raw,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecReturnPersistentRef as String: true
        ]
        var result: CFTypeRef?
        XCTAssertEqual(SecItemAdd(original as CFDictionary, &result), errSecSuccess)
        let ref = try XCTUnwrap(result as? Data)
        let id = try MonitorKey.identifier(for: raw, vin: vin)
        let prefs = try XCTUnwrap(UserDefaults(suiteName: "RoadDialTests." + vin))
        try MonitorStorage.remember(vin: vin, identifier: id)
        prefs.set(id, forKey: "monitor.verifiedKey")
        addTeardownBlock {
            // Remove only records created with this unique synthetic identity.
            for (service, account) in [("com.roaddial.local.dashboard.VehicleMonitor", vin),
                                       ("com.roaddial.local.dashboard.VehicleMonitor.profile", id.base64EncodedString()),
                                       ("com.roaddial.local.dashboard.VehicleMonitor.pressure", id.base64EncodedString())] {
                let q = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service as CFString,
                         kSecAttrAccount as String: account as CFString]
                SecItemDelete(q as CFDictionary)
            }
            prefs.removePersistentDomain(forName: "RoadDialTests." + vin)
        }
        return (vin, id, ref, prefs)
    }

    func testExistingKeyIdentityAndDeviceOnlyHistorySurviveReload() throws {
        let a = try fixture(), b = try fixture()
        let now = Date(), t = now.timeIntervalSince1970
        let fl = MonitorEvent.Pressure(time: t-3, bar: 2.65)
        let rr = MonitorEvent.Pressure(time: t-900, bar: 2.7)
        try MonitorStorage.savePressures([.fl: fl, .rr: rr], for: a.id, at: now)
        try MonitorStorage.savePressures([.fl: .init(time: fl.time, bar: 1.5), .rr: .init(time: rr.time-1, bar: 1.5)], for: a.id, at: now)
        try MonitorStorage.savePressures([.fl: .init(time: t+1, bar: 1), .fr: .init(time: t, bar: -1)], for: a.id, at: now)
        XCTAssertTrue(try MonitorStorage.pressureHistory(for: b.id).isEmpty)
        XCTAssertEqual(try MonitorStorage.pressureHistory(for: a.id), [.fl: fl, .rr: rr])
        a.prefs.set(false, forKey: "monitor.autoConnect")
        let probe = TeslaProbe(preferences: a.prefs, makeCentral: { _ in XCTFail("Opt-out scanned"); return nil })
        probe.activate()
        XCTAssertEqual(probe.inputVIN, a.vin)
        XCTAssertEqual(probe.readings.signals(at: now).lastKnownPressures, [.fl: fl, .rr: rr])
        XCTAssertTrue(probe.readings.signals(at: now).pressures.isEmpty)
        probe.editVIN(b.vin)
        XCTAssertEqual(probe.inputVIN, a.vin)
        XCTAssertEqual(a.prefs.data(forKey: "monitor.verifiedKey"), a.id)
        // Compare the public fingerprint and persistent item attributes only.
        for create in [false, true] {
            let id = try MonitorKey.identifier(for: MonitorKey.load(vin: a.vin, create: create), vin: a.vin)
            XCTAssertTrue(id == a.id)
        }
        let q: [String: Any] = [kSecValuePersistentRef as String: a.reference, kSecReturnAttributes as String: true]
        var result: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(q as CFDictionary, &result), errSecSuccess)
        let attributes = try XCTUnwrap(result as? [String: Any])
        XCTAssertEqual(attributes[kSecAttrAccessible as String] as? String, kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        XCTAssertEqual(attributes[kSecAttrAccount as String] as? String, a.vin)
    }

    func testForegroundRetriesAreBoundedAndDisconnectPersists() async throws {
        let f = try fixture()
        var scans = 0
        let probe = TeslaProbe(preferences: f.prefs, scanTimeout: 0.02, retryDelays: [0.01, 0.02, 0.03],
                               makeCentral: { _ in scans += 1; return nil })
        probe.activate()
        let deadline = Date().addingTimeInterval(3)
        while probe.status != "Reconnect attempts exhausted. Tap Connect read-only.", Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(scans, 4)
        XCTAssertFalse(probe.retryPending)
        probe.suspend()
        probe.activate()
        XCTAssertEqual(scans, 5)
        probe.setAutoConnect(false)
        probe.suspend()
        let restarted = TeslaProbe(preferences: f.prefs, makeCentral: { _ in XCTFail("Implicitly restarted"); return nil })
        restarted.activate()
        XCTAssertFalse(restarted.busy)
        XCTAssertFalse(restarted.autoConnect)
        XCTAssertEqual(restarted.inputVIN, f.vin)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(scans, 5)
    }

    func testManualDisconnectSuspendsOnlyThisRunAndPreservesKey() throws {
        let f = try fixture()
        var scans = 0
        let probe = TeslaProbe(preferences: f.prefs, makeCentral: { _ in scans += 1; return nil })
        probe.activate()
        XCTAssertEqual(scans, 1)
        probe.disconnectForThisRun()
        probe.suspend()
        probe.activate()
        XCTAssertEqual(scans, 1)
        XCTAssertTrue(probe.autoConnect)
        XCTAssertEqual(f.prefs.data(forKey: "monitor.verifiedKey"), f.id)
        probe.connectSavedVehicle()
        XCTAssertEqual(scans, 2)
        probe.suspend()
    }

    func testEnrollmentIgnoredWhenSavedBindingExists() throws {
        let f = try fixture()
        f.prefs.set(false, forKey: "monitor.autoConnect")
        let probe = TeslaProbe(preferences: f.prefs, makeCentral: { _ in XCTFail("Unexpected scan"); return nil })
        probe.activate()
        probe.start(vin: f.vin, enrollment: true)
        XCTAssertFalse(probe.busy)
        XCTAssertEqual(f.prefs.data(forKey: "monitor.verifiedKey"), f.id)
    }

    func testMissingProfilePreservesVerifiedBindingAcrossActivation() throws {
        let name = "RoadDialTests." + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { prefs.removePersistentDomain(forName: name) }
        // Unique marker with intentionally absent profile. No real keys or vehicles touched.
        let id = Data(SHA256.hash(data: Data(name.utf8)))
        prefs.set(id, forKey: "monitor.verifiedKey")
        let probe = TeslaProbe(preferences: prefs, makeCentral: { _ in XCTFail("Unexpected scan"); return nil })
        for _ in 0..<2 {
            probe.activate()
            XCTAssertTrue(prefs.data(forKey: "monitor.verifiedKey") == id)
            XCTAssertFalse(probe.busy)
            probe.suspend()
        }
    }

    func testUnverifiedTargetAndAuthenticationFailureCannotAutoScan() throws {
        let f = try fixture()
        let probe = TeslaProbe(preferences: f.prefs, makeCentral: { _ in XCTFail("Unexpected scan"); return nil })
        f.prefs.set(f.id, forKey: "monitor.blockedKey")
        probe.activate()
        XCTAssertFalse(probe.busy)
        XCTAssertEqual(probe.status, "Saved key needs verification. Connect manually.")
        probe.editVIN("AAAAAAAAAAAAAAAAA")
        probe.suspend()
        probe.activate()
        XCTAssertFalse(probe.busy)
        XCTAssertEqual(f.prefs.data(forKey: "monitor.verifiedKey"), f.id)
        XCTAssertTrue(try MonitorKey.identifier(for: MonitorKey.load(vin: f.vin, create: false), vin: f.vin) == f.id)
    }
}
#endif
