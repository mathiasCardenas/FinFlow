import Foundation
import Combine
import CryptoKit

public struct AuthSession: Codable {
    public let accessToken: String
    public let refreshToken: String
    public let userId: String
    public let email: String
}

public struct MFAEnrollmentResult {
    public let factorId: String
    public let totpSecret: String
    public let qrCodeURI: String
}

public enum AuthError: LocalizedError {
    case invalidCredentials
    case mfaRequired(factorId: String)
    case serverError(String)
    case notConfigured
    
    public var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Correo o contraseña incorrectos."
        case .mfaRequired:
            return "Se requiere verificación en dos pasos (2FA)."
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
    @Published public var pendingMFAFactorId: String? = nil
    @Published public var isSyncing: Bool = false
    @Published public var lastSyncDate: Date? = nil
    @Published public var lastSyncError: String? = nil
    
    private init() {
        restoreSession()
    }
    
    public func restoreSession() {
        if let token = KeychainService.shared.read(forKey: "access_token"),
           !token.isEmpty,
           let uid = KeychainService.shared.read(forKey: "user_id"),
           let email = KeychainService.shared.read(forKey: "user_email") {
            self.currentUserId = uid
            self.currentEmail = email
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
        
        await MainActor.run { self.persistSession(session) }
        
        // Verificar si el usuario tiene factor 2FA (TOTP) verificado
        if let factorId = try? await fetchVerifiedTOTPFactorId() {
            await MainActor.run {
                self.pendingMFAFactorId = factorId
                self.isAuthenticated = false
            }
            throw AuthError.mfaRequired(factorId: factorId)
        }
    }
    
    public func verifyMFA(factorId: String, code: String) async throws {
        guard SupabaseConfig.isConfigured else {
            await MainActor.run {
                self.pendingMFAFactorId = nil
                self.isAuthenticated = true
            }
            return
        }
        
        let (chalData, chalResp) = try await request(
            path: "/auth/v1/factors/\(factorId)/challenge",
            method: "POST",
            body: [:],
            useJWT: true
        )
        try validateHTTP(data: chalData, response: chalResp)
        guard let chalJson = try? JSONSerialization.jsonObject(with: chalData) as? [String: Any],
              let challengeId = chalJson["id"] as? String else {
            throw AuthError.serverError("No se pudo iniciar el reto 2FA.")
        }
        
        let verifyBody: [String: Any] = ["challenge_id": challengeId, "code": code]
        let (verData, verResp) = try await request(
            path: "/auth/v1/factors/\(factorId)/verify",
            method: "POST",
            body: verifyBody,
            useJWT: true
        )
        try validateHTTP(data: verData, response: verResp)
        
        if let session = parseSession(from: verData, fallbackEmail: currentEmail ?? "") {
            await MainActor.run {
                self.pendingMFAFactorId = nil
                self.persistSession(session)
            }
        } else {
            await MainActor.run {
                self.pendingMFAFactorId = nil
                self.isAuthenticated = true
            }
        }
    }
    
    public func enrollTOTP() async throws -> MFAEnrollmentResult {
        guard SupabaseConfig.isConfigured else {
            let secret = "FINFLOW2FASECRET"
            return MFAEnrollmentResult(
                factorId: "local_totp",
                totpSecret: secret,
                qrCodeURI: "otpauth://totp/FinFlowAI:\(currentEmail ?? "user")?secret=\(secret)&issuer=FinFlowAI"
            )
        }
        
        let body: [String: Any] = ["factor_type": "totp", "friendly_name": "FinFlow iOS"]
        let (data, resp) = try await request(path: "/auth/v1/factors", method: "POST", body: body, useJWT: true)
        try validateHTTP(data: data, response: resp)
        
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? String,
              let totp = json["totp"] as? [String: Any],
              let secret = totp["secret"] as? String,
              let uri = totp["uri"] as? String else {
            throw AuthError.serverError("No se pudo generar el secreto 2FA.")
        }
        return MFAEnrollmentResult(factorId: id, totpSecret: secret, qrCodeURI: uri)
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
            self.pendingMFAFactorId = nil
            self.lastSyncDate = nil
            self.lastSyncError = nil
        }
    }
    
