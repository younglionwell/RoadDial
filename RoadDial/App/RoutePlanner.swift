import MapKit
import Network
import SwiftUI

extension RoadPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    init(_ coordinate: CLLocationCoordinate2D) { self.init(latitude: coordinate.latitude, longitude: coordinate.longitude) }
}

struct DashboardRoute: Identifiable {
    let id = UUID()
    let title: String
    let distance: CLLocationDistance
    let plannedDuration: TimeInterval?
    let polyline: MKPolyline
    let diagram: [MKMapPoint]
    let progress: RouteProgress
    let endpoint: CLLocationCoordinate2D
    private let geometryLength: CLLocationDistance

    init?(title: String, distance: Double, plannedDuration: TimeInterval, polyline: MKPolyline, steps: [RouteProgress.Step] = []) {
        guard polyline.pointCount > 1 else { return nil }
        self.title = title
        self.distance = distance
        self.plannedDuration = plannedDuration.isFinite && plannedDuration > 0 ? plannedDuration : nil
        self.progress = RouteProgress(steps: steps)
        self.polyline = polyline
        let count = polyline.pointCount
        let points = polyline.points()
        self.geometryLength = (1..<count).reduce(0) { $0 + points[$1 - 1].distance(to: points[$1]) }
        let step = max(1, (count + 398) / 400)
        self.diagram = stride(from: 0, to: count - 1, by: step).map { points[$0] } + [points[count - 1]]
        self.endpoint = points[count - 1].coordinate
    }

    // Fixed public example coordinates. Neither endpoint comes from Core Location.
    static let demoOrigin = CLLocationCoordinate2D(latitude: 31.229, longitude: 121.458)
    static let demoDestination = CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)

    static let demoSketch: DashboardRoute = {
        let endpoints = [demoOrigin, demoDestination]
        let line = MKPolyline(coordinates: endpoints, count: endpoints.count)
        return demoRoute(polyline: line, distance: MKMapPoint(demoOrigin).distance(to: MKMapPoint(demoDestination)))!
    }()

    static func demoRoute(polyline: MKPolyline, distance: Double, steps: [RouteProgress.Step] = []) -> DashboardRoute? {
        guard distance.isFinite, distance > 0 else { return nil }
        return DashboardRoute(title: String(localized: "Shanghai city centre"), distance: distance,
                              plannedDuration: distance / DemoDrive.metersPerSecond, polyline: polyline, steps: steps)
    }

    func demoPose(fraction: Double) -> (RoadPoint, MapDirection) {
        // Follow every vertex, including bends that are simplified in the offline drawing.
        let points = polyline.points()
        var remaining = min(1, max(0, fraction)) * geometryLength
        for index in 1..<polyline.pointCount {
            let a = points[index - 1], b = points[index]
            let length = a.distance(to: b)
            guard length > 0 else { continue }
            if remaining <= length || index == polyline.pointCount - 1 {
                let t = min(1, remaining / length)
                let point = MKMapPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y))
                let degrees = (atan2(b.x - a.x, a.y - b.y) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
                return (RoadPoint(point.coordinate), MapDirection(degrees: degrees, source: .demo))
            }
            remaining -= length
        }
        return (RoadPoint(endpoint), MapDirection(degrees: 0, source: .demo))
    }

}

@MainActor
final class RoutePlanner: ObservableObject {
    enum Phase: Equatable { case idle, searching, results, empty, calculating, ready, failed, noRoute, offline }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var route: DashboardRoute?
    @Published private(set) var results: [MKMapItem] = []
    @Published private(set) var offline = false
    enum DemoStatus { case loading, ready, unavailable }
    @Published private(set) var demoRoadRoute: DashboardRoute?
    @Published private(set) var demoStatus: DemoStatus = .loading

    private var generation = UUID()
    private var search: MKLocalSearch?
    private var directions: MKDirections?
    private let network = NWPathMonitor()

