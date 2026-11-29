#if !ROADDIAL_PORTABLE
import XCTest
#if SWIFT_PACKAGE
@testable import RoadDialCore
#else
@testable import RoadDial
#endif

final class OrbitStateTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1000)
    private func media(_ stamp: Double, _ title: String = "A", source: Int = 12) -> MonitorEvent {
        MonitorEvent(kind: "media", time: stamp, title: title, artist: "Artist", sourceID: source)
    }
    private func detail(_ stamp: Double, elapsed: Int? = 10, duration: Int? = 40, unit: String? = "seconds",
                        source: String = "fixture") -> MonitorEvent {
        MonitorEvent(kind: "mediaDetail", time: stamp, elapsedRaw: elapsed, durationRaw: duration, detailSource: source, timeUnit: unit)
    }

    func testArrivalPercentageRequiresAnActiveFreshTripAndValidRange() {
        var r = VehicleReadings()
        var e = MonitorEvent(kind: "drive", time: 999, destination: "Fixture")
        var stamp = 997.0
        for value: Double? in [0, 35.5, 100, nil, -1, 101] {
            stamp += 0.1
            e.time = stamp
            e.arrivalPercent = value
            r.accept(e, at: now)
            XCTAssertEqual(r.signals(at: now).trip?.arrivalPercent, value.flatMap { (0...100).contains($0) ? $0 : nil })
        }
        e.time = 998
        e.arrivalPercent = 25
        r.accept(e, at: now)
        e.arrivalPercent = 26
        r.accept(e, at: now)
        XCTAssertEqual(r.signals(at: now).trip?.destination, "Fixture")
        XCTAssertNil(r.signals(at: now).trip?.arrivalPercent)
        e.time = 999
        e.destination = ""
        r.accept(e, at: now)
        XCTAssertNil(r.signals(at: now).trip)
        e.time = 1000
        e.destination = "Fixture"
        r.accept(e, at: now)
        XCTAssertNil(r.signals(at: now.addingTimeInterval(120)).trip)
    }

    func testTrackChangeClearsTimingAndRequiresBracketedFreshDetails() {
        var r = MediaReadings()
        func accept(_ e: MonitorEvent) { r.accept(e, at: now) }
        accept(media(993)); accept(detail(994)); XCTAssertNil(r.music(at: now).time.fraction)
        accept(media(995)); XCTAssertEqual(r.music(at: now).time.fraction, 0.25)
        accept(media(996, "B")); XCTAssertEqual(r.music(at: now).track.title, "B")
        XCTAssertNil(r.music(at: now).time.elapsed)
        accept(detail(995)); accept(media(997, "B")); XCTAssertNil(r.music(at: now).time.elapsed)
        accept(detail(998, elapsed: 0)); accept(media(999, "B"))
        XCTAssertEqual(r.music(at: now).time.fraction, 0)
        XCTAssertNil(r.music(at: now.addingTimeInterval(10)).track.title)
    }

    func testSourceChangeAndAmbiguousUnits() {
        var r = MediaReadings()
        func accept(_ e: MonitorEvent) { r.accept(e, at: now) }
        accept(media(992)); accept(detail(993)); accept(media(994))
        accept(media(995, source: 21)); XCTAssertNil(r.music(at: now).time.duration)
        accept(detail(996, unit: nil)); accept(media(997, source: 21))
        XCTAssertNil(r.music(at: now).time.elapsed)
        XCTAssertNil(r.music(at: now).time.duration)
        XCTAssertEqual(r.music(at: now).time.fraction, 0.25)
        accept(detail(998, elapsed: nil, duration: 60)); accept(media(999, source: 21))
        XCTAssertEqual(r.music(at: now).time.duration, 60)
        XCTAssertNil(r.music(at: now).time.fraction)
        accept(detail(1000, source: "different")); XCTAssertNil(r.music(at: now).time.duration)
    }

    func testUnitlessProgressUsesOnlyOneValidPair() {
        for (elapsed, duration, expected): (Int?, Int?, Double?) in [
            (0, 40_000, 0), (10_000, 40_000, 0.25), (40_000, 40_000, 1),
            (nil, 40, nil), (10, nil, nil), (-1, 40, nil), (41, 40, nil),
            (0, 0, nil), (0, -1, nil)
        ] {
            var readings = MediaReadings()
            readings.accept(media(995), at: now)
            readings.accept(detail(996, elapsed: elapsed, duration: duration, unit: nil), at: now)
            readings.accept(media(997), at: now)
            let time = readings.music(at: now).time
            XCTAssertEqual(time.fraction, expected)
            XCTAssertNil(time.elapsed)
            XCTAssertNil(time.duration)
        }
    }

    func testTimingCannotCarryOverBetweenTracksOrPartialPackets() {
        var readings = MediaReadings()
        readings.accept(media(992), at: now)
        readings.accept(detail(993, unit: nil), at: now)
        readings.accept(media(994), at: now)
        XCTAssertEqual(readings.music(at: now).time.fraction, 0.25)
        readings.accept(detail(995, duration: nil, unit: nil), at: now)
        XCTAssertNil(readings.music(at: now).time.fraction)
        readings.accept(detail(996, elapsed: nil, unit: nil), at: now)
        readings.accept(media(997), at: now)
        XCTAssertNil(readings.music(at: now).time.fraction)
        readings.accept(detail(998, unit: nil), at: now)
        readings.accept(media(999, "B"), at: now)
        readings.accept(media(1000, "B"), at: now)
        XCTAssertNil(readings.music(at: now).time.fraction)
    }

    func testLiveRadioDoesNotUseTimingPlaceholders() {
        var readings = MediaReadings()
        readings.accept(media(997, "Station", source: 2), at: now)
        readings.accept(detail(998, elapsed: 120_000, duration: 18_000_000, unit: nil), at: now)
        readings.accept(media(999, "Station", source: 2), at: now)
        XCTAssertEqual(readings.music(at: now).track.title, "Station")
        XCTAssertNil(readings.music(at: now).time.fraction)
    }

    func testAbsentFieldsDisconnectAndSpeedIsolation() {
        var r = VehicleReadings()
        r.accept(MonitorEvent(kind: "drive", time: 998, mph: 0, gear: "P", kw: 0, odometerMiles100: 100), at: now)
        r.accept(MonitorEvent(kind: "closures", time: 998, panels: ["front": false, "rear": true], locked: false), at: now)
        r.accept(MonitorEvent(kind: "climate", time: 999, heater: true), at: now)
        r.accept(MonitorEvent(kind: "media", time: 0), at: now)
        var s = r.signals(at: now)
        XCTAssertEqual(r.speedReading(at: now), .live(0))
        XCTAssertEqual(s.gear, .P)
        XCTAssertEqual(s.orbit.odometerKm ?? 0, 1.609344, accuracy: 0.000001)
        XCTAssertEqual(s.orbit.body.opened, [.rear])
        XCTAssertEqual(s.orbit.body.notice(.left), "后备厢未关")
        XCTAssertEqual(s.orbit.body.unknown.count, 4)
        r.accept(MonitorEvent(kind: "closures", time: 1000), at: now)
        s = r.signals(at: now)
        XCTAssertTrue(s.orbit.body.opened.isEmpty)
        XCTAssertNil(s.orbit.body.locked)
        XCTAssertEqual(s.orbit.body.heater, true)
        XCTAssertEqual(s.orbit.body.notice(.unknown), "6 处未知")
        r = VehicleReadings(history: r.lastPressures) // the same reset used at the session boundary
        s = r.signals(at: now)
        XCTAssertNil(s.gear); XCTAssertNil(s.orbit.body.heater); XCTAssertNil(s.orbit.odometerKm)
        XCTAssertNil(s.orbit.music.track.title); XCTAssertNil(s.orbit.pin)
        XCTAssertEqual(r.speedReading(at: now), .waiting)
    }

    func testIndependentPinDatumsMissingHeadingStaleFixAndCancellation() {
        var r = VehicleReadings()
        let wgs = ReportedPoint(latitude: 11, longitude: 22, datum: "WGS")
        let noDatum = ReportedPoint(latitude: 12, longitude: 23, datum: "unknown")
        r.accept(MonitorEvent(kind: "drive", time: 999, destination: "Fixture", target: noDatum), at: now)
        r.accept(MonitorEvent(kind: "location", time: 998, position: wgs), at: now)
        var s = r.signals(at: now)
        XCTAssertEqual(s.trip?.destination, "Fixture")
        XCTAssertEqual(s.orbit.pin?.point, wgs.mapPoint)
        XCTAssertNil(s.orbit.pin?.heading); XCTAssertNil(s.orbit.destinationPin)
        r.accept(MonitorEvent(kind: "location", time: 999, position: wgs, heading: 45, fixTime: 970), at: now)
        XCTAssertNil(r.signals(at: now).orbit.pin)
        r.accept(MonitorEvent(kind: "location", time: 1000, position: noDatum), at: now)
        XCTAssertNil(r.signals(at: now).orbit.pin)
        r.accept(MonitorEvent(kind: "drive", time: 1000, destination: ""), at: now)
        s = r.signals(at: now)
        XCTAssertNil(s.trip); XCTAssertNil(s.orbit.destinationPin); XCTAssertNil(s.orbit.pin)
        XCTAssertTrue(s.orbit.navigationKnown)
    }

    func testInvalidPointsAndImpossibleTimingStayUnknown() {
        XCTAssertNil(ReportedPoint(latitude: 0, longitude: 0, datum: "WGS").mapPoint)
        XCTAssertNil(ReportedPoint(latitude: 90, longitude: 10, datum: "WGS").mapPoint)
        XCTAssertNil(ReportedPoint(latitude: 20, longitude: 10, datum: "GCJ").mapPoint)
        var r = MediaReadings()
        r.accept(media(996), at: now)
        r.accept(detail(997, elapsed: 41, duration: 40), at: now)
        r.accept(media(998), at: now)
        XCTAssertNil(r.music(at: now).time.elapsed)
        XCTAssertEqual(r.music(at: now).time.duration, 40)
        r.accept(MonitorEvent(kind: "media", time: 999), at: now)
        XCTAssertNil(r.music(at: now).track.title)
        XCTAssertNil(r.music(at: now).time.duration)
    }

    func testFixTimeCannotMaskFutureEnvelopeOrEraseNewerPosition() {
        var r = VehicleReadings()
        let point = ReportedPoint(latitude: 10, longitude: 20, datum: "WGS")
        r.accept(MonitorEvent(kind: "drive", time: 1000, destination: "Fixture"), at: now)
        func send(_ stamp: Double, fix: Double) {
            r.accept(MonitorEvent(kind: "location", time: stamp, position: point, fixTime: fix), at: now)
        }
        send(1005, fix: 999)
        XCTAssertNil(r.signals(at: now).orbit.pin)
        send(1000, fix: 999)
        XCTAssertEqual(r.signals(at: now).orbit.pin?.point, point.mapPoint)
        send(980, fix: 980)
        XCTAssertEqual(r.signals(at: now).orbit.pin?.point, point.mapPoint)
    }

    func testMapFallbackAndPartialMusic() {
        XCTAssertEqual(OrbitBackdrop.select(ready: false, demo: false, hasPin: true), .unavailable)
        XCTAssertEqual(OrbitBackdrop.select(ready: false, demo: true, hasPin: true), .demoDrawing)
        XCTAssertEqual(OrbitBackdrop.select(ready: true, demo: true, hasPin: true), .mapKit)
        XCTAssertEqual(OrbitBackdrop.select(ready: true, demo: false, hasPin: false), .unavailable)
        var r = MediaReadings()
        r.accept(media(997), at: now)
        r.accept(detail(998, elapsed: 12, duration: 0), at: now)
        r.accept(media(999), at: now)
        XCTAssertEqual(r.music(at: now).time.elapsed, 12)
        XCTAssertNil(r.music(at: now).time.fraction)
        XCTAssertNil(r.music(at: now).time.duration)
    }
}
#endif

