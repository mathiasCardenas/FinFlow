import Foundation
import SwiftUI
import Combine
import Photos
import UIKit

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
    @Published public var companyMembers: [SupabaseService.CompanyMemberRecord] = []
    @Published public var isSyncingCompanyTeam: Bool = false
    
    // Estado de servicios reenviado por MVVM para que las Vistas no accedan a Singletons
    @Published public private(set) var isAuthenticated: Bool = false
    @Published public private(set) var authUserId: String? = nil
    @Published public private(set) var authUserEmail: String? = nil
    @Published public private(set) var isEmail2FAEnabled: Bool = false
    @Published public private(set) var lastSyncError: String? = nil
    
    @Published public private(set) var isScanningReceipt: Bool = false
    @Published public private(set) var scannerStatusMessage: String? = nil
    @Published public private(set) var isScannerErrorStatus: Bool = false
    @Published public var pendingDetectedDraft: DetectedReceiptDraft? = nil
    @Published public private(set) var photoAuthorizationStatus: PHAuthorizationStatus = .notDetermined
    
    @Published public private(set) var sunatUSDBuy: Double = 3.735
    @Published public private(set) var sunatUSDSell: Double = 3.755
    @Published public private(set) var marketUSDBuy: Double = 3.742
    @Published public private(set) var marketUSDSell: Double = 3.768
    @Published public private(set) var isFetchingRates: Bool = false
    @Published public private(set) var ratesFetchError: String? = nil
    @Published public private(set) var ratesFetchSuccessMessage: String? = nil
    
    private var isBootstrapping = true
    private var companySyncTimer: AnyCancellable? = nil
    private var serviceCancellables: Set<AnyCancellable> = []
    public private(set) var currentUserId: String? = nil
    
    public init() {
        let auth = SupabaseService.shared
        bindServices()
        switchUser(userId: auth.currentUserId, email: auth.currentEmail)
    }
    
    private func bindServices() {
        let auth = SupabaseService.shared
        let detector = ScreenshotAutoDetectorService.shared
        let converter = CurrencyConverterService.shared
        
        isAuthenticated = auth.isAuthenticated
        authUserId = auth.currentUserId
        authUserEmail = auth.currentEmail
        isEmail2FAEnabled = auth.isEmail2FAEnabled
        lastSyncError = auth.lastSyncError
        
        auth.$isAuthenticated.receive(on: RunLoop.main).sink { [weak self] val in
            self?.isAuthenticated = val
        }.store(in: &serviceCancellables)
        auth.$currentUserId.receive(on: RunLoop.main).sink { [weak self] val in
            self?.authUserId = val
        }.store(in: &serviceCancellables)
        auth.$currentEmail.receive(on: RunLoop.main).sink { [weak self] val in
            self?.authUserEmail = val
        }.store(in: &serviceCancellables)
        auth.$isEmail2FAEnabled.receive(on: RunLoop.main).sink { [weak self] val in
            self?.isEmail2FAEnabled = val
        }.store(in: &serviceCancellables)
        auth.$lastSyncError.receive(on: RunLoop.main).sink { [weak self] val in
            self?.lastSyncError = val
        }.store(in: &serviceCancellables)
        
        isScanningReceipt = detector.isScanning
        scannerStatusMessage = detector.statusMessage
        isScannerErrorStatus = detector.isErrorStatus
        pendingDetectedDraft = detector.pendingDraft
        photoAuthorizationStatus = detector.authorizationStatus
        
        detector.$isScanning.receive(on: RunLoop.main).sink { [weak self] val in
            self?.isScanningReceipt = val
        }.store(in: &serviceCancellables)
        detector.$statusMessage.receive(on: RunLoop.main).sink { [weak self] val in
            self?.scannerStatusMessage = val
        }.store(in: &serviceCancellables)
        detector.$isErrorStatus.receive(on: RunLoop.main).sink { [weak self] val in
            self?.isScannerErrorStatus = val
        }.store(in: &serviceCancellables)
        detector.$pendingDraft.receive(on: RunLoop.main).sink { [weak self] val in
            self?.pendingDetectedDraft = val
        }.store(in: &serviceCancellables)
        detector.$authorizationStatus.receive(on: RunLoop.main).sink { [weak self] val in
            self?.photoAuthorizationStatus = val
        }.store(in: &serviceCancellables)
        
        sunatUSDBuy = converter.sunatUSDBuy
        sunatUSDSell = converter.sunatUSDSell
        marketUSDBuy = converter.marketUSDBuy
        marketUSDSell = converter.marketUSDSell
        isFetchingRates = converter.isFetchingLive
        ratesFetchError = converter.lastFetchError
        ratesFetchSuccessMessage = converter.lastFetchSuccessMessage
        
        converter.$sunatUSDBuy.receive(on: RunLoop.main).sink { [weak self] val in
            self?.sunatUSDBuy = val
        }.store(in: &serviceCancellables)
        converter.$sunatUSDSell.receive(on: RunLoop.main).sink { [weak self] val in
            self?.sunatUSDSell = val
        }.store(in: &serviceCancellables)
        converter.$marketUSDBuy.receive(on: RunLoop.main).sink { [weak self] val in
            self?.marketUSDBuy = val
        }.store(in: &serviceCancellables)
        converter.$marketUSDSell.receive(on: RunLoop.main).sink { [weak self] val in
            self?.marketUSDSell = val
        }.store(in: &serviceCancellables)
        converter.$isFetchingLive.receive(on: RunLoop.main).sink { [weak self] val in
            self?.isFetchingRates = val
        }.store(in: &serviceCancellables)
        converter.$lastFetchError.receive(on: RunLoop.main).sink { [weak self] val in
            self?.ratesFetchError = val
        }.store(in: &serviceCancellables)
        converter.$lastFetchSuccessMessage.receive(on: RunLoop.main).sink { [weak self] val in
            self?.ratesFetchSuccessMessage = val
        }.store(in: &serviceCancellables)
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
              !uid.hasPrefix("demo_"),
              SupabaseService.shared.isAuthenticated else { return }
        
        Task {
            await MainActor.run { SupabaseService.shared.isSyncing = true }
            defer { Task { @MainActor in SupabaseService.shared.isSyncing = false } }
            
            do {
                let claimedInvite = try? await SupabaseService.shared.claimPendingCompanyInvitations()
                let remoteProfile = try await SupabaseService.shared.fetchProfile(userId: uid)
                
                var activeCompanyId = remoteProfile?.companyId ?? self.profile.companyId
                var activeCompanyName = remoteProfile?.companyName ?? self.profile.companyName
                var activeCompanyRole = remoteProfile?.companyRole ?? self.profile.companyRole
                var activeInviteCode = self.profile.companyInviteCode
                var activeEntity = remoteProfile?.entityType ?? self.profile.entityType
                var hasRemoteOnboarding = (remoteProfile != nil)
                
                if let invite = claimedInvite {
                    activeCompanyId = invite.companyId
                    activeCompanyName = invite.companyName
                    activeInviteCode = invite.inviteCode
                    activeCompanyRole = invite.role
                    activeEntity = .business
                    hasRemoteOnboarding = true
                } else if let cid = activeCompanyId, !cid.isEmpty {
                    if let details = try? await SupabaseService.shared.fetchCompanyDetails(companyId: cid) {
                        activeCompanyName = details.name
                        activeInviteCode = details.inviteCode
                    }
                    let members = (try? await SupabaseService.shared.fetchCompanyMembers(companyId: cid)) ?? []
                    if let selfMember = members.first(where: { $0.userId?.lowercased() == uid.lowercased() || $0.email.lowercased() == (email ?? "").lowercased() }) {
                        activeCompanyRole = selfMember.role
                    }
                }
                
                let remoteCompanyId = activeEntity == .business ? activeCompanyId : nil
                let remoteTransactions = try await SupabaseService.shared.fetchTransactions(userId: uid, companyId: remoteCompanyId)
                let remoteBudgets = (try? await SupabaseService.shared.fetchBudgets(userId: uid, companyId: remoteCompanyId)) ?? []
                let remoteInvoices = (try? await SupabaseService.shared.fetchPendingInvoices(userId: uid, companyId: remoteCompanyId)) ?? []
                let isDemo = (email?.lowercased() == SupabaseService.demoEmail)
                
                await MainActor.run {
                    self.isBootstrapping = true
                    if let rp = remoteProfile {
                        self.baseCurrency = rp.baseCurrency
                        self.displayCurrency = rp.baseCurrency
                        self.profile.displayName = rp.displayName
                        self.profile.individualFocus = rp.individualFocus
                        self.profile.monthlyFixedSalary = rp.monthlyFixedSalary
                        self.profile.salaryCurrency = rp.salaryCurrency
                        self.profile.salaryPayDay = rp.salaryPayDay
                        self.profile.reservePercentTarget = rp.reservePercentTarget
                    }
                    if hasRemoteOnboarding {
                        self.profile.hasCompletedOnboarding = true
                        self.profile.entityType = activeEntity
                        self.profile.companyId = activeCompanyId
                        self.profile.companyName = activeCompanyName
                        self.profile.companyInviteCode = activeInviteCode
                        self.profile.companyRole = activeCompanyRole
                    }
                    
                    if !remoteTransactions.isEmpty {
                        self.transactions = remoteTransactions.sorted { $0.date > $1.date }
                    } else if activeEntity == .business && activeCompanyId != nil {
                        self.transactions = []
                    } else if isDemo {
                        if self.transactions.isEmpty {
                            self.seedSampleData(for: self.profile)
                        }
                        let demoTxs = self.transactions
                        let demoBudgets = self.budgets
                        let demoInvoices = self.pendingInvoices
                        let demoProf = self.profile
                        let demoBase = self.baseCurrency
                        Task {
                            try? await SupabaseService.shared.upsertProfile(userId: uid, profile: demoProf, baseCurrency: demoBase)
                            try? await SupabaseService.shared.upsertTransactions(demoTxs, userId: uid)
                            try? await SupabaseService.shared.upsertBudgets(demoBudgets, userId: uid)
                            try? await SupabaseService.shared.upsertPendingInvoices(demoInvoices, userId: uid)
                        }
                    }
                    
                    if !remoteBudgets.isEmpty {
                        self.budgets = remoteBudgets
                    } else if activeEntity == .business && activeCompanyId != nil {
                        self.budgets = []
                    }
                    
                    if !remoteInvoices.isEmpty {
                        self.pendingInvoices = remoteInvoices
                    } else if activeEntity == .business && activeCompanyId != nil {
                        self.pendingInvoices = []
                    }
                    
                    self.isBootstrapping = false
                    self.persist()
                    if claimedInvite != nil && remoteProfile == nil {
                        self.syncProfileToCloudIfNeeded()
                    }
                    SupabaseService.shared.lastSyncDate = Date()
                    SupabaseService.shared.lastSyncError = nil
                    self.updateRealtimeSyncTimer()
                }
                
                if let cid = activeCompanyId, activeEntity == .business {
                    let members = (try? await SupabaseService.shared.fetchCompanyMembers(companyId: cid)) ?? []
                    await MainActor.run { self.companyMembers = members }
                }
            } catch {
                await MainActor.run {
                    SupabaseService.shared.lastSyncError = "No se pudo sincronizar con la nube (\(error.localizedDescription)). Mostrando datos locales."
                }
            }
        }
    }
    
    public func updateRealtimeSyncTimer() {
        companySyncTimer?.cancel()
        companySyncTimer = nil
        guard profile.entityType == .business,
              profile.companyId != nil,
              SupabaseConfig.isConfigured,
              SupabaseService.shared.isAuthenticated else { return }
        
        companySyncTimer = Timer.publish(every: 12, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.refreshFromCloud()
            }
    }
    
    private func syncProfileToCloudIfNeeded() {
        guard !isBootstrapping,
              profile.hasCompletedOnboarding,
              SupabaseConfig.isConfigured,
              let uid = currentUserId,
              !uid.isEmpty,
              !uid.hasPrefix("local_"),
              !uid.hasPrefix("demo_") else { return }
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
        companyId: String? = nil,
        companyName: String = "",
        companyInviteCode: String? = nil,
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
        updatedProfile.companyId = companyId
        updatedProfile.companyName = companyName.trimmingCharacters(in: .whitespacesAndNewlines)
        updatedProfile.companyInviteCode = companyInviteCode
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
        updateRealtimeSyncTimer()
        if entityType == .business && companyId != nil {
            refreshFromCloud()
        }
    }
    
    // MARK: - Gestión de Empresa y Equipo Multiusuario
    
    public func createCompanyAndCompleteOnboarding(
        ownerDisplayName: String,
        companyName: String,
        baseCurrency: CurrencyCode,
        autoCaptureEnabled: Bool
    ) async throws {
        guard let uid = currentUserId, let email = SupabaseService.shared.currentEmail else {
            throw AuthError.invalidCredentials
        }
        let result: SupabaseService.CompanyMembershipResult
        if SupabaseConfig.isConfigured && !uid.hasPrefix("local_") {
            result = try await SupabaseService.shared.createCompany(name: companyName, ownerId: uid, ownerEmail: email)
        } else {
            let localCode = "FF-\(String(UUID().uuidString.prefix(5)).uppercased())"
            result = SupabaseService.CompanyMembershipResult(companyId: UUID().uuidString.lowercased(), companyName: companyName, inviteCode: localCode, role: .admin)
        }
        await MainActor.run {
            self.completeOnboarding(
                name: ownerDisplayName,
                entityType: .business,
                focus: .freelancer,
                companyId: result.companyId,
                companyName: result.companyName,
                companyInviteCode: result.inviteCode,
                companyRole: .admin,
                baseCurrency: baseCurrency,
                monthlyFixedSalary: 0,
                salaryCurrency: baseCurrency,
                salaryPayDay: 30,
                reservePercentTarget: 20,
                autoCaptureEnabled: autoCaptureEnabled
            )
        }
    }
    
    public func joinCompanyAndCompleteOnboarding(
        memberDisplayName: String,
        inviteCode: String,
        baseCurrency: CurrencyCode,
        autoCaptureEnabled: Bool
    ) async throws {
        let result = try await SupabaseService.shared.joinCompanyByCode(inviteCode)
        await MainActor.run {
            self.completeOnboarding(
                name: memberDisplayName,
                entityType: .business,
                focus: .freelancer,
                companyId: result.companyId,
                companyName: result.companyName,
                companyInviteCode: result.inviteCode,
                companyRole: result.role,
                baseCurrency: baseCurrency,
                monthlyFixedSalary: 0,
                salaryCurrency: baseCurrency,
                salaryPayDay: 30,
                reservePercentTarget: 20,
                autoCaptureEnabled: autoCaptureEnabled
            )
        }
    }
    
    public func loadCompanyMembers() {
        guard let cid = profile.companyId, SupabaseConfig.isConfigured else { return }
        Task {
            await MainActor.run { self.isSyncingCompanyTeam = true }
            defer { Task { @MainActor in self.isSyncingCompanyTeam = false } }
            if let members = try? await SupabaseService.shared.fetchCompanyMembers(companyId: cid) {
                await MainActor.run { self.companyMembers = members }
            }
        }
    }
    
    public func inviteCompanyMember(email: String, role: CompanyRole) async throws {
        guard let cid = profile.companyId, let uid = currentUserId else {
            throw AuthError.serverError("Empresa no vinculada.")
        }
        try await SupabaseService.shared.inviteCompanyMember(companyId: cid, email: email, role: role, invitedBy: uid)
        loadCompanyMembers()
    }
    
    public func updateCompanyMemberRole(memberId: String, role: CompanyRole) async throws {
        try await SupabaseService.shared.updateCompanyMemberRole(memberId: memberId, role: role)
        loadCompanyMembers()
    }
    
    public func removeCompanyMember(memberId: String) async throws {
        try await SupabaseService.shared.removeCompanyMember(memberId: memberId)
        loadCompanyMembers()
    }
    
    public func resetOnboarding() {
        profile.hasCompletedOnboarding = false
    }
    
    public func seedSampleData(for profile: UserProfile) {
        let calendar = Calendar.current
        let now = Date()
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        func inCurrentMonth(daysAgo: Int, hoursAgo: Int = 0) -> Date {
            let candidate = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            let adjusted = calendar.date(byAdding: .hour, value: -hoursAgo, to: candidate) ?? candidate
            return max(adjusted, monthStart.addingTimeInterval(3600))
        }
        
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
                date: inCurrentMonth(daysAgo: 0, hoursAgo: 6),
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
                date: inCurrentMonth(daysAgo: 1, hoursAgo: 4),
                categoryName: "Servicios Digitales & SaaS",
                supplierOrClient: "OpenAI / Cursor"
            )
            let t3 = TransactionItem(
                title: "Almuerzo Reunión Cliente",
                type: .expense,
                originalAmount: 145.0,
                originalCurrency: .pen,
                exchangeRate: CurrencyConverterService.shared.getExchangeRate(from: .pen, to: baseCurrency, rateType: .sell),
                exchangeRateSource: "SUNAT Oficial (Venta)",
                rateType: .sell,
                baseCurrency: baseCurrency,
                date: inCurrentMonth(daysAgo: 1, hoursAgo: 8),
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
                date: inCurrentMonth(daysAgo: 2, hoursAgo: 2),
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
        var tx = transaction
        if profile.entityType == .business, let cid = profile.companyId {
            tx.companyId = cid
        }
        if tx.createdByEmail == nil {
            tx.createdByEmail = SupabaseService.shared.currentEmail
        }
        transactions.insert(tx, at: 0)
        transactions.sort { $0.date > $1.date }
        markAssetProcessed(tx.sourceAssetID)
        
        if let uid = currentUserId, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            Task { try? await SupabaseService.shared.upsertTransactions([tx], userId: uid) }
        }
    }
    
    public func deleteTransaction(at offsets: IndexSet) {
        if profile.entityType == .business && !profile.companyRole.canDeleteTransactions {
            return
        }
        let idsToDelete = offsets.map { transactions[$0].id }
        transactions.remove(atOffsets: offsets)
        if let uid = currentUserId, !idsToDelete.isEmpty, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            let cid = (profile.entityType == .business) ? profile.companyId : nil
            Task { try? await SupabaseService.shared.deleteTransactions(ids: idsToDelete, userId: uid, companyId: cid) }
        }
    }
    
    public func deleteTransactions(withIDs ids: [UUID]) {
        if profile.entityType == .business && !profile.companyRole.canDeleteTransactions {
            return
        }
        transactions.removeAll { ids.contains($0.id) }
        if let uid = currentUserId, !ids.isEmpty, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            let cid = (profile.entityType == .business) ? profile.companyId : nil
            Task { try? await SupabaseService.shared.deleteTransactions(ids: ids, userId: uid, companyId: cid) }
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
        syncPendingInvoicesToCloud([invoice])
    }
    
    public func toggleInvoicePaid(id: UUID) {
        if let idx = pendingInvoices.firstIndex(where: { $0.id == id }) {
            pendingInvoices[idx].isPaid.toggle()
            syncPendingInvoicesToCloud([pendingInvoices[idx]])
        }
    }
    
    public func deleteInvoice(at offsets: IndexSet) {
        let idsToDelete = offsets.map { pendingInvoices[$0].id }
        pendingInvoices.remove(atOffsets: offsets)
        if let uid = currentUserId, !idsToDelete.isEmpty, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            let cid = (profile.entityType == .business) ? profile.companyId : nil
            Task { try? await SupabaseService.shared.deletePendingInvoices(ids: idsToDelete, userId: uid, companyId: cid) }
        }
    }
    
    private func syncPendingInvoicesToCloud(_ items: [PendingInvoice]) {
        guard let uid = currentUserId, !items.isEmpty, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") else { return }
        let cid = (profile.entityType == .business) ? profile.companyId : nil
        Task { try? await SupabaseService.shared.upsertPendingInvoices(items, userId: uid, companyId: cid) }
    }
    
    // MARK: - Gestión de Presupuestos
    public func addOrUpdateBudget(categoryName: String, limit: Double) {
        let updated: CategoryBudget
        if let idx = budgets.firstIndex(where: { $0.categoryName == categoryName }) {
            budgets[idx].monthlyLimit = limit
            updated = budgets[idx]
        } else {
            updated = CategoryBudget(categoryName: categoryName, monthlyLimit: limit, currency: baseCurrency)
            budgets.append(updated)
        }
        if let uid = currentUserId, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            let cid = (profile.entityType == .business) ? profile.companyId : nil
            Task { try? await SupabaseService.shared.upsertBudgets([updated], userId: uid, companyId: cid) }
        }
    }
    
    public func deleteBudgets(at offsets: IndexSet) {
        let idsToDelete = offsets.map { budgets[$0].id }
        budgets.remove(atOffsets: offsets)
        if let uid = currentUserId, !idsToDelete.isEmpty, SupabaseConfig.isConfigured, !uid.hasPrefix("local_") {
            let cid = (profile.entityType == .business) ? profile.companyId : nil
            Task { try? await SupabaseService.shared.deleteBudgets(ids: idsToDelete, userId: uid, companyId: cid) }
        }
    }
    
    // MARK: - Fachada MVVM para Vistas (Auth, Tasas, OCR, Capturas y PDF)
    
    public func signOut() {
        SupabaseService.shared.signOut()
    }
    
    public func sendEmail2FACode(email: String) async throws {
        try await SupabaseService.shared.sendEmailOTP(email: email)
    }
    
    public func verifyEmail2FA(email: String, code: String) async throws {
        try await SupabaseService.shared.verifyEmailOTP(email: email, code: code)
    }
    
    public func setEmail2FAEnabled(_ enabled: Bool) async throws {
        try await SupabaseService.shared.setEmail2FAEnabled(enabled)
    }
    
    public func refreshEmail2FAStatus() async {
        await SupabaseService.shared.refreshEmail2FAStatus()
    }
    
    public func exchangeRate(
        from: CurrencyCode,
        to: CurrencyCode,
        source: ExchangeSource = .sunat,
        rateType: RateType = .sell,
        customRate: Double? = nil
    ) -> Double {
        CurrencyConverterService.shared.getExchangeRate(
            from: from,
            to: to,
            source: source,
            rateType: rateType,
            customManualRate: customRate
        )
    }
    
    public func convertAmount(
        _ amount: Double,
        from: CurrencyCode,
        to: CurrencyCode,
        source: ExchangeSource = .sunat,
        rateType: RateType = .sell,
        customRate: Double? = nil
    ) -> Double {
        CurrencyConverterService.shared.convert(
            amount: amount,
            from: from,
            to: to,
            source: source,
            rateType: rateType,
            customRate: customRate
        )
    }
    
    public func refreshExchangeRates() async {
        await CurrencyConverterService.shared.fetchLiveRates()
    }
    
    public func recordInAppScreenshot() {
        ScreenshotAutoDetectorService.shared.recordInAppScreenshot()
    }
    
    public func consumePendingLaunchAction() -> PendingLaunchAction? {
        AppGroupBridge.shared.consumePendingLaunchAction()
    }
    
    public func refreshPhotoAuthorizationStatus() {
        ScreenshotAutoDetectorService.shared.refreshAuthorizationStatus()
    }
    
    public func requestPhotoAuthorization(completion: @escaping (Bool) -> Void = { _ in }) {
        ScreenshotAutoDetectorService.shared.requestAuthorization(completion: completion)
    }
    
    public func checkRecentScreenshots(forceManualScan: Bool = false) {
        let processed = Set(processedAssetIDs)
        let existingAssets = Set(transactions.compactMap { $0.sourceAssetID })
        let detector = ScreenshotAutoDetectorService.shared
        
        if forceManualScan && detector.authorizationStatus == .notDetermined {
            detector.requestAuthorization { [weak self] granted in
                guard granted, let self = self else { return }
                detector.checkRecentScreenshots(
                    settings: self.profile.autoCapture,
                    processedAssetIDs: processed,
                    existingAssetIDs: existingAssets,
                    forceManualScan: true
                )
            }
            return
        }
        
        detector.checkRecentScreenshots(
            settings: profile.autoCapture,
            processedAssetIDs: processed,
            existingAssetIDs: existingAssets,
            forceManualScan: forceManualScan,
            onIgnoreAsset: { [weak self] ignoredID in
                self?.markAssetProcessed(ignoredID)
            }
        )
    }
    
    public func clearScannerStatus() {
        ScreenshotAutoDetectorService.shared.clearStatus()
    }
    
    public func clearPendingDraft() {
        ScreenshotAutoDetectorService.shared.clearPendingDraft()
    }
    
    public func dismissDetectedDraft(_ draft: DetectedReceiptDraft) {
        markAssetProcessed(draft.assetID)
        ScreenshotAutoDetectorService.shared.recordDismissedFingerprint(draft.scanResult.fingerprint)
    }
    
    public func importReceiptFile(url: URL, onError: ((String) -> Void)? = nil) {
        if url.pathExtension.lowercased() == "pdf" {
            ScreenshotAutoDetectorService.shared.createDraftFromPDF(url: url) { _ in }
        } else {
            let needsStop = url.startAccessingSecurityScopedResource()
            defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                if let img = UIImage(data: data) {
                    ScreenshotAutoDetectorService.shared.createDraftFromImage(img, sourceLabel: "Imagen importada (\(url.lastPathComponent))")
                } else {
                    onError?("El archivo seleccionado no es una imagen válida.")
                }
            } catch {
                onError?("No se pudo abrir el archivo: \(error.localizedDescription)")
            }
        }
    }
    
    public func scanReceiptImage(_ image: UIImage, completion: @escaping (ScannedReceiptResult) -> Void) {
        ReceiptScannerService.shared.scanReceipt(image: image, completion: completion)
    }
    
    public func scanReceiptPDF(url: URL, completion: @escaping (ScannedReceiptResult) -> Void) {
        ReceiptScannerService.shared.scanPDF(url: url, completion: completion)
    }
    
    public func exportPDFReport() -> URL? {
        PDFReportGenerator.generateReport(
            baseCurrency: baseCurrency,
            netBalance: netBalanceInBaseCurrency,
            totalIncome: totalIncomeInBaseCurrency,
            totalExpense: totalExpenseInBaseCurrency,
            transactions: transactions
        )
    }
    
    #if DEBUG
    public func presentDebugOCRConfirmDraft() {
        let scan = ScannedReceiptResult(
            title: "Pago AWS & Cloud Hosting",
            supplierOrClient: "Amazon Web Services",
            amount: 42.50,
            currency: .usd,
            date: Date(),
            hasDetectedExactDate: true,
            datePrecision: .exactDateTime,
            suggestedType: .expense,
            suggestedCategory: "Servicios Digitales & SaaS",
            operationCode: "OP-948215",
            fingerprint: "debug-ocr-preview",
            rawText: "AMAZON WEB SERVICES\nTOTAL USD 42.50",
            isLikelyFinancialDocument: true
        )
        let draft = DetectedReceiptDraft(
            sourceLabel: "Captura detectada automáticamente (Apple Vision OCR)",
            assetID: nil,
            assetCreationDate: Date(),
            previewImage: nil,
            pdfURL: nil,
            scanResult: scan,
            windowSeconds: 120
        )
        ScreenshotAutoDetectorService.shared.pendingDraft = draft
        pendingDetectedDraft = draft
    }
    #endif
    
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
