import Contacts
import Observation
import SwiftUI

// Contacts de la recherche rapide : chargés à l'ouverture du panneau, rechargés quand la base
// Contacts change pendant qu'il est ouvert, libérés à sa fermeture.

/// Contact allégé pour la recherche rapide.
struct SearchEntry: Identifiable {
    let id: String
    let name: String
    let organization: String
    let jobTitle: String
    let emails: [String]
    let phones: [String]
    let searchKey: String

    var initials: String {
        let words = name.split(separator: " ")
        return words.prefix(2).compactMap { $0.first.map { String($0).uppercased() } }.joined()
    }

    var subtitle: String {
        [jobTitle, organization].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Charge les contacts en arrière-plan et filtre au fil de la frappe.
@MainActor
@Observable
final class ContactSearchModel {
    var query = ""
    private(set) var results: [SearchEntry] = []
    var selectedIndex = 0
    private(set) var isLoading = false
    /// Données d'exemple (aperçus Xcode) : pas besoin de l'accès à Contacts.
    private(set) var isSample = false
    private var all: [SearchEntry] = []
    @ObservationIgnored private var storeObserver: NSObjectProtocol?

    /// Charge les contacts à l'ouverture du panneau (quelques dizaines de ms).
    func prepare() {
        selectedIndex = 0
        SaveHistory.shared.dropIfDeleted()
        reload()
        // Panneau ouvert seulement : un enregistrement annulé depuis le panneau, ou une fiche
        // modifiée ailleurs, s'y reflète aussitôt (sinon la liste garde une fiche supprimée).
        if storeObserver == nil {
            storeObserver = NotificationCenter.default.addObserver(
                forName: .CNContactStoreDidChange, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.reload() }
            }
        }
    }

    private func reload() {
        guard ContactsService.shared.isAuthorized else {
            all = []
            filter()
            return
        }
        isLoading = true
        Task {
            let entries = await Task.detached(priority: .userInitiated) { Self.loadAll() }.value
            // Panneau refermé entre-temps : rien à garder en mémoire.
            guard self.storeObserver != nil else { return }
            self.all = entries
            self.isLoading = false
            self.filter()
        }
    }

    nonisolated private static func loadAll() -> [SearchEntry] {
        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [
            CNContactIdentifierKey, CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey,
            CNContactJobTitleKey, CNContactEmailAddressesKey, CNContactPhoneNumbersKey, CNContactNicknameKey
        ].map { $0 as CNKeyDescriptor } + [CNContactFormatter.descriptorForRequiredKeys(for: .fullName)]
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = .userDefault
        var entries: [SearchEntry] = []
        try? store.enumerateContacts(with: request) { contact, _ in
            let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
            let display = name.isEmpty ? contact.organizationName : name
            guard !display.isEmpty else { return }
            let emails = contact.emailAddresses.map { $0.value as String }
            let phones = contact.phoneNumbers.map { $0.value.stringValue }
            let key = TextTools.normalizeForMatch(
                [display, contact.nickname, contact.organizationName, contact.jobTitle, emails.joined(separator: " ")].joined(separator: " ")
            ) + " " + phones.map(TextTools.digits).joined(separator: " ")
            entries.append(SearchEntry(
                id: contact.identifier, name: display, organization: name.isEmpty ? "" : contact.organizationName,
                jobTitle: contact.jobTitle, emails: emails, phones: phones, searchKey: key
            ))
        }
        return entries
    }

    /// Vide tout à la fermeture du panneau.
    func release() {
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
        storeObserver = nil
        query = ""
        all = []
        results = []
        selectedIndex = 0
    }

    func filter() {
        let tokens = TextTools.normalizeForMatch(query).split(separator: " ").map(String.init)
        if tokens.isEmpty {
            let recent = AppSettings.shared.recentContactIDs
            results = recent.compactMap { id in all.first { $0.id == id } }
        } else {
            let digits = TextTools.digits(query)
            results = Array(all.lazy.filter { entry in
                tokens.allSatisfy { entry.searchKey.contains($0) } || (digits.count >= 4 && entry.searchKey.contains(digits))
            }.prefix(40))
        }
        selectedIndex = min(selectedIndex, max(results.count - 1, 0))
    }
}

#if DEBUG
extension ContactSearchModel {
    /// Remplit la recherche avec des contacts d'exemple (aperçus Xcode uniquement).
    func useSamples(_ samples: [(name: String, job: String, company: String, email: String, phone: String)], query: String) {
        isSample = true
        all = samples.enumerated().map { index, sample in
            SearchEntry(
                id: "sample-\(index)", name: sample.name, organization: sample.company, jobTitle: sample.job,
                emails: [sample.email], phones: [sample.phone],
                searchKey: TextTools.normalizeForMatch([sample.name, sample.company, sample.job, sample.email].joined(separator: " "))
                    + " " + TextTools.digits(sample.phone)
            )
        }
        self.query = query
        filter()
    }
}
#endif