#if canImport(UIKit) && !SWIFT_PACKAGE && !ROADDIAL_PORTABLE
import MapKit

extension OrbitStateTests {
    func testMapFitsDistantAndCoincidentPins() throws {
        let a = RoadPoint(latitude: 37, longitude: -122)
        let b = RoadPoint(latitude: 31, longitude: 121)
        let size = CGSize(width: 242, height: 263)
        let vehicle = VehiclePin(point: a, heading: nil)
        let view = try XCTUnwrap(OrbitViewport(vehicle: vehicle, destination: b, size: size))
        XCTAssertTrue(view.usesWidePins)
        for point in [a,b] {
            let p = view.offset(point)
            XCTAssertTrue((12...230).contains(p.x))
            XCTAssertTrue((10...43).contains(p.y))
        }
        let combined = try XCTUnwrap(OrbitViewport(vehicle: vehicle, destination: a, size: size))
        XCTAssertTrue(combined.combined)
        XCTAssertNil(OrbitViewport(vehicle: nil, destination: nil, size: size))
    }
}
#endif

final class ConnectionPresentationTests: XCTestCase {
    func testKeepsDemoAndGPSIndependentOfBluetooth() {
        XCTAssertEqual(RoadDialSourceBadge(source: .demo, verified: true, speed: .live(0), busy: true, retrying: false), .demo)
        XCTAssertEqual(RoadDialSourceBadge(source: .gps, verified: false, speed: .stale, busy: false, retrying: true), .gps)
    }
    func testVerifiedWithoutFreshSpeedIsNotReady() {
        for speed in [SpeedReading.waiting, .stale, .invalid] {
            XCTAssertEqual(RoadDialSourceBadge(source: .monitor, verified: true, speed: speed, busy: true, retrying: false), .waitingForVehicleData)
        }
        XCTAssertEqual(RoadDialSourceBadge(source: .monitor, verified: true, speed: .live(0), busy: true, retrying: false), .connected)
    }
    func testBoundedRetryAndIdleAreDifferentStates() {
        XCTAssertEqual(RoadDialSourceBadge(source: .monitor, verified: false, speed: .waiting, busy: true, retrying: false), .searching)
        XCTAssertEqual(RoadDialSourceBadge(source: .monitor, verified: false, speed: .waiting, busy: true, retrying: false, reconnectingSaved: true), .reconnecting)
        XCTAssertEqual(RoadDialSourceBadge(source: .monitor, verified: false, speed: .waiting, busy: false, retrying: true), .reconnecting)
        XCTAssertEqual(RoadDialSourceBadge(source: .monitor, verified: false, speed: .waiting, busy: false, retrying: false, reconnectingSaved: true), .disconnected)
    }
    func testExplanationsDoNotConfusePermissionsTimeoutAndRole() {
        XCTAssertEqual(ConnectionIssue(status: "Bluetooth access denied."), .permissionDenied)
        XCTAssertEqual(ConnectionIssue(status: "Vehicle not found nearby."), .notFound)
        XCTAssertEqual(ConnectionIssue(status: "Reconnect attempts exhausted. Tap Connect read-only."), .noResponse)
        XCTAssertEqual(ConnectionIssue(status: "Read-only role could not be verified."), .roleUnverified)
        XCTAssertNil(ConnectionIssue(status: "Manually disconnected."))
    }
}

