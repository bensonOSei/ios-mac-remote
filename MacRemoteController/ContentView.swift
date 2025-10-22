import SwiftUI

struct ContentView: View {
    @StateObject private var bonjourBrowser = BonjourBrowser()
    @StateObject private var networkClient = NetworkClient()
    @State private var selectedMac: DiscoveredMac?
    @State private var showingControlView = false
    @State private var showPairingToast = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                if bonjourBrowser.isSearching {
                    ProgressView("Searching for Macs...")
                        .padding()
                }
                
                if networkClient.isConnected && networkClient.isPairingPending {
                    HStack(spacing: 8) {
                        ProgressView()
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Waiting for pairing…")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("Approve the connection on your Mac to continue.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color.yellow.opacity(0.15))
                    .cornerRadius(12)
                    .padding(.horizontal)
                }
                
                if bonjourBrowser.discoveredMacs.isEmpty && !bonjourBrowser.isSearching {
                    VStack(spacing: 15) {
                        Image(systemName: "laptopcomputer.trianglebadge.exclamationmark")
                            .font(.system(size: 60))
                            .foregroundColor(.gray)
                        
                        Text("No Macs Found")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("Make sure your Mac is on the same Wi-Fi network and Mac Remote Control is running.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        Button(action: {
                            bonjourBrowser.startBrowsing()
                        }) {
                            Label("Search Again", systemImage: "arrow.clockwise")
                                .font(.headline)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.top)
                    }
                    .padding()
                } else {
                    List(bonjourBrowser.discoveredMacs) { mac in
                        MacRow(mac: mac, isConnected: networkClient.isConnected && selectedMac?.id == mac.id)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                connectToMac(mac)
                            }
                    }
                }
                
                if networkClient.isConnected, let mac = selectedMac {
                    VStack {
                        HStack {
                            Image(systemName: networkClient.isPairingPending ? "hourglass.circle.fill" : "checkmark.circle.fill")
                                .foregroundColor(networkClient.isPairingPending ? .yellow : .green)
                            Text(networkClient.isPairingPending ? "Pending pairing with \(mac.name)" : "Connected to \(mac.name)")
                                .font(.subheadline)
                        }
                        .padding(.vertical, 8)

                        Button(action: {
                            showingControlView = true
                        }) {
                            Label("Open Controls", systemImage: "command")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.horizontal)
                        .disabled(networkClient.isPairingPending)
                    }
                }
            }
            .navigationTitle("Mac Remote Control")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        if bonjourBrowser.isSearching {
                            bonjourBrowser.stopBrowsing()
                        } else {
                            bonjourBrowser.startBrowsing()
                        }
                    }) {
                        Image(systemName: bonjourBrowser.isSearching ? "stop.circle" : "arrow.clockwise.circle")
                    }
                }
            }
            .onAppear {
                bonjourBrowser.startBrowsing()
            }
            .onChange(of: networkClient.pairingJustSucceeded) { _, newValue in
                if newValue {
                    showPairingToast = true
                    // Auto-dismiss after 2 seconds and clear the flag
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        showPairingToast = false
                        networkClient.pairingJustSucceeded = false
                    }
                }
            }
            .sheet(isPresented: $showingControlView) {
                if let mac = selectedMac {
                    ControlView(mac: mac, networkClient: networkClient)
                }
            }
            .overlay(alignment: .top) {
                if showPairingToast {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                        Text("Paired successfully")
                            .font(.subheadline)
                            .foregroundColor(.primary)
                            .padding(.vertical, 8)
                    }
                    .padding(.horizontal, 12)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                    .shadow(radius: 4)
                    .padding(.top, 12)
                }
            }
        }
    }
    
    private func connectToMac(_ mac: DiscoveredMac) {
        selectedMac = mac
        networkClient.connect(to: mac)
        
        // Test connection with ping
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            networkClient.ping { result in
                switch result {
                case .success(let response):
                    print("✓ Ping successful: \(response.message)")
                case .failure(let error):
                    print("✗ Ping failed: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - Mac Row View

struct MacRow: View {
    let mac: DiscoveredMac
    let isConnected: Bool
    
    var body: some View {
        HStack {
            Image(systemName: "laptopcomputer")
                .font(.title2)
                .foregroundColor(.blue)
                .frame(width: 40)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(mac.name)
                    .font(.headline)
                
                Text("\(mac.hostname):\(mac.port)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            if isConnected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            } else {
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
