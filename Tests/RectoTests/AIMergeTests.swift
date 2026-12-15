import Contacts
import Testing
@testable import Recto

// Données d'exemple fictives uniquement.

@Suite("Fusion IA et analyse locale (AIMerge)")
struct AIMergeTests {
    static let signature = """
        Bien cordialement,

        Claire Martin
        Responsable infrastructure
        Groupe Hexagone
        12 rue des Lilas
        75011 Paris
        Mobile : 06 12 34 56 78
        claire.martin@groupe-hexagone.example
        """

    static func merge(_ text: String = signature) -> AIMerge {
        AIMerge(source: text, rules: RuleExtractor().extract(from: text))
    }

    // MARK: Garde-fou

    @Test("Une valeur absente du texte est écartée")
    func inventedValuesDropped() {
        let person = Self.merge().grounded(AIPersonValues(
            givenName: "Claire", familyName: "Martin", jobTitle: "Directrice générale", organization: "Hexagone Holding"
        ))
        #expect(person.givenName == "Claire")
        #expect(person.familyName == "Martin")
        #expect(person.jobTitle == "")
        #expect(person.organization == "")
    }

    @Test("Nom réécrit sans accents par l'IA : l'orthographe du texte est gardée")
    func keepsSourceSpelling() {
        let text = "Sophie Sélection\nCheffe de produit\nExemple Digital\nsophie.selection@exemple.example"
        let person = Self.merge(text).grounded(AIPersonValues(givenName: "Sophie", familyName: "Selection", jobTitle: "cheffe de produit"))
        #expect(person.familyName == "Sélection")
        #expect(person.jobTitle == "Cheffe de produit")
    }

    @Test("Orthographe du texte : trait d'union gardé, jamais à cheval sur deux lignes")
    func sourceSpellingBounds() {
        #expect(TextTools.sourceSpelling(of: "jean marc", in: "Jean-Marc Lefèvre") == "Jean-Marc")
        #expect(TextTools.sourceSpelling(of: "Lefevre", in: "Jean-Marc Lefèvre") == "Lefèvre")
        #expect(TextTools.sourceSpelling(of: "Exemple Digital", in: "Exemple\nDigital") == nil)
        #expect(TextTools.sourceSpelling(of: "Absent", in: "Jean-Marc Lefèvre") == nil)
    }

    @Test("Valeurs vides du modèle (N/A, inconnu) ignorées")
    func placeholdersDropped() {
        let person = Self.merge().grounded(AIPersonValues(givenName: "Claire", jobTitle: "N/A", city: "inconnu"))
        #expect(person.jobTitle == "")
        #expect(person.city == "")
    }

    @Test("Service recopié de la société ou du poste : retiré")
    func departmentCopiedFromOrganization() {
        let person = Self.merge().grounded(AIPersonValues(department: "Groupe Hexagone", organization: "Groupe Hexagone"))
        #expect(person.department == "")
        #expect(person.organization == "Groupe Hexagone")
    }

    @Test("Domaine de l'e-mail recopié comme société : retiré")
    func organizationCopiedFromDomain() {
        let person = Self.merge().grounded(AIPersonValues(organization: "groupe-hexagone.example"))
        #expect(person.organization == "")
    }

    @Test("Seuls les e-mails trouvés par l'analyse locale sont gardés, avec leur écriture")
    func emailsFromRulesOnly() {
        let person = Self.merge().grounded(AIPersonValues(
            emails: ["CLAIRE.MARTIN@groupe-hexagone.example", "claire@invente.example"]
        ))
        #expect(person.emails == ["claire.martin@groupe-hexagone.example"])
    }

    @Test("Numéro de l'IA : écriture du texte, indicatif inventé ignoré")
    func phonesWrittenAsInText() {
        let person = Self.merge().grounded(AIPersonValues(phones: [
            AIPhoneValues(number: "+32 6 12 34 56 78", kind: "mobile"),
            AIPhoneValues(number: "+33 6 99 88 77 66", kind: "work")
        ]))
        #expect(person.phones == [AIMerge.Phone(number: "06 12 34 56 78", kind: "mobile")])
    }

    // MARK: Personnes

    @Test("Personne répétée par le modèle comptée une seule fois")
    func repeatedPersonOnce() {
        let claire = AIPersonValues(givenName: "Claire", familyName: "Martin")
        #expect(Self.merge().people(from: [claire, claire]).count == 1)
    }

