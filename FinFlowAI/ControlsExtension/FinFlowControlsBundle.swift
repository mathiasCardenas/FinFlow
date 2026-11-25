import WidgetKit
import SwiftUI
import AppIntents

struct FinFlowTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetFinancialSnapshot
}

struct FinFlowWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> FinFlowTimelineEntry {
        FinFlowTimelineEntry(date: Date(), snapshot: WidgetFinancialSnapshot())
    }
    
    func getSnapshot(in context: Context, completion: @escaping (FinFlowTimelineEntry) -> Void) {
        let snap = AppGroupBridge.shared.loadSnapshot()
        completion(FinFlowTimelineEntry(date: Date(), snapshot: snap))
    }
    
    func getTimeline(in context: Context, completion: @escaping (Timeline<FinFlowTimelineEntry>) -> Void) {
        let snap = AppGroupBridge.shared.loadSnapshot()
        let entry = FinFlowTimelineEntry(date: Date(), snapshot: snap)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct FinFlowQuickWidgetView: View {
    var entry: FinFlowTimelineEntry
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "bolt.circle.fill")
                    .foregroundColor(.indigo)
                Text("FinFlow AI")
                    .font(.caption2)
                    .fontWeight(.black)
                    .foregroundColor(.indigo)
                Spacer()
            }
            
            Text("\(entry.snapshot.baseCurrency.symbol) \(String(format: "%.2f", entry.snapshot.netBalance))")
                .font(.headline)
                .fontWeight(.bold)
                .minimumScaleFactor(0.7)
            
            Text("Toca para registro en 1 toque")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .widgetURL(URL(string: "finflowai://express"))
        .applyWidgetBackground()
    }
}

private extension View {
    @ViewBuilder
    func applyWidgetBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                Color(UIColor.systemBackground)
            }
        } else {
            self.padding()
                .background(Color(UIColor.systemBackground))
        }
    }
}

struct FinFlowQuickWidget: Widget {
    let kind: String = "FinFlowQuickWidget"
    
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FinFlowWidgetProvider()) { entry in
            FinFlowQuickWidgetView(entry: entry)
        }
        .configurationDisplayName("Acceso Rápido FinFlow")
        .description("Consulta tu balance y abre el Registro Express en 1 toque.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

@available(iOS 18.0, *)
struct FinFlowExpressControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.finflow.FinFlowAI.ExpressControl") {
            ControlWidgetButton(action: OpenExpressRegisterIntent()) {
                Label("Registro Rápido", systemImage: "bolt.circle.fill")
            }
        }
        .displayName("Registro Rápido FinFlow")
        .description("Registra un ingreso o gasto al instante desde el Centro de Control.")
    }
}

@available(iOS 18.0, *)
struct FinFlowScanControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.finflow.FinFlowAI.ScanControl") {
            ControlWidgetButton(action: OpenReceiptScannerIntent()) {
                Label("Escanear Boleta", systemImage: "camera.viewfinder")
            }
        }
        .displayName("Escanear Comprobante")
        .description("Abre el escáner OCR o importador PDF de FinFlow AI.")
    }
}

@main
struct FinFlowControlsBundle: WidgetBundle {
    var body: some Widget {
        FinFlowQuickWidget()
        if #available(iOS 18.0, *) {
            FinFlowExpressControl()
            FinFlowScanControl()
        }
    }
}
