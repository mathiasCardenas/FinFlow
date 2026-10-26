import SwiftUI
import Charts
import UniformTypeIdentifiers

public struct DashboardView: View {
    @EnvironmentObject var store: FinanceStore
    @ObservedObject private var detector = ScreenshotAutoDetectorService.shared
    @ObservedObject private var auth = SupabaseService.shared
    
    @State private var showingAddTransaction = false
    @State private var showingExpressRegister = false
    @State private var showingFileImporter = false
    @State private var isBalanceVisible = true
    @State private var showingShareSheet = false
    @State private var pdfURL: URL? = nil
    
    private var displayConversionRate: Double {
        CurrencyConverterService.shared.getExchangeRate(from: store.baseCurrency, to: store.displayCurrency)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    
                    // MARK: - Estados en Vivo (IA / Sincronización / Errores)
                    if detector.isScanning {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Analizando comprobante con Apple Vision...")
                                .font(.caption)
                                .fontWeight(.semibold)
                            Spacer()
                        }
                        .padding(12)
                        .background(Color.indigo.opacity(0.12))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                    
                    if let msg = detector.statusMessage {
                        HStack(spacing: 10) {
                            Image(systemName: detector.isErrorStatus ? "exclamationmark.triangle.fill" : "info.circle.fill")
                                .foregroundColor(detector.isErrorStatus ? .orange : .indigo)
                            Text(msg)
                                .font(.caption)
                                .foregroundColor(.primary)
                            Spacer()
                            Button(action: { detector.clearStatus() }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(12)
                        .background((detector.isErrorStatus ? Color.orange : Color.indigo).opacity(0.12))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                    
                    if let syncErr = auth.lastSyncError {
                        HStack(spacing: 10) {
                            Image(systemName: "icloud.slash.fill")
                                .foregroundColor(.orange)
                            Text(syncErr)
                                .font(.caption)
                                .foregroundColor(.primary)
                            Spacer()
                            Button("Reintentar") {
                                store.refreshFromCloud()
                            }
                            .font(.caption)
                            .fontWeight(.bold)
                        }
                        .padding(12)
                        .background(Color.orange.opacity(0.12))
                        .cornerRadius(12)
                        .padding(.horizontal)
                    }
                    
                    // MARK: - Barra Superior Personalizada
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(store.profile.displayName.isEmpty ? "FINFLOW AI" : "Hola, \(store.profile.displayName)")
                                    .font(.caption)
                                    .fontWeight(.black)
                                    .foregroundColor(.indigo)
                                
                                Text(store.profile.entityType == .business
                                     ? (store.profile.companyName.isEmpty ? store.profile.companyRole.rawValue : "\(store.profile.companyName) • \(store.profile.companyRole.rawValue)")
                                     : store.profile.individualFocus.shortTitle)
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Color.indigo.opacity(0.12))
                                    .foregroundColor(.indigo)
                                    .clipShape(Capsule())
                            }
                            
                            HStack(spacing: 6) {
                                Text("Moneda Base:")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                
                                Text("\(store.baseCurrency.flag) \(store.baseCurrency.rawValue)")
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                            }
                        }
                        
                        Spacer()
                        
                        Menu {
                            Picker("Ver Dashboard En:", selection: $store.displayCurrency) {
                                ForEach(CurrencyCode.allCases) { curr in
                                    Text("\(curr.flag) \(curr.rawValue) (\(curr.symbol))").tag(curr)
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "eye.fill")
                                    .font(.caption)
                                Text("Ver en: \(store.displayCurrency.flag) \(store.displayCurrency.rawValue)")
                                    .font(.caption)
                                    .fontWeight(.semibold)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.indigo.opacity(0.12))
                            .foregroundColor(.indigo)
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal)

                    // MARK: - Accesos Ultra Rápidos (0 Fricción)
                    HStack(spacing: 10) {
                        Button(action: { showingExpressRegister = true }) {
                            HStack(spacing: 6) {
                                Image(systemName: "bolt.fill")
                                Text("Express 1-Toque")
                                    .fontWeight(.bold)
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color.indigo)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        
                        Button(action: { showingFileImporter = true }) {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.text.viewfinder")
                                Text("PDF / Foto")
                                    .fontWeight(.semibold)
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color(UIColor.secondarySystemGroupedBackground))
                            .foregroundColor(.indigo)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.indigo.opacity(0.25), lineWidth: 1)
                            )
                        }
                        