    init() {
        network.pathUpdateHandler = { [weak self] path in
            let offline = path.status == .unsatisfied
            Task { @MainActor in
                guard let self else { return }
                self.offline = offline
                if offline {
                    self.cancelRequests()
                    self.phase = .offline
                } else if self.phase == .offline {
                    self.phase = .idle
                }
            }
        }
        network.start(queue: DispatchQueue(label: "RoadDial.reachability"))
    }

    deinit { network.cancel() }

    func loadDemoRoadRoute() async {
        // SwiftUI cancels this task on source, connectivity or foreground changes.
        while !Task.isCancelled, !offline, demoRoadRoute == nil {
            demoStatus = .loading
            let request = MKDirections.Request()
            request.source = Self.mapItem(at: DashboardRoute.demoOrigin)
            request.destination = Self.mapItem(at: DashboardRoute.demoDestination)
            request.transportType = .automobile
            let directions = MKDirections(request: request)
            do {
                let reply = try await withTaskCancellationHandler {
                    try await directions.calculate()
                } onCancel: { directions.cancel() }
                guard !Task.isCancelled else { return }
                if let first = reply.routes.first,
                   let road = DashboardRoute.demoRoute(polyline: first.polyline, distance: first.distance, steps: first.steps.map(RouteProgress.Step.init)) {
                    demoRoadRoute = road
                    demoStatus = .ready
                    return
                }
            } catch {
                guard !Task.isCancelled else { return }
            }
            demoStatus = .unavailable
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
        }
    }

    private static func mapItem(at coordinate: CLLocationCoordinate2D) -> MKMapItem {
        if #available(iOS 26.0, *) {
            return MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: nil)
        }
        return MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
    }

    func cancelRequests() {
        generation = UUID()
        search?.cancel()
        directions?.cancel()
        search = nil
        directions = nil
        results = []
        phase = offline ? .offline : .idle
    }

    func clearRoute() {
        cancelRequests()
        route = nil
    }

    func find(_ query: String, near point: RoadPoint) async {
        cancelRequests()
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !offline, !term.isEmpty else { return }
        let token = generation
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = term
        request.region = MKCoordinateRegion(center: point.coordinate, latitudinalMeters: 35_000, longitudinalMeters: 35_000)
        let operation = MKLocalSearch(request: request)
        search = operation
        phase = .searching
        do {
            let reply = try await operation.start()
            guard token == generation else { return }
            results = Array(reply.mapItems.prefix(12))
            phase = results.isEmpty ? .empty : .results
        } catch {
            guard token == generation else { return }
            let err = error as NSError
            phase = err.domain == MKErrorDomain && err.code == MKError.Code.placemarkNotFound.rawValue
                ? .empty : failure(error)
        }
    }

    func calculate(to destination: MKMapItem, from start: RoadPoint) async {
        cancelRequests()
        guard !offline else { return }
        let token = generation
        let request = MKDirections.Request()
        request.source = Self.mapItem(at: start.coordinate)
        request.destination = destination
        request.transportType = .automobile
        let operation = MKDirections(request: request)
        directions = operation
        phase = .calculating
        do {
            let reply = try await operation.calculate()
            guard token == generation else { return }
            guard let first = reply.routes.first,
                  let planned = DashboardRoute(title: destination.name ?? String(localized: "Destination"),
                                               distance: first.distance, plannedDuration: first.expectedTravelTime, polyline: first.polyline,
                                               steps: first.steps.map(RouteProgress.Step.init)) else {
                phase = .noRoute
                return
            }
            route = planned
            phase = .ready
        } catch {
            guard token == generation else { return }
            let err = error as NSError
            phase = err.domain == MKErrorDomain && err.code == MKError.Code.directionsNotFound.rawValue
                ? .noRoute : failure(error)
        }
    }

    private func failure(_ error: Error) -> Phase {
        let e = error as NSError
        return offline || (e.domain == NSURLErrorDomain && e.code == NSURLErrorNotConnectedToInternet) ? .offline : .failed
    }
}
