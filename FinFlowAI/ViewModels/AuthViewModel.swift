import Foundation
import Combine

@MainActor
public final class AuthViewModel: ObservableObject {
    @Published public var isSignUp: Bool = false
    @Published public var email: String = ""
    @Published public var password: String = ""
    @Published public var confirmPassword: String = ""
    @Published public var otpCode: String = ""
    @Published public var isLoading: Bool = false
    @Published public var errorMessage: String? = nil
    @Published public var infoMessage: String? = nil
    @Published public private(set) var pendingEmail2FA: String? = nil
    
    private let authService: SupabaseService
    private var cancellables: Set<AnyCancellable> = []
    
    public init(authService: SupabaseService = .shared) {
        self.authService = authService
        self.pendingEmail2FA = authService.pendingEmail2FA
        
        authService.$pendingEmail2FA
            .receive(on: RunLoop.main)
            .assign(to: &$pendingEmail2FA)
    }
    
    public var canSubmit: Bool {
        let validEmail = email.contains("@") && email.contains(".")
        if isSignUp {
            return validEmail && password.count >= 8 && password == confirmPassword
        }
        return validEmail && !password.isEmpty
    }
    
    public var passwordValidationHint: String? {
        guard isSignUp else { return nil }
        if !password.isEmpty && password.count < 8 {
            return "La contraseña debe tener al menos 8 caracteres."
        }
        if !confirmPassword.isEmpty && password != confirmPassword {
            return "Las contraseñas no coinciden."
        }
        return nil
    }
    
    public func submitCredentials() {
        errorMessage = nil
        infoMessage = nil
        isLoading = true
        Task {
            do {
                if isSignUp {
                    try await authService.signUp(email: email, password: password)
                } else {
                    try await authService.signIn(email: email, password: password)
                }
            } catch AuthError.email2FARequired {
                self.otpCode = ""
                self.infoMessage = "Código enviado. Revisa tu bandeja de entrada o spam."
            } catch {
                self.errorMessage = error.localizedDescription
            }
            self.isLoading = false
        }
    }
    
    public func submitEmailOTP(email: String) {
        errorMessage = nil
        infoMessage = nil
        isLoading = true
        Task {
            do {
                try await authService.verifyEmailOTP(email: email, code: otpCode)
            } catch {
                self.errorMessage = error.localizedDescription
            }
            self.isLoading = false
        }
    }
    
    public func resendEmailOTP(email: String) {
        errorMessage = nil
        infoMessage = nil
        isLoading = true
        Task {
            do {
                try await authService.sendEmailOTP(email: email)
                self.infoMessage = "Nuevo código enviado a \(email)."
            } catch {
                self.errorMessage = error.localizedDescription
            }
            self.isLoading = false
        }
    }
    
    public func cancel2FA() {
        otpCode = ""
        errorMessage = nil
        infoMessage = nil
        authService.signOut()
    }
}
