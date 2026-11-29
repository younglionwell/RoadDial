import MapKit
import SwiftUI

struct DemoMapPanel: View {
    let route: DashboardRoute
    let point: RoadPoint
    let direction: MapDirection
    let routeStatus: RoutePlanner.DemoStatus
    let offline: Bool
    let ice: Color
    let panel: Color
    var follow = true
    var badge: ManeuverBadge? = nil
    @State private var tiles: TileStatus = .loading

    enum TileStatus { case loading, ready, unavailable }

    private var message: LocalizedStringKey {
        if offline { return "Offline · route sketch, no basemap" }
        if routeStatus == .unavailable || tiles == .unavailable {
            return "Map unavailable · route sketch, no basemap"
        }
        return "Loading · route sketch, no basemap"
    }

    var body: some View {
        ZStack {
            if !offline, routeStatus == .ready {
                NavigationRoadMap(route: route, point: point, course: direction.degrees, follow: follow, topInset: badge == nil ? 30 : 70, demo: true) { next in
                    DispatchQueue.main.async { if tiles != next { tiles = next } }
                }
                .overlay(alignment: .topLeading) { if tiles == .ready { badge } }
            }
            if offline || routeStatus != .ready || tiles != .ready {
                RouteDiagram(route: route, point: point, direction: direction, ice: ice)
                    .background(panel)
                    .overlay(alignment: .topLeading) {
                        Text(message).font(.caption.weight(.medium))
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(panel.opacity(0.94), in: Capsule())
                            .padding(4).accessibilityIdentifier("sketch-status")
                    }
            }
        }
    }
}

/// Both the live and the explicitly labeled demo panels use the same native camera.
struct NavigationRoadMap: UIViewRepresentable {
    let route: DashboardRoute?
    let point: RoadPoint?
    let course: Double?
    let follow: Bool
    var topInset: CGFloat = 30
    var demo = false
    var showDestination = true
    var reportTiles: ((DemoMapPanel.TileStatus) -> Void)?

    final class RoadMapView: MKMapView {
        var line: MKPolyline?
        var point: RoadPoint?
        var course: Double?
        var follow = false
        var topInset: CGFloat = 30
        private var previousInset: CGFloat = 0
        private var previousSize = CGSize.zero
        private var previousLine: MKPolyline?
        private var previousPoint: RoadPoint?
        private var previousHeading: Double?
        private var wasFollowing = false

        override func layoutSubviews() {
            super.layoutSubviews()
            updateCamera()
        }

