import SwiftUI

enum OrbitInk {
    static let background = Color(red: 0.049, green: 0.095, blue: 0.082)
    static let card = Color(red: 0.088, green: 0.153, blue: 0.126)
    static let edge = Color(red: 0.204, green: 0.284, blue: 0.245)
    static let track = Color(red: 0.146, green: 0.229, blue: 0.189)
    static let paper = Color(red: 0.927, green: 0.95, blue: 0.917)
    static let sub = Color(red: 0.68, green: 0.764, blue: 0.705)
    static let mint = Color(red: 0.611, green: 0.886, blue: 0.730)
    static let amber = Color(red: 0.966, green: 0.746, blue: 0.49)
}

extension View {
    func orbitCard() -> some View {
        background(LinearGradient(colors: [OrbitInk.card, OrbitInk.card.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(OrbitInk.edge, lineWidth: 0.8) }
    }
}

struct QuietOrbit: View {
    @StateObject private var model = DashboardModel()
    @Environment(\.scenePhase) private var phase
    @AppStorage("displayUnit") private var unit = Locale.current.measurementSystem == .us ? SpeedUnit.imperial : .metric
    @AppStorage("orbit.demoNavigation") private var demoNavigation = false
    @AppStorage("orbit.driverSide") private var driverSide = DriverSide.unknown
    private enum Overlay: String, Identifiable { case settings, connection; var id: String { rawValue } }
    @State private var overlay: Overlay?

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let demo = model.feed.source == .demo
                let reading = model.feed.source == .monitor ? model.monitor.presentation(at: timeline.date) : nil
                let pair = demo ? (demoNavigation ? OrbitFixture.navigating : OrbitFixture.parked) :
                    (reading?.signals ?? model.signals(at: timeline.date), reading?.speed ?? model.reading(at: timeline.date))
                let signals = pair.0
                let badge = RoadDialSourceBadge(source: model.feed.source, verified: model.monitor.verified,
                                               speed: reading?.holding == true ? model.reading(at: timeline.date) : pair.1, busy: model.monitor.busy, retrying: model.monitor.retryPending,
                                               reconnectingSaved: model.monitor.hasSavedVehicle)
                let setupAllowed = model.mayOpenSetup(at: timeline.date)
                let navigating = signals.trip != nil
                let music = signals.orbit.music
                let hasMusic = music.track.title != nil || music.track.artist != nil
                let vehicle = OrbitVehicle(signals: signals, side: demo ? .left : driverSide, unit: unit)
                let cluster = OrbitDial(reading: pair.1, gear: signals.gear, unit: unit)
                    .opacity(reading?.heldMotion == true ? 0.58 : 1)
                let header = heading(badge: badge, setupAllowed: setupAllowed, hideSource: reading?.holding == true && badge != .connected)
                let right = Group {
                    if let trip = signals.trip {
                        OrbitTripCard(trip: trip, values: signals.orbit, demo: demo, unit: unit,
                                      now: demo ? OrbitFixture.now : (reading?.heldTripTime ?? timeline.date)).id(trip.destination)
                    } else if badge == .gps {
                        OrbitFeedCard(title: "Phone speed only", detail: "Gear, vehicle status and trip data are not available from phone GPS.",
                                      symbol: "location", tint: .cyan)
                    } else if reading?.holding != true && (badge == .reconnecting || badge == .searching) {
                        OrbitFeedCard(title: badge == .reconnecting ? "Reconnecting to vehicle" : "Looking for your vehicle",
                                      detail: "Live readings return after connection.", symbol: "antenna.radiowaves.left.and.right", tint: OrbitInk.amber)
                    } else if reading?.holding != true && badge == .disconnected {
                        OrbitFeedCard(title: "Vehicle not connected", detail: "Open the connection guide while parked.",
                                      symbol: "antenna.radiowaves.left.and.right.slash", tint: OrbitInk.sub)
                    } else { OrbitMusicCard(music: signals.orbit.music) }
                }
                let width = geometry.size.width, height = geometry.size.height
                Group {
                if model.feed.source == .monitor && !model.monitor.hasSavedVehicle && !model.monitor.verified {
                    VStack(spacing: 0) {
                        heading(badge: .disconnected, setupAllowed: setupAllowed, welcome: true)
                            .padding(.horizontal, 24)
                        RoadWelcome {
                            if setupAllowed { overlay = .connection }
                        } demo: {
                            if setupAllowed { model.choose(.demo) }
                        }.disabled(!setupAllowed)
                    }.frame(maxWidth: 850).padding(.top, 6)
                } else if width > height {
                    let scale = min(width / 874, height / 402)
                    ZStack {
                        header.frame(width: 750, height: 40).position(x: 437, y: 23)
                        Rectangle().fill(OrbitInk.edge).frame(width: 750, height: 0.6).position(x: 437, y: 43)
                        vehicle.frame(width: 242, height: 263).position(x: 183, y: navigating ? 186.5 : 198.5)
                        cluster.frame(width: 238, height: 268).position(x: 437, y: 184)
                        right.frame(width: 242, height: 263).position(x: 691, y: navigating ? 186.5 : 198.5)
                        if navigating && hasMusic {
                            OrbitMusicStrip(music: signals.orbit.music).frame(width: 750, height: 44).position(x: 437, y: 350)
                        }
                    }
                    .frame(width: 874, height: 402).scaleEffect(scale)
                    .position(x: width/2, y: height/2)
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            header.frame(height: 40)
                            cluster.frame(width: 238, height: 268)
                            HStack(spacing: 10) {
                                vehicle.frame(width: 242, height: 263)
                                right.frame(width: 242, height: 263)
                            }
                            .scaleEffect(min(1, (width-24)/494))
                            .frame(width: width-24, height: 263 * min(1, (width-24)/494))
                            if navigating && hasMusic { OrbitMusicStrip(music: signals.orbit.music).frame(height: 48) }
                        }.padding(.horizontal, 12).padding(.top, geometry.safeAreaInsets.top + 6)
                    }
                }
                }.onChange(of: pair.1, initial: true) { _, _ in model.observeMovement(at: timeline.date) }
                .onChange(of: signals.gear) { _, _ in model.observeMovement(at: timeline.date) }
                .onChange(of: setupAllowed, initial: true) { _, _ in
                    model.observeMovement(at: timeline.date)
                    if !model.mayOpenSetup(at: timeline.date), overlay != nil {
                        if overlay == .connection && !model.monitor.hasSavedVehicle { model.monitor.cancelSetup() }
                        overlay = nil
                    }
                }
            }
        }
        .ignoresSafeArea(.container, edges: .horizontal)
        .ignoresSafeArea(.container, edges: .bottom)
        .background(OrbitInk.background.ignoresSafeArea()).foregroundStyle(OrbitInk.paper)
        .preferredColorScheme(.dark).statusBarHidden().persistentSystemOverlays(.hidden)
        .onAppear { foreground(phase) }
        .onChange(of: phase) { _, value in foreground(value) }
        .sheet(isPresented: Binding(get: { overlay != nil }, set: { if !$0 { overlay = nil } })) {
            if overlay == .connection {
                RoadConnectionGuide(probe: model.monitor) { overlay = nil }
            } else {
                DashboardSettings(model: model, unit: $unit, demoNavigation: $demoNavigation, driverSide: $driverSide) {
                    if model.mayOpenSetup(at: Date()) { overlay = .connection }
                }
            }
        }
    }

    private func foreground(_ phase: ScenePhase) {
        // iOS permission alerts briefly make the scene inactive. Don't tear down their CoreBluetooth request.
        model.setForeground(phase != .background)
        UIApplication.shared.isIdleTimerDisabled = phase == .active
    }

    private func heading(badge: RoadDialSourceBadge, setupAllowed: Bool, welcome: Bool = false, hideSource: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: "RoadDial").font(.system(size: 20, weight: .bold)).tracking(-0.9)
            Spacer(minLength: 2)
            if badge == .demo && !welcome {
                Button("Exit demo") { model.exitDemo() }
                    .buttonStyle(.plain).padding(.horizontal, 8).frame(minHeight: 44)
                    .accessibilityIdentifier("exit-demo").disabled(!setupAllowed)
            }
            if !welcome && !hideSource {
                HStack(spacing: 5) {
                    Circle().fill(badge.color).frame(width: 5, height: 5).accessibilityHidden(true)
                    Text(badge.title).accessibilityIdentifier("source")
                }.padding(.horizontal, 8).padding(.vertical, 5)
                    .foregroundStyle(badge.color).background(badge.color.opacity(0.12), in: Capsule())
                    .lineLimit(1).minimumScaleFactor(0.72)
            }
            Button { overlay = .settings } label: {
                Image(systemName: "gearshape").font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Settings").accessibilityIdentifier("settings")
                .disabled(!setupAllowed).opacity(setupAllowed ? 1 : 0.5)
        }.font(.system(size: 12, weight: .semibold))
    }
}

