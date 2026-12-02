import SwiftUI

public struct AnalyticsView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var simulatedPercentageChange: Double = 5.0
    @State private var projectedDays: Int = 30
    
    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    
                    // MARK: - Banner FinFlow AI
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles")
                            .font(.title)
                            .foregroundColor(.indigo)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("FinFlow AI Analytics & Riesgo")
                                .font(.headline)
                                .fontWeight(.bold)
                            Text("Proyección predictiva de flujo de caja y análisis de exposición cambiaria.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.indigo.opacity(0.1))
                    .cornerRadius(16)
                    .padding(.horizontal)

                    if store.transactions.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 44))
                                .foregroundColor(.indigo.opacity(0.8))
                            Text("Sin datos suficientes para proyectar")
                                .font(.headline)
                            Text("Registra tu primer ingreso o gasto para activar las proyecciones a 30, 60 y 90 días y el simulador cambiario.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(24)
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(18)
                        .padding(.horizontal)
                    } else {
                    // MARK: - Diagnóstico según Perfil Individual
                    VStack(alignment: .leading, spacing: 10) {
                        if store.profile.individualFocus == .freelancer {
                            let refExpense = store.currentMonthExpenseInBaseCurrency > 0
                                ? store.currentMonthExpenseInBaseCurrency
                                : store.totalExpenseInBaseCurrency
                            HStack {
                                Label("Estabilidad Freelancer", systemImage: "shield.lefthalf.filled")
                                    .font(.headline)
                                    .fontWeight(.bold)
                                Spacer()
                                Text("Reserva \(Int(store.profile.reservePercentTarget))%")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(.purple)
                            }
                            if refExpense > 0 {
                                let runwayMonths = max(store.netBalanceInBaseCurrency / refExpense, 0.0)
                                Text("Colchón estimado al ritmo de gasto actual: \(String(format: "%.1f", runwayMonths)) mes(es) • Reserva sugerida este mes: \(store.baseCurrency.symbol) \(String(format: "%.2f", store.freelancerSuggestedReserveInBaseCurrency))")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            } else {
                                Text("Reserva sugerida este mes: \(store.baseCurrency.symbol) \(String(format: "%.2f", store.freelancerSuggestedReserveInBaseCurrency)). Registra tus gastos del mes para calcular tu colchón en meses.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        } else {
                            let refSalary = store.monthlyFixedSalaryInBaseCurrency > 0 ? store.monthlyFixedSalaryInBaseCurrency : store.currentMonthIncomeInBaseCurrency
                            let spent = store.currentMonthExpenseInBaseCurrency
                            let savings = refSalary - spent
                            let savingsPct = refSalary > 0 ? (savings / refSalary) * 100 : 0
                            HStack {
                                Label("Eficiencia de Sueldo Fijo", systemImage: "chart.pie.fill")
                                    .font(.headline)
                                    .fontWeight(.bold)
                                Spacer()
                                Text("\(String(format: "%.0f", savingsPct))% libre")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(savings >= 0 ? .green : .red)
                            }
                            Text("De tu ingreso mensual (\(store.baseCurrency.symbol) \(String(format: "%.2f", refSalary))), has gastado \(store.baseCurrency.symbol) \(String(format: "%.2f", spent)) y te quedan \(store.baseCurrency.symbol) \(String(format: "%.2f", savings)).")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(18)
                    .padding(.horizontal)

                    // MARK: - Proyecciones de Flujo de Caja (30, 60, 90 días)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: "calendar.badge.clock")
                                .font(.title3)
                                .foregroundColor(.indigo)
                            Text("Proyección Predictiva de Flujo de Caja")
                                .font(.headline)
                                .fontWeight(.bold)
                        }
                        
                        Text("Estima tu balance futuro considerando el ritmo histórico de gastos y tus cuentas por pagar/cobrar pendientes.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Picker("Plazo", selection: $projectedDays) {
                            Text("30 Días").tag(30)
                            Text("60 Días").tag(60)
                            Text("90 Días").tag(90)
                        }
                        .pickerStyle(.segmented)
                        
                        let projectedBalance = store.projectCashFlow(daysAhead: projectedDays)
                        
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Saldo Estimado en \(projectedDays) días:")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text("\(store.baseCurrency.symbol) \(String(format: "%.2f", projectedBalance)) \(store.baseCurrency.rawValue)")
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .foregroundColor(projectedBalance >= 0 ? .primary : .red)
                            }
                            Spacer()
                            
                            Text(projectedBalance >= store.netBalanceInBaseCurrency ? "📈 Superávit" : "📉 Déficit Previsto")
                                .font(.caption)
                                .fontWeight(.bold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(projectedBalance >= store.netBalanceInBaseCurrency ? Color.green.opacity(0.15) : Color.red.opacity(0.15))
                                .foregroundColor(projectedBalance >= store.netBalanceInBaseCurrency ? .green : .red)
                                .clipShape(Capsule())
                        }
                    }
                    .padding()
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(18)
                    .padding(.horizontal)

                    // MARK: - Simulador de Escenario Cambiario
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: "chart.line.uptrend.xyaxis.circle.fill")
                                .font(.title3)
                                .foregroundColor(.indigo)
                            Text("Simulador de Riesgo Cambiario")
                                .font(.headline)
                                .fontWeight(.bold)
                        }
                        
                        Text("¿Qué ocurriría con tus gastos si las monedas extranjeras fluctúan?")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        VStack(spacing: 8) {
                            HStack {
                                Text("Variación Simulada:")
                                    .font(.subheadline)
                                Spacer()
                                Text("\(simulatedPercentageChange >= 0 ? "+" : "")\(String(format: "%.1f", simulatedPercentageChange)) %")
                                    .font(.title3)
                                    .fontWeight(.bold)
                                    .foregroundColor(simulatedPercentageChange > 0 ? .red : .green)
                            }
                            
                            Slider(value: $simulatedPercentageChange, in: -15...15, step: 0.5)
                                .tint(.indigo)
                        }
                        
                        Divider()
                        
                        let extraCost = store.simulateExchangeRateImpact(percentageIncrease: simulatedPercentageChange)
                        
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Impacto en Gastos en Moneda Extranjera:")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                
                                Text("\(store.baseCurrency.symbol) \(String(format: "%.2f", abs(extraCost))) \(store.baseCurrency.rawValue)")
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .foregroundColor(extraCost > 0 ? .red : .green)
                            }
                            Spacer()
                            
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(extraCost > 0 ? "⚠️ Mayor Costo" : "✅ Ahorro Estimado")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(extraCost > 0 ? .red : .green)
                            }
                        }
                    }
                    .padding()
                    .background(Color(UIColor.secondarySystemGroupedBackground))
                    .cornerRadius(18)
                    .padding(.horizontal)

                    // MARK: - Desglose de Exposición Multimoneda
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Exposición Financiera por Moneda")
                            .font(.headline)
                            .fontWeight(.bold)
                            .padding(.horizontal)
                        
                        VStack(spacing: 12) {
                            ForEach(CurrencyCode.allCases) { curr in
                                let count = store.transactions.filter { $0.originalCurrency == curr }.count
                                let totalInOrig = store.transactions
                                    .filter { $0.originalCurrency == curr }
                                    .reduce(0) { $0 + ($1.type == .income ? $1.originalAmount : -$1.originalAmount) }
                                
                                if count > 0 {
                                    HStack {
                                        Text(curr.flag)
                                            .font(.title3)
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(curr.name)
                                                .font(.subheadline)
                                                .fontWeight(.semibold)
                                            Text("\(count) transacción(es)")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                        
                                        Spacer()
                                        
                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text("\(curr.symbol) \(String(format: "%.2f", totalInOrig)) \(curr.rawValue)")
                                                .font(.callout)
                                                .fontWeight(.bold)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                    Divider()
                                }
                            }
                        }
                        .padding()
                        .background(Color(UIColor.secondarySystemGroupedBackground))
                        .cornerRadius(18)
                        .padding(.horizontal)
                    }
                    }

                }
                .padding(.vertical)
            }
            .navigationTitle("Analytics & IA")
        }
    }
}
