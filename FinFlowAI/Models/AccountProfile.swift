import Foundation

public enum AccountEntityType: String, CaseIterable, Codable, Identifiable {
    case individual = "Persona Individual"
    case business = "Empresa"
    
    public var id: String { rawValue }
    
    public var subtitle: String {
        switch self {
        case .individual:
            return "Freelancers, trabajadores independientes o remotos"
        case .business:
            return "Empresas, equipos y control compartido por roles"
        }
    }
    
    public var iconName: String {
        switch self {
        case .individual: return "person.fill"
        case .business: return "building.2.fill"
        }
    }
}

public enum IndividualFocus: String, CaseIterable, Codable, Identifiable {
    case freelancer = "Freelancer / Proyectos"
    case fixedSalary = "Sueldo Fijo / Independiente"
    
    public var id: String { rawValue }
    
    public var shortTitle: String {
        switch self {
        case .freelancer: return "Freelancer"
        case .fixedSalary: return "Sueldo Fijo"
        }
    }
    
    public var description: String {
        switch self {
        case .freelancer:
            return "Ingresos variables o por proyecto (apps, sistemas, consultoría). Controla cuánto ganas y reserva para meses lentos."
        case .fixedSalary:
            return "Sueldo fijo mensual en moneda local o extranjera. Descubre cuánto gastas realmente y cuánto te sobra cada mes."
        }
    }
    
    public var iconName: String {
        switch self {
        case .freelancer: return "laptopcomputer.and.iphone"
        case .fixedSalary: return "banknote.fill"
        }
    }
}

public enum CompanyRole: String, CaseIterable, Codable, Identifiable {
    case admin = "Jefe / Administrador"
    case supervisor = "Subjefe / Supervisor"
    case worker = "Trabajador"
    
    public var id: String { rawValue }
    
    public var description: String {
        switch self {
        case .admin:
            return "Acceso total: reportes, balances globales, equipo, presupuestos y movimientos."
        case .supervisor:
            return "Acceso intermedio: gestión de gastos, cuentas por pagar/cobrar y revisión del equipo."
        case .worker:
            return "Acceso operativo: registro rápido de boletas, ingresos y gastos diarios."
        }
    }
    
    public var iconName: String {
        switch self {
        case .admin: return "crown.fill"
        case .supervisor: return "person.badge.shield.checkmark.fill"
        case .worker: return "person.crop.circle.badge.plus"
        }
    }
    
    public var canViewAnalyticsAndBudgets: Bool {
        self != .worker
    }
    
    public var canDeleteTransactions: Bool {
        self != .worker
    }
    
    public var canManageTeam: Bool {
        self != .worker
    }
    
    public var isAdmin: Bool {
        self == .admin
    }
}

public struct QuickPreset: Identifiable, Codable, Hashable {
    public var id: UUID
    public var title: String
    public var amount: Double
    public var currency: CurrencyCode
    public var type: TransactionType
    public var categoryName: String
    
    public init(
        id: UUID = UUID(),
        title: String,
        amount: Double,
        currency: CurrencyCode,
        type: TransactionType,
        categoryName: String
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.currency = currency
        self.type = type
        self.categoryName = categoryName
    }
    
    public static func defaults(for currency: CurrencyCode, focus: IndividualFocus) -> [QuickPreset] {
        switch focus {
        case .freelancer:
            return [
                QuickPreset(title: "Venta Rápida", amount: 25.0, currency: currency, type: .income, categoryName: "Ventas Diarias"),
                QuickPreset(title: "Suscripción App", amount: 9.99, currency: .usd, type: .income, categoryName: "Proyectos Freelance"),
                QuickPreset(title: "Café / Almuerzo", amount: 18.0, currency: currency, type: .expense, categoryName: "Alimentación & Delivery"),
                QuickPreset(title: "Movilidad / Taxi", amount: 15.0, currency: currency, type: .expense, categoryName: "Transporte & Movilidad")
            ]
        case .fixedSalary:
            return [
                QuickPreset(title: "Almuerzo / Menú", amount: 16.0, currency: currency, type: .expense, categoryName: "Alimentación & Delivery"),
                QuickPreset(title: "Transporte / Uber", amount: 12.0, currency: currency, type: .expense, categoryName: "Transporte & Movilidad"),
                QuickPreset(title: "Café / Snack", amount: 10.0, currency: currency, type: .expense, categoryName: "Alimentación & Delivery"),
                QuickPreset(title: "Ingreso Extra", amount: 50.0, currency: currency, type: .income, categoryName: "Ventas Diarias")
            ]
        }
    }
}

