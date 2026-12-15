import AppKit
import Combine
import Contacts
import Foundation

/// Compte Contacts existant (iCloud, Exchange, Sur mon Mac…).
struct AccountInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let type: CNContainerType

    /// macOS ne permet pas de gérer les groupes des comptes Exchange par programme.
    var supportsGroups: Bool { type != .exchange }

    var symbol: String {
        switch type {
        case .local: return "desktopcomputer"
        case .exchange: return "building.2"
        case .cardDAV: return name.localizedCaseInsensitiveContains("icloud") ? "icloud" : "server.rack"
        default: return "person.crop.rectangle.stack"
        }
    }

    /// Nom du logo embarqué (Packaging/AccountLogos), s'il y en a un pour ce service.
    var logoName: String? {
        switch type {
        case .exchange:
            return "exchange"
        case .cardDAV where name.localizedCaseInsensitiveContains("google") || name.localizedCaseInsensitiveContains("gmail"):
            return "gmail"
        default:
            return nil
        }
    }

    /// Image du compte : logo du service s'il est fourni dans l'app, sinon, pour un compte
    /// CardDAV autre qu'iCloud (Google renommé, Fastmail…), l'initiale de son nom.
    /// `nil` : on garde le symbole système.
    @MainActor
    var logo: NSImage? {
        if let logo = logoName.flatMap(AccountLogos.image(named:)) { return logo }
        // macOS ne dit pas quel service se cache derrière un compte CardDAV : seul le nom est connu.
        guard type == .cardDAV, !name.localizedCaseInsensitiveContains("icloud") else { return nil }
        return AccountLogos.monogram(for: name)
    }
}

/// Logos des comptes, chargés à la première demande puis gardés (quelques Ko).
@MainActor
enum AccountLogos {
    private static var cache: [String: NSImage?] = [:]

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] { return cached }
        // Vectoriel de préférence ; un PNG assez grand (≥ 64 px) est réduit proprement.
        let url = ["pdf", "svg", "png"].lazy
            .compactMap { Bundle.main.url(forResource: name, withExtension: $0) }
            .first
        let image = url.flatMap(NSImage.init(contentsOf:)).map(fitted)
        cache[name] = image
        return image
    }

    /// Icône de menu de 16 pt : le logo y est centré sans être déformé, quelles que soient
    /// ses proportions. Redessiné à chaque affichage, il reste net (vectoriel ou PNG assez grand).
    private static func fitted(_ source: NSImage) -> NSImage {
        let side: CGFloat = 16
        let size = source.size
        guard size.width > 0, size.height > 0 else { return source }
        let scale = min(side / size.width, side / size.height)
        let drawn = NSSize(width: size.width * scale, height: size.height * scale)
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            source.draw(in: NSRect(x: rect.midX - drawn.width / 2, y: rect.midY - drawn.height / 2,
                                   width: drawn.width, height: drawn.height))
            return true
        }
    }

    private static var monograms: [String: NSImage] = [:]

    /// Badge carré arrondi portant l'initiale du compte, la lettre évidée.
    /// Image modèle : macOS la recolore selon le thème et la sélection dans les menus.
    static func monogram(for name: String) -> NSImage? {
        guard let first = name.trimmingCharacters(in: .whitespaces).first else { return nil }
        let letter = String(first).uppercased()
        if let cached = monograms[letter] { return cached }
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 3.5, yRadius: 3.5).fill()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10.5, weight: .bold),
                .foregroundColor: NSColor.black
            ]
            let text = NSAttributedString(string: letter, attributes: attributes)
            let textSize = text.size()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            text.draw(at: NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = name
        monograms[letter] = image
        return image
    }
}

struct GroupInfo: Identifiable, Hashable {
    let id: String
    let name: String
}

/// Contact déjà présent dans Contacts et correspondant à la fiche analysée.
struct DuplicateMatch {
    enum Reason { case email, phone, name }
    /// Contact tel que Contacts le présente : fiches liées réunies.
    let contact: CNContact
    let reason: Reason
    /// Fiches réelles réunies dans `contact` : une seule, sauf si la personne a des fiches
    /// liées dans plusieurs comptes. Vide si elles n'ont pas pu être lues.
    var cards: [LinkedCard] = []
    /// Nettoyage des doublons activé : fiches d'autres contacts, non liés, avec le même e-mail
    /// ou le même numéro. Vide sinon.
    var otherContactCards: [LinkedCard] = []

