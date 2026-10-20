import Foundation
import SwiftUI
import Combine

public class FinanceStore: ObservableObject {
    @Published public var baseCurrency: CurrencyCode = .pen {
        didSet {
            recalculateAllTransactions()
            if displayCurrencyOverride == nil {
                displayCurrency = baseCurrency
            }
            persist()
        }
    }
    
    @Published public var displayCurrency: CurrencyCode = .pen
    @Published public var displayCurrencyOverride: CurrencyCode? = nil
    
    @Published public var profile: UserProfile = UserProfile() {
        didSet {
            persist()
            syncProfileToCloudIfNeeded()
        }
    }
    
    @Published public var transactions: [TransactionItem] = [] {
        didSet { persist() }
    }
    @Published public var categories: [FinancialCategory] = FinancialCategory.defaultCategories
    @Published public var budgets: [CategoryBudget] = [] {
        didSet { persist() }
    }
    @Published public var pendingInvoices: [PendingInvoice] = [] {
        didSet { persist() }
    }
    @Published public var processedAssetIDs: [String] = [] {
        didSet { persist() }
    }
    
    private var isBootstrapping = true
    public private(set) var currentUserId: String? = nil
    
    public init() {
        let auth = SupabaseService.shared
        switchUser(userId: auth.currentUserId, email: auth.currentEmail)
    }
    
    public func switchUser(userId: String?, email: String?) {
        isBootstrapping = true
        self.currentUserId = userId
        
        if let stored = PersistenceService.shared.load(userId: userId) {
            self.baseCurrency = stored.baseCurrency
            self.displayCurrency = stored.baseCurrency
            self.transactions = stored.transactions.sorted { $0.date > $1.date }
            self.budgets = stored.budgets
            self.pendingInvoices = stored.pendingInvoices
            self.profile = stored.profile ?? UserProfile(hasCompletedOnboarding: false)
            self.processedAssetIDs = stored.processedAssetIDs ?? []
        } else {
            self.baseCurrency = .pen
            self.displayCurrency = .pen
            self.transactions = []
            self.budgets = []
            self.pendingInvoices = []
            self.processedAssetIDs = []
            
            let isDemoAccount = (email?.lowercased() == SupabaseService.demoEmail) || (userId == "demo_user_finflow")
            if isDemoAccount {
                let demoProfile = UserProfile(
                    hasCompletedOnboarding: true,
                    displayName: "Demo Freelancer",
                    entityType: .individual,
                    individualFocus: .freelancer,
                    reservePercentTarget: 20.0
                )
                self.profile = demoProfile
                seedSampleData(for: demoProfile)
            } else {
                // Toda cuenta nueva empieza 100% desde cero
                self.profile = UserProfile(hasCompletedOnboarding: false)
            }
        }
        
        isBootstrapping = false
        persist()
        ingestSharedQueue()
        syncWidgetSnapshot()
        refreshFromCloud(email: email)
    }
    
    public func refreshFromCloud(email: String? = SupabaseService.shared.currentEmail) {
        guard SupabaseConfig.isConfigured,
              let uid = currentUserId,
              !uid.isEmpty,
              !uid.hasPrefix("local_"),
              SupabaseService.shared.isAuthenticated else { return }
        
        Task {
            await MainActor.run { SupabaseService.shared.isSyncing = true }
            defer { Task { @MainActor in SupabaseService.shared.isSyncing = false } }
            
            do {
                let remoteProfile = try await SupabaseService.shared.fetchProfile(userId: uid)
                let remoteTransactions = try await SupabaseService.shared.fetchTransactions(userId: uid)
                let isDemo = (email?.lowercased() == SupabaseService.demoEmail)
                
                await MainActor.run {
                    self.isBootstrapping = true
                    if let rp = remoteProfile {
                        self.baseCurrency = rp.baseCurrency
                        self.displayCurrency = rp.baseCurrency
                        self.profile.hasCompletedOnboarding = true
                        self.profile.displayName = rp.displayName
                        self.profile.entityType = rp.entityType
                        self.profile.individualFocus = rp.individualFocus
                        self.profile.monthlyFixedSalary = rp.monthlyFixedSalary
                        self.profile.salaryCurrency = rp.salaryCurrency
                        self.profile.salaryPayDay = rp.salaryPayDay
                        self.profile.reservePercentTarget = rp.reservePercentTarget
                    }
                    
                    if !remoteTransactions.isEmpty {
                        self.transactions = remoteTransactions.sorted { $0.date > $1.date }
                    } else if isDemo {
                        if self.transactions.isEmpty {
                            self.seedSampleData(for: self.profile)
                        }
                        let demoTxs = self.transactions
                        let demoProf = self.profile
                        let demoBase = self.baseCurrency
                        Task {
                            try? await SupabaseService.shared.upsertProfile(userId: uid, profile: demoProf, baseCurrency: demoBase)
                            try? await SupabaseService.shared.upsertTransactions(demoTxs, userId: uid)
                        }
                    }
                    self.isBootstrapping = false
                    self.persist()
                    SupabaseService.shared.lastSyncDate = Date()
                    SupabaseService.shared.lastSyncError = nil
                }
            } catch {
                await MainActor.run {
                    SupabaseService.shared.lastSyncError = "No se pudo sincronizar con la nube (\(error.localizedDescription)). Mostrando datos locales."
                }
            }
        }
    }
    
