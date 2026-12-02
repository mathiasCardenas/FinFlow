import Foundation
import Combine
import CryptoKit

public struct AuthSession: Codable {
    public let accessToken: String
    public let refreshToken: String
    public let userId: String
    public let email: String
}

public enum AuthError: LocalizedError {
    case invalidCredentials
    case email2FARequired(email: String)
    case serverError(String)
    case notConfigured
    
    public var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Correo o contraseña incorrectos."
        case .email2FARequired:
            return "Se envió un código de verificación a tu correo."
        case .serverError(let msg):
            return msg
        case .notConfigured:
            return "Supabase aún no está configurado en SupabaseConfig.swift."
        }
    }
}

public final class SupabaseService: ObservableObject {
    public static let shared = SupabaseService()
    
    public static let demoEmail = "demo@finflow.ai"
    public static let demoPassword = "DemoFinFlow2026!"
    
    @Published public var isAuthenticated: Bool = false
    @Published public var currentUserId: String? = nil
    @Published public var currentEmail: String? = nil
    @Published public var pendingEmail2FA: String? = nil
    @Published public var isEmail2FAEnabled: Bool = false
    @Published public var isSyncing: Bool = false
    @Published public var lastSyncDate: Date? = nil
    @Published public var lastSyncError: String? = nil
    
    private init() {
        restoreSession()
    }
    