    /// Toutes les fiches connues de la personne.
    var personCards: [LinkedCard] { cards + otherContactCards }

    var identifier: String { contact.identifier }

    /// La personne a une fiche dans plusieurs comptes.
    var isLinked: Bool { cards.count > 1 }

    /// Fiche liée de ce compte, s'il y en a une.
    func card(inAccount accountID: String?) -> LinkedCard? {
        guard let accountID, !accountID.isEmpty else { return nil }
        return cards.first { $0.accountID == accountID }
    }

    /// Fiche complétée par défaut (voir `LinkedCardPicker`).
    func defaultCard(preferredAccount: String) -> LinkedCard? {
        let candidates = cards.map {
            LinkedCardPicker.Candidate(accountID: $0.accountID, isExchange: $0.isExchange, containsMatch: $0.containsMatch)
        }
        return LinkedCardPicker.pick(candidates, preferredAccount: preferredAccount).map { cards[$0] }
    }

    /// Mettre à jour la fiche existante est-il le bon choix par défaut ? Un numéro commun ne
    /// suffit pas (ligne partagée, collègue) : il faut aussi le même nom. Sinon la fiche
    /// existante est seulement signalée, et l'utilisateur choisit.
    func suggestsUpdate(of draft: ContactDraft) -> Bool {
        reason != .phone || TextTools.isSameName(
            givenName: draft.value(.givenName), familyName: draft.value(.familyName),
            otherGivenName: contact.givenName, otherFamilyName: contact.familyName
        )
    }

    var displayName: String {
        let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
        return name.isEmpty ? contact.organizationName : name
    }

    var detail: String {
        switch reason {
        case .email: return L10n.t("same email address")
        case .phone: return L10n.t("same phone number")
        case .name: return L10n.t("same name")
        }
    }
}

/// Accès à la base Contacts : autorisation, comptes, groupes, doublons, enregistrement.
@MainActor
final class ContactsService: ObservableObject {
    static let shared = ContactsService()

    let store = CNContactStore()
    @Published private(set) var status: CNAuthorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
    @Published private(set) var accounts: [AccountInfo] = []
    /// Compte de chaque fiche liée déjà rencontrée (identifiant de fiche → identifiant de compte).
    private var cardAccounts: [String: String] = [:]

    var isAuthorized: Bool { status == .authorized }

    /// Champs lus sur les fiches existantes (la note est exclue : Apple la réserve
    /// aux apps disposant d'une autorisation spéciale).
    static let keys: [CNKeyDescriptor] = {
        let plain: [String] = [
            CNContactIdentifierKey, CNContactNamePrefixKey, CNContactGivenNameKey, CNContactMiddleNameKey,
            CNContactFamilyNameKey, CNContactPreviousFamilyNameKey, CNContactNameSuffixKey, CNContactNicknameKey,
            CNContactPhoneticGivenNameKey, CNContactPhoneticFamilyNameKey, CNContactPhoneticOrganizationNameKey,
            CNContactOrganizationNameKey, CNContactDepartmentNameKey, CNContactJobTitleKey, CNContactBirthdayKey,
            CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactPostalAddressesKey, CNContactUrlAddressesKey,
            CNContactSocialProfilesKey, CNContactInstantMessageAddressesKey, CNContactDatesKey, CNContactRelationsKey,
            CNContactImageDataKey, CNContactImageDataAvailableKey, CNContactThumbnailImageDataKey
        ]
        return plain.map { $0 as CNKeyDescriptor } + [CNContactFormatter.descriptorForRequiredKeys(for: .fullName)]
    }()

    private init() {
        reloadAccounts()
    }

    // MARK: Autorisation

    // On ne réassigne que ce qui change : chaque affectation d'un @Published notifie
    // les vues, même à valeur égale, et peut tomber pendant une mise à jour SwiftUI.
    func refreshStatus() {
        let current = CNContactStore.authorizationStatus(for: .contacts)
        if status != current { status = current }
        reloadAccounts()
    }

    @discardableResult
    func requestAccess() async -> Bool {
        let granted = (try? await store.requestAccess(for: .contacts)) ?? false
        refreshStatus()
        return granted
    }

