import SwiftUI

struct OrbitVehicle: View {
    let signals: DashboardSignals
    let side: DriverSide
    let unit: SpeedUnit
    private var bodyState: OrbitBody { signals.orbit.body }

    private var localizedBodyNotice: String {
        if Locale.preferredLanguages.first?.hasPrefix("zh") == true { return bodyState.notice(side) }
        let opened = bodyState.opened
        let panels = opened.isEmpty ? bodyState.unknown : opened
        let labels: [String] = panels.map {
            switch $0 {
            case .front: "Frunk"
            case .rear: "Trunk"
            case .df: side == .unknown ? "Driver front door" : side == .left ? "Left front door" : "Right front door"
            case .dr: side == .unknown ? "Driver rear door" : side == .left ? "Left rear door" : "Right rear door"
            case .pf: side == .unknown ? "Passenger front door" : side == .left ? "Right front door" : "Left front door"
            case .pr: side == .unknown ? "Passenger rear door" : side == .left ? "Right rear door" : "Left rear door"
            }
        }
        if labels.isEmpty { return "Doors and trunks closed" }
        if labels.count > 2 { return opened.isEmpty ? "\(labels.count) panels unconfirmed" : "\(labels.count) panels open" }
        return labels.joined(separator: ", ") + (opened.isEmpty ? " unconfirmed" : " open")
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                statistic(nil, icon: "battery.75percent", value: signals.battery.map(String.init), suffix: "%", width: 60)
                statistic(String(localized: "Power"), value: signals.power.map { $0 > 0 ? "+\($0)" : "\($0)" }, suffix: "kW", width: 72)
                let value = signals.orbit.odometerKm.map { Int((unit == .metric ? $0 : $0 / 1.609344).rounded()) }
                statistic(String(localized: "Odometer"), value: value.map { $0.formatted(.number.locale(Locale(identifier: "en_US"))) },
                          suffix: unit == .metric ? "km" : "mi", width: 85)
            }.offset(x: 14, y: 11)
            Rectangle().fill(OrbitInk.edge).frame(width: 214, height: 0.7).offset(x: 14, y: 56)
            BodyDrawing(state: bodyState, side: side).frame(width: 148, height: 161).offset(x: 7, y: 62)
                .accessibilityLabel(localizedBodyNotice)
            Rectangle().fill(OrbitInk.edge).frame(width: 0.6, height: 114).offset(x: 156, y: 85)
            iconState(bodyState.locked == false ? "lock.open" : "lock", unknown: bodyState.locked == nil ? String(localized: "Lock unconfirmed") : nil,
                      label: bodyState.locked == true ? String(localized: "Locked") : String(localized: "Unlocked"), hot: false)
                .frame(width: 70, height: 54).offset(x: 158, y: 88)
            iconState("steeringwheel", unknown: bodyState.heater == nil ? String(localized: "Heater unconfirmed") : nil,
                      label: bodyState.heater == true ? String(localized: "Heater on") : String(localized: "Heater off"), hot: bodyState.heater == true)
                .frame(width: 70, height: 57).offset(x: 158, y: 144)

