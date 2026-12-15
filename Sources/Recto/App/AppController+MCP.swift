import AppKit
import RectoExchange

/// Bilan des textes d'un assistant analysés depuis que la file s'est remise en route :
/// une seule notification à la fin, et un seul enregistrement annulable pour l'approbation automatique.
struct MCPRun {
    var ready = 0
    var saved = 0
    var keptForReview = 0
    var outcome = AppController.SaveOutcome()

    var isEmpty: Bool { ready == 0 && saved == 0 && keptForReview == 0 }
}

// Serveur MCP, côté Recto. recto-mcp (lancé par l'assistant) dépose des textes et des demandes
// dans la file puis réveille Recto par une notification distribuée ; Recto analyse, répond et
// enregistre. Aucun port ouvert : tout passe par les fichiers de `Queue/` (RectoExchange).
extension AppController {
    var queuePaths: QueuePaths {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return QueuePaths(bundleIdentifier: Bundle.main.bundleIdentifier ?? "com.mguyard.recto", applicationSupport: support)
    }

    // MARK: Activation

    /// Au lancement : état du serveur MCP, et reprise d'une file en pause au retour au premier plan.
    func startMCP() {
        if activationObserver == nil {
            activationObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { _ in
                Task { @MainActor in AppController.shared.resumeQueueIfPaused() }
            }
        }
        updateMCPState()
    }

    /// Réglage « Activer le serveur MCP » : témoin lu par recto-mcp, et écoute de sa notification.
    /// Désactivé : rien n'est écouté, et les textes déjà reçus attendent dans l'inbox.
    func updateMCPState() {
        let paths = queuePaths
        if settings.mcpEnabled {
            try? QueueFiles.write(["enabled": true], to: paths.mcpEnabledMarker)
            if mcpObserver == nil {
                mcpObserver = DistributedNotificationCenter.default().addObserver(
                    forName: Notification.Name(paths.changeNotification), object: nil, queue: .main
                ) { _ in
                    Task { @MainActor in AppController.shared.processQueueFolders() }
                }
            }
            processQueueFolders()
        } else {
            QueueFiles.delete(paths.mcpEnabledMarker)
            if let mcpObserver { DistributedNotificationCenter.default().removeObserver(mcpObserver) }
            mcpObserver = nil
        }
    }

    /// Nouveautés déposées par recto-mcp : textes à analyser, demandes d'approbation ou de rejet.
    func processQueueFolders() {
        let paths = queuePaths
        QueueFiles.purgeTraces(in: paths.done)
        QueueFiles.purgeResults(in: paths.results)
        guard settings.mcpEnabled else { return }
        ingestInbox(paths)
        Task { await handleRequests(paths) }
        analyzeNextInQueue()
    }

    /// Chaque texte reçu devient une capture « en file », dans l'ordre d'envoi. La capture porte
    /// l'identifiant de la demande : un lot relu après un arrêt ne crée pas de doublon. Le lot
    /// n'est supprimé que si tous ses textes ont été écrits.
    private func ingestInbox(_ paths: QueuePaths) {
        for (url, batch) in QueueFiles.readAll(InboxBatch.self, in: paths.inbox) {
            var allStored = true
            for (index, item) in batch.items.enumerated() where !pending.contains(item.submissionID) {
                let capture = PendingCapture(
                    id: item.submissionID, submissionID: item.submissionID,
                    origin: .init(kind: "mcp", detail: batch.source), sourceText: item.text,
                    startedAt: batch.submittedAt,
                    queuedAt: batch.submittedAt.addingTimeInterval(Double(index) / 1000),
                    status: .queued, analysis: .init(state: "idle"), selectedCardID: nil, cards: []
                )
                if !pending.storeCapture(capture) { allStored = false }
            }
            if allStored { QueueFiles.delete(url) }
        }
    }

    // MARK: Fin d'analyse d'un texte de l'assistant

    /// Compte et groupe choisis pour l'assistant (Réglages › MCP), si le compte existe encore.
    private func applyMCPDestination(_ session: CaptureSession) {
        guard !settings.mcpAccountID.isEmpty, let account = contacts.account(withID: settings.mcpAccountID) else { return }
        for card in session.cards {
            card.accountID = account.id
            card.groupID = account.supportsGroups && !settings.mcpGroupID.isEmpty ? settings.mcpGroupID : nil
        }
    }

