// Compiled only in the throwaway simulator test hosts created by verify_key_upgrade.sh.
#if targetEnvironment(simulator)
import Security
import XCTest

@MainActor
final class InPlaceKeyUpgradeTests: XCTestCase {
    private func witnessFile() throws -> URL {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return directory.appendingPathComponent("roaddial-key-upgrade-test-marker")
    }

    func testSeedOldBuild() throws {
        let prefs = UserDefaults.standard
        let vin = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(17))
        let material = try MonitorKey.load(vin: vin, create: true)
        let id = try MonitorKey.identifier(for: material, vin: vin)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.roaddial.local.dashboard.VehicleMonitor",
            kSecAttrAccount as String: vin, kSecReturnPersistentRef as String: true
        ]
        var reference: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &reference), errSecSuccess)
        let original = try XCTUnwrap(reference as? Data)
        try MonitorStorage.remember(vin: vin, identifier: id)
        prefs.set(id, forKey: "monitor.verifiedKey")
        prefs.set(false, forKey: "monitor.autoConnect")
        prefs.set(InputSource.monitor.rawValue, forKey: "dashboard.source")
        prefs.set(original, forKey: "test.upgrade.reference")
        prefs.set(vin, forKey: "test.upgrade.vin")
        prefs.set(id, forKey: "test.upgrade.publicID")
        let marker = UUID().uuidString
        prefs.set(marker, forKey: "test.upgrade.containerMarker")
        try Data(marker.utf8).write(to: witnessFile(), options: .atomic)
        XCTAssertTrue(prefs.synchronize())
    }

    func testReadExistingItemAfterUpgrade() throws {
        let prefs = UserDefaults.standard
        let reference = try XCTUnwrap(prefs.data(forKey: "test.upgrade.reference"))
        let vin = try XCTUnwrap(prefs.string(forKey: "test.upgrade.vin"))
        let marker = try XCTUnwrap(prefs.string(forKey: "test.upgrade.containerMarker"))
        XCTAssertTrue(try Data(contentsOf: witnessFile()) == Data(marker.utf8))
        let originalID = try XCTUnwrap(prefs.data(forKey: "test.upgrade.publicID"))
        XCTAssertTrue(prefs.data(forKey: "monitor.verifiedKey") == originalID)
        XCTAssertEqual(prefs.string(forKey: "dashboard.source"), InputSource.monitor.rawValue)
        let probe = TeslaProbe(preferences: prefs, makeCentral: { _ in XCTFail("Reconnect opt-out lost"); return nil })
        probe.activate()
        defer { probe.suspend() }
        XCTAssertTrue(probe.inputVIN == vin)
        XCTAssertFalse(probe.autoConnect)
        let current = try MonitorKey.identifier(for: MonitorKey.load(vin: vin, create: false), vin: vin)
        XCTAssertTrue(current == originalID, "The upgraded app must read the existing identity")
        let query: [String: Any] = [kSecValuePersistentRef as String: reference, kSecReturnAttributes as String: true]
        var attrs: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &attrs), errSecSuccess)
        let attr = try XCTUnwrap(attrs as? [String: Any])
        XCTAssertTrue(attr[kSecAttrAccount as String] as? String == vin)
        XCTAssertEqual(attr[kSecAttrAccessible as String] as? String, kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
    }
}
#endif
