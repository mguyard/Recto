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
        #expect(AppVersion("") == nil)
        #expect(AppVersion("1.2-") == nil)
        #expect(AppVersion("1.2-beta..1") == nil)
        #expect(AppVersion("1.2-bêta!") == nil)
        #expect(AppVersion("beta.1") == nil)
    }

    @Test("Préversions : avant leur version, entre elles dans l'ordre de semver")
    func prerelease() throws {
        let v = { (s: String) in try #require(AppVersion(s)) }
        #expect(try v("1.4.0-beta.1") < v("1.4.0"))
        #expect(try v("1.4.0-beta.1") < v("1.4.0-beta.2"))
        #expect(try v("1.4.0-beta.2") < v("1.4.0-beta.10"))
        #expect(try v("1.4.0-beta.9") > v("1.3.0"))
        #expect(try v("1.4.0-alpha.3") < v("1.4.0-beta.1"))
        #expect(try v("1.4.0-beta") < v("1.4.0-beta.1"))
        #expect(try v("1.4.0-1") < v("1.4.0-beta"))
        #expect(try v("v1.4-beta.01") == v("1.4.0-beta.1"))
        #expect(try v("1.4.0-beta.2").isPrerelease)
        #expect(try !v("1.4.0").isPrerelease)
        #expect(try v("v1.4.0-beta.2").description == "1.4.0-beta.2")
    }

    @Test("Nom affiché : « 1.4.0 », « 1.4.0 beta 2 »")
    func displayName() throws {
        #expect(try #require(AppVersion("1.4.0")).displayName == "1.4.0")
        #expect(try #require(AppVersion("1.4.0-beta.2")).displayName == L10n.f("%@ beta %@", "1.4.0", "2"))
        #expect(try #require(AppVersion("1.4.0-rc.1")).displayName == "1.4.0-rc.1")
    }

    @Test("Canal bêta : la plus haute version parmi les dernières Releases, brouillons exclus")
    func parseRecent() throws {
        let json = """
        [
          {"tag_name": "v1.4.0-beta.3", "html_url": "https://github.com/mguyard/Recto/releases/tag/v1.4.0-beta.3", "draft": true, "prerelease": true},
          {"tag_name": "v1.4.0-beta.2", "html_url": "https://github.com/mguyard/Recto/releases/tag/v1.4.0-beta.2", "published_at": "2026-12-20T10:00:00Z", "draft": false, "prerelease": true},
          {"tag_name": "v1.3.0", "html_url": "https://github.com/mguyard/Recto/releases/tag/v1.3.0", "draft": false, "prerelease": false},
          {"tag_name": "nightly", "html_url": "https://github.com/mguyard/Recto/releases/tag/nightly", "draft": false, "prerelease": true}
        ]
        """
        let release = try UpdateChecker.parseRecent(Data(json.utf8))
        #expect(release.version == "1.4.0-beta.2")
        #expect(release.downloadURL.absoluteString == "https://github.com/mguyard/Recto/releases/download/v1.4.0-beta.2/Recto.dmg")
    }

    @Test("Canal bêta : une version stable plus récente que la bêta l'emporte")
    func parseRecentStableWins() throws {
        let json = """
        [
          {"tag_name": "v1.4.0", "html_url": "https://github.com/mguyard/Recto/releases/tag/v1.4.0", "draft": false, "prerelease": false},
          {"tag_name": "v1.4.0-beta.5", "html_url": "https://github.com/mguyard/Recto/releases/tag/v1.4.0-beta.5", "draft": false, "prerelease": true}
        ]
        """
        #expect(try UpdateChecker.parseRecent(Data(json.utf8)).version == "1.4.0")
        #expect(throws: (any Error).self) { try UpdateChecker.parseRecent(Data("[]".utf8)) }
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
