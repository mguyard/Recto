import AppIntents
import Contacts
import Foundation
import UniformTypeIdentifiers

// Actions de l'app Raccourcis. Elles ne tournent que quand un raccourci les lance :
// rien n'est surveillé ni gardé en mémoire entre deux exécutions.

// MARK: - Ouvrir une fiche

/// Ouvre une fiche Recto à partir d'un texte, comme une sélection analysée.
struct CreateContactFromTextIntent: AppIntent {
    static let title = LocalizedStringResource("Create Contact from Text")
    static let description = IntentDescription(LocalizedStringResource("Opens a Recto card filled from the text, to review before saving."))

    @Parameter(title: LocalizedStringResource("Text"), inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult {
        AppController.shared.openSession(text: text, origin: .shortcut)
        return .result()
    }
}

/// Ouvre une fiche Recto à partir d'un fichier : image ou PDF (texte et codes QR lus sur
/// le Mac), vCard, ou fichier texte.
struct CreateContactFromFileIntent: AppIntent {
    static let title = LocalizedStringResource("Create Contact from Image or File")
    static let description = IntentDescription(LocalizedStringResource("Reads a business card photo, a screenshot, a PDF or a vCard, then opens a Recto card to review."))

    @Parameter(title: LocalizedStringResource("File"), supportedContentTypes: [.image, .pdf, .vCard, .plainText])
    var file: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult {
        let type = file.type ?? UTType(filenameExtension: (file.filename as NSString).pathExtension.lowercased())
        AppController.shared.open(data: file.data, type: type, origin: .shortcut)
        return .result()
    }
}

// MARK: - Extraire sans créer

/// Analyse un texte et renvoie les coordonnées trouvées, sans rien enregistrer.
struct ExtractContactDetailsIntent: AppIntent {
    static let title = LocalizedStringResource("Extract Contact Details")
    static let description = IntentDescription(LocalizedStringResource("Finds names, job titles, companies, emails, phone numbers and addresses in the text, without saving anything. One result per person."))

    @Parameter(title: LocalizedStringResource("Text"), inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @MainActor
    func perform() async throws -> some ReturnsValue<[ContactDetailsEntity]> {
        let session = await ShortcutAnalysis.analyze(text)
        return .result(value: session.cards.map(ContactDetailsEntity.init))
    }
}

// MARK: - Créer sans fenêtre

/// Analyse un texte et crée directement les contacts, sans fiche à relire.
struct SaveContactsFromTextIntent: AppIntent {
    static let title = LocalizedStringResource("Save Contacts from Text")
    static let description = IntentDescription(LocalizedStringResource("Creates the contacts found in the text in your default account, without opening a card. Can be undone from the Recto menu."))

    @Parameter(title: LocalizedStringResource("Text"), inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @Parameter(title: LocalizedStringResource("Group"), description: LocalizedStringResource("Name of an existing group in the default account. Empty: the default group."))
    var groupName: String?

    @Parameter(title: LocalizedStringResource("Skip people already in Contacts"), default: true)
    var skipExisting: Bool

    @MainActor
    func perform() async throws -> some ReturnsValue<[ContactDetailsEntity]> & ProvidesDialog {
        let contacts = ContactsService.shared
        if !contacts.isAuthorized, !(await contacts.requestAccess()) {
            throw ShortcutError(L10n.t("Recto needs access to your contacts. Allow it in System Settings › Privacy & Security › Contacts."))
        }
        let session = await ShortcutAnalysis.analyze(text)

        var groupID: String?
        let accountID = session.cards.first?.accountID ?? ""
        if let name = groupName?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
            guard let group = contacts.groups(inAccount: accountID).first(where: { TextTools.isSameValue($0.name, name) }) else {
                throw ShortcutError(L10n.f("No group named “%@” in the default account", name))
            }
            groupID = group.id
        }
        var skipped = 0
        for card in session.cards {
            // Jamais de mise à jour sans relecture : une fiche existante est sautée ou dédoublée.
            card.saveMode = .create
            if skipExisting && card.duplicate != nil {
                card.included = false
                skipped += 1
            }
            if let groupID { card.groupID = groupID }
        }
        let toSave = session.includedCards
        guard !toSave.isEmpty else {
            return .result(value: [], dialog: IntentDialog(stringLiteral: L10n.t("Nothing to save: everyone is already in Contacts.")))
        }
        AppController.shared.save(session, openAfter: false)
        if let error = session.errorMessage { throw ShortcutError(error) }

        let saved = toSave.filter { $0.savedIdentifier != nil }
        var summary = saved.count == 1 ? L10n.t("Contact saved") : L10n.f("%lld contacts saved", saved.count)
        if skipped > 0 { summary += " · " + L10n.f("%lld already in Contacts", skipped) }
        return .result(value: saved.map(ContactDetailsEntity.init), dialog: IntentDialog(stringLiteral: summary))
    }
}

// MARK: - Analyse sans fenêtre

@MainActor
enum ShortcutAnalysis {
    /// Moteurs en cours : gardés en vie jusqu'à la fin de l'analyse IA.
    private static var running: [UUID: AnalysisEngine] = [:]

