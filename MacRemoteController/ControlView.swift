import SwiftUI

struct ControlView: View {
    let mac: DiscoveredMac
    @ObservedObject var networkClient: NetworkClient
    
    @State private var showingAppList = false
    @State private var showingAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var isProcessing = false
    @State private var isScreenLocked = false
    
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Header
                    VStack(spacing: 8) {
                        Image(systemName: "laptopcomputer")
                            .font(.system(size: 50))
                            .foregroundColor(.blue)
                        
                        Text(mac.name)
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("Connected")
                            .font(.subheadline)
                            .foregroundColor(.green)
                    }
                    .padding(.vertical)
                    
                    // Actions Section
                    VStack(spacing: 15) {
                        Text("Quick Actions")
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                        
                        // Quit App Button
                        ActionButton(
                            title: "Quit App",
                            icon: "xmark.app",
                            color: .orange
                        ) {
                            showingAppList = true
                        }
                        
                        // Lock Screen Toggle (On = Unlocked, Off = Locked)
                        HStack {
                            Image(systemName: "lock.fill")
                                .font(.title3)
                                .frame(width: 30)
                                .foregroundColor(.blue)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Lock Screen")
                                    .font(.headline)
                                Text(isScreenLocked ? "Locked" : "Unlocked")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Toggle("", isOn: Binding(
                                get: { !isScreenLocked },
                                set: { newValue in
                                    if newValue == false {
                                        // User turned the toggle off -> Lock the screen
                                        performAction(name: "lock screen", requiresAuth: true) {
                                            networkClient.lockScreen { result in
                                                handleResponse(result, successMessage: "Screen locked")
                                                if case .success(let response) = result, response.isSuccess {
                                                    isScreenLocked = true
                                                } else {
                                                    // Revert to previous state on failure
                                                    isScreenLocked = false
                                                }
                                            }
                                        }
                                    } else {
                                        // Attempting to unlock is not supported; revert
                                        showAlert(title: "Not Supported", message: "Unlocking the screen remotely is not supported.")
                                    }
                                }
                            ))
                            .labelsHidden()
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(12)
                        
                        // Sleep Mac Button
                        ActionButton(
                            title: "Sleep Mac",
                            icon: "moon.fill",
                            color: .purple,
                            requiresAuth: true
                        ) {
                            performAction(name: "put Mac to sleep", requiresAuth: true) {
                                networkClient.sleepMac { result in
                                    handleResponse(result, successMessage: "Mac is sleeping")
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                    
                    Spacer(minLength: 20)
                }
                .padding(.vertical)
            }
            .navigationTitle("Control Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingAppList) {
                AppListView(networkClient: networkClient) { result in
                    handleResponse(result, successMessage: "App quit")
                }
            }
            .alert(alertTitle, isPresented: $showingAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(alertMessage)
            }
            .disabled(isProcessing)
            .overlay {
                if isProcessing {
                    ZStack {
                        Color.black.opacity(0.3)
                            .ignoresSafeArea()
                        
                        ProgressView()
                            .scaleEffect(1.5)
                            .tint(.white)
                    }
                }
            }
        }
        .onAppear {
            refreshLockState()
        }
    }
    
    // MARK: - Action Handling
    
    private func performAction(name: String, requiresAuth: Bool = false, action: @escaping () -> Void) {
        isProcessing = true
        
        if requiresAuth && BiometricAuthManager.isBiometricAvailable() {
            BiometricAuthManager.authenticateForSensitiveAction(actionName: name) { success in
                if success {
                    action()
                } else {
                    isProcessing = false
                    showAlert(title: "Authentication Failed", message: "Face ID authentication was not successful")
                }
            }
        } else {
            action()
        }
    }
    
    private func handleResponse(_ result: Result<CommandResponse, Error>, successMessage: String) {
        isProcessing = false
        
        switch result {
        case .success(let response):
            if response.isSuccess {
                showAlert(title: "Success", message: successMessage)
            } else {
                showAlert(title: "Error", message: response.message)
            }
        case .failure(let error):
            showAlert(title: "Error", message: error.localizedDescription)
        }
    }
    
    private func showAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showingAlert = true
    }
    
    private func refreshLockState() {
        networkClient.getStatus { result in
            switch result {
            case .success(let response):
                if let data = response.data,
                   let lockedAny = data["isLocked"]?.value as? Bool {
                    isScreenLocked = lockedAny
                }
            case .failure:
                // Leave state unchanged on failure
                break
            }
        }
    }
}

// MARK: - Action Button

struct ActionButton: View {
    let title: String
    let icon: String
    let color: Color
    var requiresAuth: Bool = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .font(.title3)
                    .frame(width: 30)
                
                Text(title)
                    .font(.headline)
                
                Spacer()
                
                if requiresAuth {
                    Image(systemName: "faceid")
                        .foregroundColor(.secondary)
                }
                
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(color.opacity(0.1))
            .foregroundColor(color)
            .cornerRadius(12)
        }
    }
}

// MARK: - Preview

struct ControlView_Previews: PreviewProvider {
    static var previews: some View {
        ControlView(
            mac: DiscoveredMac(name: "MacBook Pro", hostname: "localhost", port: 8888),
            networkClient: NetworkClient()
        )
    }
}
