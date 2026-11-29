import Foundation

struct ReportedPoint: Decodable, Equatable {
    let latitude: Double
    let longitude: Double
    let datum: String

    var mapPoint: RoadPoint? {
        let point = RoadPoint(latitude: latitude, longitude: longitude)
        guard datum == "WGS", point.isValid, abs(latitude) <= 85.05112878, latitude != 0 || longitude != 0 else { return nil }
        return point
    }
}

struct VehiclePin: Equatable {
    let point: RoadPoint
    let heading: Double?
}

struct Track: Equatable {
    var title: String?
    var artist: String?
    var source: Int?
}

struct TrackTime: Equatable {
    private(set) var elapsed: Int?
    private(set) var duration: Int?
    private(set) var fraction: Double?

    init(elapsed: Int? = nil, duration: Int? = nil, unit: String? = nil) {
        let length = duration.flatMap { $0 > 0 ? $0 : nil }
        let position = elapsed.flatMap { value in
            value >= 0 && (length.map { value <= $0 } ?? true) ? value : nil
        }
        if let position, let length {
            // The two values come from the same detail packet, so their common unit cancels out.
            fraction = Double(position) / Double(length)
        }
        if unit == "seconds" {
            self.elapsed = position
            self.duration = length
        }
    }
}

struct OrbitMusic: Equatable {
    var track = Track()
    var time = TrackTime()
}

private func clean(_ value: String?) -> String? {
    guard let s = value?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty,
          s.count <= 256, s.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
    return s
}

// A detail packet has no track ID. A newer equal identity must bracket a detail
// sample before it can furnish progress. Delayed, missing or changed inputs invalidate it.
struct MediaReadings {
    private var meta = Measurement<Track>()
    private var detail = Measurement<TrackTime>()
    private var confirmed = Measurement<TrackTime>()
    private var identitySince = Double.infinity
    private var detailSource: String?
    // Live station sources in the pinned BLE SDK do not represent seekable tracks.
    private static let liveRadioSources: Set<Int> = [
        1, 2, 3, 10, 13, 14, 19, 24 // AM, FM, XM, DAB, USRadio, EURadio, SiriusXM, OnlineRadio
    ]

    mutating func accept(_ e: MonitorEvent, at now: Date) {
        let maxAge: TimeInterval = 8
        let valid = e.time.flatMap { (0...maxAge).contains(now.timeIntervalSince1970 - $0) ? $0 : nil }
        switch e.kind {
        case "media":
            guard let stamp = valid else { meta.value = nil; detail.value = nil; confirmed.value = nil; return }
            if let prior = meta.time, stamp < prior { return }
            let track = Track(title: clean(e.title), artist: clean(e.artist), source: e.sourceID)
            if meta.fresh(at: now, for: maxAge) != track {
                identitySince = stamp
                detail.value = nil
                confirmed.value = nil
                detailSource = nil
            } else if let time = detail.time, time > identitySince, time <= stamp {
                confirmed.update(detail.fresh(at: now, for: maxAge), time: time, now: now)
            }
            meta.update(track, time: stamp, now: now)
        case "mediaDetail":
            guard let stamp = valid else { detail.value = nil; confirmed.value = nil; return }
            if let prior = detail.time, stamp <= prior { return }
            let source = clean(e.detailSource)
            let changed = detailSource != nil && source != detailSource
            detailSource = source
            if changed { identitySince = stamp; confirmed.value = nil }
            var timing: TrackTime?
            if stamp > identitySince, let track = meta.fresh(at: now, for: maxAge), track.title != nil,
               let trackSource = track.source, trackSource > 0, !Self.liveRadioSources.contains(trackSource),
               e.readFailed != true {
                timing = TrackTime(elapsed: e.elapsedRaw, duration: e.durationRaw, unit: e.timeUnit)
            }
            if timing?.fraction == nil { confirmed.value = nil }
            detail.update(timing, time: stamp, now: now)
        default: break
        }
    }

    func music(at now: Date) -> OrbitMusic {
        guard let track = meta.fresh(at: now, for: 8) else { return OrbitMusic() }
        return OrbitMusic(track: track, time: confirmed.fresh(at: now, for: 8) ?? TrackTime())
    }
}

enum DriverSide: String, CaseIterable { case unknown, left, right }
enum BodyPanel: String, CaseIterable {
    case df, pf, dr, pr, front, rear

    func name(for side: DriverSide) -> String {
        switch self {
        case .front: return "前备厢"
        case .rear: return "后备厢"
        case .df: return side == .unknown ? "主驾前门" : side == .left ? "左前门" : "右前门"
        case .dr: return side == .unknown ? "主驾后门" : side == .left ? "左后门" : "右后门"
        case .pf: return side == .unknown ? "副驾前门" : side == .left ? "右前门" : "左前门"
        case .pr: return side == .unknown ? "副驾后门" : side == .left ? "右后门" : "左后门"
        }
    }
}

struct OrbitBody {
    var panels: [String: Bool] = [:]
    var locked: Bool?
    var heater: Bool?
    func status(_ panel: BodyPanel) -> Bool? { panels[panel.rawValue] }
    var opened: [BodyPanel] { BodyPanel.allCases.filter { status($0) == true } }
    var unknown: [BodyPanel] { BodyPanel.allCases.filter { status($0) == nil } }
    func notice(_ side: DriverSide) -> String {
        let items = opened.isEmpty ? unknown : opened
        guard !items.isEmpty else { return "四门与前后备厢已关" }
        let names = items.count > 2 ? "\(items.count) 处" : items.map { $0.name(for: side) }.joined(separator: "、")
        return names + (opened.isEmpty ? "未知" : "未关")
    }
}

