import Foundation
import LocalAuthentication

class BiometricAuthManager {
    
    enum BiometricType {
        case none
        case touchID
        case faceID
    }
    
    // MARK: - Biometric Availability
    
    static func biometricType() -> BiometricType {
        let context = LAContext()
        var error: NSError?
        
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .none
        }
        
        switch context.biometryType {
        case .faceID:
            return .faceID
        case .touchID:
            return .touchID
        case .none:
            return .none
        @unknown default:
            return .none
        }
    }
    
    static func isBiometricAvailable() -> Bool {
        return biometricType() != .none
    }
    
    // MARK: - Authentication
    
    static func authenticate(reason: String, completion: @escaping (Result<Bool, Error>) -> Void) {
        let context = LAContext()
        var error: NSError?
        
        // Check if biometric authentication is available
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            if let error = error {
                completion(.failure(error))
            } else {
                completion(.failure(BiometricError.notAvailable))
            }
            return
        }
        
        // Perform authentication
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, authError in
            DispatchQueue.main.async {
                if success {
                    completion(.success(true))
                } else if let error = authError {
                    completion(.failure(error))
                } else {
                    completion(.failure(BiometricError.failed))
                }
            }
        }
    }
    
    // MARK: - Convenience Methods
    
    static func authenticateForSensitiveAction(actionName: String, completion: @escaping (Bool) -> Void) {
        let reason = "Authenticate to \(actionName)"
        
        authenticate(reason: reason) { result in
            switch result {
            case .success:
                print("✓ Biometric authentication successful")
                completion(true)
            case .failure(let error):
                print("✗ Biometric authentication failed: \(error.localizedDescription)")
                completion(false)
            }
        }
    }
}

// MARK: - Errors

enum BiometricError: LocalizedError {
    case notAvailable
    case failed
    
    var errorDescription: String? {
        switch self {
        case .notAvailable:
            return "Biometric authentication is not available on this device"
        case .failed:
            return "Biometric authentication failed"
        }
    }
}
