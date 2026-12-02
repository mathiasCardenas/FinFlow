import SwiftUI

public struct TransactionRowView: View {
    public let transaction: TransactionItem
    
    public var body: some View {
        HStack(spacing: 10) {
            // Icono del Tipo / Categoria
            ZStack {
                Circle()
                    .fill(transaction.type == .income ? Color.green.opacity(0.15) : Color.red.opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Image(systemName: transaction.type.iconName)
                    .font(.headline)
                    .foregroundColor(transaction.type.color)
            }
            
            // Descripción y Metadata
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(transaction.title)
                        .font(.body)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    
                    if transaction.isAnomaly {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                }
                
                Text(transaction.categoryName)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Text(transaction.datePrecision == .dateOnly
                     ? "\(transaction.date.formatted(date: .abbreviated, time: .omitted)) (sin hora)"
                     : transaction.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                
                // Badges de Moneda y Entidad
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        CurrencyBadge(
                            currency: transaction.originalCurrency,
                            showRate: transaction.originalCurrency == transaction.baseCurrency ? nil : transaction.exchangeRate,
                            isManual: transaction.isManualRate
                        )
                        
                        if let opCode = transaction.operationCode, !opCode.isEmpty {
                            Text("Op: \(opCode)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.indigo)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.indigo.opacity(0.1))
                                .clipShape(Capsule())
                                .fixedSize(horizontal: true, vertical: true)
                        }
                        
                        if !transaction.supplierOrClient.isEmpty {
                            Text(transaction.supplierOrClient)
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.top, 1)
                
                if transaction.companyId != nil, let author = transaction.createdByEmail, !author.isEmpty {
                    Text("Por: \(author)")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            // Montos (Convertido + Original si difiere)
            VStack(alignment: .trailing, spacing: 3) {
                Text(
                    (transaction.type == .income ? "+" : "-") +
                    transaction.baseCurrency.symbol + " " +
                    String(format: "%.2f", transaction.convertedAmount)
                )
                .font(.callout)
                .fontWeight(.bold)
                .foregroundColor(transaction.type == .income ? .green : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                
                if transaction.originalCurrency != transaction.baseCurrency {
                    Text("Orig: \(transaction.originalCurrency.symbol)\(String(format: "%.2f", transaction.originalAmount)) \(transaction.originalCurrency.rawValue)")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .layoutPriority(1)
        }
        .padding(.vertical, 8)
    }
}
