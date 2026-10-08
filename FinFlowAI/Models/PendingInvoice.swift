import Foundation

public enum InvoiceType: String, CaseIterable, Codable, Identifiable {
    case payable = "Por Pagar (Proveedor)"
    case receivable = "Por Cobrar (Cliente)"
    
    public var id: String { rawValue }
}

public struct PendingInvoice: Identifiable, Codable {
    public var id: UUID
    public var title: String
    public var contactName: String
    public var amount: Double
    public var currency: CurrencyCode
    public var type: InvoiceType
    public var dueDate: Date
    public var isPaid: Bool
    public var notes: String
    
    public init(
        id: UUID = UUID(),
        title: String,
        contactName: String,
        amount: Double,
        currency: CurrencyCode,
        type: InvoiceType,
        dueDate: Date,
        isPaid: Bool = false,
        notes: String = ""
    ) {
        self.id = id
        self.title = title
        self.contactName = contactName
        self.amount = amount
        self.currency = currency
        self.type = type
        self.dueDate = dueDate
        self.isPaid = isPaid
        self.notes = notes
    }
}
