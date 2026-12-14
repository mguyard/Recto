import AppKit
import RectoExchange

// File des fiches en attente : mise en attente (bouton jaune, ⌘M), réouverture, rejet,
// analyse qui continue sans fenêtre, reprise au lancement, approbation en lot.
//
// Une fiche en attente n'a pas de fenêtre : elle vit dans son fichier (PendingCards). Si son
// analyse Apple Intelligence n'est pas finie, seul son moteur reste en mémoire le temps de la
// terminer (`parkedEngines`), puis la fiche est réécrite et le moteur libéré.
extension AppController {

    // MARK: Mise en attente

    /// Bouton jaune ou ⌘M : la fiche est écrite dans la file et sa fenêtre libérée.
    func sendToBackground(_ session: CaptureSession) {
        guard let controller = sessionWindows[session.id] else { return }
        guard pending.store(session) else {
            HUD.show(L10n.t("This card could not be kept for later"), symbol: "exclamationmark.triangle")
            return
        }
        CardNotifications.shared.requestAuthorization()
        if session.isAnalyzing { park(controller.engine) }
        controller.park()
        HUD.show(
            session.isAnalyzing ? L10n.t("Analysis continues in the background") : L10n.t("Card kept in the menu bar"),
            symbol: "menubar.arrow.up.rectangle"
        )
    }

    /// Fenêtre de fiche fermée. Mise en attente : la fiche reste dans la file. Enregistrée,
    /// annulée ou fermée (bouton rouge) : elle la quitte.
    func sessionWindowClosed(_ id: UUID, reason: SessionWindowController.CloseReason) {
        sessionWindows[id] = nil
        pending.markClosed(id)
        if reason == .closed && !pending.isTerminating {
            pending.remove(id)
            CardNotifications.shared.remove(for: id)
        }
        releaseResourcesIfIdle()
    }

    /// Analyse qui continue sans fenêtre ; la fiche est réécrite dans la file à la fin.
    private func park(_ engine: AnalysisEngine) {
        let id = engine.session.id
        engine.isHeadless = true
        engine.onAIFinished = { [weak self] in self?.parkedAnalysisFinished(id) }
        parkedEngines[id] = engine
    }

    private func parkedAnalysisFinished(_ id: UUID) {
        guard let engine = parkedEngines.removeValue(forKey: id) else { return }
        engine.onAIFinished = nil
        if pending.store(engine.session) {
            CardNotifications.shared.notifyFinished(engine.session)
        } else {
            HUD.show(L10n.t("This card could not be kept for later"), symbol: "exclamationmark.triangle")
        }
        resumeNextInterruptedAnalysis()
        releaseResourcesIfIdle()
    }

    /// Capture relue depuis son fichier, avec son moteur : doublons revérifiés, analyse
    /// interrompue relancée. `headless` : sans fenêtre (pas de logo).
    private func restore(_ capture: PendingCapture, headless: Bool) -> AnalysisEngine {
        let (session, previous) = CaptureSession.restoring(capture)
        let engine = AnalysisEngine(session: session)
        engine.isHeadless = headless
        engine.restore(previousDuplicates: previous)
        return engine
    }

    // MARK: Réouverture, rejet, nouvelle analyse

    /// Panneau, fenêtre des fiches en attente ou notification : la fiche s'ouvre telle
    /// qu'elle a été mise en attente, sans nouvelle analyse.
    func reopen(_ id: UUID) {
        CardNotifications.shared.remove(for: id)
        if let controller = sessionWindows[id] {
            controller.reveal()
        } else if let engine = parkedEngines.removeValue(forKey: id) {
            // Analyse encore en cours : elle continue dans la fenêtre.
            engine.isHeadless = false
            engine.fetchLogos()
            present(engine.session, engine: engine)
            resumeNextInterruptedAnalysis()
        } else if let capture = pending.capture(for: id) {
            let engine = restore(capture, headless: false)
            present(engine.session, engine: engine)
        } else {
            // Fichier supprimé ou illisible depuis le lancement : la fiche quitte la liste,
            // mais un fichier encore présent n'est jamais effacé (version plus récente du format…).
            pending.forget(id)
            HUD.show(L10n.t("This card is no longer available"), symbol: "exclamationmark.triangle")
        }
    }

