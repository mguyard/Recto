import AppKit
import PDFKit
import Contacts
import SwiftUI
import UniformTypeIdentifiers

/// Point central : déclenche les captures, ouvre les fiches et les fenêtres.
@MainActor
final class AppController {
    static let shared = AppController()

    let settings = AppSettings.shared
    let contacts = ContactsService.shared
    let pending = PendingCards.shared
    /// Fiches affichées à l'écran.
    var sessionWindows: [UUID: SessionWindowController] = [:]
    /// Fiches en attente dont l'analyse continue sans fenêtre (AppController+Pending).
    var parkedEngines: [UUID: AnalysisEngine] = [:]
    /// Fenêtre des fiches en attente : n'existe que le temps qu'elle est ouverte.
    var pendingWindow: PendingCardsWindowController?
    /// « Tout approuver » en cours (recherche des logos, enregistrement).
    var isApproving = false
    /// File d'analyse en pause : Apple Intelligence a limité les demandes. Minuteur de reprise,
    /// qui n'existe que pendant la pause (AppController+MCP).
    var queueResumeTimer: Timer?
    var queueBackoffStep = 0
    /// Bilan des textes d'un assistant analysés depuis que la file s'est remise en route.
    var mcpRun = MCPRun()
    /// Notification distribuée de recto-mcp, écoutée seulement quand le serveur MCP est activé.
    var mcpObserver: NSObjectProtocol?
    /// Retour au premier plan : une file en pause reprend.
    var activationObserver: NSObjectProtocol?
    /// Suppression de plusieurs fiches en cours : pas d'analyse lancée entre deux suppressions.
    var suspendQueue = false
    /// Demandes de l'assistant traitées une à la fois ; une nouvelle notification pendant le
    /// traitement le fait reprendre à la fin.
    var isHandlingRequests = false
    var requestsPending = false
    /// Captures que la file n'a pas pu réécrire (disque plein…) : ignorées jusqu'au prochain lancement.
    var queueSkipped: Set<UUID> = []
    private var settingsWindow: SettingsWindowController?
    /// Présentation : n'existe que le temps que sa fenêtre est ouverte.
    private var onboardingWindow: OnboardingWindowController?
    private var scanWindow: ScanWindowController?

    private init() {}

    func perform(_ action: HotKeyAction) {
        switch action {
        case .analyzeSelection: analyzeSelection()
        case .captureArea: captureArea()
        case .search: StatusItemController.shared?.showSearch()
        }
    }

    // MARK: Captures

