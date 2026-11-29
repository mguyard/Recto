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
    let contact: CNContact
    let reason: Reason

    var identifier: String { contact.identifier }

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

    func findDuplicate(for draft: ContactDraft) -> DuplicateMatch? {
        guard isAuthorized else { return nil }
        for email in draft.emails.map(\.value) where email.contains("@") {
            let predicate = CNContact.predicateForContacts(matchingEmailAddress: email.trimmingCharacters(in: .whitespaces))
            if let contact = try? store.unifiedContacts(matching: predicate, keysToFetch: Self.keys).first {
                return DuplicateMatch(contact: contact, reason: .email)
            }
        }
        for phone in draft.phones.map(\.value) where TextTools.digits(phone).count >= 8 {
            let predicate = CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: phone))
            if let contact = try? store.unifiedContacts(matching: predicate, keysToFetch: Self.keys).first {
                return DuplicateMatch(contact: contact, reason: .phone)
            }
        }
        let given = draft.value(.givenName).trimmingCharacters(in: .whitespaces)
        let family = draft.value(.familyName).trimmingCharacters(in: .whitespaces)
        if !given.isEmpty && !family.isEmpty {
            let predicate = CNContact.predicateForContacts(matchingName: "\(given) \(family)")
            let candidates = (try? store.unifiedContacts(matching: predicate, keysToFetch: Self.keys)) ?? []
            let g = TextTools.normalizeForMatch(given), f = TextTools.normalizeForMatch(family)
            if let contact = candidates.first(where: {
                TextTools.normalizeForMatch($0.givenName) == g && TextTools.normalizeForMatch($0.familyName) == f
            }) {
                return DuplicateMatch(contact: contact, reason: .name)
            }
        }
        return nil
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
    }

    /// Enregistre la fiche et renvoie l'identifiant du contact.
    func save(_ draft: ContactDraft, to target: Target, options: SaveOptions) throws -> String {
        let request = CNSaveRequest()
        let contact: CNMutableContact
        switch target {
        case .create(let accountID, let groupID):
            contact = CNMutableContact()
            draft.write(to: contact, merge: false)
            if let imageData = options.imageData { contact.imageData = imageData }
            addOrigin(options.originLabel, to: contact)
            request.add(contact, toContainerWithIdentifier: accountID.isEmpty ? nil : accountID)
            if let groupID, let group = try? store.groups(matching: CNGroup.predicateForGroups(withIdentifiers: [groupID])).first {
                request.addMember(contact, to: group)
            }
        case .update(let identifier):
            let existing = try store.unifiedContact(withIdentifier: identifier, keysToFetch: Self.keys)
            guard let mutable = existing.mutableCopy() as? CNMutableContact else { throw CocoaError(.featureUnsupported) }
            contact = mutable
            draft.filtered(excludingFields: options.excludedFields, entries: options.excludedEntries)
                .write(to: contact, merge: true, replacing: options.replacements)
            if let imageData = options.imageData, !existing.imageDataAvailable { contact.imageData = imageData }
            request.update(contact)
        }
        try store.execute(request)
        return contact.identifier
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
