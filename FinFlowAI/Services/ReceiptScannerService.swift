import Foundation
import UIKit
import Vision
import PDFKit
import CryptoKit
import ImageIO

public struct ScannedReceiptResult {
    public var title: String
    public var supplierOrClient: String
    public var amount: Double?
    public var currency: CurrencyCode
    public var date: Date
    public var hasDetectedExactDate: Bool
    public var datePrecision: DatePrecision
    public var suggestedType: TransactionType
    public var suggestedCategory: String
    public var operationCode: String?
    public var fingerprint: String
    public var rawText: String
    public var isLikelyFinancialDocument: Bool
    public var errorMessage: String?
    
    public init(
        title: String = "Comprobante",
        supplierOrClient: String = "",
        amount: Double? = nil,
        currency: CurrencyCode = .pen,
        date: Date = Date(),
        hasDetectedExactDate: Bool = false,
        datePrecision: DatePrecision = .approximate,
        suggestedType: TransactionType = .expense,
        suggestedCategory: String = "Ventas Diarias",
        operationCode: String? = nil,
        fingerprint: String = "",
        rawText: String = "",
        isLikelyFinancialDocument: Bool = false,
        errorMessage: String? = nil
    ) {
        self.title = title
        self.supplierOrClient = supplierOrClient
        self.amount = amount
        self.currency = currency
        self.date = date
        self.hasDetectedExactDate = hasDetectedExactDate
        self.datePrecision = datePrecision
        self.suggestedType = suggestedType
        self.suggestedCategory = suggestedCategory
        self.operationCode = operationCode
        self.fingerprint = fingerprint
        self.rawText = rawText
        self.isLikelyFinancialDocument = isLikelyFinancialDocument
        self.errorMessage = errorMessage
    }
}

public class ReceiptScannerService {
    public static let shared = ReceiptScannerService()
    
    private init() {}
    
