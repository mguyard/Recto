import Contacts
import CryptoKit
import Foundation

/// Empreinte d'une fiche Contacts : change dès qu'une de ses valeurs change.
///
/// Sert à savoir si la fiche existante a été modifiée (sur l'iPhone, par une synchronisation)
/// depuis que l'utilisateur a choisi comment y fusionner une fiche en attente. Contacts ne
/// donne pas de date de modification : on compare le contenu. Seules les clés lues par Recto
/// (`ContactsService.keys`) entrent dans le calcul ; une clé absente est ignorée.
enum ContactFingerprint {
    static func of(_ contact: CNContact) -> String {
        var lines: [String] = []
        func add(_ key: String, _ value: @autoclosure () -> String) {
            guard contact.isKeyAvailable(key) else { return }
            lines.append(key + "=" + value())
        }
        func labeled<T>(_ key: String, _ values: @autoclosure () -> [CNLabeledValue<T>], _ text: (T) -> String) {
            guard contact.isKeyAvailable(key) else { return }
            for item in values() {
                lines.append(key + "=" + item.identifier + "|" + (item.label ?? "") + "|" + text(item.value))
            }
        }

        add(CNContactNamePrefixKey, contact.namePrefix)
        add(CNContactGivenNameKey, contact.givenName)
        add(CNContactMiddleNameKey, contact.middleName)
        add(CNContactFamilyNameKey, contact.familyName)
        add(CNContactNameSuffixKey, contact.nameSuffix)
        add(CNContactNicknameKey, contact.nickname)
        add(CNContactPreviousFamilyNameKey, contact.previousFamilyName)
        add(CNContactPhoneticGivenNameKey, contact.phoneticGivenName)
        add(CNContactPhoneticFamilyNameKey, contact.phoneticFamilyName)
        add(CNContactJobTitleKey, contact.jobTitle)
        add(CNContactDepartmentNameKey, contact.departmentName)
        add(CNContactOrganizationNameKey, contact.organizationName)
        add(CNContactPhoneticOrganizationNameKey, contact.phoneticOrganizationName)
        add(CNContactBirthdayKey, contact.birthday.map(Self.day) ?? "")

        labeled(CNContactPhoneNumbersKey, contact.phoneNumbers) { $0.stringValue }
        labeled(CNContactEmailAddressesKey, contact.emailAddresses) { $0 as String }
        labeled(CNContactUrlAddressesKey, contact.urlAddresses) { $0 as String }
        labeled(CNContactPostalAddressesKey, contact.postalAddresses) {
            [$0.street, $0.postalCode, $0.city, $0.state, $0.country, $0.isoCountryCode].joined(separator: "/")
        }
        labeled(CNContactSocialProfilesKey, contact.socialProfiles) { $0.service + "/" + $0.username + "/" + $0.urlString }
        labeled(CNContactInstantMessageAddressesKey, contact.instantMessageAddresses) { $0.service + "/" + $0.username }
        labeled(CNContactDatesKey, contact.dates) { Self.day($0 as DateComponents) }
        labeled(CNContactRelationsKey, contact.contactRelations) { $0.name }

        let digest = SHA256.hash(data: Data(lines.joined(separator: "\n").utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func day(_ components: DateComponents) -> String {
        "\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }
}
