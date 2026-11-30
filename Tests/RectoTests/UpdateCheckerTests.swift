import Foundation
import Testing
@testable import Recto

// Comparaison des versions et lecture de la réponse GitHub (données fictives).
@Suite("Recherche des mises à jour")
struct UpdateCheckerTests {
    @Test("Versions comparées composant par composant")
    func compare() throws {
        let v = { (s: String) in try #require(AppVersion(s)) }
        #expect(try v("1.1.0") > v("1.0"))
        #expect(try v("1.10.0") > v("1.9.3"))
        #expect(try v("v2.0") > v("1.99.99"))
        #expect(try v("1.1") == v("1.1.0"))
        #expect(try !(v("1.1.0") > v("1.1")))
        #expect(AppVersion("1.2-beta") == nil)
        #expect(AppVersion("") == nil)
    }

    @Test("Dernière Release publiée lue, préfixe v retiré")
    func parseRelease() throws {
        let json = """
        {"tag_name": "v1.2.0", "html_url": "https://github.com/mguyard/Recto/releases/tag/v1.2.0",
         "published_at": "2026-12-12T10:00:00Z", "draft": false, "prerelease": false}
        """
        let release = try UpdateChecker.parse(Data(json.utf8))
        #expect(release.version == "1.2.0")
        #expect(release.url.absoluteString.hasSuffix("/v1.2.0"))
        #expect(release.published != nil)
    }

    @Test("Préversion ignorée")
    func parsePrerelease() {
        let json = """
        {"tag_name": "v1.3.0", "html_url": "https://github.com/mguyard/Recto/releases/tag/v1.3.0", "prerelease": true}
        """
        #expect(throws: (any Error).self) { try UpdateChecker.parse(Data(json.utf8)) }
    }
}
