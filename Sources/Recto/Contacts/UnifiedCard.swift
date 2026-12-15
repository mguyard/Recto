import Contacts
import Foundation

/// Vue réunie des fiches d'une personne, pour le nettoyage des doublons : toutes les valeurs
/// de ses fiches et de la signature, chacune avec sa provenance. Ce qui est décoché disparaît ;
/// pour un champ simple aux valeurs différentes, l'utilisateur choisit celle qu'il garde. La
/// fiche gardée reçoit exactement le résultat, ses propres valeurs comprises (on peut aussi
/// les décocher, comme à la main dans Contacts). Logique pure, testée.
@MainActor
enum UnifiedCard {
    /// Une fiche (ou la signature) et le nom affiché de sa provenance (« iCloud », « Signature »).
    struct Source {
        let name: String
        let contact: CNContact
    }

    struct Value: Identifiable, Equatable {
        /// Clé de la valeur, unique dans la vue : « champ|valeur normalisée ».
        let id: String
        let text: String
        /// Étiquette (« bureau », « LinkedIn »…), affichée à côté.
        let detail: String?
        var sources: [String]
    }

    struct Field: Identifiable {
        let kind: FieldKind
        var values: [Value]
        var id: String { kind.rawValue }
    }

    /// Choix de l'utilisateur, gardés avec la fiche (y compris en attente).
    struct Choices: Equatable {
        /// Champ simple (`FieldKind.rawValue`) → clé de la valeur retenue. Absent : par défaut.
        var picked: [String: String] = [:]
        /// Clés des valeurs décochées, et champs simples décochés (`FieldKind.rawValue`).
        var excluded: Set<String> = []
    }

    // MARK: Construction

    /// Champs de la vue, dans l'ordre de la fiche, avec leurs valeurs dans l'ordre des sources
    /// (la fiche gardée d'abord : ses valeurs restent à leur place).
    static func fields(_ sources: [Source]) -> [Field] {
        FieldKind.allCases.compactMap { kind in
            var values: [Value] = []
            for source in sources {
                for item in items(kind, of: source.contact) {
                    if let index = values.firstIndex(where: { $0.id == item.id }) {
                        if !values[index].sources.contains(source.name) { values[index].sources.append(source.name) }
                    } else {
                        values.append(Value(id: item.id, text: item.text, detail: item.detail, sources: [source.name]))
                    }
                }
            }
            return values.isEmpty ? nil : Field(kind: kind, values: values)
        }
    }

    /// Valeur retenue d'un champ simple : le choix de l'utilisateur, sinon celle de la source
    /// préférée (la signature, la plus récente), sinon la première.
    static func chosen(_ field: Field, choices: Choices, preferredSource: String) -> Value? {
        if let key = choices.picked[field.id], let value = field.values.first(where: { $0.id == key }) { return value }
        return field.values.first { $0.sources.contains(preferredSource) } ?? field.values.first
    }

    static func isIncluded(_ value: Value, of field: Field, choices: Choices) -> Bool {
        field.kind.isMultiValue ? !choices.excluded.contains(value.id) : !choices.excluded.contains(field.id)
    }

    // MARK: Résultat

    /// Écrit le résultat dans `contact` (la fiche gardée, ou une nouvelle fiche) : chaque champ
    /// de la vue reçoit exactement les valeurs cochées. Les valeurs de la première source restent
    /// en tête, dans leur ordre, avec leurs identifiants ; les autres sont ajoutées à la suite.
    static func apply(_ sources: [Source], choices: Choices, preferredSource: String, to contact: CNMutableContact) {
        for field in fields(sources) where !field.kind.isMultiValue {
            let value = choices.excluded.contains(field.id) ? nil
                : chosen(field, choices: choices, preferredSource: preferredSource)
            if field.kind == .birthday {
                contact.birthday = value.flatMap { value in
                    sources.lazy.compactMap(\.contact.birthday).first { birthdayKey($0) == value.id }
                }
            } else {
                setText(field.kind, value?.text ?? "", on: contact)
            }
        }
        let kept: (String) -> Bool = { !choices.excluded.contains($0) }
        let all = sources.map(\.contact)
        contact.phoneNumbers = merged(all, kept, \.phoneNumbers) { phoneKey($0) }
        contact.emailAddresses = merged(all, kept, \.emailAddresses) { key(.emails, $0 as String) }
        contact.urlAddresses = merged(all, kept, \.urlAddresses) { key(.urls, $0 as String) }
        contact.postalAddresses = merged(all, kept, \.postalAddresses) { addressKey($0) }
        contact.socialProfiles = merged(all, kept, \.socialProfiles) { socialKey($0) }
        contact.instantMessageAddresses = merged(all, kept, \.instantMessageAddresses) { messagingKey($0) }
        contact.contactRelations = merged(all, kept, \.contactRelations) { key(.relations, $0.name) }
        contact.dates = merged(all, kept, \.dates, labeledKey: dateKey)
    }

    /// Valeurs cochées d'une liste, sans doublon : d'abord celles de la première source (la
    /// fiche gardée, identifiants conservés), puis les autres, copiées sans leur identifiant.
    private static func merged<T>(_ contacts: [CNContact], _ kept: (String) -> Bool,
                                  _ list: KeyPath<CNContact, [CNLabeledValue<T>]>,
                                  key: (T) -> String) -> [CNLabeledValue<T>] {
        merged(contacts, kept, list, labeledKey: { key($0.value) })
    }

