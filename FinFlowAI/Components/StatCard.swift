import SwiftUI

public struct StatCard: View {
    public let title: String
    public let amount: Double
    public let currencySymbol: String
    public let currencyCode: String
    public let icon: String
    public let gradientColors: [Color]
    public let isPositive: Bool?
    
    public init(
        title: String,
        amount: Double,
        currencySymbol: String,
        currencyCode: String,
        icon: String,
        gradientColors: [Color],
        isPositive: Bool? = nil
    ) {
        self.title = title
        self.amount = amount
        self.currencySymbol = currencySymbol
        self.currencyCode = currencyCode
        self.icon = icon
        self.gradientColors = gradientColors
        self.isPositive = isPositive
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(.white.opacity(0.9))
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(currencySymbol)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.white.opacity(0.9))
                
                Text(amount, format: .number.precision(.fractionLength(2)))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                
                Text(currencyCode)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundColor(.white.opacity(0.75))
                    .lineLimit(1)
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(18)
        .shadow(color: gradientColors.first?.opacity(0.3) ?? .clear, radius: 10, x: 0, y: 5)
    }
}