    // MARK: Comptes et groupes

    func reloadAccounts() {
        guard isAuthorized, let containers = try? store.containers(matching: nil) else {
            if !accounts.isEmpty { accounts = [] }
            return
        }
        let systemDefault = store.defaultContainerIdentifier()
        // Exchange présente aussi ses dossiers (« Contacts »…) comme des conteneurs, avec un
        // identifiant en « :ABGroup » au lieu de « :ABAccount » : ce n'est pas un compte de plus.
        // On ne garde le dossier que si son compte n'est pas listé (convention observée, non documentée).
        let accountTypes = Set(containers.filter { $0.identifier.hasSuffix(":ABAccount") }.map(\.type))
        let loaded = containers
            .filter { !($0.identifier.hasSuffix(":ABGroup") && accountTypes.contains($0.type)) }
            .map { AccountInfo(id: $0.identifier, name: Self.displayName(of: $0), type: $0.type) }
            .sorted { lhs, rhs in
                if lhs.id == systemDefault { return true }
                if rhs.id == systemDefault { return false }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        if accounts != loaded { accounts = loaded }
    }

    private static func displayName(of container: CNContainer) -> String {
        if !container.name.isEmpty { return container.name }
        switch container.type {
        case .local: return L10n.t("On My Mac")
        case .exchange: return "Exchange"
        case .cardDAV: return "CardDAV"
        default: return L10n.t("Contacts")
        }
    }

    func account(withID id: String) -> AccountInfo? {
        accounts.first { $0.id == id }
    }

    /// Nom affiché d'un compte (« iCloud », « Exchange »).
    func accountName(_ id: String) -> String {
        account(withID: id)?.name ?? L10n.t("Contacts")
    }

    /// Compte à utiliser pour une nouvelle fiche : celui des réglages s'il existe encore.
    func resolvedDefaultAccountID(preferred: String) -> String {
        if !preferred.isEmpty, accounts.contains(where: { $0.id == preferred }) { return preferred }
        return isAuthorized ? store.defaultContainerIdentifier() : ""
    }

    func groups(inAccount accountID: String) -> [GroupInfo] {
        guard isAuthorized, let account = account(withID: accountID), account.supportsGroups else { return [] }
        let predicate = CNGroup.predicateForGroupsInContainer(withIdentifier: accountID)
        let groups = (try? store.groups(matching: predicate)) ?? []
        return groups
            .map { GroupInfo(id: $0.identifier, name: $0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Doublons

    /// Lignes communes à une entreprise, ignorées pour repérer un doublon.
    static let sharedLineLabels: Set<String> = [
        CNLabelPhoneNumberMain, CNLabelPhoneNumberWorkFax, CNLabelPhoneNumberHomeFax,
        CNLabelPhoneNumberOtherFax, CNLabelPhoneNumberPager
    ]

    func findDuplicate(for draft: ContactDraft) -> DuplicateMatch? {
        guard isAuthorized else { return nil }
        for email in draft.emails.map(\.value) where email.contains("@") {
            let address = email.trimmingCharacters(in: .whitespaces)
            let predicate = CNContact.predicateForContacts(matchingEmailAddress: address)
            if let contact = try? store.unifiedContacts(matching: predicate, keysToFetch: Self.keys).first {
                return match(contact, reason: .email, draft: draft) { card in
                    card.emailAddresses.contains { ($0.value as String).trimmingCharacters(in: .whitespaces).lowercased() == address.lowercased() }
                }
            }
        }
        // Standard et fax sont partagés par toute une entreprise : ils ne désignent personne.
        for phone in draft.phones where !Self.sharedLineLabels.contains(phone.label) && TextTools.digits(phone.value).count >= 8 {
            let predicate = CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: phone.value))
            if let contact = try? store.unifiedContacts(matching: predicate, keysToFetch: Self.keys).first {
                let tail = TextTools.digits(phone.value).suffix(8)
                return match(contact, reason: .phone, draft: draft) { card in
                    card.phoneNumbers.contains { TextTools.digits($0.value.stringValue).suffix(8) == tail }
                }
            }
        }
        let given = draft.value(.givenName).trimmingCharacters(in: .whitespaces)
        let family = draft.value(.familyName).trimmingCharacters(in: .whitespaces)
        if !given.isEmpty && !family.isEmpty {
            let predicate = CNContact.predicateForContacts(matchingName: "\(given) \(family)")
            let candidates = (try? store.unifiedContacts(matching: predicate, keysToFetch: Self.keys)) ?? []
            let g = TextTools.normalizeForMatch(given), f = TextTools.normalizeForMatch(family)
            let sameName: (CNContact) -> Bool = {
                TextTools.normalizeForMatch($0.givenName) == g && TextTools.normalizeForMatch($0.familyName) == f
            }
            if let contact = candidates.first(where: sameName) {
                return match(contact, reason: .name, draft: draft, containing: sameName)
            }
        }
        return nil
    }

    /// Doublon trouvé, avec ses fiches réelles. `containing` dit si une fiche contient la
    /// valeur reconnue : c'est elle que Recto complète.
    private func match(_ contact: CNContact, reason: DuplicateMatch.Reason, draft: ContactDraft,
                       containing: (CNContact) -> Bool) -> DuplicateMatch {
        // Nettoyage des doublons : il faut le compte de chaque fiche, et les autres fiches de la
        // personne (jamais d'après le nom seul, un homonyme serait supprimé).
        let cleanup = AppSettings.shared.duplicateCleanup != .keep && reason != .name
        let found = linkedCards(of: contact.identifier)
        let cards = found.map { card in
            // Le compte ne sert qu'à choisir entre fiches liées : inutile (et coûteux) pour une seule.
            let account = found.count > 1 || cleanup ? account(ofCard: card.identifier) : nil
            return LinkedCard(contact: card, accountID: account?.id ?? "",
                              isExchange: account?.type == .exchange, containsMatch: containing(card))
        }
        var match = DuplicateMatch(contact: contact, reason: reason, cards: cards)
        if cleanup { match.otherContactCards = otherContactCards(of: draft, besides: contact.identifier) }
        return match
    }

    /// Fiches d'autres contacts, non liés au doublon, qui ont le même e-mail ou le même numéro
    /// (hors lignes partagées) et le même nom : la même personne, enregistrée à part dans un
    /// autre compte. Le nom est exigé : une adresse ou une ligne partagée (accueil, collègue)
    /// désignerait quelqu'un d'autre, dont la fiche serait supprimée.
    private func otherContactCards(of draft: ContactDraft, besides identifier: String) -> [LinkedCard] {
        let given = draft.value(.givenName), family = draft.value(.familyName)
        guard !given.trimmingCharacters(in: .whitespaces).isEmpty, !family.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        var predicates = draft.emails.map(\.value).filter { $0.contains("@") }
            .map { CNContact.predicateForContacts(matchingEmailAddress: $0.trimmingCharacters(in: .whitespaces)) }
        predicates += draft.phones
            .filter { !Self.sharedLineLabels.contains($0.label) && TextTools.digits($0.value).count >= 8 }
            .map { CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: $0.value)) }
        var seen: Set<String> = [identifier]
        var result: [LinkedCard] = []
        for predicate in predicates {
            let nameKeys = [CNContactIdentifierKey, CNContactGivenNameKey, CNContactFamilyNameKey].map { $0 as CNKeyDescriptor }
            for contact in (try? store.unifiedContacts(matching: predicate, keysToFetch: nameKeys)) ?? []
            where TextTools.isSameName(givenName: given, familyName: family,
                                       otherGivenName: contact.givenName, otherFamilyName: contact.familyName)
                && seen.insert(contact.identifier).inserted {
                for card in linkedCards(of: contact.identifier) {
                    let account = account(ofCard: card.identifier)
                    result.append(LinkedCard(contact: card, accountID: account?.id ?? "",
                                             isExchange: account?.type == .exchange, containsMatch: true))
                }
            }
        }
        return result
    }

