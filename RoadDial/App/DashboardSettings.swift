import SwiftUI

struct DashboardSettings: View {
    @ObservedObject var model: DashboardModel
    @Binding var unit: SpeedUnit
    @Binding var demoNavigation: Bool
    @Binding var driverSide: DriverSide
    var openConnection: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Speed source") {
                    Picker("Speed source", selection: Binding(get: { model.feed.source }, set: model.choose)) {
                        Text("Phone GPS").tag(InputSource.gps)
                        Text("Tesla BLE").tag(InputSource.monitor)
                        Text("Demo").tag(InputSource.demo)
                    }.pickerStyle(.segmented)
                }
                Section("Display") {
                    Picker("Units", selection: $unit) {
                        ForEach(SpeedUnit.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
                    }
                    if model.feed.source == .demo {
                        Picker("Demo scene", selection: $demoNavigation) {
                            Text("Music dashboard").tag(false)
                            Text("Trip dashboard").tag(true)
                        }.pickerStyle(.segmented)
                    }
                    if model.feed.source == .monitor {
                        Picker("Driver position", selection: $driverSide) {
                            Text("Not confirmed").tag(DriverSide.unknown)
                            Text("Left").tag(DriverSide.left)
                            Text("Right").tag(DriverSide.right)
                        }
                    }
                }
                if model.feed.source == .monitor {
                    Section("Tesla Vehicle Monitor") {
                        Button("Connect read-only", action: openConnection)
                            .accessibilityIdentifier("open-connection")
                    }
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

extension View {
    func roadAction(_ primary: Bool = true) -> some View {
        font(.body.weight(.semibold))
            .padding(.horizontal, 16).frame(minHeight: 44)
            .foregroundStyle(primary ? OrbitInk.background : OrbitInk.paper)
            .background(primary ? OrbitInk.mint : OrbitInk.track, in: RoundedRectangle(cornerRadius: 11))
    }
}

struct RoadWelcome: View {
    let connect: () -> Void
    let demo: () -> Void
    var body: some View {
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { mark.frame(width: 210); introduction.frame(minWidth: 360, maxWidth: 490, alignment: .leading) }
                VStack(spacing: 18) { mark; introduction }
            }.padding(24).frame(maxWidth: 850)
        }
        .background(OrbitInk.background)
        .accessibilityIdentifier("road-welcome")
    }
    private var mark: some View {
        VStack(spacing: 14) {
            Image(systemName: "speedometer").font(.system(size: 66, weight: .light)).accessibilityHidden(true)
            Text("Local Bluetooth · Read-only").font(.headline)
            Text("No Tesla account sign-in required.").font(.footnote).foregroundStyle(OrbitInk.sub)
        }.frame(maxWidth: .infinity).padding(.vertical, 25).foregroundStyle(OrbitInk.mint).orbitCard()
    }
    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connect your vehicle").font(.largeTitle.bold())
            Text("Park before connecting. Once paired, RoadDial displays live data on the dashboard.").foregroundStyle(OrbitInk.sub)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { connectButton; demoButton }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 12) { connectButton; demoButton }
            }
            Text("The demo does not connect to a vehicle or request Bluetooth access.").font(.footnote).foregroundStyle(OrbitInk.sub)
        }
    }
    private var connectButton: some View {
        Button(action: connect) { Text("Connect vehicle").roadAction() }.buttonStyle(.plain).accessibilityIdentifier("welcome-connect")
    }
    private var demoButton: some View {
        Button(action: demo) { Text("View demo").roadAction(false) }.buttonStyle(.plain).accessibilityIdentifier("welcome-demo")
    }
}

struct RoadConnectionGuide: View {
    @ObservedObject var probe: TeslaProbe
    let close: () -> Void
    @Environment(\.openURL) private var openURL
    @FocusState private var editing: Bool
    @State private var confirmEnrollment = false
    @State private var waitingForCard = false
    @State private var verifyingNew = false
    @State private var finishedNew = false
    @State private var requestedEnrollment = false
    private let cardStatus = "Review Vehicle Monitor on the car, approve with your key card, then connect."

