#if DEBUG
import Contacts
import SwiftUI

// Aperçus Xcode (Editor › Canvas, ou ⌥⌘↩) : chaque écran avec des données d'exemple,
// sans lancer l'app ni toucher à vos contacts. Ce fichier n'existe pas dans la version finale.

@MainActor
enum PreviewSamples {
    static let signature = """
    Bien cordialement,

    Claire MARTIN
    Responsable infrastructure & sécurité
    Direction des systèmes d'information
    Groupe Hexagone
    Tour Horizon, 12 place des Lumières
    92400 Courbevoie
    Mob. 06 12 34 56 78 | Tél. 01 40 00 12 34
    claire.martin@hexagone.example | www.hexagone.example
    """

    static let actions = CardActions(
        save: { _ in }, cancel: {}, sendToBackground: {}, retryAI: {}, searchLinkedIn: { _ in },
        acceptLinkedIn: {}, dismissLinkedIn: {}, recheckDuplicate: { _ in }
    )

    /// Coordonnées repérées par l'analyse locale (présentes dès l'ouverture).
    static func fillContactInfo(_ draft: ContactDraft) {
        draft.phones = [
            LabeledEntry(label: CNLabelPhoneNumberMobile, value: "+33 6 12 34 56 78", original: "06 12 34 56 78", region: "FR"),
            LabeledEntry(label: CNLabelWork, value: "+33 1 40 00 12 34", original: "01 40 00 12 34", region: "FR")
        ]
        draft.emails = [LabeledEntry(label: CNLabelWork, value: "claire.martin@hexagone.example")]
        draft.urls = [LabeledEntry(label: CNLabelWork, value: "www.hexagone.example")]
        draft.addresses = [PostalEntry(
            street: "Tour Horizon\n12 place des Lumières", postalCode: "92400", city: "Courbevoie",
            country: "France", isoCountryCode: "FR"
        )]
    }

    /// Champs trouvés par Apple Intelligence.
    static func fillIdentity(_ draft: ContactDraft, given: String, family: String, job: String, department: String, company: String) {
        draft.text[.givenName] = given
        draft.text[.familyName] = family
        draft.text[.jobTitle] = job
        draft.text[.departmentName] = department
        draft.text[.organizationName] = company
    }

    static func session(state: AIState) -> CaptureSession {
        let session = CaptureSession(sourceText: signature, origin: .selection(app: "Outlook"))
        let card = CardModel()
        fillContactInfo(card.draft)
        if state == .running {
            card.pending = Set(FieldKind.aiFields)
        } else {
            fillIdentity(card.draft, given: "Claire", family: "Martin", job: "Responsable infrastructure & sécurité",
                         department: "Direction des systèmes d'information", company: "Groupe Hexagone")
        }
        session.cards = [card]
        session.selectedID = card.id
        session.aiState = state
        return session
    }

    static func multiPeople() -> CaptureSession {
        let session = self.session(state: .done(3.4))
        let people: [(String, String, String, String, Bool)] = [
            ("Paul", "Lefebvre", "Directeur commercial", "Atelier Nord", true),
            ("Sophie", "Bernard", "Consultante", "Cabinet Arcade", false)
        ]
        for (given, family, job, company, included) in people {
            let card = CardModel()
            fillIdentity(card.draft, given: given, family: family, job: job, department: "", company: company)
            card.included = included
            session.cards.append(card)
        }
        return session
    }

    static func duplicate() -> CaptureSession {
        let session = self.session(state: .done(2.1))
        let existing = CNMutableContact()
        existing.givenName = "Claire"
        existing.familyName = "Martin"
        existing.jobTitle = "Chef de projet infrastructure"
        existing.organizationName = "Hexagone SA"
        existing.emailAddresses = [CNLabeledValue(label: CNLabelWork, value: "claire.martin@hexagone.example" as NSString)]
        // Ancien mobile et ancienne adresse : montrent le choix Ajouter / Remplacer.
        existing.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: "+33 6 98 76 54 32"))]
        let oldAddress = CNMutablePostalAddress()
        oldAddress.street = "8 rue de la Paix"
        oldAddress.postalCode = "75002"
        oldAddress.city = "Paris"
        existing.postalAddresses = [CNLabeledValue(label: CNLabelWork, value: oldAddress.copy() as! CNPostalAddress)]
        let card = session.cards[0]
        card.duplicate = DuplicateMatch(contact: existing, reason: .email)
        card.saveMode = .update
        return session
    }

    static func linkedIn() -> CaptureSession {
        let session = self.session(state: .done(2.1))
        session.linkedInSuggestion = "https://www.linkedin.com/in/claire-martin-hexagone"
        return session
    }

    static func searchModel() -> ContactSearchModel {
        let model = ContactSearchModel()
        model.useSamples([
            ("Claire Martin", "Responsable infrastructure & sécurité", "Groupe Hexagone", "claire.martin@hexagone.example", "+33 6 12 34 56 78"),
            ("Marc Dubois", "Architecte réseau", "Groupe Hexagone", "marc.dubois@hexagone.example", "+33 6 22 33 44 55"),
            ("Martine Roux", "Acheteuse", "Ville de Saint-Rémy", "m.roux@saint-remy.example", "+33 1 30 00 00 00"),
            ("Omar Haddad", "RSSI", "Banque Rivière", "omar.haddad@banque-riviere.example", "+33 6 99 88 77 66")
        ], query: "mar")
        return model
    }

    static let searchActions = SearchActions(
        analyzeSelection: {}, captureArea: {}, scanWithIPhone: {},
        analyzeClipboard: {}, newCard: {}, openSettings: {}, openAbout: {}, reopenCard: { _ in }, close: {}
    )

    static func card(_ session: CaptureSession) -> some View {
        CardWindowView(session: session, actions: actions)
            .frame(width: 480, height: 760)
    }
}

#Preview("Fiche analysée") {
    PreviewSamples.card(PreviewSamples.session(state: .done(2.1)))
}

#Preview("Analyse en cours") {
    PreviewSamples.card(PreviewSamples.session(state: .running))
}

#Preview("Plusieurs personnes") {
    PreviewSamples.card(PreviewSamples.multiPeople())
}

#Preview("Doublon et fusion") {
    PreviewSamples.card(PreviewSamples.duplicate())
}

#Preview("Profil LinkedIn copié") {
    PreviewSamples.card(PreviewSamples.linkedIn())
}

#Preview("Analyse locale seule") {
    PreviewSamples.card(PreviewSamples.session(state: .unavailable(L10n.t("Apple Intelligence is turned off in System Settings."))))
}

#Preview("Recherche") {
    SearchView(model: PreviewSamples.searchModel(), actions: PreviewSamples.searchActions)
}

#Preview("Réglages") {
    SettingsView(state: SettingsState())
}

#Preview("Numériser avec l'iPhone") {
    ScanView(onImage: { _ in })
}
#endif
