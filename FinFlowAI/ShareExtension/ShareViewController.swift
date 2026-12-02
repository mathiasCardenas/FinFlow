import UIKit
import SwiftUI
import UniformTypeIdentifiers

@objc(ShareViewController)
class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        
        let rootView = ShareImportRootView(
            extensionContext: extensionContext,
            onFinish: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            },
            onCancel: { [weak self] in
                let err = NSError(domain: "com.finflow.FinFlowAI.Share", code: 0, userInfo: [NSLocalizedDescriptionKey: "Cancelado por el usuario"])
                self?.extensionContext?.cancelRequest(withError: err)
            }
        )
        
        let host = UIHostingController(rootView: rootView)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)
    }
}

private struct ShareImportRootView: View {
    let extensionContext: NSExtensionContext?
    let onFinish: () -> Void
    let onCancel: () -> Void
    
    @State private var isAnalyzing = true
    @State private var errorMessage: String? = nil
    @State private var scanWarning: String? = nil
    @State private var type: TransactionType = .expense
    @State private var title: String = ""
    @State private var supplierOrClient: String = ""
    @State private var amountString: String = ""
    @State private var currency: CurrencyCode = .pen
    @State private var categoryName: String = "Ventas Diarias"
    @State private var date: Date = Date()
    @State private var datePrecision: DatePrecision = .approximate
    @State private var operationCode: String = ""
    @State private var fingerprint: String = ""
    
    private var parsedAmount: Double {
        Double(amountString.replacingOccurrences(of: ",", with: ".")) ?? 0.0
    }
    
    var body: some View {
        NavigationStack {
            Group {
                if isAnalyzing {
                    VStack(spacing: 14) {
                        ProgressView()
                            .scaleEffect(1.3)
                        Text("Analizando comprobante con Apple Vision...")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let err = errorMessage {
                    VStack(spacing: 14) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.largeTitle)
                            .foregroundColor(.orange)
                        Text(err)
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        Button("Cerrar", action: onCancel)
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    Form {
                        if let warning = scanWarning {
                            Section {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(.orange)
                                    Text(warning)
                                        .font(.caption)
                                        .foregroundColor(.orange)
                                }
                            }
                        }
                        
                        Section("Comprobante Detectado") {
                            Picker("Tipo", selection: $type) {
                                ForEach(TransactionType.allCases) { t in
                                    Text(t.rawValue).tag(t)
                                }
                            }
                            .pickerStyle(.segmented)
                            
                            HStack {
                                Picker("Moneda", selection: $currency) {
                                    ForEach(CurrencyCode.allCases) { curr in
                                        Text("\(curr.flag) \(curr.rawValue)").tag(curr)
                                    }
                                }
                                .labelsHidden()
                                
                                TextField("0.00", text: $amountString)
                                    .keyboardType(.decimalPad)
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .multilineTextAlignment(.trailing)
                            }
                            
                            TextField("Concepto / Comercio", text: $title)
                            TextField("Banco / Persona / Cliente", text: $supplierOrClient)
                            
                            if !operationCode.isEmpty {
                                HStack {
                                    Text("Nro. Operación")
                                    Spacer()
                                    Text(operationCode)
                                        .foregroundColor(.indigo)
                                        .fontWeight(.semibold)
                                }
                            }
                        }
                        
                        Section("Fecha Exacta y Categoría") {
                            DatePicker("Fecha y Hora", selection: $date, displayedComponents: [.date, .hourAndMinute])
                            
                            Picker("Categoría", selection: $categoryName) {
                                ForEach(FinancialCategory.defaultCategories) { cat in
                                    Text(cat.name).tag(cat.name)
                                }
                            }
                        }
                        
                        Section {
                            Button(action: confirmAndEnqueue) {
                                HStack {
                                    Spacer()
                                    Label("Confirmar y Guardar en FinFlow AI", systemImage: "checkmark.circle.fill")
                                        .fontWeight(.bold)
                                    Spacer()
                                }
                            }
                            .disabled(parsedAmount <= 0 || title.isEmpty)
                        }
                    }
                }
            }
            .navigationTitle("Enviar a FinFlow AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", action: onCancel)
                }
            }
        }
        .onAppear {
            loadSharedAttachment()
        }
    }
    
    private func loadSharedAttachment() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            isAnalyzing = false
            errorMessage = "No se recibió ningún comprobante."
            return
        }
        
        for item in items {
            guard let attachments = item.attachments else { continue }
            for provider in attachments {
                if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) {
                    provider.loadFileRepresentation(forTypeIdentifier: UTType.pdf.identifier) { url, _ in
                        guard let url = url else {
                            DispatchQueue.main.async {
                                isAnalyzing = false
                                errorMessage = "No se pudo leer el archivo PDF."
                            }
                            return
                        }
                        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(url.lastPathComponent)
                        try? FileManager.default.removeItem(at: tempURL)
                        try? FileManager.default.copyItem(at: url, to: tempURL)
                        ReceiptScannerService.shared.scanPDF(url: tempURL) { result in
                            applyResult(result)
                        }
                    }
                    return
                }
                
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { dataOrURL, _ in
                        var loadedImage: UIImage? = nil
                        if let img = dataOrURL as? UIImage {
                            loadedImage = img
                        } else if let url = dataOrURL as? URL, let data = try? Data(contentsOf: url) {
                            loadedImage = UIImage(data: data)
                        } else if let data = dataOrURL as? Data {
                            loadedImage = UIImage(data: data)
                        }
                        
                        guard let image = loadedImage else {
                            DispatchQueue.main.async {
                                isAnalyzing = false
                                errorMessage = "No se pudo cargar la imagen compartida."
                            }
                            return
                        }
                        
                        ReceiptScannerService.shared.scanReceipt(image: image) { result in
                            applyResult(result)
                        }
                    }
                    return
                }
            }
        }
        
        isAnalyzing = false
        errorMessage = "El elemento compartido no es una imagen ni un PDF compatible."
    }
    
    private func applyResult(_ result: ScannedReceiptResult) {
        self.type = result.suggestedType
        self.title = result.title
        self.supplierOrClient = result.supplierOrClient
        if let amt = result.amount {
            self.amountString = String(format: "%.2f", amt)
        }
        self.currency = result.currency
        self.categoryName = result.suggestedCategory
        self.date = result.date
        self.datePrecision = result.datePrecision
        self.operationCode = result.operationCode ?? ""
        self.fingerprint = result.fingerprint
        self.scanWarning = result.errorMessage
        self.isAnalyzing = false
    }
    
    private func confirmAndEnqueue() {
        let queued = SharedQueuedTransaction(
            title: title,
            supplierOrClient: supplierOrClient,
            type: type,
            originalAmount: parsedAmount,
            originalCurrency: currency,
            date: date,
            datePrecision: datePrecision,
            categoryName: categoryName,
            notes: "Importado desde Compartir iOS",
            operationCode: operationCode.isEmpty ? nil : operationCode,
            receiptFingerprint: fingerprint.isEmpty ? nil : fingerprint
        )
        AppGroupBridge.shared.enqueueSharedTransaction(queued)
        onFinish()
    }
}
