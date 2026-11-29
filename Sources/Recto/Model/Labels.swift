import Contacts
import Foundation

/// Étiquettes et services proposés dans les menus de la fiche.
/// Les libellés affichés viennent de macOS, donc déjà traduits.
enum Labels {
    static let phone: [String] = [
        CNLabelPhoneNumberMobile, CNLabelWork, CNLabelPhoneNumberMain, CNLabelHome,
        CNLabelPhoneNumberiPhone, CNLabelPhoneNumberWorkFax, CNLabelPhoneNumberHomeFax, CNLabelOther
    ]
    static let email: [String] = [CNLabelWork, CNLabelHome, CNLabelOther]
    static let url: [String] = [CNLabelWork, CNLabelURLAddressHomePage, CNLabelHome, CNLabelOther]
    static let address: [String] = [CNLabelWork, CNLabelHome, CNLabelOther]
    static let date: [String] = [CNLabelDateAnniversary, CNLabelOther]
    static let relation: [String] = [
        CNLabelContactRelationAssistant, CNLabelContactRelationManager,
        CNLabelContactRelationSpouse, CNLabelContactRelationPartner,
        CNLabelContactRelationFriend, CNLabelContactRelationParent,
        CNLabelContactRelationChild, CNLabelOther
    ]

    static let socialServices: [String] = [
        CNSocialProfileServiceLinkedIn, CNSocialProfileServiceTwitter, CNSocialProfileServiceFacebook,
        "GitHub", "Instagram", "Bluesky", "Mastodon"
    ]
    static let messagingServices: [String] = [
        "Teams", "Slack", "WhatsApp", CNInstantMessageServiceSkype,
        CNInstantMessageServiceJabber, CNInstantMessageServiceFacebook, CNInstantMessageServiceGoogleTalk
    ]

    /// Libellé lisible d'une étiquette (« mobile », « travail »…), traduit par macOS.
    /// Une étiquette personnalisée est renvoyée telle quelle.
    static func display(_ label: String) -> String {
        let text = CNLabeledValue<NSString>.localizedString(forLabel: label)
        return text.isEmpty ? label : text
    }

    static func displaySocial(_ service: String) -> String {
        let text = CNSocialProfile.localizedString(forService: service)
        return text.isEmpty ? service : text
    }

    static func displayMessaging(_ service: String) -> String {
        let text = CNInstantMessageAddress.localizedString(forService: service)
        return text.isEmpty ? service : text
    }
}
