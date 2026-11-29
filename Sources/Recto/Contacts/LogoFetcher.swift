import AppKit
import Foundation

/// Récupère le logo d'une entreprise sur son propre site (jamais via un service tiers)
/// et le prépare en photo de contact carrée.
actor LogoFetcher {
    static let shared = LogoFetcher()

    private var cache: [String: Data?] = [:]

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 10
        config.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh) Recto/1.0"]
        return URLSession(configuration: config)
    }()

    /// Domaine à interroger pour une fiche : celui de l'e-mail pro, sinon du site web.
    static func domain(emails: [String], urls: [String]) -> String? {
        for email in emails {
            let domain = RuleExtractor.domain(of: email)
            if !domain.isEmpty, !RuleExtractor.personalDomains.contains(domain) { return domain }
        }
        for url in urls {
            let string = url.hasPrefix("http") ? url : "https://" + url
            if var host = URL(string: string)?.host()?.lowercased() {
                if host.hasPrefix("www.") { host.removeFirst(4) }
                return host
            }
        }
        return nil
    }

    func releaseResources() {
        cache.removeAll()
    }

    func logo(for domain: String) async -> Data? {
        if let cached = cache[domain] { return cached }
        let result = await fetch(domain)
        cache[domain] = result
        return result
    }

    private func fetch(_ domain: String) async -> Data? {
        // Les e-mails viennent souvent d'un sous-domaine (mail.acme.com) : on essaie aussi le domaine principal.
        var hosts = [domain]
        let parts = domain.split(separator: ".")
        if parts.count > 2 { hosts.append(parts.suffix(2).joined(separator: ".")) }

        for host in hosts {
            var candidates: [URL] = []
            if let page = URL(string: "https://\(host)"), let html = await fetchText(page) {
                candidates += Self.iconURLs(inHTML: html, base: page)
            }
            for path in ["/apple-touch-icon.png", "/apple-touch-icon-precomposed.png", "/favicon.ico"] {
                if let url = URL(string: "https://\(host)\(path)") { candidates.append(url) }
            }

            var best: (image: NSImage, size: CGFloat)?
            for url in candidates.prefix(8) {
                guard let data = await fetchData(url), let image = NSImage(data: data) else { continue }
                let size = Self.pixelSize(of: image)
                guard size >= 48 else { continue }
                if best == nil || size > best!.size { best = (image, size) }
                if size >= 180 { break }
            }
            if let best { return Self.contactPhoto(from: best.image) }
        }
        return nil
    }

    private func fetchText(_ url: URL) async -> String? {
        guard let data = await fetchData(url) else { return nil }
        return String(data: data.prefix(300_000), encoding: .utf8) ?? String(data: data.prefix(300_000), encoding: .isoLatin1)
    }

    private func fetchData(_ url: URL) async -> Data? {
        guard let result = try? await session.data(from: url),
              let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              !result.0.isEmpty else { return nil }
        return result.0
    }

    /// Icônes déclarées dans la page : <link rel="apple-touch-icon" | "icon" …>.
    static func iconURLs(inHTML html: String, base: URL) -> [URL] {
        guard let linkRegex = try? NSRegularExpression(pattern: #"<link\b[^>]*>"#, options: [.caseInsensitive]) else { return [] }
        let ns = html as NSString
        var scored: [(URL, Int)] = []
        for match in linkRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: match.range)
            guard let rel = attribute("rel", in: tag)?.lowercased(), rel.contains("icon"),
                  let href = attribute("href", in: tag), !href.lowercased().hasSuffix(".svg"),
                  let url = URL(string: href, relativeTo: base)?.absoluteURL else { continue }
            var score = rel.contains("apple-touch-icon") ? 200 : 0
            if let sizes = attribute("sizes", in: tag), let first = sizes.split(separator: "x").first, let n = Int(first) {
                score += n
            }
            scored.append((url, score))
        }
        return scored.sorted { $0.1 > $1.1 }.map(\.0)
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = name + #"\s*=\s*["']([^"']+)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func pixelSize(of image: NSImage) -> CGFloat {
        let reps = image.representations
        let width = reps.map { CGFloat($0.pixelsWide) }.max() ?? image.size.width
        let height = reps.map { CGFloat($0.pixelsHigh) }.max() ?? image.size.height
        return min(width, height)
    }

    /// Logo centré sur fond blanc, carré de 512 px, en PNG.
    static func contactPhoto(from image: NSImage) -> Data? {
        let side: CGFloat = 512
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: side, height: side).fill()
        let inset = side * 0.16
        let box = NSRect(x: inset, y: inset, width: side - 2 * inset, height: side - 2 * inset)
        let size = image.size
        let scale = min(box.width / max(size.width, 1), box.height / max(size.height, 1))
        let drawn = NSSize(width: size.width * scale, height: size.height * scale)
        let rect = NSRect(x: box.midX - drawn.width / 2, y: box.midY - drawn.height / 2, width: drawn.width, height: drawn.height)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
