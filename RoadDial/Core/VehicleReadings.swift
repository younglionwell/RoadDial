import Foundation

enum Gear: String, CaseIterable { case P, R, N, D }
enum Wheel: String, CaseIterable, Codable { case fl, fr, rl, rr }

struct MonitorEvent: Decodable {
    struct Pressure: Codable, Equatable {
        let time: Double
        let bar: Double
        func valid(at now: Date) -> Bool {
            time.isFinite && time > 0 && time <= now.timeIntervalSince1970 && (0...10).contains(bar)
        }
    }
    let kind: String
    var time: Double?
    var mph: Double?
    var gear: String?
    var kw: Int?
    var percent: Int?
    var destination: String?
    var remainingMiles: Double?
    var remainingMinutes: Double?
    var arrivalPercent: Double?
    var wheels: [String: Pressure]?
    var readFailed: Bool?
    var message: String?
    var done: Bool?
    var odometerMiles100: Int?
    var panels: [String: Bool]?
    var locked: Bool?
    var heater: Bool?
    var title: String?
    var artist: String?
    var sourceID: Int?
    var elapsedRaw: Int?
    var durationRaw: Int?
    var detailSource: String?
    var timeUnit: String?
    var position: ReportedPoint?
    var target: ReportedPoint?
    var heading: Double?
    var fixTime: Double?
}

/// One complete projection of the active-route fields from a single DriveState.
struct VehicleTrip: Equatable {
    let destination: String?
    let miles: Double?
    let minutes: Double?
    private(set) var arrivalPercent: Double?

    init?(_ event: MonitorEvent) {
        let name = event.destination?.trimmingCharacters(in: .whitespacesAndNewlines)
        // An explicitly cleared destination takes precedence over residual numbers.
        guard name != "" else { return nil }
        if let name, name.utf8.count <= 1024, name.count <= 256,
           name.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil {
            destination = name
        } else {
            destination = nil
        }
        miles = event.remainingMiles.flatMap { (0...25_000).contains($0) ? $0 : nil }
        minutes = event.remainingMinutes.flatMap { (0...43_200).contains($0) ? $0 : nil }
        arrivalPercent = event.arrivalPercent.flatMap { (0...100).contains($0) ? $0 : nil }
        // Some firmware returns zero placeholders when navigation is inactive.
        guard destination != nil || (miles ?? 0) > 0 || (minutes ?? 0) > 0 else { return nil }
    }
    // When only the auxiliary estimate disagrees, keep the established itinerary.
    func mergingEqualTimestampConflict(with other: VehicleTrip?) -> VehicleTrip? {
        guard var other, destination == other.destination, miles == other.miles, minutes == other.minutes else { return nil }
        other.arrivalPercent = nil
        return other
    }
}

struct Measurement<Value> {
    var time: Double?
    var value: Value?

    mutating func update(_ next: Value?, time stamp: Double?, now: Date) {
        guard let stamp, stamp.isFinite, stamp > 0, stamp <= now.timeIntervalSince1970 else {
            value = nil
            return
        }
        guard time.map({ stamp >= $0 }) ?? true else { return }
        time = stamp
        value = next
    }

    func fresh(at now: Date, for seconds: Double) -> Value? {
        guard let time, (0...seconds).contains(now.timeIntervalSince1970 - time) else { return nil }
        return value
    }
}

struct DashboardSignals {
    var orbit = OrbitValues()
    var gear: Gear?
    var battery: Int?
    var power: Int?
    var pressures: [Wheel: MonitorEvent.Pressure] = [:]

    var lastKnownPressures: [Wheel: MonitorEvent.Pressure] = [:]
    var pressureNotes: [Wheel: String] = [:]
    var tireRequestFailed = false
    var trip: VehicleTrip?

    static func demo(at now: Date) -> Self {
        let bars: [Wheel: Double] = [.fl: 2.8, .fr: 2.9, .rl: 2.8, .rr: 2.9]
        return Self(gear: .D, battery: 76, power: 18, pressures: bars.mapValues {
            MonitorEvent.Pressure(time: now.timeIntervalSince1970, bar: $0)
        })
    }
}

