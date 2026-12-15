import Foundation
import RectoExchange

// Passage d'une capture en mémoire (CaptureSession, CardModel, ContactDraft) à son fichier
// dans la file d'attente (PendingCapture), et retour. Tout ce que l'utilisateur a vu ou choisi
// est conservé : valeurs, identifiants des entrées, champs corrigés, exclusions, fusion.
// Le logo et la recherche de doublon ne le sont pas : ils sont refaits à la réouverture.

extension DraftSnapshot {
    init(_ draft: ContactDraft) {
        func labeled(_ entries: [LabeledEntry]) -> [Labeled] {
            entries.map {
                Labeled(id: $0.id, label: $0.label, value: $0.value, original: $0.original,
                        region: $0.region, labelIsGuess: $0.labelIsGuess)
            }
        }
        self.init(
            text: Dictionary(uniqueKeysWithValues: draft.text.map { ($0.key.rawValue, $0.value) }),
            birthday: draft.birthday,
            phones: labeled(draft.phones),
            emails: labeled(draft.emails),
            urls: labeled(draft.urls),
            addresses: draft.addresses.map {
                Postal(id: $0.id, label: $0.label, street: $0.street, postalCode: $0.postalCode, city: $0.city,
                       state: $0.state, country: $0.country, isoCountryCode: $0.isoCountryCode)
            },
            socialProfiles: draft.socialProfiles.map { Social(id: $0.id, service: $0.service, username: $0.username, url: $0.url) },
            instantMessages: draft.instantMessages.map { Messaging(id: $0.id, service: $0.service, username: $0.username) },
            dates: draft.dates.map { DateValue(id: $0.id, label: $0.label, date: $0.date) },
            relations: labeled(draft.relations),
            addedFields: draft.addedFields.map(\.rawValue).sorted()
        )
    }
}

extension ContactDraft {
    /// Remplit le brouillon depuis un fichier. Un champ inconnu (format plus récent) est ignoré.
    func apply(_ snapshot: DraftSnapshot) {
        func labeled(_ values: [DraftSnapshot.Labeled]) -> [LabeledEntry] {
            values.map {
                LabeledEntry(id: $0.id, label: $0.label, value: $0.value, original: $0.original,
                             region: $0.region, labelIsGuess: $0.labelIsGuess)
            }
        }
        text = Dictionary(uniqueKeysWithValues: snapshot.text.compactMap { key, value in
            FieldKind(rawValue: key).map { ($0, value) }
        })
        birthday = snapshot.birthday
        phones = labeled(snapshot.phones)
        emails = labeled(snapshot.emails)
        urls = labeled(snapshot.urls)
        addresses = snapshot.addresses.map {
            PostalEntry(id: $0.id, label: $0.label, street: $0.street, postalCode: $0.postalCode, city: $0.city,
                        state: $0.state, country: $0.country, isoCountryCode: $0.isoCountryCode)
        }
        socialProfiles = snapshot.socialProfiles.map { SocialEntry(id: $0.id, service: $0.service, username: $0.username, url: $0.url) }
        instantMessages = snapshot.instantMessages.map { MessagingEntry(id: $0.id, service: $0.service, username: $0.username) }
        dates = snapshot.dates.map { DateEntry(id: $0.id, label: $0.label, date: $0.date) }
        relations = labeled(snapshot.relations)
        addedFields = Set(snapshot.addedFields.compactMap(FieldKind.init(rawValue:)))
    }
}

extension CaptureOrigin {
    var record: PendingCapture.Origin {
        switch self {
        case .selection(let app): return .init(kind: "selection", detail: app)
        case .service(let app): return .init(kind: "service", detail: app)
        case .clipboard: return .init(kind: "clipboard")
        case .screenCapture: return .init(kind: "screenCapture")
        case .camera: return .init(kind: "camera")
        case .file(let name): return .init(kind: "file", detail: name)
        case .vCard: return .init(kind: "vCard")
        case .shortcut: return .init(kind: "shortcut")
        case .mcp(let source): return .init(kind: "mcp", detail: source)
        case .manual: return .init(kind: "manual")
        }
    }

    init(record: PendingCapture.Origin) {
        switch record.kind {
        case "selection": self = .selection(app: record.detail)
        case "service": self = .service(app: record.detail)
        case "clipboard": self = .clipboard
        case "screenCapture": self = .screenCapture
        case "camera": self = .camera
        case "file": self = .file(name: record.detail ?? "")
        case "vCard": self = .vCard
        case "shortcut": self = .shortcut
        case "mcp": self = .mcp(source: record.detail)
        default: self = .manual
        }
    }
}

extension AIState {
    var record: PendingCapture.Analysis {
        switch self {
        case .idle: return .init(state: "idle")
        case .running: return .init(state: "running")
        case .done(let duration): return .init(state: "done", duration: duration)
        case .unavailable(let reason): return .init(state: "unavailable", message: reason)
        case .failed(let reason): return .init(state: "failed", message: reason)
        case .disabled: return .init(state: "disabled")
        case .imported: return .init(state: "imported")
        }
    }

