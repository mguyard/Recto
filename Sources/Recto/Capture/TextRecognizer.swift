import AppKit
import Foundation
import PDFKit
import Vision

/// Lecture du texte d'une image avec Vision (le moteur de « Texte en direct »), sur le Mac.
enum TextRecognizer {
    /// Reconnaît le texte et le remet en lignes, de haut en bas puis de gauche à droite.
    static func text(in image: CGImage) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            try handler.perform([request])
            let observations = request.results ?? []
            return TextRecognizer.lines(from: observations)
        }.value
    }

    private static func lines(from observations: [VNRecognizedTextObservation]) -> String {
        struct Item { let text: String; let box: CGRect }
        let items = observations.compactMap { obs -> Item? in
            guard let candidate = obs.topCandidates(1).first else { return nil }
            return Item(text: candidate.string, box: obs.boundingBox)
        }
        // Regroupe les morceaux situés sur la même ligne visuelle (coordonnées Vision : origine en bas).
        let sorted = items.sorted { $0.box.midY > $1.box.midY }
        var rows: [[Item]] = []
        for item in sorted {
            if let last = rows.last?.first, abs(last.box.midY - item.box.midY) < min(last.box.height, item.box.height) * 0.5 {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows
            .map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ") }
            .joined(separator: "\n")
    }

    /// Image utilisable par Vision, agrandie si elle est trop petite (PDF à 72 dpi, vignettes).
    static func cgImage(from image: NSImage) -> CGImage? {
        var rect = CGRect(origin: .zero, size: image.size)
        guard let base = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        let longest = max(base.width, base.height)
        guard longest < 1600 else { return base }
        let scale = 2000.0 / Double(max(longest, 1))
        let width = Int(Double(base.width) * scale), height = Int(Double(base.height) * scale)
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return base }
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let nsContext = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage() ?? base
    }

    /// Première page d'un PDF, rendue en image nette.
    static func cgImage(fromPDF url: URL) -> CGImage? {
        guard let doc = PDFDocument(url: url), let page = doc.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 3
        let thumb = page.thumbnail(of: NSSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
        return cgImage(from: thumb)
    }
}

/// Capture interactive d'une zone de l'écran (l'outil intégré de macOS, ⇧⌘4).
enum ScreenAreaCapture {
    /// - Returns: l'image capturée, ou `nil` si l'utilisateur a annulé (Échap).
    static func capture() async -> CGImage? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("recto-capture-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // -i : sélection interactive, -x : sans son, -o : sans ombre de fenêtre
        process.arguments = ["-i", "-x", "-o", url.path]
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { _ in continuation.resume() }
                do { try process.run() } catch { continuation.resume(throwing: error) }
            }
        } catch {
            return nil
        }
        guard let image = NSImage(contentsOf: url) else { return nil }
        return TextRecognizer.cgImage(from: image)
    }
}