                        Button(action: triggerManualScreenshotCheck) {
                            HStack(spacing: 5) {
                                Image(systemName: "camera.metering.spot")
                                Text("Captura")
                                    .fontWeight(.semibold)
                            }
                            .font(.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 11)
                            .background(Color(UIColor.secondarySystemGroupedBackground))
                            .foregroundColor(.primary)
                            .cornerRadius(12)
                        }
                    }
                    .padding(.horizontal)

                    // MARK: - Tarjeta Balance Hero
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("BALANCE TOTAL CONSOLIDADO")
                                .font(.caption)
                                .fontWeight(.bold)
                                .foregroundColor(.white.opacity(0.8))
                            
                            Spacer()
                            
                            Button(action: {
                                withAnimation { isBalanceVisible.toggle() }
                            }) {
                                Image(systemName: isBalanceVisible ? "eye.slash.fill" : "eye.fill")
                                    .foregroundColor(.white.opacity(0.8))
                            }
                        }
                        
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(store.displayCurrency.symbol)
                                .font(.title)
                                .fontWeight(.bold)
                                .foregroundColor(.white.opacity(0.9))
                            
                            if isBalanceVisible {
                                Text(store.netBalanceInDisplayCurrency, format: .number.precision(.fractionLength(2)))
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                            } else {
                                Text("••••••••")
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                            }
                            
                            Text(store.displayCurrency.rawValue)
                                .font(.callout)
                                .fontWeight(.semibold)
                                .foregroundColor(.white.opacity(0.8))
                        }
                        
                        if store.displayCurrency != store.baseCurrency {
                            Text("*(Convertido temporalmente desde Moneda Base \(store.baseCurrency.rawValue))*")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.75))
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.1, green: 0.15, blue: 0.4), Color(red: 0.2, green: 0.35, blue: 0.8)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .cornerRadius(22)
                    .shadow(color: Color.indigo.opacity(0.4), radius: 12, x: 0, y: 6)
                    .padding(.horizontal)

                    // MARK: - Tarjeta Adaptada al Enfoque (Freelancer vs Sueldo Fijo)
                    profileInsightCard
                        .padding(.horizontal)

                    // MARK: - Tarjetas de Resumen (Ingresos vs Gastos)
                    HStack(spacing: 14) {
                        StatCard(
                            title: "Ingresos Totales",
                            amount: store.totalIncomeInDisplayCurrency,
                            currencySymbol: store.displayCurrency.symbol,
                            currencyCode: store.displayCurrency.rawValue,
                            icon: "arrow.down.left.circle.fill",
                            gradientColors: [Color(red: 0.1, green: 0.6, blue: 0.3), Color(red: 0.2, green: 0.8, blue: 0.4)],
                            isPositive: true
                        )
                        
                        StatCard(
                            title: "Gastos Totales",
                            amount: store.totalExpenseInDisplayCurrency,
                            currencySymbol: store.displayCurrency.symbol,
                            currencyCode: store.displayCurrency.rawValue,
                            icon: "arrow.up.right.circle.fill",
                            gradientColors: [Color(red: 0.8, green: 0.25, blue: 0.25), Color(red: 0.95, green: 0.4, blue: 0.4)],
                            isPositive: false
                        )
                    }
                    .padding(.horizontal)

                    // MARK: - Gráfico Nativo Swift Charts (Distribución de Gastos)
                    let categoryExpensesData = store.topExpenseCategories(in: store.displayCurrency)
                    if !categoryExpensesData.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Distribución de Gastos")
                                    .font(.headline)
                                    .fontWeight(.bold)
                                Spacer()
                                Text("Por Categoría")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Chart(categoryExpensesData) { item in
                                BarMark(
                                    x: .value("Monto", item.amount),
                                    y: .value("Categoría", String(item.category.prefix(16)))
                                )
                                .foregroundStyle(LinearGradient(colors: [.indigo, .purple], startPoint: .leading, endPoint: .trailing))
                                .cornerRadius(5)
                            }
                            .frame(height: 160)
                        }
                        .padding(16)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(18)
                        .padding(.horizontal)
                    }

                    // MARK: - FinFlow AI Smart Banner (Alertas de Anomalías)
                    let anomalyCount = store.transactions.filter { $0.isAnomaly }.count
                    if anomalyCount > 0 {
                        HStack(spacing: 12) {
                            Image(systemName: "brain.head.profile")
                                .font(.title2)
                                .foregroundColor(.orange)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("FinFlow AI Insight")
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                                    .foregroundColor(.orange)
                                
                                Text("Se detectó \(anomalyCount) gasto fuera del patrón habitual. Revisa el historial para ver detalles.")
                                    .font(.caption)
                                    .foregroundColor(.primary.opacity(0.8))
                            }
                            Spacer()
                        }
                        .padding(14)
                        .background(Color.orange.opacity(0.12))
                        .cornerRadius(14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                        )
                        .padding(.horizontal)
                    }

                    // MARK: - Lista de Actividad Reciente
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Actividad Reciente Multimoneda")
                                .font(.headline)
                                .fontWeight(.bold)
                            Spacer()
                            NavigationLink(destination: TransactionListView()) {
                                Text("Ver Todo")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundColor(.indigo)
                            }
                        }
                        .padding(.horizontal)
                        
                        if store.transactions.isEmpty {
                            VStack(spacing: 8) {
                                Text("Aún no tienes movimientos registrados")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                Text("Usa Express 1-Toque, importa un PDF o activa la auto-detección de capturas.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(24)
                            .background(Color(UIColor.secondarySystemGroupedBackground))
                            .cornerRadius(16)
                            .padding(.horizontal)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(store.transactions.prefix(4)) { item in
                                    TransactionRowView(transaction: item)
                                        .padding(.horizontal)
                                    Divider()
                                        .padding(.leading, 60)
                                }
                            }
                            .background(Color(UIColor.secondarySystemGroupedBackground))
                            .cornerRadius(16)
                            .padding(.horizontal)
                        }
                    }

                }
                .padding(.vertical)
            }
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    HStack(spacing: 12) {
                        Button(action: exportPDF) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundColor(.indigo)
                        }
                        
                        Button(action: { showingAddTransaction = true }) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundColor(.indigo)
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAddTransaction) {
                AddTransactionView()
            }
            .sheet(isPresented: $showingExpressRegister) {
                QuickExpressRegisterView()
            }
            .sheet(isPresented: $showingShareSheet) {
                if let url = pdfURL {
                    ShareSheet(activityItems: [url])
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.pdf, .image],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    handleImportedFile(url)
                }
            }
        }
    }
    
    // MARK: - Tarjeta Adaptada al Perfil
    @ViewBuilder
    private var profileInsightCard: some View {
        let rate = displayConversionRate
        let sym = store.displayCurrency.symbol
        let monthExpense = store.currentMonthExpenseInBaseCurrency * rate
        
        if store.profile.individualFocus == .fixedSalary {
            let salaryRef = (store.monthlyFixedSalaryInBaseCurrency > 0 ? store.monthlyFixedSalaryInBaseCurrency : store.currentMonthIncomeInBaseCurrency) * rate
            let remaining = salaryRef - monthExpense
            let ratio = salaryRef > 0 ? min(max(monthExpense / salaryRef, 0), 1.0) : 0.0
            let dailyBudget = max(remaining, 0) / Double(store.remainingDaysInCurrentMonth)
            
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Tu Mes Hoy: ¿Cuánto te queda?", systemImage: "banknote.fill")
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(.indigo)
                    Spacer()
                    Text("\(store.remainingDaysInCurrentMonth)d rest.")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.indigo.opacity(0.12))
                        .foregroundColor(.indigo)
                        .clipShape(Capsule())
                }
                
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Libre después de gastos")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("\(sym) \(String(format: "%.2f", remaining))")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(remaining >= 0 ? .green : .red)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Gastado este mes")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("\(sym) \(String(format: "%.2f", monthExpense))")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                }
                
                ProgressView(value: ratio)
                    .tint(ratio > 0.85 ? .red : (ratio > 0.65 ? .orange : .green))
                
                HStack {
                    Text("Ingreso ref: \(sym) \(String(format: "%.0f", salaryRef))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("Ritmo diario seguro: \(sym) \(String(format: "%.2f", dailyBudget))/día")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)
                }
            }
            .padding(16)
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .cornerRadius(18)
        } else {
            let monthIncome = store.currentMonthIncomeInBaseCurrency * rate
            let monthNet = store.currentMonthNetInBaseCurrency * rate
            let reserve = store.freelancerSuggestedReserveInBaseCurrency * rate
            let receivables = store.pendingReceivablesInBaseCurrency * rate
            
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Radar Freelancer (Este Mes)", systemImage: "laptopcomputer.and.iphone")
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(.indigo)
                    Spacer()
                    Text("Reserva \(Int(store.profile.reservePercentTarget))%")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.purple.opacity(0.14))
                        .foregroundColor(.purple)
                        .clipShape(Capsule())
                }
                
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Flujo neto del mes")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("\(sym) \(String(format: "%.2f", monthNet))")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(monthNet >= 0 ? .green : .red)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Apartar para reserva")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("\(sym) \(String(format: "%.2f", reserve))")
                            .font(.subheadline)
                            .fontWeight(.bold)
                            .foregroundColor(.purple)
                    }
                }
                
                Divider()
                
                HStack {
                    Text("Cobrado mes: \(sym) \(String(format: "%.0f", monthIncome))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("Por cobrar: \(sym) \(String(format: "%.0f", receivables))")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundColor(.indigo)
                }
            }
            .padding(16)
            .background(Color(UIColor.secondarySystemGroupedBackground))
            .cornerRadius(18)
        }
    }
    
    private func triggerManualScreenshotCheck() {
        let processed = Set(store.processedAssetIDs)
        let existingAssets = Set(store.transactions.compactMap { $0.sourceAssetID })
        
        if detector.authorizationStatus == .notDetermined {
            detector.requestAuthorization { granted in
                if granted {
                    detector.checkRecentScreenshots(
                        settings: store.profile.autoCapture,
                        processedAssetIDs: processed,
                        existingAssetIDs: existingAssets,
                        forceManualScan: true
                    )
                }
            }
        } else {
            detector.checkRecentScreenshots(
                settings: store.profile.autoCapture,
                processedAssetIDs: processed,
                existingAssetIDs: existingAssets,
                forceManualScan: true
            )
        }
    }
    
    private func handleImportedFile(_ url: URL) {
        if url.pathExtension.lowercased() == "pdf" {
            detector.createDraftFromPDF(url: url) { _ in }
        } else {
            let needsStop = url.startAccessingSecurityScopedResource()
            defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                detector.createDraftFromImage(img, sourceLabel: "Imagen importada (\(url.lastPathComponent))")
            }
        }
    }
    
    private func exportPDF() {
        if let url = PDFReportGenerator.generateReport(
            baseCurrency: store.baseCurrency,
            netBalance: store.netBalanceInBaseCurrency,
            totalIncome: store.totalIncomeInBaseCurrency,
            totalExpense: store.totalExpenseInBaseCurrency,
            transactions: store.transactions
        ) {
            self.pdfURL = url
            self.showingShareSheet = true
        }
    }
}

public struct ShareSheet: UIViewControllerRepresentable {
    public var activityItems: [Any]
    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
