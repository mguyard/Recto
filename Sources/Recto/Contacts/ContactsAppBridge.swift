import AppKit
import Contacts

/// Mise à jour d'une fiche par l'app Contacts, quand macOS refuse celle de Recto.
///
/// Depuis macOS 26, la modification d'une fiche qui a une note échoue (erreur Core Data
/// 134092, « permission refusée ») pour toute app sans l'autorisation des notes, qu'Apple
/// réserve sur dossier. Exchange ajoute une note à chaque fiche qu'il synchronise : sans ce
/// détour, aucune fiche Exchange ne peut être complétée. L'app Contacts a cette autorisation :
/// Recto lui décrit les changements en AppleScript (autorisation « Automatisation › Contacts »).
/// La note n'est ni lue ni modifiée.
@MainActor
enum ContactsAppBridge {
    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    private static let contactsBundleID = "com.apple.AddressBook"
    /// Erreur Apple Events : l'utilisateur n'a pas autorisé Recto à piloter Contacts.
    private static let notAuthorized = -1743

    static func isNoteRefusal(_ error: Error) -> Bool {
        let e = error as NSError
        return e.domain == NSCocoaErrorDomain && e.code == 134092
    }

    /// Applique à la fiche les différences entre `existing` et `desired`. Renvoie les valeurs
    /// que l'app Contacts ne sait pas écrire (messageries hors de sa liste…).
    static func update(identifier: String, from existing: CNContact, to desired: CNContact) throws -> [String] {
        var imageFile: URL?
        defer { if let imageFile { try? FileManager.default.removeItem(at: imageFile) } }
        if desired.imageData != existing.imageData, let data = desired.imageData {
            imageFile = try tiffFile(from: data)
        }
        let script = ContactsAppScript(identifier: identifier, existing: existing, desired: desired, imagePath: imageFile?.path)
        guard script.hasChanges else { return script.skipped }

        // Contacts s'ouvre pour l'occasion : on le referme s'il n'était pas déjà ouvert.
        let wasRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: contactsBundleID).isEmpty
        var errorInfo: NSDictionary?
        let result = NSAppleScript(source: script.source(quitAfter: !wasRunning))?.executeAndReturnError(&errorInfo)
        if result == nil {
            let number = errorInfo?[NSAppleScript.errorNumber] as? Int ?? 0
            if number == notAuthorized {
                throw Failure(errorDescription: L10n.t("Recto isn't allowed to control Contacts. Allow it in System Settings › Privacy & Security › Automation."))
            }
            let message = errorInfo?[NSAppleScript.errorMessage] as? String ?? String(number)
            throw Failure(errorDescription: L10n.f("Contacts couldn't update the card: %@", message))
        }
        return script.skipped
    }

    /// Supprime une fiche que macOS refuse de supprimer (fiche avec une note).
    static func delete(identifier: String) throws {
        let wasRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: contactsBundleID).isEmpty
        var lines = ["tell application \"Contacts\"",
                     "\tdelete person id \(ContactsAppScript.quoted(identifier))",
                     "\tsave"]
        if !wasRunning { lines.append("\tquit") }
        lines.append("end tell")
        var errorInfo: NSDictionary?
        if NSAppleScript(source: lines.joined(separator: "\n"))?.executeAndReturnError(&errorInfo) == nil {
            let number = errorInfo?[NSAppleScript.errorNumber] as? Int ?? 0
            if number == notAuthorized {
                throw Failure(errorDescription: L10n.t("Recto isn't allowed to control Contacts. Allow it in System Settings › Privacy & Security › Automation."))
            }
            let message = errorInfo?[NSAppleScript.errorMessage] as? String ?? String(number)
            throw Failure(errorDescription: L10n.f("Contacts couldn't delete the card: %@", message))
        }
    }

    /// L'app Contacts lit l'image depuis un fichier : copie TIFF temporaire.
    private static func tiffFile(from data: Data) throws -> URL {
        guard let tiff = NSImage(data: data)?.tiffRepresentation else {
            throw Failure(errorDescription: L10n.t("The contact photo could not be read."))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Recto-\(UUID().uuidString).tiff")
        try tiff.write(to: url)
        return url
    }
}

