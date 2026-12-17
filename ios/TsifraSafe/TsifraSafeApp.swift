import SwiftUI

@main
struct TsifraSafeApp: App {
    @StateObject private var vault = CryptoVaultService()
    @Environment(\.scenePhase) private var scenePhase
    @State private var wentToBackgroundAt: Date?
    @State private var firstLaunch = true

    var body: some Scene {
        WindowGroup {
            Group {
                if vault.isUnlocked {
                    DashboardView(vault: vault)
                        .onAppear { firstLaunch = false }
                } else {
                    LockView(vault: vault, autoUnlock: firstLaunch)
                }
            }
            .coveredWhenInactive()
            .onChange(of: scenePhase) { _, phase in
                autoLock(phase)
            }
        }
    }

    /// Закрывает сейф, если приложение было в фоне дольше, чем указано в настройках
    private func autoLock(_ phase: ScenePhase) {
        let minutes = vault.data.settings.autoLockMinutes
        switch phase {
        case .background:
            wentToBackgroundAt = Date()
            if minutes == 0 { vault.lock() }
        case .active:
            if let since = wentToBackgroundAt, Date().timeIntervalSince(since) >= Double(minutes) * 60 {
                vault.lock()
            }
            wentToBackgroundAt = nil
        default:
            break
        }
    }
}
