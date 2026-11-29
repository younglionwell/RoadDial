import Foundation

enum SpeedUnit: String, CaseIterable {
    case metric = "km/h"
    case imperial = "mph"

    func number(for metersPerSecond: Double) -> String {
        let value = self == .metric ? metersPerSecond * 3.6 : metersPerSecond / 0.44704
        return String(format: "%.0f", value.rounded())
    }
}

enum InputSource: String, CaseIterable {
    case gps = "GPS"
    case monitor = "Tesla BLE"

    var title: String {
        switch self {
        case .demo: return "DEMO"
        case .gps: return "PHONE GPS"
        case .monitor: return "TESLA BLE"
        }
    }
    case demo = "Demo"
}

enum SpeedReading: Equatable {
    case waiting, invalid, stale, live(Double)

    var notice: String? {
        switch self {
        case .waiting: return "Waiting for speed"
        case .invalid: return "Speed unavailable"
        case .stale: return "Signal stale"
        case .live: return nil
        }
    }
}

/// Keeps only the latest speed, measurement time and feed start time in memory.
struct SpeedFeed {
    static let freshness: TimeInterval = 3
    private(set) var source: InputSource = .gps
    private var started = Date.distantPast
    private var latest: Date?
    private var speed: Double?

    mutating func reset(to source: InputSource, at now: Date) {
        self.source = source
        started = now
        latest = nil
        speed = nil
    }

    mutating func accept(_ value: Double?, measuredAt stamp: Date, now: Date, from source: InputSource) {
        guard source == self.source, stamp >= started, latest.map({ stamp > $0 }) ?? true else { return }
        // A future fix must never outlive its freshness window or block subsequent valid fixes.
        guard stamp <= now else { return }
        latest = stamp
        speed = value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    func reading(at now: Date) -> SpeedReading {
        guard let latest else { return .waiting }
        guard let speed else { return .invalid }
        let age = now.timeIntervalSince(latest)
        guard age >= 0 && age <= Self.freshness else { return .stale }
        return .live(speed)
    }

    static func gpsSpeed(_ value: Double, speedAccuracy: Double, horizontalAccuracy: Double) -> Double? {
        guard horizontalAccuracy >= 0, horizontalAccuracy <= 65,
              speedAccuracy >= 0, speedAccuracy <= 4,
              value.isFinite, value >= 0 else { return nil }
        return value
    }
}

enum DemoDrive {
    static let metersPerSecond: Double = 68 / 3.6

    static func progress(elapsed: TimeInterval, distance: Double) -> Double {
        guard distance > 0 else { return 0 }
        let laps = max(0, elapsed) * metersPerSecond / distance
        return laps.truncatingRemainder(dividingBy: 1)
    }
}

enum ConnectionIssue: Equatable {
    case permissionDenied, bluetoothOff, bluetoothUnavailable, notFound, noResponse, keyUnavailable, roleUnverified

    init?(status: String) {
        switch status {
        case "Bluetooth access denied.": self = .permissionDenied
        case "Bluetooth is off.": self = .bluetoothOff
        case "Bluetooth LE unavailable.", "Bluetooth unavailable.", "Tesla service unavailable.", "Bluetooth service incomplete.": self = .bluetoothUnavailable
        case "Vehicle not found nearby.": self = .notFound
        case "No response from the car.", "Connection failed.", "Vehicle disconnected.",
             "Reconnect attempts exhausted. Tap Connect read-only.", "Vehicle data session unavailable.",
             "Bluetooth reset. Run the check again.": self = .noResponse
        case "Saved vehicle key unavailable. Connect manually.", "Local key unavailable. Unlock iPhone and try again.",
             "Request a read-only key while parked.": self = .keyUnavailable
        case "Read-only role could not be verified.", "Saved key needs verification. Connect manually.": self = .roleUnverified
        default: return nil
        }
    }
}

enum RoadDialSourceBadge: Equatable {
    case demo, gps, connected, waitingForVehicleData, searching, reconnecting, disconnected

    init(source: InputSource, verified: Bool, speed: SpeedReading, busy: Bool, retrying: Bool, reconnectingSaved: Bool = false) {
        switch source {
        case .demo: self = .demo
        case .gps: self = .gps
        case .monitor:
            if verified {
                if case .live = speed { self = .connected } else { self = .waitingForVehicleData }
            } else if retrying || (busy && reconnectingSaved) { self = .reconnecting }
            else if busy { self = .searching }
            else { self = .disconnected }
        }
    }
}