    func mcpAnalysisFinished(_ session: CaptureSession) {
        applyMCPDestination(session)
        let canAutoApprove = settings.mcpEnabled && settings.mcpAutoApprove && contacts.isAuthorized
            && session.aiState.record.state != "failed" && isApprovable(session)
        guard canAutoApprove else {
            if pending.store(session) {
                if settings.mcpAutoApprove { mcpRun.keptForReview += 1 } else { mcpRun.ready += 1 }
            } else {
                queueSkipped.insert(session.id)
            }
            return
        }
        let failuresBefore = mcpRun.outcome.failures.count
        saveCards(of: session, into: &mcpRun.outcome)
        if mcpRun.outcome.failures.count == failuresBefore {
            pending.remove(session.id, saved: session)
            mcpRun.saved += session.cards.filter { $0.savedIdentifier != nil }.count
        } else {
            // Échec partiel : les personnes enregistrées sont décochées, les autres restent à revoir.
            for card in session.cards where card.savedIdentifier != nil { card.included = false }
            pending.store(session)
            mcpRun.keptForReview += 1
        }
    }

    /// Plus rien à analyser : une notification pour tout ce que l'assistant a envoyé, et un seul
    /// enregistrement annulable pour les fiches approuvées automatiquement.
    func queueBecameIdle() {
        guard !mcpRun.isEmpty else { return }
        if !mcpRun.outcome.undoEntries.isEmpty {
            SaveHistory.shared.record(SaveRecord(entries: mcpRun.outcome.undoEntries))
        }
        CardNotifications.shared.notifyBatch(ready: mcpRun.ready, saved: mcpRun.saved, kept: mcpRun.keptForReview)
        mcpRun = MCPRun()
        releaseResourcesIfIdle()
    }

    // MARK: Limite d'Apple Intelligence

    /// Attentes successives avant de reprendre, en secondes (la dernière se répète).
    private static let backoff: [TimeInterval] = [60, 120, 300, 600, 900]

