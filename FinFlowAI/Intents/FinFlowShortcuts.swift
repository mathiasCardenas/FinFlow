import Foundation
import AppIntents

@available(iOS 16.0, *)
public struct FinFlowAppShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenExpressRegisterIntent(),
            phrases: [
                "Registro rápido en \(.applicationName)",
                "Registrar gasto en \(.applicationName)",
                "Registrar ingreso en \(.applicationName)"
            ],
            shortTitle: "Registro Express",
            systemImageName: "bolt.circle.fill"
        )
        
        AppShortcut(
            intent: OpenReceiptScannerIntent(),
            phrases: [
                "Escanear boleta en \(.applicationName)",
                "Leer comprobante en \(.applicationName)"
            ],
            shortTitle: "Escanear Boleta",
            systemImageName: "camera.viewfinder"
        )
    }
}
