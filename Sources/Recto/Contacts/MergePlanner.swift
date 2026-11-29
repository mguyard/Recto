import Contacts
import Foundation

/// Une modification proposée sur une fiche existante (fusion détaillée).
struct ChangeItem: Identifiable {
    enum Target: Hashable {
        case field(FieldKind)
        case entry(UUID)
    }

    let target: Target
    let title: String
    /// Valeur actuelle dans Contacts ; `nil` pour un ajout.
    let oldValue: String?
    let newValue: String
    /// Valeurs du même type déjà sur la fiche (valeurs multiples) : la nouvelle peut
    /// s'y ajouter ou en remplacer une.
    var existing: [ExistingValue] = []
    /// Valeur remplacée si l'utilisateur n'a rien choisi : celle de même étiquette.
    var defaultReplacement: String? = nil

    var id: String {
        switch target {
        case .field(let kind): return "f-" + kind.rawValue
        case .entry(let uuid): return "e-" + uuid.uuidString
        }
    }

    var isAddition: Bool { oldValue == nil }

    var entryID: UUID? {
        if case .entry(let id) = target { return id }
        return nil
    }

    /// Choix retenu : celui de l'utilisateur, sinon remplacement de la valeur de même étiquette.
    func choice(in choices: [UUID: MergeChoice]) -> MergeChoice {
        guard let id = entryID, !existing.isEmpty else { return .add }
        switch choices[id] {
        case .add:
            return .add
        case .replace(let target) where existing.contains(where: { $0.id == target }):
            return .replace(target)
        default:
            return defaultReplacement.map(MergeChoice.replace) ?? .add
        }
    }
}

/// Valeur déjà présente sur la fiche existante, que la nouvelle peut remplacer.
struct ExistingValue: Identifiable, Hashable {
    /// Identifiant Contacts de la valeur (`CNLabeledValue.identifier`).
    let id: String
    let title: String
    let text: String
}

/// Sort d'une nouvelle valeur multiple lors de la mise à jour d'une fiche.
enum MergeChoice: Hashable {
    case add
    /// Remplace la valeur existante portant cet identifiant.
    case replace(String)
}

/// Compare la fiche analysée à la fiche existante pour lister les changements.
enum MergePlanner {
    static func changes(from draft: ContactDraft, to existing: CNContact) -> [ChangeItem] {
        var items: [ChangeItem] = []

        for kind in FieldKind.textFields {
            let new = draft.value(kind).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !new.isEmpty else { continue }
            let old = existingValue(kind, in: existing)
            if TextTools.normalizeForMatch(old) == TextTools.normalizeForMatch(new) { continue }
            items.append(ChangeItem(target: .field(kind), title: kind.title, oldValue: old.isEmpty ? nil : old, newValue: new))
        }

        if let birthday = draft.birthday {
            let new = birthday.formatted(date: .long, time: .omitted)
            let oldDate = existing.birthday.flatMap { Calendar(identifier: .gregorian).date(from: $0) }
            let old = oldDate?.formatted(date: .long, time: .omitted)
            if old != new {
                items.append(ChangeItem(target: .field(.birthday), title: FieldKind.birthday.title, oldValue: old, newValue: new))
            }
        }

        let phoneTails = Set(existing.phoneNumbers.map { String(TextTools.digits($0.value.stringValue).suffix(8)) })
        for entry in draft.phones where !entry.value.isEmpty && !phoneTails.contains(String(TextTools.digits(entry.value).suffix(8))) {
            items.append(entryChange(entry.id, title: Labels.display(entry.label), newValue: entry.value,
                                     among: existing.phoneNumbers, isDefault: { $0.label == entry.label }, text: { $0.stringValue }))
        }

        let emails = Set(existing.emailAddresses.map { ($0.value as String).lowercased() })
        for entry in draft.emails where !entry.value.isEmpty && !emails.contains(entry.value.lowercased().trimmingCharacters(in: .whitespaces)) {
            items.append(entryChange(entry.id, title: Labels.display(entry.label), newValue: entry.value,
                                     among: existing.emailAddresses, isDefault: { $0.label == entry.label }, text: { $0 as String }))
        }

        let urls = Set(existing.urlAddresses.map { TextTools.normalizedURLKey($0.value as String) })
        for entry in draft.urls where !entry.value.isEmpty && !urls.contains(TextTools.normalizedURLKey(entry.value)) {
            items.append(entryChange(entry.id, title: Labels.display(entry.label), newValue: entry.value,
                                     among: existing.urlAddresses, isDefault: { $0.label == entry.label }, text: { $0 as String }))
        }

        let streets = Set(existing.postalAddresses.map { TextTools.normalizeForMatch($0.value.street + " " + $0.value.city) })
        for entry in draft.addresses where !entry.isEmpty && !streets.contains(TextTools.normalizeForMatch(entry.street + " " + entry.city)) {
            let text = addressText(street: entry.street, postalCode: entry.postalCode, city: entry.city, country: entry.country)
            items.append(entryChange(entry.id, title: FieldKind.addresses.title, newValue: text,
                                     among: existing.postalAddresses, isDefault: { $0.label == entry.label },
                                     text: { addressText(street: $0.street, postalCode: $0.postalCode, city: $0.city, country: $0.country) }))
        }

        let socials = Set(existing.socialProfiles.map { TextTools.normalizedURLKey($0.value.urlString) + "|" + $0.value.username.lowercased() })
        for entry in draft.socialProfiles where !entry.displayValue.isEmpty {
            let key = TextTools.normalizedURLKey(entry.url) + "|" + entry.username.lowercased()
            if !socials.contains(key) {
                items.append(entryChange(entry.id, title: Labels.displaySocial(entry.service), newValue: entry.displayValue,
                                         among: existing.socialProfiles,
                                         isDefault: { $0.value.service.lowercased() == entry.service.lowercased() },
                                         title: { Labels.displaySocial($0.value.service) },
                                         text: { $0.urlString.isEmpty ? $0.username : $0.urlString }))
            }
        }

        let ims = Set(existing.instantMessageAddresses.map { $0.value.service.lowercased() + "|" + $0.value.username.lowercased() })
        for entry in draft.instantMessages where !entry.username.isEmpty && !ims.contains(entry.service.lowercased() + "|" + entry.username.lowercased()) {
            items.append(entryChange(entry.id, title: Labels.displayMessaging(entry.service), newValue: entry.username,
                                     among: existing.instantMessageAddresses,
                                     isDefault: { $0.value.service.lowercased() == entry.service.lowercased() },
                                     title: { Labels.displayMessaging($0.value.service) },
                                     text: { $0.username }))
        }

        let relations = Set(existing.contactRelations.map { TextTools.normalizeForMatch($0.value.name) })
        for entry in draft.relations where !entry.value.isEmpty && !relations.contains(TextTools.normalizeForMatch(entry.value)) {
            items.append(entryChange(entry.id, title: Labels.display(entry.label), newValue: entry.value,
                                     among: existing.contactRelations, isDefault: { $0.label == entry.label }, text: { $0.name }))
        }

        for entry in draft.dates {
            items.append(entryChange(entry.id, title: Labels.display(entry.label), newValue: entry.date.formatted(date: .long, time: .omitted),
                                     among: existing.dates, isDefault: { $0.label == entry.label },
                                     text: { Calendar(identifier: .gregorian).date(from: $0 as DateComponents)?.formatted(date: .long, time: .omitted) ?? "" }))
        }

        return items
    }

