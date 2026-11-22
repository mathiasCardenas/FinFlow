import Foundation
import AppIntents

@available(iOS 16.0, *)
public struct OpenExpressRegisterIntent: AppIntent {
    public static var title: LocalizedStringResource = "Registro Express FinFlow"
    public static var description = IntentDescription("Abre FinFlow AI directamente en el modo de registro en 1 toque.")
    public static var openAppWhenRun: Bool = true
    
    public init() {}
    
    public func perform() async throws -> some IntentResult {
        AppGroupBridge.shared.setPendingLaunchAction(.expressRegister)
        return .result()
    }
}

@available(iOS 16.0, *)
public struct OpenReceiptScannerIntent: AppIntent {
    public static var title: LocalizedStringResource = "Escanear Comprobante o PDF"
    public static var description = IntentDescription("Abre FinFlow AI para escanear una boleta, captura reciente o PDF.")
    public static var openAppWhenRun: Bool = true
    
    public init() {}
    
    public func perform() async throws -> some IntentResult {
        AppGroupBridge.shared.setPendingLaunchAction(.scanReceipt)
        return .result()
    }
}
