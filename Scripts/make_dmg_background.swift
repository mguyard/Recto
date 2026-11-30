// Fond de la fenêtre du .dmg : Packaging/dmg-background.tiff (1x et Retina).
//
//   swift Scripts/make_dmg_background.swift
//
// Dégradé clair de la présentation (OnboardingWallpaper), flèche de l'app vers Applications,
// aide du premier lancement (app non notarisée) en anglais et en français.
// Les positions doivent rester celles de build-app.sh : fenêtre 660 × 420, icônes de 128
// centrées en (180, 190) et (480, 190). Le texte reste au-dessus des 30 derniers points,
// que la barre de chemin du Finder peut recouvrir.
// Pas de pastille sous les noms : le Finder les écrit en noir sur un fond clair, même en mode sombre.
import AppKit
import SwiftUI

let width: CGFloat = 660, height: CGFloat = 420
let appX: CGFloat = 180, applicationsX: CGFloat = 480, iconY: CGFloat = 190

func color(_ rgb: UInt32) -> Color {
    Color(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
}

struct DMGBackground: View {
    var body: some View {
        ZStack {
            // Couleurs claires du fond de la présentation (OnboardingStyle.swift).
            MeshGradient(
                width: 3, height: 3,
                points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.55, 0.45], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                colors: [0xC9D8FF, 0xE4D2FF, 0xFFD3E6, 0xBEE5FF, 0xF6F3FF, 0xE8D6FF, 0xC6F1E6, 0xD9DDFF, 0xFFE2D2].map(color)
            )
            HStack(spacing: 6) {
                ForEach(0..<3) { index in
                    Image(systemName: "chevron.right")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Color(red: 0.36, green: 0.33, blue: 0.75).opacity(0.35 + Double(index) * 0.25))
                }
            }
            .position(x: (appX + applicationsX) / 2, y: iconY - 10)
            VStack(spacing: 4) {
                Text("First launch: System Settings › Privacy & Security › Open Anyway")
                Text("Premier lancement : Réglages Système › Confidentialité et sécurité › Ouvrir quand même")
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color(red: 0.2, green: 0.2, blue: 0.35).opacity(0.75))
            .multilineTextAlignment(.center)
            .frame(width: width - 40)
            .position(x: width / 2, y: height - 62)
        }
        .frame(width: width, height: height)
    }
}

@MainActor
func render(scale: CGFloat, to url: URL) throws {
    let renderer = ImageRenderer(content: DMGBackground())
    renderer.scale = scale
    guard let image = renderer.cgImage,
          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: url)
}

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let output = root.appendingPathComponent("Packaging/dmg-background.tiff")
let temp = FileManager.default.temporaryDirectory.appendingPathComponent("recto-dmg-background")
try? FileManager.default.removeItem(at: temp)
try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
let normal = temp.appendingPathComponent("background.png"), retina = temp.appendingPathComponent("background@2x.png")
try MainActor.assumeIsolated {
    try render(scale: 1, to: normal)
    try render(scale: 2, to: retina)
}

// Un seul TIFF avec les deux résolutions : le Finder choisit selon l'écran.
let tiffutil = Process()
tiffutil.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
tiffutil.arguments = ["-cathidpicheck", normal.path, retina.path, "-out", output.path]
try tiffutil.run()
tiffutil.waitUntilExit()
try? FileManager.default.removeItem(at: temp)
guard tiffutil.terminationStatus == 0 else { fatalError("tiffutil a échoué") }
print("✓ \(output.path)")
