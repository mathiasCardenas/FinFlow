import Foundation

public enum CurrencyCode: String, CaseIterable, Codable, Identifiable {
    case pen = "PEN"
    case usd = "USD"
    case eur = "EUR"
    case gbp = "GBP"
    case cny = "CNY"
    case jpy = "JPY"
    case brl = "BRL"
    case mxn = "MXN"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .pen: return "Sol Peruano"
        case .usd: return "Dólar Estadounidense"
        case .eur: return "Euro"
        case .gbp: return "Libra Esterlina"
        case .cny: return "Yuan Chino"
        case .jpy: return "Yen Japonés"
        case .brl: return "Real Brasileño"
        case .mxn: return "Peso Mexicano"
        }
    }

    public var symbol: String {
        switch self {
        case .pen: return "S/"
        case .usd: return "$"
        case .eur: return "€"
        case .gbp: return "£"
        case .cny: return "¥"
        case .jpy: return "¥"
        case .brl: return "R$"
        case .mxn: return "$"
        }
    }

    public var flag: String {
        switch self {
        case .pen: return "🇵🇪"
        case .usd: return "🇺🇸"
        case .eur: return "🇪🇺"
        case .gbp: return "🇬🇧"
        case .cny: return "🇨🇳"
        case .jpy: return "🇯🇵"
        case .brl: return "🇧🇷"
        case .mxn: return "🇲🇽"
        }
    }
}

public enum RateType: String, CaseIterable, Codable, Identifiable {
    case buy = "Compra"
    case sell = "Venta"
    
    public var id: String { rawValue }
}

public enum ExchangeSource: String, CaseIterable, Codable, Identifiable {
    case sunat = "SUNAT Oficial"
    case market = "Mercado / Paralelo"
    case manual = "Manual (Personalizado)"
    
    public var id: String { rawValue }
}
