import MapKit
import SwiftUI

struct OrbitViewport: Equatable {
    let vehicle: VehiclePin?
    let destination: RoadPoint?
    let rect: MKMapRect
    let size: CGSize
    let usesWidePins: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.vehicle == rhs.vehicle && lhs.destination == rhs.destination && lhs.size == rhs.size
    }

    init?(vehicle: VehiclePin?, destination: RoadPoint?, size: CGSize) {
        guard let point = vehicle?.point ?? destination, size.width > 1, size.height > 1 else { return nil }
        let a = MKMapPoint(point.coordinate)
        let b = MKMapPoint((destination ?? point).coordinate)
        let world = MKMapRect.world.size.width
        var dx = b.x-a.x
        if abs(dx) > world/2 { dx += dx > 0 ? -world : world }
        let dy = b.y-a.y
        let narrowScale = max(world / pow(2,21), abs(dx)/(size.width*44/242), abs(dy)/(size.height*94/263))
        // A transcontinental pair cannot fit in the trailing lane at world zoom.
        // Use the full width for that pair above the text.
        self.usesWidePins = narrowScale * size.width > world
        let scale = usesWidePins ? min(world / size.width, max(abs(dx)/(size.width*0.84), abs(dy)/(size.height*0.66))) : narrowScale
        let width = scale*size.width, height = scale*size.height
        self.vehicle = vehicle
        self.destination = destination
        self.size = size
        self.rect = MKMapRect(x: a.x+dx/2-width*(usesWidePins ? 0.5 : 0.82), y: a.y+dy/2-height*(usesWidePins ? max(0.10, abs(dy)/(2*height)+0.06) : 0.36), width: width, height: height)
    }
    func offset(_ point: RoadPoint) -> CGPoint {
        let p = MKMapPoint(point.coordinate), world = MKMapRect.world.size.width
        var dx = p.x-rect.midX
        if abs(dx)>world/2 { dx += dx > 0 ? -world : world }
        return CGPoint(x: (0.5+dx/rect.width)*size.width, y: (p.y-rect.minY)/rect.height*size.height)
    }
    var combined: Bool {
        guard let p = vehicle?.point, let q = destination else { return false }
        let a = offset(p), b = offset(q)
        return hypot(a.x-b.x,a.y-b.y) < 22
    }
}

private struct MapPlot: Equatable {
    var vehicle: CGPoint?
    var target: CGPoint?
}

private struct MapFrame: Equatable {
    let viewport: OrbitViewport
    let plot: MapPlot
}

/// Keep the rendered map in front while a separate MapKit view loads behind it.
/// A pending view is never retargeted: its delegate callbacks can only commit
/// the viewport it was created for. Rapid GPS changes coalesce into one request.
private struct OrbitNativeMap: UIViewRepresentable {
    let viewport: OrbitViewport?
    let report: (MapFrame?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ container: UIView, context: Context) {
        context.coordinator.update(viewport, in: container, report: report)
    }
    static func dismantleUIView(_ container: UIView, coordinator: Coordinator) { coordinator.dispose() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        private weak var container: UIView?
        private var desired: OrbitViewport?
        private var frames = OrbitMapFrames<OrbitViewport, MapFrame>()
        private var frontView: MKMapView?
        private var pendingView: MKMapView?
        private var timeout: DispatchWorkItem?
        private var work: DispatchWorkItem?
        private var report: ((MapFrame?) -> Void)?

        func update(_ new: OrbitViewport?, in container: UIView, report: @escaping (MapFrame?) -> Void) {
            self.container = container
            self.report = report
            desired = new
            // With no valid coordinates, keep the last completed frame while
            // the trip still exists. Trip cancellation destroys this coordinator.
            requestNext(after: 0)
        }

        private func requestNext(after delay: TimeInterval) {
            guard work == nil, frames.pending == nil, let desired,
                  frames.front?.viewport.needsRefresh(for: desired) ?? true else { return }
            let scheduled = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.work = nil
                self.start()
            }
            work = scheduled
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: scheduled)
        }

        private func start() {
            guard let container, let desired, frames.pending == nil,
                  frames.front?.viewport.needsRefresh(for: desired) ?? true else { return }
            let map = MKMapView(frame: CGRect(origin: .zero, size: desired.size))
            let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            config.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = config
            map.overrideUserInterfaceStyle = .dark
            map.showsCompass = false; map.showsScale = false; map.showsBuildings = false
            map.isRotateEnabled = false; map.isPitchEnabled = false; map.isScrollEnabled = false; map.isZoomEnabled = false
            map.accessibilityElementsHidden = true
            let id = frames.begin(desired)
            pendingView = map
            // Do not stretch the current frame while its matching markers remain
            // in old view coordinates. The pending frame uses the new size.
            container.insertSubview(map, at: 0)
            map.delegate = self
            map.setVisibleMapRect(desired.rect, animated: false)
            let deadline = DispatchWorkItem { [weak self, weak map] in
                if let self, let map, self.frames.pending?.id == id { self.finish(map, frame: nil) }
            }
            timeout = deadline
            DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: deadline)
        }

        func mapViewDidFinishRenderingMap(_ map: MKMapView, fullyRendered: Bool) {
            guard fullyRendered, map === pendingView, let request = frames.pending?.request,
                  map.bounds.width > 1, map.bounds.height > 1 else { return }
            let plot = MapPlot(vehicle: request.vehicle.map { map.convert($0.point.coordinate, toPointTo: map) },
                               target: request.destination.map { map.convert($0.coordinate, toPointTo: map) })
            finish(map, frame: MapFrame(viewport: request, plot: plot))
        }

        func mapViewDidFailLoadingMap(_ map: MKMapView, withError error: Error) {
            finish(map, frame: nil)
        }

        private func finish(_ map: MKMapView, frame: MapFrame?) {
            guard map === pendingView, let pending = frames.pending,
                  frames.complete(pending.id, frame: frame) else { return }
            timeout?.cancel(); timeout = nil
            pendingView = nil
            map.delegate = nil
            if let frame {
                frontView?.removeFromSuperview()
                frontView = map
                report?(frame)
            } else {
                map.removeFromSuperview()
            }
            requestNext(after: frame == nil ? 2 : 0.7)
        }

        func dispose() {
            timeout?.cancel(); work?.cancel()
            pendingView?.delegate = nil
            pendingView?.removeFromSuperview(); frontView?.removeFromSuperview()
            pendingView = nil; frontView = nil; report = nil; desired = nil; container = nil
            frames.reset()
        }
    }
}