    private static func merged<T>(_ contacts: [CNContact], _ kept: (String) -> Bool,
                                  _ list: KeyPath<CNContact, [CNLabeledValue<T>]>,
                                  labeledKey: (CNLabeledValue<T>) -> String) -> [CNLabeledValue<T>] {
        var seen: Set<String> = []
        var result: [CNLabeledValue<T>] = []
        for (index, contact) in contacts.enumerated() {
            for item in contact[keyPath: list] {
                let k = labeledKey(item)
                guard kept(k), seen.insert(k).inserted else { continue }
                result.append(index == 0 ? item : CNLabeledValue(label: item.label, value: item.value))
            }
        }
        return result
    }

    // MARK: Valeurs d'un champ

    private struct Item {
        let id: String
        let text: String
        let detail: String?
    }

    private static func items(_ kind: FieldKind, of c: CNContact) -> [Item] {
        switch kind {
        case .birthday:
            guard let birthday = c.birthday, let date = Calendar(identifier: .gregorian).date(from: birthday) else { return [] }
            return [Item(id: birthdayKey(birthday), text: date.formatted(date: .long, time: .omitted), detail: nil)]
        case .phones:
            return c.phoneNumbers.map { Item(id: phoneKey($0.value), text: $0.value.stringValue, detail: label($0.label)) }
        case .emails:
            return c.emailAddresses.map { Item(id: key(.emails, $0.value as String), text: $0.value as String, detail: label($0.label)) }
        case .urls:
            return c.urlAddresses.map { Item(id: key(.urls, $0.value as String), text: $0.value as String, detail: label($0.label)) }
        case .addresses:
            return c.postalAddresses.map { value in
                let a = value.value
                return Item(id: addressKey(a),
                            text: MergePlanner.addressText(street: a.street, postalCode: a.postalCode, city: a.city, country: a.country),
                            detail: label(value.label))
            }
        case .socialProfiles:
            return c.socialProfiles.map { value in
                let s = value.value
                return Item(id: socialKey(s), text: s.urlString.isEmpty ? s.username : s.urlString,
                            detail: Labels.displaySocial(s.service))
            }
        case .instantMessages:
            return c.instantMessageAddresses.map {
                Item(id: messagingKey($0.value), text: $0.value.username, detail: Labels.displayMessaging($0.value.service))
            }
        case .relations:
            return c.contactRelations.map { Item(id: key(.relations, $0.value.name), text: $0.value.name, detail: label($0.label)) }
        case .dates:
            return c.dates.compactMap { value in
                guard let date = Calendar(identifier: .gregorian).date(from: value.value as DateComponents) else { return nil }
                return Item(id: dateKey(value), text: date.formatted(date: .long, time: .omitted), detail: label(value.label))
            }
        default:
            let text = MergePlanner.existingValue(kind, in: c).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? [] : [Item(id: key(kind, text), text: text, detail: nil)]
        }
    }

    private static func label(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        return Labels.display(raw)
    }

    // MARK: Clés (mêmes rapprochements que la fusion)

    private static func key(_ kind: FieldKind, _ text: String) -> String {
        let normalized: String
        switch kind {
        case .emails: normalized = text.trimmingCharacters(in: .whitespaces).lowercased()
        case .urls: normalized = TextTools.normalizedURLKey(text)
        default: normalized = TextTools.normalizeForMatch(text)
        }
        return kind.rawValue + "|" + normalized
    }

    private static func phoneKey(_ phone: CNPhoneNumber) -> String {
        FieldKind.phones.rawValue + "|" + String(TextTools.digits(phone.stringValue).suffix(8))
    }

    private static func addressKey(_ a: CNPostalAddress) -> String {
        FieldKind.addresses.rawValue + "|" + TextTools.normalizeForMatch(a.street + " " + a.city)
    }

    private static func socialKey(_ s: CNSocialProfile) -> String {
        FieldKind.socialProfiles.rawValue + "|" + TextTools.normalizedURLKey(s.urlString) + "|" + s.username.lowercased()
    }

    private static func messagingKey(_ im: CNInstantMessageAddress) -> String {
        FieldKind.instantMessages.rawValue + "|" + im.service.lowercased() + "|" + im.username.lowercased()
    }

    private static func birthdayKey(_ c: DateComponents) -> String {
        FieldKind.birthday.rawValue + "|\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private static func dateKey(_ value: CNLabeledValue<NSDateComponents>) -> String {
        let c = value.value
        return FieldKind.dates.rawValue + "|\(value.label ?? "")|\(c.year)-\(c.month)-\(c.day)"
    }

    private static func setText(_ kind: FieldKind, _ text: String, on c: CNMutableContact) {
        switch kind {
        case .namePrefix: c.namePrefix = text
        case .givenName: c.givenName = text
        case .middleName: c.middleName = text
        case .familyName: c.familyName = text
        case .nameSuffix: c.nameSuffix = text
        case .nickname: c.nickname = text
        case .previousFamilyName: c.previousFamilyName = text
        case .phoneticGivenName: c.phoneticGivenName = text
        case .phoneticFamilyName: c.phoneticFamilyName = text
        case .jobTitle: c.jobTitle = text
        case .departmentName: c.departmentName = text
        case .organizationName: c.organizationName = text
        case .phoneticOrganizationName: c.phoneticOrganizationName = text
        default: break
        }
    }
}