struct OrbitValues {
    var body = OrbitBody()
    var odometerKm: Double?
    var music = OrbitMusic()
    var pin: VehiclePin?
    var destinationPin: RoadPoint?
    var navigationKnown = false
}

struct OrbitReadings {
    private var closures = Measurement<OrbitBody>()
    private var heater = Measurement<Bool>()
    private var odo = Measurement<Double>()
    private var position = Measurement<VehiclePin>()
    private var fixTime: Double?
    private var target = ActiveDestinationPin()
    private var navigationKnown = Measurement<Bool>()
    private var media = MediaReadings()

    mutating func accept(_ e: MonitorEvent, at now: Date) {
        switch e.kind {
        case "closures":
            closures.update(OrbitBody(panels: e.panels ?? [:], locked: e.locked), time: e.time, now: now)
        case "climate":
            heater.update(e.heater, time: e.time, now: now)
        case "drive":
            let km = e.odometerMiles100.flatMap { $0 >= 0 ? Double($0) * 0.01609344 : nil }
            odo.update(km, time: e.time, now: now)
            target.accept(e, at: now)
            navigationKnown.update(VehicleTrip(e) != nil || e.destination == "", time: e.time, now: now)
        case "location":
            // Envelope ordering and fix age are independent. A delayed packet
            // cannot overwrite a newer fix, and a fix cannot legitimize a future envelope.
            guard let stamp = e.time, stamp.isFinite, stamp > 0 else { position.value = nil; return }
            guard stamp <= now.timeIntervalSince1970, stamp >= (position.time ?? 0) else { return }
            let measured = e.fixTime ?? stamp
            let validFix = measured <= stamp && (0...8).contains(now.timeIntervalSince1970 - measured)
            let pin = e.position?.mapPoint.map { VehiclePin(point: $0, heading: e.heading.flatMap { (0..<360).contains($0) ? $0 : nil }) }
            position.update(validFix ? pin : nil, time: stamp, now: now)
            fixTime = measured
        case "media", "mediaDetail":
            media.accept(e, at: now)
        default: break
        }
    }

    func values(at now: Date, trip: VehicleTrip?) -> OrbitValues {
        var body = closures.fresh(at: now, for: 10) ?? OrbitBody()
        body.heater = heater.fresh(at: now, for: 25)
        let fixFresh = fixTime.map { (0...8).contains(now.timeIntervalSince1970 - $0) } ?? false
        return OrbitValues(body: body, odometerKm: odo.fresh(at: now, for: 5), music: media.music(at: now),
                           pin: trip == nil || !fixFresh ? nil : position.fresh(at: now, for: 8),
                           destinationPin: target.point(for: trip),
                           navigationKnown: navigationKnown.fresh(at: now, for: 3) == true)
    }
}

enum OrbitBackdrop: Equatable {
    case mapKit, demoDrawing, unavailable
    static func select(ready: Bool, demo: Bool, hasPin: Bool) -> Self {
        if ready && hasPin { return .mapKit }
        return demo && hasPin ? .demoDrawing : .unavailable
    }
}

/// A trusted destination is valid for the confirmed itinerary, not just the
/// single response that carried the coordinates. Do not inherit the car's datum.
struct ActiveDestinationPin {
    private var stamp: Double?
    private var name: String?
    private var pin: RoadPoint?

    mutating func accept(_ e: MonitorEvent, at now: Date) {
        guard let time = e.time, time.isFinite, time > 0, time <= now.timeIntervalSince1970,
              stamp.map({ time >= $0 }) ?? true else { return }
        let next = VehicleTrip(e)?.destination
        // An explicitly empty or invalid name ends the old itinerary. A packet
        // which merely omitted all route fields is not a cancel notification.
        if e.destination != nil && next == nil {
            name = nil; pin = nil; stamp = time
            return
        }
        guard let next else { return }
        if stamp == time {
            if name != next || ((e.target.flatMap { $0.mapPoint }).map { $0 != pin } == true) {
                name = nil; pin = nil
            }
            return
        }
        if name != next || stamp.map({ time - $0 > 10 }) == true { pin = nil }
        name = next
        if let point = e.target?.mapPoint { pin = point }
        stamp = time
    }

    func point(for trip: VehicleTrip?) -> RoadPoint? {
        guard let destination = trip?.destination, destination == name else { return nil }
        return pin
    }
}

/// A render finishes only if its generation is still pending. Canceling or
/// failing an in-flight render does not invalidate the last completed frame.
struct OrbitMapFrames<Request, Frame> {
    private(set) var front: Frame?
    private(set) var pending: (id: UUID, request: Request)?

    mutating func begin(_ request: Request) -> UUID {
        let id = UUID()
        pending = (id, request)
        return id
    }

    @discardableResult mutating func complete(_ id: UUID, frame: Frame?) -> Bool {
        guard pending?.id == id else { return false }
        pending = nil
        if let frame { front = frame }
        return true
    }

    mutating func reset() { self = Self() }
}
