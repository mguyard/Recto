import Contacts
import Foundation
import Observation

// MARK: - Valeurs multiples

/// Valeur étiquetée simple : téléphone, e-mail, site web, proche.
struct LabeledEntry: Identifiable, Equatable {
    var id = UUID()
    var label: String
    var value: String
    /// Téléphone tel que capturé, avant mise au format international.
    /// `nil` dès que l'utilisateur modifie le numéro à la main.
    var original: String? = nil
    /// Pays détecté pour un téléphone (code ISO, ex. « FR »).
    var region: String? = nil
    /// Étiquette choisie par défaut faute d'indice dans le texte :
    /// elle sera remplacée par mobile/travail selon le type de ligne détecté.
    var labelIsGuess: Bool = false
}

struct PostalEntry: Identifiable, Equatable {
    var id = UUID()
    var label: String = CNLabelWork
    var street: String = ""
    var postalCode: String = ""
    var city: String = ""
    var state: String = ""
    var country: String = ""
    /// Code ISO du pays (ex. « FR »), déduit du nom du pays.
    var isoCountryCode: String = ""

    var isEmpty: Bool {
        [street, postalCode, city, state, country].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

struct SocialEntry: Identifiable, Equatable {
    var id = UUID()
    var service: String
    var username: String = ""
    var url: String = ""

    /// Valeur affichée et modifiable : l'URL du profil si on l'a, sinon l'identifiant.
    var displayValue: String {
        get { url.isEmpty ? username : url }
        set {
            if newValue.contains("/") {
                url = newValue
                username = ""
            } else {
                username = newValue
                url = ""
            }
        }
    }
}

struct MessagingEntry: Identifiable, Equatable {
    var id = UUID()
    var service: String
    var username: String = ""
}

struct DateEntry: Identifiable, Equatable {
    var id = UUID()
    var label: String = CNLabelDateAnniversary
    var date: Date = Date()
}

// MARK: - Brouillon de fiche

/// La fiche en cours d'édition, avant enregistrement dans Contacts.
@Observable
final class ContactDraft {
    var text: [FieldKind: String] = [:]
    var birthday: Date? = nil
    var phones: [LabeledEntry] = []
    var emails: [LabeledEntry] = []
    var urls: [LabeledEntry] = []
    var addresses: [PostalEntry] = []
    var socialProfiles: [SocialEntry] = []
    var instantMessages: [MessagingEntry] = []
    var dates: [DateEntry] = []
    var relations: [LabeledEntry] = []

    /// Champs ajoutés à la main via « Ajouter un champ ».
    var addedFields: Set<FieldKind> = []

    func value(_ kind: FieldKind) -> String {
        text[kind] ?? ""
    }

    /// Le champ contient-il quelque chose ?
    func hasValue(_ kind: FieldKind) -> Bool {
        switch kind {
        case .phones: return !phones.isEmpty
        case .emails: return !emails.isEmpty
        case .urls: return !urls.isEmpty
        case .addresses: return !addresses.isEmpty
        case .socialProfiles: return !socialProfiles.isEmpty
        case .instantMessages: return !instantMessages.isEmpty
        case .dates: return !dates.isEmpty
        case .relations: return !relations.isEmpty
        case .birthday: return birthday != nil
        default: return !value(kind).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var fullName: String {
        [value(.namePrefix), value(.givenName), value(.middleName), value(.familyName), value(.nameSuffix)]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    var initials: String {
        let given = value(.givenName).trimmingCharacters(in: .whitespaces)
        let family = value(.familyName).trimmingCharacters(in: .whitespaces)
        if given.isEmpty && family.isEmpty {
            let org = value(.organizationName).trimmingCharacters(in: .whitespaces)
            return org.first.map { String($0).uppercased() } ?? ""
        }
        return [given.first, family.first].compactMap { $0 }.map { String($0).uppercased() }.joined()
    }

    /// Une fiche est enregistrable dès qu'elle identifie quelqu'un ou quelque chose.
    var isSavable: Bool {
        hasValue(.givenName) || hasValue(.familyName) || hasValue(.organizationName)
            || emails.contains { !$0.value.isEmpty } || phones.contains { !$0.value.isEmpty }
    }

    // MARK: Ajout d'entrées vides

    func addEntry(for kind: FieldKind) {
        switch kind {
        case .phones: phones.append(LabeledEntry(label: CNLabelPhoneNumberMobile, value: ""))
        case .emails: emails.append(LabeledEntry(label: CNLabelWork, value: ""))
        case .urls: urls.append(LabeledEntry(label: CNLabelWork, value: ""))
        case .addresses: addresses.append(PostalEntry())
        case .socialProfiles: socialProfiles.append(SocialEntry(service: CNSocialProfileServiceLinkedIn))
        case .instantMessages: instantMessages.append(MessagingEntry(service: "Teams"))
        case .dates: dates.append(DateEntry())
        case .relations: relations.append(LabeledEntry(label: CNLabelContactRelationAssistant, value: ""))
        default: addedFields.insert(kind)
        }
        addedFields.insert(kind)
    }

    /// Remplit le brouillon depuis une fiche (import d'un fichier vCard).
    /// Chaque propriété est vérifiée avant lecture : lire un champ absent ferait planter l'app.
    func load(from c: CNContact) {
        func has(_ key: String) -> Bool { c.isKeyAvailable(key) }
        let pairs: [(FieldKind, String, (CNContact) -> String)] = [
            (.namePrefix, CNContactNamePrefixKey, { $0.namePrefix }),
            (.givenName, CNContactGivenNameKey, { $0.givenName }),
            (.middleName, CNContactMiddleNameKey, { $0.middleName }),
            (.familyName, CNContactFamilyNameKey, { $0.familyName }),
            (.nameSuffix, CNContactNameSuffixKey, { $0.nameSuffix }),
            (.nickname, CNContactNicknameKey, { $0.nickname }),
            (.previousFamilyName, CNContactPreviousFamilyNameKey, { $0.previousFamilyName }),
            (.phoneticGivenName, CNContactPhoneticGivenNameKey, { $0.phoneticGivenName }),
            (.phoneticFamilyName, CNContactPhoneticFamilyNameKey, { $0.phoneticFamilyName }),
            (.jobTitle, CNContactJobTitleKey, { $0.jobTitle }),
            (.departmentName, CNContactDepartmentNameKey, { $0.departmentName }),
            (.organizationName, CNContactOrganizationNameKey, { $0.organizationName }),
            (.phoneticOrganizationName, CNContactPhoneticOrganizationNameKey, { $0.phoneticOrganizationName })
        ]
        for (kind, key, read) in pairs where has(key) {
            let value = read(c)
            if !value.isEmpty { text[kind] = value }
        }
        if has(CNContactBirthdayKey), let comps = c.birthday {
            birthday = Calendar(identifier: .gregorian).date(from: comps)
        }
        if has(CNContactPhoneNumbersKey) {
            phones = c.phoneNumbers.map {
                LabeledEntry(label: $0.label ?? CNLabelWork, value: $0.value.stringValue, original: $0.value.stringValue)
            }
        }
        if has(CNContactEmailAddressesKey) {
            emails = c.emailAddresses.map { LabeledEntry(label: $0.label ?? CNLabelWork, value: $0.value as String) }
        }
        if has(CNContactUrlAddressesKey) {
            urls = c.urlAddresses.map { LabeledEntry(label: $0.label ?? CNLabelWork, value: $0.value as String) }
        }
        if has(CNContactPostalAddressesKey) {
            addresses = c.postalAddresses.map {
                PostalEntry(label: $0.label ?? CNLabelWork, street: $0.value.street, postalCode: $0.value.postalCode,
                            city: $0.value.city, state: $0.value.state, country: $0.value.country,
                            isoCountryCode: $0.value.isoCountryCode.uppercased())
            }
        }
        if has(CNContactSocialProfilesKey) {
            socialProfiles = c.socialProfiles.map {
                SocialEntry(service: $0.value.service, username: $0.value.username, url: $0.value.urlString)
            }
        }
        if has(CNContactInstantMessageAddressesKey) {
            instantMessages = c.instantMessageAddresses.map { MessagingEntry(service: $0.value.service, username: $0.value.username) }
        }
        if has(CNContactDatesKey) {
            dates = c.dates.compactMap { item in
                guard let date = Calendar(identifier: .gregorian).date(from: item.value as DateComponents) else { return nil }
                return DateEntry(label: item.label ?? CNLabelOther, date: date)
            }
        }
        if has(CNContactRelationsKey) {
            relations = c.contactRelations.map { LabeledEntry(label: $0.label ?? CNLabelOther, value: $0.value.name) }
        }
    }

    /// Copie sans les champs et entrées décochés dans la fusion détaillée.
    func filtered(excludingFields fields: Set<FieldKind>, entries: Set<UUID>) -> ContactDraft {
        let copy = ContactDraft()
        copy.text = text.filter { !fields.contains($0.key) }
        copy.birthday = fields.contains(.birthday) ? nil : birthday
        copy.phones = phones.filter { !entries.contains($0.id) }
        copy.emails = emails.filter { !entries.contains($0.id) }
        copy.urls = urls.filter { !entries.contains($0.id) }
        copy.addresses = addresses.filter { !entries.contains($0.id) }
        copy.socialProfiles = socialProfiles.filter { !entries.contains($0.id) }
        copy.instantMessages = instantMessages.filter { !entries.contains($0.id) }
        copy.dates = dates.filter { !entries.contains($0.id) }
        copy.relations = relations.filter { !entries.contains($0.id) }
        return copy
    }

    // MARK: Écriture dans une fiche Contacts

    /// Copie le brouillon dans une fiche Contacts.
    /// - Parameters:
    ///   - merge: `true` pour compléter une fiche existante : les champs
    ///     simples remplis remplacent l'ancienne valeur, les valeurs multiples
    ///     absentes sont ajoutées sans supprimer les anciennes.
    ///   - replacing: valeurs multiples qui prennent la place d'une valeur existante
    ///     [entrée du brouillon : identifiant Contacts] au lieu de s'y ajouter.
    func write(to contact: CNMutableContact, merge: Bool, replacing: [UUID: String] = [:]) {
        func set(_ kind: FieldKind, _ apply: (String) -> Void) {
            let v = value(kind).trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { apply(v) }
        }
        set(.namePrefix) { contact.namePrefix = $0 }
        set(.givenName) { contact.givenName = $0 }
        set(.middleName) { contact.middleName = $0 }
        set(.familyName) { contact.familyName = $0 }
        set(.nameSuffix) { contact.nameSuffix = $0 }
        set(.nickname) { contact.nickname = $0 }
        set(.previousFamilyName) { contact.previousFamilyName = $0 }
        set(.phoneticGivenName) { contact.phoneticGivenName = $0 }
        set(.phoneticFamilyName) { contact.phoneticFamilyName = $0 }
        set(.jobTitle) { contact.jobTitle = $0 }
        set(.departmentName) { contact.departmentName = $0 }
        set(.organizationName) { contact.organizationName = $0 }
        set(.phoneticOrganizationName) { contact.phoneticOrganizationName = $0 }

        if let birthday {
            contact.birthday = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: birthday)
        }

        // Téléphones (comparés sur les chiffres)
        let newPhones: [Entry<CNPhoneNumber>] = phones
            .filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { ($0.id, CNLabeledValue(label: $0.label, value: CNPhoneNumber(stringValue: $0.value))) }
        contact.phoneNumbers = Self.merged(
            merge ? contact.phoneNumbers : [], newPhones, replacing: replacing,
            key: { TextTools.digits($0.value.stringValue) }
        )

        let newEmails: [Entry<NSString>] = emails
            .map { ($0.id, $0.label, $0.value.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.2.isEmpty }
            .map { ($0.0, CNLabeledValue(label: $0.1, value: $0.2 as NSString)) }
        contact.emailAddresses = Self.merged(
            merge ? contact.emailAddresses : [], newEmails, replacing: replacing,
            key: { ($0.value as String).lowercased() }
        )

        let newURLs: [Entry<NSString>] = urls
            .map { ($0.id, $0.label, $0.value.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.2.isEmpty }
            .map { ($0.0, CNLabeledValue(label: $0.1, value: $0.2 as NSString)) }
        contact.urlAddresses = Self.merged(
            merge ? contact.urlAddresses : [], newURLs, replacing: replacing,
            key: { TextTools.normalizedURLKey($0.value as String) }
        )

        let newAddresses: [Entry<CNPostalAddress>] = addresses
            .filter { !$0.isEmpty }
            .map { entry in
                let a = CNMutablePostalAddress()
                a.street = entry.street.trimmingCharacters(in: .whitespacesAndNewlines)
                a.postalCode = entry.postalCode.trimmingCharacters(in: .whitespaces)
                a.city = entry.city.trimmingCharacters(in: .whitespaces)
                a.state = entry.state.trimmingCharacters(in: .whitespaces)
                a.country = entry.country.trimmingCharacters(in: .whitespaces)
                if !entry.isoCountryCode.isEmpty { a.isoCountryCode = entry.isoCountryCode.lowercased() }
                return (entry.id, CNLabeledValue(label: entry.label, value: a.copy() as! CNPostalAddress))
            }
        contact.postalAddresses = Self.merged(
            merge ? contact.postalAddresses : [], newAddresses, replacing: replacing,
            key: { TextTools.normalizeForMatch($0.value.street + " " + $0.value.city) }
        )

        let newSocial: [Entry<CNSocialProfile>] = socialProfiles
            .filter { !$0.username.isEmpty || !$0.url.isEmpty }
            .map { entry in
                let profile = CNSocialProfile(
                    urlString: entry.url.isEmpty ? nil : entry.url,
                    username: entry.username.isEmpty ? nil : entry.username,
                    userIdentifier: nil,
                    service: entry.service
                )
                return (entry.id, CNLabeledValue(label: nil, value: profile))
            }
        contact.socialProfiles = Self.merged(
            merge ? contact.socialProfiles : [], newSocial, replacing: replacing,
            key: { $0.value.service.lowercased() + "|" + ($0.value.username.isEmpty ? TextTools.normalizedURLKey($0.value.urlString) : $0.value.username.lowercased()) }
        )

        let newIM: [Entry<CNInstantMessageAddress>] = instantMessages
            .filter { !$0.username.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { ($0.id, CNLabeledValue(label: nil, value: CNInstantMessageAddress(username: $0.username, service: $0.service))) }
        contact.instantMessageAddresses = Self.merged(
            merge ? contact.instantMessageAddresses : [], newIM, replacing: replacing,
            key: { $0.value.service.lowercased() + "|" + $0.value.username.lowercased() }
        )

        let calendar = Calendar(identifier: .gregorian)
        let newDates: [Entry<NSDateComponents>] = dates.map { entry in
            let comps = calendar.dateComponents([.year, .month, .day], from: entry.date)
            return (entry.id, CNLabeledValue(label: entry.label, value: comps as NSDateComponents))
        }
        contact.dates = Self.merged(
            merge ? contact.dates : [], newDates, replacing: replacing,
            key: { ($0.label ?? "") + "|\($0.value.year)-\($0.value.month)-\($0.value.day)" }
        )

        let newRelations: [Entry<CNContactRelation>] = relations
            .filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { ($0.id, CNLabeledValue(label: $0.label, value: CNContactRelation(name: $0.value))) }
        contact.contactRelations = Self.merged(
            merge ? contact.contactRelations : [], newRelations, replacing: replacing,
            key: { TextTools.normalizeForMatch($0.value.name) }
        )
    }

    /// Nouvelle valeur multiple, avec l'identifiant de son entrée dans le brouillon.
    private typealias Entry<T: NSCopying & NSSecureCoding> = (id: UUID, value: CNLabeledValue<T>)

    /// Remplace les valeurs choisies (à leur place), puis ajoute les autres
    /// en ignorant celles déjà présentes.
    private static func merged<T: NSCopying & NSSecureCoding>(
        _ existing: [CNLabeledValue<T>],
        _ additions: [Entry<T>],
        replacing: [UUID: String],
        key: (CNLabeledValue<T>) -> String
    ) -> [CNLabeledValue<T>] {
        var result = existing
        var replaced = Set<String>()
        var appended: [CNLabeledValue<T>] = []
        for (id, item) in additions {
            // Une valeur existante n'est remplacée qu'une fois ; on garde son identifiant.
            if let target = replacing[id], !replaced.contains(target),
               let index = result.firstIndex(where: { $0.identifier == target }) {
                result[index] = result[index].settingLabel(item.label, value: item.value)
                replaced.insert(target)
            } else {
                appended.append(item)
            }
        }
        var seen = Set(result.map(key))
        for item in appended {
            let k = key(item)
            if k.isEmpty || seen.insert(k).inserted {
                result.append(item)
            }
        }
        return result
    }
}
