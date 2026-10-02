import Foundation
import SwiftUI

public enum TransactionType: String, Codable, CaseIterable, Identifiable {
    case income = "Ingreso"
    case expense = "Gasto"
    
    public var id: String { rawValue }
    
    public var color: Color {
        switch self {
        case .income: return Color.green
        case .expense: return Color.red
        }
    }
    
    public var iconName: String {
        switch self {
        case .income: return "arrow.down.left.circle.fill"
        case .expense: return "arrow.up.right.circle.fill"
        }
    }
}

public struct FinancialCategory: Identifiable, Codable, Hashable {
    public var id: String
    public var name: String
    public var icon: String
    public var colorHex: String
    public var type: TransactionType
    
    public init(id: String = UUID().uuidString, name: String, icon: String, colorHex: String, type: TransactionType) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.type = type
    }
    
    public static var defaultCategories: [FinancialCategory] {
        [
            FinancialCategory(name: "Proyectos Freelance", icon: "laptopcomputer", colorHex: "#34C759", type: .income),
            FinancialCategory(name: "Sueldo / Salario", icon: "banknote.fill", colorHex: "#30D158", type: .income),
            FinancialCategory(name: "Ventas Diarias", icon: "cart.fill", colorHex: "#30B0C7", type: .income),
            FinancialCategory(name: "Ventas & Servicios", icon: "briefcase.fill", colorHex: "#32ADE6", type: .income),
            FinancialCategory(name: "Inversiones", icon: "chart.line.uptrend.xyaxis", colorHex: "#5AC8FA", type: .income),
            FinancialCategory(name: "Reembolsos", icon: "dollarsign.arrow.circlepath", colorHex: "#AF52DE", type: .income),
            FinancialCategory(name: "Alimentación & Delivery", icon: "fork.knife", colorHex: "#FF9500", type: .expense),
            FinancialCategory(name: "Transporte & Movilidad", icon: "car.fill", colorHex: "#5856D6", type: .expense),
            FinancialCategory(name: "Vivienda & Servicios", icon: "house.fill", colorHex: "#8E8E93", type: .expense),
            FinancialCategory(name: "Servicios Digitales & SaaS", icon: "cloud.fill", colorHex: "#007AFF", type: .expense),
            FinancialCategory(name: "Salud & Bienestar", icon: "heart.fill", colorHex: "#FF2D55", type: .expense),
            FinancialCategory(name: "Entretenimiento", icon: "gamecontroller.fill", colorHex: "#AF52DE", type: .expense),
            FinancialCategory(name: "Compras & Importaciones", icon: "shippingbox.fill", colorHex: "#FF9F0A", type: .expense),
            FinancialCategory(name: "Equipos & Maquinaria", icon: "gearshape.2.fill", colorHex: "#5E5CE6", type: .expense),
            FinancialCategory(name: "Sueldos & Honorarios", icon: "person.2.fill", colorHex: "#FF375F", type: .expense),
            FinancialCategory(name: "Marketing & Publicidad", icon: "megaphone.fill", colorHex: "#FF3B30", type: .expense),
            FinancialCategory(name: "Oficina & Alquiler", icon: "building.2.fill", colorHex: "#636366", type: .expense)
        ]
    }
}
