import SwiftUI
import AppKit
import RAMPCore

@main
struct RAMPApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appModel: AppModel

    init() {
        AppLanguage.prepareForLaunch()
        ScreenshotMode.prepare()   // DEBUG `-RAMPScreenshots <dir>`: sandbox + demo data (no-op otherwise)
        // Older builds could autosave a split-view height far larger than the window (content off-screen).
        UserDefaults.standard.removeObject(forKey: "NSSplitView Subview Frames main, SidebarNavigationSplitView")
        let model = AppModel()
        _appModel = State(initialValue: model)
        // App.init runs before NSApplication finishes launching → the delegate's launch/quit hooks use this instance.
        AppDelegate.appModel = model
    }

    var body: some Scene {
        Window("RAMP", id: "main") {
            MainWindow()
                .sheet(isPresented: $appModel.needsEnhancedSetup) { EnhancedSetupView().environment(appModel).interactiveDismissDisabled() }
                // No legacy migration prompt in this isolated iteration.
                .environment(appModel)
                .environment(\.locale, Locale(identifier: AppLanguage.effective.rawValue))
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesCommand()   // 08-03 Sparkle
                // Legacy uninstall also manages shared hosts/shims; disabled for Enhanced.
            }
            CommandGroup(after: .importExport) {
                // 09-03: FTP › FileZilla import (also in Settings › Pokročilé and the empty FTP section).
                Button("Importovať z FileZilla…") {
                    appModel.selection = .ftp
                    appModel.remote.importing = true
                    NSApplication.shared.activate()
                }
            }
        }

        // Uninstall (07-07): plan preview, typed confirmation, progress, report.
        // MAMP PRO import wizard (07-05): Nastavenia › Pokročilé + first-launch offer.
        // Redis browser in its own window (Databáza › Redis › "Prehliadať databázu").
        Window("Redis", id: "redis-browser") {
            RedisBrowserWindow()
                .environment(appModel)
                .environment(\.locale, Locale(identifier: AppLanguage.effective.rawValue))
                .frame(minWidth: 900, minHeight: 560)
        }
        .windowResizability(.contentMinSize)

        Window("Import z MAMP PRO", id: "mamp-import") {
            ImportWizardView()
                .environment(appModel)
                .environment(\.locale, Locale(identifier: AppLanguage.effective.rawValue))
        }
        .windowResizability(.contentMinSize)

        Window("Odinštalovať RAMP", id: "uninstall") {
            UninstallView()
                .environment(appModel)
                .environment(\.locale, Locale(identifier: AppLanguage.effective.rawValue))
        }
        .windowResizability(.contentMinSize)

        // ⌘, (05-06): same SettingsView as the Nastavenia sidebar section.
        Settings {
            SettingsView(isSettingsScene: true)
                .frame(minWidth: 600, idealWidth: 660, minHeight: 520, idealHeight: 720)
                .environment(appModel)
                .environment(\.locale, Locale(identifier: AppLanguage.effective.rawValue))
        }

        MenuBarExtra {
            MenuBarContent()
                .environment(appModel)
                .environment(\.locale, Locale(identifier: AppLanguage.effective.rawValue))
        } label: {
            MenuBarLabel()
                .environment(appModel)
                .environment(\.locale, Locale(identifier: AppLanguage.effective.rawValue))
        }
        .menuBarExtraStyle(.window)
    }
}

/// "Odinštalovať RAMP…" — app menu and menu bar (07-07).
struct UninstallMenuButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Odinštalovať RAMP…") {
            openWindow(id: "uninstall")
            NSApplication.shared.activate()
        }
    }
}
