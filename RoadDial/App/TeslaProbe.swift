import CoreBluetooth
import CryptoKit
import Foundation
import OSLog
import Combine

/// Foreground BLE session for the explicitly selected or previously verified vehicle. Only the scoped monitor bridge supplies outbound data.
final class TeslaProbe: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var status = "Ready"
    @Published private(set) var busy = false
    @Published private(set) var inputVIN = ""
    @Published private(set) var autoConnect: Bool
    @Published private(set) var retryPending = false
    private let preferences: UserDefaults
    private var foreground = false
    private var manuallyPaused = false
    var hasSavedVehicle: Bool { rememberedID != nil }
    var managerBusy: Bool { busy || retryPending }
    var cleanInputVIN: String { normalized(inputVIN) }
    var validInputVIN: Bool { Self.validVIN(cleanInputVIN) }

    private static func validVIN(_ vin: String) -> Bool {
        vin.range(of: "^[A-HJ-NPR-Z0-9]{17}$", options: .regularExpression) != nil
    }

    func disconnectForThisRun() {
        manuallyPaused = true
        finish("Manually disconnected.")
    }

    func clearSetupStatus() { if !managerBusy && !verified { status = "Ready" } }

    func cancelSetup() {
        guard !verified else { return }
        if busy || retryPending { finish("Ready") }
    }

    func connectSavedVehicle() {
        guard foreground, !busy, let id = rememberedID else { return }
        manuallyPaused = false
        retryCount = 0
        do {
            guard let saved = try MonitorStorage.rememberedVIN(identifier: id) else {
                status = "Saved vehicle key unavailable. Connect manually."
                return
            }
            inputVIN = saved
            begin(vin: saved, enrollment: false, expectedKey: id)
        } catch { status = "Local key unavailable. Unlock iPhone and try again." }
    }
    private var retryCount = 0
    private var retryTask: DispatchWorkItem?
    private var retryGeneration = UUID()
    private var keyIdentifier: Data?
    private let delays: [TimeInterval]
    private let scanTimeout: TimeInterval
    private let makeCentral: (CBCentralManagerDelegate) -> CBCentralManager?

    init(preferences: UserDefaults = .standard, scanTimeout: TimeInterval = 15,
         retryDelays: [TimeInterval] = [2, 5, 10],
         makeCentral: @escaping (CBCentralManagerDelegate) -> CBCentralManager? = { CBCentralManager(delegate: $0, queue: .main) }) {
        self.delays = retryDelays
        self.scanTimeout = scanTimeout
        self.makeCentral = makeCentral
        self.preferences = preferences
        autoConnect = preferences.object(forKey: "monitor.autoConnect") as? Bool ?? true
        super.init()
    }

    private var rememberedID: Data? { preferences.data(forKey: "monitor.verifiedKey") }

    func editVIN(_ value: String) {
        guard value != inputVIN, !busy, !hasSavedVehicle else { return }
        if normalized(value) != normalized(inputVIN) {
            cancelRetry()
            readings = VehicleReadings()
            reconnectHold.reset()
            status = "Ready"
        }
        inputVIN = value
    }

    private func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    func setAutoConnect(_ enabled: Bool) {
        autoConnect = enabled
        preferences.set(enabled, forKey: "monitor.autoConnect")
        if !enabled {
            cancelRetry()
            if !busy { status = "Automatic connection is off." }
        } else if foreground, !busy {
            manuallyPaused = false
            resume()
        }
    }

    func activate() {
        foreground = true
        resume()
    }

    private func resume() {
        cancelRetry()
        retryCount = 0
        guard let id = rememberedID else { return }
        do {
            guard let saved = try MonitorStorage.rememberedVIN(identifier: id) else {
                // Keep the verified binding even if its separate profile is unavailable.
                status = "Saved vehicle key unavailable. Connect manually."
                return
            }
            guard inputVIN.isEmpty || normalized(inputVIN) == saved else { return }
            inputVIN = saved
            if let history = try? MonitorStorage.pressureHistory(for: id) { readings.restore(history) }
            if preferences.data(forKey: "monitor.blockedKey") == id {
                status = "Saved key needs verification. Connect manually."
            } else if autoConnect && !manuallyPaused { begin(vin: saved, enrollment: false, expectedKey: id) }
            else { status = manuallyPaused ? "Manually disconnected." : "Automatic connection is off." }
        } catch { status = "Local key unavailable. Unlock iPhone and try again." }
    }

    func suspend() {
        foreground = false
        cancelRetry()
        reconnectHold.reset()
        if busy { finish("Ready") }
    }

    private func cancelRetry() {
        retryGeneration = UUID()
        retryTask?.cancel()
        retryTask = nil
        retryPending = false
    }

    private func scheduleRetry(for previousVIN: String, key: Data?) {
        guard foreground, autoConnect, !manuallyPaused, let id = rememberedID, key == id,
              previousVIN == normalized(inputVIN) else { return }
        guard retryCount < delays.count else {
            status = "Reconnect attempts exhausted. Tap Connect read-only."
            return
        }
        let delay = delays[retryCount]
        retryCount += 1
        let generation = retryGeneration
        retryPending = true
        status = "Connection lost. Retrying saved vehicle…"
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.retryGeneration == generation, self.foreground, !self.busy,
                  self.autoConnect, !self.manuallyPaused, self.rememberedID == id, self.normalized(self.inputVIN) == previousVIN else { return }
            self.begin(vin: previousVIN, enrollment: false, expectedKey: id)
        }
        retryTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
    }
    private static let service = CBUUID(string: "00000211-b2d1-43f0-9b88-960cebf8b91e")
    private static let toVehicle = CBUUID(string: "00000212-b2d1-43f0-9b88-960cebf8b91e")
    private static let fromVehicle = CBUUID(string: "00000213-b2d1-43f0-9b88-960cebf8b91e")
    private var central: CBCentralManager?
    private var target: CBPeripheral?
    private var localName: String?
    private var deadline: DispatchWorkItem?

    private(set) var readings = VehicleReadings()
    private var reconnectHold = VehicleReconnectHold()
    private static let navigationLog = Logger(subsystem: "com.roaddial.dashboard", category: "Navigation")
    private var lastDestinationStatus: String?
    private static let mediaLog = Logger(subsystem: "com.roaddial.dashboard", category: "Media")
    private var lastMediaDetailStatus: String?
    private var lastProgressAvailable: Bool?

    private func recordMediaAvailability(_ event: MonitorEvent, at now: Date) {
        guard event.kind == "media" || event.kind == "mediaDetail" else { return }
        if event.kind == "mediaDetail" {
            let elapsed = event.elapsedRaw != nil
            let duration = event.durationRaw != nil
            let status = event.readFailed == true ? "read failed" : "elapsed=\(elapsed) duration=\(duration)"
            if lastMediaDetailStatus != status {
                lastMediaDetailStatus = status
                Self.mediaLog.notice("Media detail: \(status, privacy: .public)")
            }
        }
        let available = readings.signals(at: now).orbit.music.time.fraction != nil
        if lastProgressAvailable != available {
            lastProgressAvailable = available
            Self.mediaLog.notice("Media progress available: \(available, privacy: .public)")
        }
    }
    private func recordDestinationAvailability(_ event: MonitorEvent) {
        guard event.kind == "drive", let stamp = event.time, stamp > 0, stamp <= Date().timeIntervalSince1970 else { return }
        let reason: String
        if VehicleTrip(event) == nil { reason = "no active destination" }
        else if event.target == nil { reason = "destination coordinates absent" }
        else if event.target?.datum != "WGS" { reason = "destination coordinate datum unverified" }
        else if event.target?.mapPoint == nil { reason = "destination coordinates invalid" }
        else { reason = "verified destination coordinates present" }
        if lastDestinationStatus != reason {
            lastDestinationStatus = reason
            Self.navigationLog.info("\(reason, privacy: .public)")
        }
    }

    func presentation(at now: Date) -> (signals: DashboardSignals, speed: SpeedReading, holding: Bool, heldMotion: Bool, heldTripTime: Date?) {
        reconnectHold.presentation(readings, at: now)
    }
    private(set) var verified = false
    private var session: Int64 = 0
    private var vin = ""
    private var enrollment = false
    private var key: Data?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var writeSequence: Int64?
    private var outgoing = Data()
    private var incoming = Data()
    private var lastChunk = ProcessInfo.processInfo.systemUptime
    fileprivate static weak var active: TeslaProbe?

    func start(vin: String, enrollment: Bool) {
        guard !hasSavedVehicle else { if !enrollment { connectSavedVehicle() }; return }
        begin(vin: vin, enrollment: enrollment, expectedKey: nil)
    }

    private func begin(vin: String, enrollment: Bool, expectedKey: Data?) {
        guard foreground, !busy else { return }
        cancelRetry()
        if expectedKey == nil { retryCount = 0 }
        let clean = normalized(vin)
        guard Self.validVIN(clean) else {
            status = "Enter a 17-character VIN."
            return
        }
        do {
            let material = try MonitorKey.load(vin: clean, create: enrollment)
            let identifier = try MonitorKey.identifier(for: material, vin: clean)
            if let expectedKey, identifier != expectedKey {
                preferences.set(expectedKey, forKey: "monitor.blockedKey")
                status = "Saved vehicle key unavailable. Connect manually."
                return
            }
            key = material
            keyIdentifier = identifier
        }
        catch MonitorKey.Failure.missing {
            if let expectedKey { preferences.set(expectedKey, forKey: "monitor.blockedKey") }
            status = "Request a read-only key while parked."
            return
        }
        catch { status = "Local key unavailable. Unlock iPhone and try again."; return }
        self.vin = clean
        self.enrollment = enrollment
        let prefix = Insecure.SHA1.hash(data: Data(clean.utf8)).prefix(8)
        localName = "S" + prefix.map { String(format: "%02x", $0) }.joined() + "C"
        busy = true
        status = "Checking Bluetooth…"
        central = makeCentral(self)
        let work = DispatchWorkItem { [weak self] in self?.finish(self?.target == nil ? "Vehicle not found nearby." : "No response from the car.", transient: true) }
        deadline = work
        DispatchQueue.main.asyncAfter(deadline: .now() + scanTimeout, execute: work)
    }

    private func finish(_ result: String, transient: Bool = false) {
        let previousVIN = vin
        let previousKey = keyIdentifier
        let wasEnrollment = enrollment
        if transient, foreground, !enrollment, !manuallyPaused,
           let previousKey, previousKey == rememberedID {
            if verified { reconnectHold.capture(readings, at: Date()) }
        } else {
            reconnectHold.reset()
        }
        cancelRetry()
        keyIdentifier = nil
        if session != 0 { RDStop(session); session = 0 }
        if Self.active === self { Self.active = nil }
        readings = VehicleReadings(history: readings.lastPressures)
        lastMediaDetailStatus = nil
        lastProgressAvailable = nil
        verified = false
        key = nil
        vin = ""
        tx = nil
        rx = nil
        outgoing = Data()
        incoming = Data()
        writeSequence = nil
        deadline?.cancel()
        deadline = nil
        if let central {
            central.delegate = nil
            if central.isScanning { central.stopScan() }
            if let target { central.cancelPeripheralConnection(target) }
        }
        target?.delegate = nil
        target = nil
        central = nil
        localName = nil
        busy = false
        status = result
        if transient, !wasEnrollment { scheduleRetry(for: previousVIN, key: previousKey) }
    }

    func centralManagerDidUpdateState(_ manager: CBCentralManager) {
        guard manager === central, busy else { return }
        switch manager.state {
        case .poweredOn:
            status = "Looking for this car…"
            // Tesla documents the local name derived from VIN. Some adverts omit the service list.
            manager.scanForPeripherals(withServices: nil)
        case .unauthorized: finish("Bluetooth access denied.")
        case .poweredOff: finish("Bluetooth is off.")
        case .unsupported: finish("Bluetooth LE unavailable.")
        case .resetting: finish("Bluetooth reset. Run the check again.", transient: true)
        case .unknown: break
        @unknown default: finish("Bluetooth unavailable.")
        }
    }

    func centralManager(_ manager: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard manager === central, busy, target == nil,
              let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String,
              name == localName else { return }
        manager.stopScan()
        target = peripheral
        peripheral.delegate = self
        status = "Car found. Checking connection…"
        manager.connect(peripheral, options: nil)
    }

    func centralManager(_ manager: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard manager === central, peripheral === target else { return }
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ manager: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard manager === central, peripheral === target else { return }
        finish("Connection failed.", transient: true)
    }

    func centralManager(_ manager: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard manager === central, peripheral === target else { return }
        finish("Vehicle disconnected.", transient: true)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === target else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            finish("Tesla service unavailable.")
            return
        }
        peripheral.discoverCharacteristics([Self.toVehicle, Self.fromVehicle], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === target, service.uuid == Self.service else { return }
        let endpoints = service.characteristics ?? []
        tx = endpoints.first { $0.uuid == Self.toVehicle && $0.properties.contains(.write) }
        rx = endpoints.first { $0.uuid == Self.fromVehicle && ($0.properties.contains(.notify) || $0.properties.contains(.indicate)) }
        guard error == nil, tx != nil, let rx else { finish("Bluetooth service incomplete."); return }
        peripheral.setNotifyValue(true, for: rx)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === target, characteristic === rx else { return }
        guard error == nil, characteristic.isNotifying, let key else { finish("Bluetooth service incomplete."); return }
        guard session == 0 else { return }
        deadline?.cancel()
        status = enrollment ? "Checking the local key…" : "Verifying read-only access…"
        Self.active = self
        session = key.withUnsafeBytes { RDStart(vin, $0.baseAddress, enrollment ? 1 : 0) }
        self.key = nil
        if session == 0 { finish("Local key unavailable. Unlock iPhone and try again.") }
    }

    fileprivate func write(id: Int64, sequence: Int64, data: Data) {
        guard id == session, busy else { return }
        guard writeSequence == nil, data.count <= 65535 else { finish("Connection failed.", transient: true); return }
        outgoing = Data([UInt8(data.count >> 8), UInt8(truncatingIfNeeded: data.count)])
        outgoing.append(data)
        writeSequence = sequence
        sendNextChunk()
    }

    private func sendNextChunk() {
        guard let target, let tx, let sequence = writeSequence else { return }
        if outgoing.isEmpty {
            writeSequence = nil
            RDWritten(session, sequence, 1)
            return
        }
        let count = min(outgoing.count, target.maximumWriteValueLength(for: .withResponse))
        guard count > 0 else { finish("Connection failed.", transient: true); return }
        let chunk = Data(outgoing.prefix(count))
        outgoing.removeFirst(count)
        target.writeValue(chunk, for: tx, type: .withResponse)
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === target, characteristic === tx else { return }
        guard error == nil else { finish("Connection failed.", transient: true); return }
        sendNextChunk()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === target, characteristic === rx, session != 0 else { return }
        guard error == nil, let chunk = characteristic.value else { finish("Connection failed.", transient: true); return }
        let tick = ProcessInfo.processInfo.systemUptime
        if tick - lastChunk > 1 { incoming = Data() }
        lastChunk = tick
        incoming.append(chunk)
        while incoming.count >= 2 {
            let start = incoming.startIndex
            let length = Int(incoming[start]) * 256 + Int(incoming[start + 1])
            guard length > 0 else { finish("Connection failed.", transient: true); return }
            guard incoming.count >= 2 + length else { break }
            let packet = Data(incoming.dropFirst(2).prefix(length))
            packet.withUnsafeBytes { RDReceive(session, $0.baseAddress, Int32(length)) }
            incoming.removeFirst(2 + length)
        }
    }

    fileprivate func event(id: Int64, data: Data) {
        guard id == session, busy, let event = try? JSONDecoder().decode(MonitorEvent.self, from: data) else { return }
        if event.kind == "status", let message = event.message {
            if event.done == true {
                if !enrollment, message == "Read-only role could not be verified.", let id = keyIdentifier, id == rememberedID {
                    preferences.set(id, forKey: "monitor.blockedKey")
                }
                finish(message, transient: message == "Vehicle data session unavailable." || message == "Connection failed.")
                return
            }
            verified = message == "Vehicle Monitor connected."
            status = message
            if verified, !enrollment, let id = keyIdentifier {
                preferences.removeObject(forKey: "monitor.blockedKey")
                // This can also be a previously authenticated car reselected after editing the VIN.
                if let history = try? MonitorStorage.pressureHistory(for: id) {
                    readings.restore(history)
                }
                guard rememberedID != id else { return }
                do {
                    try MonitorStorage.remember(vin: vin, identifier: id)
                    preferences.set(id, forKey: "monitor.verifiedKey")
                } catch { status = "Connected. Could not save automatic connection." }
            }
        } else if verified {
            let now = Date()
            recordDestinationAvailability(event)
            readings.accept(event, at: now)
            recordMediaAvailability(event, at: now)
            reconnectHold.received(event, at: now)
            if event.kind == "tires", let id = keyIdentifier, !readings.lastPressures.isEmpty {
                do { try MonitorStorage.savePressures(readings.lastPressures, for: id, at: now) }
                catch { status = "Connected. Could not save tire history." }
            }
        }
    }
}

// The SDK invokes these from its own worker. Copy the buffer before returning to Go.
// CoreBluetooth delegates and all Swift state mutations run on the main queue.
@_cdecl("roadWrite")
func roadWrite(_ id: Int64, _ sequence: Int64, _ bytes: UnsafeRawPointer, _ count: Int32) {
    let packet = Data(bytes: bytes, count: Int(count))
    DispatchQueue.main.async { TeslaProbe.active?.write(id: id, sequence: sequence, data: packet) }
}

@_cdecl("roadEvent")
func roadEvent(_ id: Int64, _ bytes: UnsafeRawPointer, _ count: Int32) {
    let packet = Data(bytes: bytes, count: Int(count))
    DispatchQueue.main.async { TeslaProbe.active?.event(id: id, data: packet) }
}
