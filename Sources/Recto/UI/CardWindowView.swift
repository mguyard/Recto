import Contacts
import SwiftUI

/// Actions de la fenêtre, fournies par son contrôleur.
struct CardActions {
    var save: (_ openAfter: Bool) -> Void
    var cancel: () -> Void
    var retryAI: () -> Void
    var searchLinkedIn: (CardModel) -> Void
    var acceptLinkedIn: () -> Void
    var dismissLinkedIn: () -> Void
    var recheckDuplicate: (CardModel) -> Void
}

/// Fenêtre d'une capture : une ou plusieurs fiches à vérifier puis enregistrer.
struct CardWindowView: View {
    let session: CaptureSession
    /// Barre de titre transparente (boutons rouge et jaune) : bande réservée en haut, sous
    /// laquelle rien ne défile.
    var titleBarHeight: CGFloat = 28
    let actions: CardActions

    var body: some View {
        ZStack {
            // Mise en arrière-plan : bouton jaune de la fenêtre (SessionWindowController).
            VStack(spacing: 0) {
                Color.clear.frame(height: titleBarHeight)
                if session.cards.count > 1 {
                    PeopleStrip(session: session)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let card = session.selectedCard {
                    CardEditor(card: card, draft: card.draft, session: session, actions: actions)
                        .id(card.id)
                }
                Divider()
                FooterBar(session: session, actions: actions)
            }
            // La bande ci-dessus remplace la marge de la barre de titre : sans cela, la liste
            // défile jusque sous les boutons de la fenêtre.
            .ignoresSafeArea(.container, edges: .top)
            .animation(.smooth, value: session.cards.count)

            GlowBorder(active: session.isAnalyzing)
        }
        .frame(minWidth: 420, idealWidth: 480, minHeight: 520, idealHeight: 700)
    }
}

// MARK: - Plusieurs personnes

private struct PeopleStrip: View {
    let session: CaptureSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.f("%lld people found", session.cards.count))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(session.cards) { card in
                        PersonChip(card: card, selected: card.id == session.selectedCard?.id) {
                            session.selectedID = card.id
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
        }
        .padding(.bottom, 6)
    }
}

private struct PersonChip: View {
    @Bindable var card: CardModel
    var selected: Bool
    var select: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: $card.included)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help(L10n.t("Include this contact when saving"))
            AvatarView(initials: card.draft.initials, seed: card.draft.fullName, logo: nil, analyzing: false, size: 24)
            Text(card.title)
                .font(.callout.weight(selected ? .semibold : .regular))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule().fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05))
        )
        .opacity(card.included ? 1 : 0.55)
        .contentShape(Capsule())
        .onTapGesture(perform: select)
    }
}

// MARK: - Éditeur d'une fiche

private struct CardEditor: View {
    @Bindable var card: CardModel
    @Bindable var draft: ContactDraft
    let session: CaptureSession
    let actions: CardActions
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                CardHeader(card: card, session: session, actions: actions)

                if let suggestion = session.linkedInSuggestion {
                    LinkedInBanner(url: suggestion, accept: actions.acceptLinkedIn, dismiss: actions.dismissLinkedIn)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let duplicate = card.duplicate {
                    DuplicateBanner(card: card, duplicate: duplicate)
                }

                if card.unifiesCards {
                    UnifiedSection(card: card)
                } else if card.saveMode == .update, let existing = card.existingContact {
                    ChangesSection(card: card, existing: existing)
                }

                ForEach(FieldSection.allCases) { section in
                    let kinds = visibleKinds(in: section)
                    if !kinds.isEmpty {
                        FormSection(title: section.title) {
                            ForEach(kinds) { kind in
                                FieldEditor(kind: kind, card: card, draft: draft, analyzing: session.isAnalyzing)
                            }
                        }
                    }
                }

                AddFieldMenu(card: card, draft: draft, visible: Set(FieldSection.allCases.flatMap(visibleKinds)))

                if !session.sourceText.isEmpty {
                    SourceTextView(text: session.sourceText, origin: session.origin)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, session.cards.count > 1 ? 10 : 8)
            .padding(.bottom, 18)
            .animation(.smooth, value: session.linkedInSuggestion)
        }
        .scrollIndicators(.automatic)
        // Rien ne déborde au-dessus de la liste, dans la bande de la barre de titre.
        .clipped()
    }

    private func visibleKinds(in section: FieldSection) -> [FieldKind] {
        FieldKind.allCases.filter { kind in
            kind.section == section
                && (settings.template.contains(kind) || draft.hasValue(kind) || draft.addedFields.contains(kind))
        }
    }
}