    private func syncProfileToCloudIfNeeded() {
        guard !isBootstrapping,
              profile.hasCompletedOnboarding,
              SupabaseConfig.isConfigured,
              let uid = currentUserId,
              !uid.isEmpty,
              !uid.hasPrefix("local_") else { return }
        let prof = profile
        let base = baseCurrency
        Task {
            try? await SupabaseService.shared.upsertProfile(userId: uid, profile: prof, baseCurrency: base)
        }
    }
    
    private func persist() {
        guard !isBootstrapping else { return }
        PersistenceService.shared.save(
            userId: currentUserId,
            baseCurrency: baseCurrency,
            transactions: transactions,
            budgets: budgets,
            pendingInvoices: pendingInvoices,
            profile: profile,
            processedAssetIDs: processedAssetIDs
        )
        syncWidgetSnapshot()
    }
    
    public func syncWidgetSnapshot() {
        let snapshot = WidgetFinancialSnapshot(
            netBalance: netBalanceInBaseCurrency,
            monthlyIncome: currentMonthIncomeInBaseCurrency,
            monthlyExpense: currentMonthExpenseInBaseCurrency,
            baseCurrency: baseCurrency,
            profileTitle: profile.displayName.isEmpty ? profile.individualFocus.shortTitle : profile.displayName,
            updatedAt: Date()
        )
        AppGroupBridge.shared.saveSnapshot(snapshot)
    }
    
    public func completeOnboarding(
        name: String,
        entityType: AccountEntityType,
        focus: IndividualFocus,
        companyName: String = "",
        companyRole: CompanyRole = .admin,
        baseCurrency: CurrencyCode,
        monthlyFixedSalary: Double,
        salaryCurrency: CurrencyCode,
        salaryPayDay: Int,
        reservePercentTarget: Double,
        autoCaptureEnabled: Bool
    ) {
        isBootstrapping = true
        self.baseCurrency = baseCurrency
        self.displayCurrency = baseCurrency
        
        var updatedProfile = self.profile
        updatedProfile.hasCompletedOnboarding = true
        updatedProfile.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updatedProfile.entityType = entityType
        updatedProfile.individualFocus = focus
        updatedProfile.companyName = companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        updatedProfile.companyRole = companyRole
        updatedProfile.monthlyFixedSalary = monthlyFixedSalary
        updatedProfile.salaryCurrency = salaryCurrency
        updatedProfile.salaryPayDay = salaryPayDay
        updatedProfile.reservePercentTarget = reservePercentTarget
        updatedProfile.autoCapture.isEnabled = autoCaptureEnabled
        updatedProfile.quickPresets = QuickPreset.defaults(for: baseCurrency, focus: focus)
        self.profile = updatedProfile
        
        isBootstrapping = false
        persist()
        syncProfileToCloudIfNeeded()
    }
    
    public func resetOnboarding() {
        profile.hasCompletedOnboarding = false
    }
    
