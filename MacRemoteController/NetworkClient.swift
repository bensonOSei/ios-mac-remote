import Foundation
import Network
import Combine

@MainActor
class NetworkClient: ObservableObject {
    
    @Published var isConnected: Bool = false
    @Published var isAuthorized: Bool = false
    @Published var isPairingPending: Bool = false
    @Published var lastResponse: CommandResponse?
    @Published var errorMessage: String?
    @Published var pairingJustSucceeded: Bool = false
    
    private var connection: NWConnection?
    private let password: String
    
    init(password: String = "remote123") {
        self.password = password
    }
    
    // MARK: - Connection Management
    
    func connect(to mac: DiscoveredMac) {
        disconnect() // Close any existing connection
        
        print("🔌 Connecting to \(mac.name) at \(mac.hostname):\(mac.port)...")
        
        let host = NWEndpoint.Host(mac.hostname)
        let port = NWEndpoint.Port(integerLiteral: UInt16(mac.port))
        
        connection = NWConnection(host: host, port: port, using: .tcp)
        
        connection?.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .ready:
                    print("✓ Connected to Mac")
                    self?.isConnected = true
                    self?.isAuthorized = false
                    self?.isPairingPending = false
                    self?.pairingJustSucceeded = false
                    self?.errorMessage = nil
                case .failed(let error):
                    print("✗ Connection failed: \(error)")
                    self?.isConnected = false
                    self?.isAuthorized = false
                    self?.isPairingPending = false
                    self?.pairingJustSucceeded = false
                    self?.errorMessage = "Connection failed: \(error.localizedDescription)"
                case .cancelled:
                    print("⚠️ Connection cancelled")
                    self?.isConnected = false
                    self?.isAuthorized = false
                    self?.isPairingPending = false
                    self?.pairingJustSucceeded = false
                default:
                    break
                }
            }
        }
        
        connection?.start(queue: .main)
    }
    
    func disconnect() {
        connection?.cancel()
        connection = nil
        isConnected = false
        isAuthorized = false
        isPairingPending = false
        pairingJustSucceeded = false
        print("🔌 Disconnected")
    }
    
    // MARK: - Command Sending
    
    func sendCommand(action: String, params: [String: String]? = nil, completion: @escaping (Result<CommandResponse, Error>) -> Void) {
        guard isConnected else {
            completion(.failure(NetworkError.notConnected))
            return
        }
        
        if !isAuthorized {
            isPairingPending = true
        }
        
        let deviceId = DeviceIdentifier.shared.getDeviceId()
        let deviceName = DeviceIdentifier.shared.getDeviceName()
        
        let command = Command(
            action: action,
            params: params,
            auth: password,
            deviceId: deviceId,
            deviceName: deviceName
        )
        
        do {
            let jsonData = try JSONEncoder().encode(command)
            
            connection?.send(content: jsonData, completion: .contentProcessed { [weak self] error in
                if let error = error {
                    print("✗ Send error: \(error)")
                    completion(.failure(error))
                    return
                }
                
                print("📤 Sent command: \(action)")
                
                // Wait for response
                self?.receiveResponse(completion: completion)
            })
        } catch {
            print("✗ Failed to encode command: \(error)")
            completion(.failure(error))
        }
    }
    
    private func receiveResponse(completion: @escaping (Result<CommandResponse, Error>) -> Void) {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
            
            if let error = error {
                print("✗ Receive error: \(error)")
                completion(.failure(error))
                return
            }
            
            guard let data = data, !data.isEmpty else {
                completion(.failure(NetworkError.noData))
                return
            }
            
            do {
                let response = try JSONDecoder().decode(CommandResponse.self, from: data)
                print("📥 Received response: \(response.status.rawValue)")
                
                DispatchQueue.main.async {
                    self.lastResponse = response
                    switch response.status {
                    case .success:
                        if self.isAuthorized == false {
                            self.pairingJustSucceeded = true
                        }
                        self.isAuthorized = true
                        self.isPairingPending = false
                    case .unauthorized:
                        self.isAuthorized = false
                        self.isPairingPending = true
                    case .error:
                        // Do not change authorization state on generic errors
                        break
                    }
                    completion(.success(response))
                }
            } catch {
                print("✗ Failed to decode response: \(error)")
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - Convenience Methods
    
    func ping(completion: @escaping (Result<CommandResponse, Error>) -> Void) {
        sendCommand(action: "ping", completion: completion)
    }
    
    func quitApp(bundleId: String, completion: @escaping (Result<CommandResponse, Error>) -> Void) {
        sendCommand(action: "quit_app", params: ["bundleId": bundleId], completion: completion)
    }
    
    func sleepMac(completion: @escaping (Result<CommandResponse, Error>) -> Void) {
        sendCommand(action: "sleep", completion: completion)
    }
    
    func lockScreen(completion: @escaping (Result<CommandResponse, Error>) -> Void) {
        sendCommand(action: "lock", completion: completion)
    }
    
    func getRunningApps(completion: @escaping (Result<[RunningApp], Error>) -> Void) {
        sendCommand(action: "get_apps") { result in
            switch result {
            case .success(let response):
                guard let data = response.data,
                      let appsData = data["apps"]?.value as? [[String: String]] else {
                    completion(.failure(NetworkError.invalidData))
                    return
                }
                
                let apps = appsData.compactMap { dict -> RunningApp? in
                    guard let name = dict["name"],
                          let bundleId = dict["bundleId"] else {
                        return nil
                    }
                    return RunningApp(name: name, bundleId: bundleId)
                }
                
                completion(.success(apps))
                
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    func getStatus(completion: @escaping (Result<CommandResponse, Error>) -> Void) {
        sendCommand(action: "get_status", completion: completion)
    }
}

// MARK: - Errors

enum NetworkError: LocalizedError {
    case notConnected
    case noData
    case invalidData
    
    var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Not connected to Mac"
        case .noData:
            return "No data received"
        case .invalidData:
            return "Invalid data format"
        }
    }
}

