import SwiftUI
import Combine

public struct QuickConfirmTransactionSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    
    public let draft: DetectedReceiptDraft
    public let onComplete: () -> Void
    
    @State private var type: TransactionType
    @State private var title: String
    @State private var supplierOrClient: String
    @State private var amountString: String
    @State private var currency: CurrencyCode
    @State private var categoryName: String
    @State private var date: Date
    @State private var datePrecision: DatePrecision
    @State private var operationCode: String
    @State private var remainingSeconds: Int = 0
    @State private var showingDuplicateAlert = false
    @State private var didSaveTransaction = false
    
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    public init(draft: DetectedReceiptDraft, onComplete: @escaping () -> Void) {
        self.draft = draft
        self.onComplete = onComplete
        
        let scan = draft.scanResult
        _type = State(initialValue: scan.suggestedType)
        _title = State(initialValue: scan.title)
        _supplierOrClient = State(initialValue: scan.supplierOrClient)
        if let amt = scan.amount {
            _amountString = State(initialValue: String(format: "%.2f", amt))
        } else {
            _amountString = State(initialValue: "")
        }
        _currency = State(initialValue: scan.currency)
        _categoryName = State(initialValue: scan.suggestedCategory)
        _date = State(initialValue: scan.date)
        _datePrecision = State(initialValue: scan.datePrecision)
        _operationCode = State(initialValue: scan.operationCode ?? "")
        
        if let created = draft.assetCreationDate, draft.windowSeconds > 0 {
            let elapsed = Date().timeIntervalSince(created)
            let rem = max(Int(draft.windowSeconds - elapsed), 0)
            _remainingSeconds = State(initialValue: rem)
        }
    }
    
    private var parsedAmount: Double {
        Double(amountString.replacingOccurrences(of: ",", with: ".")) ?? 0.0
    }
    
    private var rateType: RateType {
        type == .income ? .buy : .sell
    }
    
    private var liveRate: Double {
        CurrencyConverterService.shared.getExchangeRate(
            from: currency,
            to: store.baseCurrency,
            source: .sunat,
            rateType: rateType
        )
    }
    
    private var potentialDuplicateMatch: FinanceStore.DuplicateMatchResult? {
        guard parsedAmount > 0 else { return nil }
        return store.findDuplicateMatch(
            title: title,
            supplierOrClient: supplierOrClient,
            categoryName: categoryName,
            type: type,
            originalAmount: parsedAmount,
            originalCurrency: currency,
            date: date,
            datePrecision: datePrecision,
            operationCode: operationCode.isEmpty ? nil : operationCode,
            sourceAssetID: draft.assetID,
            receiptFingerprint: draft.scanResult.fingerprint
        )
    }
    
    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Header de Detección Automática + Contador
                    HStack(spacing: 12) {
                        if let img = draft.previewImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 56, height: 74)
                                .cornerRadius(10)
                                .clipped()
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color.indigo.opacity(0.12))
                                    .frame(width: 56, height: 74)
                                Image(systemName: "doc.text.fill")
                                    .font(.title2)
                                    .foregroundColor(.indigo)
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .foregroundColor(.indigo)
                                Text(draft.sourceLabel)
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(.indigo)
                            }
                            
                            if draft.windowSeconds > 0 {
                                Text(remainingSeconds > 0
                                     ? "Ventana activa: \(formatSeconds(remainingSeconds)) restantes"
                                     : "Captura reciente analizada")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            }
                            
                            if !operationCode.isEmpty {
                                Text("Nro. Op: \(operationCode)")
                                    .font(.caption2)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Color.green.opacity(0.12))
                                    .foregroundColor(.green)
                                    .clipShape(Capsule())
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(14)
                    
                    // Aviso de posible duplicado
                    if let dupMatch = potentialDuplicateMatch {
                        let dup = dupMatch.transaction
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Posible duplicado detectado")
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                                    .foregroundColor(.orange)
                                Text("\(dupMatch.reason) Registro previo: \"\(dup.title)\" (\(dup.originalCurrency.symbol)\(String(format: "%.2f", dup.originalAmount))) el \(dup.date.formatted(date: .abbreviated, time: .shortened)).")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(Color.orange.opacity(0.12))
                        .cornerRadius(12)
                    }
                    
                    // Formulario compacto de 1 toque
                    VStack(spacing: 14) {
                        Picker("Tipo", selection: $type) {
                            ForEach(TransactionType.allCases) { t in
                                Text(t.rawValue).tag(t)
                            }
                        }
                        .pickerStyle(.segmented)
                        
                        HStack(spacing: 10) {
                            Picker("Moneda", selection: $currency) {
                                ForEach(CurrencyCode.allCases) { curr in
                                    Text("\(curr.flag) \(curr.rawValue)").tag(curr)
                                }
                            }
                            .frame(width: 115)
                            .padding(.vertical, 8)
                            .background(Color(UIColor.tertiarySystemFill))
                            .cornerRadius(10)
                            
                            TextField("0.00", text: $amountString)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.trailing)
                                .padding(10)
                                .background(Color(UIColor.tertiarySystemFill))
                                .cornerRadius(10)
                        }
                        
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Concepto / Comercio")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("Descripción", text: $title)
                                .padding(10)
                                .background(Color(UIColor.tertiarySystemFill))
                                .cornerRadius(10)
                        }
                        
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Fecha y Hora del Comprobante")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(datePrecisionLabel)
                                    .font(.caption2)
                                    .fontWeight(.semibold)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(datePrecision == .approximate ? Color.orange.opacity(0.14) : Color.green.opacity(0.14))
                                    .foregroundColor(datePrecision == .approximate ? .orange : .green)
                                    .clipShape(Capsule())
                            }
                            DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                                .onChange(of: date) { _ in
                                    datePrecision = .exactDateTime
                                }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        
                        HStack {
                            Text("Categoría")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Spacer()
                            Picker("Categoría", selection: $categoryName) {
                                ForEach(store.categories) { cat in
                                    Text(cat.name).tag(cat.name)
                                }
                            }
                        }
                        
                        if currency != store.baseCurrency {
                            HStack {
                                Text("Equivalente en \(store.baseCurrency.rawValue)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("\(store.baseCurrency.symbol) \(String(format: "%.2f", parsedAmount * liveRate))")
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                                    .foregroundColor(.indigo)
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(16)
                    
                    // Botón principal gigante de confirmación
                    Button(action: attemptConfirm) {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Confirmar y Guardar")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(parsedAmount > 0 && !title.isEmpty ? Color.indigo : Color.gray.opacity(0.4))
                        .foregroundColor(.white)
                        .cornerRadius(16)
                    }
                    .disabled(parsedAmount <= 0 || title.isEmpty)
                    
                    Button(role: .destructive, action: discardDraft) {
                        Text("No es un movimiento / Descartar")
                            .font(.subheadline)
                            .padding(.vertical, 8)
                    }
                }
                .padding()
            }
            .navigationTitle("Confirmación Rápida")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") {
                        discardDraft()
                    }
                }
            }
            .onReceive(timer) { _ in
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                }
            }
            .onDisappear {
                if !didSaveTransaction {
                    store.markAssetProcessed(draft.assetID)
                    ScreenshotAutoDetectorService.shared.recordDismissedFingerprint(draft.scanResult.fingerprint)
                }
            }
            .alert("Movimiento Posiblemente Duplicado", isPresented: $showingDuplicateAlert) {
                Button("No Guardar (Evitar Duplicado)", role: .cancel) {
                    discardDraft()
                }
                Button("Guardar de Todos Modos", role: .destructive) {
                    saveConfirmed()
                }
            } message: {
                if let dupMatch = potentialDuplicateMatch {
                    let dup = dupMatch.transaction
                    Text("\(dupMatch.reason)\n\nRegistro previo: \"\(dup.title)\" por \(dup.originalCurrency.symbol)\(String(format: "%.2f", dup.originalAmount)) el \(dup.date.formatted(date: .abbreviated, time: .shortened)). ¿Deseas guardarlo igual?")
                }
            }
        }
    }
    
    private var datePrecisionLabel: String {
        switch datePrecision {
        case .exactDateTime:
            return draft.scanResult.hasDetectedExactDate ? "Leída del comprobante" : "Fecha exacta"
        case .dateOnly:
            return "Fecha leída (sin hora)"
        case .approximate:
            return "Sin fecha en imagen"
        }
    }
    
    private func attemptConfirm() {
        if potentialDuplicateMatch != nil {
            showingDuplicateAlert = true
        } else {
            saveConfirmed()
        }
    }
    
    private func saveConfirmed() {
        let converted = parsedAmount * liveRate
        let isAnom = (type == .expense) && store.detectIfAnomaly(amountInBase: converted, category: categoryName)
        let tx = TransactionItem(
            title: title,
            type: type,
            originalAmount: parsedAmount,
            originalCurrency: currency,
            exchangeRate: liveRate,
            exchangeRateSource: "SUNAT Oficial (\(rateType.rawValue))",
            rateType: rateType,
            isManualRate: false,
            baseCurrency: store.baseCurrency,
            date: date,
            datePrecision: datePrecision,
            categoryName: categoryName,
            notes: "Confirmación rápida (\(draft.sourceLabel))",
            isAnomaly: isAnom,
            supplierOrClient: supplierOrClient,
            sourceAssetID: draft.assetID,
            operationCode: operationCode.isEmpty ? nil : operationCode,
            receiptFingerprint: draft.scanResult.fingerprint
        )
        didSaveTransaction = true
        store.addTransaction(tx)
        onComplete()
        dismiss()
    }
    
    private func discardDraft() {
        store.markAssetProcessed(draft.assetID)
        ScreenshotAutoDetectorService.shared.recordDismissedFingerprint(draft.scanResult.fingerprint)
        onComplete()
        dismiss()
    }
    
    private func formatSeconds(_ secs: Int) -> String {
        let m = secs / 60
        let s = secs % 60
        return String(format: "%02d:%02d", m, s)
    }
}
