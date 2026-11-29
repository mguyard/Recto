import Foundation

/// Sections de la fiche, dans l'ordre d'affichage.
enum FieldSection: String, CaseIterable, Identifiable {
    case identity, work, contact, address, social, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .identity: return L10n.t("Identity")
        case .work: return L10n.t("Work")
        case .contact: return L10n.t("Contact Info")
        case .address: return L10n.t("Address")
        case .social: return L10n.t("Social & Messaging")
        case .other: return L10n.t("Other")
        }
    }
}

/// Tous les champs que l'app sait remplir, c'est-à-dire ceux de l'app Contacts
/// d'Apple (sauf la note, réservée par Apple aux apps disposant d'une
/// autorisation spéciale).
enum FieldKind: String, CaseIterable, Codable, Identifiable {
    // Identité
    case namePrefix, givenName, middleName, familyName, nameSuffix
    case nickname, previousFamilyName, phoneticGivenName, phoneticFamilyName
    // Travail
    case jobTitle, departmentName, organizationName, phoneticOrganizationName
    // Coordonnées
    case phones, emails, urls
    // Adresse
    case addresses
    // Réseaux
    case socialProfiles, instantMessages
    // Autres
    case birthday, dates, relations

    var id: String { rawValue }

    var section: FieldSection {
        switch self {
        case .namePrefix, .givenName, .middleName, .familyName, .nameSuffix,
             .nickname, .previousFamilyName, .phoneticGivenName, .phoneticFamilyName:
            return .identity
        case .jobTitle, .departmentName, .organizationName, .phoneticOrganizationName:
            return .work
        case .phones, .emails, .urls:
            return .contact
        case .addresses:
            return .address
        case .socialProfiles, .instantMessages:
            return .social
        case .birthday, .dates, .relations:
            return .other
        }
    }

    var title: String {
        switch self {
        case .namePrefix: return L10n.t("Prefix")
        case .givenName: return L10n.t("First Name")
        case .middleName: return L10n.t("Middle Name")
        case .familyName: return L10n.t("Last Name")
        case .nameSuffix: return L10n.t("Suffix")
        case .nickname: return L10n.t("Nickname")
        case .previousFamilyName: return L10n.t("Maiden Name")
        case .phoneticGivenName: return L10n.t("Phonetic First Name")
        case .phoneticFamilyName: return L10n.t("Phonetic Last Name")
        case .jobTitle: return L10n.t("Job Title")
        case .departmentName: return L10n.t("Department")
        case .organizationName: return L10n.t("Company")
        case .phoneticOrganizationName: return L10n.t("Phonetic Company Name")
        case .phones: return L10n.t("Phone")
        case .emails: return L10n.t("Email")
        case .urls: return L10n.t("Website")
        case .addresses: return L10n.t("Address")
        case .socialProfiles: return L10n.t("Social Profile")
        case .instantMessages: return L10n.t("Instant Message")
        case .birthday: return L10n.t("Birthday")
        case .dates: return L10n.t("Date")
        case .relations: return L10n.t("Related Name")
        }
    }

    /// Champ pouvant contenir plusieurs valeurs étiquetées.
    var isMultiValue: Bool {
        switch self {
        case .phones, .emails, .urls, .addresses, .socialProfiles, .instantMessages, .dates, .relations:
            return true
        default:
            return false
        }
    }

    /// Champs texte simples (une seule valeur).
    static let textFields: [FieldKind] = allCases.filter { !$0.isMultiValue && $0 != .birthday }

    /// Modèle par défaut : les champs habituels d'une signature.
    static let defaultTemplate: Set<FieldKind> = [
        .givenName, .familyName,
        .jobTitle, .departmentName, .organizationName,
        .phones, .emails, .urls,
        .addresses,
        .socialProfiles
    ]

    /// Champs que l'analyse automatique peut remplir (utile pour l'animation d'attente).
    static let aiFields: [FieldKind] = [.givenName, .familyName, .jobTitle, .departmentName, .organizationName]
}