    private var step: Int {
        if verifyingNew || finishedNew { 3 }
        else if waitingForCard || requestedEnrollment { 2 }
        else { 1 }
    }
    private var issue: ConnectionIssue? { probe.retryPending || probe.busy ? nil : ConnectionIssue(status: probe.status) }
    private var title: LocalizedStringKey {
        if probe.verified { return "Read-only connection verified" }
        if probe.retryPending { return "Reconnecting with your saved key" }
        if probe.busy {
            switch probe.status {
            case "Looking for this car…": return "Looking for your vehicle"
            case "Verifying read-only access…": return "Verifying read-only access"
            case "Checking the local key…": return "Sending read-only request"
            default: return "Checking Bluetooth connection"
            }
        }
        switch issue {
        case .permissionDenied: return "Bluetooth permission is off"
        case .bluetoothOff: return "Bluetooth is off"
        case .bluetoothUnavailable: return "Bluetooth service unavailable"
        case .notFound: return "Vehicle not found nearby"
        case .noResponse: return "Vehicle did not respond"
        case .keyUnavailable: return "Could not read the local key"
        case .roleUnverified: return "Read-only access could not be verified"
        case nil: break
        }
        if waitingForCard { return "Only approve Vehicle Monitor" }
        if probe.hasSavedVehicle { return "Use the saved read-only key" }
        return "Identify your vehicle"
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 20) {
                        rail.frame(width: 210)
                        content.frame(minWidth: 350, maxWidth: 555, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 16) { rail; content }
                }.frame(maxWidth: 820).padding(20)
            }
            .background(OrbitInk.background)
            .navigationTitle("Connect read-only").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { leave() }.accessibilityIdentifier("connection-back")
                }
            }
            .alert("Request a Vehicle Monitor key?", isPresented: $confirmEnrollment) {
                Button("Cancel", role: .cancel) {}
                Button("I’m parked · request key") {
                    requestedEnrollment = true
                    probe.start(vin: probe.inputVIN, enrollment: true)
                }
            } message: { Text("Check the requested role on the vehicle screen. Only approve Vehicle Monitor.") }
            .onChange(of: probe.status, initial: true) { _, value in
                if value == cardStatus { waitingForCard = true }
                if probe.verified && verifyingNew { finishedNew = true }
            }
        }.interactiveDismissDisabled()
    }
    private var rail: some View {
        VStack(alignment: .leading, spacing: 11) {
            if !probe.hasSavedVehicle || finishedNew {
                Text("First-time pairing").font(.headline).foregroundStyle(OrbitInk.mint)
                stepRow(1, "Enter the vehicle VIN")
                stepRow(2, "Approve in the vehicle")
                stepRow(3, "Verify read-only access")
            } else {
                Label("Use the saved read-only key", systemImage: "key")
                    .font(.headline).foregroundStyle(OrbitInk.mint)
                Text("No need to tap your key card for reconnection.").font(.footnote).foregroundStyle(OrbitInk.sub)
            }
            Text("Set up while parked.").font(.footnote).foregroundStyle(OrbitInk.sub)
        }.padding(15).frame(maxWidth: .infinity, alignment: .leading).orbitCard()
    }
    private func stepRow(_ n: Int, _ label: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            Text(n < step ? "✓" : String(n)).font(.caption.bold()).frame(width: 25, height: 25)
                .foregroundStyle(n == step ? OrbitInk.background : OrbitInk.sub)
                .background(n == step ? OrbitInk.mint : OrbitInk.track, in: Circle())
            Text(label).foregroundStyle(n == step ? OrbitInk.paper : OrbitInk.sub)
        }.accessibilityAddTraits(n == step ? .isSelected : [])
    }
    private var content: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title).font(.title.bold()).accessibilityIdentifier("connection-state")
            if probe.verified { success }
            else if probe.managerBusy {
                ProgressView().tint(OrbitInk.mint).accessibilityLabel(title)
                Text("Keep your iPhone near the parked vehicle.").foregroundStyle(OrbitInk.sub)
            } else if let issue { failure(issue) }
            else if waitingForCard { card }
            else if probe.hasSavedVehicle { saved }
            else { vin }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var vin: some View {
        Group {
            Text("Park and have your physical key card ready. Then enter the 17-character VIN.").foregroundStyle(OrbitInk.sub)
            TextField("17-character VIN", text: Binding(get: { probe.inputVIN }, set: probe.editVIN))
                .focused($editing).textInputAutocapitalization(.characters).autocorrectionDisabled()
                .font(.system(.body, design: .monospaced)).padding(12).orbitCard()
                .accessibilityIdentifier("connection-vin")
            Text("On the vehicle screen, open Controls → Software to find the VIN.").font(.footnote).foregroundStyle(OrbitInk.sub)
            Button { editing = false; confirmEnrollment = true } label: { Text("Request read-only key").roadAction() }
                .buttonStyle(.plain).disabled(!probe.validInputVIN).opacity(probe.validInputVIN ? 1 : 0.46)
                .accessibilityIdentifier("request-read-only")
            Button("Already approved? Verify existing key") { editing = false; verify() }
                .disabled(!probe.validInputVIN)
                .accessibilityIdentifier("verify-existing-key")
        }
    }
    private var card: some View {
        Group {
            Text("Check the requested role on the vehicle screen. Only approve Vehicle Monitor.").foregroundStyle(OrbitInk.sub)
            Label("Vehicle Monitor can read data, not unlock or control the vehicle.", systemImage: "lock.shield")
                .font(.callout).foregroundStyle(OrbitInk.mint).padding(12).orbitCard()
            Text("Follow the vehicle’s instructions and confirm with your physical key card.").foregroundStyle(OrbitInk.sub)
            Button { verify() } label: { Text("Approved in the vehicle · Verify").roadAction() }
                .buttonStyle(.plain).accessibilityIdentifier("verify-read-only")
        }
    }
    private var success: some View {
        Group {
            if probe.hasSavedVehicle {
                Text("The read-only key and vehicle are saved. RoadDial can reconnect the next time it opens.").foregroundStyle(OrbitInk.sub)
            } else {
                Text("Connected, but automatic reconnection could not be saved.").foregroundStyle(OrbitInk.amber)
            }
            if probe.validInputVIN {
                LabeledContent("Vehicle VIN", value: "•••• " + probe.cleanInputVIN.suffix(4))
                    .font(.callout).padding(12).orbitCard()
            }
            if probe.hasSavedVehicle { autoReconnect }
            Button("Open dashboard", action: close).buttonStyle(.borderedProminent)
            if !finishedNew {
                Button("Disconnect for now") { probe.disconnectForThisRun(); close() }.foregroundStyle(OrbitInk.sub)
            }
        }
    }
    private var autoReconnect: some View {
        Toggle("Reconnect automatically", isOn: Binding(get: { probe.autoConnect }, set: probe.setAutoConnect))
            .accessibilityIdentifier("reconnect-toggle").tint(OrbitInk.mint)
    }
    private var saved: some View {
        Group {
            Text("Keep your iPhone near the parked vehicle.").foregroundStyle(OrbitInk.sub)
            autoReconnect
            retryButton
        }
    }
    @ViewBuilder private func failure(_ issue: ConnectionIssue) -> some View {
        switch issue {
        case .permissionDenied:
            Text("Park, then allow Bluetooth for RoadDial in iPhone Settings.").foregroundStyle(OrbitInk.sub)
            Button { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } label: {
                Text("Open iPhone Settings").roadAction()
            }.buttonStyle(.plain)
            retryButton
        case .bluetoothOff:
            Text("Turn on Bluetooth in iPhone Settings, then try again.").foregroundStyle(OrbitInk.sub)
            retryButton
        case .roleUnverified:
            Text("Do not approve a different role or remove any keys. Check the approval on the vehicle before trying again.").foregroundStyle(OrbitInk.amber)
            retryButton
        case .keyUnavailable:
            Text("Unlock your iPhone and try the existing key again. Nothing has been replaced.").foregroundStyle(OrbitInk.sub)
            retryButton
            if !probe.hasSavedVehicle { Button("Back to VIN entry") { resetEntry() } }
        case .notFound, .noResponse, .bluetoothUnavailable:
            Text("Park, move closer to the vehicle and wake its display, then try again.").foregroundStyle(OrbitInk.sub)
            if probe.hasSavedVehicle { Text("Your saved key stays in place.").foregroundStyle(OrbitInk.mint) }
            retryButton
            if !probe.hasSavedVehicle { Button("Back to VIN entry") { resetEntry() } }
        }
    }
    private func resetEntry() {
        verifyingNew = false
        requestedEnrollment = false
        waitingForCard = false
        probe.clearSetupStatus()
    }
    private var retryButton: some View {
        Button {
            if probe.hasSavedVehicle { probe.connectSavedVehicle() }
            else if waitingForCard || verifyingNew { verify() }
            else { confirmEnrollment = true }
        } label: { Text(probe.hasSavedVehicle ? "Retry with saved key" : "Try again").roadAction() }
        .buttonStyle(.plain).disabled(!probe.hasSavedVehicle && !probe.validInputVIN)
        .accessibilityIdentifier("retry-read-only")
    }
    private func verify() {
        verifyingNew = true
        probe.start(vin: probe.inputVIN, enrollment: false)
    }
    private func leave() {
        if !probe.hasSavedVehicle { probe.cancelSetup() }
        close()
    }
}
