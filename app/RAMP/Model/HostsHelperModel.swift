import Foundation
import Observation
import RAMPCore

/// Privileged hosts helper state (03-05): SMAppService registration / approval and the hosts sync used by
/// `VhostService` (helper when enabled, otherwise the administrator password prompt). Minimal menu hook;
/// the real UI comes with Phase 5.
@MainActor @Observable
final class HostsHelperModel {
    private(set) var status: HelperStatus = .notRegistered
    private(set) var lastSync: HostsSyncState?
    private(set) var approvalError: String?
    var supportsPersistentApproval: Bool { HelperHostsSync.ownTeamID() != nil }

    @ObservationIgnored let helper = HelperHostsSync()
    @ObservationIgnored let syncer: HostsSyncCoordinator
    @ObservationIgnored private var poller: Task<Void, Never>?

    init(paths: Paths) {
        // This daemon has an Enhanced-only identity and owns only the Enhanced hosts block.
        syncer = HostsSyncCoordinator(helper: helper,
            fallback: AdminPromptHostsSync(paths: paths, scope: .enhanced), scope: .enhanced)
    }

    var statusText: String {
        switch status {
        case .enabled: String(localized: "Autorizado")
        case .requiresApproval: String(localized: "Pendiente de aprobación en macOS")
        case .notRegistered: String(localized: "Sin autorizar")
        case .notFound: String(localized: "Helper no disponible en esta aplicación")
        }
    }

    func refreshStatus() async {
        #if DEBUG
        if ScreenshotMode.isActive { status = .enabled; return }
        #endif
        status = await helper.status
    }

    /// Registers the daemon (first time → "requires approval") and opens System Settings › Login Items so the
    /// user can switch RAMP on; then polls the status for two minutes (there is no callback API).
    func approve() async {
        approvalError = nil
        do {
            status = try await helper.register()
        } catch {
            approvalError = error.localizedDescription
            status = await helper.status
            return
        }
        guard status != .enabled else { return }
        helper.openApprovalSettings()
        poller?.cancel()
        poller = Task { [weak self] in
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                await self.refreshStatus()
                if self.status == .enabled { return }
            }
        }
    }

    func record(_ state: HostsSyncState) {
        lastSync = state
    }
}