        func updateCamera() {
            guard bounds.width > 60, bounds.height > 60 else { return }
            let following = follow && point != nil && course != nil
            let resized = previousSize != bounds.size || previousInset != topInset
            previousInset = topInset
            let newRoute = previousLine !== line
            let moved = previousPoint != point
            let heading = following ? course : nil
            guard resized || newRoute || wasFollowing != following || moved || heading != previousHeading else { return }
            previousSize = bounds.size
            previousLine = line
            previousPoint = point
            previousHeading = heading
            wasFollowing = following
            if following, let point, let heading {
                let radians = heading * .pi / 180
                let origin = MKMapPoint(point.coordinate)
                let ahead = 48 * MKMapPointsPerMeterAtLatitude(point.latitude)
                let center = MKMapPoint(x: origin.x + ahead * sin(radians), y: origin.y - ahead * cos(radians))
                setCamera(MKMapCamera(lookingAtCenter: center.coordinate, fromDistance: 490, pitch: 55, heading: heading), animated: false)
            } else {
                if camera.pitch != 0 || camera.heading != 0 {
                    let flat = camera.copy() as! MKMapCamera
                    flat.pitch = 0
                    flat.heading = 0
                    setCamera(flat, animated: false)
                }
                if let line {
                    var rect = line.boundingMapRect
                    if let point {
                        let p = MKMapPoint(point.coordinate)
                        rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1))
                    }
                    setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: min(bounds.height * 0.45, topInset), left: 22, bottom: 26, right: 22), animated: false)
                } else if let point {
                    setRegion(MKCoordinateRegion(center: point.coordinate, latitudinalMeters: 900, longitudinalMeters: 900), animated: false)
                }
            }
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        let position = MKPointAnnotation()
        let destination = MKPointAnnotation()
        var course: Double?
        let reportTiles: ((DemoMapPanel.TileStatus) -> Void)?

        init(demo: Bool, reportTiles: ((DemoMapPanel.TileStatus) -> Void)?) {
            self.reportTiles = reportTiles
            position.title = demo ? String(localized: "Demo position") : String(localized: "Current location")
            destination.title = demo ? String(localized: "Demo destination") : String(localized: "Destination")
        }

        func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
            if fullyRendered { reportTiles?(.ready) }
            updateMarker(in: mapView)
        }

        func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: Error) {
            let e = error as NSError
            if e.domain == NSURLErrorDomain, e.code == NSURLErrorCancelled { return }
            reportTiles?(.unavailable)
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKPolylineRenderer(polyline: line)
            renderer.strokeColor = UIColor(red: 0.02, green: 0.69, blue: 1, alpha: 1)
            renderer.lineWidth = 6
            renderer.lineCap = .round
            renderer.lineJoin = .round
            return renderer
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation === destination {
                let pin = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
                pin.markerTintColor = .systemOrange
                pin.glyphImage = UIImage(systemName: "flag.checkered")
                pin.titleVisibility = .hidden
                pin.displayPriority = .required
                pin.accessibilityLabel = destination.title
                return pin
            }
            guard annotation === position else { return nil }
            let marker = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            marker.bounds.size = CGSize(width: 28, height: 28)
            marker.backgroundColor = .systemBlue
            marker.layer.cornerRadius = 14
            marker.layer.borderColor = UIColor.white.cgColor
            marker.layer.borderWidth = 2
            let arrow = UIImageView(frame: marker.bounds.insetBy(dx: 5, dy: 5))
            arrow.image = UIImage(systemName: "location.north.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
            arrow.contentMode = .scaleAspectFit
            arrow.tag = 1
            marker.addSubview(arrow)
            marker.displayPriority = .required
            marker.collisionMode = .none
            marker.zPriority = .max
            marker.accessibilityLabel = position.title
            orient(marker, in: mapView)
            return marker
        }

        private func orient(_ marker: MKAnnotationView, in map: MKMapView) {
            let arrow = marker.viewWithTag(1)
            arrow?.isHidden = course == nil
            arrow?.transform = CGAffineTransform(rotationAngle: ((course ?? 0) - map.camera.heading) * .pi / 180)
        }

        func updateMarker(in map: MKMapView) {
            if let marker = map.view(for: position) { orient(marker, in: map) }
            let value = map.camera.pitch > 1 ? "3D" : "2D"
            if map.accessibilityValue != value { map.accessibilityValue = value }
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) { updateMarker(in: mapView) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(demo: demo, reportTiles: reportTiles) }

    func makeUIView(context: Context) -> RoadMapView {
        let map = RoadMapView(frame: .zero)
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .default)
        map.showsBuildings = true
        map.isScrollEnabled = false
        map.isZoomEnabled = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsCompass = false
        map.delegate = context.coordinator
        map.accessibilityIdentifier = demo ? "demo-road-map" : "iphone-map"
        map.accessibilityLabel = String(localized: "Apple Maps route map")
        return map
    }

    func updateUIView(_ map: RoadMapView, context: Context) {
        let coordinator = context.coordinator
        if map.line !== route?.polyline {
            if let old = map.line { map.removeOverlay(old); map.removeAnnotation(coordinator.destination) }
            map.line = route?.polyline
            if let route {
                map.addOverlay(route.polyline, level: .aboveRoads)
                coordinator.destination.coordinate = route.endpoint
                if showDestination { map.addAnnotation(coordinator.destination) }
            }
        }
        let hasMarker = map.annotations.contains { $0 === coordinator.position }
        if let point {
            if map.point != point { coordinator.position.coordinate = point.coordinate }
            if !hasMarker { map.addAnnotation(coordinator.position) }
        } else if hasMarker {
            map.removeAnnotation(coordinator.position)
        }
        coordinator.course = course
        map.point = point
        map.course = course
        map.follow = follow
        map.topInset = topInset
        map.updateCamera()
        coordinator.updateMarker(in: map)
    }

    static func dismantleUIView(_ map: RoadMapView, coordinator: Coordinator) { map.delegate = nil }
}