    public func restoreSession() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("UI_TEST_DEMO_MODE") {
            self.currentUserId = "demo_user_finflow"
            self.currentEmail = Self.demoEmail
            self.isEmail2FAEnabled = false
            self.isAuthenticated = true
            return
        }
        #endif
        if let token = KeychainService.shared.read(forKey: "access_token"),
           !token.isEmpty,
           let uid = KeychainService.shared.read(forKey: "user_id"),
           let email = KeychainService.shared.read(forKey: "user_email") {
            self.currentUserId = uid
            self.currentEmail = email
            self.isEmail2FAEnabled = KeychainService.shared.read(forKey: "email_2fa_\(uid)") == "1"
            self.isAuthenticated = true
        }
    }
    
    public func signUp(email: String, password: String) async throws {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard SupabaseConfig.isConfigured else {
            // Modo local seguro mientras se configuran las llaves de Supabase
            let uid = "local_" + sha256(cleanEmail).prefix(16)
            saveLocalAccount(email: cleanEmail, password: password, userId: uid)
            await MainActor.run {
                self.persistSession(AuthSession(accessToken: "local_jwt_\(UUID().uuidString)", refreshToken: "local_rt", userId: uid, email: cleanEmail))
            }
            return
        }
        
        let body: [String: Any] = ["email": cleanEmail, "password": password]
        let (data, response) = try await request(path: "/auth/v1/signup", method: "POST", body: body, useJWT: false)
        try validateHTTP(data: data, response: response)
        
        if let session = parseSession(from: data, fallbackEmail: cleanEmail) {
            await MainActor.run { self.persistSession(session) }
        } else {
            throw AuthError.serverError("Cuenta creada. Revisa tu correo para confirmarla (o desactiva 'Confirm email' en Supabase).")
        }
    }
    
    public func signIn(email: String, password: String) async throws {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        
        // Cuenta Demo oficial
        if cleanEmail == Self.demoEmail && password == Self.demoPassword && !SupabaseConfig.isConfigured {
            let demoSession = AuthSession(
                accessToken: "demo_jwt_\(UUID().uuidString)",
                refreshToken: "demo_rt",
                userId: "demo_user_finflow",
                email: Self.demoEmail
            )
            await MainActor.run { self.persistSession(demoSession) }
            return
        }
        
        guard SupabaseConfig.isConfigured else {
            guard verifyLocalAccount(email: cleanEmail, password: password),
                  let uid = KeychainService.shared.read(forKey: "local_uid_\(cleanEmail)") else {
                throw AuthError.invalidCredentials
            }
            let session = AuthSession(accessToken: "local_jwt_\(UUID().uuidString)", refreshToken: "local_rt", userId: uid, email: cleanEmail)
            await MainActor.run { self.persistSession(session) }
            return
        }
        
        let body: [String: Any] = ["email": cleanEmail, "password": password]
        let (data, response) = try await request(path: "/auth/v1/token?grant_type=password", method: "POST", body: body, useJWT: false)
        try validateHTTP(data: data, response: response)
        
        guard let session = parseSession(from: data, fallbackEmail: cleanEmail) else {
            throw AuthError.invalidCredentials
        }
        
        let twoFAEnabled = parseEmail2FAEnabled(from: data)
        if twoFAEnabled {
            try await sendEmailOTP(email: cleanEmail)
            KeychainService.shared.save("1", forKey: "email_2fa_\(session.userId)")
            await MainActor.run {
                self.isEmail2FAEnabled = true
                self.pendingEmail2FA = cleanEmail
                self.isAuthenticated = false
            }
            throw AuthError.email2FARequired(email: cleanEmail)
        }
        
        KeychainService.shared.save("0", forKey: "email_2fa_\(session.userId)")
        await MainActor.run {
            self.isEmail2FAEnabled = false
            self.pendingEmail2FA = nil
            self.persistSession(session)
        }
    }
    
    public func sendEmailOTP(email: String) async throws {
        guard SupabaseConfig.isConfigured else { return }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let body: [String: Any] = [
            "email": cleanEmail,
            "create_user": false
        ]
        let (data, resp) = try await request(path: "/auth/v1/otp", method: "POST", body: body, useJWT: false)
        try validateHTTP(data: data, response: resp)
    }
    
    public func verifyEmailOTP(email: String, code: String) async throws {
        guard SupabaseConfig.isConfigured else {
            await MainActor.run {
                self.pendingEmail2FA = nil
                self.isAuthenticated = true
            }
            return
        }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: [String: Any] = [
            "email": cleanEmail,
            "token": cleanCode,
            "type": "email"
        ]
        let (data, resp) = try await request(path: "/auth/v1/verify", method: "POST", body: body, useJWT: false)
        try validateHTTP(data: data, response: resp)
        
        guard let session = parseSession(from: data, fallbackEmail: cleanEmail) else {
            throw AuthError.serverError("El código no pudo verificarse. Inténtalo de nuevo.")
        }
        KeychainService.shared.save("1", forKey: "email_2fa_\(session.userId)")
        await MainActor.run {
            self.isEmail2FAEnabled = true
            self.pendingEmail2FA = nil
            self.persistSession(session)
        }
    }
    
    public func setEmail2FAEnabled(_ enabled: Bool) async throws {
        guard let uid = currentUserId, !uid.isEmpty else { return }
        if SupabaseConfig.isConfigured && !uid.hasPrefix("local_") {
            let body: [String: Any] = [
                "data": ["email_2fa_enabled": enabled]
            ]
            let (data, resp) = try await authorizedRequest(path: "/auth/v1/user", method: "PUT", jsonObject: body)
            try validateHTTP(data: data, response: resp)
        }
        KeychainService.shared.save(enabled ? "1" : "0", forKey: "email_2fa_\(uid)")
        await MainActor.run {
            self.isEmail2FAEnabled = enabled
        }
    }
    
    public func refreshEmail2FAStatus() async {
        guard SupabaseConfig.isConfigured,
              let uid = currentUserId,
              !uid.isEmpty,
              !uid.hasPrefix("local_") else { return }
        guard let (data, resp) = try? await authorizedRequest(path: "/auth/v1/user", method: "GET", jsonObject: nil),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let meta = json["user_metadata"] as? [String: Any],
              let enabled = meta["email_2fa_enabled"] as? Bool else {
            return
        }
        KeychainService.shared.save(enabled ? "1" : "0", forKey: "email_2fa_\(uid)")
        await MainActor.run {
            self.isEmail2FAEnabled = enabled
        }
    }
    
    public func refreshSessionIfNeeded() async {
        guard SupabaseConfig.isConfigured,
              let refreshToken = KeychainService.shared.read(forKey: "refresh_token"),
              !refreshToken.isEmpty else { return }
        
        let body: [String: Any] = ["refresh_token": refreshToken]
        guard let (data, resp) = try? await request(path: "/auth/v1/token?grant_type=refresh_token", method: "POST", body: body, useJWT: false),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let session = parseSession(from: data, fallbackEmail: currentEmail ?? "") else {
            return
        }
        await MainActor.run { self.persistSession(session) }
    }
    
    public func signOut() {
        KeychainService.shared.clearAllAuth()
        DispatchQueue.main.async {
            self.isAuthenticated = false
            self.currentUserId = nil
            self.currentEmail = nil
            self.pendingEmail2FA = nil
            self.isEmail2FAEnabled = false
            self.lastSyncDate = nil
            self.lastSyncError = nil
        }
    }
    
    public func deleteCloudDataForCurrentUser(userId: String) async throws {
        let emailToClean = currentEmail?.lowercased()
        if SupabaseConfig.isConfigured && !userId.hasPrefix("local_") && userId != "demo_user_finflow" {
            let (rpcData, rpcResp) = try await authorizedRequest(
                path: "/rest/v1/rpc/delete_own_account",
                method: "POST",
                jsonObject: [:]
            )
            if let http = rpcResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                if http.statusCode == 404 {
                    // Respaldo si aún no se ejecutó delete_own_account() en Supabase
                    let (_, txResp) = try await authorizedRequest(path: "/rest/v1/transactions?user_id=eq.\(userId)", method: "DELETE", jsonObject: nil)
                    if let txHttp = txResp as? HTTPURLResponse, !(200...299).contains(txHttp.statusCode) {
                        throw AuthError.serverError("No se pudieron eliminar tus movimientos de la nube.")
                    }
                    _ = try? await authorizedRequest(path: "/rest/v1/budgets?user_id=eq.\(userId)", method: "DELETE", jsonObject: nil)
                    _ = try? await authorizedRequest(path: "/rest/v1/pending_invoices?user_id=eq.\(userId)", method: "DELETE", jsonObject: nil)
                    _ = try? await authorizedRequest(path: "/rest/v1/company_members?user_id=eq.\(userId)", method: "DELETE", jsonObject: nil)
                    let (_, profResp) = try await authorizedRequest(path: "/rest/v1/profiles?user_id=eq.\(userId)", method: "DELETE", jsonObject: nil)
                    if let profHttp = profResp as? HTTPURLResponse, !(200...299).contains(profHttp.statusCode) {
                        throw AuthError.serverError("No se pudo eliminar tu perfil de la nube.")
                    }
                } else {
                    try validateHTTP(data: rpcData, response: rpcResp)
                }
            }
        }
        if let email = emailToClean, !email.isEmpty {
            KeychainService.shared.delete(forKey: "local_pw_\(email)")
            KeychainService.shared.delete(forKey: "local_uid_\(email)")
        }
        if !userId.isEmpty {
            KeychainService.shared.delete(forKey: "email_2fa_\(userId)")
            PersistenceService.shared.deleteLocalData(userId: userId)
        }
        signOut()
    }
    
    // MARK: - Sincronización en la Nube (PostgreSQL / PostgREST + RLS)
    
    public struct CompanyMembershipResult: Codable {
        public let companyId: String
        public let companyName: String
        public let inviteCode: String
        public let role: CompanyRole
    }
    
    public struct CompanyMemberRecord: Identifiable {
        public let id: String
        public let companyId: String
        public let userId: String?
        public let email: String
        public let role: CompanyRole
        public let status: String
    }
    
    public struct RemoteProfileRecord {
        public let displayName: String
        public let entityType: AccountEntityType
        public let individualFocus: IndividualFocus
        public let companyId: String?
        public let companyName: String
        public let companyRole: CompanyRole
        public let baseCurrency: CurrencyCode
        public let monthlyFixedSalary: Double
        public let salaryCurrency: CurrencyCode
        public let salaryPayDay: Int
        public let reservePercentTarget: Double
    }
    
    public func createCompany(name: String, ownerId: String, ownerEmail: String) async throws -> CompanyMembershipResult {
        guard SupabaseConfig.isConfigured else {
            throw AuthError.notConfigured
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let codeSuffix = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(5)).uppercased()
        let inviteCode = "FF-\(codeSuffix)"
        let companyId = UUID().uuidString.lowercased()
        
        let companyBody: [String: Any] = [
            "id": companyId,
            "name": cleanName,
            "invite_code": inviteCode,
            "owner_id": ownerId
        ]
        let (cData, cResp) = try await authorizedRequest(
            path: "/rest/v1/companies",
            method: "POST",
            jsonObject: companyBody,
            extraHeaders: ["Prefer": "return=minimal"]
        )
        try validateHTTP(data: cData, response: cResp)
        
        let memberBody: [String: Any] = [
            "company_id": companyId,
            "user_id": ownerId,
            "email": ownerEmail.lowercased(),
            "role": CompanyRole.admin.rawValue,
            "status": "active",
            "invited_by": ownerId
        ]
        let (mData, mResp) = try await authorizedRequest(
            path: "/rest/v1/company_members",
            method: "POST",
            jsonObject: memberBody,
            extraHeaders: ["Prefer": "return=minimal"]
        )
        try validateHTTP(data: mData, response: mResp)
        
        return CompanyMembershipResult(
            companyId: companyId,
            companyName: cleanName,
            inviteCode: inviteCode,
            role: .admin
        )
    }
    
    public func joinCompanyByCode(_ code: String) async throws -> CompanyMembershipResult {
        guard SupabaseConfig.isConfigured else {
            throw AuthError.notConfigured
        }
        let body: [String: Any] = ["p_invite_code": code.trimmingCharacters(in: .whitespacesAndNewlines)]
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/rpc/join_company_by_code",
            method: "POST",
            jsonObject: body
        )
        try validateHTTP(data: data, response: resp)
        
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cid = json["company_id"] as? String,
              let cname = json["company_name"] as? String,
              let invite = json["invite_code"] as? String,
              let roleStr = json["role"] as? String else {
            throw AuthError.serverError("No se pudo unir a la empresa con ese código.")
        }
        return CompanyMembershipResult(
            companyId: cid,
            companyName: cname,
            inviteCode: invite,
            role: CompanyRole(rawValue: roleStr) ?? .worker
        )
    }
    
    public func claimPendingCompanyInvitations() async throws -> CompanyMembershipResult? {
        guard SupabaseConfig.isConfigured else { return nil }
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/rpc/claim_pending_company_invitations",
            method: "POST",
            jsonObject: [:]
        )
        try validateHTTP(data: data, response: resp)
        
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cid = json["company_id"] as? String,
              let cname = json["company_name"] as? String,
              let invite = json["invite_code"] as? String,
              let roleStr = json["role"] as? String else {
            return nil
        }
        return CompanyMembershipResult(
            companyId: cid,
            companyName: cname,
            inviteCode: invite,
            role: CompanyRole(rawValue: roleStr) ?? .worker
        )
    }
    
    public func fetchCompanyDetails(companyId: String) async throws -> (name: String, inviteCode: String)? {
        guard SupabaseConfig.isConfigured else { return nil }
        let path = "/rest/v1/companies?id=eq.\(companyId)&select=name,invite_code"
        let (data, resp) = try await authorizedRequest(path: path, method: "GET", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let row = rows.first,
              let name = row["name"] as? String,
              let code = row["invite_code"] as? String else {
            return nil
        }
        return (name, code)
    }
    
    public func fetchCompanyMembers(companyId: String) async throws -> [CompanyMemberRecord] {
        guard SupabaseConfig.isConfigured else { return [] }
        let path = "/rest/v1/company_members?company_id=eq.\(companyId)&order=created_at.asc&select=*"
        let (data, resp) = try await authorizedRequest(path: path, method: "GET", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { row in
            guard let id = row["id"] as? String,
                  let cid = row["company_id"] as? String,
                  let email = row["email"] as? String,
                  let roleStr = row["role"] as? String,
                  let status = row["status"] as? String else {
                return nil
            }
            return CompanyMemberRecord(
                id: id,
                companyId: cid,
                userId: row["user_id"] as? String,
                email: email,
                role: CompanyRole(rawValue: roleStr) ?? .worker,
                status: status
            )
        }
    }
    
    public func inviteCompanyMember(companyId: String, email: String, role: CompanyRole, invitedBy: String) async throws {
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let body: [String: Any] = [
            "p_company_id": companyId,
            "p_email": cleanEmail,
            "p_role": role.rawValue
        ]
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/rpc/invite_company_member",
            method: "POST",
            jsonObject: body
        )
        try validateHTTP(data: data, response: resp)
    }
    
    public func updateCompanyMemberRole(memberId: String, role: CompanyRole) async throws {
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }
        let body: [String: Any] = ["role": role.rawValue]
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/company_members?id=eq.\(memberId)",
            method: "PATCH",
            jsonObject: body,
            extraHeaders: ["Prefer": "return=minimal"]
        )
        try validateHTTP(data: data, response: resp)
    }
    
    public func removeCompanyMember(memberId: String) async throws {
        guard SupabaseConfig.isConfigured else { throw AuthError.notConfigured }
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/company_members?id=eq.\(memberId)",
            method: "DELETE",
            jsonObject: nil
        )
        try validateHTTP(data: data, response: resp)
    }
    
    public func fetchProfile(userId: String) async throws -> RemoteProfileRecord? {
        guard SupabaseConfig.isConfigured else { return nil }
        let path = "/rest/v1/profiles?user_id=eq.\(userId)&select=*"
        let (data, resp) = try await authorizedRequest(path: path, method: "GET", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
        
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let row = rows.first else {
            return nil
        }
        
        let displayName = row["display_name"] as? String ?? ""
        let entity = AccountEntityType(rawValue: row["entity_type"] as? String ?? "") ?? .individual
        let focus = IndividualFocus(rawValue: row["individual_focus"] as? String ?? "") ?? .freelancer
        let companyId = row["company_id"] as? String
        let companyName = row["company_name"] as? String ?? ""
        let companyRole = CompanyRole(rawValue: row["company_role"] as? String ?? "") ?? .admin
        let baseCurr = CurrencyCode(rawValue: row["base_currency"] as? String ?? "") ?? .pen
        let salary = (row["monthly_fixed_salary"] as? NSNumber)?.doubleValue ?? 0.0
        let salaryCurr = CurrencyCode(rawValue: row["salary_currency"] as? String ?? "") ?? .usd
        let payDay = (row["salary_pay_day"] as? NSNumber)?.intValue ?? 30
        let reservePct = (row["reserve_percent_target"] as? NSNumber)?.doubleValue ?? 20.0
        
        return RemoteProfileRecord(
            displayName: displayName,
            entityType: entity,
            individualFocus: focus,
            companyId: companyId,
            companyName: companyName,
            companyRole: companyRole,
            baseCurrency: baseCurr,
            monthlyFixedSalary: salary,
            salaryCurrency: salaryCurr,
            salaryPayDay: payDay,
            reservePercentTarget: reservePct
        )
    }
    
    public func upsertProfile(userId: String, profile: UserProfile, baseCurrency: CurrencyCode) async throws {
        guard SupabaseConfig.isConfigured else { return }
        let companyIdValue: Any = (profile.companyId?.isEmpty == false) ? profile.companyId! : NSNull()
        let payload: [String: Any] = [
            "user_id": userId,
            "display_name": profile.displayName,
            "entity_type": profile.entityType.rawValue,
            "individual_focus": profile.individualFocus.rawValue,
            "company_id": companyIdValue,
            "company_name": profile.companyName,
            "company_role": profile.companyRole.rawValue,
            "base_currency": baseCurrency.rawValue,
            "monthly_fixed_salary": profile.monthlyFixedSalary,
            "salary_currency": profile.salaryCurrency.rawValue,
            "salary_pay_day": profile.salaryPayDay,
            "reserve_percent_target": profile.reservePercentTarget,
            "updated_at": isoString(from: Date())
        ]
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/profiles?on_conflict=user_id",
            method: "POST",
            jsonObject: payload,
            extraHeaders: ["Prefer": "resolution=merge-duplicates,return=minimal"]
        )
        try validateHTTP(data: data, response: resp)
    }
    
    public func fetchTransactions(userId: String, companyId: String? = nil) async throws -> [TransactionItem] {
        guard SupabaseConfig.isConfigured else { return [] }
        let filter = (companyId?.isEmpty == false) ? "company_id=eq.\(companyId!)" : "user_id=eq.\(userId)&company_id=is.null"
        let path = "/rest/v1/transactions?\(filter)&order=date.desc&select=*"
        let (data, resp) = try await authorizedRequest(path: path, method: "GET", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
        
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        
        return rows.compactMap { row -> TransactionItem? in
            guard let idStr = row["id"] as? String,
                  let uuid = UUID(uuidString: idStr),
                  let title = row["title"] as? String,
                  let typeRaw = row["type"] as? String,
                  let type = TransactionType(rawValue: typeRaw),
                  let origAmount = (row["original_amount"] as? NSNumber)?.doubleValue,
                  let origCurrRaw = row["original_currency"] as? String,
                  let origCurr = CurrencyCode(rawValue: origCurrRaw),
                  let rate = (row["exchange_rate"] as? NSNumber)?.doubleValue,
                  let baseCurrRaw = row["base_currency"] as? String,
                  let baseCurr = CurrencyCode(rawValue: baseCurrRaw),
                  let dateStr = row["date"] as? String,
                  let parsedDate = dateFromISO(dateStr),
                  let catName = row["category_name"] as? String else {
                return nil
            }
            
            let precision = DatePrecision(rawValue: row["date_precision"] as? String ?? "") ?? .exactDateTime
            let supplier = row["supplier_or_client"] as? String ?? ""
            let opCode = row["operation_code"] as? String
            let fingerprint = row["receipt_fingerprint"] as? String
            let notes = row["notes"] as? String ?? ""
            let txCompanyId = row["company_id"] as? String
            let createdBy = row["created_by_email"] as? String
            let rateType: RateType = (type == .income) ? .buy : .sell
            
            return TransactionItem(
                id: uuid,
                title: title,
                type: type,
                originalAmount: origAmount,
                originalCurrency: origCurr,
                exchangeRate: rate,
                exchangeRateSource: "SUNAT Oficial (\(rateType.rawValue))",
                rateType: rateType,
                isManualRate: false,
                baseCurrency: baseCurr,
                date: parsedDate,
                datePrecision: precision,
                categoryName: catName,
                notes: notes,
                isAnomaly: false,
                supplierOrClient: supplier,
                sourceAssetID: nil,
                operationCode: opCode,
                receiptFingerprint: fingerprint,
                companyId: txCompanyId,
                createdByEmail: createdBy
            )
        }
    }
    
    public func upsertTransactions(_ items: [TransactionItem], userId: String) async throws {
        guard SupabaseConfig.isConfigured, !items.isEmpty else { return }
        let rows: [[String: Any]] = items.map { tx in
            let opValue: Any = (tx.operationCode?.isEmpty == false) ? tx.operationCode! : NSNull()
            let fpValue: Any = (tx.receiptFingerprint?.isEmpty == false) ? tx.receiptFingerprint! : NSNull()
            let cidValue: Any = (tx.companyId?.isEmpty == false) ? tx.companyId! : NSNull()
            let creatorValue = tx.createdByEmail ?? (currentEmail ?? "")
            return [
                "id": tx.id.uuidString.lowercased(),
                "user_id": userId,
                "company_id": cidValue,
                "created_by_email": creatorValue,
                "title": tx.title,
                "type": tx.type.rawValue,
                "original_amount": tx.originalAmount,
                "original_currency": tx.originalCurrency.rawValue,
                "exchange_rate": tx.exchangeRate,
                "base_currency": tx.baseCurrency.rawValue,
                "converted_amount": tx.convertedAmount,
                "date": isoString(from: tx.date),
                "date_precision": tx.datePrecision.rawValue,
                "category_name": tx.categoryName,
                "supplier_or_client": tx.supplierOrClient,
                "operation_code": opValue,
                "receipt_fingerprint": fpValue,
                "notes": tx.notes
            ]
        }
        
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/transactions?on_conflict=id",
            method: "POST",
            jsonObject: rows,
            extraHeaders: ["Prefer": "resolution=merge-duplicates,return=minimal"]
        )
        try validateHTTP(data: data, response: resp)
    }
    
    public func deleteTransactions(ids: [UUID], userId: String, companyId: String? = nil) async throws {
        guard SupabaseConfig.isConfigured, !ids.isEmpty else { return }
        let joined = ids.map { $0.uuidString.lowercased() }.joined(separator: ",")
        let ownerFilter = (companyId?.isEmpty == false) ? "company_id=eq.\(companyId!)" : "user_id=eq.\(userId)"
        let path = "/rest/v1/transactions?\(ownerFilter)&id=in.(\(joined))"
        let (data, resp) = try await authorizedRequest(path: path, method: "DELETE", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
    }
    
    // MARK: - Presupuestos y Cuentas Pendientes en la Nube
    
    public func fetchBudgets(userId: String, companyId: String? = nil) async throws -> [CategoryBudget] {
        guard SupabaseConfig.isConfigured else { return [] }
        let filter = (companyId?.isEmpty == false) ? "company_id=eq.\(companyId!)" : "user_id=eq.\(userId)&company_id=is.null"
        let path = "/rest/v1/budgets?\(filter)&select=*"
        let (data, resp) = try await authorizedRequest(path: path, method: "GET", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
        
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { row in
            guard let idStr = row["id"] as? String,
                  let uuid = UUID(uuidString: idStr),
                  let categoryName = row["category_name"] as? String,
                  let limit = (row["monthly_limit"] as? NSNumber)?.doubleValue,
                  let currRaw = row["currency"] as? String,
                  let curr = CurrencyCode(rawValue: currRaw) else {
                return nil
            }
            return CategoryBudget(id: uuid, categoryName: categoryName, monthlyLimit: limit, currency: curr)
        }
    }
    
    public func upsertBudgets(_ items: [CategoryBudget], userId: String, companyId: String? = nil) async throws {
        guard SupabaseConfig.isConfigured, !items.isEmpty else { return }
        let cidValue: Any = (companyId?.isEmpty == false) ? companyId! : NSNull()
        let rows: [[String: Any]] = items.map { b in
            [
                "id": b.id.uuidString.lowercased(),
                "user_id": userId,
                "company_id": cidValue,
                "category_name": b.categoryName,
                "monthly_limit": b.monthlyLimit,
                "currency": b.currency.rawValue,
                "updated_at": isoString(from: Date())
            ]
        }
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/budgets?on_conflict=id",
            method: "POST",
            jsonObject: rows,
            extraHeaders: ["Prefer": "resolution=merge-duplicates,return=minimal"]
        )
        try validateHTTP(data: data, response: resp)
    }
    
    public func deleteBudgets(ids: [UUID], userId: String, companyId: String? = nil) async throws {
        guard SupabaseConfig.isConfigured, !ids.isEmpty else { return }
        let joined = ids.map { $0.uuidString.lowercased() }.joined(separator: ",")
        let ownerFilter = (companyId?.isEmpty == false) ? "company_id=eq.\(companyId!)" : "user_id=eq.\(userId)"
        let path = "/rest/v1/budgets?\(ownerFilter)&id=in.(\(joined))"
        let (data, resp) = try await authorizedRequest(path: path, method: "DELETE", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
    }
    
    public func fetchPendingInvoices(userId: String, companyId: String? = nil) async throws -> [PendingInvoice] {
        guard SupabaseConfig.isConfigured else { return [] }
        let filter = (companyId?.isEmpty == false) ? "company_id=eq.\(companyId!)" : "user_id=eq.\(userId)&company_id=is.null"
        let path = "/rest/v1/pending_invoices?\(filter)&order=due_date.asc&select=*"
        let (data, resp) = try await authorizedRequest(path: path, method: "GET", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
        
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { row in
            guard let idStr = row["id"] as? String,
                  let uuid = UUID(uuidString: idStr),
                  let title = row["title"] as? String,
                  let amount = (row["amount"] as? NSNumber)?.doubleValue,
                  let currRaw = row["currency"] as? String,
                  let curr = CurrencyCode(rawValue: currRaw),
                  let typeRaw = row["type"] as? String,
                  let invType = InvoiceType(rawValue: typeRaw),
                  let dueStr = row["due_date"] as? String,
                  let dueDate = dateFromISO(dueStr) else {
                return nil
            }
            return PendingInvoice(
                id: uuid,
                title: title,
                contactName: row["contact_name"] as? String ?? "",
                amount: amount,
                currency: curr,
                type: invType,
                dueDate: dueDate,
                isPaid: row["is_paid"] as? Bool ?? false,
                notes: row["notes"] as? String ?? ""
            )
        }
    }
    
    public func upsertPendingInvoices(_ items: [PendingInvoice], userId: String, companyId: String? = nil) async throws {
        guard SupabaseConfig.isConfigured, !items.isEmpty else { return }
        let cidValue: Any = (companyId?.isEmpty == false) ? companyId! : NSNull()
        let rows: [[String: Any]] = items.map { inv in
            [
                "id": inv.id.uuidString.lowercased(),
                "user_id": userId,
                "company_id": cidValue,
                "title": inv.title,
                "contact_name": inv.contactName,
                "amount": inv.amount,
                "currency": inv.currency.rawValue,
                "type": inv.type.rawValue,
                "due_date": isoString(from: inv.dueDate),
                "is_paid": inv.isPaid,
                "notes": inv.notes,
                "updated_at": isoString(from: Date())
            ]
        }
        let (data, resp) = try await authorizedRequest(
            path: "/rest/v1/pending_invoices?on_conflict=id",
            method: "POST",
            jsonObject: rows,
            extraHeaders: ["Prefer": "resolution=merge-duplicates,return=minimal"]
        )
        try validateHTTP(data: data, response: resp)
    }
    
    public func deletePendingInvoices(ids: [UUID], userId: String, companyId: String? = nil) async throws {
        guard SupabaseConfig.isConfigured, !ids.isEmpty else { return }
        let joined = ids.map { $0.uuidString.lowercased() }.joined(separator: ",")
        let ownerFilter = (companyId?.isEmpty == false) ? "company_id=eq.\(companyId!)" : "user_id=eq.\(userId)"
        let path = "/rest/v1/pending_invoices?\(ownerFilter)&id=in.(\(joined))"
        let (data, resp) = try await authorizedRequest(path: path, method: "DELETE", jsonObject: nil)
        try validateHTTP(data: data, response: resp)
    }
    
    private func authorizedRequest(
        path: String,
        method: String,
        jsonObject: Any?,
        extraHeaders: [String: String] = [:]
    ) async throws -> (Data, URLResponse) {
        let (data, resp) = try await rawRequest(path: path, method: method, jsonObject: jsonObject, useJWT: true, extraHeaders: extraHeaders)
        if (resp as? HTTPURLResponse)?.statusCode == 401 {
            await refreshSessionIfNeeded()
            return try await rawRequest(path: path, method: method, jsonObject: jsonObject, useJWT: true, extraHeaders: extraHeaders)
        }
        return (data, resp)
    }
    
    private func rawRequest(
        path: String,
        method: String,
        jsonObject: Any?,
        useJWT: Bool,
        extraHeaders: [String: String] = [:]
    ) async throws -> (Data, URLResponse) {
        guard let url = URL(string: SupabaseConfig.projectURL + path) else {
            throw AuthError.notConfigured
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        if useJWT, let jwt = KeychainService.shared.read(forKey: "access_token") {
            req.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        }
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let obj = jsonObject {
            req.httpBody = try JSONSerialization.data(withJSONObject: obj)
        }
        return try await URLSession.shared.data(for: req)
    }
    
    private func isoString(from date: Date) -> String {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fmt.string(from: date)
    }
    
    private func dateFromISO(_ string: String) -> Date? {
        let fmtFrac = ISO8601DateFormatter()
        fmtFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = fmtFrac.date(from: string) { return d }
        let fmtStd = ISO8601DateFormatter()
        fmtStd.formatOptions = [.withInternetDateTime]
        return fmtStd.date(from: string)
    }
    
    // MARK: - Helpers
    
    private func parseEmail2FAEnabled(from data: Data) -> Bool {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = json["user"] as? [String: Any],
              let meta = user["user_metadata"] as? [String: Any] else {
            return false
        }
        return (meta["email_2fa_enabled"] as? Bool) ?? false
    }
    
    private func persistSession(_ session: AuthSession) {
        KeychainService.shared.save(session.accessToken, forKey: "access_token")
        KeychainService.shared.save(session.refreshToken, forKey: "refresh_token")
        KeychainService.shared.save(session.userId, forKey: "user_id")
        KeychainService.shared.save(session.email, forKey: "user_email")
        self.currentUserId = session.userId
        self.currentEmail = session.email
        self.isAuthenticated = true
    }
    
    private func parseSession(from data: Data, fallbackEmail: String) -> AuthSession? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessToken = json["access_token"] as? String else {
            return nil
        }
        let refreshToken = json["refresh_token"] as? String ?? ""
        let user = json["user"] as? [String: Any]
        let userId = user?["id"] as? String ?? ""
        let email = user?["email"] as? String ?? fallbackEmail
        return AuthSession(accessToken: accessToken, refreshToken: refreshToken, userId: userId, email: email)
    }
    
    private func request(path: String, method: String, body: [String: Any]?, useJWT: Bool) async throws -> (Data, URLResponse) {
        guard let url = URL(string: SupabaseConfig.projectURL + path) else {
            throw AuthError.notConfigured
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        if useJWT, let jwt = KeychainService.shared.read(forKey: "access_token") {
            req.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        }
        if let body = body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return try await URLSession.shared.data(for: req)
    }
    
    private func validateHTTP(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let msg = (json["error_description"] as? String) ?? (json["msg"] as? String) ?? (json["message"] as? String) {
                throw AuthError.serverError(msg)
            }
            throw AuthError.serverError("Error de servidor (\(http.statusCode)).")
        }
    }
    
    private func saveLocalAccount(email: String, password: String, userId: String) {
        let salt = UUID().uuidString
        let hash = sha256(salt + ":" + password)
        KeychainService.shared.save("\(salt)$\(hash)", forKey: "local_pw_\(email)")
        KeychainService.shared.save(userId, forKey: "local_uid_\(email)")
    }
    
    private func verifyLocalAccount(email: String, password: String) -> Bool {
        guard let stored = KeychainService.shared.read(forKey: "local_pw_\(email)") else { return false }
        let parts = stored.split(separator: "$", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return false }
        return sha256(parts[0] + ":" + password) == parts[1]
    }
    
    private func sha256(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