    /// Fiches réelles réunies dans un contact (une seule s'il n'est lié à aucune autre).
    private func linkedCards(of identifier: String) -> [CNContact] {
        let request = CNContactFetchRequest(keysToFetch: Self.keys)
        request.unifyResults = false
        request.predicate = CNContact.predicateForContacts(withIdentifiers: [identifier])
        var cards: [CNContact] = []
        try? store.enumerateContacts(with: request) { card, _ in cards.append(card) }
        return cards
    }

    /// Compte d'une fiche. Une fiche Exchange appartient aussi à un dossier (« :ABGroup ») :
    /// seul le conteneur listé dans les comptes compte.
    /// Mémorisé : la recherche prend ~75 ms par fiche et se répète à chaque étape de l'analyse,
    /// alors qu'une fiche ne change jamais de compte.
    private func account(ofCard identifier: String) -> AccountInfo? {
        if let id = cardAccounts[identifier] { return account(withID: id) }
        let predicate = CNContainer.predicateForContainerOfContact(withIdentifier: identifier)
        let containers = (try? store.containers(matching: predicate)) ?? []
        let account = containers.lazy.compactMap { self.account(withID: $0.identifier) }.first
        if let account { cardAccounts[identifier] = account.id }
        return account
    }

    /// Fiche réelle portant cet identifiant, sans ses fiches liées (`unifiedContact` les
    /// réunirait). Un identifiant de contact réuni donne le contact réuni.
    private func card(withIdentifier identifier: String) throws -> CNContact {
        let request = CNContactFetchRequest(keysToFetch: Self.keys)
        request.unifyResults = false
        request.predicate = CNContact.predicateForContacts(withIdentifiers: [identifier])
        var found: CNContact?
        try store.enumerateContacts(with: request) { contact, stop in
            if contact.identifier == identifier {
                found = contact
                stop.pointee = true
            }
        }
        return try found ?? store.unifiedContact(withIdentifier: identifier, keysToFetch: Self.keys)
    }