    @Test("Personne sans aucune valeur retenue : écartée")
    func emptyPersonDropped() {
        let invented = AIPersonValues(givenName: "Julien", familyName: "Bernard")
        #expect(Self.merge().people(from: [invented]).isEmpty)
    }

    @Test("Liste « Nom <adresse> » : une personne par adresse, même si l'IA en oublie")
    func mailboxesCompleteAI() {
        let text = """
            De : Léa Fontaine <lea.fontaine@nordlicht-studio.example>
            À : Paul Exemple <paul.exemple@acme-industries.example>, Sofia Marin <sofia.marin@acme-industries.example>
            """
        let merge = Self.merge(text)
        let people = merge.people(from: [AIPersonValues(
            givenName: "Léa", familyName: "Fontaine", emails: ["lea.fontaine@nordlicht-studio.example"]
        )])
        #expect(people.count == 3)
        #expect(people.map(\.familyName) == ["Fontaine", "Exemple", "Marin"])
        // Sans société dans le texte, elle vient du domaine.
        #expect(people[1].organization == "Acme Industries")
    }

    // MARK: Fiche unique

    @Test("Fiche unique : l'IA d'abord, l'analyse locale sinon")
    func singleCardPrefersAI() {
        let merge = Self.merge()
        let person = merge.grounded(AIPersonValues(givenName: "Claire", familyName: "Martin", organization: "Groupe Hexagone"))
        let fields = Dictionary(uniqueKeysWithValues: merge.singleCardFields(person).map { ($0.kind, $0.value) })
        #expect(fields[.organizationName] == "Groupe Hexagone")
        // Le poste vient de l'analyse locale quand l'IA ne l'a pas donné.
        #expect(fields[.jobTitle] == merge.rules.jobTitle)
    }

    @Test("Fiche unique : type de ligne de l'IA et numéro manqué par les règles")
    func singleCardPhones() {
        let merge = Self.merge("Claire Martin\n06 12 34 56 78\nStandard 01 40 00 12 34 - TVA FR 12 345678901")
        let ruled = [LabeledEntry(label: CNLabelWork, value: "06 12 34 56 78", original: "06 12 34 56 78", labelIsGuess: true)]
        let person = merge.grounded(AIPersonValues(phones: [
            AIPhoneValues(number: "06 12 34 56 78", kind: "mobile"),
            AIPhoneValues(number: "+33 1 40 00 12 34", kind: "main")
        ]))
        let phones = merge.singleCardPhones(ruled, adding: person)
        #expect(phones.count == 2)
        #expect(phones[0].label == CNLabelPhoneNumberMobile)
        #expect(phones[0].labelIsGuess == false)
        #expect(phones[1].value == "01 40 00 12 34")
        #expect(phones[1].label == CNLabelPhoneNumberMain)
    }

    // MARK: Plusieurs personnes

    @Test("Plusieurs personnes : chacune ne reçoit que son site et son profil")
    func multiCardOwnContacts() {
        let text = """
            Léa Fontaine, lea.fontaine@nordlicht-studio.example, linkedin.com/in/lea-fontaine
            Paul Exemple, paul.exemple@acme-industries.example, linkedin.com/in/paul-exemple
            www.nordlicht-studio.example - www.acme-industries.example
            """
        let merge = Self.merge(text)
        let paul = merge.grounded(AIPersonValues(
            givenName: "Paul", familyName: "Exemple", emails: ["paul.exemple@acme-industries.example"]
        ))
        let contacts = merge.multiCardContacts(paul)
        #expect(contacts.emails.map(\.value) == ["paul.exemple@acme-industries.example"])
        #expect(contacts.urls.map(\.value).allSatisfy { $0.contains("acme-industries") })
        #expect(contacts.socials.count == 1)
        #expect(contacts.socials.first?.url.contains("paul-exemple") == true)
        #expect(contacts.address == nil)
    }

    @Test("Étiquette d'e-mail : domicile pour une messagerie personnelle")
    func emailLabel() {
        #expect(AIMerge.emailLabel("paul.leroy@gmail.com") == CNLabelHome)
        #expect(AIMerge.emailLabel("paul.leroy@acme-industries.example") == CNLabelWork)
    }
}
