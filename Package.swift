// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Recto",
    platforms: [
        // Apple Intelligence (Foundation Models) et Liquid Glass : macOS 26 minimum.
        .macOS("26.0")
    ],
    dependencies: [
        // Analyse et formatage des numéros (métadonnées de libphonenumber de Google).
        .package(url: "https://github.com/PhoneNumberKit/PhoneNumberKit", from: "5.0.0")
    ],
    targets: [
        // Formats partagés des fiches en attente (fichiers JSON) : lus et écrits par Recto,
        // et plus tard par le serveur MCP. Foundation seulement, pas d'interface.
        .target(
            name: "RectoExchange",
            path: "Sources/RectoExchange",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "Recto",
            dependencies: [
                "RectoExchange",
                .product(name: "PhoneNumberKit", package: "PhoneNumberKit")
            ],
            path: "Sources/Recto",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        // Tests de l'analyse (Swift Testing) : `swift test`. Ils ne lancent pas l'app
        // et ne touchent pas à Contacts.
        .testTarget(
            name: "RectoTests",
            dependencies: ["Recto", "RectoExchange"],
            path: "Tests/RectoTests",
            // Signatures d'exemple (fictives) : une par fichier, résultat attendu dans SignatureCorpusTests.
            resources: [.copy("Signatures")],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
