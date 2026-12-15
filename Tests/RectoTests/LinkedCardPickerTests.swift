import Testing
@testable import Recto

// Fiches liées d'une même personne dans plusieurs comptes : laquelle Recto complète.
@Suite("Choix de la fiche liée à compléter")
struct LinkedCardPickerTests {
    typealias Candidate = LinkedCardPicker.Candidate

    static let icloud = "icloud:ABAccount"
    static let exchange = "exchange:ABAccount"
    static let google = "google:ABAccount"

    @Test("Aucune fiche : aucun choix")
    func empty() {
        #expect(LinkedCardPicker.pick([], preferredAccount: Self.exchange) == nil)
    }

    @Test("Une seule fiche : elle, même sans la valeur reconnue")
    func single() {
        let cards = [Candidate(accountID: Self.icloud, isExchange: false, containsMatch: false)]
        #expect(LinkedCardPicker.pick(cards, preferredAccount: Self.exchange) == 0)
    }

    @Test("La fiche qui contient la valeur reconnue l'emporte sur le compte des réglages")
    func matchWins() {
        let cards = [
            Candidate(accountID: Self.icloud, isExchange: false, containsMatch: false),
            Candidate(accountID: Self.exchange, isExchange: true, containsMatch: true)
        ]
        #expect(LinkedCardPicker.pick(cards, preferredAccount: Self.icloud) == 1)
    }

    @Test("Plusieurs fiches contiennent la valeur : celle du compte de la fiche dans Recto")
    func tieGoesToPreferredAccount() {
        let cards = [
            Candidate(accountID: Self.icloud, isExchange: false, containsMatch: true),
            Candidate(accountID: Self.exchange, isExchange: true, containsMatch: true)
        ]
        #expect(LinkedCardPicker.pick(cards, preferredAccount: Self.exchange) == 1)
        #expect(LinkedCardPicker.pick(cards, preferredAccount: Self.icloud) == 0)
    }

    @Test("Égalité sans fiche dans le compte de Recto : la première modifiable sans l'app Contacts")
    func tieWithoutPreferredAccount() {
        let cards = [
            Candidate(accountID: Self.exchange, isExchange: true, containsMatch: true),
            Candidate(accountID: Self.icloud, isExchange: false, containsMatch: true)
        ]
        #expect(LinkedCardPicker.pick(cards, preferredAccount: Self.google) == 1)
        #expect(LinkedCardPicker.pick(cards, preferredAccount: "") == 1)
    }

    @Test("Le compte des réglages ne compte qu'entre fiches qui contiennent la valeur")
    func preferredAccountOnlyAmongMatches() {
        let cards = [
            Candidate(accountID: Self.exchange, isExchange: true, containsMatch: false),
            Candidate(accountID: Self.icloud, isExchange: false, containsMatch: true),
            Candidate(accountID: Self.google, isExchange: false, containsMatch: true)
        ]
        #expect(LinkedCardPicker.pick(cards, preferredAccount: Self.exchange) == 1)
    }

    @Test("Aucune fiche ne contient la valeur : mêmes règles sur toutes les fiches")
    func noMatch() {
        let cards = [
            Candidate(accountID: Self.exchange, isExchange: true, containsMatch: false),
            Candidate(accountID: Self.icloud, isExchange: false, containsMatch: false)
        ]
        #expect(LinkedCardPicker.pick(cards, preferredAccount: Self.exchange) == 0)
        #expect(LinkedCardPicker.pick(cards, preferredAccount: "") == 1)
    }

    @Test("Que des fiches Exchange, sans compte préféré : la première")
    func onlyExchange() {
        let cards = [
            Candidate(accountID: "a", isExchange: true, containsMatch: true),
            Candidate(accountID: "b", isExchange: true, containsMatch: true)
        ]
        #expect(LinkedCardPicker.pick(cards, preferredAccount: "") == 0)
    }
}
