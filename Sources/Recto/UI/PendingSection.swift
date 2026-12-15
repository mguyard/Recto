import SwiftUI

/// Fiches en attente de validation, dans le panneau de la barre des menus : les plus récentes,
/// sans défilement. Au-delà de `PendingCards.panelLimit`, le nombre total et « Tout afficher »
/// (fenêtre des fiches en attente).
struct PendingSection: View {
    let summaries: [PendingCards.Summary]
    let reopen: (UUID) -> Void
    let showAll: () -> Void

    private var hasMore: Bool { summaries.count > PendingCards.panelLimit }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(hasMore ? L10n.f("%lld waiting for review", summaries.count) : L10n.t("Waiting for review"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if hasMore {
                    Button(L10n.t("Show All"), action: showAll)
                        .buttonStyle(.borderless)
                        .font(.caption.weight(.semibold))
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 2)
            ForEach(summaries.prefix(PendingCards.panelLimit)) { summary in
                PendingRow(summary: summary) { reopen(summary.id) }
            }
        }
        .padding(6)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct PendingRow: View {
    let summary: PendingCards.Summary
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            PendingStatusIcon(summary: summary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(summary.title).font(.callout.weight(.medium)).lineLimit(1)
                    if summary.isFromMCP { MCPBadge() }
                }
                Text(summary.statusText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if summary.state == .failed {
                ActionIcon(symbol: "arrow.clockwise", help: L10n.t("Try Again")) {
                    AppController.shared.retryAI(summary.id)
                }
            }
            ActionIcon(symbol: "xmark", help: L10n.t("Discard this card")) {
                AppController.shared.discard(summary.id)
            }
            .opacity(hovering ? 1 : 0)
            .allowsHitTesting(hovering)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(hovering ? Color.primary.opacity(0.06) : .clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { hovering = $0 }
        .help(L10n.t("Open the card"))
    }
}

/// Fiche envoyée par un assistant (serveur MCP).
struct MCPBadge: View {
    var body: some View {
        Image(systemName: "point.3.connected.trianglepath.dotted")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .help(L10n.t("Sent by an assistant (MCP)"))
            .accessibilityLabel(L10n.t("Sent by an assistant (MCP)"))
    }
}

/// État d'une fiche en attente : en file, analyse en cours, échec, déjà dans Contacts, prête.
struct PendingStatusIcon: View {
    let summary: PendingCards.Summary

    var body: some View {
        switch summary.state {
        case .queued:
            Image(systemName: "clock").foregroundStyle(.secondary).accessibilityHidden(true)
        case .analyzing:
            ProgressView().controlSize(.small)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
        case .ready where summary.hasDuplicate:
            Image(systemName: "person.crop.circle.badge.exclamationmark.fill")
                .foregroundStyle(.orange).accessibilityHidden(true)
        case .ready:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
        }
    }
}

extension PendingCards.Summary {
    var statusText: String {
        switch state {
        case .queued: return L10n.t("Waiting for analysis")
        case .analyzing: return L10n.t("Analyzing with Apple Intelligence…")
        case .failed: return L10n.t("Apple Intelligence failed, local analysis kept.")
        case .ready: return hasDuplicate ? L10n.t("Already in your contacts") : L10n.t("Ready to review")
        }
    }
}