public struct AutoCaptureSettings: Codable, Equatable {
    public var isEnabled: Bool
    public var detectionWindowMinutes: Int
    public var screenshotsOnly: Bool
    
    public init(
        isEnabled: Bool = true,
        detectionWindowMinutes: Int = 2,
        screenshotsOnly: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.detectionWindowMinutes = detectionWindowMinutes
        self.screenshotsOnly = screenshotsOnly
    }
}

public struct UserProfile: Codable, Equatable {
    public var hasCompletedOnboarding: Bool
    public var displayName: String
    public var entityType: AccountEntityType
    public var individualFocus: IndividualFocus
    public var companyId: String?
    public var companyName: String
    public var companyInviteCode: String?
    public var companyRole: CompanyRole
    public var monthlyFixedSalary: Double
    public var salaryCurrency: CurrencyCode
    public var salaryPayDay: Int
    public var reservePercentTarget: Double
    public var autoCapture: AutoCaptureSettings
    public var quickPresets: [QuickPreset]
    
    public init(
        hasCompletedOnboarding: Bool = false,
        displayName: String = "",
        entityType: AccountEntityType = .individual,
        individualFocus: IndividualFocus = .freelancer,
        companyId: String? = nil,
        companyName: String = "",
        companyInviteCode: String? = nil,
        companyRole: CompanyRole = .admin,
        monthlyFixedSalary: Double = 0.0,
        salaryCurrency: CurrencyCode = .usd,
        salaryPayDay: Int = 30,
        reservePercentTarget: Double = 20.0,
        autoCapture: AutoCaptureSettings = AutoCaptureSettings(),
        quickPresets: [QuickPreset] = QuickPreset.defaults(for: .pen, focus: .freelancer)
    ) {
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.displayName = displayName
        self.entityType = entityType
        self.individualFocus = individualFocus
        self.companyId = companyId
        self.companyName = companyName
        self.companyInviteCode = companyInviteCode
        self.companyRole = companyRole
        self.monthlyFixedSalary = monthlyFixedSalary
        self.salaryCurrency = salaryCurrency
        self.salaryPayDay = salaryPayDay
        self.reservePercentTarget = reservePercentTarget
        self.autoCapture = autoCapture
        self.quickPresets = quickPresets
    }
    
    private enum CodingKeys: String, CodingKey {
        case hasCompletedOnboarding, displayName, entityType, individualFocus
        case companyId, companyName, companyInviteCode, companyRole
        case monthlyFixedSalary, salaryCurrency
        case salaryPayDay, reservePercentTarget, autoCapture, quickPresets
    }
    
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        entityType = try c.decodeIfPresent(AccountEntityType.self, forKey: .entityType) ?? .individual
        individualFocus = try c.decodeIfPresent(IndividualFocus.self, forKey: .individualFocus) ?? .freelancer
        companyId = try c.decodeIfPresent(String.self, forKey: .companyId)
        companyName = try c.decodeIfPresent(String.self, forKey: .companyName) ?? ""
        companyInviteCode = try c.decodeIfPresent(String.self, forKey: .companyInviteCode)
        companyRole = try c.decodeIfPresent(CompanyRole.self, forKey: .companyRole) ?? .admin
        monthlyFixedSalary = try c.decodeIfPresent(Double.self, forKey: .monthlyFixedSalary) ?? 0.0
        salaryCurrency = try c.decodeIfPresent(CurrencyCode.self, forKey: .salaryCurrency) ?? .usd
        salaryPayDay = try c.decodeIfPresent(Int.self, forKey: .salaryPayDay) ?? 30
        reservePercentTarget = try c.decodeIfPresent(Double.self, forKey: .reservePercentTarget) ?? 20.0
        autoCapture = try c.decodeIfPresent(AutoCaptureSettings.self, forKey: .autoCapture) ?? AutoCaptureSettings()
        quickPresets = try c.decodeIfPresent([QuickPreset].self, forKey: .quickPresets) ?? QuickPreset.defaults(for: .pen, focus: .freelancer)
    }
}