#if !ROADDIAL_PORTABLE
final class DashboardContinuityTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1000)

    func testMapKeepsFrontOnFailureAndRejectsExpiredRender() {
        var state = OrbitMapFrames<Int, String>()
        let first = state.begin(1)
        XCTAssertTrue(state.complete(first, frame: "base and pins 1"))
        let slow = state.begin(2)
        XCTAssertEqual(state.front, "base and pins 1")
        XCTAssertTrue(state.complete(slow, frame: nil))
        XCTAssertEqual(state.front, "base and pins 1")
        let replacement = state.begin(3)
        XCTAssertFalse(state.complete(slow, frame: "late old view"))
        XCTAssertEqual(state.front, "base and pins 1")
        XCTAssertTrue(state.complete(replacement, frame: "base and pins 3"))
        XCTAssertEqual(state.front, "base and pins 3")
        state.reset()
        XCTAssertNil(state.front)
    }

    func testDestinationRemainsInSameTripAndClearsOnChangeOrCancel() {
        let point = ReportedPoint(latitude: 30, longitude: 104, datum: "WGS")
        let unverified = ReportedPoint(latitude: 31, longitude: 105, datum: "unknown")
        var r = VehicleReadings()
        func send(_ elapsed: Double, _ name: String, _ target: ReportedPoint? = nil) {
            let date = start.addingTimeInterval(elapsed)
            r.accept(MonitorEvent(kind: "drive", time: date.timeIntervalSince1970, destination: name, target: target), at: date)
        }
        send(0, "Station A", point)
        send(4, "Station A")
        XCTAssertEqual(r.signals(at: start.addingTimeInterval(4)).orbit.destinationPin, point.mapPoint)
        send(5, "Station A", unverified)
        XCTAssertEqual(r.signals(at: start.addingTimeInterval(5)).orbit.destinationPin, point.mapPoint)
        send(6, "Station B", unverified)
        XCTAssertNil(r.signals(at: start.addingTimeInterval(6)).orbit.destinationPin)
        send(7, "Station B", point)
        send(8, "")
        XCTAssertNil(r.signals(at: start.addingTimeInterval(8)).trip)
        send(7, "Station B", point) // late response from canceled trip
        XCTAssertNil(r.signals(at: start.addingTimeInterval(8)).orbit.destinationPin)
    }

    func testShortReconnectReplacesFieldsAndDoesNotExtendDeadline() {
        var old = VehicleReadings()
        old.accept(MonitorEvent(kind: "drive", time: 999, mph: 20, gear: "D", kw: 8, destination: "First"), at: start)
        old.accept(MonitorEvent(kind: "charge", time: 999, percent: 76), at: start)
        old.accept(MonitorEvent(kind: "closures", time: 999, panels: ["rear": true], locked: true), at: start)
        var hold = VehicleReconnectHold()
        hold.capture(old, at: start)
        var current = VehicleReadings()
        let restoredAt = start.addingTimeInterval(3)
        let charge = MonitorEvent(kind: "charge", time: 1003, percent: 77)
        current.accept(charge, at: restoredAt)
        hold.received(charge, at: restoredAt)
        let untilSpeed = hold.presentation(current, at: restoredAt)
        XCTAssertEqual(untilSpeed.speed, .live(20 * 0.44704))
        XCTAssertTrue(untilSpeed.heldMotion)
        XCTAssertEqual(untilSpeed.signals.gear, .D)
        XCTAssertEqual(untilSpeed.signals.battery, 77)
        XCTAssertEqual(untilSpeed.signals.orbit.body.panels["rear"], true)
        XCTAssertEqual(untilSpeed.heldTripTime, start)
        let drive = MonitorEvent(kind: "drive", time: 1003, mph: 0, gear: "P", kw: 0, destination: "")
        current.accept(drive, at: restoredAt)
        hold.received(drive, at: restoredAt)
        let recovered = hold.presentation(current, at: restoredAt)
        XCTAssertEqual(recovered.speed, .live(0))
        XCTAssertEqual(recovered.signals.gear, .P)
        XCTAssertNil(recovered.signals.trip)
        XCTAssertFalse(recovered.heldMotion)
        hold.capture(current, at: restoredAt)
        XCTAssertTrue(hold.active(at: start.addingTimeInterval(9.99)))
        XCTAssertFalse(hold.active(at: start.addingTimeInterval(10)))
        XCTAssertNil(hold.presentation(current, at: start.addingTimeInterval(10)).signals.orbit.body.panels["rear"])
        hold.reset()
        XCTAssertFalse(hold.active(at: restoredAt))
    }
}
#endif
