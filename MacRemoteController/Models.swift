import Foundation

// MARK: - Command Structure

/// Represents a command to send from iPhone to Mac
struct Command: Codable, Sendable {
    let action: String
    let params: [String: String]?
    let auth: String
    let deviceId: String  // Unique identifier for the iPhone
    let deviceName: String  // Friendly name (e.g., "Benson's iPhone")
    
    init(action: String, params: [String: String]? = nil, auth: String, deviceId: String, deviceName: String) {
        self.action = action
        self.params = params
        self.auth = auth
        self.deviceId = deviceId
        self.deviceName = deviceName
    }
}

// MARK: - Response Structure

/// Represents a response from Mac
struct CommandResponse: Codable, Sendable {
    let status: ResponseStatus
    let message: String
    let data: [String: AnyCodable]?
    let timestamp: TimeInterval
    
    enum ResponseStatus: String, Codable, Sendable {
        case success
        case error
        case unauthorized
    }
    
    var isSuccess: Bool {
        return status == .success
    }
}

// MARK: - AnyCodable Helper

struct AnyCodable: Codable, @unchecked Sendable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dictionary = try? container.decode([String: AnyCodable].self) {
            value = dictionary.mapValues { $0.value }
        } else {
            value = NSNull()
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch value {
        case let bool as Bool:
            try container.encode(bool)
        case let int as Int:
            try container.encode(int)
        case let double as Double:
            try container.encode(double)
        case let string as String:
            try container.encode(string)
        case let array as [Any]:
            try container.encode(array.map { AnyCodable($0) })
        case let dictionary as [String: Any]:
            try container.encode(dictionary.mapValues { AnyCodable($0) })
        default:
            try container.encodeNil()
        }
    }
}

// MARK: - App Data Models

/// Represents a running app on the Mac
struct RunningApp: Identifiable, Codable, Sendable {
    let id = UUID()
    let name: String
    let bundleId: String
    
    enum CodingKeys: String, CodingKey {
        case name
        case bundleId
    }
}