    init(record: PendingCapture.Analysis) {
        switch record.state {
        case "running": self = .running
        case "done": self = .done(record.duration ?? 0)
        case "unavailable": self = .unavailable(record.message ?? "")
        case "failed": self = .failed(record.message ?? "")
        case "disabled": self = .disabled
        case "imported": self = .imported
        default: self = .idle
        }
    }
}

@MainActor
extension PendingCapture {
    /// Fichier d'une capture. `queuedAt` : date de la première mise en attente (ordre de la file).
    init(session: CaptureSession, queuedAt: Date) {
        self.init(
            id: session.id,
            submissionID: session.submissionID,
            origin: session.origin.record,
            sourceText: session.sourceText,
            startedAt: session.startedAt,
            queuedAt: queuedAt,
            status: session.isAnalyzing ? .analyzing : .ready,
            analysis: session.aiState.record,
            selectedCardID: session.selectedID,
            cards: session.cards.map(Card.init(card:))
        )
    }
}

@MainActor
extension PendingCapture.Card {
    init(card: CardModel) {
        self.init(
            id: card.id,
            draft: DraftSnapshot(card.draft),
            edited: card.edited.map(\.rawValue).sorted(),
            included: card.included,
            saveMode: card.saveMode.rawValue,
            suggestedSaveMode: card.suggestedSaveMode.rawValue,
            excludedFields: card.excludedFields.map(\.rawValue).sorted(),
            excludedEntries: card.excludedEntries.sorted { $0.uuidString < $1.uuidString },
            mergeChoices: card.mergeChoices
                .sorted { $0.key.uuidString < $1.key.uuidString }
                .map { entryID, choice in
                    if case .replace(let target) = choice {
                        return PendingCapture.MergeChoice(entryID: entryID, replacing: target)
                    }
                    return PendingCapture.MergeChoice(entryID: entryID, replacing: nil)
                },
            duplicateIdentifier: card.duplicate?.identifier,
            duplicateName: card.duplicate?.displayName,
            duplicateReason: card.duplicate.map { "\($0.reason)" },
            duplicateDecision: card.duplicateDecision.map {
                PendingCapture.DuplicateDecision(contactID: $0.contactID, fingerprint: $0.fingerprint)
            },
            accountID: card.accountID,
            groupID: card.groupID,
            updateAccountID: card.updateAccountID,
            movesPerson: card.movesPerson ? true : nil,
            unifiedPicked: card.unifiedChoices.picked.isEmpty ? nil : card.unifiedChoices.picked,
            unifiedExcluded: card.unifiedChoices.excluded.isEmpty ? nil : card.unifiedChoices.excluded.sorted(),
            useLogo: card.useLogo,
            replacePhoto: card.replacePhoto
        )
    }
}

@MainActor
extension CaptureSession {
    /// Capture relue depuis la file, telle qu'elle a été mise en attente.
    /// `previousDuplicates` : identifiant du doublon de chaque fiche à ce moment-là, pour que
    /// la nouvelle recherche garde le choix de l'utilisateur si c'est toujours le même contact.
    static func restoring(_ capture: PendingCapture) -> (session: CaptureSession, previousDuplicates: [UUID: String]) {
        let session = CaptureSession(
            id: capture.id, sourceText: capture.sourceText,
            origin: CaptureOrigin(record: capture.origin), startedAt: capture.startedAt
        )
        session.submissionID = capture.submissionID
        var previous: [UUID: String] = [:]
        session.cards = capture.cards.map { record in
            let card = CardModel(id: record.id)
            card.draft.apply(record.draft)
            card.edited = Set(record.edited.compactMap(FieldKind.init(rawValue:)))
            card.included = record.included
            card.saveMode = SaveMode(rawValue: record.saveMode) ?? .create
            card.suggestedSaveMode = SaveMode(rawValue: record.suggestedSaveMode) ?? .create
            card.excludedFields = Set(record.excludedFields.compactMap(FieldKind.init(rawValue:)))
            card.excludedEntries = Set(record.excludedEntries)
            // Fichier modifié à la main avec deux choix pour la même valeur : le dernier l'emporte.
            card.mergeChoices = Dictionary(record.mergeChoices.map {
                ($0.entryID, $0.replacing.map(MergeChoice.replace) ?? .add)
            }, uniquingKeysWith: { _, last in last })
            card.duplicateDecision = record.duplicateDecision.map {
                DuplicateDecision(contactID: $0.contactID, fingerprint: $0.fingerprint)
            }
            card.accountID = record.accountID
            card.groupID = record.groupID
            card.updateAccountID = record.updateAccountID
            card.movesPerson = record.movesPerson ?? false
            card.unifiedChoices = UnifiedCard.Choices(picked: record.unifiedPicked ?? [:], excluded: Set(record.unifiedExcluded ?? []))
            card.useLogo = record.useLogo
            card.replacePhoto = record.replacePhoto
            if let identifier = record.duplicateIdentifier { previous[card.id] = identifier }
            return card
        }
        // Fiche sélectionnée absente (fichier retouché) : la première.
        session.selectedID = session.cards.contains { $0.id == capture.selectedCardID }
            ? capture.selectedCardID : session.cards.first?.id
        session.aiState = AIState(record: capture.analysis)
        return (session, previous)
    }
}