/// Script AppleScript qui fait passer une fiche de `existing` à `desired` dans l'app Contacts.
/// Logique pure, testée : ne touche ni à Contacts ni au disque.
///
/// Les listes (téléphones, e-mails…) se comparent rang par rang : la fusion de Recto garde
/// les valeurs existantes à leur place, en remplace certaines et ajoute les nouvelles à la fin.
struct ContactsAppScript {
    private(set) var lines: [String] = []
    /// Valeurs que l'app Contacts ne sait pas écrire, laissées de côté.
    private(set) var skipped: [String] = []
    let identifier: String

    var hasChanges: Bool { !lines.isEmpty }

    /// Propriété AppleScript et valeur déjà écrite en AppleScript (texte entre guillemets, date…).
    typealias Item = [(property: String, literal: String)]

    /// Services de messagerie que l'app Contacts accepte (énumération « service type »).
    static let messagingServices: [String: String] = [
        CNInstantMessageServiceAIM: "AIM", CNInstantMessageServiceFacebook: "Facebook",
        CNInstantMessageServiceGaduGadu: "Gadu Gadu", CNInstantMessageServiceGoogleTalk: "Google Talk",
        CNInstantMessageServiceICQ: "ICQ", CNInstantMessageServiceJabber: "Jabber", CNInstantMessageServiceMSN: "MSN",
        CNInstantMessageServiceQQ: "QQ", CNInstantMessageServiceSkype: "Skype", CNInstantMessageServiceYahoo: "Yahoo"
    ]

    init(identifier: String, existing: CNContact, desired: CNContact, imagePath: String? = nil) {
        self.identifier = identifier
        let texts: [(String, KeyPath<CNContact, String>)] = [
            ("title", \.namePrefix), ("first name", \.givenName), ("middle name", \.middleName),
            ("last name", \.familyName), ("suffix", \.nameSuffix), ("nickname", \.nickname),
            ("maiden name", \.previousFamilyName), ("phonetic first name", \.phoneticGivenName),
            ("phonetic last name", \.phoneticFamilyName), ("organization", \.organizationName),
            ("department", \.departmentName), ("job title", \.jobTitle)
        ]
        for (property, key) in texts where existing[keyPath: key] != desired[keyPath: key] {
            lines.append("set \(property) of p to \(Self.quoted(desired[keyPath: key]))")
        }
        // Pas d'équivalent AppleScript pour la prononciation de la société.
        if existing.phoneticOrganizationName != desired.phoneticOrganizationName {
            skipped.append(desired.phoneticOrganizationName)
        }
        setBirthday(from: existing.birthday, to: desired.birthday)

        func labeled<T>(_ list: [CNLabeledValue<T>], _ value: (T) -> String) -> [Item] {
            list.map { [("label", Self.quoted($0.label ?? "")), ("value", value($0.value))] }
        }
        list("phone", "phones", labeled(existing.phoneNumbers) { Self.quoted($0.stringValue) },
             labeled(desired.phoneNumbers) { Self.quoted($0.stringValue) })
        list("email", "emails", labeled(existing.emailAddresses) { Self.quoted($0 as String) },
             labeled(desired.emailAddresses) { Self.quoted($0 as String) })
        list("url", "urls", labeled(existing.urlAddresses) { Self.quoted($0 as String) },
             labeled(desired.urlAddresses) { Self.quoted($0 as String) })
        list("related name", "related names", labeled(existing.contactRelations) { Self.quoted($0.name) },
             labeled(desired.contactRelations) { Self.quoted($0.name) })
        list("custom date", "custom dates", labeled(existing.dates) { Self.date($0 as DateComponents) },
             labeled(desired.dates) { Self.date($0 as DateComponents) })
        list("address", "addresses", existing.postalAddresses.map(Self.address), desired.postalAddresses.map(Self.address))
        list("social profile", "social profiles", existing.socialProfiles.map(Self.social), desired.socialProfiles.map(Self.social))
        setMessaging(from: existing.instantMessageAddresses, to: desired.instantMessageAddresses)

        if existing.imageData != desired.imageData {
            if let imagePath {
                lines.append("set image of p to (read (POSIX file \(Self.quoted(imagePath))) as TIFF picture)")
            } else if desired.imageData == nil {
                lines.append("set image of p to missing value")
            }
        }
    }

    /// Script complet. `quitAfter` referme l'app Contacts une fois la fiche enregistrée.
    func source(quitAfter: Bool) -> String {
        var body = [
            "on makeDate(y, m, d)",
            "\tset t to current date",
            // Jour 1 d'abord : passer au 31 depuis un mois de 30 jours décalerait la date.
            "\tset day of t to 1",
            "\tset year of t to y",
            "\tset month of t to m",
            "\tset day of t to d",
            "\tset time of t to 43200",
            "\treturn t",
            "end makeDate",
            "tell application \"Contacts\"",
            "\tset p to person id \(Self.quoted(identifier))"
        ]
        body += lines.map { "\t" + $0 }
        body.append("\tsave")
        if quitAfter { body.append("\tquit") }
        body.append("end tell")
        return body.joined(separator: "\n")
    }