    // MARK: Enregistrement

    enum Target {
        case create(accountID: String, groupID: String?)
        case update(identifier: String)
    }

    struct SaveOptions {
        var excludedFields: Set<FieldKind> = []
        var excludedEntries: Set<UUID> = []
        /// Valeurs existantes à remplacer : [entrée du brouillon : identifiant Contacts].
        var replacements: [UUID: String] = [:]
        var originLabel: String? = nil
        var imageData: Data? = nil
        /// Mise à jour : `imageData` remplace la photo existante (sinon, elle ne remplit qu'une fiche sans photo).
        var replacesImage = false
        /// Vue réunie (nettoyage des doublons) : les valeurs exactes de la fiche, à la place du
        /// brouillon et de la fusion.
        var unified: CNContact? = nil
    }

    struct SaveResult {
        let identifier: String
        /// Valeurs que l'app Contacts n'a pas pu écrire (mise à jour d'une fiche avec note).
        var skipped: [String] = []
    }

    /// Enregistre la fiche et renvoie l'identifiant du contact.
    func save(_ draft: ContactDraft, to target: Target, options: SaveOptions) throws -> SaveResult {
        let request = CNSaveRequest()
        let contact: CNMutableContact
        var existingContact: CNContact?
        switch target {
        case .create(let accountID, let groupID):
            contact = (options.unified?.mutableCopy() as? CNMutableContact) ?? CNMutableContact()
            if options.unified == nil { draft.write(to: contact, merge: false) }
            if let imageData = options.imageData { contact.imageData = imageData }
            addOrigin(options.originLabel, to: contact)
            let group = groupID.flatMap { try? store.groups(matching: CNGroup.predicateForGroups(withIdentifiers: [$0])).first }
            return SaveResult(identifier: try add(contact, to: accountID, group: group))
        case .update(let identifier):
            // La fiche réelle : avec le contact réuni, l'app Contacts ne trouverait aucune fiche.
            let existing = try card(withIdentifier: identifier)
            existingContact = existing
            guard let mutable = existing.mutableCopy() as? CNMutableContact else { throw CocoaError(.featureUnsupported) }
            contact = mutable
            if let unified = options.unified {
                Self.restore(contact, from: unified)
            } else {
                draft.filtered(excludingFields: options.excludedFields, entries: options.excludedEntries)
                    .write(to: contact, merge: true, replacing: options.replacements)
            }
            if let imageData = options.imageData, options.replacesImage || Self.photoData(of: existing) == nil {
                contact.imageData = imageData
            }
            request.update(contact)
        }
        do {
            try store.execute(request)
        } catch let error where existingContact != nil && ContactsAppBridge.isNoteRefusal(error) {
            // Fiche avec une note (toutes les fiches Exchange) : macOS refuse, l'app Contacts accepte.
            let skipped = try ContactsAppBridge.update(identifier: contact.identifier, from: existingContact!, to: contact)
            return SaveResult(identifier: contact.identifier, skipped: skipped)
        }
        return SaveResult(identifier: contact.identifier)
    }

