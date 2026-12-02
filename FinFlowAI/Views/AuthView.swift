import SwiftUI

public struct AuthView: View {
    @StateObject private var viewModel = AuthViewModel()
    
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
                        
                        Text(viewModel.pendingEmail2FA != nil
                             ? "Verificación en dos pasos (2FA)"
                             : (viewModel.isSignUp ? "Crea tu cuenta segura" : "Inicia sesión en tu cuenta"))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    }
                    .padding(.top, 24)
                    
                    if let pendingEmail = viewModel.pendingEmail2FA {
                        email2FAVerificationCard(email: pendingEmail)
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
            Picker("Modo", selection: $viewModel.isSignUp) {
                Text("Iniciar Sesión").tag(false)
                Text("Crear Cuenta").tag(true)
            }
            .pickerStyle(.segmented)
            
            VStack(alignment: .leading, spacing: 6) {
                Text("Correo electrónico")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("tu@correo.com", text: $viewModel.email)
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
                SecureField("Mínimo 8 caracteres", text: $viewModel.password)
                    .padding(12)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(12)
            }
            
            if viewModel.isSignUp {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Confirmar contraseña")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    SecureField("Repite tu contraseña", text: $viewModel.confirmPassword)
                        .padding(12)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(12)
                }
            }
            
            if let hint = viewModel.passwordValidationHint {
                Text(hint)
                    .font(.caption)
                    .foregroundColor(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            if let err = viewModel.errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            
            Button(action: { viewModel.submitCredentials() }) {
                HStack {
                    if viewModel.isLoading {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(viewModel.isSignUp ? "Crear Cuenta" : "Entrar")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(viewModel.canSubmit ? Color.indigo : Color.gray.opacity(0.35))
                .foregroundColor(.white)
                .cornerRadius(14)
            }
            .disabled(!viewModel.canSubmit || viewModel.isLoading)
            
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
    
    private func email2FAVerificationCard(email: String) -> some View {
        VStack(spacing: 16) {
            Text("Enviamos un código de verificación a **\(email)**. Ingresa el código de 8 dígitos que llegó a tu correo.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            TextField("00000000", text: $viewModel.otpCode)
                .keyboardType(.numberPad)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .padding(14)
                .background(Color(UIColor.secondarySystemGroupedBackground))
                .cornerRadius(14)
            
            if let info = viewModel.infoMessage {
                Text(info)
                    .font(.caption)
                    .foregroundColor(.green)
            }
            
            if let err = viewModel.errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            
            Button(action: { viewModel.submitEmailOTP(email: email) }) {
                HStack {
                    if viewModel.isLoading {
                        ProgressView().tint(.white)
                    }
                    Text("Verificar Código")
                        .fontWeight(.bold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(viewModel.otpCode.trimmingCharacters(in: .whitespaces).count >= 8 ? Color.indigo : Color.gray.opacity(0.35))
                .foregroundColor(.white)
                .cornerRadius(14)
            }
            .disabled(viewModel.otpCode.trimmingCharacters(in: .whitespaces).count < 8 || viewModel.isLoading)
            
            Button("Reenviar código al correo") {
                viewModel.resendEmailOTP(email: email)
            }
            .font(.subheadline)
            .foregroundColor(.indigo)
            .disabled(viewModel.isLoading)
            
            Button("Cancelar e iniciar con otra cuenta") {
                viewModel.cancel2FA()
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
    }
}
