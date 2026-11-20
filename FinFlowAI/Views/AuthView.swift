import SwiftUI

public struct AuthView: View {
    @ObservedObject private var auth = SupabaseService.shared
    
    @State private var isSignUp: Bool = false
    @State private var email: String = ""
    @State private var password: String = ""
    @State private var confirmPassword: String = ""
    @State private var mfaCode: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    
    public init() {}
    
    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 20)
                                .fill(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 72, height: 72)
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.system(size: 32, weight: .bold))
                                .foregroundColor(.white)
                        }
                        
                        Text("FinFlow AI")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        
                        Text(auth.pendingMFAFactorId != nil
                             ? "Verificación en dos pasos (2FA)"
                             : (isSignUp ? "Crea tu cuenta segura" : "Inicia sesión en tu cuenta"))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    }
                    .padding(.top, 24)
                    
                    if let factorId = auth.pendingMFAFactorId {
                        mfaVerificationCard(factorId: factorId)
                    } else {
                        credentialsCard
                    }
                }
                .padding(24)
            }
            .navigationBarHidden(true)
        }
    }
    
    private var credentialsCard: some View {
        VStack(spacing: 16) {
            Picker("Modo", selection: $isSignUp) {
                Text("Iniciar Sesión").tag(false)
                Text("Crear Cuenta").tag(true)
            }
            .pickerStyle(.segmented)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Correo electrónico")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("tu@correo.com", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(12)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Contraseña")
                    .font(.caption)
                    .foregroundColor(.secondary)
                SecureField("Mínimo 8 caracteres", text: $password)
                    .padding(12)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(12)
            }
            
            if isSignUp {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Confirmar contraseña")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    SecureField("Repite tu contraseña", text: $confirmPassword)
                        .padding(12)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(12)
                }
            }
            
            if let err = errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            Button(action: submitCredentials) {
                HStack {
                    if isLoading {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(isSignUp ? "Crear Cuenta" : "Entrar")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(canSubmit ? Color.indigo : Color.gray.opacity(0.35))
                .foregroundColor(.white)
                .cornerRadius(14)
            }
            .disabled(!canSubmit || isLoading)
            
            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .foregroundColor(.green)
                    .font(.caption)
                Text("Sesión cifrada en Keychain • JWT de corta duración")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 4)
        }
    }
    
    private func mfaVerificationCard(factorId: String) -> some View {
        VStack(spacing: 16) {
            Text("Ingresa el código de 6 dígitos de tu app autenticadora.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            TextField("000000", text: $mfaCode)
                .keyboardType(.numberPad)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .padding(14)
                .background(Color(UIColor.secondarySystemGroupedBackground))
                .cornerRadius(14)
            
            if let err = errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            
            Button(action: { submitMFA(factorId: factorId) }) {
                Text("Verificar 2FA")
                    .fontWeight(.bold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(mfaCode.count >= 6 ? Color.indigo : Color.gray.opacity(0.35))
                    .foregroundColor(.white)
                    .cornerRadius(14)
            }
            .disabled(mfaCode.count < 6 || isLoading)
            
            Button("Cancelar e iniciar con otra cuenta") {
                auth.signOut()
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
    }
    
    private var canSubmit: Bool {
        let validEmail = email.contains("@") && email.contains(".")
        if isSignUp {
            return validEmail && password.count >= 6 && password == confirmPassword
        }
        return validEmail && !password.isEmpty
    }
    
    private func submitCredentials() {
        errorMessage = nil
        isLoading = true
        Task {
            do {
                if isSignUp {
                    try await auth.signUp(email: email, password: password)
                } else {
                    try await auth.signIn(email: email, password: password)
                }
            } catch AuthError.mfaRequired {
                // La vista cambia automáticamente al modo 2FA
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
            await MainActor.run { self.isLoading = false }
        }
    }
    
    private func submitMFA(factorId: String) {
        errorMessage = nil
        isLoading = true
        Task {
            do {
                try await auth.verifyMFA(factorId: factorId, code: mfaCode)
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
            await MainActor.run { self.isLoading = false }
        }
    }
}
