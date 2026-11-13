import Foundation
import UIKit

public class PDFReportGenerator {
    public static func generateReport(
        baseCurrency: CurrencyCode,
        netBalance: Double,
        totalIncome: Double,
        totalExpense: Double,
        transactions: [TransactionItem]
    ) -> URL? {
        let pdfMetaData = [
            kCGPDFContextCreator: "FinFlow AI",
            kCGPDFContextAuthor: "FinFlow AI iOS",
            kCGPDFContextTitle: "Reporte Financiero Consolidado"
        ]
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = pdfMetaData as [String: Any]
        
        let pageWidth = 8.5 * 72.0
        let pageHeight = 11.0 * 72.0
        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("Reporte_FinFlow_AI.pdf")
        
        do {
            try renderer.writePDF(to: tempURL) { context in
                context.beginPage()
                
                var currentY: CGFloat = 50.0
                
                // Título
                let title = "FINFLOW AI - REPORTE FINANCIERO"
                let titleAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 22, weight: .bold),
                    .foregroundColor: UIColor.systemIndigo
                ]
                title.draw(at: CGPoint(x: 50, y: currentY), withAttributes: titleAttributes)
                
                currentY += 30
                
                // Subtítulo con fecha
                let dateFormatter = DateFormatter()
                dateFormatter.dateStyle = .medium
                dateFormatter.timeStyle = .short
                let dateStr = "Generado el: \(dateFormatter.string(from: Date())) | Moneda Base: \(baseCurrency.flag) \(baseCurrency.rawValue)"
                let subAttributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 11, weight: .regular),
                    .foregroundColor: UIColor.secondaryLabel
                ]
                dateStr.draw(at: CGPoint(x: 50, y: currentY), withAttributes: subAttributes)
                
                currentY += 35
                
                // Resumen Ejecutivo
                let summaryBox = CGRect(x: 50, y: currentY, width: pageWidth - 100, height: 75)
                let boxPath = UIBezierPath(roundedRect: summaryBox, cornerRadius: 8)
                UIColor.systemGray6.setFill()
                boxPath.fill()
                
                let balanceText = "Balance Neto: \(baseCurrency.symbol) \(String(format: "%.2f", netBalance)) \(baseCurrency.rawValue)"
                let incomeText = "Ingresos: \(baseCurrency.symbol) \(String(format: "%.2f", totalIncome))"
                let expenseText = "Gastos: \(baseCurrency.symbol) \(String(format: "%.2f", totalExpense))"
                
                let balanceAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 14, weight: .bold),
                    .foregroundColor: UIColor.label
                ]
                let incomeAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12, weight: .medium),
                    .foregroundColor: UIColor.systemGreen
                ]
                let expenseAttr: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12, weight: .medium),
                    .foregroundColor: UIColor.systemRed
                ]
                
                balanceText.draw(at: CGPoint(x: 65, y: currentY + 15), withAttributes: balanceAttr)
                incomeText.draw(at: CGPoint(x: 65, y: currentY + 45), withAttributes: incomeAttr)
                expenseText.draw(at: CGPoint(x: 250, y: currentY + 45), withAttributes: expenseAttr)
                
                currentY += 100
                
                // Cabecera de la tabla
                let tableHeader = "HISTORIAL DE MOVIMIENTOS RECIENTES"
                tableHeader.draw(at: CGPoint(x: 50, y: currentY), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 13, weight: .bold),
                    .foregroundColor: UIColor.systemIndigo
                ])
                currentY += 25
                
                // Línea divisoria
                let line = UIBezierPath()
                line.move(to: CGPoint(x: 50, y: currentY))
                line.addLine(to: CGPoint(x: pageWidth - 50, y: currentY))
                UIColor.systemGray4.setStroke()
                line.lineWidth = 1
                line.stroke()
                currentY += 10
                
                // Filas de transacciones
                for tx in transactions.prefix(12) {
                    let desc = "\(tx.title) (\(tx.categoryName))"
                    let orig = "\(tx.originalCurrency.flag) \(tx.originalCurrency.symbol)\(String(format: "%.2f", tx.originalAmount))"
                    let conv = "\(tx.type == .income ? "+" : "-")\(baseCurrency.symbol)\(String(format: "%.2f", tx.convertedAmount))"
                    
                    desc.draw(at: CGPoint(x: 50, y: currentY), withAttributes: [
                        .font: UIFont.systemFont(ofSize: 10, weight: .medium),
                        .foregroundColor: UIColor.label
                    ])
                    orig.draw(at: CGPoint(x: 320, y: currentY), withAttributes: [
                        .font: UIFont.systemFont(ofSize: 9, weight: .regular),
                        .foregroundColor: UIColor.secondaryLabel
                    ])
                    conv.draw(at: CGPoint(x: 430, y: currentY), withAttributes: [
                        .font: UIFont.systemFont(ofSize: 10, weight: .bold),
                        .foregroundColor: tx.type == .income ? UIColor.systemGreen : UIColor.systemRed
                    ])
                    
                    currentY += 22
                }
                
                // Pie de página
                let footer = "Documento emitido por FinFlow AI Mobile - Gestión Financiera Inteligente Multimoneda"
                footer.draw(at: CGPoint(x: 50, y: pageHeight - 40), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 8, weight: .regular),
                    .foregroundColor: UIColor.tertiaryLabel
                ])
            }
            return tempURL
        } catch {
            print("Error al generar PDF: \(error)")
            return nil
        }
    }
}
