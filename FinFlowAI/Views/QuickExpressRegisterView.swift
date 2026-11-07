import SwiftUI

public struct QuickExpressRegisterView: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    
    @State private var type: TransactionType = .expense
    @State private var amountString: String = ""
    @State private var currency: CurrencyCode = .pen
    @State private var title: String = ""
    @State private var categoryName: String = "Alimentación & Delivery"
    @State private var date: Date = Date()
    @State private var burstMode: Bool = false
    @State private var savedBannerText: String? = nil
    
    // Nuevo preset
    @State private var showingNewPresetAlert = false
    @State private var newPresetTitle = ""
    @State private var newPresetAmount = ""
    
    // Alerta de duplicado
    @State private var duplicateMatch: FinanceStore.DuplicateMatchResult? = nil
    @State private var pendingManualSave = false
    @State private var pendingPresetSave: QuickPreset? = nil
    
    public init() {}
    
    private var parsedAmount: Double {
        Double(amountString.replacingOccurrences(of: ",", with: ".")) ?? 0.0
    }
    
    private var filteredCategories: [FinancialCategory] {
        let matched = store.categories.filter { $0.type == type }
        return matched.isEmpty ? store.categories : matched
    }
    
    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let banner = savedBannerText {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(banner)
                                .font(.caption)
                                .fontWeight(.semibold)
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.green.opacity(0.14))
                        .cornerRadius(12)
                    }
                    
                    // Toggle Ingreso / Gasto
                    Picker("Tipo", selection: $type) {
                        ForEach(TransactionType.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: type) { newType in
                        if let first = store.categories.first(where: { $0.type == newType }) {
                            categoryName = first.name
                        }
                    }
                    
                    // Atajos de 1 toque (Alta Frecuencia)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Un Toque (Frecuentes)", systemImage: "bolt.fill")
                                .font(.subheadline)
                                .fontWeight(.bold)
                                .foregroundColor(.indigo)
                            Spacer()
                            Button("+ Atajo") {
                                newPresetTitle = ""
                                newPresetAmount = amountString
                                showingNewPresetAlert = true
                            }
                            .font(.caption)
                            .fontWeight(.semibold)
                        }
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(store.profile.quickPresets) { preset in
                                    Button(action: { triggerPreset(preset) }) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 4) {
                                                Image(systemName: preset.type == .income ? "arrow.down.left" : "arrow.up.right")
                                                    .font(.caption2)
                                                    .foregroundColor(preset.type == .income ? .green : .red)
                                                Text(preset.title)
                                                    .font(.caption)
                                                    .fontWeight(.bold)
                                                    .foregroundColor(.primary)
                                                    .lineLimit(1)
                                            }
                                            Text("\(preset.currency.symbol) \(String(format: "%.2f", preset.amount))")
                                                .font(.subheadline)
                                                .fontWeight(.heavy)
                                                .foregroundColor(.indigo)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 10)
                                        .background(Color(UIColor.secondarySystemGroupedBackground))
                                        .cornerRadius(12)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(Color.indigo.opacity(0.25), lineWidth: 1)
                                        )
                                    }
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            store.removeQuickPreset(id: preset.id)
                                        } label: {
                                            Label("Eliminar atajo", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // Tarjeta Entrada Ultra Rápida
                    VStack(spacing: 14) {
                        HStack(spacing: 10) {
                            Picker("Moneda", selection: $currency) {
                                ForEach(CurrencyCode.allCases) { curr in
                                    Text("\(curr.flag) \(curr.rawValue)").tag(curr)
                                }
                            }
                            .frame(width: 112)
                            .padding(.vertical, 8)
                            .background(Color(UIColor.tertiarySystemFill))
                            .cornerRadius(10)
                            
                            TextField("0.00", text: $amountString)
                                .keyboardType(.decimalPad)
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .multilineTextAlignment(.trailing)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(UIColor.tertiarySystemFill))
                                .cornerRadius(10)
                        }
                        
                        // Chips de monto rápido
                        HStack(spacing: 8) {
                            ForEach([10, 20, 50, 100], id: \.self) { quickAmt in
                                Button("\(currency.symbol)\(quickAmt)") {
                                    amountString = "\(quickAmt)"
                                }
                                .font(.caption)
                                .fontWeight(.bold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(Color.indigo.opacity(0.1))
                                .foregroundColor(.indigo)
                                .cornerRadius(8)
                            }
                        }
                        
                        TextField("Concepto opcional (ej. Venta, Café, Suscripción)", text: $title)
                            .padding(10)
                            .background(Color(UIColor.tertiarySystemFill))
                            .cornerRadius(10)
                        
                        // Chips de categoría
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(filteredCategories) { cat in
                                    Button(action: { categoryName = cat.name }) {
                                        Text(cat.name)
                                            .font(.caption)
                                            .fontWeight(.semibold)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(categoryName == cat.name ? Color.indigo : Color(UIColor.tertiarySystemFill))
                                            .foregroundColor(categoryName == cat.name ? .white : .primary)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                        
                        HStack {
                            Text("Fecha y Hora:")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                        }
                        
                        Toggle(isOn: $burstMode) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Modo Ráfaga (Varios seguidos)")
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                Text("Mantiene abierta esta pantalla para registrar múltiples ventas o gastos seguidos.")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(16)
                    
                    Button(action: attemptManualSave) {
                        HStack {
                            Image(systemName: "bolt.circle.fill")
                            Text(burstMode ? "Guardar y Siguiente" : "Guardar en 1 Toque")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(parsedAmount > 0 ? Color.indigo : Color.gray.opacity(0.35))
                        .foregroundColor(.white)
                        .cornerRadius(16)
                    }
                    .disabled(parsedAmount <= 0)
                }
                .padding()
            }
            .navigationTitle("Registro Express")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                currency = store.baseCurrency
                if let first = store.categories.first(where: { $0.type == type }) {
                    categoryName = first.name
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .alert("Nuevo Atajo de 1 Toque", isPresented: $showingNewPresetAlert) {
                TextField("Nombre (ej. Café, Venta Web)", text: $newPresetTitle)
                TextField("Monto (ej. 15.00)", text: $newPresetAmount)
                    .keyboardType(.decimalPad)
                Button("Cancelar", role: .cancel) {}
                Button("Guardar Atajo") {
                    let amt = Double(newPresetAmount.replacingOccurrences(of: ",", with: ".")) ?? 0
                    if !newPresetTitle.isEmpty && amt > 0 {
                        store.addQuickPreset(
                            QuickPreset(
                                title: newPresetTitle,
                                amount: amt,
                                currency: currency,
                                type: type,
                                categoryName: categoryName
                            )
                        )
                    }
                }
            }
            .alert("Posible Registro Duplicado", isPresented: Binding(
                get: { duplicateMatch != nil },
                set: { if !$0 { duplicateMatch = nil } }
            )) {
                Button("Cancelar", role: .cancel) {
                    duplicateMatch = nil
                    pendingManualSave = false
                    pendingPresetSave = nil
                }
                Button("Guardar de Todos Modos", role: .destructive) {
                    if let preset = pendingPresetSave {
                        commitPreset(preset)
                    } else if pendingManualSave {
                        commitManualSave()
                    }
                    duplicateMatch = nil
                    pendingManualSave = false
                    pendingPresetSave = nil
                }
            } message: {
                if let match = duplicateMatch {
                    let dup = match.transaction
                    Text("\(match.reason)\n\nYa registraste \"\(dup.title)\" (\(dup.originalCurrency.symbol)\(String(format: "%.2f", dup.originalAmount))) el \(dup.date.formatted(date: .abbreviated, time: .shortened)). ¿Evitar duplicado?")
                }
            }
        }
    }
    
    private func triggerPreset(_ preset: QuickPreset) {
        let nowExact = Date()
        if let match = store.findDuplicateMatch(
            title: preset.title,
            categoryName: preset.categoryName,
            type: preset.type,
            originalAmount: preset.amount,
            originalCurrency: preset.currency,
            date: nowExact,
            datePrecision: .exactDateTime
        ) {
            pendingPresetSave = preset
            duplicateMatch = match
        } else {
            commitPreset(preset, exactDate: nowExact)
        }
    }
    
    private func commitPreset(_ preset: QuickPreset, exactDate: Date = Date()) {
        let rateType: RateType = (preset.type == .income) ? .buy : .sell
        let rate = CurrencyConverterService.shared.getExchangeRate(from: preset.currency, to: store.baseCurrency, source: .sunat, rateType: rateType)
        let isAnom = (preset.type == .expense) && store.detectIfAnomaly(amountInBase: preset.amount * rate, category: preset.categoryName)
        let tx = TransactionItem(
            title: preset.title,
            type: preset.type,
            originalAmount: preset.amount,
            originalCurrency: preset.currency,
            exchangeRate: rate,
            exchangeRateSource: "SUNAT Oficial (\(rateType.rawValue))",
            rateType: rateType,
            baseCurrency: store.baseCurrency,
            date: exactDate,
            categoryName: preset.categoryName,
            notes: "Atajo Express (1 toque)",
            isAnomaly: isAnom
        )
        store.addTransaction(tx)
        showSavedFeedback("\(preset.title) (\(preset.currency.symbol)\(String(format: "%.2f", preset.amount)))")
        if !burstMode {
            dismiss()
        }
    }
    
    private func attemptManualSave() {
        let effectiveDate = date
        let effectiveTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (type == .income ? "Ingreso Express (\(categoryName))" : "Gasto Express (\(categoryName))")
            : title
        if let match = store.findDuplicateMatch(
            title: effectiveTitle,
            categoryName: categoryName,
            type: type,
            originalAmount: parsedAmount,
            originalCurrency: currency,
            date: effectiveDate,
            datePrecision: .exactDateTime
        ) {
            pendingManualSave = true
            duplicateMatch = match
        } else {
            commitManualSave()
        }
    }
    
    private func commitManualSave() {
        let finalTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (type == .income ? "Ingreso Express (\(categoryName))" : "Gasto Express (\(categoryName))")
            : title
        let rateType: RateType = (type == .income) ? .buy : .sell
        let rate = CurrencyConverterService.shared.getExchangeRate(from: currency, to: store.baseCurrency, source: .sunat, rateType: rateType)
        let isAnom = (type == .expense) && store.detectIfAnomaly(amountInBase: parsedAmount * rate, category: categoryName)
        
        let tx = TransactionItem(
            title: finalTitle,
            type: type,
            originalAmount: parsedAmount,
            originalCurrency: currency,
            exchangeRate: rate,
            exchangeRateSource: "SUNAT Oficial (\(rateType.rawValue))",
            rateType: rateType,
            baseCurrency: store.baseCurrency,
            date: date,
            categoryName: categoryName,
            notes: "Registro Express",
            isAnomaly: isAnom
        )
        store.addTransaction(tx)
        showSavedFeedback("\(finalTitle) (\(currency.symbol)\(String(format: "%.2f", parsedAmount)))")
        if burstMode {
            amountString = ""
            title = ""
            date = Date()
        } else {
            dismiss()
        }
    }
    
    private func showSavedFeedback(_ label: String) {
        withAnimation {
            savedBannerText = "Guardado: \(label) • \(Date().formatted(date: .omitted, time: .shortened))"
        }
    }
}
