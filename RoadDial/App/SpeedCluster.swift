import SwiftUI

struct SpeedCluster: View {
    let reading: SpeedReading
    let source: InputSource
    let message: String?
    let unit: SpeedUnit
    let night: Bool
    var signals = DashboardSignals()
    var exitFullScreen: (() -> Void)? = nil

    private var demo: Bool { source == .demo }
    private var cyan: Color { night ? Color(red: 0.16, green: 0.87, blue: 1) : Color(red: 0, green: 0.40, blue: 0.54) }
    private var surface: Color { night ? Color(red: 0.056, green: 0.069, blue: 0.078) : Color(white: 0.94) }
    private var speed: Double? {
        if case .live(let speed) = reading { return speed }
        return nil
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Image(systemName: demo ? "play.fill" : "location.fill").accessibilityHidden(true)
                        Text(LocalizedStringKey(source.title))
                            .accessibilityIdentifier("source")
                    }
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(cyan)
                    if !demo, let notice = message ?? reading.notice {
                        Text(LocalizedStringKey(notice)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 2)
                if source == .gps {
                    Text("Vehicle signals unavailable")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                if let exitFullScreen {
                    Button(action: exitFullScreen) {
                        Label("Exit full screen", systemImage: "arrow.down.right.and.arrow.up.left")
                            .font(.caption.weight(.semibold)).lineLimit(1)
                            .padding(.horizontal, 9)
                            .frame(minHeight: 32)
                            .background(cyan.opacity(0.12), in: Capsule())
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(cyan)
                    .accessibilityIdentifier("exit-fullscreen")
                }
            }
            .frame(minHeight: 34)
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let r = max(1, min(w * 0.46, h * 0.54))
                let center = CGPoint(x: w * 0.5, y: (h + r * 0.22) * 0.5)
                let maxScale = unit == .metric ? 160.0 : 100.0
                let scaleInMeters = maxScale * (unit == .metric ? 1 / 3.6 : 0.44704)
                let fraction = min(1, max(0, (speed ?? 0) / scaleInMeters))
                ZStack {
                    Canvas { context, _ in
                        let disk = CGRect(x: center.x-r, y: center.y-r, width: r*2, height: r*2)
                        context.fill(Path(ellipseIn: disk), with: .radialGradient(
                            Gradient(colors: [cyan.opacity(night ? 0.075 : 0.04), surface]),
                            center: center, startRadius: 0, endRadius: r))
                        func track(_ end: Double, radius: CGFloat) -> Path {
                            var p = Path()
                            p.addArc(center: center, radius: radius, startAngle: .degrees(136), endAngle: .degrees(end), clockwise: false)
                            return p
                        }
                        let arc = StrokeStyle(lineWidth: max(4, r*0.058), lineCap: .round)
                        context.stroke(track(404, radius: r), with: .color(cyan.opacity(0.33)), style: arc)
                        if fraction > 0 {
                            let active = track(136 + 268 * fraction, radius: r)
                            context.stroke(active, with: .color(cyan.opacity(0.12)), style: StrokeStyle(lineWidth: r*0.12, lineCap: .round))
                            context.stroke(active, with: .color(cyan), style: arc)
                        }
                        for i in 0...40 {
                            let a = (136 + Double(i) * 268 / 40) * .pi / 180
                            func point(_ radius: CGFloat) -> CGPoint {
                                CGPoint(x: center.x + cos(a)*radius, y: center.y + sin(a)*radius)
                            }
                            let major = i.isMultiple(of: 5)
                            var tick = Path()
                            tick.move(to: point(r * 0.916))
                            tick.addLine(to: point(r * (major ? 0.827 : 0.877)))
                            context.stroke(tick, with: .color(cyan.opacity(major ? 0.85 : 0.38)), lineWidth: major ? 1.8 : 1)
                        }
                    }
                    .accessibilityHidden(true)
                    VStack(spacing: -2) {
                        Text(verbatim: speed.map(unit.number(for:)) ?? "—")
                            .font(.system(size: r * 0.93, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.48)
                            .padding(.horizontal, r * 0.025)
                        Text(verbatim: unit.rawValue)
                            .font(.system(size: max(13, r * 0.17), weight: .medium, design: .rounded))
                            .foregroundStyle(cyan)
                    }
                    .frame(width: r * 1.65)
                    .accessibilityElement(children: .combine).accessibilityIdentifier("speed-reading")
                    .position(x: center.x, y: center.y)
                }
            }
            HStack(spacing: 8) {
                ForEach(Gear.allCases, id: \.self) { gear in
                    let selected = gear == signals.gear
                    Text(verbatim: gear.rawValue)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .frame(width: 26, height: 24)
                        .foregroundStyle(selected ? cyan : Color.gray)
                        .background(selected ? cyan.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("gear-" + gear.rawValue)
                }
            }
            HStack(spacing: 16) {
                metric("Battery", value: signals.battery.map { "\($0)%" } ?? "—", id: "battery")
                metric("Motor power", value: signals.power.map { String(format: "%+d kW", $0) } ?? "—", id: "power")
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.1)))
    }

    private func metric(_ title: LocalizedStringKey, value: String, id: String) -> some View {
        HStack(spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(verbatim: value).font(.caption.bold()).monospacedDigit().accessibilityIdentifier(id)
        }
    }
}