    // MARK: Annulation

    /// Fiche telle qu'elle est dans Contacts (champs lus par Recto), pour revenir en arrière.
    func snapshot(_ identifier: String) -> CNContact? {
        try? card(withIdentifier: identifier)
    }

    enum UndoOutcome {
        case undone
        /// La fiche a changé dans Contacts depuis l'enregistrement : laissée telle quelle.
        case modifiedSince
        case failed
    }

    /// Annule l'enregistrement d'une fiche : supprime le contact créé, ou rend à la fiche
    /// mise à jour ses valeurs d'avant. Seuls les champs lus par Recto sont restaurés.
    func undo(_ entry: SaveRecord.Entry) -> UndoOutcome {
        if let accountID = entry.deletedFromAccount { return recreate(entry, in: accountID) }
        guard let current = snapshot(entry.identifier) else {
            // Contact créé puis déjà supprimé : rien à faire. Fiche mise à jour introuvable : on n'invente rien.
            return entry.before == nil ? .undone : .modifiedSince
        }
        guard Self.fingerprint(current) == Self.fingerprint(entry.after) else { return .modifiedSince }
        guard let contact = current.mutableCopy() as? CNMutableContact else { return .failed }
        let request = CNSaveRequest()
        if let before = entry.before {
            Self.restore(contact, from: before)
            request.update(contact)
        } else {
            request.delete(contact)
        }
        do {
            try store.execute(request)
            return .undone
        } catch where entry.before != nil && ContactsAppBridge.isNoteRefusal(error) {
            // Même détour que pour la mise à jour : fiche avec une note.
            let undone = try? ContactsAppBridge.update(identifier: current.identifier, from: current, to: contact)
            return undone == nil ? .failed : .undone
        } catch {
            return .failed
        }
    }

    // MARK: Nettoyage des doublons

    /// Supprime une autre fiche de la personne, une fois la sienne enregistrée. Renvoie de quoi
    /// la recréer (annulation). Fiche avec une note (Exchange) : par l'app Contacts.
    func delete(_ linked: LinkedCard, name: String) throws -> SaveRecord.Entry {
        let current = try card(withIdentifier: linked.identifier)
        guard let mutable = current.mutableCopy() as? CNMutableContact else { throw CocoaError(.featureUnsupported) }
        let request = CNSaveRequest()
        request.delete(mutable)
        do {
            try store.execute(request)
        } catch where ContactsAppBridge.isNoteRefusal(error) {
            try ContactsAppBridge.delete(identifier: current.identifier)
        }
        cardAccounts[current.identifier] = nil
        return SaveRecord.Entry(identifier: current.identifier, name: name, before: current, after: current,
                                deletedFromAccount: linked.accountID)
    }

    /// Annulation d'une suppression : la fiche est recréée dans son compte avec les champs lus
    /// par Recto, sans sa note (illisible). Elle a un nouvel identifiant et n'est plus liée.
    private func recreate(_ entry: SaveRecord.Entry, in accountID: String) -> UndoOutcome {
        guard let before = entry.before else { return .failed }
        let contact = CNMutableContact()
        Self.restore(contact, from: before)
        do {
            _ = try add(contact, to: accountID, group: nil)
            return .undone
        } catch {
            return .failed
        }
    }