    public func seedSampleData(for profile: UserProfile) {
        let calendar = Calendar.current
        let now = Date()
        
        if profile.individualFocus == .freelancer {
            let t1 = TransactionItem(
                title: "Adelanto App iOS Fintech",
                type: .income,
                originalAmount: 1450.0,
                originalCurrency: .usd,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .usd, to: baseCurrency, rateType: .buy),
                exchangeRateSource: "SUNAT Oficial (Compra)",
                rateType: .buy,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .hour, value: -18, to: now) ?? now,
                categoryName: "Proyectos Freelance",
                supplierOrClient: "Startup Lima SAC",
                operationCode: "OP-784512"
            )
            let t2 = TransactionItem(
                title: "Suscripción Cursor & OpenAI API",
                type: .expense,
                originalAmount: 48.0,
                originalCurrency: .usd,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .usd, to: baseCurrency, rateType: .sell),
                exchangeRateSource: "SUNAT Oficial (Venta)",
                rateType: .sell,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .day, value: -2, to: now) ?? now,
                categoryName: "Servicios Digitales & SaaS",
                supplierOrClient: "OpenAI / Cursor"
            )
            let t3 = TransactionItem(
                title: "Almuerzo Reunión Cliente",
                type: .expense,
                originalAmount: 65.0,
                originalCurrency: .pen,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .pen, to: baseCurrency, rateType: .sell),
                exchangeRateSource: "SUNAT Oficial (Venta)",
                rateType: .sell,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .day, value: -3, to: now) ?? now,
                categoryName: "Alimentación & Delivery",
                supplierOrClient: "La Lucha Sanguchería"
            )
            let t4 = TransactionItem(
                title: "Sistema Web + Panel Admin",
                type: .income,
                originalAmount: 2800.0,
                originalCurrency: .pen,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .pen, to: baseCurrency, rateType: .buy),
                exchangeRateSource: "Mercado / Paralelo (Compra)",
                rateType: .buy,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .day, value: -6, to: now) ?? now,
                categoryName: "Proyectos Freelance",
                supplierOrClient: "Estudio Contable Sur"
            )
            self.transactions = [t1, t2, t3, t4].sorted { $0.date > $1.date }
            self.budgets = [
                CategoryBudget(categoryName: "Servicios Digitales & SaaS", monthlyLimit: CurrencyConverterService.shared.convert(amount: 150, from: .usd, to: baseCurrency), currency: baseCurrency),
                CategoryBudget(categoryName: "Alimentación & Delivery", monthlyLimit: CurrencyConverterService.shared.convert(amount: 900, from: .pen, to: baseCurrency), currency: baseCurrency),
                CategoryBudget(categoryName: "Transporte & Movilidad", monthlyLimit: CurrencyConverterService.shared.convert(amount: 400, from: .pen, to: baseCurrency), currency: baseCurrency)
            ]
            self.pendingInvoices = [
                PendingInvoice(
                    title: "Saldo Final App Delivery (50%)",
                    contactName: "Startup Lima SAC",
                    amount: 1450.0,
                    currency: .usd,
                    type: .receivable,
                    dueDate: calendar.date(byAdding: .day, value: 10, to: now) ?? now
                ),
                PendingInvoice(
                    title: "Renovación Dominio + Hosting",
                    contactName: "Cloudflare / Vercel",
                    amount: 40.0,
                    currency: .usd,
                    type: .payable,
                    dueDate: calendar.date(byAdding: .day, value: 6, to: now) ?? now
                )
            ]
        } else {
            let salaryAmount = profile.monthlyFixedSalary > 0 ? profile.monthlyFixedSalary : 2500.0
            let salaryCurr = profile.monthlyFixedSalary > 0 ? profile.salaryCurrency : .usd
            let t1 = TransactionItem(
                title: "Sueldo Mensual Remoto",
                type: .income,
                originalAmount: salaryAmount,
                originalCurrency: salaryCurr,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: salaryCurr, to: baseCurrency, rateType: .buy),
                exchangeRateSource: "Mercado / Paralelo (Compra)",
                rateType: .buy,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .day, value: -5, to: now) ?? now,
                categoryName: "Sueldo / Salario",
                supplierOrClient: "Empresa Remota"
            )
            let t2 = TransactionItem(
                title: "Alquiler Departamento",
                type: .expense,
                originalAmount: 1850.0,
                originalCurrency: .pen,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .pen, to: baseCurrency, rateType: .sell),
                exchangeRateSource: "SUNAT Oficial (Venta)",
                rateType: .sell,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .day, value: -4, to: now) ?? now,
                categoryName: "Vivienda & Servicios",
                supplierOrClient: "Propietario"
            )
            let t3 = TransactionItem(
                title: "Supermercado Semanal",
                type: .expense,
                originalAmount: 320.0,
                originalCurrency: .pen,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .pen, to: baseCurrency, rateType: .sell),
                exchangeRateSource: "SUNAT Oficial (Venta)",
                rateType: .sell,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .hour, value: -12, to: now) ?? now,
                categoryName: "Alimentación & Delivery",
                supplierOrClient: "Wong / Plaza Vea"
            )
            let t4 = TransactionItem(
                title: "Spotify + iCloud + ChatGPT",
                type: .expense,
                originalAmount: 32.0,
                originalCurrency: .usd,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .usd, to: baseCurrency, rateType: .sell),
                exchangeRateSource: "SUNAT Oficial (Venta)",
                rateType: .sell,
                baseCurrency: baseCurrency,
                date: calendar.date(byAdding: .day, value: -2, to: now) ?? now,
                categoryName: "Servicios Digitales & SaaS",
                supplierOrClient: "Suscripciones"
            )
            self.transactions = [t1, t2, t3, t4].sorted { $0.date > $1.date }
            self.budgets = [
                CategoryBudget(categoryName: "Alimentación & Delivery", monthlyLimit: CurrencyConverterService.shared.convert(amount: 1000, from: .pen, to: baseCurrency), currency: baseCurrency),
                CategoryBudget(categoryName: "Transporte & Movilidad", monthlyLimit: CurrencyConverterService.shared.convert(amount: 450, from: .pen, to: baseCurrency), currency: baseCurrency),
                CategoryBudget(categoryName: "Entretenimiento", monthlyLimit: CurrencyConverterService.shared.convert(amount: 500, from: .pen, to: baseCurrency), currency: baseCurrency)
            ]
            self.pendingInvoices = [
                PendingInvoice(
                    title: "Recibo Luz + Internet Fibra",
                    contactName: "Servicios del Hogar",
                    amount: 240.0,
                    currency: .pen,
                    type: .payable,
                    dueDate: calendar.date(byAdding: .day, value: 7, to: now) ?? now
                )
            ]
        }
    }
    
    // MARK: - Cálculos Financieros
    
    public struct CategorySpendItem: Identifiable {
        public var id: String { category }
        public let category: String
        public let amount: Double
    }
    
    public func topExpenseCategories(in targetCurrency: CurrencyCode, limit: Int = 5) -> [CategorySpendItem] {
        let rate = CurrencyConverterService.shared.getExchangeRate(from: baseCurrency, to: targetCurrency)
        let expenses = transactions.filter { $0.type == .expense }
        var dict: [String: Double] = [:]
        for tx in expenses {
            dict[tx.categoryName, default: 0] += tx.convertedAmount * rate
        }
        return dict.map { CategorySpendItem(category: $0.key, amount: $0.value) }
            .sorted { $0.amount > $1.amount }
            .prefix(limit)
            .map { $0 }
    }
    
    public var totalIncomeInBaseCurrency: Double {
        transactions.filter { $0.type == .income }.reduce(0) { $0 + $1.convertedAmount }
    }
    
    public var totalExpenseInBaseCurrency: Double {
        transactions.filter { $0.type == .expense }.reduce(0) { $0 + $1.convertedAmount }
    }
    
    public var netBalanceInBaseCurrency: Double {
        totalIncomeInBaseCurrency - totalExpenseInBaseCurrency
    }
    
    public var netBalanceInDisplayCurrency: Double {
        let rate = CurrencyConverterService.shared.getExchangeRate(from: baseCurrency, to: displayCurrency)
        return netBalanceInBaseCurrency * rate
    }
    
    public var totalIncomeInDisplayCurrency: Double {
        let rate = CurrencyConverterService.shared.getExchangeRate(from: baseCurrency, to: displayCurrency)
        return totalIncomeInBaseCurrency * rate
    }
    
    public var totalExpenseInDisplayCurrency: Double {
        let rate = CurrencyConverterService.shared.getExchangeRate(from: baseCurrency, to: displayCurrency)
        return totalExpenseInBaseCurrency * rate
    }
    
    // MARK: - Métricas del Mes Actual y Enfoque Individual
    
    private func isInCurrentMonth(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let now = Date()
        return calendar.component(.month, from: date) == calendar.component(.month, from: now) &&
               calendar.component(.year, from: date) == calendar.component(.year, from: now)
    }
    
    public var currentMonthIncomeInBaseCurrency: Double {
        transactions
            .filter { $0.type == .income && isInCurrentMonth($0.date) }
            .reduce(0) { $0 + $1.convertedAmount }
    }
    
    public var currentMonthExpenseInBaseCurrency: Double {
        transactions
            .filter { $0.type == .expense && isInCurrentMonth($0.date) }
            .reduce(0) { $0 + $1.convertedAmount }
    }
    
    public var currentMonthNetInBaseCurrency: Double {
        currentMonthIncomeInBaseCurrency - currentMonthExpenseInBaseCurrency
    }
    
    public var monthlyFixedSalaryInBaseCurrency: Double {
        guard profile.monthlyFixedSalary > 0 else { return 0 }
        return CurrencyConverterService.shared.convert(
            amount: profile.monthlyFixedSalary,
            from: profile.salaryCurrency,
            to: baseCurrency,
            rateType: .buy
        )
    }
    
    public var remainingFromFixedSalaryInBaseCurrency: Double {
        let referenceIncome = monthlyFixedSalaryInBaseCurrency > 0 ? monthlyFixedSalaryInBaseCurrency : currentMonthIncomeInBaseCurrency
        return referenceIncome - currentMonthExpenseInBaseCurrency
    }
    
    public var freelancerSuggestedReserveInBaseCurrency: Double {
        guard currentMonthIncomeInBaseCurrency > 0 else { return 0 }
        return currentMonthIncomeInBaseCurrency * (profile.reservePercentTarget / 100.0)
    }
    
    public var pendingReceivablesInBaseCurrency: Double {
        pendingInvoices
            .filter { !$0.isPaid && $0.type == .receivable }
            .reduce(0) { partial, inv in
                partial + CurrencyConverterService.shared.convert(amount: inv.amount, from: inv.currency, to: baseCurrency, rateType: .buy)
            }
    }
    
    public var remainingDaysInCurrentMonth: Int {
        let calendar = Calendar.current
        let now = Date()
        guard let range = calendar.range(of: .day, in: .month, for: now) else { return 1 }
        let today = calendar.component(.day, from: now)
        return max(range.count - today + 1, 1)
    }
    
    // MARK: - Detección Inteligente Multi-Criterio de Duplicados
    
    public struct DuplicateMatchResult {
        public let transaction: TransactionItem
        public let reason: String
    }
    
    public func findDuplicateMatch(
        title: String = "",
        supplierOrClient: String = "",
        categoryName: String = "",
        type: TransactionType,
        originalAmount: Double,
        originalCurrency: CurrencyCode,
        date: Date,
        datePrecision: DatePrecision = .exactDateTime,
        operationCode: String? = nil,
        sourceAssetID: String? = nil,
        receiptFingerprint: String? = nil
    ) -> DuplicateMatchResult? {
        if let assetID = sourceAssetID, !assetID.isEmpty,
           let match = transactions.first(where: { $0.sourceAssetID == assetID }) {
            return DuplicateMatchResult(transaction: match, reason: "La misma captura o foto ya fue registrada.")
        }
        
        if let opCode = operationCode?.trimmingCharacters(in: .whitespacesAndNewlines),
           !opCode.isEmpty,
           let match = transactions.first(where: { ($0.operationCode ?? "").caseInsensitiveCompare(opCode) == .orderedSame }) {
            return DuplicateMatchResult(transaction: match, reason: "El Nro. de operación \(opCode) ya existe.")
        }
        
        if let fp = receiptFingerprint, !fp.isEmpty,
           let match = transactions.first(where: { $0.receiptFingerprint == fp }) {
            return DuplicateMatchResult(transaction: match, reason: "La huella del comprobante coincide con un movimiento previo.")
        }
        
        let calendar = Calendar.current
        let candidateName = [title, supplierOrClient].filter { !$0.isEmpty }.joined(separator: " ")
        
        for tx in transactions {
            guard tx.type == type,
                  tx.originalCurrency == originalCurrency,
                  abs(tx.originalAmount - originalAmount) < 0.01 else {
                continue
            }
            
            let existingName = [tx.title, tx.supplierOrClient].filter { !$0.isEmpty }.joined(separator: " ")
            let nameMatch = areNamesSimilar(candidateName, existingName)
            let sameCategory = !categoryName.isEmpty && tx.categoryName.caseInsensitiveCompare(categoryName) == .orderedSame
            let secondsDiff = abs(tx.date.timeIntervalSince(date))
            
            // 1) Coincidencia de fecha y hora exacta (±2 minutos)
            if secondsDiff <= 120.0 {
                return DuplicateMatchResult(
                    transaction: tx,
                    reason: "Mismo tipo, monto, moneda y fecha/hora exacta (±2 min)."
                )
            }
            
            // 2) Mismo día calendario cuando falta hora exacta en al menos uno (ej. BCP "29 Noviembre" vs Yape "Ayer 6:31 pm")
            let bothHaveExactTime = (tx.datePrecision == .exactDateTime && datePrecision == .exactDateTime)
            if !bothHaveExactTime && calendar.isDate(tx.date, inSameDayAs: date) {
                if nameMatch {
                    return DuplicateMatchResult(
                        transaction: tx,
                        reason: "Mismo día, monto y comercio/persona similar (sin hora exacta en uno de los registros)."
                    )
                }
                if sameCategory {
                    return DuplicateMatchResult(
                        transaction: tx,
                        reason: "Mismo día, monto y categoría (sin hora exacta en uno de los registros)."
                    )
                }
                return DuplicateMatchResult(
                    transaction: tx,
                    reason: "Mismo día y mismo monto exacto (sin hora completa en uno de los comprobantes)."
                )
            }
            
            // 3) Sin fecha detectada en la imagen/PDF: comparar por monto + moneda + nombre/categoría
            if datePrecision == .approximate || tx.datePrecision == .approximate {
                if nameMatch && sameCategory {
                    return DuplicateMatchResult(
                        transaction: tx,
                        reason: "Mismo monto, moneda, nombre similar y categoría (comprobante sin fecha)."
                    )
                }
                if nameMatch {
                    return DuplicateMatchResult(
                        transaction: tx,
                        reason: "Mismo monto, moneda y nombre/comercio similar (comprobante sin fecha)."
                    )
                }
                if sameCategory && secondsDiff <= 7 * 86400 {
                    return DuplicateMatchResult(
                        transaction: tx,
                        reason: "Mismo monto, moneda y categoría en los últimos 7 días (comprobante sin fecha)."
                    )
                }
            }
        }
        
        return nil
    }
    
    public func findPotentialDuplicate(
        type: TransactionType,
        originalAmount: Double,
        originalCurrency: CurrencyCode,
        date: Date,
        operationCode: String? = nil,
        sourceAssetID: String? = nil,
        receiptFingerprint: String? = nil
    ) -> TransactionItem? {
        findDuplicateMatch(
            type: type,
            originalAmount: originalAmount,
            originalCurrency: originalCurrency,
            date: date,
            operationCode: operationCode,
            sourceAssetID: sourceAssetID,
            receiptFingerprint: receiptFingerprint
        )?.transaction
    }
    
    private func areNamesSimilar(_ lhs: String, _ rhs: String) -> Bool {
        let tokensA = normalizedNameTokens(lhs)
        let tokensB = normalizedNameTokens(rhs)
        guard !tokensA.isEmpty, !tokensB.isEmpty else { return false }
        
        var matches = 0
        for a in tokensA {
            if tokensB.contains(where: { b in
                a == b || (min(a.count, b.count) >= 1 && (a.hasPrefix(b) || b.hasPrefix(a)))
            }) {
                matches += 1
            }
        }
        
        // Coincidencia fuerte si al menos 2 tokens coinciden o >=50% del nombre más corto coincide (ej. "Yape Roxana Mam" vs "Roxana Mam*")
        let minCount = min(tokensA.count, tokensB.count)
        return matches >= 2 || (minCount == 1 && matches == 1) || (Double(matches) / Double(minCount) >= 0.6)
    }
    
    private func normalizedNameTokens(_ raw: String) -> [String] {
        let cleaned = raw
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9\\s]", with: " ", options: .regularExpression)
        
        let stopWords: Set<String> = [
            "yape", "plin", "bcp", "interbank", "bbva", "scotiabank",
            "pago", "transferencia", "recibido", "enviado", "de", "con", "por", "para", "la", "el", "los"
        ]
        
        var unique: [String] = []
        for token in cleaned.split(separator: " ").map(String.init) {
            if !stopWords.contains(token) && !unique.contains(token) {
                unique.append(token)
            }
        }
        return unique
    }
    
    public func markAssetProcessed(_ assetID: String?) {
        guard let assetID = assetID, !assetID.isEmpty else { return }
        if !processedAssetIDs.contains(assetID) {
            processedAssetIDs.append(assetID)
        }
    }
    
    // MARK: - Ingesta de Cola desde Share Extension
    
    public func ingestSharedQueue() {
        let queued = AppGroupBridge.shared.consumeQueuedTransactions()
        guard !queued.isEmpty else { return }
        
        for item in queued {
            let duplicate = findDuplicateMatch(
                title: item.title,
                supplierOrClient: item.supplierOrClient,
                categoryName: item.categoryName,
                type: item.type,
                originalAmount: item.originalAmount,
                originalCurrency: item.originalCurrency,
                date: item.date,
                datePrecision: item.datePrecision,
                operationCode: item.operationCode,
                receiptFingerprint: item.receiptFingerprint
            )
            guard duplicate == nil else { continue }
            
            let rateType: RateType = (item.type == .income) ? .buy : .sell
            let rate = CurrencyConverterService.shared.getExchangeRate(
                from: item.originalCurrency,
                to: baseCurrency,
                source: .sunat,
                rateType: rateType
            )
            let isAnom = (item.type == .expense) && detectIfAnomaly(amountInBase: item.originalAmount * rate, category: item.categoryName)
            let tx = TransactionItem(
                title: item.title,
                type: item.type,
                originalAmount: item.originalAmount,
                originalCurrency: item.originalCurrency,
                exchangeRate: rate,
                exchangeRateSource: "SUNAT Oficial (\(rateType.rawValue))",
                rateType: rateType,
                isManualRate: false,
                baseCurrency: baseCurrency,
                date: item.date,
                datePrecision: item.datePrecision,
                categoryName: item.categoryName,
                notes: item.notes,
                isAnomaly: isAnom,
                supplierOrClient: item.supplierOrClient,
                operationCode: item.operationCode,
                receiptFingerprint: item.receiptFingerprint
            )
            addTransaction(tx)
        }
    }
    
    // MARK: - Algoritmo Matemático de Detección de Anomalías
    public func detectIfAnomaly(amountInBase: Double, category: String) -> Bool {
        let priorExpenses = transactions
            .filter { $0.type == .expense && $0.categoryName == category }
            .map { $0.convertedAmount }
        
        guard priorExpenses.count >= 2 else {
            let thousandUSDInBase = CurrencyConverterService.shared.convert(amount: 1000.0, from: .usd, to: baseCurrency)
            return amountInBase > thousandUSDInBase
        }
        
        let count = Double(priorExpenses.count)
        let mean = priorExpenses.reduce(0, +) / count
        let sumSquaredDiffs = priorExpenses.reduce(0) { $0 + pow($1 - mean, 2) }
        let stdDev = sqrt(sumSquaredDiffs / count)
        
        let isAnomaly = (amountInBase > (mean + 1.75 * stdDev)) || (amountInBase > 2.0 * mean && amountInBase > 500)
        return isAnomaly
    }
    
    // MARK: - Proyecciones de Flujo de Caja
    public func projectCashFlow(daysAhead: Int) -> Double {
        let totalNet = netBalanceInBaseCurrency
        let days = max(Double(transactions.count), 10.0)
        let dailyAverage = totalNet / days
        
        let calendar = Calendar.current
        let targetDate = calendar.date(byAdding: .day, value: daysAhead, to: Date()) ?? Date()
        
        var pendingImpact: Double = 0.0
        for inv in pendingInvoices where !inv.isPaid && inv.dueDate <= targetDate {
            let converted = CurrencyConverterService.shared.convert(amount: inv.amount, from: inv.currency, to: baseCurrency)
            if inv.type == .receivable {
                pendingImpact += converted
            } else {
                pendingImpact -= converted
            }
        }
        
        return netBalanceInBaseCurrency + (dailyAverage * Double(daysAhead)) + pendingImpact
    }
    
    // MARK: - Presupuestos y Gastos del Mes
    public func spentInCurrentMonth(for categoryName: String) -> Double {
        return transactions
            .filter { tx in
                tx.type == .expense &&
                tx.categoryName == categoryName &&
                isInCurrentMonth(tx.date)
            }
            .reduce(0) { $0 + $1.convertedAmount }
    }
    
    // MARK: - Gestión de Transacciones
    public func addTransaction(_ transaction: TransactionItem) {
        transactions.insert(transaction, at: 0)
        transactions.sort { $0.date > $1.date }
        markAssetProcessed(transaction.sourceAssetID)
        
        if let uid = currentUserId, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            Task { try? await SupabaseService.shared.upsertTransactions([transaction], userId: uid) }
        }
    }
    
    public func deleteTransaction(at offsets: IndexSet) {
        let idsToDelete = offsets.map { transactions[$0].id }
        transactions.remove(atOffsets: offsets)
        if let uid = currentUserId, !idsToDelete.isEmpty, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            Task { try? await SupabaseService.shared.deleteTransactions(ids: idsToDelete, userId: uid) }
        }
    }
    
    public func deleteTransactions(withIDs ids: [UUID]) {
        transactions.removeAll { ids.contains($0.id) }
        if let uid = currentUserId, !ids.isEmpty, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            Task { try? await SupabaseService.shared.deleteTransactions(ids: ids, userId: uid) }
        }
    }
    
    public func recalculateAllTransactions() {
        for index in transactions.indices {
            let item = transactions[index]
            let rate = CurrencyConverterService.shared.getExchangeRate(
                from: item.originalCurrency,
                to: baseCurrency,
                rateType: item.rateType
            )
            transactions[index].baseCurrency = baseCurrency
            transactions[index].exchangeRate = rate
            transactions[index].convertedAmount = item.originalAmount * rate
        }
    }
    
    public func simulateExchangeRateImpact(percentageIncrease: Double) -> Double {
        let foreignExpensesInBase = transactions
            .filter { $0.type == .expense && $0.originalCurrency != baseCurrency }
            .reduce(0) { $0 + $1.convertedAmount }
        
        return foreignExpensesInBase * (percentageIncrease / 100.0)
    }
    
    // MARK: - Gestión de Presets Rápidos
    public func addQuickPreset(_ preset: QuickPreset) {
        profile.quickPresets.insert(preset, at: 0)
    }
    
    public func removeQuickPreset(id: UUID) {
        profile.quickPresets.removeAll { $0.id == id }
    }
    
    // MARK: - Gestión de Cuentas por Cobrar / Pagar
    public func addPendingInvoice(_ invoice: PendingInvoice) {
        pendingInvoices.insert(invoice, at: 0)
    }
    
    public func toggleInvoicePaid(id: UUID) {
        if let idx = pendingInvoices.firstIndex(where: { $0.id == id }) {
            pendingInvoices[idx].isPaid.toggle()
        }
    }
    
    public func deleteInvoice(at offsets: IndexSet) {
        pendingInvoices.remove(atOffsets: offsets)
    }
    
    // MARK: - Gestión de Presupuestos
    public func addOrUpdateBudget(categoryName: String, limit: Double) {
        if let idx = budgets.firstIndex(where: { $0.categoryName == categoryName }) {
            budgets[idx].monthlyLimit = limit
        } else {
            budgets.append(CategoryBudget(categoryName: categoryName, monthlyLimit: limit, currency: baseCurrency))
        }
    }
    
    public func deleteCurrentAccountData() async throws {
        let uid = currentUserId ?? ""
        try await SupabaseService.shared.deleteCloudDataForCurrentUser(userId: uid)
        await MainActor.run {
            self.isBootstrapping = true
            self.transactions = []
            self.budgets = []
            self.pendingInvoices = []
            self.processedAssetIDs = []
            self.profile = UserProfile(hasCompletedOnboarding: false)
            self.isBootstrapping = false
        }
    }
}
