import Foundation

/// Capture en attente de validation, telle qu'elle est écrite sur le disque (un fichier par capture).
///
/// Format d'échange : Recto l'écrit, d'autres programmes (le futur serveur MCP) le liront.
/// Il ne dépend d'aucun type de l'app : les champs, origines et états sont de simples chaînes,
/// et une valeur inconnue est ignorée à la lecture plutôt que de rendre le fichier illisible.
public struct PendingCapture: Codable, Sendable, Equatable, Identifiable {
    /// Version du format. Un fichier d'une version plus récente est ignoré, sans être supprimé.
    public static let currentSchema = 1

    public var schema: Int
    public var id: UUID
    /// Demande MCP d'où vient la capture (un texte envoyé par `submit_signatures`).
    public var submissionID: UUID?
    public var origin: Origin
    public var sourceText: String
    /// Début de la capture.
    public var startedAt: Date
    /// Première mise en attente : l'ordre de la file.
    public var queuedAt: Date
    public var status: Status
    public var analysis: Analysis
    public var selectedCardID: UUID?
    public var cards: [Card]

    public init(
        id: UUID, submissionID: UUID? = nil, origin: Origin, sourceText: String, startedAt: Date, queuedAt: Date,
        status: Status, analysis: Analysis, selectedCardID: UUID?, cards: [Card]
    ) {
        self.schema = Self.currentSchema
        self.id = id
        self.submissionID = submissionID
        self.origin = origin
        self.sourceText = sourceText
        self.startedAt = startedAt
        self.queuedAt = queuedAt
        self.status = status
        self.analysis = analysis
        self.selectedCardID = selectedCardID
        self.cards = cards
    }

    /// `queued` : texte reçu, pas encore analysé (pas encore de fiche).
    /// `analyzing` : analyse en cours, ou interrompue (arrêt de Recto, limite d'Apple Intelligence) :
    /// elle reprend dès que possible.
    public enum Status: String, Codable, Sendable {
        case queued, analyzing, ready
    }

    /// D'où vient le texte : `kind` (selection, service, clipboard…) et son détail (nom de l'app, du fichier).
    public struct Origin: Codable, Sendable, Equatable {
        public var kind: String
        public var detail: String?

        public init(kind: String, detail: String? = nil) {
            self.kind = kind
            self.detail = detail
        }
    }

    /// État de l'analyse Apple Intelligence : `state` (idle, running, done, unavailable, failed,
    /// disabled, imported), message d'explication, durée.
    public struct Analysis: Codable, Sendable, Equatable {
        public var state: String
        public var message: String?
        public var duration: Double?

        public init(state: String, message: String? = nil, duration: Double? = nil) {
            self.state = state
            self.message = message
            self.duration = duration
        }
    }

    /// Une personne de la capture, avec les choix faits dans sa fiche.
    public struct Card: Codable, Sendable, Equatable, Identifiable {
        public var id: UUID
        public var draft: DraftSnapshot
        /// Champs modifiés à la main : l'analyse n'y touche plus.
        public var edited: [String]
        public var included: Bool
        /// `create` ou `update`.
        public var saveMode: String
        public var suggestedSaveMode: String
        public var excludedFields: [String]
        public var excludedEntries: [UUID]
        public var mergeChoices: [MergeChoice]
        /// Fiche Contacts repérée comme doublon lors de la dernière vérification.
        public var duplicateIdentifier: String?
        /// Nom de cette fiche Contacts, et raison du rapprochement (`email`, `phone`, `name`).
        public var duplicateName: String?
        public var duplicateReason: String?
        /// Doublon tranché par l'utilisateur dans la fiche (mettre à jour ou créer, choix de fusion).
        public var duplicateDecision: DuplicateDecision?
        public var accountID: String
        public var groupID: String?
        /// Personne présente dans plusieurs comptes : compte dont la fiche liée est mise à jour.
        /// Absent des fichiers écrits avant son ajout (choix par défaut).
        public var updateAccountID: String?
        /// Nettoyage des doublons : la fiche réunit la personne dans un autre compte.
        public var movesPerson: Bool?
        /// Vue réunie : champ simple → valeur retenue, et valeurs (ou champs) décochées.
        public var unifiedPicked: [String: String]?
        public var unifiedExcluded: [String]?
        public var useLogo: Bool
        public var replacePhoto: Bool

        public init(
            id: UUID, draft: DraftSnapshot, edited: [String], included: Bool,
            saveMode: String, suggestedSaveMode: String, excludedFields: [String], excludedEntries: [UUID],
            mergeChoices: [MergeChoice], duplicateIdentifier: String?, duplicateName: String? = nil,
            duplicateReason: String? = nil, duplicateDecision: DuplicateDecision?,
            accountID: String, groupID: String?, updateAccountID: String? = nil, movesPerson: Bool? = nil,
            unifiedPicked: [String: String]? = nil, unifiedExcluded: [String]? = nil, useLogo: Bool, replacePhoto: Bool
        ) {
            self.id = id
            self.draft = draft
            self.edited = edited
            self.included = included
            self.saveMode = saveMode
            self.suggestedSaveMode = suggestedSaveMode
            self.excludedFields = excludedFields
            self.excludedEntries = excludedEntries
            self.mergeChoices = mergeChoices
            self.duplicateIdentifier = duplicateIdentifier
            self.duplicateName = duplicateName
            self.duplicateReason = duplicateReason
            self.duplicateDecision = duplicateDecision
            self.accountID = accountID
            self.groupID = groupID
            self.updateAccountID = updateAccountID
            self.movesPerson = movesPerson
            self.unifiedPicked = unifiedPicked
            self.unifiedExcluded = unifiedExcluded
            self.useLogo = useLogo
            self.replacePhoto = replacePhoto
        }
    }

