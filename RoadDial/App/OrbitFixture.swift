import Foundation

enum OrbitFixture {
    // Fixed synthetic input, reachable only through the explicitly selected Demo source.
    // The UTC reference clock is 18:24, keeping the sample arrival reproducible.
    static let now = Date(timeIntervalSince1970: 18 * 3600 + 24 * 60 + 86400)
    static let parked = make(navigating: false)
    static let navigating = make(navigating: true)

    private static func make(navigating: Bool) -> (DashboardSignals, SpeedReading) {
        var readings = VehicleReadings()
        let stamp = now.timeIntervalSince1970
        func apply(_ event: MonitorEvent) { readings.accept(event, at: now) }
        var drive = MonitorEvent(kind: "drive", time: stamp, mph: navigating ? 68 / 1.609344 : 0,
                                 gear: navigating ? "D" : "P", kw: navigating ? 18 : 0,
                                 destination: navigating ? "成都东站" : "",
                                 remainingMiles: navigating ? 12.4 / 1.609344 : nil, remainingMinutes: navigating ? 18 : nil)
        drive.odometerMiles100 = 1_529_702
        if navigating {
            drive.target = ReportedPoint(latitude: 30.6293, longitude: 104.1405, datum: "WGS")
            let simulated = ReportedPoint(latitude: 30.6527, longitude: 104.1291, datum: "WGS")
            apply(MonitorEvent(kind: "location", time: stamp, position: simulated, heading: 135))
        }
        apply(drive)
        apply(MonitorEvent(kind: "charge", time: stamp, percent: 76))
        var panels = ["df": false, "dr": false, "pf": false, "pr": !navigating]
        if navigating { panels["front"] = false } else { panels["rear"] = true }
        apply(MonitorEvent(kind: "closures", time: stamp, panels: panels, locked: navigating ? true : nil))
        apply(MonitorEvent(kind: "climate", time: stamp, heater: navigating ? nil : true))
        apply(MonitorEvent(kind: "media", time: stamp-2, title: "晴天", artist: "周杰伦", sourceID: 5))
        apply(MonitorEvent(kind: "mediaDetail", time: stamp-1, elapsedRaw: navigating ? 104_000 : 84, durationRaw: navigating ? 269_000 : 269,
                           timeUnit: navigating ? nil : "seconds"))
        apply(MonitorEvent(kind: "media", time: stamp, title: "晴天", artist: "周杰伦", sourceID: 5))
        return (readings.signals(at: now), readings.speedReading(at: now))
    }
}
