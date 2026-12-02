import SwiftUI
import Photos

public struct SettingsView: View {
    @EnvironmentObject var store: FinanceStore
    
    @State private var salaryText: String = ""
    @State private var email2FAToggle: Bool = false
    @State private var isUpdating2FA: Bool = false
    @State private var isAwaiting2FAConfirmation: Bool = false
    @State private var confirm2FACode: String = ""
    @State private var securityMessage: String? = nil
    @State private var securityIsError: Bool = false
    @State private var showingDeleteConfirm = false
    @State private var isDeletingAccount = false
    
    public var body: some View {
        NavigationStack {
            Form {
                // MARK: - Cuenta y Seguridad
                Section(
                    header: Text("Cuenta y Seguridad"),
                    footer: Text("Si activas la verificación en 2 pasos, primero confirmaremos que recibes el código de 8 dígitos en tu correo antes de habilitarlo.")
                ) {
                    HStack {
                        Text("Usuario")
                        Spacer()
                        Text(store.authUserEmail ?? "Sesión local")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Toggle("Verificación en 2 Pasos por Correo", isOn: $email2FAToggle)
                        .disabled(isUpdating2FA || isAwaiting2FAConfirmation || store.authUserId == nil)
                        .onChange(of: email2FAToggle) { newValue in
                            if newValue == true && !store.isEmail2FAEnabled && !isAwaiting2FAConfirmation {
                                startEmail2FAConfirmation()
                            } else if newValue == false && store.isEmail2FAEnabled {
                                disableEmail2FA()
                            }
                        }
                    
                    if isAwaiting2FAConfirmation, let email = store.authUserEmail {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Ingresa el código de 8 dígitos enviado a \(email) para confirmar:")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            
                            TextField("00000000", text: $confirm2FACode)
                                .keyboardType(.numberPad)
                                .textFieldStyle(.roundedBorder)
                            
                            HStack(spacing: 12) {
                                Button("Confirmar y Activar") {
                                    verifyAndEnableEmail2FA(email: email)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.indigo)
                                .disabled(confirm2FACode.trimmingCharacters(in: .whitespaces).count < 8 || isUpdating2FA)
                                
                                Button("Cancelar", role: .cancel) {
                                    isAwaiting2FAConfirmation = false
                                    confirm2FACode = ""
                                    email2FAToggle = false
                                    securityMessage = nil
                                }
                                .disabled(isUpdating2FA)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    
                    if let msg = securityMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundColor(securityIsError ? .red : .green)
                    }
                }
                
                // MARK: - Perfil de Cuenta
                Section(header: Text("Perfil de Cuenta")) {
                    TextField("Tu nombre o alias", text: $store.profile.displayName)
                    
                    if store.profile.entityType == .business {
                        HStack {
                            Text("Empresa")
                            Spacer()
                            Text(store.profile.companyName.isEmpty ? "Empresa" : store.profile.companyName)
                                .foregroundColor(.secondary)
                        }
                        HStack {
                            Text("Tu Rol")
                            Spacer()
                            Text(store.profile.companyRole.rawValue)
                                .fontWeight(.semibold)
                                .foregroundColor(.indigo)
                        }
                        if store.profile.companyRole.canManageTeam {
                            NavigationLink(destination: CompanyTeamView()) {
                                Label("Equipo y Roles de Empresa", systemImage: "person.3.fill")
                                    .foregroundColor(.indigo)
                            }
                        }
                    } else {
                        Picker("Enfoque Financiero", selection: $store.profile.individualFocus) {
                            ForEach(IndividualFocus.allCases) { focus in
                                Text(focus.rawValue).tag(focus)
                            }
                        }
                        
                        if store.profile.individualFocus == .fixedSalary {
                            HStack {
                                Text("Sueldo Mensual")
                                Spacer()
                                TextField("0.00", text: $salaryText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 110)
                                    .onChange(of: salaryText) { val in
                                        store.profile.monthlyFixedSalary = Double(val.replacingOccurrences(of: ",", with: ".")) ?? 0.0
                                    }
                                
                                Picker("", selection: $store.profile.salaryCurrency) {
                                    ForEach(CurrencyCode.allCases) { curr in
                                        Text(curr.rawValue).tag(curr)
                                    }
                                }
                                .labelsHidden()
                            }
                            
                            Stepper("Día de pago: \(store.profile.salaryPayDay)", value: $store.profile.salaryPayDay, in: 1...31)
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Reserva sugerida:")
                                    Spacer()
                                    Text("\(Int(store.profile.reservePercentTarget))%")
                                        .fontWeight(.bold)
                                        .foregroundColor(.indigo)
                                }
                                Slider(value: $store.profile.reservePercentTarget, in: 10...40, step: 5)
                                    .tint(.indigo)
                            }
                        }
                    }
                }
                
                // MARK: - Auto-Detección de Capturas (Sin gastar batería)
                Section(
                    header: Text("Auto-Detección de Capturas y Comprobantes"),
                    footer: Text("Al abrir FinFlow AI dentro de la ventana configurada tras tomar una captura o foto de boleta (Yape, BCP, Interbank o recibo físico), la app la detecta sola y abre la confirmación de 1 toque sin consumir batería en segundo plano.")
                ) {
                    Toggle("Activar Auto-Detección", isOn: $store.profile.autoCapture.isEnabled)
                        .onChange(of: store.profile.autoCapture.isEnabled) { enabled in
                            if enabled && store.photoAuthorizationStatus == .notDetermined {
                                store.requestPhotoAuthorization()
                            }
                        }
                    
                    Picker("Ventana de Tiempo", selection: $store.profile.autoCapture.detectionWindowMinutes) {
                        Text("1 minuto").tag(1)
                        Text("2 minutos (Recomendado)").tag(2)
                        Text("5 minutos").tag(5)
                        Text("10 minutos").tag(10)
                    }
                    
                    HStack {
                        Text("Permiso de Fotos")
                        Spacer()
                        Text(photoPermissionLabel)
                            .font(.caption)
                            .foregroundColor(photoPermissionAuthorized ? .green : .orange)
                    }
                    
                    Button(photoPermissionAuthorized ? "Probar Detección Ahora" : "Autorizar Acceso a Fotos") {
                        if photoPermissionAuthorized {
                            store.checkRecentScreenshots(forceManualScan: true)
                        } else {
                            store.requestPhotoAuthorization()
                        }
                    }
                }
                
                // MARK: - Centro de Control, Share Sheet y Atajos
                Section(header: Text("Registro Ultra Rápido en iOS")) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Centro de Control (iOS 18+)")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("Desliza desde arriba a la derecha → + → añade 'Registro Rápido FinFlow' o 'Escanear / PDF'.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    } icon: {
                        Image(systemName: "switch.2")
                            .foregroundColor(.indigo)
                    }
                    
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Compartir desde Bancos o PDF")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("En Yape, BCP, Interbank o Archivos toca Compartir → FinFlow AI para guardar en 1 toque.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    } icon: {
                        Image(systemName: "square.and.arrow.up.on.square")
                            .foregroundColor(.blue)
                    }
                }
                