    /// Sort d'une valeur multiple lors d'une mise à jour : ajoutée (`replacing` vide) ou à la
    /// place de la valeur Contacts portant cet identifiant.
    public struct MergeChoice: Codable, Sendable, Equatable {
        public var entryID: UUID
        public var replacing: String?

        public init(entryID: UUID, replacing: String?) {
            self.entryID = entryID
            self.replacing = replacing
        }
    }

    /// Doublon tranché : la fiche Contacts concernée, et son empreinte à ce moment-là.
    /// Si la fiche a changé depuis, la décision ne vaut plus.
    public struct DuplicateDecision: Codable, Sendable, Equatable {
        public var contactID: String
        public var fingerprint: String

        public init(contactID: String, fingerprint: String) {
            self.contactID = contactID
            self.fingerprint = fingerprint
        }
    }
}

/// Contenu d'une fiche : champs simples (clés = noms des champs, ex. `givenName`) et valeurs multiples.
/// Les identifiants des entrées sont conservés : les choix de fusion et les exclusions y renvoient.
public struct DraftSnapshot: Codable, Sendable, Equatable {
    public var text: [String: String]
    public var birthday: Date?
    public var phones: [Labeled]
    public var emails: [Labeled]
    public var urls: [Labeled]
    public var addresses: [Postal]
    public var socialProfiles: [Social]
    public var instantMessages: [Messaging]
    public var dates: [DateValue]
    public var relations: [Labeled]
    public var addedFields: [String]

    public init(
        text: [String: String] = [:], birthday: Date? = nil, phones: [Labeled] = [], emails: [Labeled] = [],
        urls: [Labeled] = [], addresses: [Postal] = [], socialProfiles: [Social] = [],
        instantMessages: [Messaging] = [], dates: [DateValue] = [], relations: [Labeled] = [], addedFields: [String] = []
    ) {
        self.text = text
        self.birthday = birthday
        self.phones = phones
        self.emails = emails
        self.urls = urls
        self.addresses = addresses
        self.socialProfiles = socialProfiles
        self.instantMessages = instantMessages
        self.dates = dates
        self.relations = relations
        self.addedFields = addedFields
    }

    /// Nom de la fiche : nom complet, sinon entreprise, sinon premier e-mail (`nil` si rien).
    public var title: String? {
        nameOrCompany ?? emails.first?.value
    }

    /// Nom complet, sinon entreprise ; jamais une coordonnée (sert aux traces gardées 7 jours).
    public var nameOrCompany: String? {
        let name = ["namePrefix", "givenName", "middleName", "familyName", "nameSuffix"]
            .compactMap { text[$0]?.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if !name.isEmpty { return name }
        if let org = text["organizationName"]?.trimmingCharacters(in: .whitespaces), !org.isEmpty { return org }
        return nil
    }

    public struct Labeled: Codable, Sendable, Equatable {
        public var id: UUID
        public var label: String
        public var value: String
        public var original: String?
        public var region: String?
        public var labelIsGuess: Bool

        public init(id: UUID, label: String, value: String, original: String?, region: String?, labelIsGuess: Bool) {
            self.id = id
            self.label = label
            self.value = value
            self.original = original
            self.region = region
            self.labelIsGuess = labelIsGuess
        }
    }

    public struct Postal: Codable, Sendable, Equatable {
        public var id: UUID
        public var label: String
        public var street: String
        public var postalCode: String
        public var city: String
        public var state: String
        public var country: String
        public var isoCountryCode: String

        public init(
            id: UUID, label: String, street: String, postalCode: String, city: String,
            state: String, country: String, isoCountryCode: String
        ) {
            self.id = id
            self.label = label
            self.street = street
            self.postalCode = postalCode
            self.city = city
            self.state = state
            self.country = country
            self.isoCountryCode = isoCountryCode
        }
    }

    public struct Social: Codable, Sendable, Equatable {
        public var id: UUID
        public var service: String
        public var username: String
        public var url: String

        public init(id: UUID, service: String, username: String, url: String) {
            self.id = id
            self.service = service
            self.username = username
            self.url = url
        }
    }

    public struct Messaging: Codable, Sendable, Equatable {
        public var id: UUID
        public var service: String
        public var username: String

        public init(id: UUID, service: String, username: String) {
            self.id = id
            self.service = service
            self.username = username
        }
    }

    public struct DateValue: Codable, Sendable, Equatable {
        public var id: UUID
        public var label: String
        public var date: Date

        public init(id: UUID, label: String, date: Date) {
            self.id = id
            self.label = label
            self.date = date
        }
    }
}