private extension OrbitViewport {
    func needsRefresh(for other: Self) -> Bool {
        if size != other.size || destination != other.destination { return true }
        guard let a = vehicle, let b = other.vehicle else { return vehicle != other.vehicle }
        if MKMapPoint(a.point.coordinate).distance(to: MKMapPoint(b.point.coordinate)) >= 12 { return true }
        switch (a.heading, b.heading) {
        case let (x?, y?):
            let delta = abs(x - y).truncatingRemainder(dividingBy: 360)
            return min(delta, 360-delta) >= 12
        default: return a.heading != b.heading
        }
    }
}

struct OrbitTripCard: View {
    let trip: VehicleTrip
    let values: OrbitValues
    let demo: Bool
    let unit: SpeedUnit
    let now: Date
    @State private var frame: MapFrame?
    private var forceDemoFallback: Bool {
        #if targetEnvironment(simulator)
        demo && ProcessInfo.processInfo.arguments.contains("-OrbitOfflineDemo")
        #else
        false
        #endif
    }

    var body: some View {
        GeometryReader { g in
            let viewport = OrbitViewport(vehicle: values.pin, destination: values.destinationPin, size: g.size)
            let backdrop = OrbitBackdrop.select(ready: frame != nil && !forceDemoFallback,
                                               demo: demo, hasPin: viewport != nil || frame != nil)
            ZStack {
                if !forceDemoFallback {
                    OrbitNativeMap(viewport: viewport) { frame = $0 }
                        .saturation(0.32).colorMultiply(Color(red: 0.81, green: 1, blue: 0.80)).accessibilityHidden(true)
                }
                if backdrop == .demoDrawing {
                    Image("ChengduDemo").resizable().accessibilityHidden(true)
                } else if backdrop == .unavailable { OrbitInk.card }
                if backdrop != .unavailable {
                    LinearGradient(stops: [
                        .init(color: OrbitInk.card.opacity(0.99), location: 0),
                        .init(color: OrbitInk.card.opacity(0.92), location: 0.54),
                        .init(color: OrbitInk.card.opacity(0.56), location: 0.77),
                        .init(color: OrbitInk.card.opacity(0.32), location: 1)
                    ], startPoint: .leading, endPoint: .trailing)
                    .mask(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.90), .init(color: backdrop == .mapKit ? .clear : .white, location: 1)], startPoint: .top, endPoint: .bottom)).allowsHitTesting(false)
                    if backdrop == .mapKit, let frame {
                        markers(frame.viewport, plot: frame.plot,
                                showDestination: frame.viewport.destination == values.destinationPin)
                    } else if let viewport { markers(viewport, plot: nil, showDestination: true) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        if demo {
                            Text("Simulated vehicle position and heading").font(.system(size: 9, weight: .semibold)).foregroundStyle(OrbitInk.sub)
                        } else if backdrop == .unavailable {
                            Text(viewport == nil ? "Vehicle position unconfirmed" : "Map unavailable").font(.system(size: 9)).foregroundStyle(OrbitInk.sub)
                        }
                        Spacer()
                    }.frame(height: 19)
                    Spacer().frame(height: 17)
                    Text(verbatim: trip.destination ?? String(localized: "Destination unavailable")).font(.system(size: 32, weight: .bold)).lineLimit(1)
                        .minimumScaleFactor(0.65).frame(maxWidth: g.size.width * 0.71, alignment: .leading)
                    Spacer().frame(height: 10)
                    HStack(alignment: .lastTextBaseline, spacing: 5) {
                        metric(trip.miles.map { String(format: "%.1f", unit == .metric ? $0*1.609344 : $0) }, unit == .metric ? "km" : "mi")
                        Text("·").foregroundStyle(OrbitInk.sub)
                        metric(trip.minutes.map { String(Int($0.rounded())) }, String(localized: "min"))
                    }.lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: g.size.width*0.74, alignment: .leading)
                    Spacer().frame(height: 24)
                    Rectangle().fill(OrbitInk.edge).frame(height: 0.7)
                    Spacer().frame(height: 12)
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(verbatim: arrival).font(.system(size: 22, weight: .semibold)).monospacedDigit()
                        Text("Arrival").font(.system(size: 13, weight: .semibold)).foregroundStyle(OrbitInk.sub)
                    }
                    Spacer()
                    if let percent = trip.arrivalPercent {
                        HStack {
                            Text("Arrival battery").font(.system(size: 12, weight: .semibold))
                            Spacer()
                            Text(verbatim: "\(Int(percent.rounded()))%").font(.system(size: 16, weight: .semibold))
                        }.foregroundStyle(OrbitInk.sub)
                    }
                    Spacer().frame(height: 24)
                }.padding(.horizontal, 16).padding(.top, 11).allowsHitTesting(false)
                if backdrop == .demoDrawing {
                    Text("Offline demo map · OpenFreeMap · © OpenMapTiles · © OpenStreetMap")
                        .font(.system(size: 7, weight: .medium)).foregroundStyle(OrbitInk.sub)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.horizontal, 7).padding(.bottom, 5).accessibilityIdentifier("offline-map")
                }
            }
        }.orbitCard()
    }

    private func metric(_ value: String?, _ unit: String) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 2) {
            Text(verbatim: value ?? "—").font(.system(size: 28, weight: .bold)).tracking(-1.2)
            if value != nil { Text(verbatim: unit).font(.system(size: 13, weight: .semibold)).foregroundStyle(OrbitInk.sub) }
        }
    }

    private var arrival: String {
        guard let minutes = trip.minutes else { return "—" }
        let date = now.addingTimeInterval(minutes*60)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if demo { formatter.timeZone = TimeZone(secondsFromGMT: 0) }
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    @ViewBuilder private func markers(_ view: OrbitViewport, plot: MapPlot?, showDestination: Bool) -> some View {
        if showDestination, let dest = view.destination, !view.combined {
            Canvas { ctx, _ in
                var shape = Path()
                shape.move(to: .init(x: 8, y: 20))
                shape.addQuadCurve(to: .init(x: 1, y: 8), control: .init(x: 1, y: 12))
                shape.addArc(center: .init(x: 8, y: 8), radius: 7, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                shape.addQuadCurve(to: .init(x: 8, y: 20), control: .init(x: 15, y: 12))
                ctx.fill(shape, with: .color(OrbitInk.track))
                ctx.stroke(shape, with: .color(OrbitInk.paper), lineWidth: 1.4)
                ctx.fill(Path(ellipseIn: CGRect(x: 5.5, y: 5.5, width: 5, height: 5)), with: .color(OrbitInk.sub))
            }.frame(width: 16, height: 21)
                .position(plot?.target ?? view.offset(dest)).accessibilityLabel("Navigation destination")
        }
        if let v = view.vehicle {
            ZStack {
                Circle().fill(OrbitInk.track).overlay { Circle().stroke(OrbitInk.mint.opacity(0.5), lineWidth: 0.75) }
                if let h = v.heading {
                    Image(systemName: "location.north.fill").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(OrbitInk.mint).rotationEffect(.degrees(h))
                } else { Circle().fill(OrbitInk.mint).frame(width: 7, height: 7) }
                if showDestination && view.combined {
                    Image(systemName: "mappin.circle.fill").font(.system(size: 12)).foregroundStyle(OrbitInk.paper)
                        .offset(x: 10, y: -9)
                }
            }.frame(width: 23, height: 23).position(plot?.vehicle ?? view.offset(v.point))
                .accessibilityLabel(showDestination && view.combined ? "Vehicle is at the destination" : "Vehicle position")
        }
    }
}