    /// Ajoute une fiche et renvoie son identifiant. macOS refuse (erreur 134092) une fiche qu'il
    /// lierait aussitôt à une fiche Exchange qui a une note (même personne dans un autre compte) :
    /// la fiche est alors créée sous un nom provisoire, sans coordonnées, puis complétée. Elle
    /// reste séparée de l'autre fiche.
    private func add(_ contact: CNMutableContact, to accountID: String, group: CNGroup?) throws -> String {
        let container = accountID.isEmpty ? nil : accountID
        let request = CNSaveRequest()
        request.add(contact, toContainerWithIdentifier: container)
        if let group { request.addMember(contact, to: group) }
        do {
            try store.execute(request)
            return contact.identifier
        } catch where ContactsAppBridge.isNoteRefusal(error) {}

        let placeholder = CNMutableContact()
        placeholder.givenName = "Recto"
        let first = CNSaveRequest()
        first.add(placeholder, toContainerWithIdentifier: container)
        if let group { first.addMember(placeholder, to: group) }
        try store.execute(first)
        do {
            let saved = try card(withIdentifier: placeholder.identifier)
            guard let complete = saved.mutableCopy() as? CNMutableContact else { throw CocoaError(.featureUnsupported) }
            Self.restore(complete, from: contact)
            let second = CNSaveRequest()
            second.update(complete)
            try store.execute(second)
            return saved.identifier
        } catch {
            // Rien de provisoire ne reste dans Contacts (par l'app Contacts si macOS refuse).
            let cleanup = CNSaveRequest()
            cleanup.delete(placeholder)
            do {
                try store.execute(cleanup)
            } catch where ContactsAppBridge.isNoteRefusal(error) {
                try? ContactsAppBridge.delete(identifier: placeholder.identifier)
            } catch {}
            throw error
        }
    }

    static func restore(_ contact: CNMutableContact, from before: CNContact) {
        contact.namePrefix = before.namePrefix
        contact.givenName = before.givenName
        contact.middleName = before.middleName
        contact.familyName = before.familyName
        contact.previousFamilyName = before.previousFamilyName
        contact.nameSuffix = before.nameSuffix
        contact.nickname = before.nickname
        contact.phoneticGivenName = before.phoneticGivenName
        contact.phoneticFamilyName = before.phoneticFamilyName
        contact.phoneticOrganizationName = before.phoneticOrganizationName
        contact.organizationName = before.organizationName
        contact.departmentName = before.departmentName
        contact.jobTitle = before.jobTitle
        contact.birthday = before.birthday
        contact.phoneNumbers = before.phoneNumbers
        contact.emailAddresses = before.emailAddresses
        contact.postalAddresses = before.postalAddresses
        contact.urlAddresses = before.urlAddresses
        contact.socialProfiles = before.socialProfiles
        contact.instantMessageAddresses = before.instantMessageAddresses
        contact.dates = before.dates
        contact.contactRelations = before.contactRelations
        // Photo : seulement si l'enregistrement l'a changée. Une fiche qui n'exposait que sa
        // vignette la retrouve en vignette, faute de mieux.
        let photo = photoData(of: before)
        if photoData(of: contact) != photo { contact.imageData = photo }
    }

    /// Photo d'une fiche. Certaines fiches n'exposent que la vignette : `imageDataAvailable`
    /// est alors faux et `imageData` vide, alors que la fiche a bien une photo.
    nonisolated static func photoData(of contact: CNContact) -> Data? {
        (contact.imageDataAvailable ? contact.imageData : nil) ?? contact.thumbnailImageData
    }

    /// Empreinte des champs lus par Recto : montre si la fiche a changé depuis. Seules les
    /// valeurs comptent, sans étiquette ni ordre, et sans les dates : à la synchronisation,
    /// un compte Exchange retire les étiquettes des e-mails et les dates personnalisées
    /// (« Ajouté depuis… »), sans que personne n'ait touché à la fiche.
    static func fingerprint(_ c: CNContact) -> [String] {
        func values<T>(_ list: [CNLabeledValue<T>], _ text: (T) -> String) -> String {
            list.map { text($0.value) }.sorted().joined(separator: "|")
        }
        let birthday = c.birthday.map { "\($0.year ?? 0)-\($0.month ?? 0)-\($0.day ?? 0)" } ?? ""
        return [
            c.namePrefix, c.givenName, c.middleName, c.familyName, c.previousFamilyName, c.nameSuffix, c.nickname,
            c.phoneticGivenName, c.phoneticFamilyName, c.phoneticOrganizationName,
            c.organizationName, c.departmentName, c.jobTitle, birthday,
            values(c.phoneNumbers) { TextTools.digits($0.stringValue) },
            values(c.emailAddresses) { ($0 as String).lowercased() },
            values(c.postalAddresses) { CNPostalAddressFormatter.string(from: $0, style: .mailingAddress) },
            values(c.urlAddresses) { $0 as String },
            values(c.socialProfiles) { "\($0.service)/\($0.username)/\($0.urlString)" },
            values(c.instantMessageAddresses) { "\($0.service)/\($0.username)" },
            values(c.contactRelations) { $0.name },
            c.imageDataAvailable ? String(c.imageData?.hashValue ?? 0) : ""
        ]
    }

