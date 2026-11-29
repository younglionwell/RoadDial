import Foundation

struct RoadPoint: Equatable {
    let latitude: Double
    let longitude: Double

    var isValid: Bool { (-90...90).contains(latitude) && (-180...180).contains(longitude) }
}

struct NavigationFix: Equatable {
    let point: RoadPoint
    let accuracy: Double
    let date: Date
    let course: Double?

    init?(point: RoadPoint, date: Date, accuracy: Double, course: Double, courseAccuracy: Double, speed: Double) {
        guard point.isValid, (0...65).contains(accuracy) else { return nil }
        self.point = point
        self.accuracy = accuracy
        self.date = date
        self.course = speed.isFinite && speed >= 0.8 && (0...45).contains(courseAccuracy) && (0..<360).contains(course) ? course : nil
    }

    static func isFresh(_ date: Date, at now: Date) -> Bool {
        (0...10).contains(now.timeIntervalSince(date))
    }
}

struct MapDirection: Equatable {
    enum Source { case course, compass, demo }
    let degrees: Double
    let source: Source

    var cardinal: String {
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return names[Int((degrees / 45).rounded()) % 8]
    }
}