    /// Apple Intelligence a limité les demandes : la fiche garde son état « en analyse » et la
    /// file s'arrête. Elle reprend après une attente croissante, ou dès que Recto passe au premier
    /// plan. Seul minuteur de la file, et seulement pendant la pause.
    func analysisRateLimited(_ id: UUID) {
        guard let engine = parkedEngines.removeValue(forKey: id) else { return }
        engine.onAIFinished = nil
        engine.onRateLimited = nil
        pending.store(engine.session)
        let delay = Self.backoff[min(queueBackoffStep, Self.backoff.count - 1)]
        queueBackoffStep += 1
        queueResumeTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            Task { @MainActor in AppController.shared.resumeQueueIfPaused() }
        }
        timer.tolerance = delay / 10
        queueResumeTimer = timer
        releaseResourcesIfIdle()
    }

    func resumeQueueIfPaused() {
        guard let queueResumeTimer else { return }
        queueResumeTimer.invalidate()
        self.queueResumeTimer = nil
        analyzeNextInQueue()
    }

    // MARK: Demandes de l'assistant

    /// Une demande plus ancienne n'est plus attendue par l'assistant (il a répondu « pas encore
    /// de réponse ») : elle est ignorée plutôt qu'exécutée bien plus tard.
    private static let requestLifetime: TimeInterval = 60

    /// Approbations et rejets déposés par recto-mcp : une réponse par demande, dans `results/`.
    /// Une seule exécution à la fois, et jamais pendant « Tout approuver » : les deux relisent
    /// les mêmes fiches.
    private func handleRequests(_ paths: QueuePaths) async {
        guard !isHandlingRequests, !isApproving else {
            requestsPending = true
            return
        }
        isHandlingRequests = true
        repeat {
            requestsPending = false
            await handleRequestFiles(paths)
        } while requestsPending
        isHandlingRequests = false
        releaseResourcesIfIdle()
    }

    private func handleRequestFiles(_ paths: QueuePaths) async {
        for (url, request) in QueueFiles.readAll(QueueRequest.self, in: paths.requests) {
            QueueFiles.delete(url)
            guard Date().timeIntervalSince(request.requestedAt) < Self.requestLifetime else { continue }
            var outcomes: [QueueResult.Outcome] = []
            var saveOutcome = SaveOutcome()
            for cardID in request.cardIDs {
                switch request.action {
                case .approve: outcomes.append(await approveCard(cardID, into: &saveOutcome))
                case .reject: outcomes.append(rejectCard(cardID))
                }
            }
            if !saveOutcome.undoEntries.isEmpty {
                SaveHistory.shared.record(SaveRecord(entries: saveOutcome.undoEntries))
                let count = saveOutcome.saved.count
                let undo = HUD.Action(title: L10n.t("Undo")) { [weak self] in self?.undoLastSave() }
                HUD.show(count > 1 ? L10n.f("%lld contacts saved", count) : L10n.t("Contact saved"),
                         symbol: "checkmark.circle.fill", duration: 6, action: undo)
            }
            let result = QueueResult(requestID: request.id, outcomes: outcomes)
            try? QueueFiles.write(result, to: paths.results.appendingPathComponent("\(request.id.uuidString).json"))
        }
    }

    /// Capture de la file qui contient cette fiche.
    private func summary(containing cardID: UUID) -> PendingCards.Summary? {
        pending.summaries.first { $0.cardIDs.contains(cardID) }
    }

    /// Enregistre une seule fiche, telle que Recto l'a produite, si rien ne s'y oppose.
    private func approveCard(_ cardID: UUID, into saveOutcome: inout SaveOutcome) async -> QueueResult.Outcome {
        func outcome(_ status: String, reason: String? = nil, contactID: String? = nil, message: String? = nil) -> QueueResult.Outcome {
            QueueResult.Outcome(status: status, cardID: cardID, reason: reason, contactID: contactID, message: message)
        }
        guard let summary = summary(containing: cardID) else { return outcome("not_found") }
        guard sessionWindows[summary.id] == nil else { return outcome("needs_review_in_recto", reason: "open_in_recto") }
        guard summary.state == .ready else {
            return outcome("not_ready", reason: summary.state == .failed ? "analysis_failed" : "still_analyzing")
        }
        guard contacts.isAuthorized else { return outcome("needs_review_in_recto", reason: "no_contacts_access") }
        guard let capture = pending.capture(for: summary.id) else { return outcome("not_found") }
        let session = CaptureSession.restoring(capture).session
        guard let card = session.cards.first(where: { $0.id == cardID }) else { return outcome("not_found") }
        // Seule cette personne est enregistrée ; les autres de la capture restent en attente.
        for other in session.cards { other.included = other.id == cardID }
        guard card.draft.isSavable else { return outcome("failed", message: "The card has no name, company, email or phone number.") }
        // Préparée avec la fiche réunie (nettoyage des doublons) : seule la fenêtre de la fiche l'applique.
        guard !card.usesCombinedChoices else { return outcome("needs_review_in_recto", reason: "open_in_recto") }
        card.duplicate = contacts.findDuplicate(for: card.draft)
        let verdict = ApprovalCheck.verdict(
            currentDuplicateID: card.duplicate?.identifier,
            currentFingerprint: card.duplicate.map { ContactFingerprint.of($0.contact) },
            decision: card.duplicateDecision, saveMode: card.saveMode
        )
        switch verdict {
        case .approvable: break
        case .duplicateUnresolved: return outcome("needs_review_in_recto", reason: "duplicate_unresolved")
        case .newDuplicate: return outcome("needs_review_in_recto", reason: "new_duplicate")
        case .existingContactChanged: return outcome("needs_review_in_recto", reason: "existing_contact_changed")
        }
        if settings.fetchLogos, card.useLogo || card.replacePhoto,
           let domain = LogoFetcher.domain(emails: card.draft.emails.map(\.value)) {
            card.logoData = await LogoFetcher.shared.logo(for: domain)
        }
        // Fiche rouverte ou rejetée pendant la recherche du logo : laissée à l'utilisateur.
        guard sessionWindows[summary.id] == nil, pending.contains(summary.id) else {
            return outcome("needs_review_in_recto", reason: "open_in_recto")
        }
        let failuresBefore = saveOutcome.failures.count
        saveCards(of: session, into: &saveOutcome)
        guard saveOutcome.failures.count == failuresBefore, let contactID = card.savedIdentifier else {
            return outcome("failed", message: saveOutcome.failures.last)
        }
        pending.removeCard(cardID, from: summary.id, status: .saved, contactID: contactID)
        CardNotifications.shared.remove(for: summary.id)
        return outcome("saved", contactID: contactID)
    }

    /// Rejette une seule fiche : ses données sont supprimées.
    private func rejectCard(_ cardID: UUID) -> QueueResult.Outcome {
        guard let summary = summary(containing: cardID) else {
            return QueueResult.Outcome(status: "not_found", cardID: cardID)
        }
        guard sessionWindows[summary.id] == nil else {
            return QueueResult.Outcome(status: "needs_review_in_recto", cardID: cardID, reason: "open_in_recto")
        }
        if parkedEngines[summary.id] != nil {
            // Analyse en cours : on ne peut rejeter que la capture entière, si elle n'a qu'une fiche.
            guard summary.cardIDs.count == 1 else {
                return QueueResult.Outcome(status: "not_ready", cardID: cardID, reason: "still_analyzing")
            }
            discard(summary.id)
        } else {
            pending.removeCard(cardID, from: summary.id, status: .rejected)
            CardNotifications.shared.remove(for: summary.id)
        }
        return QueueResult.Outcome(status: "rejected", cardID: cardID)
    }
}
