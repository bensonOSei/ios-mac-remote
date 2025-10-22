import Foundation
import Network
import Combine

/// Represents a discovered Mac on the network
struct DiscoveredMac: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let hostname: String
    let port: Int
    
    static func == (lhs: DiscoveredMac, rhs: DiscoveredMac) -> Bool {
        return lhs.name == rhs.name && lhs.hostname == rhs.hostname && lhs.port == rhs.port
    }
}

class BonjourBrowser: NSObject, ObservableObject {
    
    @Published var discoveredMacs: [DiscoveredMac] = []
    @Published var isSearching: Bool = false
    
    private var browser: NWBrowser?
    private let serviceType = "_macremote._tcp"
    private var activeResolvers: [NetServiceResolver] = [] // Keep references to prevent deallocation
    private var searchTimeoutTimer: Timer?
    private let searchTimeout: TimeInterval = 12.0
    
    // MARK: - Discovery
    
    func startBrowsing() {
        // Invalidate any previous timeout timer
        searchTimeoutTimer?.invalidate()
        
        print("🔍 Starting Bonjour discovery for service type: \(serviceType)")
        isSearching = true
        
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        
        let browser = NWBrowser(for: .bonjour(type: serviceType, domain: "local."), using: parameters)
        self.browser = browser
        
        browser.stateUpdateHandler = { [weak self] state in
            print("📡 Browser state changed: \(state)")
            switch state {
            case .ready:
                print("✓ Browser ready - actively searching")
            case .failed(let error):
                print("✗ Browser failed: \(error)")
                self?.isSearching = false
            case .cancelled:
                print("⚠️ Browser cancelled")
                self?.isSearching = false
            case .waiting(let error):
                print("⚠️ Browser waiting: \(error)")
            case .setup:
                print("📡 Browser setup")
            @unknown default:
                print("⚠️ Browser unknown state")
            }
        }
        
        browser.browseResultsChangedHandler = { [weak self] results, changes in
            print("📊 Browse results changed - Found \(results.count) result(s)")
            for change in changes {
                switch change {
                case .added(let result):
                    print("➕ Added: \(result.endpoint)")
                case .removed(let result):
                    print("➖ Removed: \(result.endpoint)")
                case .changed(old: let old, new: let new, flags: _):
                    print("🔄 Changed: \(old.endpoint) → \(new.endpoint)")
                @unknown default:
                    break
                }
            }
            self?.handleBrowseResults(results)
        }
        
        browser.start(queue: .main)
        print("✓ Browser started")
        
        // Schedule discovery timeout
        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = Timer.scheduledTimer(withTimeInterval: searchTimeout, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            print("⏱️ Discovery timeout reached (\(self.searchTimeout)s) — stopping browse")
            self.stopBrowsing()
        }
    }
    
    func stopBrowsing() {
        print("⏹️ Stopping discovery")
        browser?.cancel()
        browser = nil
        isSearching = false
        activeResolvers.removeAll()
        
        // Invalidate timeout timer
        searchTimeoutTimer?.invalidate()
        searchTimeoutTimer = nil
    }
    
    // MARK: - Results Handling
    
    private func handleBrowseResults(_ results: Set<NWBrowser.Result>) {
        print("🔍 Processing \(results.count) browse result(s)")
        
        for result in results {
            switch result.endpoint {
            case .service(let name, let type, let domain, let interface):
                print("📱 Found service: \(name) type: \(type) domain: \(domain)")
                // Resolve the service to get hostname and port
                self.resolveService(name: name, type: type, domain: domain) { mac in
                    // Resolution handled in resolveService
                }
            default:
                print("⚠️ Non-service endpoint: \(result.endpoint)")
                break
            }
        }
    }
    
    private func resolveService(name: String, type: String, domain: String, completion: @escaping (DiscoveredMac?) -> Void) {
        let netService = NetService(domain: domain, type: type, name: name)
        
        // Prepare completion handler without capturing resolver
        let onResolved: (String, Int) -> Void = { [weak self] hostname, port in
            guard let self = self else { return }

            let mac = DiscoveredMac(name: name, hostname: hostname, port: port)
            print("✅ Successfully resolved: \(mac.name) at \(mac.hostname):\(mac.port)")

            // Update discoveredMacs on main thread
            DispatchQueue.main.async {
                if !self.discoveredMacs.contains(where: { $0.name == mac.name }) {
                    self.discoveredMacs.append(mac)
                    print("📱 Added to list. Total: \(self.discoveredMacs.count)")
                }
            }

            completion(mac)
        }

        // Create resolver and keep a strong reference
        let resolver = NetServiceResolver(netService: netService, completion: onResolved)

        // Keep a strong reference to the resolver
        activeResolvers.append(resolver)

        // Remove resolver from active list when resolution completes or fails
        // Note: NetServiceResolver will call completion; we can prune inactive resolvers periodically
        resolver.didFinish = { [weak self, weak resolver] in
            DispatchQueue.main.async {
                guard let self = self, let resolver = resolver else { return }
                self.activeResolvers.removeAll { $0 === resolver }
            }
        }

        // Start resolution
        resolver.resolve()
    }
}

// MARK: - NetService Resolver Helper

class NetServiceResolver: NSObject, NetServiceDelegate {
    private let netService: NetService
    private let completion: (String, Int) -> Void
    private var timer: Timer?
    var didFinish: (() -> Void)?
    
    init(netService: NetService, completion: @escaping (String, Int) -> Void) {
        self.netService = netService
        self.completion = completion
        super.init()
    }
    
    func resolve() {
        print("🔄 Resolving service: \(netService.name)")
        netService.delegate = self
        
        // Schedule on current run loop - this is critical for NetService to work
        netService.schedule(in: .current, forMode: .default)
        netService.resolve(withTimeout: 10.0)
        
        // Timeout after 10 seconds
        timer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: false) { [weak self] _ in
            print("⏱️ Resolution timeout for \(self?.netService.name ?? "unknown")")
            self?.netService.stop()
            self?.didFinish?()
        }
    }
    
    func netServiceDidResolveAddress(_ sender: NetService) {
        timer?.invalidate()
        
        print("✓ Service resolved: \(sender.name)")
        if let hostname = sender.hostName, sender.port > 0 {
            print("  → Hostname: \(hostname), Port: \(sender.port)")
            completion(hostname, sender.port)
        } else {
            print("✗ Invalid hostname or port - hostname: \(sender.hostName ?? "nil"), port: \(sender.port)")
        }
        
        sender.remove(from: .current, forMode: .default)
        sender.stop()
        didFinish?()
    }
    
    func netService(_ sender: NetService, didNotResolve errorDict: [String : NSNumber]) {
        timer?.invalidate()
        print("✗ Failed to resolve \(sender.name): \(errorDict)")
        sender.remove(from: .current, forMode: .default)
        sender.stop()
        didFinish?()
    }
}
