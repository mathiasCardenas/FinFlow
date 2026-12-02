import SwiftUI
import UniformTypeIdentifiers

public struct AddTransactionView: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var supplierOrClient: String = ""
    @State private var type: TransactionType = .expense
    @State private var amountString: String = ""
    @State private var selectedCurrency: CurrencyCode = .usd
    @State private var categoryName: String = "Servicios Digitales & SaaS"
    @State private var date: Date = Date()
    @State private var datePrecision: DatePrecision = .exactDateTime
    @State private var hasReceiptDate: Bool = false
    @State private var notes: String = ""
    @State private var operationCode: String = ""
    @State private var receiptFingerprint: String? = nil
    
    // Configuración de Tasa de Cambio Inteligente
    @State private var rateType: RateType = .sell
    @State private var exchangeSource: ExchangeSource = .sunat
    @State private var isManualRate: Bool = false
    @State private var customRateString: String = ""
    
    // Escáner OCR e Importación PDF
    @State private var showingImagePicker = false
    @State private var showingFileImporter = false
    @State private var pickerSourceType: UIImagePickerController.SourceType = .camera
    @State private var isScanningReceipt = false
    @State private var scanFeedbackMessage: String? = nil
    @State private var isScanError: Bool = false
    
    // Alerta anti-duplicados
    @State private var potentialDuplicateMatch: FinanceStore.DuplicateMatchResult? = nil

    private var parsedAmount: Double {
        Double(amountString.replacingOccurrences(of: ",", with: ".")) ?? 0.0
    }

    private var liveExchangeRate: Double {
        if isManualRate, let customRate = Double(customRateString.replacingOccurrences(of: ",", with: ".")), customRate > 0 {
            return customRate
        }
        return store.exchangeRate(
            from: selectedCurrency,
            to: store.baseCurrency,
            source: exchangeSource,
            rateType: rateType
        )
    }

    private var calculatedBaseAmount: Double {
        parsedAmount * liveExchangeRate
    }
    
    private var isDetectedAnomaly: Bool {
        guard type == .expense, calculatedBaseAmount > 0 else { return false }
        return store.detectIfAnomaly(amountInBase: calculatedBaseAmount, category: categoryName)
    }

    public var body: some View {
        NavigationStack {
            Form {
                // MARK: - Escáner OCR de Cámara e Importador PDF
                Section("Lectura Inteligente (Apple Vision & PDF)") {
                    Button(action: {
                        showingImagePicker = true
                    }) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.indigo.opacity(0.15))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "camera.viewfinder")
                                    .font(.title3)
                                    .foregroundColor(.indigo)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Escanear Boleta o Galería")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text("Abre cámara con acceso directo a tu galería")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            if isScanningReceipt {
                                ProgressView()
                            } else {
                                Image(systemName: "sparkles")
                                    .foregroundColor(.indigo)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    
                    Button(action: { showingFileImporter = true }) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.blue.opacity(0.15))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "doc.text.viewfinder")
                                    .font(.title3)
                                    .foregroundColor(.blue)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Importar PDF o Imagen Guardada")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.primary)
                                Text("Analiza constancias bancarias en PDF o capturas de Archivos")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                        }
                        .padding(.vertical, 2)
                    }
                    
                    if isScanningReceipt {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Analizando comprobante con Apple Vision...")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    } else if let feedback = scanFeedbackMessage {
                        HStack(spacing: 8) {
                            Image(systemName: isScanError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .foregroundColor(isScanError ? .orange : .green)
                            Text(feedback)
                                .font(.caption)
                                .foregroundColor(isScanError ? .orange : .green)
                        }
                    }
                }
                
                // MARK: - Tipo de Transacción
                Section {
                    Picker("Tipo", selection: $type) {
                        ForEach(TransactionType.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: type) { newType in
                        rateType = (newType == .income) ? .buy : .sell
                    }
                }

                // MARK: - Detalles Principales
                Section("Información de Operación") {
                    TextField("Descripción (ej. Pago Proyecto, Café, AWS)", text: $title)
                    TextField(type == .income ? "Cliente / Entidad" : "Proveedor / Entidad", text: $supplierOrClient)
                    TextField("Nro. Operación (opcional, evita duplicados)", text: $operationCode)
                }

                // MARK: - Monto y Selección Multimoneda
                Section("Monto y Moneda de Origen") {
                    HStack {
                        TextField("Monto (ej. 1500)", text: $amountString)
                            .keyboardType(.decimalPad)
                            .font(.title3)
                            .fontWeight(.bold)

                        Picker("Moneda", selection: $selectedCurrency) {
                            ForEach(CurrencyCode.allCases) { curr in
                                Text("\(curr.flag) \(curr.rawValue)").tag(curr)
                            }
                        }
                    }

                    Picker("Cotización", selection: $rateType) {
                        ForEach(RateType.allCases) { r in
                            Text(r.rawValue).tag(r)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Fuente de Tasa", selection: $exchangeSource) {
                        ForEach(ExchangeSource.allCases) { src in
                            Text(src.rawValue).tag(src)
                        }
                    }

                    Toggle("Personalizar Tasa Manual", isOn: $isManualRate)

                    if isManualRate {
                        HStack {
                            Text("Tasa Personalizada:")
                                .font(.subheadline)
                            Spacer()
                            TextField("ej. 3.78", text: $customRateString)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                        }
                    }
                }

                // MARK: - Previsualización de Conversión y Alertas
                Section("Conversión Automática FinFlow AI") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Moneda Base Destino:")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(store.baseCurrency.flag) \(store.baseCurrency.rawValue)")
                                .font(.subheadline)
                                .fontWeight(.bold)
                        }

                        HStack {
                            Text("Tasa Aplicada (\(exchangeSource.rawValue)):")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("1 \(selectedCurrency.rawValue) = \(String(format: "%.4f", liveExchangeRate)) \(store.baseCurrency.rawValue)")
                                .font(.subheadline)
                                .foregroundColor(isManualRate ? .orange : .indigo)
                                .fontWeight(.semibold)
                        }

                        Divider()

                        HStack {
                            Text("Monto Equivalente Guardado:")
                                .font(.headline)
                                .foregroundColor(.primary)
                            Spacer()
                            Text("\(store.baseCurrency.symbol) \(String(format: "%.2f", calculatedBaseAmount))")
                                .font(.title3)
                                .fontWeight(.bold)
                                .foregroundColor(type == .income ? .green : .indigo)
                        }
                        
                        if isDetectedAnomaly {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                                Text("Alerta IA: Este gasto excede ampliamente el promedio histórico de \(categoryName).")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // MARK: - Categoría y Fecha Exacta
                Section("Clasificación y Fecha Exacta") {
                    Picker("Categoría", selection: $categoryName) {
                        ForEach(store.categories) { cat in
                            Text(cat.name).tag(cat.name)
                        }
                    }

                    DatePicker("Fecha y Hora Exacta", selection: $date, displayedComponents: [.date, .hourAndMinute])
                        .onChange(of: date) { _ in
                            datePrecision = .exactDateTime
                        }
                    if hasReceiptDate {
                        Text(datePrecision == .dateOnly
                             ? "📅 Fecha leída del comprobante (sin hora exacta)"
                             : "📅 Fecha y hora leída del comprobante")
                        .font(.caption)
                        .foregroundColor(.green)
                    }
                    TextField("Notas adicionales", text: $notes)
                }
            }
            .navigationTitle("Nuevo Registro")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                selectedCurrency = store.baseCurrency
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        attemptSaveTransaction()
                    }
                    .disabled(title.isEmpty || parsedAmount <= 0)
                }
            }
            .sheet(isPresented: $showingImagePicker) {
                CameraWithGalleryView { pickedImage in
                    processScannedImage(pickedImage)
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.pdf, .image],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        processImportedURL(url)
                    }
                case .failure(let error):
                    scanFeedbackMessage = "No se pudo importar el archivo: \(error.localizedDescription)"
                    isScanError = true
                }
            }
            .alert("Posible Registro Duplicado", isPresented: Binding(
                get: { potentialDuplicateMatch != nil },
                set: { if !$0 { potentialDuplicateMatch = nil } }
            )) {
                Button("Cancelar (No Duplicar)", role: .cancel) {
                    potentialDuplicateMatch = nil
                }
                Button("Guardar de Todos Modos", role: .destructive) {
                    potentialDuplicateMatch = nil
                    commitSaveTransaction()
                }
            } message: {
                if let dupMatch = potentialDuplicateMatch {
                    let dup = dupMatch.transaction
                    Text("\(dupMatch.reason)\n\nRegistro previo: \"\(dup.title)\" por \(dup.originalCurrency.symbol)\(String(format: "%.2f", dup.originalAmount)) el \(dup.date.formatted(date: .abbreviated, time: .shortened)).")
                }
            }
        }
    }

    private func applyScanResult(_ result: ScannedReceiptResult, sourceNote: String) {
        self.type = result.suggestedType
        self.rateType = (result.suggestedType == .income) ? .buy : .sell
        if !result.title.isEmpty && self.title.isEmpty {
            self.title = result.title
        }
        if !result.supplierOrClient.isEmpty && self.supplierOrClient.isEmpty {
            self.supplierOrClient = result.supplierOrClient
        }
        if let amt = result.amount {
            self.amountString = String(format: "%.2f", amt)
        }
        self.selectedCurrency = result.currency
        self.date = result.date
        self.datePrecision = result.datePrecision
        self.hasReceiptDate = result.hasDetectedExactDate
        self.categoryName = result.suggestedCategory
        self.operationCode = result.operationCode ?? self.operationCode
        self.receiptFingerprint = result.fingerprint
        self.notes = sourceNote
        if let err = result.errorMessage {
            self.scanFeedbackMessage = err
            self.isScanError = true
        } else {
            self.scanFeedbackMessage = "Datos extraídos automáticamente con Apple Vision."
            self.isScanError = false
        }
    }

    private func processScannedImage(_ image: UIImage) {
        isScanningReceipt = true
        store.scanReceiptImage(image) { result in
            isScanningReceipt = false
            applyScanResult(result, sourceNote: "Escaneado con cámara (Apple Vision OCR)")
        }
    }
    
    private func processImportedURL(_ url: URL) {
        isScanningReceipt = true
        if url.pathExtension.lowercased() == "pdf" {
            store.scanReceiptPDF(url: url) { result in
                isScanningReceipt = false
                applyScanResult(result, sourceNote: "Importado desde PDF (\(url.lastPathComponent))")
            }
        } else {
            let needsStop = url.startAccessingSecurityScopedResource()
            defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                store.scanReceiptImage(img) { result in
                    isScanningReceipt = false
                    applyScanResult(result, sourceNote: "Importado desde imagen (\(url.lastPathComponent))")
                }
            } else {
                isScanningReceipt = false
                scanFeedbackMessage = "No se pudo abrir el archivo seleccionado."
                isScanError = true
            }
        }
    }
    
    private func attemptSaveTransaction() {
        if let dupMatch = store.findDuplicateMatch(
            title: title,
            supplierOrClient: supplierOrClient,
            categoryName: categoryName,
            type: type,
            originalAmount: parsedAmount,
            originalCurrency: selectedCurrency,
            date: date,
            datePrecision: datePrecision,
            operationCode: operationCode.isEmpty ? nil : operationCode,
            receiptFingerprint: receiptFingerprint
        ) {
            potentialDuplicateMatch = dupMatch
        } else {
            commitSaveTransaction()
        }
    }

    private func commitSaveTransaction() {
        let newItem = TransactionItem(
            title: title,
            type: type,
            originalAmount: parsedAmount,
            originalCurrency: selectedCurrency,
            exchangeRate: liveExchangeRate,
            exchangeRateSource: isManualRate ? "Manual (Usuario)" : "\(exchangeSource.rawValue) (\(rateType.rawValue))",
            rateType: rateType,
            isManualRate: isManualRate,
            baseCurrency: store.baseCurrency,
            date: date,
            datePrecision: datePrecision,
            categoryName: categoryName,
            notes: notes,
            isAnomaly: isDetectedAnomaly,
            supplierOrClient: supplierOrClient,
            operationCode: operationCode.isEmpty ? nil : operationCode,
            receiptFingerprint: receiptFingerprint
        )

        store.addTransaction(newItem)
        dismiss()
    }
}
