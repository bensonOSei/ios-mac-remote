import SwiftUI

struct AppListView: View {
    @ObservedObject var networkClient: NetworkClient
    let onAppQuit: (Result<CommandResponse, Error>) -> Void
    
    @State private var apps: [RunningApp] = []
    @State private var isLoading = true
    @State private var searchText = ""
    @State private var showingConfirmation = false
    @State private var selectedApp: RunningApp?
    
    @Environment(\.dismiss) var dismiss
    
    var filteredApps: [RunningApp] {
        if searchText.isEmpty {
            return apps
        } else {
            return apps.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
    }
    
    var body: some View {
        NavigationView {
            Group {
                if isLoading {
                    ProgressView("Loading apps...")
                } else if apps.isEmpty {
                    VStack(spacing: 15) {
                        Image(systemName: "app.badge.checkmark")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                        
                        Text("No Running Apps")
                            .font(.title3)
                            .fontWeight(.semibold)
                        
                        Text("No applications are currently running on your Mac.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    List {
                        ForEach(filteredApps) { app in
                            AppRow(app: app)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedApp = app
                                    showingConfirmation = true
                                }
                        }
                    }
                    .searchable(text: $searchText, prompt: "Search apps")
                }
            }
            .navigationTitle("Running Apps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: loadApps) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(isLoading)
                }
            }
            .onAppear {
                loadApps()
            }
            .alert("Quit App?", isPresented: $showingConfirmation, presenting: selectedApp) { app in
                Button("Cancel", role: .cancel) { }
                Button("Quit", role: .destructive) {
                    quitApp(app)
                }
            } message: { app in
                Text("Are you sure you want to quit \(app.name)?")
            }
        }
    }
    
    // MARK: - Actions
    
    private func loadApps() {
        isLoading = true
        
        networkClient.getRunningApps { result in
            DispatchQueue.main.async {
                isLoading = false
                
                switch result {
                case .success(let loadedApps):
                    apps = loadedApps.sorted { $0.name < $1.name }
                    print("✓ Loaded \(apps.count) apps")
                case .failure(let error):
                    print("✗ Failed to load apps: \(error.localizedDescription)")
                }
            }
        }
    }
    
    private func quitApp(_ app: RunningApp) {
        networkClient.quitApp(bundleId: app.bundleId) { result in
            DispatchQueue.main.async {
                onAppQuit(result)
                
                if case .success = result {
                    // Remove app from list
                    apps.removeAll { $0.bundleId == app.bundleId }
                    
                    // Dismiss if successful
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        if apps.isEmpty {
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - App Row

struct AppRow: View {
    let app: RunningApp
    
    var body: some View {
        HStack {
            Image(systemName: "app.fill")
                .font(.title3)
                .foregroundColor(.blue)
                .frame(width: 30)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name)
                    .font(.headline)
                
                Text(app.bundleId)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Preview

struct AppListView_Previews: PreviewProvider {
    static var previews: some View {
        AppListView(networkClient: NetworkClient()) { _ in }
    }
}//
//  AppListView.swift
//  MacRemoteController
//
//  Created by fido-benson on 22/10/2025.
//

