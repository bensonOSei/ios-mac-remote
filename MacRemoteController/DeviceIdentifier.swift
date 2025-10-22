import Foundation
import UIKit

class DeviceIdentifier {
    
    static let shared = DeviceIdentifier()
    
    private let deviceIdKey = "com.macremote.deviceId"
    private var cachedDeviceId: String?
    
    private init() {}
    
    /// Get the unique device ID for this iPhone
    func getDeviceId() -> String {
        // Return cached value if available
        if let cached = cachedDeviceId {
            return cached
        }
        
        // Try to load from UserDefaults
        if let saved = UserDefaults.standard.string(forKey: deviceIdKey) {
            cachedDeviceId = saved
            return saved
        }
        
        // Generate new UUID and save
        let newId = UUID().uuidString
        UserDefaults.standard.set(newId, forKey: deviceIdKey)
        cachedDeviceId = newId
        
        print("✓ Generated new device ID: \(newId)")
        return newId
    }
    
    /// Get a friendly device name (e.g., "Benson's iPhone")
    func getDeviceName() -> String {
        // Get device name from system (e.g., "Benson's iPhone")
        return UIDevice.current.name
    }
    
    /// Reset device ID (for testing or if user wants to unpair)
    func resetDeviceId() {
        UserDefaults.standard.removeObject(forKey: deviceIdKey)
        cachedDeviceId = nil
        print("✓ Device ID reset")
    }
}
