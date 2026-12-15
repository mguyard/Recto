import AppKit
import SwiftUI

/// Fenêtre « Fiches en attente » : toute la file, filtres, rejet de plusieurs fiches,
/// approbation en lot. Créée à l'ouverture, libérée à la fermeture.
@MainActor
final class PendingCardsWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    var onClose: (() -> Void)?

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered, defer: false
        )
        super.init()
        window.title = L10n.t("Pending Cards")
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 460, height: 320)
        window.contentView = NSHostingView(rootView: PendingCardsView())
        window.center()
        window.delegate = self
    }

    func show() {
        AppController.shared.bringToFront(window)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
        AppController.shared.windowDidClose()
    }
}

struct PendingCardsView: View {
    private let pending = PendingCards.shared
    @State private var filter: Filter = .all
    @State private var selection: Set<UUID> = []
    @State private var confirmingReject = false

    enum Filter: CaseIterable, Identifiable {
        case all, ready, duplicates, analyzing, failed

        var id: Self { self }

        var title: String {
            switch self {
            case .all: return L10n.t("All")
            case .ready: return L10n.t("Ready")
            // Libellés courts : les segments prennent tous la largeur du plus long.
            case .duplicates: return L10n.t("Duplicates")
            case .analyzing: return L10n.t("Analyzing")
            case .failed: return L10n.t("Failed")
            }
        }

        func includes(_ summary: PendingCards.Summary) -> Bool {
            switch self {
            case .all: return true
            case .ready: return summary.state == .ready && !summary.hasDuplicate
            case .duplicates: return summary.state == .ready && summary.hasDuplicate
            case .analyzing: return summary.state == .analyzing || summary.state == .queued
            case .failed: return summary.state == .failed
            }
        }
    }

    private var shown: [PendingCards.Summary] {
        pending.waiting.filter(filter.includes)
    }

    /// Sélection limitée aux fiches visibles : une fiche ouverte ou rejetée entre-temps n'en fait plus partie.
    private var selectedIDs: [UUID] {
        shown.map(\.id).filter(selection.contains)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $filter) {
                ForEach(Filter.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .padding(12)

            List(selection: $selection) {
                ForEach(shown) { summary in
                    PendingCardRow(summary: summary).tag(summary.id)
                }
            }
            .contextMenu(forSelectionType: UUID.self) { ids in
                Button(L10n.t("Open")) { ids.forEach { AppController.shared.reopen($0) } }
                Button(L10n.t("Approve")) {
                    AppController.shared.approveReadyCards(among: ids)
                    selection.subtract(ids)
                }
                .disabled(!pending.waiting.contains { ids.contains($0.id) && $0.state == .ready })
                Button(L10n.t("Reject…"), role: .destructive) {
                    selection = ids
                    confirmingReject = true
                }
            } primaryAction: { ids in
                // Double-clic : la fiche s'ouvre, pour la relire ou trancher un doublon.
                ids.forEach { AppController.shared.reopen($0) }
            }
            .overlay {
                if shown.isEmpty {
                    ContentUnavailableView(L10n.t("No cards waiting for review"), systemImage: "tray")
                }
            }

            Divider()
            HStack {
                Button(L10n.t("Reject Selected…"), role: .destructive) { confirmingReject = true }
                    .disabled(selectedIDs.isEmpty)
                Spacer()
                approveButton
            }
            .padding(12)
        }
        .frame(minWidth: 460, minHeight: 320)
        .confirmationDialog(rejectTitle, isPresented: $confirmingReject) {
            Button(L10n.t("Reject"), role: .destructive) {
                AppController.shared.discard(selectedIDs)
                selection = []
            }
        } message: {
            Text(selectedIDs.count > 1
                 ? L10n.t("Their details are deleted. This cannot be undone.")
                 : L10n.t("Its details are deleted. This cannot be undone."))
        }
    }

    /// Avec une sélection : seulement les fiches sélectionnées ; sinon toute la file.
    /// Mêmes règles dans les deux cas : une personne déjà dans Contacts reste en attente.
    @ViewBuilder
    private var approveButton: some View {
        let selected = Set(selectedIDs)
        if selected.isEmpty {
            Button(L10n.t("Approve All Without Duplicates")) {
                AppController.shared.approveReadyCards()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!pending.waiting.contains { $0.state == .ready })
            .help(L10n.t("Saves every ready card whose person is not already in Contacts, in one go. Cards already in Contacts stay here until you review them."))
        } else {
            Button(L10n.t("Approve Selected")) {
                AppController.shared.approveReadyCards(among: selected)
                selection = []
            }
            .buttonStyle(.borderedProminent)
            .disabled(!shown.contains { selected.contains($0.id) && $0.state == .ready })
            .help(L10n.t("Saves the selected cards that are ready, in one go. Cards already in Contacts stay here until you review them."))
        }
    }

    private var rejectTitle: String {
        let count = selectedIDs.count
        return count > 1 ? L10n.f("Reject %lld cards?", count) : L10n.t("Reject this card?")
    }
}

private struct PendingCardRow: View {
    let summary: PendingCards.Summary

    var body: some View {
        HStack(spacing: 10) {
            PendingStatusIcon(summary: summary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(summary.title).font(.callout.weight(.medium)).lineLimit(1)
                    if summary.isFromMCP { MCPBadge() }
                }
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            // Date figée à l'affichage : pas de rafraîchissement continu.
            Text(summary.queuedAt.formatted(.relative(presentation: .named)))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 3)
    }

    private var detail: String {
        summary.organization.isEmpty ? summary.statusText : summary.organization + " · " + summary.statusText
    }
}