    // MARK: Listes

    private mutating func list(_ element: String, _ plural: String, _ existing: [Item], _ desired: [Item]) {
        for index in desired.indices {
            let item = desired[index]
            guard index < existing.count else {
                let properties = item.map { "\($0.property):\($0.literal)" }.joined(separator: ", ")
                lines.append("make new \(element) at end of \(plural) of p with properties {\(properties)}")
                continue
            }
            let old = existing[index]
            for field in item where !old.contains(where: { $0.property == field.property && $0.literal == field.literal }) {
                lines.append("set \(field.property) of \(element) \(index + 1) of p to \(field.literal)")
            }
        }
        // Du dernier au premier : supprimer un élément décale les suivants.
        if existing.count > desired.count {
            for index in (desired.count..<existing.count).reversed() {
                lines.append("delete \(element) \(index + 1) of p")
            }
        }
    }

    private mutating func setMessaging(from existing: [CNLabeledValue<CNInstantMessageAddress>],
                                       to desired: [CNLabeledValue<CNInstantMessageAddress>]) {
        func same(_ a: CNLabeledValue<CNInstantMessageAddress>, _ b: CNLabeledValue<CNInstantMessageAddress>) -> Bool {
            a.label == b.label && a.value.service == b.value.service && a.value.username == b.value.username
        }
        for index in desired.indices {
            let entry = desired[index]
            if index < existing.count, same(existing[index], entry) { continue }
            guard let service = Self.messagingService(for: entry.value.service) else {
                skipped.append("\(entry.value.service) : \(entry.value.username)")
                continue
            }
            let item: Item = [("service type", service), ("user name", Self.quoted(entry.value.username)),
                              ("label", Self.quoted(entry.label ?? ""))]
            if index < existing.count {
                for field in item { lines.append("set \(field.property) of instant message \(index + 1) of p to \(field.literal)") }
            } else {
                let properties = item.map { "\($0.property):\($0.literal)" }.joined(separator: ", ")
                lines.append("make new instant message at end of instant messages of p with properties {\(properties)}")
            }
        }
        if existing.count > desired.count {
            for index in (desired.count..<existing.count).reversed() {
                lines.append("delete instant message \(index + 1) of p")
            }
        }
    }

    static func messagingService(for service: String) -> String? {
        messagingServices.first { $0.key.caseInsensitiveCompare(service) == .orderedSame }?.value
    }

    private mutating func setBirthday(from existing: DateComponents?, to desired: DateComponents?) {
        func day(_ c: DateComponents?) -> [Int?] { [c?.year, c?.month, c?.day] }
        guard day(existing) != day(desired) else { return }
        guard let desired else {
            lines.append("set birth date of p to missing value")
            return
        }
        if desired.year != nil {
            lines.append("set birth date of p to \(Self.date(desired))")
        } else {
            // Anniversaire sans année : l'app Contacts n'en accepte pas par AppleScript.
            skipped.append("\(desired.day ?? 0)/\(desired.month ?? 0)")
        }
    }

    // MARK: Valeurs

    /// Texte AppleScript entre guillemets.
    static func quoted(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }

    /// Date construite à midi, à l'abri des décalages horaires. Sans année : 1604,
    /// l'année que Contacts utilise pour « année inconnue ».
    static func date(_ c: DateComponents) -> String {
        "my makeDate(\(c.year ?? 1604), \(c.month ?? 1), \(c.day ?? 1))"
    }

    private static func address(_ value: CNLabeledValue<CNPostalAddress>) -> Item {
        let a = value.value
        return [("label", quoted(value.label ?? "")), ("street", quoted(a.street)), ("city", quoted(a.city)),
                ("state", quoted(a.state)), ("zip", quoted(a.postalCode)), ("country", quoted(a.country)),
                ("country code", quoted(a.isoCountryCode))]
    }

    private static func social(_ value: CNLabeledValue<CNSocialProfile>) -> Item {
        let s = value.value
        return [("service name", quoted(s.service)), ("user name", quoted(s.username)), ("url", quoted(s.urlString))]
    }
}
