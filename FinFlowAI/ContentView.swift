import SwiftUI

public struct ContentView: View {
    @StateObject private var store = FinanceStore()
    @ObservedObject private var auth = SupabaseService.shared
    @ObservedObject private var detector = ScreenshotAutoDetectorService.shared
    @Environment(\.scenePhase) private var scenePhase
    
    @State private var selectedTab: Int = 0
    @State private var showingAddSheet = false
    @State private var showingExpressSheet = false
    
    public var body: some View {
        Group {
            if !auth.isAuthenticated {
                AuthView()
            } else if !store.profile.hasCompletedOnboarding {
                OnboardingView()
                    .environmentObject(store)
            } else {
                mainTabView
            }
        }
        .onChange(of: auth.currentUserId) { newUserId in
            store.switchUser(userId: newUserId, email: auth.currentEmail)
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                handleSceneActive()
            }
        }
        .onOpenURL { url in
            handleIncomingURL(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            detector.recordInAppScreenshot()
        }
    }
    
    private var mainTabView: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "chart.bar.fill")
                }
                .tag(0)
            
            TransactionListView()
                .tabItem {
                    Label("Historial", systemImage: "list.bullet.rectangle.fill")
                }
                .tag(1)
            
            BudgetsAndPendingView()
                .tabItem {
                    Label("Presupuestos", systemImage: "tray.full.fill")
                }
                .tag(2)
            
            AnalyticsView()
                .tabItem {
                    Label("Analytics & IA", systemImage: "brain.head.profile")
                }
                .tag(3)
            
            SettingsView()
                .tabItem {
                    Label("Ajustes", systemImage: "gearshape.fill")
                }
                .tag(4)
        }
        .environmentObject(store)
        .tint(.indigo)
        .sheet(isPresented: $showingAddSheet) {
            AddTransactionView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showingExpressSheet) {
            QuickExpressRegisterView()
                .environmentObject(store)
        }
        .sheet(item: $detector.pendingDraft) { draft in
            QuickConfirmTransactionSheet(draft: draft) {
                detector.clearPendingDraft()
            }
            .environmentObject(store)
        }
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("SHOW_ADD_SHEET") {
                showingAddSheet = true
            }
            if ProcessInfo.processInfo.arguments.contains("SHOW_EXPRESS_SHEET") {
                showingExpressSheet = true
            }
            if let tabArg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("TAB_") }) {
                let tabNum = Int(tabArg.replacingOccurrences(of: "TAB_", with: "")) ?? 0
                selectedTab = tabNum
            }
            handleSceneActive()
        }
    }
    
    private func handleSceneActive() {
        store.ingestSharedQueue()
        store.refreshFromCloud()
        
        guard store.profile.hasCompletedOnboarding else { return }
        
        if let pendingAction = AppGroupBridge.shared.consumePendingLaunchAction() {
            switch pendingAction {
            case .expressRegister:
                showingExpressSheet = true
                return
            case .scanReceipt:
                showingAddSheet = true
                return
            case .sharedImport:
                selectedTab = 0
            }
        }
        
        detector.checkRecentScreenshots(
            settings: store.profile.autoCapture,
            processedAssetIDs: Set(store.processedAssetIDs),
            existingAssetIDs: Set(store.transactions.compactMap { $0.sourceAssetID }),
            onIgnoreAsset: { ignoredID in
                store.markAssetProcessed(ignoredID)
            }
        )
    }
    
    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "finflowai" else { return }
        let host = url.host?.lowercased() ?? ""
        switch host {
        case "express":
            showingExpressSheet = true
        case "scan":
            showingAddSheet = true
        case "shared-import":
            store.ingestSharedQueue()
            selectedTab = 0
        default:
            break
        }
    }
}
