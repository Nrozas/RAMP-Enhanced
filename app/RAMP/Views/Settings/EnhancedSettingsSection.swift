import SwiftUI
import AppKit
import RAMPCore

/// Initial choice is committed before downloading or starting any services.
struct EnhancedSetupView: View {
    @Environment(AppModel.self) private var app
    @State private var folder = ""
    @State private var error: String?
    @State private var saving = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Ramp Enhanced — primera instalación").font(.title2)
            Text("Esta edición usa datos, puertos y registros separados de RAMP. Elige la carpeta para localhost antes de instalar los servicios.")
            TextField("Carpeta localhost (ruta absoluta)", text: $folder)
            Button("Elegir carpeta…") {
                let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
                if panel.runModal() == .OK, let url = panel.url { folder = url.path }
            }
            if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
            Button(saving ? String(localized: "Preparando…") : String(localized: "Guardar e iniciar instalación")) {
                saving = true
                Task {
                    do {
                        _ = try LocalhostRoot.validate(URL(filePath: folder), paths: app.paths)
                        var config = RampConfig()
                        config.apache.port = 8080
                        config.mysql.port = 13306
                        config.mysql.tmpSocketSymlink = false
                        config.redis.port = 16379
                        config.elasticsearch.httpPort = 19200
                        config.elasticsearch.transportPort = 19300
                        config.hosts.manageHostsFile = true
                        try await app.configStore.save(config)
                        do { _ = try await app.configStore.setLocalhostRoot(folder, copyContents: false) }
                        catch { try? FileManager.default.removeItem(at: app.paths.configFile); throw error }
                        app.needsEnhancedSetup = false
                        await app.launch()
                    } catch { self.error = error.localizedDescription }
                    saving = false
                }
            }.disabled(folder.isEmpty || saving)
            Text("Los dominios se configuran automáticamente en este Mac, con autorización de macOS. Se conservan las entradas del RAMP original. No se modifican /tmp/mysql.sock ni los comandos de terminal compartidos.")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(width: 560)
    }
}

struct EnhancedSettingsSection: View {
    @Environment(AppModel.self) private var app
    @State private var folder = ""
    @State private var migrate = true
    @State private var listing = false
    @State private var lan = false
    @State private var addresses: [String] = []
    @State private var busy = false
    private enum Zone { case domains, localhost, lan, https }
    @State private var activeZone: Zone = .localhost
    @State private var notice: String?
    @State private var trusting = false
    @State private var localhostHTTPS = false