    public func scanReceipt(image: UIImage, fallbackDate: Date = Date(), completion: @escaping (ScannedReceiptResult) -> Void) {
        guard let cgImage = image.cgImage else {
            DispatchQueue.main.async {
                completion(ScannedReceiptResult(date: fallbackDate, errorMessage: "No se pudo procesar la imagen seleccionada."))
            }
            return
        }
        
        let cgOrientation = cgImageOrientation(from: image.imageOrientation)
        
        let request = VNRecognizeTextRequest { request, error in
            guard let observations = request.results as? [VNRecognizedTextObservation], error == nil else {
                DispatchQueue.main.async {
                    completion(ScannedReceiptResult(date: fallbackDate, errorMessage: "Apple Vision no pudo leer el texto de la imagen."))
                }
                return
            }
            
            let recognizedLines = self.groupObservationsIntoRows(observations)
            if recognizedLines.isEmpty {
                DispatchQueue.main.async {
                    completion(ScannedReceiptResult(date: fallbackDate, errorMessage: "No se detectó texto legible en el comprobante. Intenta con mejor iluminación."))
                }
                return
            }
            
            let fullText = recognizedLines.joined(separator: "\n")
            let parsed = self.parseReceiptText(lines: recognizedLines, fullText: fullText, fallbackDate: fallbackDate)
            
            DispatchQueue.main.async {
                completion(parsed)
            }
        }
        
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["es-PE", "en-US", "es-ES"]
        
        DispatchQueue.global(qos: .userInitiated).async {
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: cgOrientation, options: [:])
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async {
                    completion(ScannedReceiptResult(
                        date: fallbackDate,
                        errorMessage: "No se pudo analizar el comprobante con Apple Vision (\(error.localizedDescription))."
                    ))
                }
            }
        }
    }
    
    private func cgImageOrientation(from orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
    
    private func groupObservationsIntoRows(_ observations: [VNRecognizedTextObservation]) -> [String] {
        struct BoxedLine {
            let text: String
            let box: CGRect
        }
        
        let items: [BoxedLine] = observations.compactMap { obs in
            guard let candidate = obs.topCandidates(1).first else { return nil }
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return BoxedLine(text: trimmed, box: obs.boundingBox)
        }
        
        // Vision usa origen abajo-izquierda (mayor midY = más arriba en la boleta)
        let sortedTopToBottom = items.sorted { $0.box.midY > $1.box.midY }
        
        var rows: [[BoxedLine]] = []
        for item in sortedTopToBottom {
            let itemHeight = max(item.box.height, 0.012)
            var placed = false
            for idx in rows.indices {
                let rowBoxes = rows[idx]
                let rowAvgMidY = rowBoxes.map { $0.box.midY }.reduce(0, +) / CGFloat(rowBoxes.count)
                let rowAvgHeight = rowBoxes.map { max($0.box.height, 0.012) }.reduce(0, +) / CGFloat(rowBoxes.count)
                let tolerance = max(itemHeight, rowAvgHeight) * 0.55
                if abs(item.box.midY - rowAvgMidY) <= tolerance {
                    rows[idx].append(item)
                    placed = true
                    break
                }
            }
            if !placed {
                rows.append([item])
            }
        }
        
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }
                .map { $0.text }
                .joined(separator: " ")
        }
    }
    
    public func scanPDF(url: URL, fallbackDate: Date = Date(), completion: @escaping (ScannedReceiptResult) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let needsStop = url.startAccessingSecurityScopedResource()
            defer {
                if needsStop {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            
            guard let pdf = PDFDocument(url: url), pdf.pageCount > 0 else {
                DispatchQueue.main.async {
                    completion(ScannedReceiptResult(
                        title: url.deletingPathExtension().lastPathComponent,
                        date: fallbackDate,
                        errorMessage: "No se pudo abrir el archivo PDF seleccionado o está vacío."
                    ))
                }
                return
            }
            
            var extractedPagesText: [String] = []
            let pageLimit = min(pdf.pageCount, 3)
            for idx in 0..<pageLimit {
                if let pageText = pdf.page(at: idx)?.string, !pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    extractedPagesText.append(pageText)
                }
            }
            
            let combinedText = extractedPagesText.joined(separator: "\n")
            if combinedText.trimmingCharacters(in: .whitespacesAndNewlines).count >= 20 {
                let lines = combinedText
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                let parsed = self.parseReceiptText(lines: lines, fullText: combinedText, fallbackDate: fallbackDate)
                DispatchQueue.main.async {
                    completion(parsed)
                }
                return
            }
            
            if let firstPage = pdf.page(at: 0) {
                let pageBounds = firstPage.bounds(for: .mediaBox)
                let scale: CGFloat = 2.0
                let targetSize = CGSize(width: max(pageBounds.width * scale, 1200), height: max(pageBounds.height * scale, 1600))
                let rendered = firstPage.thumbnail(of: targetSize, for: .mediaBox)
                self.scanReceipt(image: rendered, fallbackDate: fallbackDate, completion: completion)
                return
            }
            
            DispatchQueue.main.async {
                completion(ScannedReceiptResult(
                    title: url.deletingPathExtension().lastPathComponent,
                    date: fallbackDate,
                    errorMessage: "El archivo PDF no contiene texto ni páginas legibles."
                ))
            }
        }
    }
    
    public func parseReceiptText(lines: [String], fullText: String, fallbackDate: Date = Date()) -> ScannedReceiptResult {
        let upperText = fullText.uppercased()
        
        // 1. Detectar Tipo (Ingreso vs Gasto)
        let incomeKeywords = [
            "TE YAPEO", "TE YAPEÓ", "RECIBISTE", "TE TRANSFIRIÓ", "TE TRANSFIRIO",
            "ABONO", "DEPÓSITO", "DEPOSITO", "PAGO RECIBIDO", "COBRO EXITOSO", "INGRESO"
        ]
        let expenseKeywords = [
            "YAPEASTE", "PLINEASTE", "PAGASTE", "COMPRA", "CONSUMO",
            "TRANSFERENCIA EXITOSA", "ENVIASTE", "CARGO", "BOLETA", "FACTURA", "TICKET", "TOTAL A PAGAR", "IMPORTE TOTAL"
        ]
        
        var suggestedType: TransactionType = .expense
        if incomeKeywords.contains(where: { upperText.contains($0) }) {
            suggestedType = .income
        } else if expenseKeywords.contains(where: { upperText.contains($0) }) {
            suggestedType = .expense
        }
        
        // 2. Detectar Moneda
        var detectedCurrency: CurrencyCode = .pen
        if upperText.contains("USD") || upperText.contains("US$") || upperText.contains("US $") || upperText.contains("DOLARES") || upperText.contains("DÓLARES") {
            detectedCurrency = .usd
        } else if upperText.contains("EUR") || upperText.contains("€") || upperText.contains("EUROS") {
            detectedCurrency = .eur
        } else if upperText.contains("GBP") || upperText.contains("£") {
            detectedCurrency = .gbp
        } else if upperText.contains("S/") || upperText.contains("SOLES") || upperText.contains("PEN") {
            detectedCurrency = .pen
        }
        
        // 3. Detectar Monto Total con Prioridad de Anclas + Limpieza de Fechas/Horas/Códigos
        let detectedAmount = detectBestTotalAmount(in: lines)
        
        // 4. Detectar Título y Contraparte
        let ignoredHeaderWords = ["YAPE", "¡YAPEASTE!", "¡TE YAPEÓ!", "BCP", "INTERBANK", "BBVA", "PLIN", "CONSTANCIA", "OPERACIÓN EXITOSA", "OPERACION EXITOSA", "TRANSFERENCIA"]
        let cleanTitleCandidate = lines.first { line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let upper = trimmed.uppercased()
            guard trimmed.count > 2, !isNumber(trimmed) else { return false }
            if upper.hasPrefix("S/") || upper.hasPrefix("$") || upper.hasPrefix("€") { return false }
            return !ignoredHeaderWords.contains(where: { upper == $0 })
        }
        
        var detectedTitle = cleanTitleCandidate ?? (suggestedType == .income ? "Ingreso Bancario" : "Comprobante Escaneado")
        if upperText.contains("COMPANIA HARD DISCOUNT") || upperText.contains("COMPANIA HARO DISCOUNT") || upperText.contains("DISCOUNT S.A.C") || upperText.contains("TIENDASMASS") {
            detectedTitle = "Tiendas Mass"
        } else if detectedTitle.count > 36 {
            detectedTitle = String(detectedTitle.prefix(36))
        }
        
        var counterparty = ""
        if upperText.contains("YAPE") {
            counterparty = "Yape"
            if suggestedType == .income && detectedTitle == "Ingreso Bancario" {
                detectedTitle = "Yape Recibido"
            } else if suggestedType == .expense && detectedTitle == "Comprobante Escaneado" {
                detectedTitle = "Pago con Yape"
            }
        } else if upperText.contains("BCP") {
            counterparty = "Banco BCP"
        } else if upperText.contains("INTERBANK") {
            counterparty = "Interbank"
        } else if upperText.contains("PLIN") {
            counterparty = "Plin"
        } else if upperText.contains("BBVA") {
            counterparty = "BBVA"
        } else {
            counterparty = detectedTitle
        }
        
        // 5. Detectar Fecha y Hora Exacta (soporta Hoy/Ayer, "29 Noviembre", "28 nov. 2026 - 10:00 pm", "25.11.26 19:23")
        let (parsedDate, foundExactDate, datePrecision) = extractExactDateTime(from: lines, fullText: fullText, fallback: fallbackDate)
        
        // 6. Detectar Nro de Operación o Serie-Correlativo de Boleta/Factura
        let opCode = extractOperationCode(from: lines)
        
        // 7. Categoría sugerida
        let suggestedCategory = inferCategory(upperText: upperText, type: suggestedType)
        
        // 8. Fingerprint determinístico (respetando la precisión de fecha disponible)
        let dateBucket: String
        let calendar = Calendar.current
        switch datePrecision {
        case .exactDateTime:
            dateBucket = "\(Int(parsedDate.timeIntervalSince1970 / 60))"
        case .dateOnly:
            let comps = calendar.dateComponents([.year, .month, .day], from: parsedDate)
            dateBucket = "\(comps.year ?? 0)-\(comps.month ?? 0)-\(comps.day ?? 0)"
        case .approximate:
            dateBucket = "nodate"
        }
        let normalizedKey = "\(suggestedType.rawValue)|\(String(format: "%.2f", detectedAmount ?? 0))|\(detectedCurrency.rawValue)|\(opCode ?? "")|\(dateBucket)|\(detectedTitle.lowercased())"
        let digest = SHA256.hash(data: Data(normalizedKey.utf8))
        let fingerprint = digest.map { String(format: "%02x", $0) }.joined().prefix(24).description
        
        // 9. Clasificador anti-falsos-positivos (descarta capturas de la propia app, chats, selfies o paisajes)
        let ownAppMarkers = [
            "ACTIVIDAD RECIENTE MULTIMONEDA", "BALANCE TOTAL CONSOLIDADO",
            "CONFIRMACIÓN RÁPIDA", "NO ES UN MOVIMIENTO / DESCARTAR",
            "FINFLOW AI", "EXPRESS 1-TOQUE", "RADAR FREELANCER", "TU MES HOY"
        ]
        let isOwnAppScreen = ownAppMarkers.contains(where: { upperText.contains($0) })
        let hasCurrencySignal = upperText.contains("S/") || upperText.contains("PEN") ||
            upperText.contains("USD") || upperText.contains("US$") || upperText.contains("$") ||
            upperText.contains("EUR") || upperText.contains("€") ||
            upperText.contains("SOLES") || upperText.contains("DOLARES") || upperText.contains("DÓLARES")
        let financialKeywords = [
            "YAPE", "PLIN", "BCP", "INTERBANK", "BBVA", "SCOTIABANK",
            "BOLETA", "FACTURA", "RUC", "TOTAL", "IMPORTE", "SUBTOTAL",
            "IGV", "I.G.V", "OPERACION", "OPERACIÓN", "YAPEASTE", "TE YAPE",
            "TRANSFERENCIA", "COMPRA", "PAGO", "VUELTO", "RECIBO",
            "COMPROBANTE", "TICKET", "PAYPAL", "WISE", "STRIPE",
            "APPLE PAY", "ABONO", "DEPÓSITO", "DEPOSITO"
        ]
        let hasFinancialKeyword = financialKeywords.contains(where: { upperText.contains($0) })
        let isLikelyReceipt = !isOwnAppScreen && (detectedAmount ?? 0) > 0 && (hasCurrencySignal || hasFinancialKeyword)
        
        let ocrError: String? = (detectedAmount == nil) ? "Se leyó el comprobante, pero no se detectó un monto total claro. Verifícalo antes de guardar." : nil
        
        return ScannedReceiptResult(
            title: detectedTitle,
            supplierOrClient: counterparty,
            amount: detectedAmount,
            currency: detectedCurrency,
            date: parsedDate,
            hasDetectedExactDate: foundExactDate,
            datePrecision: datePrecision,
            suggestedType: suggestedType,
            suggestedCategory: suggestedCategory,
            operationCode: opCode,
            fingerprint: fingerprint,
            rawText: fullText,
            isLikelyFinancialDocument: isLikelyReceipt,
            errorMessage: ocrError
        )
    }
    
    // MARK: - Motor Anti-Errores para Monto Total (Scoring + Validación Cruzada)
    
    private func detectBestTotalAmount(in lines: [String]) -> Double? {
        var scores: [Int: Double] = [:] // key: monto en centavos (evita problemas de flotantes)
        var occurrences: [Int: Int] = [:]
        var maxSubtotalCents: Int = 0
        
        let nonTotalLineMarkers = [
            "VUELTO", "CAMBIO", "OP. EXONERADA", "OP EXONERADA", "EXONERADA",
            "OP. INAFECTA", "OP INAFECTA", "INAFECTA", "OP. GRAVADA", "OP GRAVADA",
            "GRAVADA", "I.G.V", "IGV", "DESCUENTO", "DSCTO", "AHORRO",
            "RUC", "TELEFONO", "TEL.", "SERIE", "RESOLUCION", "RESOLUCIÓN"
        ]
        
        let totalMarkers = [
            "TOTAL A PAGAR", "IMPORTE TOTAL", "MONTO TOTAL", "TOTAL NETO", "TOTAL PAGADO"
        ]
        let paymentMarkers = [
            "TARJ", "EFECTIVO", "PAGADO", "YAPE", "PLIN"
        ]
        
        func toCents(_ value: Double) -> Int {
            Int((value * 100.0).rounded())
        }
        
        func addScore(_ value: Double, points: Int) {
            guard value > 0 else { return }
            let cents = toCents(value)
            scores[cents, default: 0] += Double(points)
        }
        
        // Detectar monto escrito en letras (ej. "DIECISEIS Y 80/100 SOLES")
        let fullUpper = lines.joined(separator: " ").uppercased()
        if let writtenAmount = parseSpanishWrittenAmount(from: fullUpper), writtenAmount > 0 {
            addScore(writtenAmount, points: 10)
        }
        
        for (index, line) in lines.enumerated() {
            let upperLine = line.uppercased()
            let isExcludedLabel = nonTotalLineMarkers.contains(where: { upperLine.contains($0) })
            let isSubtotal = upperLine.contains("SUBTOTAL") || upperLine.contains("SUB-TOTAL")
            let isStrongTotal = totalMarkers.contains(where: { upperLine.contains($0) }) ||
                (upperLine.contains("TOTAL") && !isSubtotal && !isExcludedLabel)
            let isPayment = paymentMarkers.contains(where: { upperLine.contains($0) }) ||
                (upperLine.contains("IMPORTE") && !isStrongTotal && !isExcludedLabel) ||
                (upperLine.contains("NETO") && !isStrongTotal && !isExcludedLabel)
            
            var linePrices = extractCleanPrices(from: line)
            
            // Si la etiqueta de total/pago está sola sin precio en esa fila, mirar la fila inmediata siguiente
            if linePrices.isEmpty && (isStrongTotal || isPayment || isSubtotal) && index + 1 < lines.count {
                let nextPrices = extractCleanPrices(from: lines[index + 1])
                if nextPrices.count == 1 {
                    linePrices = nextPrices
                }
            }
            
            for price in linePrices where price > 0 {
                let cents = toCents(price)
                occurrences[cents, default: 0] += 1
            }
            
            if isSubtotal, let sub = linePrices.last, sub > 0 {
                maxSubtotalCents = max(maxSubtotalCents, toCents(sub))
                addScore(sub, points: 5)
            } else if isStrongTotal {
                for price in linePrices where price > 0 {
                    // Evita premiar fragmentos sueltos tipo "16 1.80" si hay otro mayor o si es un glich obvio
                    addScore(price, points: 10)
                }
            } else if isPayment {
                if let paid = linePrices.last, paid > 0 {
                    addScore(paid, points: 7)
                }
            } else if isExcludedLabel {
                for price in linePrices where price > 0 {
                    addScore(price, points: -12)
                }
            } else {
                // Evita premiar precios unitarios en líneas tipo "2 X 5.40 10.80"
                let isQtyLine = upperLine.contains(" X ")
                if let last = linePrices.last, last > 0 {
                    addScore(last, points: isQtyLine ? 1 : 2)
                }
            }
        }
        
        // Bonificación por repetición independiente y penalización si es muy inferior al SUBTOTAL
        for (cents, count) in occurrences where count > 1 {
            scores[cents, default: 0] += Double(min(count - 1, 4) * 3)
        }
        if maxSubtotalCents > 0 {
            for cents in scores.keys where cents < Int(Double(maxSubtotalCents) * 0.5) {
                scores[cents, default: 0] -= 8
            }
        }
        
        guard let best = scores.max(by: { lhs, rhs in
            if lhs.value == rhs.value {
                return lhs.key < rhs.key
            }
            return lhs.value < rhs.value
        }), best.value > -5 else {
            return nil
        }
        
        return Double(best.key) / 100.0
    }
    
    /// Interpreta montos en letras típicos de boletas peruanas (ej. "DIECISEIS Y 80/100 SOLES" -> 16.80).
    private func parseSpanishWrittenAmount(from upperText: String) -> Double? {
        let pattern = "([A-ZÁÉÍÓÚÑ\\s]{3,50})\\s+(?:Y|CON)\\s+(\\d{2})/100"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: upperText, range: NSRange(location: 0, length: (upperText as NSString).length)),
              match.numberOfRanges >= 3 else {
            return nil
        }
        let ns = upperText as NSString
        let wordsPart = ns.substring(with: match.range(at: 1))
            .folding(options: .diacriticInsensitive, locale: .current)
        let centsStr = ns.substring(with: match.range(at: 2))
        guard let cents = Double(centsStr) else { return nil }
        
        let numberWords: [String: Int] = [
            "CERO": 0, "UN": 1, "UNO": 1, "UNA": 1, "DOS": 2, "TRES": 3, "CUATRO": 4,
            "CINCO": 5, "SEIS": 6, "SIETE": 7, "OCHO": 8, "NUEVE": 9, "DIEZ": 10,
            "ONCE": 11, "DOCE": 12, "TRECE": 13, "CATORCE": 14, "QUINCE": 15,
            "DIECISEIS": 16, "DIECISIETE": 17, "DIECIOCHO": 18, "DIECINUEVE": 19,
            "VEINTE": 20, "VEINTIUNO": 21, "VEINTIDOS": 22, "VEINTITRES": 23,
            "VEINTICUATRO": 24, "VEINTICINCO": 25, "VEINTISEIS": 26, "VEINTISIETE": 27,
            "VEINTIOCHO": 28, "VEINTINUEVE": 29, "TREINTA": 30, "CUARENTA": 40,
            "CINCUENTA": 50, "SESENTA": 60, "SETENTA": 70, "OCHENTA": 80, "NOVENTA": 90,
            "CIEN": 100, "CIENTO": 100, "DOSCIENTOS": 200, "TRESCIENTOS": 300,
            "CUATROCIENTOS": 400, "QUINIENTOS": 500, "SEISCIENTOS": 600,
            "SETECIENTOS": 700, "OCHOCIENTOS": 800, "NOVECIENTOS": 900
        ]
        
        let tokens = wordsPart.components(separatedBy: .whitespaces).filter { !$0.isEmpty && $0 != "Y" }
        var current = 0
        var total = 0
        var matchedAny = false
        for token in tokens {
            if token == "MIL" {
                total += max(current, 1) * 1000
                current = 0
                matchedAny = true
            } else if let val = numberWords[token] {
                current += val
                matchedAny = true
            }
        }
        total += current
        guard matchedAny else { return nil }
        return Double(total) + (cents / 100.0)
    }
    
    /// Enmascara fechas (25.11.26, 25/11/2026), horas (19:23), fracciones (80/100),
    /// porcentajes y códigos largos antes de extraer montos decimales reales.
    private func extractCleanPrices(from line: String) -> [Double] {
        var sanitized = line
        
        // Normaliza espacios OCR alrededor del punto/coma decimal (ej. "16 .80" -> "16.80", "0 .00" -> "0.00")
        if let spaceRegex = try? NSRegularExpression(pattern: "(?<=\\d)\\s*([.,])\\s*(?=\\d{2}(?!\\d))") {
            let range = NSRange(location: 0, length: (sanitized as NSString).length)
            sanitized = spaceRegex.stringByReplacingMatches(in: sanitized, range: range, withTemplate: "$1")
        }
        
        let nonPricePatterns = [
            // Fechas con puntos, barras o guiones (ej. 25.11.26, 25/11/2026, 2026-11-25)
            "\\b\\d{1,4}[./\\-]\\d{1,2}[./\\-]\\d{2,4}\\b",
            // Horas (ej. 19:23, 19:23:05, 7:30 pm)
            "\\b\\d{1,2}:\\d{2}(?::\\d{2})?(?:\\s*(?:am|pm|a\\.m\\.|p\\.m\\.))?\\b",
            // Fracciones de monto en letras (ej. 80/100) o códigos con slash (ej. 2576/002/007)
            "\\b\\d+(?:/\\d+)+\\b",
            // Porcentajes (ej. 18.00%, 10%)
            "\\b\\d+(?:[.,]\\d+)?\\s*%",
            // Tarjetas enmascaradas o códigos de barras largos
            "\\b\\d{4}[*xX]+\\d{4}\\b",
            "\\b\\d{8,}\\b"
        ]
        
        for pattern in nonPricePatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(location: 0, length: (sanitized as NSString).length)
                sanitized = regex.stringByReplacingMatches(in: sanitized, range: range, withTemplate: " ")
            }
        }
        
        // Exige límites estrictos para no cortar subcadenas numéricas (evita extraer "25.11" de "25.11.26")
        let pricePattern = "(?<![0-9.,/\\-])([0-9]{1,3}(?:,[0-9]{3})*(?:\\.[0-9]{2})|[0-9]{1,6}[.,][0-9]{2})(?![0-9.,/\\-])"
        guard let regex = try? NSRegularExpression(pattern: pricePattern) else { return [] }
        
        let nsString = sanitized as NSString
        let matches = regex.matches(in: sanitized, range: NSRange(location: 0, length: nsString.length))
        
        return matches.compactMap { match in
            var raw = nsString.substring(with: match.range)
            if raw.contains(",") && raw.contains(".") {
                raw = raw.replacingOccurrences(of: ",", with: "")
            } else if raw.contains(",") {
                raw = raw.replacingOccurrences(of: ",", with: ".")
            }
            return Double(raw)
        }
    }
    
    private func inferCategory(upperText: String, type: TransactionType) -> String {
        if type == .income {
            if upperText.contains("FREELANCE") || upperText.contains("PROYECTO") || upperText.contains("DESARROLLO") || upperText.contains("SISTEMA") || upperText.contains("APP") {
                return "Proyectos Freelance"
            }
            if upperText.contains("SUELDO") || upperText.contains("HABERES") || upperText.contains("PLANILLA") || upperText.contains("NOMINA") || upperText.contains("NÓMINA") {
                return "Sueldo / Salario"
            }
            return "Ventas Diarias"
        } else {
            if upperText.contains("UBER") || upperText.contains("CABIFY") || upperText.contains("TAXI") || upperText.contains("PEAJE") || upperText.contains("GRIFO") || upperText.contains("PRIMAX") || upperText.contains("REPSOL") {
                return "Transporte & Movilidad"
            }
            if upperText.contains("RAPPI") || upperText.contains("PEDIDOSYA") || upperText.contains("RESTAURANT") || upperText.contains("CAFE") || upperText.contains("CAFÉ") || upperText.contains("STARBUCKS") || upperText.contains("PLAZA VEA") || upperText.contains("TOTTUS") || upperText.contains("WONG") || upperText.contains("TAMBO") || upperText.contains("OXXO") || upperText.contains("MASS") || upperText.contains("HARD DISCOUNT") || upperText.contains("METRO") {
                return "Alimentación & Delivery"
            }
            if upperText.contains("AWS") || upperText.contains("APPLE") || upperText.contains("GOOGLE") || upperText.contains("OPENAI") || upperText.contains("NETFLIX") || upperText.contains("SPOTIFY") || upperText.contains("GITHUB") || upperText.contains("VERCEL") || upperText.contains("MICROSOFT") {
                return "Servicios Digitales & SaaS"
            }
            if upperText.contains("LUZ DEL SUR") || upperText.contains("ENEL") || upperText.contains("SEDAPAL") || upperText.contains("MOVISTAR") || upperText.contains("CLARO") || upperText.contains("ENTEL") || upperText.contains("ALQUILER") {
                return "Vivienda & Servicios"
            }
            if upperText.contains("INKAFARMA") || upperText.contains("MIFARMA") || upperText.contains("CLINICA") || upperText.contains("CLÍNICA") || upperText.contains("FARMACIA") {
                return "Salud & Bienestar"
            }
            return "Alimentación & Delivery"
        }
    }
    
    private func extractOperationCode(from lines: [String]) -> String? {
        let patterns = [
            "(?:NRO\\.?|N°|NO\\.?|NUMERO|NÚMERO)?\\s*(?:DE\\s*)?(?:OPERACI[OÓ]N|OP\\.?|REF\\.?|REFERENCIA|TRANSACCI[OÓ]N)\\s*[:#\\-]?\\s*([A-Z0-9\\-]{4,18})",
            // Serie-correlativo electrónico SUNAT (ej. BBH4-00172558, F001-00012345)
            "\\b([BF][A-Z0-9]{3}-[0-9]{6,10})\\b"
        ]
        for line in lines {
            let upper = line.uppercased()
            for pat in patterns {
                if let regex = try? NSRegularExpression(pattern: pat, options: []) {
                    let ns = upper as NSString
                    if let match = regex.firstMatch(in: upper, range: NSRange(location: 0, length: ns.length)),
                       match.numberOfRanges >= 2 {
                        let code = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !code.isEmpty {
                            return code
                        }
                    }
                }
            }
        }
        return nil
    }
    
    private func extractExactDateTime(from lines: [String], fullText: String, fallback: Date) -> (Date, Bool, DatePrecision) {
        let calendar = Calendar.current
        
        // Ignora la hora solitaria de la barra de estado del iPhone en la primera línea (ej. "11:00")
        let filteredLines = lines.enumerated().compactMap { index, line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if index == 0, lines.count > 3,
               trimmed.range(of: "^\\d{1,2}:\\d{2}$", options: .regularExpression) != nil {
                return nil
            }
            return line
        }
        let cleanText = filteredLines.joined(separator: "\n")
        let lower = cleanText.lowercased()
            .replacingOccurrences(of: "a. m.", with: "am")
            .replacingOccurrences(of: "p. m.", with: "pm")
            .replacingOccurrences(of: "a.m.", with: "am")
            .replacingOccurrences(of: "p.m.", with: "pm")
        
        var dateComponents: DateComponents? = nil
        var matchedDateLine: String? = nil
        
        // A) Fechas numéricas: dd/MM/yyyy, dd-MM-yyyy, dd.MM.yy (ej. 25.11.26)
        let numericDatePattern = "\\b([0-3]?\\d)[/\\-.]([01]?\\d)[/\\-.](\\d{2,4})\\b"
        if let regex = try? NSRegularExpression(pattern: numericDatePattern) {
            for line in filteredLines {
                let l = line.lowercased()
                let ns = l as NSString
                if let match = regex.firstMatch(in: l, range: NSRange(location: 0, length: ns.length)),
                   let day = Int(ns.substring(with: match.range(at: 1))),
                   let month = Int(ns.substring(with: match.range(at: 2))),
                   var year = Int(ns.substring(with: match.range(at: 3))),
                   (1...31).contains(day), (1...12).contains(month) {
                    if year < 100 { year += 2000 }
                    if (2015...2100).contains(year) {
                        dateComponents = DateComponents(year: year, month: month, day: day)
                        matchedDateLine = l
                        break
                    }
                }
            }
        }
        
        let monthMap: [String: Int] = [
            "ene": 1, "jan": 1, "feb": 2, "mar": 3, "abr": 4, "apr": 4,
            "may": 5, "jun": 6, "jul": 7, "ago": 8, "aug": 8,
            "set": 9, "sep": 9, "oct": 10, "nov": 11, "dic": 12, "dec": 12
        ]
        
        // B) Fechas con nombre de mes y año (ej. "28 nov. 2026 - 10:00 pm")
        if dateComponents == nil {
            let textDatePattern = "\\b([0-3]?\\d)\\s*(?:de\\s+)?([a-z]{3})[a-z]*\\.?\\s*(?:de\\s+|del\\s+)?(\\d{4})\\b"
            if let regex = try? NSRegularExpression(pattern: textDatePattern) {
                for line in filteredLines {
                    let l = line.lowercased()
                    let ns = l as NSString
                    if let match = regex.firstMatch(in: l, range: NSRange(location: 0, length: ns.length)),
                       let day = Int(ns.substring(with: match.range(at: 1))),
                       let month = monthMap[ns.substring(with: match.range(at: 2))],
                       let year = Int(ns.substring(with: match.range(at: 3))) {
                        dateComponents = DateComponents(year: year, month: month, day: day)
                        matchedDateLine = l
                        break
                    }
                }
            }
        }
        
        // C) Fechas relativas: "Hoy 3:15 pm", "Ayer 6:31 pm" (Yape)
        if dateComponents == nil {
            let relativePattern = "\\b(hoy|ayer)\\b"
            if let regex = try? NSRegularExpression(pattern: relativePattern) {
                for line in filteredLines {
                    let l = line.lowercased()
                    let ns = l as NSString
                    if let match = regex.firstMatch(in: l, range: NSRange(location: 0, length: ns.length)) {
                        let word = ns.substring(with: match.range(at: 1))
                        let baseDay = (word == "ayer")
                            ? (calendar.date(byAdding: .day, value: -1, to: fallback) ?? fallback)
                            : fallback
                        dateComponents = calendar.dateComponents([.year, .month, .day], from: baseDay)
                        matchedDateLine = l
                        break
                    }
                }
            }
        }
        
        // D) Fechas con día y mes SIN año (ej. BCP: "29 Noviembre", "26 de noviembre")
        if dateComponents == nil {
            let dayMonthOnlyPattern = "\\b([0-3]?\\d)\\s*(?:de\\s+)?(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre|ene|feb|mar|abr|may|jun|jul|ago|set|sep|oct|nov|dic)\\.?\\b"
            if let regex = try? NSRegularExpression(pattern: dayMonthOnlyPattern) {
                for line in filteredLines {
                    let l = line.lowercased()
                    let ns = l as NSString
                    if let match = regex.firstMatch(in: l, range: NSRange(location: 0, length: ns.length)),
                       let day = Int(ns.substring(with: match.range(at: 1))),
                       (1...31).contains(day) {
                        let monthPrefix = String(ns.substring(with: match.range(at: 2)).prefix(3))
                        if let month = monthMap[monthPrefix] {
                            var year = calendar.component(.year, from: fallback)
                            if let candidate = calendar.date(from: DateComponents(year: year, month: month, day: day)),
                               candidate > calendar.date(byAdding: .day, value: 7, to: fallback) ?? fallback {
                                year -= 1
                            }
                            dateComponents = DateComponents(year: year, month: month, day: day)
                            matchedDateLine = l
                            break
                        }
                    }
                }
            }
        }
        
        // Extraer hora exacta (prioriza la línea donde apareció la fecha; si no, busca en el texto limpio)
        func parseTime(in textToSearch: String) -> (Int, Int, Int)? {
            let normalized = textToSearch
                .replacingOccurrences(of: "a. m.", with: "am")
                .replacingOccurrences(of: "p. m.", with: "pm")
                .replacingOccurrences(of: "a.m.", with: "am")
                .replacingOccurrences(of: "p.m.", with: "pm")
            let timePattern = "\\b([0-2]?\\d):([0-5]\\d)(?::([0-5]\\d))?\\s*(am|pm)?\\b"
            guard let regex = try? NSRegularExpression(pattern: timePattern) else { return nil }
            let ns = normalized as NSString
            if let match = regex.firstMatch(in: normalized, range: NSRange(location: 0, length: ns.length)),
               var h = Int(ns.substring(with: match.range(at: 1))),
               let m = Int(ns.substring(with: match.range(at: 2))) {
                var sec = 0
                let sRange = match.range(at: 3)
                if sRange.location != NSNotFound, let s = Int(ns.substring(with: sRange)) {
                    sec = s
                }
                let ampmRange = match.range(at: 4)
                if ampmRange.location != NSNotFound {
                    let ampm = ns.substring(with: ampmRange)
                    if ampm == "pm" && h < 12 { h += 12 }
                    if ampm == "am" && h == 12 { h = 0 }
                }
                if (0...23).contains(h) && (0...59).contains(m) {
                    return (h, m, sec)
                }
            }
            return nil
        }
        
        var extractedTime: (Int, Int, Int)? = nil
        if let dateLine = matchedDateLine {
            extractedTime = parseTime(in: dateLine)
        }
        if extractedTime == nil {
            extractedTime = parseTime(in: lower)
        }
        
        if var comps = dateComponents {
            if let (h, m, s) = extractedTime {
                comps.hour = h
                comps.minute = m
                comps.second = s
                if let composed = calendar.date(from: comps) {
                    return (composed, true, .exactDateTime)
                }
            } else {
                let fallbackComps = calendar.dateComponents([.hour, .minute, .second], from: fallback)
                comps.hour = fallbackComps.hour
                comps.minute = fallbackComps.minute
                comps.second = fallbackComps.second
                if let composed = calendar.date(from: comps) {
                    return (composed, true, .dateOnly)
                }
            }
        } else if let (h, m, s) = extractedTime {
            var comps = calendar.dateComponents([.year, .month, .day], from: fallback)
            comps.hour = h
            comps.minute = m
            comps.second = s
            if let composed = calendar.date(from: comps) {
                return (composed, true, .exactDateTime)
            }
        }
        
        return (fallback, false, .approximate)
    }
    
    private func isNumber(_ string: String) -> Bool {
        Double(string.replacingOccurrences(of: ",", with: ".")) != nil
    }
}
