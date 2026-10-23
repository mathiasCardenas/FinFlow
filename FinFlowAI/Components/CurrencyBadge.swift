import SwiftUI

public struct CurrencyBadge: View {
    public let currency: CurrencyCode
    public let showRate: Double?
    public let isManual: Bool
    
    public init(currency: CurrencyCode, showRate: Double? = nil, isManual: Bool = false) {
        self.currency = currency
        self.showRate = showRate
        self.isManual = isManual
    }
    
    public var body: some View {
        HStack(spacing: 4) {
            Text(currency.flag)
                .font(.caption)
            
            Text(currency.rawValue)
                .font(.system(size: 11, weight: .bold))
            
            if let rate = showRate {
                Text("• TC \(String(format: "%.2f", rate))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(isManual ? .orange : .secondary)
            }
            
            if isManual {
                Image(systemName: "pencil.circle.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.orange)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(isManual ? Color.orange.opacity(0.12) : Color.secondary.opacity(0.12))
        .clipShape(Capsule())
        .fixedSize(horizontal: true, vertical: true)
    }
}