    var body: some View {
        Group {
            Section("Dominios locales — autorización") {
                LabeledContent("Permiso permanente", value: app.hostsHelper.statusText)
                Text("Autoriza el helper de Ramp Enhanced una vez en macOS. Después podrá actualizar los dominios locales sin pedir la contraseña en cada cambio. Solo gestiona las entradas de Enhanced; conserva las de RAMP y las tuyas.")
                    .font(.caption).foregroundStyle(.secondary)
                if !app.hostsHelper.supportsPersistentApproval {
                    Text("Esta copia necesita firma de Apple Development con tu equipo en la aplicación y en el helper. La firma local sin equipo solo permite el permiso por operación.")
                        .font(.caption).foregroundStyle(.orange)
                }
                if app.hostsHelper.status != .enabled {
                    Button(app.hostsHelper.status == .requiresApproval ? String(localized: "Abrir aprobación en macOS…") : String(localized: "Autorizar una vez…")) {
                        perform(.domains) {
                            await app.hostsHelper.approve()
                            if let error = app.hostsHelper.approvalError { throw EnhancedError.message(error) }
                            if app.hostsHelper.status == .enabled {
                                await app.syncHosts()
                                notice = String(localized: "Helper autorizado. Los cambios de dominios usarán este permiso.")
                            } else {
                                notice = String(localized: "Activa Ramp Enhanced en Ajustes del Sistema › General › Ítems de inicio y extensiones.")
                            }
                        }
                    }
                    .disabled(!app.hostsHelper.supportsPersistentApproval)
                }
                Button("Comprobar autorización") { Task { await app.hostsHelper.refreshStatus() } }
                feedback(for: .domains)
            }
            .disabled(busy || app.settings.isSaving)
            Section("Ramp Enhanced — localhost") {
                Toggle("Mostrar archivos si no hay index", isOn: $listing)
                Text("Sin index.php ni index.html: listado activado, archivos; desactivado, Not Found (404). Los archivos ocultos no aparecen en el listado. Si permites LAN, el listado también será accesible desde la red.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Guardar listado de localhost") {
                    perform {
                        try await saveNetwork(.directoryListing(listing))
                        notice = String(localized: "Listado de localhost guardado.")
                    }
                }
                TextField("Carpeta localhost", text: $folder)
                Button("Elegir carpeta…") {
                    let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url { folder = url.path }
                }
                Toggle("Copiar contenido actual y actualizar proyectos dentro de localhost", isOn: $migrate)
                Text("Para copiar, indica una carpeta nueva que todavía no exista. Detén los servicios y los editores que escriban en ella. Se verifica la copia y se conserva el original. Sin copiar, se usa la carpeta elegida tal como está.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Aplicar carpeta") {
                    perform {
                        let states = await app.stack.status()
                        guard states.values.allSatisfy({ $0 == .stopped }) else {
                            throw EnhancedError.message(String(localized: "Detén todos los servicios antes de cambiar localhost."))
                        }
                        _ = try await app.stack.relocateLocalhost(to: folder, copyContents: migrate)
                        await app.reloadConfig()
                        notice = String(localized: "Carpeta guardada. El original se conserva. Los servicios siguen detenidos.")
                    }
                }
                feedback(for: .localhost)
            }.disabled(busy || app.settings.isSaving)
            Section("Acceso LAN") {
                Toggle("Permitir acceso desde la red privada", isOn: $lan)
                Text("localhost será accesible por IP. Cada proyecto requiere además su propio permiso LAN. Solo se admiten clientes locales y redes privadas; las redes VPN privadas también pueden tener acceso. phpMyAdmin y Elasticvue permanecen locales.")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(addresses, id: \.self) { address in
                    if let url = LocalNetwork.url(address: address, port: app.config.apache.port) {
                        HStack {
                            Text(url.absoluteString).textSelection(.enabled)
                            Button("Copiar URL") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(url.absoluteString, forType: .string)
                            }.disabled(!app.config.apache.lanEnabled)
                        }
                    }
                }
                Button("Actualizar IP") { addresses = LocalNetwork.addresses() }
                Button("Guardar LAN") {
                    perform(.lan) { try await saveNetwork(.lan(lan)); notice = String(localized: "LAN guardada. Los demás ajustes pendientes se conservan.") }
                }
                feedback(for: .lan)
            }
            .disabled(busy || app.settings.isSaving)
            Section("HTTPS local") {
                Toggle("Activar HTTPS para localhost", isOn: $localhostHTTPS)
                Button("Guardar HTTPS de localhost") {
                    perform(.https) {
                        try await saveNetwork(.localhostHTTPS(localhostHTTPS))
                        notice = String(localized: "HTTPS de localhost guardado.")
                    }
                }
                LabeledContent("Puerto HTTPS", value: String(app.config.apache.httpsPort))
                Text("El puerto se ajusta automáticamente al perfil de puertos y se aplica al guardarlo en Servicios. Para elegir otro puerto, usa el perfil Personalizados.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Confiar en la CA local en este Mac…") { trusting = true }
                Button("Mostrar certificado público de la CA") {
                    NSWorkspace.shared.activateFileViewerSelecting([LocalCertificates(paths: app.paths).caCertificate])
                }
                Text("Activa HTTPS en el editor de cada proyecto. Para otros dispositivos: copia únicamente ca.pem, instala su confianza y configura DNS/hosts para que el nombre del proyecto apunte a la IP de este Mac. El certificado no cubre la URL por IP. Nunca compartas ca-key.pem ni key.pem. En iOS hay que activar además la confianza total del certificado raíz; Firefox puede necesitar importación en su propio almacén.")
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                feedback(for: .https)
            }
            .disabled(busy || app.settings.isSaving)
            .confirmationDialog("Confiar en Ramp Enhanced Local CA", isPresented: $trusting) {
                Button("Instalar confianza para mi usuario") {
                    perform(.https) {
                        try await LocalCertificates(paths: app.paths).trustForCurrentUser()
                        notice = String(localized: "CA añadida al llavero de inicio de sesión. Reinicia el navegador si es necesario.")
                    }
                }
            } message: {
                Text("Los certificados emitidos por esta CA serán de confianza para HTTPS en tu cuenta. Para revocarla, elimina Ramp Enhanced Local CA de Acceso a Llaveros. Generar certificados por sí solo no instala confianza.")
            }
        }
        .onChange(of: app.hostsHelper.status) { _, status in
            if status == .enabled { Task { await app.syncHosts() } }
        }
        .onAppear {
            Task { await app.hostsHelper.refreshStatus() }
            folder = LocalhostRoot.effective(config: app.config, paths: app.paths).path
            localhostHTTPS = app.config.apache.localhostHTTPS
            listing = app.config.apache.directoryListingEnabled
            lan = app.config.apache.lanEnabled
            addresses = LocalNetwork.addresses()
        }
    }

    private func saveNetwork(_ change: NetworkSettingChange) async throws {
        let previous = try await app.configStore.load()
        let next = try change.applying(to: previous)
        _ = try ApacheConfigGenerator(config: next, paths: app.paths).render()
        if next.apache.httpsPort != previous.apache.httpsPort || (next.apache.localhostHTTPS && !previous.apache.localhostHTTPS && !previous.vhosts.contains { $0.enabled && $0.httpsEnabled }) {
            let port = next.apache.httpsPort
            let addresses = next.apache.lanEnabled ? ["0.0.0.0"] : next.apache.listenAddresses
            let status = await Task.detached { PortProbe.check(port: port, addresses: addresses, serviceName: "HTTPS") }.value
            if case .inUse(let conflict) = status { throw conflict }
        }
        let wasRunning = (await app.stack.status())[.apache]?.isRunning == true
        let listenerChanged = previous.apache.localhostHTTPS != next.apache.localhostHTTPS || previous.apache.lanEnabled != next.apache.lanEnabled || previous.apache.httpsPort != next.apache.httpsPort
        // LAN may change wildcard binding even when the numeric port remains the same.
        if wasRunning && listenerChanged { await app.stack.stop(.apache) }
        do {
            try await app.configStore.save(next)
            let report = try await app.stack.applyConfigChangesTestingApache()
            if !report.errors.isEmpty { throw EnhancedError.message(report.errors.values.joined(separator: "\n")) }
            if wasRunning && listenerChanged {
                let state = await app.stack.start(.apache)
                guard state.isRunning else { throw EnhancedError.message(String(format: String(localized: "Apache no pudo reiniciarse: %@"), String(describing: state))) }
            }
        } catch {
            if wasRunning && listenerChanged { await app.stack.stop(.apache) }
            try await app.configStore.save(previous)
            _ = try? await app.stack.applyConfigChangesTestingApache()
            if wasRunning && listenerChanged { _ = await app.stack.start(.apache) }
            await app.reloadConfig()
            throw error
        }
        await app.reloadConfig()
    }

    @ViewBuilder private func feedback(for zone: Zone) -> some View {
        if activeZone == zone {
            if let notice { Text(notice).textSelection(.enabled) }
            if busy { ProgressView() }
        }
    }

    private func perform(_ zone: Zone = .localhost, _ action: @escaping @MainActor () async throws -> Void) {
        guard !busy, !app.settings.isSaving else { return }
        activeZone = zone
        notice = nil
        busy = true
        app.settings.networkSaving = true
        Task { @MainActor in
            defer { busy = false; app.settings.networkSaving = false }
            do { try await action() }
            catch { notice = error.localizedDescription }
        }
    }
}