private extension RoadDialSourceBadge {
    var title: LocalizedStringKey {
        switch self {
        case .demo: "Demo mode"
        case .gps: "Phone GPS"
        case .connected: "Vehicle connected"
        case .waitingForVehicleData: "Waiting for vehicle data"
        case .searching: "Connecting to vehicle"
        case .reconnecting: "Reconnecting to vehicle"
        case .disconnected: "Vehicle not connected"
        }
    }
    var color: Color {
        switch self {
        case .connected: OrbitInk.mint
        case .gps: .cyan
        case .demo, .reconnecting, .waitingForVehicleData, .searching: OrbitInk.amber
        case .disconnected: OrbitInk.sub
        }
    }
}

private struct OrbitFeedCard: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String
    let tint: Color
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(tint).accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(OrbitInk.paper)
            Text(detail).font(.footnote).foregroundStyle(OrbitInk.sub)
        }.multilineTextAlignment(.center).padding(13)
            .frame(maxWidth: .infinity, maxHeight: .infinity).orbitCard()
    }
}

struct OrbitDial: View {
    let reading: SpeedReading
    let gear: Gear?
    let unit: SpeedUnit
    var body: some View {
        let speed: Double? = { if case let .live(v) = reading { return v }; return nil }()
        ZStack {
            Canvas { ctx, _ in
                let center = CGPoint(x: 119, y: 151)
                func arc(_ r: CGFloat, _ start: Double, _ end: Double) -> Path {
                    var p = Path()
                    p.addArc(center: center, radius: r, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
                    return p
                }
                let stroke = StrokeStyle(lineWidth: 14, lineCap: .round)
                ctx.stroke(arc(107,174,366), with: .color(OrbitInk.track), style: stroke)
                if let speed {
                    let fraction = max(0, min(1, speed*3.6/160))
                    ctx.stroke(arc(107,174,174 + max(0.01,192*fraction)), with: .color(OrbitInk.mint), style: stroke)
                }
                for i in 0...16 {
                    let theta = (174 + Double(i)*12) * .pi / 180
                    let radius: Double = i.isMultiple(of: 4) ? 91 : 93
                    var p = Path()
                    p.move(to: CGPoint(x: 119 + cos(theta)*96, y: 151 + sin(theta)*96))
                    p.addLine(to: CGPoint(x: 119 + cos(theta)*radius, y: 151 + sin(theta)*radius))
                    ctx.stroke(p, with: .color(OrbitInk.edge), lineWidth: 0.9)
                }
            }
            Text(verbatim: speed.map(unit.number) ?? "—")
                .font(.system(size: 108, weight: .semibold)).monospacedDigit().tracking(-5)
                .lineLimit(1).minimumScaleFactor(0.72).frame(width: 200)
                .position(x: 119, y: 137).accessibilityIdentifier("speed-reading")
            Text(verbatim: unit.rawValue).font(.system(size: 16, weight: .bold))
                .foregroundStyle(OrbitInk.mint).position(x: 119, y: 197)
            HStack(spacing: 5) {
                ForEach(Gear.allCases, id: \.self) { item in
                    Text(verbatim: item.rawValue).font(.system(size: 15, weight: gear == item ? .bold : .medium, design: .monospaced))
                        .frame(width: 25, height: 23).foregroundStyle(gear == item ? OrbitInk.mint : OrbitInk.sub)
                        .background(gear == item ? OrbitInk.mint.opacity(0.21) : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityIdentifier("gear-" + item.rawValue).accessibilityAddTraits(gear == item ? .isSelected : [])
                }
            }.position(x: 119, y: 233.5)
        }
    }
}

private func timeLabel(_ seconds: Int) -> String {
    String(format: "%lld:%02lld", Int64(seconds / 60), Int64(seconds % 60))
}

private struct MusicProgress: View {
    let time: TrackTime
    var body: some View {
        GeometryReader { g in
            if let f = time.fraction {
                Capsule().fill(OrbitInk.edge).overlay(alignment: .leading) {
                    Capsule().fill(OrbitInk.mint).frame(width: g.size.width * f)
                }
            }
        }.frame(height: 3)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Playback progress"))
            .accessibilityValue(Text((time.fraction ?? 0).formatted(.percent.precision(.fractionLength(0)))))
            .accessibilityIdentifier("music-progress")
    }
}

struct OrbitMusicCard: View {
    let music: OrbitMusic
    var body: some View {
        ZStack {
            VStack(spacing: 6) {
                Text(verbatim: music.track.title ?? String(localized: "Track unavailable")).font(.system(size: 37, weight: .bold)).minimumScaleFactor(0.65)
                Text(verbatim: music.track.artist ?? String(localized: "Artist unavailable")).font(.system(size: 16, weight: .semibold)).foregroundStyle(OrbitInk.sub)
            }.padding(.horizontal, 15).frame(maxWidth: .infinity).offset(y: -28)
            if music.time.fraction != nil { VStack(spacing: 10) {
                MusicProgress(time: music.time)
                if let elapsed = music.time.elapsed, let duration = music.time.duration {
                    HStack { Text(verbatim: timeLabel(elapsed)); Spacer(); Text(verbatim: timeLabel(duration)) }
                        .font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(OrbitInk.sub)
                }
            }.padding(.horizontal, 22).offset(y: 77) }
        }.lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity).orbitCard()
    }
}

struct OrbitMusicStrip: View {
    let music: OrbitMusic
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: music.track.title ?? String(localized: "Track unavailable")).font(.system(size: 16, weight: .bold))
                    Text(verbatim: music.track.artist ?? String(localized: "Artist unavailable")).font(.system(size: 11, weight: .semibold)).foregroundStyle(OrbitInk.sub)
                }.frame(width: g.size.width * 0.34, alignment: .leading)
                if music.time.fraction != nil {
                    MusicProgress(time: music.time)
                    if let elapsed = music.time.elapsed, let duration = music.time.duration {
                        Text(verbatim: timeLabel(elapsed) + " / " + timeLabel(duration))
                            .font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(OrbitInk.sub)
                            .padding(.leading, 15)
                    }
                }
            }.lineLimit(1).padding(.horizontal, 17).frame(height: g.size.height)
        }.orbitCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("music-strip")
    }
}
