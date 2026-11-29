import MapKit
import SwiftUI

struct RouteCard: View {
    let route: DashboardRoute?
    let point: RoadPoint?
    let direction: MapDirection?
    let demo: Bool
    let demoStatus: RoutePlanner.DemoStatus
    let offline: Bool
    let status: String?
    let unit: SpeedUnit
    let night: Bool
    var cue: RouteProgress.Cue?
    @Binding var follow: Bool
    var navigationMode: Binding<Bool>?
    var trip: VehicleTrip?

    private var vehicleMode: Bool { navigationMode?.wrappedValue == true }

    private var course: Double? { direction?.source == .compass ? nil : direction?.degrees }

    private var ice: Color { night ? Color(red: 0.43, green: 0.84, blue: 1) : Color(red: 0, green: 0.37, blue: 0.59) }
    private var panel: Color { night ? Color(red: 0.09, green: 0.12, blue: 0.15) : Color(red: 0.88, green: 0.91, blue: 0.92) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: demo ? "point.topleft.down.to.point.bottomright.curvepath" : "map")
                if let navigationMode {
                    Menu {
                        Button("Vehicle trip summary") { navigationMode.wrappedValue = true }
                        Button("iPhone planned route") { navigationMode.wrappedValue = false }
                    } label: {
                        HStack(spacing: 3) {
                            Text(LocalizedStringKey(vehicleMode ? "Vehicle trip summary" : "iPhone route"))
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .fontWeight(.semibold)
                    }
                    .accessibilityIdentifier("route-source")
                } else {
                    Text(LocalizedStringKey(demo ? "Route" : "iPhone route"))
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("route-source")
                }
                Spacer()
                DashboardSwitch(first: "2D overview", second: "3D follow", selection: $follow)
                    .frame(maxWidth: 184)
            }
            .font(.caption)
            .foregroundStyle(ice)
            .padding(.horizontal, 12).padding(.vertical, 7)
            ZStack {
                if demo, let route, let point, let direction {
                    DemoMapPanel(route: route, point: point, direction: direction, routeStatus: demoStatus,
                                 offline: offline, ice: ice, panel: panel, follow: follow, badge: badge)
                        .id(offline)
                } else if offline, route != nil {
                    RouteDiagram(route: route, point: point, direction: direction, ice: ice)
                        .overlay(alignment: .topLeading) {
                            Text("Offline · route sketch, no basemap").font(.caption2).padding(6)
                        }
                } else {
                    NavigationRoadMap(route: route, point: point, course: course, follow: follow, topInset: cue == nil ? 30 : 70)
                        .id(vehicleMode)
                        .overlay(alignment: .topLeading) {
                            if offline && !vehicleMode {
                                Text("iPhone offline · cached map only").font(.caption2)
                                    .padding(6).background(.regularMaterial, in: Capsule()).padding(4)
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(panel)
            .overlay(alignment: .topLeading) {
                if !demo && !vehicleMode { badge }
            }
            .overlay(alignment: .topTrailing) {
                if vehicleMode, let trip { VehicleTripBadge(trip: trip, unit: unit) }
            }
            .clipped()
            .contentShape(Rectangle())
            HStack(spacing: 6) {
                Image(systemName: route == nil ? "location.circle" : "flag.checkered")
                    .foregroundStyle(ice)
                VStack(alignment: .leading, spacing: 1) {
                    if let route {
                        Text(verbatim: route.title).fontWeight(.semibold)
                    } else {
                        Text(LocalizedStringKey(point == nil ? status ?? "Waiting for location" : "Current location"))
                    }
                    if !demo, let status, point == nil, route != nil {
                        Text(LocalizedStringKey(status)).font(.caption2)
                    }
                    if follow, !demo, !offline, point != nil, course == nil {
                        Text("2D · waiting for course").font(.caption2)
                    }
                    if vehicleMode, offline { Text("iPhone offline · cached map only").font(.caption2) }
                    if !demo, offline, route != nil { Text("Route by Apple Maps").font(.caption2) }
                }.lineLimit(2)
                Spacer(minLength: 3)
                if let route {
                    if let duration = route.plannedDuration {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(LocalizedStringKey(demo ? "Travel time" : "Planned time")).font(.caption2)
                            Text(verbatim: durationText(duration)).monospacedDigit().font(.caption.bold())
                        }
                    }
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("Route length").font(.caption2)
                        Text(verbatim: distanceText(route.distance)).monospacedDigit().font(.caption.bold())
                    }
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 12).padding(.vertical, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(ice.opacity(0.19), lineWidth: 1))
    }

    private func durationText(_ duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        if demo && duration < 3600 {
            formatter.allowedUnits = [.minute, .second]
        } else {
            formatter.allowedUnits = duration < 60 ? [.second] : (duration < 3600 ? [.minute] : [.hour, .minute])
        }
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: duration.rounded()) ?? "—"
    }

    private func distanceText(_ meters: Double) -> String {
        if unit == .imperial { return String(format: "%.1f mi", meters / 1609.344) }
        return meters < 1000 ? String(format: "%.0f m", meters) : String(format: "%.1f km", meters / 1000)
    }

    private var badge: ManeuverBadge? {
        cue.map { ManeuverBadge(cue: $0, distance: maneuverDistance($0.meters)) }
    }

    private func maneuverDistance(_ meters: Double) -> String {
        if unit == .imperial {
            let feet = meters * 3.28084
            return feet < 1000 ? String(format: "%.0f ft", feet) : distanceText(meters)
        }
        return distanceText(meters)
    }

}

struct VehicleTripBadge: View {
    let trip: VehicleTrip
    let unit: SpeedUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Car navigation · Bluetooth")
                .font(.caption2.bold()).foregroundStyle(.cyan)
            if let name = trip.destination {
                Text(verbatim: name).font(.headline.bold()).lineLimit(2)
            }
            if trip.miles != nil || trip.minutes != nil {
                HStack(spacing: 10) {
                    if let miles = trip.miles {
                        let distance = unit == .imperial ? miles : miles * 1.609344
                        let key = unit == .imperial ? String(localized: "%.1f mi left") : String(localized: "%.1f km left")
                        Text(verbatim: String.localizedStringWithFormat(key, distance))
                    }
                    if let minutes = trip.minutes {
                        let key = String(localized: "About %lld min")
                        Text(verbatim: String.localizedStringWithFormat(key, Int64(minutes.rounded(.up))))
                    }
                }
                .font(.caption.weight(.semibold)).monospacedDigit()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Color(red: 0.025, green: 0.065, blue: 0.11).opacity(0.96), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.cyan.opacity(0.5)))
        .padding(6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("vehicle-trip")
        .allowsHitTesting(false)
    }
}