    /// Rejette une fiche (✕ du panneau, fenêtre des fiches en attente), comme « Annuler » dans sa fenêtre.
    func discard(_ id: UUID) {
        if let controller = sessionWindows[id] {
            controller.close()
            return
        }
        if let engine = parkedEngines.removeValue(forKey: id) {
            engine.onAIFinished = nil
            engine.cancel()
        }
        pending.remove(id)
        CardNotifications.shared.remove(for: id)
        resumeNextInterruptedAnalysis()
        releaseResourcesIfIdle()
    }

    func discard(_ ids: some Sequence<UUID>) {
        ids.forEach { discard($0) }
    }

    /// Relance Apple Intelligence après un échec, fiche ouverte ou non.
    func retryAI(_ id: UUID) {
        if let controller = sessionWindows[id] {
            controller.engine.retryAI()
            return
        }
        guard parkedEngines[id] == nil, let capture = pending.capture(for: id) else { return }
        let engine = restore(capture, headless: true)
        engine.retryAI()
        // IA de nouveau indisponible : le nouvel état est quand même écrit.
        pending.store(engine.session)
        if engine.session.isAnalyzing {
            park(engine)
        } else {
            releaseResourcesIfIdle()
        }
    }

    // MARK: Lancement et arrêt de Recto

    /// Au lancement : relit la file et relance une à une les analyses interrompues par
    /// l'arrêt de Recto (une seule à la fois : le délai de chacune ne court que pendant
    /// sa propre analyse).
    func loadPendingCards() {
        interruptedIDs = pending.load().map(\.id)
        resumeNextInterruptedAnalysis()
    }

    /// Relance l'analyse interrompue suivante, si aucune autre ne tourne sans fenêtre.
    private func resumeNextInterruptedAnalysis() {
        guard parkedEngines.isEmpty else { return }
        while !interruptedIDs.isEmpty {
            let id = interruptedIDs.removeFirst()
            // Rouverte ou rejetée entre-temps : déjà prise en charge.
            guard sessionWindows[id] == nil, let capture = pending.capture(for: id) else { continue }
            let engine = restore(capture, headless: true)
            if engine.session.isAnalyzing {
                park(engine)
                return
            }
            // Apple Intelligence désactivée ou indisponible entre-temps : la fiche est prête.
            pending.store(engine.session)
        }
    }

    /// Arrêt de Recto : l'état actuel des fiches de la file (ouvertes ou en analyse) est écrit,
    /// et les fenêtres qui se ferment n'en retirent rien.
    func prepareForTermination() {
        pending.isTerminating = true
        for controller in sessionWindows.values where pending.contains(controller.session.id) && !controller.session.didSave {
            pending.store(controller.session)
        }
        for engine in parkedEngines.values {
            pending.store(engine.session)
        }
    }

    // MARK: Approbation en lot