    /// - Parameter previousApp: app à réactiver d'abord (quand on vient du panneau de recherche).
    func analyzeSelection(reactivating previousApp: NSRunningApplication? = nil) {
        // Texte sélectionné dans une fenêtre de Recto (signature d'exemple de la présentation) :
        // lu directement, sans interroger Recto par l'accessibilité.
        if previousApp == nil, let text = Self.selectionInRectoWindow() {
            openSession(text: text, origin: .selection(app: "Recto"))
            return
        }
        guard Permissions.accessibilityGranted else {
            Permissions.requestAccessibility()
            HUD.show(L10n.t("Allow Recto in Accessibility settings to read selections."), symbol: "hand.raised")
            openSettings(tab: .permissions)
            return
        }
        Task {
            if let previousApp {
                _ = previousApp.activate(options: [])
                try? await Task.sleep(for: .milliseconds(250))
            }
            let app = NSWorkspace.shared.frontmostApplication?.localizedName
            guard let text = await SelectionReader.readSelection(),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                HUD.show(L10n.t("No text selected"), symbol: "text.cursor")
                return
            }
            openSession(text: text, origin: .selection(app: app))
        }
    }

    private static func selectionInRectoWindow() -> String? {
        guard NSApp.isActive, let view = NSApp.keyWindow?.firstResponder as? NSTextView else { return nil }
        let range = view.selectedRange()
        guard range.length > 0 else { return nil }
        let text = (view.string as NSString).substring(with: range)
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }

    func analyzeClipboard() {
        let pasteboard = NSPasteboard.general
        if let text = pasteboard.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            openSession(text: text, origin: .clipboard)
        } else if let image = NSImage(pasteboard: pasteboard) {
            recognize(image: image, origin: .clipboard)
        } else {
            HUD.show(L10n.t("The clipboard is empty"), symbol: "doc.on.clipboard")
        }
    }

    func captureArea() {
        // Sans l'autorisation, screencapture ne produit aucune image : on le dit plutôt que
        // de ne rien faire (comme après une capture annulée par Échap).
        guard Permissions.screenRecordingGranted else {
            Permissions.requestScreenRecording()
            HUD.show(L10n.t("Allow Recto in Screen Recording settings, then quit and reopen Recto."),
                     symbol: "rectangle.dashed.badge.record", duration: 4)
            return
        }
        Task {
            guard let image = await ScreenAreaCapture.capture() else { return }
            await recognize(cgImage: image, origin: .screenCapture)
        }
    }

    func scanWithIPhone() {
        if scanWindow == nil {
            scanWindow = ScanWindowController { [weak self] image in
                self?.scanWindow?.close()
                self?.scanWindow = nil
                self?.recognize(image: image, origin: .camera)
            } onClose: { [weak self] in
                self?.scanWindow = nil
            }
        }
        scanWindow?.show()
    }

    func newEmptyCard() {
        openSession(text: "", origin: .manual)
    }

    func recognize(image: NSImage, origin: CaptureOrigin) {
        guard let cgImage = TextRecognizer.cgImage(from: image) else {
            HUD.show(L10n.t("No text found"), symbol: "text.viewfinder")
            return
        }
        Task { await recognize(cgImage: cgImage, origin: origin) }
    }

    private func recognize(cgImage: CGImage, origin: CaptureOrigin) async {
        HUD.show(L10n.t("Reading text…"), symbol: "text.viewfinder", duration: 1.2)
        let reading = (try? await TextRecognizer.read(cgImage)) ?? TextRecognizer.Reading(text: "", codes: [])
        // Code de contact (vCard, MeCard) : ses valeurs sont exactes, pas besoin d'analyse.
        for payload in reading.codes {
            guard let card = ContactCode.vCard(from: payload),
                  let imported = try? CNContactVCardSerialization.contacts(with: Data(card.utf8)), !imported.isEmpty
            else { continue }
            presentImport(imported, sourceText: card, origin: origin)
            return
        }
        // Autre code (lien vers un profil, un site) : ajouté au texte lu.
        let text = ([reading.text] + reading.codes.compactMap(ContactCode.link(from:))).joined(separator: "\n")
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HUD.show(L10n.t("No text found"), symbol: "text.viewfinder")
        } else {
            openSession(text: text, origin: origin)
        }
    }

    // MARK: Fichiers et glisser-déposer

    func open(urls: [URL]) {
        for url in urls {
            let type = UTType(filenameExtension: url.pathExtension.lowercased())
            if type?.conforms(to: .vCard) == true {
                importVCard(at: url)
            } else if type?.conforms(to: .pdf) == true {
                if let image = TextRecognizer.cgImage(fromPDF: url) {
                    Task { await recognize(cgImage: image, origin: .file(name: url.lastPathComponent)) }
                }
            } else if type?.conforms(to: .image) == true, let image = NSImage(contentsOf: url) {
                recognize(image: image, origin: .file(name: url.lastPathComponent))
            } else if let text = try? String(contentsOf: url, encoding: .utf8) {
                openSession(text: text, origin: .file(name: url.lastPathComponent))
            } else if let attributed = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
                openSession(text: attributed.string, origin: .file(name: url.lastPathComponent))
            }
        }
    }

    /// Dépôt sur l'icône de la barre des menus.
    func handleDrop(_ pasteboard: NSPasteboard) -> Bool {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            open(urls: urls)
            return true
        }
        if let image = NSImage(pasteboard: pasteboard), pasteboard.string(forType: .string) == nil {
            recognize(image: image, origin: .file(name: L10n.t("Drag and drop")))
            return true
        }
        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            openSession(text: text, origin: .file(name: L10n.t("Drag and drop")))
            return true
        }
        return false
    }

    private func importVCard(at url: URL) {
        importVCard(data: (try? Data(contentsOf: url)) ?? Data(), origin: .vCard)
    }

    private func importVCard(data: Data, origin: CaptureOrigin) {
        guard let imported = try? CNContactVCardSerialization.contacts(with: data), !imported.isEmpty else {
            HUD.show(L10n.t("This vCard could not be read"), symbol: "exclamationmark.triangle")
            return
        }
        presentImport(imported, sourceText: String(data: data, encoding: .utf8) ?? "", origin: origin)
    }

    /// Fichier reçu sans chemin (action Raccourcis) : même traitement qu'un fichier déposé.
    func open(data: Data, type: UTType?, origin: CaptureOrigin) {
        if type?.conforms(to: .vCard) == true {
            importVCard(data: data, origin: origin)
        } else if type?.conforms(to: .pdf) == true {
            guard let document = PDFDocument(data: data), let image = TextRecognizer.cgImage(fromPDF: document) else {
                HUD.show(L10n.t("No text found"), symbol: "text.viewfinder")
                return
            }
            Task { await recognize(cgImage: image, origin: origin) }
        } else if let image = NSImage(data: data), type.map({ $0.conforms(to: .image) }) ?? true {
            recognize(image: image, origin: origin)
        } else if let text = String(data: data, encoding: .utf8) {
            openSession(text: text, origin: origin)
        } else {
            HUD.show(L10n.t("No text found"), symbol: "text.viewfinder")
        }
    }

    /// Fiches toutes faites (fichier vCard, code QR de contact) : mise en forme, sans analyse.
    private func presentImport(_ imported: [CNContact], sourceText: String, origin: CaptureOrigin) {
        if reopenIfAlreadyOpen(sourceText: sourceText) { return }
        let session = CaptureSession(sourceText: sourceText, origin: origin)
        let engine = AnalysisEngine(session: session)
        engine.startImport(imported)
        present(session, engine: engine)
    }

    // MARK: Fiches

    func openSession(text: String, origin: CaptureOrigin) {
        if reopenIfAlreadyOpen(sourceText: text) { return }
        let session = CaptureSession(sourceText: text, origin: origin)
        let engine = AnalysisEngine(session: session)
        if text.isEmpty {
            let card = CardModel()
            card.accountID = contacts.resolvedDefaultAccountID(preferred: settings.defaultContainerID)
            card.groupID = settings.defaultGroups[card.accountID]
            session.cards = [card]
            session.selectedID = card.id
        } else {
            engine.start()
        }
        present(session, engine: engine)
    }

    /// Le même texte est déjà ouvert (à l'écran ou en attente) et pas encore enregistré :
    /// on ramène cette fiche plutôt que d'en ouvrir une seconde.
    private func reopenIfAlreadyOpen(sourceText: String) -> Bool {
        let text = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        let open = sessionWindows.values.first {
            !$0.session.didSave && $0.session.sourceText.trimmingCharacters(in: .whitespacesAndNewlines) == text
        }
        guard let id = open?.session.id ?? pending.matching(text: text) else { return false }
        reopen(id)
        HUD.show(L10n.t("This card is already open"), symbol: "rectangle.on.rectangle")
        return true
    }

    func present(_ session: CaptureSession, engine: AnalysisEngine) {
        let controller = SessionWindowController(session: session, engine: engine) { [weak self] id, reason in
            self?.sessionWindowClosed(id, reason: reason)
        }
        // Fiche à l'écran : ni notification de fin d'analyse, ni écriture dans la file ; une limite
        // d'Apple Intelligence y est un échec ordinaire (« Réessayer »).
        engine.onAIFinished = nil
        engine.onRateLimited = nil
        sessionWindows[session.id] = controller
        if pending.contains(session.id) { pending.markOpen(session.id) }
        controller.show(cascadeIndex: sessionWindows.count - 1)
        if !contacts.isAuthorized && contacts.status == .notDetermined {
            Task { await contacts.requestAccess() }
        }
    }

    // MARK: Enregistrement

    /// Ce que donne l'enregistrement d'une ou plusieurs captures.
    struct SaveOutcome {
        /// Identifiants Contacts des fiches enregistrées.
        var saved: [String] = []
        var failures: [String] = []
        var undoEntries: [SaveRecord.Entry] = []
        /// Valeurs que Contacts n'accepte pas (messageries inconnues…).
        var skipped: [String] = []
        /// Nettoyage des doublons : autres fiches des personnes enregistrées, à supprimer.
        var removals: [Removal] = []
        /// Fiches supprimées (« fiche iCloud de Paul Testeur »), et celles qui n'ont pas pu l'être.
        var removed: [String] = []
        var removalFailures: [String] = []
    }

    func save(_ session: CaptureSession, openAfter: Bool) {
        guard contacts.isAuthorized else {
            Task {
                if await contacts.requestAccess() {
                    save(session, openAfter: openAfter)
                } else {
                    session.errorMessage = L10n.t("Recto needs access to your contacts. Allow it in System Settings › Privacy & Security › Contacts.")
                }
            }
            return
        }
        session.isSaving = true
        session.errorMessage = nil
        var outcome = SaveOutcome()
        saveCards(of: session, into: &outcome, cleanup: true)
        session.isSaving = false
        // Les autres fiches ne sont supprimées qu'une fois tout enregistré.
        if outcome.failures.isEmpty && !outcome.removals.isEmpty {
            removeOtherCards(outcome.removals, into: &outcome)
        }
        // Le dernier enregistrement remplace le précédent : seul lui reste annulable.
        if !outcome.undoEntries.isEmpty { SaveHistory.shared.record(SaveRecord(entries: outcome.undoEntries)) }

        if outcome.failures.isEmpty {
            session.didSave = true
            // Fiche de la file : retirée tout de suite, sans attendre la fermeture de la fenêtre.
            pending.remove(session.id, saved: session)
            if openAfter, let first = outcome.saved.first { contacts.openInContacts(first) }
            var message = outcome.saved.count > 1 ? L10n.f("%lld contacts saved", outcome.saved.count) : L10n.t("Contact saved")
            if !outcome.skipped.isEmpty {
                message += "\n" + L10n.f("Not supported by Contacts, not added: %@", outcome.skipped.joined(separator: ", "))
            }
            message += cleanupSummary(outcome)
            let undo = outcome.undoEntries.isEmpty ? nil : HUD.Action(title: L10n.t("Undo")) { [weak self] in self?.undoLastSave() }
            HUD.show(message, symbol: "checkmark.circle.fill", duration: outcome.skipped.isEmpty ? (undo == nil ? 1.8 : 6) : 8, action: undo)
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                sessionWindows[session.id]?.close()
            }
        } else {
            session.errorMessage = outcome.failures.joined(separator: "\n")
        }
    }

    /// Enregistre dans Contacts les fiches incluses d'une capture.
    /// - Parameter cleanup: enregistrement fait dans la fiche : la vue réunie s'applique et les
    ///   autres fiches de la personne sont notées pour suppression (réglage de nettoyage). Jamais
    ///   pour « Tout approuver », l'assistant ou Raccourcis.
    func saveCards(of session: CaptureSession, into outcome: inout SaveOutcome, cleanup: Bool = false) {
        let originLabel: String? = settings.addOriginDate
            ? (session.origin.sourceName.map { L10n.f("Added from %@", $0) } ?? L10n.t("Added with Recto"))
            : nil

        for card in session.includedCards {
            // Numéros saisis à la main : même mise en forme que ceux de l'analyse.
            for index in card.draft.phones.indices where card.draft.phones[index].original == nil {
                card.draft.phones[index].original = card.draft.phones[index].value
            }
            PhoneNormalizer.shared.apply(to: card.draft, international: settings.internationalPhones, fallbackRegion: settings.defaultRegion)

            let target: ContactsService.Target
            if card.saveMode == .update, let duplicate = card.duplicate {
                // La fiche réelle choisie : le contact réuni n'est pas modifiable par l'app Contacts.
                target = .update(identifier: card.updateTarget?.identifier ?? duplicate.identifier)
            } else {
                let supportsGroups = contacts.account(withID: card.accountID)?.supportsGroups ?? false
                target = .create(accountID: card.accountID, groupID: supportsGroups ? card.groupID : nil)
            }
            var options = ContactsService.SaveOptions()
            options.excludedFields = card.excludedFields
            options.excludedEntries = card.excludedEntries
            if card.saveMode == .update, let existing = card.existingContact {
                let changes = MergePlanner.changes(from: card.draft, to: existing)
                options.replacements = MergePlanner.replacements(for: changes, choices: card.mergeChoices)
            }
            options.originLabel = card.saveMode == .create ? originLabel : nil
            options.imageData = card.appliesLogo ? card.logoData : nil
            options.replacesImage = card.replacePhoto && card.existingPhoto != nil
            let removals = cleanup ? card.cardsToRemove : []
            // Fiches de la personne modifiées dans Contacts depuis leur lecture : la fiche réunie
            // ne correspond plus, rien n'est écrit ni supprimé avant une nouvelle relecture.
            if !removals.isEmpty && personCardsChanged(card) {
                card.duplicate = contacts.findDuplicate(for: card.draft)
                outcome.failures.append(L10n.f("%@: a card of this person changed in Contacts. Check the combined card again.", card.title))
                continue
            }
            if !removals.isEmpty {
                let unified = unifiedContact(of: card)
                options.unified = unified
                // La photo d'une des fiches de la personne passe avant le logo, sauf demande.
                if ContactsService.photoData(of: unified) != nil && !card.replacePhoto { options.imageData = nil }
            }
            // Fiche existante telle qu'elle est avant l'enregistrement, pour pouvoir l'annuler.
            let updatedID: String? = if case .update(let identifier) = target { identifier } else { nil }
            let before = updatedID.flatMap(contacts.snapshot)
            do {
                let result = try contacts.save(card.draft, to: target, options: options)
                let id = result.identifier
                outcome.skipped += result.skipped.filter { !$0.isEmpty }
                card.savedIdentifier = id
                outcome.saved.append(id)
                if !removals.isEmpty {
                    // Valeurs que l'app Contacts n'a pas pu écrire : elles ne vivent plus que dans les
                    // autres fiches, gardées pour ne rien perdre.
                    if result.skipped.isEmpty {
                        outcome.removals.append(Removal(name: card.title, cards: removals))
                    } else {
                        outcome.removalFailures.append(L10n.f("%@: other cards kept, Contacts couldn't write every value", card.title))
                    }
                }
                // La recherche liste les contacts unifiés : une fiche liée mise à jour y figure sous
                // l'identifiant du contact qui la réunit à ses autres fiches (sauf si elles sont supprimées).
                settings.rememberContact(updatedID != nil && removals.isEmpty ? (card.duplicate?.identifier ?? id) : id)
                // Sans état « avant » d'une fiche mise à jour, l'annulation la supprimerait : pas d'annulation.
                if let after = contacts.snapshot(id), updatedID == nil || before != nil {
                    outcome.undoEntries.append(SaveRecord.Entry(identifier: id, name: card.title, before: before, after: after))
                }
            } catch {
                outcome.failures.append("\(card.title) : \(error.localizedDescription)")
            }
        }
        // Capture à plusieurs personnes : une fiche enregistrée pour l'une n'est jamais supprimée
        // comme doublon d'une autre.
        let kept = Set(outcome.saved).union(session.includedCards.compactMap { $0.saveMode == .update ? $0.updateTarget?.identifier : nil })
        outcome.removals = outcome.removals.compactMap { removal in
            let cards = removal.cards.filter { !kept.contains($0.identifier) }
            return cards.isEmpty ? nil : Removal(name: removal.name, cards: cards)
        }
    }

    // MARK: Fenêtres

    /// Annule le dernier enregistrement : contacts créés supprimés, fiches mises à jour
    /// rendues à leur état d'avant. Une fiche modifiée depuis dans Contacts n'est pas touchée.
    func undoLastSave() {
        guard let record = SaveHistory.shared.last else { return }
        SaveHistory.shared.clear()
        var modified: [String] = []
        var failed = false
        for entry in record.entries {
            switch contacts.undo(entry) {
            case .undone:
                if entry.before == nil { settings.forgetContact(entry.identifier) }
            case .modifiedSince:
                modified.append(entry.name)
            case .failed:
                failed = true
            }
        }
        if failed {
            HUD.show(L10n.t("The save could not be undone"), symbol: "exclamationmark.triangle")
        } else if !modified.isEmpty {
            HUD.show(L10n.f("Not undone: %@ was changed in Contacts since", modified.joined(separator: ", ")),
                     symbol: "exclamationmark.triangle", duration: 4)
        } else {
            HUD.show(L10n.t("Save undone"), symbol: "arrow.uturn.backward.circle.fill")
        }
    }

    func openSettings(tab: SettingsTab = .general) {
        if settingsWindow == nil {
            let controller = SettingsWindowController()
            // La fenêtre et sa vue sont libérées à la fermeture.
            controller.onClose = { [weak self] in
                DispatchQueue.main.async { self?.settingsWindow = nil }
            }
            settingsWindow = controller
        }
        settingsWindow?.show(tab: tab)
    }

    /// Présentation de Recto (premier lancement, ou Réglages › Général). Le contrôleur est
    /// créé ici et libéré à la fermeture : en dehors de ces moments, rien n'en reste en mémoire.
    /// `page` : page de départ, quand la présentation reprend après une relance.
    func openOnboarding(at page: OnboardingModel.Page = .welcome) {
        if onboardingWindow == nil {
            let controller = OnboardingWindowController(startPage: page)
            controller.onClose = { [weak self] in
                DispatchQueue.main.async {
                    self?.onboardingWindow = nil
                    // La page des numéros a pu charger les métadonnées téléphoniques.
                    self?.releaseResourcesIfIdle()
                }
            }
            onboardingWindow = controller
        }
        onboardingWindow?.show()
    }

    /// Plus aucune fiche ouverte ni analysée : on libère ce qui n'a servi qu'à l'analyse.
    func releaseResourcesIfIdle() {
        guard sessionWindows.isEmpty, parkedEngines.isEmpty else { return }
        PhoneNormalizer.shared.releaseResources()
        Task { await LogoFetcher.shared.releaseResources() }
    }

    /// Rend la main à l'app précédente quand plus aucune fenêtre n'est ouverte.
    /// Une fenêtre s'ouvre (fiche, réglages, numérisation) : le temps qu'elle reste ouverte,
    /// Recto devient une app ordinaire, visible dans ⌘Tab et le Dock, et passe au premier plan.
    func bringToFront(_ window: NSWindow) {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // macOS peut refuser l'activation (activation coopérative) : la fenêtre passe quand même devant.
        window.orderFrontRegardless()
    }

    func windowDidClose() {
        DispatchQueue.main.async {
            let visible = NSApp.windows.contains { window in
                window.isVisible && window.canBecomeKey
                    && !window.className.contains("StatusBar") && !window.className.contains("Popover")
            }
            if !visible {
                // Plus aucune fenêtre : retour à la seule icône de la barre des menus.
                NSApp.setActivationPolicy(.accessory)
                NSApp.hide(nil)
            }
        }
    }
}
