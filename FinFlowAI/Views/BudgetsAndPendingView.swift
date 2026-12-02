import SwiftUI

public struct BudgetsAndPendingView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var selectedSection: Int = 0 // 0: Presupuestos, 1: Cuentas Pendientes
    
    // Sheet para nuevo presupuesto
    @State private var showingAddBudget = false
    @State private var selectedCategory: String = "Servicios Digitales & SaaS"
    @State private var budgetLimitString: String = ""
    
    // Sheet para nueva cuenta por pagar/cobrar
    @State private var showingAddInvoice = false
    @State private var invoiceTitle: String = ""
    @State private var invoiceContact: String = ""
    @State private var invoiceAmountString: String = ""
    @State private var invoiceCurrency: CurrencyCode = .usd
    @State private var invoiceType: InvoiceType = .payable
    @State private var invoiceDueDate: Date = Date()

    public var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Selector de Sección
                Picker("Módulo", selection: $selectedSection) {
                    Text("Presupuestos").tag(0)
                    Text("Cuentas Pendientes").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top, 8)
                
                if selectedSection == 0 {
                    // MARK: - Vista de Presupuestos
                    budgetsSection
                } else {
                    // MARK: - Vista de Cuentas por Pagar / Cobrar
                    pendingInvoicesSection
                }
            }
            .navigationTitle(selectedSection == 0 ? "Presupuestos Mensuales" : "Obligaciones & Cobros")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: {
                        if selectedSection == 0 {
                            showingAddBudget = true
                        } else {
                            showingAddInvoice = true
                        }
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundColor(.indigo)
                    }
                }
            }
            .sheet(isPresented: $showingAddBudget) {
                addBudgetSheet
            }
            .sheet(isPresented: $showingAddInvoice) {
                addInvoiceSheet
            }
        }
    }
    
    // MARK: - Sección Presupuestos
    private var budgetsSection: some View {
        Group {
            if store.budgets.isEmpty {
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "chart.bar.doc.horizontal")
                        .font(.system(size: 48))
                        .foregroundColor(.indigo.opacity(0.8))
                    Text("Sin presupuestos configurados")
                        .font(.headline)
                    Text("Fija un límite mensual por categoría para recibir alertas antes de excederte.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Button("Crear Primer Presupuesto") {
                        showingAddBudget = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                    Spacer()
                }
            } else {
                List {
                    Section(header: Text("Control de Gastos por Categoría")) {
                        ForEach(store.budgets) { budget in
                            let spent = store.spentInCurrentMonth(for: budget.categoryName)
                            let limit = budget.monthlyLimit
                            let ratio = limit > 0 ? min(spent / limit, 1.0) : 0.0
                            let percent = limit > 0 ? (spent / limit) * 100 : 0.0
                            
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(budget.categoryName)
                                        .font(.headline)
                                        .fontWeight(.semibold)
                                    Spacer()
                                    Text("\(store.baseCurrency.symbol)\(String(format: "%.0f", spent)) / \(store.baseCurrency.symbol)\(String(format: "%.0f", limit))")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                                
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(Color.secondary.opacity(0.15))
                                            .frame(height: 10)
                                        
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(budgetColor(ratio: ratio))
                                            .frame(width: geo.size.width * CGFloat(ratio), height: 10)
                                    }
                                }
                                .frame(height: 10)
                                
                                HStack {
                                    Text(ratio >= 1.0 ? "⚠️ Límite Excedido" : "\(String(format: "%.1f", percent))% consumido")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .foregroundColor(budgetColor(ratio: ratio))
                                    Spacer()
                                    Text("Restante: \(store.baseCurrency.symbol)\(String(format: "%.0f", max(limit - spent, 0)))")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .onDelete { offsets in
                            store.deleteBudgets(at: offsets)
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .refreshable {
                    store.refreshFromCloud()
                }
            }
        }
    }
    
    private func budgetColor(ratio: Double) -> Color {
        if ratio >= 0.90 {
            return .red
        } else if ratio >= 0.70 {
            return .orange
        } else {
            return .green
        }
    }
    
    // MARK: - Sección Cuentas Pendientes
    private var pendingInvoicesSection: some View {
        List {
            let payables = store.pendingInvoices.filter { $0.type == .payable }
            let receivables = store.pendingInvoices.filter { $0.type == .receivable }
            
            Section(header: Text("Cuentas por Pagar (Proveedores) - \(payables.count)")) {
                if payables.isEmpty {
                    Text("No hay cuentas por pagar registradas.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(payables) { item in
                        invoiceRow(item)
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { payables[$0].id })
                        let storeOffsets = IndexSet(store.pendingInvoices.indices.filter { ids.contains(store.pendingInvoices[$0].id) })
                        store.deleteInvoice(at: storeOffsets)
                    }
                }
            }
            
            Section(header: Text("Cuentas por Cobrar (Clientes) - \(receivables.count)")) {
                if receivables.isEmpty {
                    Text("No hay cuentas por cobrar pendientes.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(receivables) { item in
                        invoiceRow(item)
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { receivables[$0].id })
                        let storeOffsets = IndexSet(store.pendingInvoices.indices.filter { ids.contains(store.pendingInvoices[$0].id) })
                        store.deleteInvoice(at: storeOffsets)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            store.refreshFromCloud()
        }
    }
    
    private func invoiceRow(_ item: PendingInvoice) -> some View {
        HStack {
            Button(action: {
                withAnimation { store.toggleInvoicePaid(id: item.id) }
            }) {
                Image(systemName: item.isPaid ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(item.isPaid ? .green : .secondary)
            }
            .buttonStyle(.plain)
            
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .strikethrough(item.isPaid)
                
                HStack(spacing: 6) {
                    Text(item.contactName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("•")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("Vence: \(item.dueDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundColor(item.dueDate < Date() && !item.isPaid ? .red : .secondary)
                }
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(item.currency.flag) \(item.currency.symbol)\(String(format: "%.2f", item.amount))")
                    .font(.callout)
                    .fontWeight(.bold)
                    .foregroundColor(item.type == .payable ? .red : .green)
                
                let inBase = store.convertAmount(item.amount, from: item.currency, to: store.baseCurrency)
                Text("≈ \(store.baseCurrency.symbol)\(String(format: "%.2f", inBase))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
    
    // MARK: - Sheets
    private var addBudgetSheet: some View {
        NavigationStack {
            Form {
                Section("Categoría a Presupuestar") {
                    Picker("Categoría", selection: $selectedCategory) {
                        ForEach(store.categories.filter { $0.type == .expense }) { cat in
                            Text(cat.name).tag(cat.name)
                        }
                    }
                }
                
                Section("Límite Mensual en \(store.baseCurrency.rawValue)") {
                    TextField("Monto (ej. 3500)", text: $budgetLimitString)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Fijar Presupuesto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { showingAddBudget = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if let limit = Double(budgetLimitString.replacingOccurrences(of: ",", with: ".")), limit > 0 {
                            store.addOrUpdateBudget(categoryName: selectedCategory, limit: limit)
                            showingAddBudget = false
                        }
                    }
                }
            }
        }
    }
    
    private var addInvoiceSheet: some View {
        NavigationStack {
            Form {
                Section("Tipo de Obligación") {
                    Picker("Tipo", selection: $invoiceType) {
                        ForEach(InvoiceType.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                }
                
                Section("Detalles") {
                    TextField("Concepto (ej. Factura Servidores, Anticipo Cliente)", text: $invoiceTitle)
                    TextField(invoiceType == .payable ? "Proveedor" : "Cliente", text: $invoiceContact)
                }
                
                Section("Monto y Moneda") {
                    HStack {
                        TextField("Monto", text: $invoiceAmountString)
                            .keyboardType(.decimalPad)
                        Picker("Moneda", selection: $invoiceCurrency) {
                            ForEach(CurrencyCode.allCases) { c in
                                Text("\(c.flag) \(c.rawValue)").tag(c)
                            }
                        }
                    }
                    DatePicker("Fecha de Vencimiento", selection: $invoiceDueDate, displayedComponents: .date)
                }
            }
            .navigationTitle("Nueva Cuenta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { showingAddInvoice = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if let amt = Double(invoiceAmountString.replacingOccurrences(of: ",", with: ".")), amt > 0, !invoiceTitle.isEmpty {
                            let newInv = PendingInvoice(
                                title: invoiceTitle,
                                contactName: invoiceContact,
                                amount: amt,
                                currency: invoiceCurrency,
                                type: invoiceType,
                                dueDate: invoiceDueDate
                            )
                            store.addPendingInvoice(newInv)
                            showingAddInvoice = false
                        }
                    }
                }
            }
        }
    }
}
