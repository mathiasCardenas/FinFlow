import SwiftUI
import Photos

public struct SettingsView: View {
    @EnvironmentObject var store: FinanceStore
    @StateObject private var converter = CurrencyConverterService.shared
    @ObservedObject private var detector = ScreenshotAutoDetectorService.shared
    @ObservedObject private var auth = SupabaseService.shared
    
    @State private var salaryText: String = ""
    @State private var mfaEnrollment: MFAEnrollmentResult? = nil
    @State private var mfaError: String? = nil
    @State private var showingDeleteConfirm = false
    @State private var isDeletingAccount = false
    
    public var body: some View {
        NavigationStack {
            Form {
                // MARK: - Cuenta y Seguridad (Supabase / 2FA)
                Section(header: Text("Cuenta y Seguridad")) {
                    HStack {
                        Text("Usuario")
                        Spacer()
                        Text(auth.currentEmail ?? "Sesión local")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Button("Configurar Doble Autenticación (2FA)") {
                        Task {
                            do {
                                let res = try await auth.enrollTOTP()
                                await MainActor.run { self.mfaEnrollment = res }
                            } catch {
                                await MainActor.run { self.mfaError = error.localizedDescription }
                            }
                        }
                    }
                    
                    if let mfa = mfaEnrollment {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Secreto TOTP (Google/Apple Authenticator):")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Text(mfa.totpSecret)
                                .font(.caption)
                                .fontWeight(.bold)
                                .textSelection(.enabled)
                        }
                    }
                    
                    if let err = mfaError {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                    
                    Button("Cerrar Sesión", role: .destructive) {
                        auth.signOut()
                    }
                    
                    Button(role: .destructive, action: { showingDeleteConfirm = true }) {
                        if isDeletingAccount {
                            ProgressView()
                        } else {
                            Text("Eliminar mis datos y cerrar sesión")
                        }
                    }
                    .disabled(isDeletingAccount)
                }
                
                // MARK: - Perfil de Cuenta
                Section(header: Text("Perfil de Cuenta")) {
                    TextField("Tu nombre o alias", text: $store.profile.displayName)
                    
                    if store.profile.entityType == .business {
                        TextField("Nombre de la empresa", text: $store.profile.companyName)
                        Picker("Rol en el equipo", selection: $store.profile.companyRole) {
                            ForEach(CompanyRole.allCases) { role in
                                Text(role.rawValue).tag(role)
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
                    
                    Button("Cambiar Tipo de Cuenta (Individual / Empresa)") {
                        store.resetOnboarding()
                    }
                    .foregroundColor(.indigo)
                }
                
                // MARK: - Auto-Detección de Capturas (Sin gastar batería)
                Section(
                    header: Text("Auto-Detección de Capturas y Comprobantes"),
                    footer: Text("Al abrir FinFlow AI dentro de la ventana configurada tras tomar una captura (Yape, BCP, Interbank o boleta), la app la detecta sola y abre la confirmación de 1 toque sin consumir batería en segundo plano.")
                ) {
                    Toggle("Activar Auto-Detección", isOn: $store.profile.autoCapture.isEnabled)
                        .onChange(of: store.profile.autoCapture.isEnabled) { enabled in
                            if enabled && detector.authorizationStatus == .notDetermined {
                                detector.requestAuthorization { _ in }
                            }
                        }
                    
                    Picker("Ventana de Tiempo", selection: $store.profile.autoCapture.detectionWindowMinutes) {
                        Text("1 minuto").tag(1)
                        Text("2 minutos (Recomendado)").tag(2)
                        Text("5 minutos").tag(5)
                        Text("10 minutos").tag(10)
                    }
                    
                    Toggle("Solo Capturas de Pantalla", isOn: $store.profile.autoCapture.screenshotsOnly)
                    
                    HStack {
                        Text("Permiso de Fotos")
                        Spacer()
                        Text(photoPermissionLabel)
                            .font(.caption)
                            .foregroundColor(photoPermissionAuthorized ? .green : .orange)
                    }
                    
                    Button(photoPermissionAuthorized ? "Probar Detección Ahora" : "Autorizar Acceso a Fotos") {
                        if photoPermissionAuthorized {
                            detector.checkRecentScreenshots(
                                settings: store.profile.autoCapture,
                                processedAssetIDs: Set(store.processedAssetIDs),
                                existingAssetIDs: Set(store.transactions.compactMap { $0.sourceAssetID }),
                                forceManualScan: true
                            )
                        } else {
                            detector.requestAuthorization { _ in }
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
                            Text("Compra: S/ \(String(format: "%.3f", converter.sunatUSDBuy)) | Venta: S/ \(String(format: "%.3f", converter.sunatUSDSell))")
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
                            Text("Compra: S/ \(String(format: "%.3f", converter.marketUSDBuy)) | Venta: S/ \(String(format: "%.3f", converter.marketUSDSell))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundColor(.green)
                    }
                    
                    Button(action: {
                        Task {
                            await converter.fetchLiveRates()
                        }
                    }) {
                        HStack {
                            if converter.isFetchingLive {
                                ProgressView()
                                    .padding(.trailing, 4)
                            }
                            Text(converter.isFetchingLive ? "Consultando API en vivo..." : "Actualizar Tasas de Cambio Ahora")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Spacer()
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(converter.isFetchingLive)
                    
                    if let fetchErr = converter.lastFetchError {
                        Text(fetchErr)
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
                
                // MARK: - Tabla de Divisas Globales
                Section(header: Text("Tasas Referenciales")) {
                    ForEach(CurrencyCode.allCases.filter { $0 != store.baseCurrency }) { curr in
                        let rate = converter.getExchangeRate(from: curr, to: store.baseCurrency)
                        HStack {
                            Text("\(curr.flag) 1 \(curr.rawValue)")
                                .fontWeight(.medium)
                            Spacer()
                            Text("≈ \(store.baseCurrency.symbol) \(String(format: "%.4f", rate))")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                // MARK: - Datos y Almacenamiento
                Section(header: Text("Almacenamiento Local (Persistencia)")) {
                    HStack {
                        Image(systemName: "internaldrive.fill")
                            .foregroundColor(.green)
                        Text("Base de Datos Local")
                        Spacer()
                        Text("Activa (Guardado Permanente)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                // MARK: - Acerca de
                Section(header: Text("Acerca de FinFlow AI")) {
                    HStack {
                        Text("Versión App")
                        Spacer()
                        Text("2.4.0")
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Text("Sincronización")
                        Spacer()
                        Text(auth.lastSyncDate != nil ? "En la nube (Activa)" : "Local + Nube")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Configuración")
            .onAppear {
                detector.refreshAuthorizationStatus()
                if store.profile.monthlyFixedSalary > 0 {
                    salaryText = String(format: "%.2f", store.profile.monthlyFixedSalary)
                }
            }
            .alert("Eliminar Datos de la Cuenta", isPresented: $showingDeleteConfirm) {
                Button("Cancelar", role: .cancel) {}
                Button("Eliminar Todo", role: .destructive) {
                    isDeletingAccount = true
                    Task {
                        do {
                            try await store.deleteCurrentAccountData()
                        } catch {
                            await MainActor.run { mfaError = error.localizedDescription }
                        }
                        await MainActor.run { isDeletingAccount = false }
                    }
                }
            } message: {
                Text("Se borrarán tu perfil y movimientos guardados en la nube y en este dispositivo, y se cerrará tu sesión.")
            }
        }
    }
    
    private var photoPermissionAuthorized: Bool {
        detector.authorizationStatus == .authorized || detector.authorizationStatus == .limited
    }
    
    private var photoPermissionLabel: String {
        switch detector.authorizationStatus {
        case .authorized: return "Autorizado"
        case .limited: return "Acceso limitado"
        case .denied, .restricted: return "Denegado (Ajustes iOS)"
        case .notDetermined: return "Pendiente"
        @unknown default: return "Desconocido"
        }
    }
}
