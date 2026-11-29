import CryptoKit
import Foundation
import Security

enum MonitorKey {
    enum Failure: Error { case missing, inaccessible }
    private static let service = "com.roaddial.local.dashboard.VehicleMonitor"

    static func identifier(for key: Data, vin: String) throws -> Data {
        let point = try P256.KeyAgreement.PrivateKey(rawRepresentation: key).publicKey.x963Representation
        return Data(SHA256.hash(data: Data(vin.utf8) + point))
    }

    static func load(vin: String, create: Bool) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: vin
        ]
        var result: CFTypeRef?
        let read = query.merging([kSecReturnData as String: true]) { _, new in new }
        switch SecItemCopyMatching(read as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data,
                  (try? P256.KeyAgreement.PrivateKey(rawRepresentation: data)) != nil else { throw Failure.inaccessible }
            return data
        case errSecItemNotFound:
            guard create else { throw Failure.missing }
        default:
            throw Failure.inaccessible
        }
        let data = P256.KeyAgreement.PrivateKey().rawRepresentation
        let item = query.merging([kSecValueData as String: data,
                                  kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { _, new in new }
        switch SecItemAdd(item as CFDictionary, nil) {
        case errSecSuccess: return data
        case errSecDuplicateItem: return try load(vin: vin, create: false)
        default: throw Failure.inaccessible
        }
    }
}

// Separate items for dashboard state. No profile or history operation modifies a credential.
enum MonitorStorage {
    private static func query(_ kind: String, _ id: Data) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.roaddial.local.dashboard.VehicleMonitor." + kind,
         kSecAttrAccount as String: id.base64EncodedString()]
    }

    private static func read(_ kind: String, _ id: Data) throws -> Data? {
        var request = query(kind, id)
        request[kSecReturnData as String] = true
        var value: CFTypeRef?
        switch SecItemCopyMatching(request as CFDictionary, &value) {
        case errSecSuccess:
            guard let data = value as? Data else { throw MonitorKey.Failure.inaccessible }
            return data
        case errSecItemNotFound: return nil
        default: throw MonitorKey.Failure.inaccessible
        }
    }

    private static func write(_ data: Data, _ kind: String, _ id: Data) throws {
        let request = query(kind, id)
        let values = [kSecValueData as String: data] as CFDictionary
        switch SecItemUpdate(request as CFDictionary, values) {
        case errSecSuccess: return
        case errSecItemNotFound:
            let item = request.merging([kSecValueData as String: data,
                                        kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { _, new in new }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw MonitorKey.Failure.inaccessible }
        default: throw MonitorKey.Failure.inaccessible
        }
    }

    static func remember(vin: String, identifier: Data) throws {
        try write(Data(vin.utf8), "profile", identifier)
    }

    static func rememberedVIN(identifier: Data) throws -> String? {
        guard let data = try read("profile", identifier) else { return nil }
        guard let vin = String(data: data, encoding: .utf8),
              vin.range(of: "^[A-HJ-NPR-Z0-9]{17}$", options: .regularExpression) != nil else {
            throw MonitorKey.Failure.inaccessible
        }
        return vin
    }

    static func pressureHistory(for id: Data) throws -> [Wheel: MonitorEvent.Pressure] {
        guard let data = try read("pressure", id) else { return [:] }
        return try JSONDecoder().decode([Wheel: MonitorEvent.Pressure].self, from: data)
    }

    // All app-side reads and writes occur on the main queue. Merge against durable state
    // before replacing the single record, including after temporary Keychain read failures.
    static func savePressures(_ values: [Wheel: MonitorEvent.Pressure], for id: Data, at now: Date) throws {
        var history = try pressureHistory(for: id)
        let original = history
        for (wheel, sample) in values where sample.valid(at: now) && sample.time > (history[wheel]?.time ?? 0) {
            history[wheel] = sample
        }
        if history != original { try write(JSONEncoder().encode(history), "pressure", id) }
    }
}
