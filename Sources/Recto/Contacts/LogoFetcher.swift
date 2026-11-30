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

    /// Domaine à interroger pour une fiche : uniquement celui de l'e-mail professionnel.
    /// Le site web saisi sur la fiche n'est pas utilisé : il peut être celui d'un tiers.
    static func domain(emails: [String]) -> String? {
        for email in emails {
            let domain = RuleExtractor.domain(of: email)
            if !domain.isEmpty, !RuleExtractor.personalDomains.contains(domain) { return domain }
        }
        return nil
    }

    /// Domaine principal : « mail.acme.com » → « acme.com », « mail.acme.co.uk » → « acme.co.uk ».
    static func rootDomain(of domain: String) -> String {
        let parts = domain.split(separator: ".").map(String.init)
        // Suffixes nationaux en deux parties (co.uk, com.au…) : le nom de l'entreprise est avant.
        let isTwoPartSuffix = parts.count >= 3 && parts.last?.count == 2
            && RuleExtractor.secondLevelLabels.contains(parts[parts.count - 2])
        let keep = isTwoPartSuffix ? 3 : 2
        return parts.count > keep ? parts.suffix(keep).joined(separator: ".") : domain
    }

    /// L'adresse est-elle sur le site de l'entreprise (le domaine ou l'un de ses sous-domaines), en HTTPS ?
    static func isOnSite(_ url: URL?, root: String) -> Bool {
        guard let url, url.scheme?.lowercased() == "https", let host = url.host()?.lowercased() else { return false }
        return host == root || host.hasSuffix("." + root)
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
        let root = Self.rootDomain(of: domain)
        let hosts = domain == root ? [domain] : [domain, root]

        for host in hosts {
            guard var site = URL(string: "https://\(host)") else { continue }
            // Site de l'entreprise : le domaine de l'e-mail, ou celui vers lequel il redirige
            // (acme.com → acme.fr après un rachat ou un changement de nom).
            var siteRoots = [root]
            var candidates: [URL] = []
            if let page = await fetchPage(site) {
                if let finalHost = page.url.host()?.lowercased() {
                    siteRoots.append(Self.rootDomain(of: finalHost))
                    site = page.url
                }
                candidates += Self.iconURLs(inHTML: page.html, base: page.url)
            }
            if let siteHost = site.host() {
                for path in ["/apple-touch-icon.png", "/apple-touch-icon-precomposed.png", "/favicon.ico"] {
                    if let url = URL(string: "https://\(siteHost)\(path)") { candidates.append(url) }
                }
            }
            // Icône hébergée ailleurs (CDN, service tiers) : ignorée, on ne contacte que le site de l'entreprise.
            candidates = candidates.filter { url in siteRoots.contains { Self.isOnSite(url, root: $0) } }

            var best: (image: NSImage, size: CGFloat)?
            for url in candidates.prefix(8) {
                guard let data = await fetchData(url)?.data, let image = NSImage(data: data) else { continue }
                let size = Self.pixelSize(of: image)
                guard size >= 48 else { continue }
                if best == nil || size > best!.size { best = (image, size) }
                if size >= 180 { break }
            }
            if let best { return Self.contactPhoto(from: best.image) }
        }
        return nil
    }

    /// Page d'accueil du site et son adresse finale, après d'éventuelles redirections.
    private func fetchPage(_ url: URL) async -> (html: String, url: URL)? {
        guard let page = await fetchData(url) else { return nil }
        let head = page.data.prefix(300_000)
        guard let html = String(data: head, encoding: .utf8) ?? String(data: head, encoding: .isoLatin1) else { return nil }
        return (html, page.url)
    }

    /// Contenu et adresse finale. Les redirections sont suivies (en HTTPS : l'app n'autorise pas le HTTP).
    private func fetchData(_ url: URL) async -> (data: Data, url: URL)? {
        guard let result = try? await session.data(from: url),
              let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              !result.0.isEmpty else { return nil }
        return (result.0, http.url ?? url)
    }

    /// Icônes déclarées dans la page : <link rel="apple-touch-icon" | "icon" …>.
    static func iconURLs(inHTML html: String, base: URL) -> [URL] {
        guard let linkRegex = try? NSRegularExpression(pattern: #"<link\b[^>]*>"#, options: [.caseInsensitive]) else { return [] }
        let ns = html as NSString
        var scored: [(URL, Int)] = []
        for match in linkRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: match.range)
            // « mask-icon » : silhouette monochrome des onglets épinglés de Safari, pas un logo.
            guard let rel = attribute("rel", in: tag)?.lowercased(), rel.contains("icon"), !rel.contains("mask-icon"),
                  let href = attribute("href", in: tag),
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

    /// Taille utile d'une image. Un logo vectoriel (SVG) est net à toute taille : il compte
    /// comme une grande image (NSImage n'annonce pas de pixels pour lui).
    private static func pixelSize(of image: NSImage) -> CGFloat {
        let reps = image.representations
        if !reps.isEmpty, reps.allSatisfy({ $0.pixelsWide <= 0 }) { return vectorSize }
        let width = reps.map { CGFloat($0.pixelsWide) }.max() ?? image.size.width
        let height = reps.map { CGFloat($0.pixelsHigh) }.max() ?? image.size.height
        return min(width, height)
    }

    private static let vectorSize: CGFloat = 512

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
