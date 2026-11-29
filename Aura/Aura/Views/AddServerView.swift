import SwiftUI

struct AddServerView: View {
    @EnvironmentObject private var serverManager: ServerManager
    @Environment(\.auraDismiss) private var dismiss

    @State private var url = ""
    @State private var username = ""
    @State private var password = ""
    @State private var friendlyName = ""
    @State private var headers = ""
    @State private var isTesting = false
    @State private var error: String?

    private var formValid: Bool {
        !url.isEmpty && !username.isEmpty && !password.isEmpty && !friendlyName.isEmpty
    }

    private var isInsecureURL: Bool {
        url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("http://")
    }

    var body: some View {
        AuraPlainNavigationStack {
            Form {
                AuraSection {
                    TextField("http:// example.com:4533", text: $url)
                        .auraTextInputAutocapitalization(.never)
                        .auraAutocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Username", text: $username)
                        .auraTextInputAutocapitalization(.never)
                        .auraAutocorrectionDisabled()
                    SecureField("Password", text: $password)
                    TextField("Server Name (required)", text: $friendlyName)
                        .auraAutocorrectionDisabled()
                }

                AuraSection {
                    auraMultilineTextField("Name: value, one per line", text: $headers, maxLines: 6)
                        .auraTextInputAutocapitalization(.never)
                        .auraAutocorrectionDisabled()
                        .font(.callout.auraMonospaced())
                } header: {
                    Text("Custom Headers")
                } footer: {
                    Text("Optional. Sent with every request to this server, for a reverse proxy or a sign-in gateway in front of it.")
                }

                if isInsecureURL {
                    AuraSection {
                        AuraLabel {
                            Text("This server uses an unencrypted (HTTP) connection — your password and music are sent in the clear. Use HTTPS when possible.")
                        } icon: {
                            Image(systemName: "lock.open.fill").auraForegroundColor(.orange)
                        }
                        .font(.caption)
                    }
                }

                if isTesting {
                    AuraSection {
                        HStack(spacing: 12) {
                            AuraProgressView()
                            Text("Testing connection…")
                                .auraForegroundColor(.secondary)
                        }
                    }
                }

                if let error = error {
                    AuraSection {
                        AuraLabel {
                            Text(error)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .auraForegroundColor(.red)
                        }
                        .font(.callout)
                    }
                }
            }
            .auraSheet()
            .auraSettingsRowHeight()
            .auraNavigationTitle("add new server")
            .auraNavigationBarTitleDisplayMode(.inline)
            .auraToolbar {
                if #available(iOS 14.0, *) {
                    AuraToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                }
                if #available(iOS 14.0, *) {
                    AuraToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await addServer() } }
                        .disabled(!formValid || isTesting)
                }
                }
            }
        }
    }

    private func addServer() async {
        isTesting = true
        error = nil
        var serverURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !serverURL.hasPrefix("http://") && !serverURL.hasPrefix("https://") {
            serverURL = "https://\(serverURL)"
        }
        // Validate: only http/https with a real host (rejects file://, javascript:, garbage).
        guard let comps = URLComponents(string: serverURL),
              let scheme = comps.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = comps.host, !host.isEmpty else {
            await MainActor.run {
                error = auraLocalized("Enter a valid server address (e.g. https://music.example.com)")
                isTesting = false
            }
            return
        }
        let name = friendlyName.trimmingCharacters(in: .whitespacesAndNewlines)
        var server = ServerConfig(url: serverURL, username: username, password: password, friendlyName: name)
        server.headers = ServerHeaders.parse(headers)

        do {
            let ok = try await withThrowingTaskGroup(of: Bool.self) { group in
                group.addTask {
                    try await SubsonicClient.shared.ping(server: server)
                }
                group.addTask {
                    try await Task.auraSleep(seconds: 10)
                    throw ConnectionError.timeout
                }
                let result = try await group.next()!
                group.cancelAll()
                return result
            }
            if ok {
                await MainActor.run { serverManager.addServer(server); dismiss() }
            } else {
                await MainActor.run {
                    error = auraLocalized("Server rejected the connection — check your credentials")
                    isTesting = false
                }
            }
        } catch is ConnectionError {
            await MainActor.run {
                error = auraLocalized("Connection timed out — is the server address correct and reachable?")
                isTesting = false
            }
        } catch let urlError as URLError {
            await MainActor.run {
                self.error = Self.friendlyMessage(for: urlError)
                isTesting = false
            }
        } catch {
            await MainActor.run {
                self.error = auraLocalized("Connection failed: \(error.localizedDescription)")
                isTesting = false
            }
        }
    }

    private static func friendlyMessage(for error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet:
            return auraLocalized("No internet connection")
        case .cannotFindHost:
            return auraLocalized("Server not found — check the address")
        case .cannotConnectToHost:
            return auraLocalized("Cannot reach server — is it running?")
        case .timedOut:
            return auraLocalized("Connection timed out — is the server address correct and reachable?")
        case .secureConnectionFailed:
            return auraLocalized("SSL/TLS error — try using http:// instead of https://")
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
            return auraLocalized("Server certificate is not trusted — try using http://")
        default:
            return auraLocalized("Connection failed: \(error.localizedDescription)")
        }
    }
}

private enum ConnectionError: Error {
    case timeout
}