    /// Remplacements à appliquer à l'enregistrement : [entrée du brouillon : valeur existante].
    static func replacements(for changes: [ChangeItem], choices: [UUID: MergeChoice]) -> [UUID: String] {
        var result: [UUID: String] = [:]
        for change in changes {
            if let id = change.entryID, case .replace(let target) = change.choice(in: choices) {
                result[id] = target
            }
        }
        return result
    }

    /// Nouvelle valeur multiple, avec les valeurs du même type déjà présentes sur la fiche.
    private static func entryChange<T>(
        _ id: UUID,
        title: String,
        newValue: String,
        among values: [CNLabeledValue<T>],
        isDefault: (CNLabeledValue<T>) -> Bool,
        title existingTitle: (CNLabeledValue<T>) -> String = { Labels.display($0.label ?? "") },
        text: (T) -> String
    ) -> ChangeItem {
        let existing = values
            .map { ExistingValue(id: $0.identifier, title: existingTitle($0), text: text($0.value)) }
            .filter { !$0.text.isEmpty }
        let fallback = values.first(where: isDefault)?.identifier
        return ChangeItem(
            target: .entry(id), title: title, oldValue: nil, newValue: newValue,
            existing: existing, defaultReplacement: existing.contains { $0.id == fallback } ? fallback : nil
        )
    }

    static func addressText(street: String, postalCode: String, city: String, country: String) -> String {
        [street, [postalCode, city].filter { !$0.isEmpty }.joined(separator: " "), country]
            .map { $0.replacingOccurrences(of: "\n", with: ", ") }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    static func existingValue(_ kind: FieldKind, in c: CNContact) -> String {
        switch kind {
        case .namePrefix: return c.namePrefix
        case .givenName: return c.givenName
        case .middleName: return c.middleName
        case .familyName: return c.familyName
        case .nameSuffix: return c.nameSuffix
        case .nickname: return c.nickname
        case .previousFamilyName: return c.previousFamilyName
        case .phoneticGivenName: return c.phoneticGivenName
        case .phoneticFamilyName: return c.phoneticFamilyName
        case .jobTitle: return c.jobTitle
        case .departmentName: return c.departmentName
        case .organizationName: return c.organizationName
        case .phoneticOrganizationName: return c.phoneticOrganizationName
        default: return ""
        }
    }
}