    /// Date « Ajouté depuis Outlook » : garde la trace de l'origine de la fiche.
    private func addOrigin(_ label: String?, to contact: CNMutableContact) {
        guard let label else { return }
        let comps = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        contact.dates.append(CNLabeledValue(label: label, value: comps as NSDateComponents))
    }

    // MARK: Partage

    /// Dossier temporaire des fiches partagées, vidé à chaque partage et à la fermeture de Recto.
    private static var shareFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Recto-Share", isDirectory: true)
    }

    /// Fiche au format vCard, prête à partager (AirDrop, Messages…). La conversion d'Apple
    /// exige le champ Note, inaccessible : on recopie d'abord dans une fiche neuve les seuls
    /// champs lus par Recto. Elle laisse aussi de côté la photo, ajoutée ensuite.
    func vCardFile(for identifier: String) throws -> URL {
        let contact = try store.unifiedContact(withIdentifier: identifier, keysToFetch: Self.keys)
        let copy = CNMutableContact()
        copy.namePrefix = contact.namePrefix
        copy.givenName = contact.givenName
        copy.middleName = contact.middleName
        copy.familyName = contact.familyName
        copy.previousFamilyName = contact.previousFamilyName
        copy.nameSuffix = contact.nameSuffix
        copy.nickname = contact.nickname
        copy.phoneticGivenName = contact.phoneticGivenName
        copy.phoneticFamilyName = contact.phoneticFamilyName
        copy.phoneticOrganizationName = contact.phoneticOrganizationName
        copy.organizationName = contact.organizationName
        copy.departmentName = contact.departmentName
        copy.jobTitle = contact.jobTitle
        copy.birthday = contact.birthday
        copy.phoneNumbers = contact.phoneNumbers
        copy.emailAddresses = contact.emailAddresses
        copy.postalAddresses = contact.postalAddresses
        copy.urlAddresses = contact.urlAddresses
        copy.socialProfiles = contact.socialProfiles
        copy.instantMessageAddresses = contact.instantMessageAddresses
        copy.dates = contact.dates
        copy.contactRelations = contact.contactRelations

        var card = String(decoding: try CNContactVCardSerialization.data(with: [copy]), as: UTF8.self)
        if let photo = contact.thumbnailImageData ?? contact.imageData {
            card = Self.addingPhoto(photo, to: card)
        }

        let folder = Self.shareFolder
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = (CNContactFormatter.string(from: contact, style: .fullName) ?? contact.organizationName)
            .components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        let url = folder.appendingPathComponent((name.isEmpty ? "Contact" : name) + ".vcf")
        try Data(card.utf8).write(to: url)
        return url
    }

    func removeSharedFiles() {
        try? FileManager.default.removeItem(at: Self.shareFolder)
    }

    /// Photo en base64 (vCard 3.0), en lignes de 75 caractères au plus.
    private static func addingPhoto(_ data: Data, to card: String) -> String {
        let type = data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? "PNG" : "JPEG"
        var line = "PHOTO;ENCODING=b;TYPE=\(type):" + data.base64EncodedString()
        var folded: [String] = []
        while line.count > 75 {
            folded.append(String(line.prefix(75)))
            line = " " + line.dropFirst(75)
        }
        folded.append(line)
        let photo = folded.joined(separator: "\r\n") + "\r\n"
        guard let end = card.range(of: "END:VCARD") else { return card }
        return card.replacingCharacters(in: end.lowerBound..<end.lowerBound, with: photo)
    }

    // MARK: Ouverture dans Contacts

    func openInContacts(_ identifier: String) {
        let candidates = [
            "addressbook://\(identifier)",
            "addressbook://\(identifier.replacingOccurrences(of: ":", with: "%3A"))"
        ]
        for string in candidates {
            if let url = URL(string: string) {
                NSWorkspace.shared.open(url)
                return
            }
        }
    }
}

