import AppKit
import SwiftUI

/// Réglages › MCP : un assistant de ce Mac (Claude, Codex…) envoie des signatures à Recto par
/// recto-mcp, en stdio. Activation, approbation automatique, compte et groupe des fiches,
/// configuration à copier dans l'assistant, fiches en attente.
struct MCPPane: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var contacts = ContactsService.shared
    private let pending = PendingCards.shared
    @State private var client: MCPClientFormat = .json
    @State private var confirmingDeleteAll = false

    var body: some View {
        GlassGroup {
            OnboardingRow(tile: rowTile("point.3.connected.trianglepath.dotted", TilePalette.teal),
                          title: L10n.t("Turn on the MCP server"),
                          detail: L10n.t("An assistant on this Mac (Claude, Codex…) can send signatures to Recto, then save the cards you agree to. Everything stays on this Mac.")) {
                Toggle("", isOn: $settings.mcpEnabled).toggleStyle(.switch).labelsHidden()
            }
            OnboardingRow(tile: rowTile("checkmark.seal.fill", TilePalette.green),
                          title: L10n.t("Approve automatically"),
                          detail: L10n.t("Cards from the assistant are saved as soon as they are analyzed. People already in Contacts always wait for your review."),
                          divider: false) {
                Toggle("", isOn: $settings.mcpAutoApprove).toggleStyle(.switch).labelsHidden()
                    .disabled(!settings.mcpEnabled)
            }
        }
        .onChange(of: settings.mcpEnabled) { _, _ in AppController.shared.updateMCPState() }

        PaneSection(title: L10n.t("Where the assistant's contacts go"))
        GlassGroup { destination }

        PaneSection(title: L10n.t("Set up your assistant"))
        GlassGroup {
            VStack(alignment: .leading, spacing: 10) {
                Picker("", selection: $client) {
                    ForEach(MCPClientFormat.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                ConfigBlock(text: client.configuration(command: Self.commandPath, name: Self.serverName))
                Text(client.hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .opacity(settings.mcpEnabled ? 1 : 0.5)
        }

        PaneSection(title: L10n.t("Waiting for review"))
        GlassGroup {
            OnboardingRow(tile: rowTile("tray.full.fill", TilePalette.orange),
                          title: pending.summaries.count == 1 ? L10n.t("1 card waiting for review")
                              : L10n.f("%lld cards waiting for review", pending.summaries.count),
                          detail: L10n.t("Cards sent by the assistant or kept for later, on this Mac."),
                          divider: false) {
                Button(L10n.t("Delete All…"), role: .destructive) { confirmingDeleteAll = true }
                    .buttonStyle(.glass)
                    .disabled(pending.summaries.isEmpty)
            }
        }
        .confirmationDialog(L10n.t("Delete all cards waiting for review?"), isPresented: $confirmingDeleteAll) {
            Button(L10n.t("Delete All"), role: .destructive) {
                AppController.shared.discard(pending.summaries.map(\.id))
            }
        } message: {
            Text(L10n.t("Their details are deleted. This cannot be undone."))
        }
    }

    @ViewBuilder
    private var destination: some View {
        let account = contacts.account(withID: settings.mcpAccountID)
        OnboardingRow(tile: rowTile("tray.full.fill", TilePalette.brown), title: L10n.t("Account"),
                      detail: L10n.t("Contacts saved from the assistant's cards go to this account.")) {
            Picker("", selection: $settings.mcpAccountID) {
                Text(L10n.t("Same as other cards")).tag("")
                ForEach(contacts.accounts) { account in
                    Label { Text(account.name) } icon: { AccountIcon(account: account) }.tag(account.id)
                }
            }
            .labelsHidden().fixedSize()
        }
        let groups = account.map { contacts.groups(inAccount: $0.id) } ?? []
        OnboardingRow(tile: rowTile("folder.fill", TilePalette.blue), title: L10n.t("Group"),
                      detail: groupDetail(account: account, groups: groups), divider: false) {
            if let account, account.supportsGroups, !groups.isEmpty {
                Picker("", selection: $settings.mcpGroupID) {
                    Text(L10n.t("No group")).tag("")
                    ForEach(groups) { group in Text(group.name).tag(group.id) }
                }
                .labelsHidden().fixedSize()
            }
        }
        .onChange(of: settings.mcpAccountID) { _, _ in settings.mcpGroupID = "" }
    }

    private func groupDetail(account: AccountInfo?, groups: [GroupInfo]) -> String {
        guard let account else { return L10n.t("Choose an account to put the assistant's contacts in a group.") }
        if !account.supportsGroups { return L10n.t("Exchange accounts don't support groups on macOS.") }
        return groups.isEmpty ? L10n.t("No groups in this account. Create them in the Contacts app.")
            : L10n.t("Optional: puts the assistant's contacts in this group.")
    }

    /// recto-mcp, à côté de l'exécutable de l'app (Recto.app/Contents/MacOS).
    static var commandPath: String {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/recto-mcp").path
    }

    /// Nom du serveur chez l'assistant : distinct pour Recto Dev, pour déclarer les deux.
    static var serverName: String {
        #if DEBUG
        return "recto-dev"
        #else
        return "recto"
        #endif
    }
}

/// Format de configuration attendu par chaque assistant.
enum MCPClientFormat: CaseIterable, Identifiable {
    case json, claudeCode, codex

    var id: Self { self }

    var title: String {
        switch self {
        case .json: return "JSON"
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        }
    }

    func configuration(command: String, name: String) -> String {
        let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        switch self {
        case .json:
            return """
            {
              "mcpServers": {
                "\(name)": {
                  "command": "\(escaped)"
                }
              }
            }
            """
        case .claudeCode:
            return "claude mcp add --scope user \(name) -- \"\(escaped)\""
        case .codex:
            return "[mcp_servers.\(name)]\ncommand = \"\(escaped)\""
        }
    }

    var hint: String {
        switch self {
        case .json: return L10n.t("For Claude Desktop, Cursor and most assistants: add it to their MCP settings file, then restart the assistant.")
        case .claudeCode: return L10n.t("Run this command in Terminal, then start a new Claude Code session.")
        case .codex: return L10n.t("Add these lines to ~/.codex/config.toml, then start a new Codex session.")
        }
    }
}

/// Texte de configuration, sélectionnable, avec un bouton pour le copier.
private struct ConfigBlock: View {
    let text: String
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(verbatim: text)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(action: copy) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .help(copied ? L10n.t("Copied") : L10n.t("Copy"))
            .accessibilityLabel(copied ? L10n.t("Copied") : L10n.t("Copy"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: .rect(cornerRadius: 8))
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        withAnimation { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { copied = false }
        }
    }
}
