import Foundation

public struct CategoryBudget: Identifiable, Codable {
    public var id: UUID
    public var categoryName: String
    public var monthlyLimit: Double
    public var currency: CurrencyCode
    
    public init(id: UUID = UUID(), categoryName: String, monthlyLimit: Double, currency: CurrencyCode = .pen) {
        self.id = id
        self.categoryName = categoryName
        self.monthlyLimit = monthlyLimit
        self.currency = currency
    }
}
