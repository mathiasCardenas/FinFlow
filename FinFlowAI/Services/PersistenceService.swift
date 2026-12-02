import Foundation

public struct AppStoredData: Codable {
    public var baseCurrency: CurrencyCode
    public var transactions: [TransactionItem]
    public var budgets: [CategoryBudget]
    public var pendingInvoices: [PendingInvoice]
    public var profile: UserProfile?
    public var processedAssetIDs: [String]?
    
    public init(
        baseCurrency: CurrencyCode,
        transactions: [TransactionItem],
        budgets: [CategoryBudget],
        pendingInvoices: [PendingInvoice],
        profile: UserProfile? = nil,
        processedAssetIDs: [String]? = nil
    ) {
        self.baseCurrency = baseCurrency
        self.transactions = transactions
        self.budgets = budgets
        self.pendingInvoices = pendingInvoices
        self.profile = profile
        self.processedAssetIDs = processedAssetIDs
    }
}

public class PersistenceService {
    public static let shared = PersistenceService()
    
    private func fileURL(for userId: String?) -> URL {
        let safeId = (userId ?? "default")
            .replacingOccurrences(of: "[^a-zA-Z0-9_\\-]", with: "_", options: .regularExpression)
        let fileName = "finflow_database_\(safeId).json"
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        return paths[0].appendingPathComponent(fileName)
    }
    
    private init() {}
    
    public func save(
        userId: String?,
        baseCurrency: CurrencyCode,
        transactions: [TransactionItem],
        budgets: [CategoryBudget],
        pendingInvoices: [PendingInvoice],
        profile: UserProfile,
        processedAssetIDs: [String]
    ) {
        let data = AppStoredData(
            baseCurrency: baseCurrency,
            transactions: transactions,
            budgets: budgets,
            pendingInvoices: pendingInvoices,
            profile: profile,
            processedAssetIDs: Array(processedAssetIDs.suffix(300))
        )
        do {
            let encoded = try JSONEncoder().encode(data)
            try encoded.write(to: fileURL(for: userId), options: [.atomicWrite, .completeFileProtection])
        } catch {
            print("Error al guardar datos permanentemente en disco: \(error)")
        }
    }
    
    public func load(userId: String?) -> AppStoredData? {
        let url = fileURL(for: userId)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(AppStoredData.self, from: data)
            return decoded
        } catch {
            print("Error al cargar datos desde disco: \(error)")
            return nil
        }
    }
    
    public func deleteLocalData(userId: String?) {
        let url = fileURL(for: userId)
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