            if bodyState.opened.isEmpty {
                Rectangle().fill(OrbitInk.edge).frame(width: 214, height: 0.6).offset(x: 14, y: 224)
            }
            HStack(spacing: 6) {
                if bodyState.opened.isEmpty {
                    Image(systemName: bodyState.unknown.isEmpty ? "checkmark.circle" : "minus.circle")
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 0.6).stroke(lineWidth: 1).frame(width: 7, height: 7).rotationEffect(.degrees(45))
                        Text(verbatim: "!").font(.system(size: 7, weight: .bold))
                    }.frame(width: 12)
                }
                Text(verbatim: localizedBodyNotice).lineLimit(1).minimumScaleFactor(0.78)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(bodyState.opened.isEmpty ? OrbitInk.sub : OrbitInk.amber)
            .padding(.horizontal, 8).frame(width: 226, height: 29)
            .background(bodyState.opened.isEmpty ? Color.clear : Color(red: 0.237, green: 0.2, blue: 0.15),
                        in: RoundedRectangle(cornerRadius: 7))
            .offset(x: 8, y: 226).accessibilityIdentifier("body-notice")
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).orbitCard()
    }

    private func statistic(_ title: String?, icon: String? = nil, value: String?, suffix: String, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let title { Text(verbatim: title).font(.system(size: 11, weight: .semibold)).foregroundStyle(OrbitInk.sub) }
            else if let icon, let level = signals.battery {
                let batteryIcon = "battery.\(Int((Double(level)/25).rounded())*25)percent"
                Image(systemName: icon.hasPrefix("battery") ? batteryIcon : icon).font(.system(size: 15)).foregroundStyle(OrbitInk.mint).frame(height: 14).accessibilityLabel(Text("Battery \(level)%"))
            } else {
                Text("Battery").font(.system(size: 11, weight: .semibold)).foregroundStyle(OrbitInk.sub).accessibilityLabel("Battery unconfirmed")
            }
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(verbatim: value ?? "—").font(.system(size: 21, weight: .semibold)).tracking(-0.9)
                if value != nil { Text(verbatim: suffix).font(.system(size: 11, weight: .semibold)).foregroundStyle(OrbitInk.sub) }
            }.lineLimit(1).minimumScaleFactor(0.7)
        }.frame(width: width, alignment: .leading)
    }

    private func iconState(_ name: String, unknown: String?, label: String, hot: Bool) -> some View {
        VStack(spacing: 3) {
            if hot { HeatWaves().stroke(OrbitInk.amber, style: StrokeStyle(lineWidth: 1.25, lineCap: .round)).frame(width: 12, height: 6) }
            ZStack {
                if name == "lock" && unknown != nil {
                    Canvas { ctx, _ in
                        var shackle = Path()
                        shackle.move(to: .init(x: 5, y: 9))
                        shackle.addQuadCurve(to: .init(x: 15, y: 9), control: .init(x: 10, y: -8))
                        ctx.stroke(shackle, with: .color(OrbitInk.sub), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2,1.5]))
                        ctx.stroke(Path(roundedRect: .init(x: 2, y: 9, width: 16, height: 12), cornerRadius: 2.4), with: .color(OrbitInk.sub), lineWidth: 1.5)
                    }.frame(width: 20, height: 22)
                } else { Image(systemName: name).font(.system(size: 20, weight: .regular)) }
                if name == "lock", unknown != nil {
                    Text(verbatim: "?").font(.system(size: 7, weight: .bold)).offset(y: 4)
                }
            }
            if let unknown { Text(verbatim: unknown).font(.system(size: 11, weight: .semibold)) }
        }.foregroundStyle(hot ? OrbitInk.amber : OrbitInk.sub)
            .accessibilityElement(children: .ignore).accessibilityLabel(unknown ?? label)
    }
}

private struct HeatWaves: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            for i in 0..<3 {
                let x = 2 + CGFloat(i) * 4
                p.move(to: CGPoint(x: x, y: 0))
                p.addCurve(to: CGPoint(x: x, y: 6), control1: CGPoint(x: x-2, y: 2), control2: CGPoint(x: x+2, y: 4))
            }
        }
    }
}

// The drawing uses body-local coordinates with the nose up. An unknown door is
// dashed at its hinge line; it is never drawn swung open.
private struct BodyDrawing: View {
    let state: OrbitBody
    let side: DriverSide
    private let bodyFill = Color(red: 0.23, green: 0.32, blue: 0.26)
    private let trim = Color(red: 0.48, green: 0.57, blue: 0.49)
    private let glass = Color(red: 0.09, green: 0.175, blue: 0.125)

