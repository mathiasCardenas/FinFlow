import Foundation

public class CurrencyConverterService: ObservableObject {
    public static let shared = CurrencyConverterService()
    
    // Tasas base respecto al USD (1 USD = X unidades de la moneda)
    // Para monedas extranjeras respecto a PEN:
    // SUNAT
    @Published public var sunatUSDBuy: Double = 3.735
    @Published public var sunatUSDSell: Double = 3.755
    
    // Mercado Libre / Paralelo
    @Published public var marketUSDBuy: Double = 3.742
    @Published public var marketUSDSell: Double = 3.768
    
    // Matriz de monedas globales respecto a USD (1 USD = X moneda)
    @Published public var ratesInUSD: [CurrencyCode: Double] = [
        .usd: 1.0,
        .pen: 3.75,
        .eur: 0.92,
        .gbp: 0.78,
        .cny: 7.15,
        .jpy: 152.0,
        .brl: 5.45,
        .mxn: 19.50
    ]
    
    @Published public var isFetchingLive: Bool = false
    @Published public var lastUpdated: Date? = nil
    @Published public var lastFetchError: String? = nil
    @Published public var lastFetchSuccessMessage: String? = nil
    
    private init() {
        Task {
            await fetchLiveRates()
        }
    }
    
    /// Consulta en tiempo real las tasas oficiales de divisas desde API pública
    @MainActor
    public func fetchLiveRates() async {
        isFetchingLive = true
        lastFetchError = nil
        defer { isFetchingLive = false }
        
        guard let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return }
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                lastFetchSuccessMessage = nil
                lastFetchError = "No se pudieron actualizar las tasas (respuesta inválida). Usando respaldo local."
                return
            }
            
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rates = json["rates"] as? [String: Double] {
                
                for code in CurrencyCode.allCases {
                    if let liveRate = rates[code.rawValue] {
                        ratesInUSD[code] = liveRate
                    }
                }
                
                if let penRate = rates["PEN"] {
                    // Calculamos spread de compra y venta automático sobre tasa interbancaria en vivo
                    sunatUSDBuy = penRate * 0.997
                    sunatUSDSell = penRate * 1.003
                    marketUSDBuy = penRate * 0.999
                    marketUSDSell = penRate * 1.006
                }
                
                let now = Date()
                lastUpdated = now
                let fmt = DateFormatter()
                fmt.dateFormat = "dd/MM/yyyy HH:mm:ss"
                lastFetchSuccessMessage = "Actualizado: \(fmt.string(from: now))"
            }
        } catch {
            lastFetchSuccessMessage = nil
            lastFetchError = "Error de red: sin conexión para consultar tasas en vivo."
        }
    }
    
    /// Obtiene el tipo de cambio entre dos monedas considerando la fuente y el tipo de operación (Compra/Venta)
    public func getExchangeRate(
        from fromCurrency: CurrencyCode,
        to toCurrency: CurrencyCode,
        source: ExchangeSource = .sunat,
        rateType: RateType = .sell,
        customManualRate: Double? = nil
    ) -> Double {
        if let manual = customManualRate, manual > 0 {
            return manual
        }
        
        if fromCurrency == toCurrency { return 1.0 }
        
        // Caso común: Operaciones entre USD y PEN
        if fromCurrency == .usd && toCurrency == .pen {
            switch source {
            case .sunat:
                return rateType == .buy ? sunatUSDBuy : sunatUSDSell
            case .market:
                return rateType == .buy ? marketUSDBuy : marketUSDSell
            case .manual:
                return sunatUSDSell
            }
        }
        
        if fromCurrency == .pen && toCurrency == .usd {
            let rate = getExchangeRate(from: .usd, to: .pen, source: source, rateType: rateType)
            return rate > 0 ? (1.0 / rate) : 1.0
        }
        
        // Para otras divisas mundiales trianguladas vía USD
        guard let fromUSD = ratesInUSD[fromCurrency], let toUSD = ratesInUSD[toCurrency] else {
            return 1.0
        }
        
        let rate = (1.0 / fromUSD) * toUSD
        return rate
    }
    
    public func convert(
        amount: Double,
        from: CurrencyCode,
        to: CurrencyCode,
        source: ExchangeSource = .sunat,
        rateType: RateType = .sell,
        customRate: Double? = nil
    ) -> Double {
        let rate = getExchangeRate(from: from, to: to, source: source, rateType: rateType, customManualRate: customRate)
        return amount * rate
    }
}