    public func deleteCloudDataForCurrentUser(userId: String) async throws {
        if SupabaseConfig.isConfigured && !userId.hasPrefix("local_") {
            let (_, txResp) = try await authorizedRequest(path: "/rest/v1/transactions?user_id=eq.\(userId)", method: "DELETE", jsonObject: nil)
            if let http = txResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw AuthError.serverError("No se pudieron eliminar tus movimientos de la nube.")
            }
            let (_, profResp) = try await authorizedRequest(path: "/rest/v1/profiles?user_id=eq.\(userId)", method: "DELETE", jsonObject: nil)
            if let http = profResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw AuthError.serverError("No se pudo eliminar tu perfil de la nube.")
            }
        }
        signOut()
    }
    
    // MARK: - Sincronización en la Nube (PostgreSQL / PostgREST + RLS)
    
    public struct RemoteProfileRecord {
        public let displayName: String
        public let entityType: AccountEntityType
        public let individualFocus: IndividualFocus
        public let baseCurrency: CurrencyCode
        public let monthlyFixedSalary: Double
        public let salaryCurrency: CurrencyCode
        public let salaryPayDay: Int
        public let reservePercentTarget: Double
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
        let baseCurr = CurrencyCode(rawValue: row["base_currency"] as? String ?? "") ?? .pen
        let salary = (row["monthly_fixed_salary"] as? NSNumber)?.doubleValue ?? 0.0
        let salaryCurr = CurrencyCode(rawValue: row["salary_currency"] as? String ?? "") ?? .usd
        let payDay = (row["salary_pay_day"] as? NSNumber)?.intValue ?? 30
        let reservePct = (row["reserve_percent_target"] as? NSNumber)?.doubleValue ?? 20.0
        
        return RemoteProfileRecord(
            displayName: displayName,
            entityType: entity,
            individualFocus: focus,
            baseCurrency: baseCurr,
            monthlyFixedSalary: salary,
            salaryCurrency: salaryCurr,
            salaryPayDay: payDay,
            reservePercentTarget: reservePct
        )
    }
    
    public func upsertProfile(userId: String, profile: UserProfile, baseCurrency: CurrencyCode) async throws {
        guard SupabaseConfig.isConfigured else { return }
        let payload: [String: Any] = [
            "user_id": userId,
            "display_name": profile.displayName,
            "entity_type": profile.entityType.rawValue,
            "individual_focus": profile.individualFocus.rawValue,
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
    
    public func fetchTransactions(userId: String) async throws -> [TransactionItem] {
        guard SupabaseConfig.isConfigured else { return [] }
        let path = "/rest/v1/transactions?user_id=eq.\(userId)&order=date.desc&select=*"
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
                receiptFingerprint: fingerprint
            )
        }
    }
    
    public func upsertTransactions(_ items: [TransactionItem], userId: String) async throws {
        guard SupabaseConfig.isConfigured, !items.isEmpty else { return }
        let rows: [[String: Any]] = items.map { tx in
            let opValue: Any = (tx.operationCode?.isEmpty == false) ? tx.operationCode! : NSNull()
            let fpValue: Any = (tx.receiptFingerprint?.isEmpty == false) ? tx.receiptFingerprint! : NSNull()
            return [
                "id": tx.id.uuidString.lowercased(),
                "user_id": userId,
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
    
    public func deleteTransactions(ids: [UUID], userId: String) async throws {
        guard SupabaseConfig.isConfigured, !ids.isEmpty else { return }
        let joined = ids.map { $0.uuidString.lowercased() }.joined(separator: ",")
        let path = "/rest/v1/transactions?user_id=eq.\(userId)&id=in.(\(joined))"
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
    
    private func fetchVerifiedTOTPFactorId() async throws -> String? {
        let (data, resp) = try await request(path: "/auth/v1/user", method: "GET", body: nil, useJWT: true)
        try validateHTTP(data: data, response: resp)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let factors = json["factors"] as? [[String: Any]] else {
            return nil
        }
        return factors.first(where: { ($0["factor_type"] as? String) == "totp" && ($0["status"] as? String) == "verified" })?["id"] as? String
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
