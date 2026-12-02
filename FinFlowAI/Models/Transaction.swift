import Foundation

public enum DatePrecision: String, Codable, CaseIterable {
    case exactDateTime = "Fecha y hora exacta"
    case dateOnly = "Solo fecha (sin hora)"
    case approximate = "Fecha de registro"
}

public struct TransactionItem: Identifiable, Codable {
    public var id: UUID
    public var title: String
    public var type: TransactionType
    public var originalAmount: Double
    public var originalCurrency: CurrencyCode
    public var exchangeRate: Double
    public var exchangeRateSource: String
    public var rateType: RateType
    public var isManualRate: Bool
    public var baseCurrency: CurrencyCode
    public var convertedAmount: Double
    public var date: Date
    public var datePrecision: DatePrecision
    public var categoryName: String
    public var notes: String
    public var isAnomaly: Bool
    public var supplierOrClient: String
    
    // Trazabilidad exacta y prevención de duplicados
    public var sourceAssetID: String?
    public var operationCode: String?
    public var receiptFingerprint: String?
    
    // Modo Empresa multiusuario
    public var companyId: String?
    public var createdByEmail: String?

    public init(
        id: UUID = UUID(),
        title: String,
        type: TransactionType,
        originalAmount: Double,
        originalCurrency: CurrencyCode,
        exchangeRate: Double,
        exchangeRateSource: String = "SUNAT Oficial",
        rateType: RateType = .sell,
        isManualRate: Bool = false,
        baseCurrency: CurrencyCode,
        date: Date = Date(),
        datePrecision: DatePrecision = .exactDateTime,
        categoryName: String,
        notes: String = "",
        isAnomaly: Bool = false,
        supplierOrClient: String = "",
        sourceAssetID: String? = nil,
        operationCode: String? = nil,
        receiptFingerprint: String? = nil,
        companyId: String? = nil,
        createdByEmail: String? = nil
    ) {
        self.id = id
        self.title = title
        self.type = type
        self.originalAmount = originalAmount
        self.originalCurrency = originalCurrency
        self.exchangeRate = exchangeRate
        self.exchangeRateSource = exchangeRateSource
        self.rateType = rateType
        self.isManualRate = isManualRate
        self.baseCurrency = baseCurrency
        self.convertedAmount = originalAmount * exchangeRate
        self.date = date
        self.datePrecision = datePrecision
        self.categoryName = categoryName
        self.notes = notes
        self.isAnomaly = isAnomaly
        self.supplierOrClient = supplierOrClient
        self.sourceAssetID = sourceAssetID
        self.operationCode = operationCode
        self.receiptFingerprint = receiptFingerprint
        self.companyId = companyId
        self.createdByEmail = createdByEmail
    }
    
    private enum CodingKeys: String, CodingKey {
        case id, title, type, originalAmount, originalCurrency, exchangeRate
        case exchangeRateSource, rateType, isManualRate, baseCurrency, convertedAmount
        case date, datePrecision, categoryName, notes, isAnomaly, supplierOrClient
        case sourceAssetID, operationCode, receiptFingerprint
        case companyId, createdByEmail
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        type = try container.decode(TransactionType.self, forKey: .type)
        originalAmount = try container.decode(Double.self, forKey: .originalAmount)
        originalCurrency = try container.decode(CurrencyCode.self, forKey: .originalCurrency)
        exchangeRate = try container.decode(Double.self, forKey: .exchangeRate)
        exchangeRateSource = try container.decodeIfPresent(String.self, forKey: .exchangeRateSource) ?? "SUNAT Oficial"
        rateType = try container.decodeIfPresent(RateType.self, forKey: .rateType) ?? .sell
        isManualRate = try container.decodeIfPresent(Bool.self, forKey: .isManualRate) ?? false
        baseCurrency = try container.decode(CurrencyCode.self, forKey: .baseCurrency)
        convertedAmount = try container.decodeIfPresent(Double.self, forKey: .convertedAmount) ?? (originalAmount * exchangeRate)
        date = try container.decode(Date.self, forKey: .date)
        datePrecision = try container.decodeIfPresent(DatePrecision.self, forKey: .datePrecision) ?? .exactDateTime
        categoryName = try container.decode(String.self, forKey: .categoryName)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        isAnomaly = try container.decodeIfPresent(Bool.self, forKey: .isAnomaly) ?? false
        supplierOrClient = try container.decodeIfPresent(String.self, forKey: .supplierOrClient) ?? ""
        sourceAssetID = try container.decodeIfPresent(String.self, forKey: .sourceAssetID)
        operationCode = try container.decodeIfPresent(String.self, forKey: .operationCode)
        receiptFingerprint = try container.decodeIfPresent(String.self, forKey: .receiptFingerprint)
        companyId = try container.decodeIfPresent(String.self, forKey: .companyId)
        createdByEmail = try container.decodeIfPresent(String.self, forKey: .createdByEmail)
    }
}