    var body: some View {
        Canvas { ctx, _ in
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: x, y: y) }
            func paint(_ path: Path, fill: Color, line: Color = OrbitInk.edge, width: CGFloat = 0.8) {
                ctx.fill(path, with: .color(fill))
                ctx.stroke(path, with: .color(line), lineWidth: width)
            }
            let shell = Path { p in
                p.move(to: pt(81,8))
                p.addQuadCurve(to: pt(54,24), control: pt(58,8))
                p.addQuadCurve(to: pt(50,65), control: pt(50,41))
                p.addLine(to: pt(50,119))
                p.addQuadCurve(to: pt(58,141), control: pt(50,137))
                p.addQuadCurve(to: pt(103,141), control: pt(80,151))
                p.addQuadCurve(to: pt(112,118), control: pt(112,137))
                p.addLine(to: pt(112,65))
                p.addQuadCurve(to: pt(108,25), control: pt(112,44))
                p.addQuadCurve(to: pt(81,8), control: pt(105,8))
                p.closeSubpath()
            }
            paint(shell, fill: bodyFill, line: trim, width: 1.1)
            for x in [45.0, 109.0] {
                paint(Path(roundedRect: CGRect(x: x, y: 55, width: 8, height: 4), cornerRadius: 2), fill: bodyFill, line: trim)
            }
            let windshield = Path { p in
                p.move(to: pt(57,45)); p.addQuadCurve(to: pt(105,45), control: pt(81,34))
                p.addLine(to: pt(98,63)); p.addQuadCurve(to: pt(64,63), control: pt(80,57)); p.closeSubpath()
            }
            paint(windshield, fill: glass, line: trim)
            let roof = Path { p in
                p.move(to: pt(65,65)); p.addQuadCurve(to: pt(97,65), control: pt(81,60))
                p.addLine(to: pt(98,99)); p.addQuadCurve(to: pt(64,99), control: pt(81,105)); p.closeSubpath()
            }
            paint(roof, fill: bodyFill, line: trim.opacity(0.8))
            let back = Path { p in
                p.move(to: pt(64,104)); p.addQuadCurve(to: pt(98,104), control: pt(81,109))
                p.addLine(to: pt(103,117)); p.addQuadCurve(to: pt(59,117), control: pt(81,127)); p.closeSubpath()
            }
            paint(back, fill: glass, line: trim)
            func edge(_ p: Path, state open: Bool?, filled: Bool = false) {
                if filled { ctx.fill(p, with: .color(Color(red: 0.34, green: 0.29, blue: 0.21))) }
                ctx.stroke(p, with: .color(open == true ? OrbitInk.amber : OrbitInk.sub.opacity(0.8)),
                           style: StrokeStyle(lineWidth: open == true ? 2 : 1.8, lineCap: .round, lineJoin: .round, dash: open == nil ? [3.5,3.5] : []))
            }
            for left in [true, false] {
                let x = left ? 51.0 : 111.0, sign = left ? -1.0 : 1.0
                let sideGlass = Path { p in
                    p.move(to: pt(x-sign*5,47)); p.addLine(to: pt(x-sign*9,65))
                    p.addLine(to: pt(x-sign*9,100)); p.addLine(to: pt(x-sign*7,112))
                    p.addQuadCurve(to: pt(x-sign*5,47), control: pt(x-sign,82)); p.closeSubpath()
                }
                paint(sideGlass, fill: glass, line: trim.opacity(0.75))
                for rear in [false,true] {
                    let driver: BodyPanel = rear ? .dr : .df, passenger: BodyPanel = rear ? .pr : .pf
                    let open: Bool? = side == .unknown ? (state.status(driver) == state.status(passenger) ? state.status(driver) : nil)
                        : state.status(left == (side == .left) ? driver : passenger)
                    let y = rear ? 84.0 : 59.0, length = rear ? 26.0 : 20.0
                    let door = Path { p in
                        p.move(to: pt(x,y))
                        if open == true {
                            p.addQuadCurve(to: pt(x+23*sign,y+19), control: pt(x+11*sign,y+5))
                            p.addLine(to: pt(x+19*sign,y+26)); p.addQuadCurve(to: pt(x,y+9), control: pt(x+10*sign,y+16)); p.closeSubpath()
                        } else { p.addLine(to: pt(x,y+length)) }
                    }
                    edge(door, state: open, filled: open == true)
                }
            }
            for nose in [true,false] {
                let open = state.status(nose ? .front : .rear)
                let y = nose ? 19.0 : 135.0, sign = nose ? -1.0 : 1.0
                let lid = Path { p in
                    p.move(to: pt(61,y)); p.addQuadCurve(to: pt(101,y), control: pt(81,y+5*sign))
                    if open == true {
                        p.addLine(to: pt(107,y+14*sign)); p.addQuadCurve(to: pt(54,y+14*sign), control: pt(81,y+21*sign)); p.closeSubpath()
                    }
                }
                edge(lid, state: open, filled: open == true)
            }
            if !state.opened.isEmpty && !state.unknown.isEmpty {
                let frontUnknown = state.status(.front) == nil
                let y: CGFloat = frontUnknown ? 9 : 143
                ctx.draw(Text((frontUnknown || state.status(.rear) == nil) ? "未知" : "\(state.unknown.count) 处未知").font(.system(size: 10, weight: .semibold)).foregroundColor(OrbitInk.sub),
                         at: pt(26,y))
                var leader = Path()
                leader.move(to: pt(43,y)); leader.addLine(to: pt(54,y)); leader.addLine(to: pt(62,frontUnknown ? 17 : 136))
                if frontUnknown || state.status(.rear) == nil { ctx.stroke(leader, with: .color(trim), style: StrokeStyle(lineWidth: 0.7, dash: [2,2])) }
            }
        }
    }
}