struct VehicleReadings {
    private var orbit = OrbitReadings()
    private var speed = Measurement<Double>()
    private var gear = Measurement<Gear>()
    private var power = Measurement<Int>()
    private var battery = Measurement<Int>()
    private var trip = Measurement<VehicleTrip>()
    private(set) var lastPressures: [Wheel: MonitorEvent.Pressure]
    private var confirmed = Set<Wheel>()
    private var pressureNotes: [Wheel: String] = [:]
    private var tireRequestFailed = false

    init(history: [Wheel: MonitorEvent.Pressure] = [:]) {
        lastPressures = [:]
        restore(history)
    }

    mutating func restore(_ history: [Wheel: MonitorEvent.Pressure], at now: Date = Date()) {
        for (wheel, sample) in history where sample.valid(at: now) && sample.time > (lastPressures[wheel]?.time ?? 0) {
            lastPressures[wheel] = sample
        }
    }

    mutating func accept(_ event: MonitorEvent, at now: Date) {
        orbit.accept(event, at: now)
        switch event.kind {
        case "drive":
            let next = VehicleTrip(event)
            // Conflicting equal-time replies cannot resurrect a canceled trip.
            if event.time == trip.time, trip.value != next {
                trip.value = trip.value?.mergingEqualTimestampConflict(with: next)
            } else {
                trip.update(next, time: event.time, now: now)
            }
            let mph = event.mph.flatMap { $0.isFinite && (0...300).contains($0) ? $0 : nil }
            speed.update(mph.map { $0 * 0.44704 }, time: event.time, now: now)
            gear.update(event.gear.flatMap(Gear.init(rawValue:)), time: event.time, now: now)
            power.update(event.kw.flatMap { (-2000...2000).contains($0) ? $0 : nil }, time: event.time, now: now)
        case "charge":
            battery.update(event.percent.flatMap { (0...100).contains($0) ? $0 : nil }, time: event.time, now: now)
        case "tires":
            tireRequestFailed = event.readFailed == true
            confirmed.removeAll()
            guard !tireRequestFailed else { return }
            for wheel in Wheel.allCases {
                guard let sample = event.wheels?[wheel.rawValue] else {
                    pressureNotes[wheel] = "No wheel sample"
                    continue
                }
                guard sample.valid(at: now) else {
                    if sample.time <= 0 { pressureNotes[wheel] = "Missing sample time" }
                    else if sample.time > now.timeIntervalSince1970 { pressureNotes[wheel] = "Invalid sample time" }
                    else { pressureNotes[wheel] = "Invalid pressure" }
                    continue
                }
                if sample.time > (lastPressures[wheel]?.time ?? 0) { lastPressures[wheel] = sample }
                if lastPressures[wheel] == sample {
                    confirmed.insert(wheel)
                    pressureNotes[wheel] = nil
                }
            }
        default: break
        }
    }

    func speedReading(at now: Date) -> SpeedReading {
        if let value = speed.fresh(at: now, for: SpeedFeed.freshness) { return .live(value) }
        if speed.value != nil { return .stale }
        return speed.time == nil ? .waiting : .invalid
    }

    func signals(at now: Date) -> DashboardSignals {
        let history = lastPressures.filter { $0.value.valid(at: now) }
        let current = history.filter { wheel, sample in
            confirmed.contains(wheel) && now.timeIntervalSince1970 - sample.time <= 300
        }
        var notes = pressureNotes
        for wheel in Wheel.allCases where history[wheel] == nil && notes[wheel] == nil {
            notes[wheel] = "Waiting for wheel sample"
        }
        return DashboardSignals(orbit: orbit.values(at: now, trip: trip.fresh(at: now, for: 3)), gear: gear.fresh(at: now, for: 3), battery: battery.fresh(at: now, for: 60),
                                power: power.fresh(at: now, for: 3), pressures: current,
                                lastKnownPressures: history.filter { current[$0.key] == nil },
                                pressureNotes: notes, tireRequestFailed: tireRequestFailed,
                                trip: trip.fresh(at: now, for: 3))
    }
}
