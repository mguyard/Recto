import SwiftUI

// MARK: - 8. Assistant (serveur MCP)

/// Un assistant de ce Mac (Claude, Codex…) envoie des signatures à Recto ; elles attendent la
/// relecture dans le menu. Les interrupteurs sont ceux de Réglages › MCP.
struct AssistantPage: View {
    @ObservedObject private var settings = AppSettings.shared
    @State private var replay = 0

    var body: some View {
        OnboardingPageLayout(caption: DemoCaption(title: L10n.t("Demo")) { replay += 1 }) {
            PageHeader(icon: { AppTile(symbol: "point.3.connected.trianglepath.dotted", colors: TilePalette.teal) },
                       title: L10n.t("Your assistant sends, you approve"),
                       lead: L10n.t("Claude, Codex or another assistant on this Mac can send signatures to Recto. They wait for you in Recto's menu: nothing is saved without you."))
            GlassGroup {
                OnboardingRow(tile: smallTile("point.3.connected.trianglepath.dotted", TilePalette.teal),
                              title: L10n.t("Turn on the MCP server"),
                              detail: L10n.t("Off by default. No port is opened: the assistant talks to Recto on this Mac.")) {
                    Toggle("", isOn: $settings.mcpEnabled).toggleStyle(.switch).labelsHidden()
                }
                OnboardingRow(tile: smallTile("checkmark.seal.fill", TilePalette.green),
                              title: L10n.t("Approve automatically"),
                              detail: L10n.t("New people only: a duplicate always waits for your review."), divider: false) {
                    Toggle("", isOn: $settings.mcpAutoApprove).toggleStyle(.switch).labelsHidden()
                        .disabled(!settings.mcpEnabled)
                }
            }
            .onChange(of: settings.mcpEnabled) { _, _ in AppController.shared.updateMCPState() }
            VStack(alignment: .leading, spacing: 8) {
                OnboardingNotice(symbol: "info.circle.fill",
                                 text: L10n.t("The configuration to copy into your assistant (Claude Desktop, Claude Code, Codex, Cursor…) is in Settings › MCP, with a button to copy it."))
                Button(L10n.t("Open MCP Settings")) { AppController.shared.openSettings(tab: .mcp) }
                    .buttonStyle(.glass)
            }
        } right: {
            AssistantDemo(replay: replay)
        }
    }
}

/// L'assistant annonce son envoi, puis les fiches arrivent en attente, une à une.
private struct AssistantDemo: View {
    let replay: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Étape de l'animation : 0 rien, 1 message de l'assistant, 2 à 4 fiches arrivées.
    @State private var step = 0

    var body: some View {
        Group {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Your assistant")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(L10n.t("I found 3 signatures in today's emails. I'm sending them to Recto for you to approve."))
                    .font(.system(size: 13))
                Text(verbatim: "submit_signatures · 3")
                    .font(.caption.monospaced())
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color(rgb: 0x40E0D0).opacity(0.2), in: .capsule)
            }
            .padding(12)
            .frame(maxWidth: 300, alignment: .leading)
            .background(.white.opacity(0.12), in: .rect(cornerRadius: 14, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .opacity(step >= 1 ? 1 : 0)
            .offset(y: step >= 1 ? 0 : -8)
            Image(systemName: "arrow.down").font(.body.weight(.bold)).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("Waiting for review")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .padding(.horizontal, 10).padding(.bottom, 4)
                pending(L10n.t("Ready to review"), name: "Camille Exemple", symbol: "checkmark.circle.fill", tint: .green, shown: step >= 2)
                pending(L10n.t("Already in your contacts"), name: "Bastien Morel", symbol: "person.2.circle.fill", tint: .orange, shown: step >= 3)
                pending(L10n.t("Analyzing…"), name: "Zélie Exemple", symbol: "ellipsis.circle.fill", tint: .blue, shown: step >= 4)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: .rect(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
        }
        .animation(.easeOut(duration: 0.35), value: step)
        .task(id: replay) { await play() }
    }

    private func pending(_ status: String, name: String, symbol: String, tint: Color, shown: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).font(.system(size: 13, weight: .semibold))
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            Image(systemName: "point.3.connected.trianglepath.dotted").font(.caption).foregroundStyle(.secondary)
                .accessibilityLabel(L10n.t("Sent by the assistant"))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .opacity(shown ? 1 : 0)
    }

    private func play() async {
        guard !reduceMotion else { step = 4; return }
        step = 0
        for next in 1...4 {
            try? await Task.sleep(for: .milliseconds(next == 1 ? 400 : 700))
            guard !Task.isCancelled else { return }
            step = next
        }
    }
}
