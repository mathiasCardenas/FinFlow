import SwiftUI

public struct TransactionListView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var searchText = ""
    @State private var filterType: FilterOption = .all
    
    private var canDelete: Bool {
        if store.profile.entityType == .business {
            return store.profile.companyRole.canDeleteTransactions
        }
        return true
    }
    
    enum FilterOption: String, CaseIterable, Identifiable {
        case all = "Todos"
        case income = "Ingresos"
        case expense = "Gastos"
        
        var id: String { rawValue }
    }
    
    var filteredTransactions: [TransactionItem] {
        store.transactions.filter { item in
            let matchesSearch = searchText.isEmpty ||
                item.title.localizedCaseInsensitiveContains(searchText) ||
                item.supplierOrClient.localizedCaseInsensitiveContains(searchText) ||
                item.categoryName.localizedCaseInsensitiveContains(searchText) ||
                item.originalCurrency.rawValue.localizedCaseInsensitiveContains(searchText) ||
                (item.operationCode ?? "").localizedCaseInsensitiveContains(searchText)
            
            let matchesType: Bool
            switch filterType {
            case .all: matchesType = true
            case .income: matchesType = (item.type == .income)
            case .expense: matchesType = (item.type == .expense)
            }
            
            return matchesSearch && matchesType
        }
    }
    
    public var body: some View {
        NavigationStack {
            VStack {
                // Segmented Picker para Filtro
                Picker("Filtro", selection: $filterType) {
                    ForEach(FilterOption.allCases) { opt in
                        Text(opt.rawValue).tag(opt)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top, 8)
                
                if filteredTransactions.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "magnifyingglass.circle")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("No se encontraron transacciones")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                } else {
                    List {
                        ForEach(filteredTransactions) { item in
                            TransactionRowView(transaction: item)
                        }
                        .onDelete(perform: canDelete ? { offsets in
                            let idsToDelete = offsets.map { filteredTransactions[$0].id }
                            store.deleteTransactions(withIDs: idsToDelete)
                        } : nil)
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .searchable(text: $searchText, prompt: "Buscar por título, cliente, moneda...")
            .navigationTitle("Historial Multimoneda")
        }
    }
}
