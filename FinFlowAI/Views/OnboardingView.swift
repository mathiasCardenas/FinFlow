import SwiftUI

public struct OnboardingView: View {
    @EnvironmentObject var store: FinanceStore
    
    @State private var step: Int = 0
    @State private var selectedEntity: AccountEntityType = .individual
    @State private var selectedFocus: IndividualFocus = .freelancer
    @State private var companyName: String = ""
    @State private var joinCompanyMode: Bool = false
    @State private var companyInviteCodeInput: String = ""
    @State private var selectedCompanyRole: CompanyRole = .admin
    @State private var isSubmittingOnboarding: Bool = false
    @State private var onboardingError: String? = nil
    @State private var displayName: String = ""
    @State private var baseCurrency: CurrencyCode = .pen
    @State private var fixedSalaryString: String = ""
    @State private var salaryCurrency: CurrencyCode = .usd
    @State private var salaryPayDay: Int = 30
    @State private var reservePercent: Double = 20.0
    @State private var enableAutoCapture: Bool = true
    
    public init() {}
    
    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(step + 1), total: 3.0)
                    .tint(.indigo)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if step == 0 {
                            entityStepView
                        } else if step == 1 {
                            if selectedEntity == .individual {
                                individualFocusStepView
                            } else {
                                companySetupStepView
                            }
                        } else {
                            configurationStepView
                        }
                    }
                    .padding(24)
                }
                
                HStack(spacing: 12) {
                    if step > 0 {
                        Button(action: { withAnimation { step -= 1 } }) {
                            Text("Atrás")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color(UIColor.secondarySystemBackground))
                                .foregroundColor(.primary)
                                .cornerRadius(14)
                        }
                    }
                    
                    Button(action: handleContinue) {
                        HStack {
                            if isSubmittingOnboarding {
                                ProgressView().tint(.white)
                            }
                            Text(step < 2 ? "Continuar" : "Comenzar")
                                .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(canProceed && !isSubmittingOnboarding ? Color.indigo : Color.gray.opacity(0.35))
                        .foregroundColor(.white)
                        .cornerRadius(14)
                    }
                    .disabled(!canProceed || isSubmittingOnboarding)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(Color(UIColor.systemBackground))
            }
            .navigationBarHidden(true)
        }
    }
    
    private var canProceed: Bool {
        if step == 1 && selectedEntity == .business {
            if joinCompanyMode {
                return !companyInviteCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            return !companyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }
    
    // MARK: - Paso 1: Persona Individual vs Empresa
    private var entityStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("FINFLOW AI")
                    .font(.caption)
                    .fontWeight(.black)
                    .foregroundColor(.indigo)
                
                Text("¿Cómo usarás tu cuenta?")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Text("Personalizamos tu control financiero, alertas y registro rápido según tu forma de trabajar.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            VStack(spacing: 14) {
                ForEach(AccountEntityType.allCases) { entity in
                    Button(action: {
                        withAnimation(.spring(response: 0.3)) {
                            selectedEntity = entity
                        }
                    }) {
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(selectedEntity == entity ? Color.indigo : Color.indigo.opacity(0.12))
                                    .frame(width: 52, height: 52)
                                Image(systemName: entity.iconName)
                                    .font(.title2)
                                    .foregroundColor(selectedEntity == entity ? .white : .indigo)
                            }
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entity.rawValue)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(entity.subtitle)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            
                            Spacer()
                            
                            Image(systemName: selectedEntity == entity ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundColor(selectedEntity == entity ? .indigo : .secondary.opacity(0.4))
                        }
                        .padding(16)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(18)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(selectedEntity == entity ? Color.indigo : Color.clear, lineWidth: 2)
                        )
                    }
                }
            }
        }
    }
    
    // MARK: - Paso 2A: Enfoque Individual
    private var individualFocusStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("PERFIL INDIVIDUAL")
                    .font(.caption)
                    .fontWeight(.black)
                    .foregroundColor(.indigo)
                
                Text("¿Cuál es tu enfoque hoy?")
                    .font(.title)
                    .fontWeight(.bold)
                
                Text("Elige la opción que mejor describe tus ingresos para adaptar tu panel y tus metas.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            VStack(spacing: 14) {
                ForEach(IndividualFocus.allCases) { focus in
                    Button(action: {
                        withAnimation(.spring(response: 0.3)) {
                            selectedFocus = focus
                        }
                    }) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(selectedFocus == focus ? Color.indigo : Color.indigo.opacity(0.12))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: focus.iconName)
                                        .foregroundColor(selectedFocus == focus ? .white : .indigo)
                                }
                                
                                Text(focus.rawValue)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                
                                Spacer()
                                
                                Image(systemName: selectedFocus == focus ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundColor(selectedFocus == focus ? .indigo : .secondary.opacity(0.4))
                            }
                            
                            Text(focus.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(16)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(18)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(selectedFocus == focus ? Color.indigo : Color.clear, lineWidth: 2)
                        )
                    }
                }
            }
        }
    }
    
    // MARK: - Paso 2B: Configuración Empresa y Rol
    private var companySetupStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("PERFIL EMPRESA")
                    .font(.caption)
                    .fontWeight(.black)
                    .foregroundColor(.indigo)
                
                Text("Configura tu empresa")
                    .font(.title)
                    .fontWeight(.bold)
                
                Text("Organiza los movimientos del negocio con permisos por rol sincronizados en la nube.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            Picker("Modo de empresa", selection: $joinCompanyMode) {
                Text("Crear Empresa").tag(false)
                Text("Tengo Código").tag(true)
            }
            .pickerStyle(.segmented)
            
            if joinCompanyMode {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Código de invitación de tu empresa")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("Ej. FF-84K2A", text: $companyInviteCodeInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .padding(12)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(12)
                }
                
                Text("Tu rol (Subjefe o Trabajador) se asignará automáticamente según la invitación de tu jefe.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nombre de la empresa o negocio")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("Ej. Estudio Nova SAC", text: $companyName)
                        .padding(12)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(12)
                }
                
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color.indigo.opacity(0.15))
                                .frame(width: 44, height: 44)
                            Image(systemName: CompanyRole.admin.iconName)
                                .foregroundColor(.indigo)
                        }
                        
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Cuenta Principal: \(CompanyRole.admin.rawValue)")
                                .font(.subheadline)
                                .fontWeight(.bold)
                            Text("Como creador tendrás acceso total y un código para invitar a tus subjefes y trabajadores.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(14)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(14)
                }
            }
        }
    }
    
    // MARK: - Paso 3: Configuración Inicial
    private var configurationStepView: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("AJUSTES INICIALES")
                    .font(.caption)
                    .fontWeight(.black)
                    .foregroundColor(.indigo)
                
                Text("Tu punto de partida")
                    .font(.title)
                    .fontWeight(.bold)
            }
            
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("¿Cómo te llamamos? (opcional)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("Ej. Carlos, Ana...", text: $displayName)
                        .padding(12)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(12)
                }
                
                HStack {
                    Text("Moneda Base Contable")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Spacer()
                    Picker("Moneda Base", selection: $baseCurrency) {
                        ForEach(CurrencyCode.allCases) { curr in
                            Text("\(curr.flag) \(curr.rawValue)").tag(curr)
                        }
                    }
                }
                .padding(12)
                .background(Color(UIColor.secondarySystemGroupedBackground))
                .cornerRadius(12)
                
                if selectedEntity == .individual {
                    if selectedFocus == .fixedSalary {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Sueldo Fijo Mensual (Local o Extranjero)")
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.indigo)
                            
                            HStack {
                                TextField("Monto mensual (ej. 2500)", text: $fixedSalaryString)
                                    .keyboardType(.decimalPad)
                                    .font(.headline)
                                
                                Picker("Moneda Sueldo", selection: $salaryCurrency) {
                                    ForEach(CurrencyCode.allCases) { curr in
                                        Text("\(curr.flag) \(curr.rawValue)").tag(curr)
                                    }
                                }
                            }
                            
                            Stepper("Día de pago al mes: \(salaryPayDay)", value: $salaryPayDay, in: 1...31)
                                .font(.subheadline)
                        }
                        .padding(14)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(14)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Reserva sugerida para meses lentos:")
                                    .font(.subheadline)
                                Spacer()
                                Text("\(Int(reservePercent))%")
                                    .font(.headline)
                                    .foregroundColor(.indigo)
                            }
                            Slider(value: $reservePercent, in: 10...40, step: 5)
                                .tint(.indigo)
                            Text("Te mostraremos cuánto apartar de cada ingreso.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(14)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(14)
                    }
                }
                
                Toggle(isOn: $enableAutoCapture) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Auto-Detectar Comprobantes (2 min)")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        Text("Si tomas captura de un pago o recibo (Yape, BCP, Interbank) y vuelves a la app en 2 minutos, lo prepara listo para confirmar.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(14)
                .background(Color(UIColor.secondarySystemGroupedBackground))
                .cornerRadius(14)
                
                if let err = onboardingError {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
        }
    }
    
    private func handleContinue() {
        if step < 2 {
            withAnimation { step += 1 }
            return
        }
        
        let salaryVal = Double(fixedSalaryString.replacingOccurrences(of: ",", with: ".")) ?? 0.0
        if enableAutoCapture {
            store.requestPhotoAuthorization()
        }
        
        if selectedEntity == .business {
            onboardingError = nil
            isSubmittingOnboarding = true
            Task {
                do {
                    if joinCompanyMode {
                        try await store.joinCompanyAndCompleteOnboarding(
                            memberDisplayName: displayName,
                            inviteCode: companyInviteCodeInput,
                            baseCurrency: baseCurrency,
                            autoCaptureEnabled: enableAutoCapture
                        )
                    } else {
                        try await store.createCompanyAndCompleteOnboarding(
                            ownerDisplayName: displayName,
                            companyName: companyName,
                            baseCurrency: baseCurrency,
                            autoCaptureEnabled: enableAutoCapture
                        )
                    }
                } catch {
                    await MainActor.run {
                        self.onboardingError = error.localizedDescription
                    }
                }
                await MainActor.run {
                    self.isSubmittingOnboarding = false
                }
            }
        } else {
            store.completeOnboarding(
                name: displayName,
                entityType: selectedEntity,
                focus: selectedFocus,
                baseCurrency: baseCurrency,
                monthlyFixedSalary: salaryVal,
                salaryCurrency: salaryCurrency,
                salaryPayDay: salaryPayDay,
                reservePercentTarget: reservePercent,
                autoCaptureEnabled: enableAutoCapture
            )
        }
    }
}