struct ManeuverBadge: View {
    let cue: RouteProgress.Cue
    let distance: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: cue.symbol).font(.title3.bold()).foregroundStyle(.cyan)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: distance)
                    .font(.system(.headline, design: .rounded).bold()).monospacedDigit()
                Text(verbatim: cue.instruction).font(.caption.weight(.semibold)).lineLimit(2)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .foregroundStyle(.white)
        .background(Color(red: 0.025, green: 0.065, blue: 0.11).opacity(0.96), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.cyan.opacity(0.5)))
        .padding(6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("next-maneuver")
    }
}

struct RouteDiagram: View {
    let route: DashboardRoute?
    let point: RoadPoint?
    let direction: MapDirection?
    let ice: Color

    var body: some View {
        Canvas { context, size in
            let points = route?.diagram ?? []
            let current = point.map { MKMapPoint($0.coordinate) }
            var bounds = route?.polyline.boundingMapRect ?? .null
            if let current { bounds = bounds.union(MKMapRect(x: current.x, y: current.y, width: 1, height: 1)) }
            guard !bounds.isNull else { return }
            let scale = max(0, min((size.width - 38) / max(1, bounds.width), (size.height - 30) / max(1, bounds.height)))
            func project(_ point: MKMapPoint) -> CGPoint {
                CGPoint(x: size.width / 2 + (point.x - bounds.midX) * scale,
                        y: size.height / 2 + (point.y - bounds.midY) * scale)
            }
            if let first = points.first, let last = points.last {
                var trace = Path()
                trace.move(to: project(first))
                for p in points.dropFirst() { trace.addLine(to: project(p)) }
                context.stroke(trace, with: .color(ice.opacity(0.20)), style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
                context.stroke(trace, with: .color(ice), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                let end = project(last)
                let ring = Path(ellipseIn: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10))
                context.fill(ring, with: .color(.black))
                context.stroke(ring, with: .color(ice), lineWidth: 2)
            }
            if let current {
                let center = project(current)
                context.translateBy(x: center.x, y: center.y)
                if let direction {
                    context.rotate(by: .degrees(direction.degrees))
                    var arrow = Path()
                    arrow.move(to: CGPoint(x: 0, y: -10))
                    arrow.addLine(to: CGPoint(x: 7.5, y: 8))
                    arrow.addLine(to: CGPoint(x: 0, y: 5))
                    arrow.addLine(to: CGPoint(x: -7.5, y: 8))
                    arrow.closeSubpath()
                    context.stroke(arrow, with: .color(.black), lineWidth: 3)
                    context.fill(arrow, with: .color(.white))
                } else {
                    let dot = Path(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10))
                    context.fill(dot, with: .color(ice))
                    context.stroke(dot, with: .color(.white), lineWidth: 2)
                }
            }
        }
        .accessibilityLabel("Route diagram")
    }
}