    /// Même analyse qu'une fiche (règles, puis Apple Intelligence), sans fenêtre.
    static func analyze(_ text: String) async -> CaptureSession {
        let session = CaptureSession(sourceText: text, origin: .shortcut)
        let engine = AnalysisEngine(session: session)
        running[session.id] = engine
        defer { running[session.id] = nil }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            engine.start()
            if session.aiState == .running {
                engine.onAIFinished = { continuation.resume() }
            } else {
                continuation.resume()
            }
        }
        engine.onAIFinished = nil
        return session
    }
}

struct ShortcutError: Error, CustomLocalizedStringResourceConvertible {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var localizedStringResource: LocalizedStringResource { LocalizedStringResource(stringLiteral: message) }
}

// MARK: - Coordonnées renvoyées

/// Coordonnées d'une personne, utilisables dans les actions suivantes du raccourci.
struct ContactDetailsEntity: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Contact Details"))

    @Property(title: LocalizedStringResource("Full Name")) var fullName: String
    @Property(title: LocalizedStringResource("First Name")) var givenName: String
    @Property(title: LocalizedStringResource("Last Name")) var familyName: String
    @Property(title: LocalizedStringResource("Job Title")) var jobTitle: String
    @Property(title: LocalizedStringResource("Department")) var department: String
    @Property(title: LocalizedStringResource("Company")) var organization: String
    @Property(title: LocalizedStringResource("Emails")) var emails: [String]
    @Property(title: LocalizedStringResource("Phone Numbers")) var phones: [String]
    @Property(title: LocalizedStringResource("Address")) var address: String
    @Property(title: LocalizedStringResource("Websites")) var websites: [String]
    @Property(title: LocalizedStringResource("Already in Contacts")) var alreadyInContacts: Bool

    init() {
        fullName = ""
        givenName = ""
        familyName = ""
        jobTitle = ""
        department = ""
        organization = ""
        emails = []
        phones = []
        address = ""
        websites = []
        alreadyInContacts = false
    }

    @MainActor
    init(card: CardModel) {
        self.init()
        let draft = card.draft
        fullName = draft.fullName
        givenName = draft.value(.givenName)
        familyName = draft.value(.familyName)
        jobTitle = draft.value(.jobTitle)
        department = draft.value(.departmentName)
        organization = draft.value(.organizationName)
        emails = draft.emails.map(\.value)
        phones = draft.phones.map(\.value)
        address = draft.addresses.first.map { entry in
            [entry.street, [entry.postalCode, entry.city].filter { !$0.isEmpty }.joined(separator: " "), entry.country]
                .filter { !$0.isEmpty }.joined(separator: ", ")
        } ?? ""
        websites = draft.urls.map(\.value)
        alreadyInContacts = card.duplicate != nil
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(fullName.isEmpty ? organization : fullName)", subtitle: "\(organization)")
    }
}