                // MARK: - Moneda Base
                Section(header: Text("Moneda Base Contable")) {
                    Picker("Moneda Principal", selection: $store.baseCurrency) {
                        ForEach(CurrencyCode.allCases) { curr in
                            Text("\(curr.flag) \(curr.name) (\(curr.rawValue))").tag(curr)
                        }
                    }
                    .pickerStyle(.menu)
                    
                    Text("Todas las operaciones en monedas extranjeras se convierten y consolidan a esta moneda.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                // MARK: - Cotizaciones Oficiales y en Vivo
                Section(header: Text("Cotizaciones Oficiales y en Vivo")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Dólar SUNAT (Oficial)")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("Compra: S/ \(String(format: "%.3f", store.sunatUSDBuy)) | Venta: S/ \(String(format: "%.3f", store.sunatUSDSell))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Image(systemName: "building.columns.fill")
                            .foregroundColor(.indigo)
                    }
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Dólar Mercado / Paralelo")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                            Text("Compra: S/ \(String(format: "%.3f", store.marketUSDBuy)) | Venta: S/ \(String(format: "%.3f", store.marketUSDSell))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .foregroundColor(.green)
                    }
                    
                    Button(action: {
                        Task {
                            await store.refreshExchangeRates()
                        }
                    }) {
                        HStack {
                            if store.isFetchingRates {
                                ProgressView()
                                    .padding(.trailing, 4)
                            }
                            Text(store.isFetchingRates ? "Consultando API en vivo..." : "Actualizar Tasas de Cambio Ahora")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Spacer()
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(store.isFetchingRates)
                    
                    if let fetchErr = store.ratesFetchError {
                        Label(fetchErr, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(.orange)
                    } else if let successMsg = store.ratesFetchSuccessMessage {
                        Label(successMsg, systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }
                
                // MARK: - Tabla de Divisas Globales
                Section(header: Text("Tasas Referenciales")) {
                    ForEach(CurrencyCode.allCases.filter { $0 != store.baseCurrency }) { curr in
                        let rate = store.exchangeRate(from: curr, to: store.baseCurrency)
                        HStack {
                            Text("\(curr.flag) 1 \(curr.rawValue)")
                                .fontWeight(.medium)
                            Spacer()
                            Text("≈ \(store.baseCurrency.symbol) \(String(format: "%.4f", rate))")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // MARK: - Acerca de
                Section(header: Text("Acerca de FinFlow AI")) {
                    HStack {
                        Text("Versión App")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.7.0")
                            .foregroundColor(.secondary)
                    }
                }
                
                // MARK: - Sesión y Eliminación de Cuenta
                Section {
                    Button("Cerrar Sesión", role: .destructive) {
                        store.signOut()
                    }
                    
                    Button(role: .destructive, action: { showingDeleteConfirm = true }) {
                        if isDeletingAccount {
                            ProgressView()
                        } else {
                            Text("Eliminar mis datos")
                        }
                    }
                    .disabled(isDeletingAccount)
                }
            }
            .navigationTitle("Configuración")
            .onAppear {
                store.refreshPhotoAuthorizationStatus()
                email2FAToggle = store.isEmail2FAEnabled
                Task {
                    await store.refreshEmail2FAStatus()
                    await MainActor.run {
                        email2FAToggle = store.isEmail2FAEnabled
                    }
                }
                if store.profile.monthlyFixedSalary > 0 {
                    salaryText = String(format: "%.2f", store.profile.monthlyFixedSalary)
                }
            }
            .alert("¿Estás seguro?", isPresented: $showingDeleteConfirm) {
                Button("Cancelar", role: .cancel) {}
                Button("Eliminar mis datos", role: .destructive) {
                    isDeletingAccount = true
                    Task {
                        do {
                            try await store.deleteCurrentAccountData()
                        } catch {
                            await MainActor.run {
                                securityMessage = error.localizedDescription
                                securityIsError = true
                            }
                        }
                        await MainActor.run { isDeletingAccount = false }
                    }
                }
            } message: {
                Text("Esta acción no se puede deshacer: eliminará todos tus datos guardados y cerrará tu sesión. Si deseas conservar tus datos, solo cierra sesión.")
            }
        }
    }
    
    private var photoPermissionAuthorized: Bool {
        store.photoAuthorizationStatus == .authorized || store.photoAuthorizationStatus == .limited
    }
    
    private var photoPermissionLabel: String {
        switch store.photoAuthorizationStatus {
        case .authorized: return "Autorizado"
        case .limited: return "Acceso limitado"
        case .denied, .restricted: return "Denegado (Ajustes iOS)"
        case .notDetermined: return "Pendiente"
        @unknown default: return "Desconocido"
        }
    }
    
    private func startEmail2FAConfirmation() {
        guard let email = store.authUserEmail, !email.isEmpty else {
            email2FAToggle = false
            return
        }
        isUpdating2FA = true
        securityMessage = nil
        Task {
            do {
                try await store.sendEmail2FACode(email: email)
                await MainActor.run {
                    isAwaiting2FAConfirmation = true
                    confirm2FACode = ""
                    securityMessage = "Código enviado a \(email). Revisa tu correo."
                    securityIsError = false
                }
            } catch {
                await MainActor.run {
                    email2FAToggle = false
                    isAwaiting2FAConfirmation = false
                    securityMessage = error.localizedDescription
                    securityIsError = true
                }
            }
            await MainActor.run { isUpdating2FA = false }
        }
    }
    
    private func verifyAndEnableEmail2FA(email: String) {
        isUpdating2FA = true
        securityMessage = nil
        Task {
            do {
                try await store.verifyEmail2FA(email: email, code: confirm2FACode)
                try await store.setEmail2FAEnabled(true)
                await MainActor.run {
                    isAwaiting2FAConfirmation = false
                    confirm2FACode = ""
                    email2FAToggle = true
                    securityMessage = "2FA por correo verificado y activado."
                    securityIsError = false
                }
            } catch {
                await MainActor.run {
                    securityMessage = error.localizedDescription
                    securityIsError = true
                }
            }
            await MainActor.run { isUpdating2FA = false }
        }
    }
    
    private func disableEmail2FA() {
        isUpdating2FA = true
        securityMessage = nil
        Task {
            do {
                try await store.setEmail2FAEnabled(false)
                await MainActor.run {
                    securityMessage = "2FA por correo desactivado."
                    securityIsError = false
                }
            } catch {
                await MainActor.run {
                    email2FAToggle = store.isEmail2FAEnabled
                    securityMessage = error.localizedDescription
                    securityIsError = true
                }
            }
            await MainActor.run { isUpdating2FA = false }
        }
    }
}
