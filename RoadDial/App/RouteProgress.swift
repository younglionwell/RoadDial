import MapKit

/// Instructions begin at the first point of their MapKit step. Keep their ordered
/// geometry so that crossing a road twice does not silently select the first visit.
struct RouteProgress {
    struct Step {
        let instruction: String
        let line: MKPolyline

        init(instruction: String, line: MKPolyline) {
            self.instruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
            self.line = line
        }

        init(_ step: MKRoute.Step) {
            self.init(instruction: step.instructions, line: step.polyline)
        }
    }

    struct Cue {
        let instruction: String
        let meters: Double

        // Use the supplied instruction as the authority for handedness. Compound
        // or unrecognized maneuvers keep a neutral symbol and Apple's full text.
        var symbol: String {
            let text = instruction.lowercased()
            let right = ["turn right", "右转", "向右转"].contains { text.hasPrefix($0) }
            let left = ["turn left", "左转", "向左转"].contains { text.hasPrefix($0) }
            if right { return "arrow.turn.up.right" }
            if left { return "arrow.turn.up.left" }
            return "map"
        }
    }

    private struct Segment {
        let a: MKMapPoint
        let dx: Double
        let dy: Double
        let length: Double
        let start: Double
        let heading: Double
    }
    private let segments: [Segment]
    private let boundaries: [(meters: Double, instruction: String)]
    private let length: Double

    init(steps: [Step]) {
        var segments: [Segment] = []
        var boundaries: [(meters: Double, instruction: String)] = []
        var offset = 0.0
        var end: MKMapPoint?
        var complete = true
        for (index, step) in steps.enumerated() {
            let count = step.line.pointCount
            // MapKit can include empty introductory or arrival steps.
            guard count > 0 else {
                if !step.instruction.isEmpty && end != nil && index < steps.count - 1 { complete = false }
                continue
            }
            let points = step.line.points()
            if let end, end.distance(to: points[0]) > 5 { complete = false; break }
            if !step.instruction.isEmpty || count > 1 {
                if boundaries.last?.meters == offset { boundaries.removeLast() }
                boundaries.append((offset, step.instruction))
            }
            for i in 1..<count {
                let a = points[i - 1], b = points[i]
                let length = a.distance(to: b)
                guard length.isFinite, abs(b.x - a.x) < MKMapRect.world.width / 2 else { complete = false; break }
                guard length > 0 else { continue }
                let dx = b.x - a.x, dy = b.y - a.y
                let heading = (atan2(dx, -dy) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
                segments.append(Segment(a: a, dx: dx, dy: dy, length: length, start: offset, heading: heading))
                offset += length
            }
            end = points[count - 1]
        }
        self.segments = complete ? segments : []
        self.boundaries = boundaries
        self.length = offset
    }

    func next(at point: RoadPoint, accuracy: Double, course: Double) -> Cue? {
        guard point.isValid, (0...25).contains(accuracy), (0..<360).contains(course), !segments.isEmpty else { return nil }
        let here = MKMapPoint(point.coordinate)
        let corridor = max(12, accuracy * 1.5)
        let radius = corridor * MKMapPointsPerMeterAtLatitude(point.latitude)
        var matches: [(offset: Double, separation: Double, heading: Double)] = []
        for s in segments {
            let x = here.x - s.a.x, y = here.y - s.a.y
            guard x >= min(0, s.dx) - radius, x <= max(0, s.dx) + radius,
                  y >= min(0, s.dy) - radius, y <= max(0, s.dy) + radius else { continue }
            let t = min(1, max(0, (x * s.dx + y * s.dy) / (s.dx * s.dx + s.dy * s.dy)))
            let projected = MKMapPoint(x: s.a.x + t * s.dx, y: s.a.y + t * s.dy)
            let separation = here.distance(to: projected)
            if separation <= corridor { matches.append((s.start + t * s.length, separation, s.heading)) }
        }
        guard let closest = matches.min(by: { $0.separation < $1.separation }) else { return nil }
        let uncertainty = max(4, accuracy)
        let plausible = matches.filter { $0.separation <= closest.separation + uncertainty }
        // Distant visits to the same position include stacked roads, loops and retraces.
        guard plausible.allSatisfy({ abs($0.offset - closest.offset) <= 2 * uncertainty + 5 }),
              plausible.contains(where: {
                  let angle = abs($0.heading - course)
                  return min(angle, 360 - angle) < 60
              }), closest.offset < length - uncertainty else { return nil }
        if boundaries.contains(where: { $0.meters > 0 && abs($0.meters - closest.offset) <= uncertainty }) { return nil }
        guard let next = boundaries.first(where: { $0.meters > closest.offset + uncertainty }),
              !next.instruction.isEmpty else { return nil }
        return Cue(instruction: next.instruction, meters: next.meters - closest.offset)
    }
}
