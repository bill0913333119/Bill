import SwiftUI

@main
struct OneFXApp: App {
    @State private var model = ConverterViewModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .preferredColorScheme(scheme)
                .task { await model.refresh() }
        }
        .onChange(of: phase) { old, new in
            if new == .active, old == .background || old == .inactive {
                model.syncFromBackground()
                // 超過 30 分鐘才在回到前景時自動更新
                if model.needsRefresh { Task { await model.refresh() } }
            }
            if new == .background { AlertService.schedule(ifNeeded: model.prefs.alerts) }
        }
        .backgroundTask(.appRefresh(AlertService.taskID)) { await AlertService.backgroundRefresh() }
    }

    private var scheme: ColorScheme? {
        switch model.prefs.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