// MARK: - En-tête

private struct CardHeader: View {
    @Bindable var card: CardModel
    let session: CaptureSession
    let actions: CardActions

    var body: some View {
        VStack(spacing: 8) {
            AvatarView(
                initials: card.draft.initials,
                seed: card.draft.fullName,
                logo: card.headerPhoto,
                analyzing: session.isAnalyzing
            )

            Group {
                if card.draft.fullName.isEmpty && session.isAnalyzing {
                    ShimmerBar(widthFraction: 1).frame(width: 170, height: 22)
                } else {
                    Text(card.draft.fullName.isEmpty ? card.title : card.draft.fullName)
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)
                }
            }
            .animation(.smooth, value: card.draft.fullName)

            let subtitle = [card.draft.value(.jobTitle), card.draft.value(.organizationName)]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }

            StatusPill(state: session.aiState, origin: session.origin, retry: actions.retryAI)
                .padding(.top, 2)

            HStack(spacing: 8) {
                Button {
                    actions.searchLinkedIn(card)
                } label: {
                    Label(L10n.t("Search on LinkedIn"), systemImage: "magnifyingglass")
                }
                .help(L10n.t("Opens a LinkedIn search. Copy the profile address (⌘L then ⌘C) and Recto will offer to add it."))
                .disabled(card.draft.fullName.isEmpty)

                if card.logoState == .loading {
                    ProgressView().controlSize(.small)
                } else if card.logoState == .found {
                    LogoPhotoButton(card: card)
                }
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Logo comme photo. Une fiche existante qui a déjà une photo ne la perd que sur demande,
/// et le bouton permet d'y revenir tant que rien n'est enregistré.
private struct LogoPhotoButton: View {
    @Bindable var card: CardModel

    var body: some View {
        if card.existingPhoto == nil {
            Toggle(L10n.t("Company logo as photo"), isOn: $card.useLogo)
                .toggleStyle(.button)
        } else if card.replacePhoto {
            Button {
                card.replacePhoto = false
            } label: {
                Label(L10n.t("Restore original photo"), systemImage: "arrow.uturn.backward")
            }
        } else {
            Button {
                card.replacePhoto = true
            } label: {
                Label(L10n.t("Replace photo with logo"), systemImage: "photo")
            }
        }
    }
}

private struct StatusPill: View {
    let state: AIState
    let origin: CaptureOrigin
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: state == .running)
                Text(text)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassEffect(.regular.tint(tint.opacity(0.25)), in: .capsule)

            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if case .failed = state {
                Button(action: retry) {
                    Label(L10n.t("Try Again"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(.glass)
                .controlSize(.small)
                .help(L10n.t("Runs Apple Intelligence again. Fields you edited are kept."))
            }
        }
        .animation(.smooth, value: state)
    }

    private var symbol: String {
        switch state {
        case .running: return "sparkles"
        case .done: return "checkmark.seal.fill"
        case .unavailable, .disabled: return "bolt.horizontal"
        case .failed: return "exclamationmark.triangle"
        case .imported: return "person.crop.rectangle.stack"
        case .idle: return origin.symbol
        }
    }

    private var text: String {
        switch state {
        case .running: return L10n.t("Analyzing with Apple Intelligence…")
        case .done(let seconds): return L10n.f("Analyzed in %.1f s", seconds)
        case .unavailable, .disabled, .failed: return L10n.t("Local analysis")
        case .imported:
            if case .vCard = origin { return L10n.t("Imported from vCard") }
            return L10n.t("Read from QR code")
        case .idle: return L10n.t("Manual entry")
        }
    }

    private var detail: String? {
        switch state {
        case .unavailable(let reason): return reason
        case .failed(let reason): return reason
        default: return nil
        }
    }

    private var tint: Color {
        switch state {
        case .running: return .purple
        case .done: return .green
        case .failed: return .orange
        default: return .gray
        }
    }
}

// MARK: - Sections et texte source

struct FormSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
                .padding(.leading, 4)
            VStack(spacing: 7) {
                content
            }
            .padding(12)
            .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        }
    }
}

private struct SourceTextView: View {
    let text: String
    let origin: CaptureOrigin
    @State var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            Text(text)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        } label: {
            Label {
                if let source = origin.sourceName {
                    Text(L10n.f("Analyzed text · %@", source))
                } else {
                    Text(L10n.t("Analyzed text"))
                }
            } icon: {
                Image(systemName: origin.symbol)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}