    /// « Tout approuver (sans doublon) » ou « Approuver la sélection » : enregistre d'un coup les
    /// fiches prêtes dont personne n'est déjà dans Contacts, ou dont l'utilisateur a tranché le
    /// doublon. Un seul enregistrement, annulable en une fois. Les autres restent en attente.
    /// - Parameter ids: fiches sélectionnées ; `nil` pour toutes les fiches de la file.
    func approveReadyCards(among ids: Set<UUID>? = nil) {
        guard !isApproving else { return }
        guard contacts.isAuthorized else {
            Task {
                if await contacts.requestAccess() {
                    approveReadyCards(among: ids)
                } else {
                    HUD.show(L10n.t("Recto needs access to your contacts. Allow it in System Settings › Privacy & Security › Contacts."),
                             symbol: "person.crop.circle.badge.exclamationmark", duration: 4)
                }
            }
            return
        }
        var approved: [CaptureSession] = []
        var toReview = 0
        for summary in pending.waiting where summary.state == .ready && ids?.contains(summary.id) != false {
            guard let capture = pending.capture(for: summary.id) else { continue }
            let session = CaptureSession.restoring(capture).session
            if isApprovable(session) {
                approved.append(session)
            } else {
                toReview += 1
            }
        }
        guard !approved.isEmpty else {
            HUD.show(toReview > 0 ? L10n.t("Every ready card needs a review in Recto") : L10n.t("No card is ready to approve"),
                     symbol: "tray", duration: 3)
            return
        }

        isApproving = true
        Task {
            // Logo de l'entreprise, comme à l'enregistrement depuis la fiche (option des réglages).
            await fetchLogos(for: approved)
            var outcome = SaveOutcome()
            for session in approved {
                // Rouverte ou rejetée pendant la recherche des logos : laissée à l'utilisateur.
                guard sessionWindows[session.id] == nil, pending.contains(session.id) else { continue }
                let failuresBefore = outcome.failures.count
                saveCards(of: session, into: &outcome)
                if outcome.failures.count == failuresBefore {
                    pending.remove(session.id)
                } else {
                    // Échec partiel : les personnes déjà enregistrées sont décochées, pour ne pas
                    // être créées une seconde fois ; les autres restent en attente.
                    for card in session.cards where card.savedIdentifier != nil { card.included = false }
                    pending.store(session)
                }
                CardNotifications.shared.remove(for: session.id)
            }
            if !outcome.undoEntries.isEmpty { SaveHistory.shared.record(SaveRecord(entries: outcome.undoEntries)) }
            isApproving = false
            releaseResourcesIfIdle()
            showApprovalResult(outcome, toReview: toReview)
        }
    }

    /// Doublons revérifiés juste avant d'enregistrer : Contacts a pu changer depuis l'analyse.
    private func isApprovable(_ session: CaptureSession) -> Bool {
        let cards = session.includedCards
        guard !cards.isEmpty else { return false }
        return cards.allSatisfy { card in
            card.duplicate = contacts.findDuplicate(for: card.draft)
            let verdict = ApprovalCheck.verdict(
                currentDuplicateID: card.duplicate?.identifier,
                currentFingerprint: card.duplicate.map { ContactFingerprint.of($0.contact) },
                decision: card.duplicateDecision,
                saveMode: card.saveMode
            )
            return verdict == .approvable
        }
    }

    /// Fiches relues depuis la file : leur logo n'est pas conservé, il est recherché ici.
    private func fetchLogos(for sessions: [CaptureSession]) async {
        guard settings.fetchLogos else { return }
        for card in sessions.flatMap(\.includedCards) where card.useLogo || card.replacePhoto {
            guard let domain = LogoFetcher.domain(emails: card.draft.emails.map(\.value)) else { continue }
            card.logoData = await LogoFetcher.shared.logo(for: domain)
        }
    }

    private func showApprovalResult(_ outcome: SaveOutcome, toReview: Int) {
        var lines: [String] = []
        if !outcome.saved.isEmpty {
            lines.append(outcome.saved.count > 1 ? L10n.f("%lld contacts saved", outcome.saved.count) : L10n.t("Contact saved"))
        }
        if toReview > 0 {
            lines.append(toReview > 1 ? L10n.f("%lld cards to review in Recto", toReview) : L10n.t("1 card to review in Recto"))
        }
        if !outcome.skipped.isEmpty {
            lines.append(L10n.f("Not supported by Contacts, not added: %@", outcome.skipped.joined(separator: ", ")))
        }
        if !outcome.failures.isEmpty {
            lines.append(L10n.f("Not saved: %@", outcome.failures.joined(separator: ", ")))
        }
        let undo = outcome.undoEntries.isEmpty ? nil : HUD.Action(title: L10n.t("Undo")) { [weak self] in self?.undoLastSave() }
        let symbol = outcome.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle"
        HUD.show(lines.joined(separator: "\n"), symbol: symbol, duration: undo == nil ? 4 : 8, action: undo)
    }

    // MARK: Fenêtre des fiches en attente

    func openPendingCards() {
        if pendingWindow == nil {
            let controller = PendingCardsWindowController()
            // La fenêtre et sa vue sont libérées à la fermeture.
            controller.onClose = { [weak self] in
                DispatchQueue.main.async { self?.pendingWindow = nil }
            }
            pendingWindow = controller
        }
        pendingWindow?.show()
    }
}
