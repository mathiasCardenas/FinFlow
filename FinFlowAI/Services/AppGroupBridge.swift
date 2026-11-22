import Foundation

public struct WidgetFinancialSnapshot: Codable {
    public var netBalance: Double
    public var monthlyIncome: Double
    public var monthlyExpense: Double
    public var baseCurrency: CurrencyCode
    public var profileTitle: String
    public var updatedAt: Date
    
    public init(
        netBalance: Double = 0,
        monthlyIncome: Double = 0,
        monthlyExpense: Double = 0,
        baseCurrency: CurrencyCode = .pen,
        profileTitle: String = "FinFlow AI",
        updatedAt: Date = Date()
    ) {
        self.netBalance = netBalance
        self.monthlyIncome = monthlyIncome
        self.monthlyExpense = monthlyExpense
        self.baseCurrency = baseCurrency
        self.profileTitle = profileTitle
        self.updatedAt = updatedAt
    }
}

public struct SharedQueuedTransaction: Codable, Identifiable {
    public var id: UUID
    public var title: String
    public var supplierOrClient: String
    public var type: TransactionType
    public var originalAmount: Double
    public var originalCurrency: CurrencyCode
    public var date: Date
    public var datePrecision: DatePrecision
    public var categoryName: String
    public var notes: String
    public var operationCode: String?
    public var receiptFingerprint: String?
    
    public init(
        id: UUID = UUID(),
        title: String,
        supplierOrClient: String = "",
        type: TransactionType,
        originalAmount: Double,
        originalCurrency: CurrencyCode,
        date: Date,
        datePrecision: DatePrecision = .exactDateTime,
        categoryName: String,
        notes: String = "",
        operationCode: String? = nil,
        receiptFingerprint: String? = nil
    ) {
        self.id = id
        self.title = title
        self.supplierOrClient = supplierOrClient
        self.type = type
        self.originalAmount = originalAmount
        self.originalCurrency = originalCurrency
        self.date = date
        self.datePrecision = datePrecision
        self.categoryName = categoryName
        self.notes = notes
        self.operationCode = operationCode
        self.receiptFingerprint = receiptFingerprint
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, title, supplierOrClient, type, originalAmount, originalCurrency
        case date, datePrecision, categoryName, notes, operationCode, receiptFingerprint
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        supplierOrClient = try container.decodeIfPresent(String.self, forKey: .supplierOrClient) ?? ""
        type = try container.decode(TransactionType.self, forKey: .type)
        originalAmount = try container.decode(Double.self, forKey: .originalAmount)
        originalCurrency = try container.decode(CurrencyCode.self, forKey: .originalCurrency)
        date = try container.decode(Date.self, forKey: .date)
        datePrecision = try container.decodeIfPresent(DatePrecision.self, forKey: .datePrecision) ?? .exactDateTime
        categoryName = try container.decode(String.self, forKey: .categoryName)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        operationCode = try container.decodeIfPresent(String.self, forKey: .operationCode)
        receiptFingerprint = try container.decodeIfPresent(String.self, forKey: .receiptFingerprint)
    }
}

public enum PendingLaunchAction: String, Codable {
    case expressRegister = "express"
    case scanReceipt = "scan"
    case sharedImport = "shared-import"
}

public final class AppGroupBridge {
    public static let shared = AppGroupBridge()
    public static let appGroupIdentifier = "group.com.finflow.FinFlowAI"
    
    private let snapshotKey = "finflow_widget_snapshot_v1"
    private let launchActionKey = "finflow_pending_launch_action_v1"
    private let baseCurrencyKey = "finflow_base_currency_v1"
    private let queueFileName = "finflow_shared_queue.json"
    
    private init() {}
    
    private var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: Self.appGroupIdentifier) ?? .standard
    }
    
    private var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier)
    }
    
    private var queueFileURL: URL {
        let base = sharedContainerURL ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(queueFileName)
    }
    
    public func saveSnapshot(_ snapshot: WidgetFinancialSnapshot) {
        if let encoded = try? JSONEncoder().encode(snapshot) {
            sharedDefaults.set(encoded, forKey: snapshotKey)
            sharedDefaults.set(snapshot.baseCurrency.rawValue, forKey: baseCurrencyKey)
        }
    }
    
    public func loadSnapshot() -> WidgetFinancialSnapshot {
        guard let data = sharedDefaults.data(forKey: snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetFinancialSnapshot.self, from: data) else {
            return WidgetFinancialSnapshot()
        }
        return decoded
    }
    
    public func loadBaseCurrency() -> CurrencyCode {
        if let raw = sharedDefaults.string(forKey: baseCurrencyKey),
           let code = CurrencyCode(rawValue: raw) {
            return code
        }
        return .pen
    }
    
    public func setPendingLaunchAction(_ action: PendingLaunchAction) {
        sharedDefaults.set(action.rawValue, forKey: launchActionKey)
    }
    
    public func consumePendingLaunchAction() -> PendingLaunchAction? {
        guard let raw = sharedDefaults.string(forKey: launchActionKey),
              let action = PendingLaunchAction(rawValue: raw) else {
            return nil
        }
        sharedDefaults.removeObject(forKey: launchActionKey)
        return action
    }
    
    public func enqueueSharedTransaction(_ item: SharedQueuedTransaction) {
        var existing = loadQueuedTransactions()
        existing.append(item)
        if let data = try? JSONEncoder().encode(existing) {
            try? data.write(to: queueFileURL, options: [.atomicWrite])
        }
    }
    
    public func loadQueuedTransactions() -> [SharedQueuedTransaction] {
        guard let data = try? Data(contentsOf: queueFileURL),
              let items = try? JSONDecoder().decode([SharedQueuedTransaction].self, from: data) else {
            return []
        }
        return items
    }
    
    public func consumeQueuedTransactions() -> [SharedQueuedTransaction] {
        let items = loadQueuedTransactions()
        if !items.isEmpty {
            try? FileManager.default.removeItem(at: queueFileURL)
        }
        return items
    }
}
