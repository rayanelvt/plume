#if os(macOS)
import AppKit
#endif
import SwiftUI

// Les couleurs : une palette dégradée, les dernières utilisées, une teinte libre, une pipette. Partagé par le texte, les fonds et le surligneur.

func couleurDe(_ k: Int) -> Color { Color(.sRGB, red: Double(k >> 16 & 255) / 255, green: Double(k >> 8 & 255) / 255, blue: Double(k & 255) / 255) }

enum Melange {
    static func code(_ c: NSColor) -> Int {
        guard let s = c.usingColorSpace(.sRGB) else { return 0 }
        func o(_ x: CGFloat) -> Int { Int((min(1, max(0, x)) * 255).rounded()) }
        return o(s.redComponent) << 16 | o(s.greenComponent) << 8 | o(s.blueComponent)
    }
    static func code(_ t: Double, _ s: Double, _ b: Double) -> Int { code(NSColor(colorSpace: .sRGB, hue: t, saturation: s, brightness: b, alpha: 1)) }
    static func tsb(_ k: Int) -> (Double, Double, Double) {
        let c = NSColor(srgbRed: CGFloat(k >> 16 & 255) / 255, green: CGFloat(k >> 8 & 255) / 255, blue: CGFloat(k & 255) / 255, alpha: 1)
        return (Double(c.hueComponent), Double(c.saturationComponent), Double(c.brightnessComponent))
    }
}

struct Arcenciel: View {
    @Binding var valeur: Double
    var fini: () -> Void = {}
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: stride(from: 0.0, through: 1, by: 0.1).map { Color(hue: $0, saturation: 0.55, brightness: 0.92) }, startPoint: .leading, endPoint: .trailing)).frame(height: 8)
                Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5).frame(width: 16, height: 16).offset(x: valeur * (g.size.width - 16))
            }
            .frame(maxHeight: .infinity).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { valeur = min(1, max(0, ($0.location.x - 8) / max(1, g.size.width - 16))) }.onEnded { _ in fini() })
        }
        .frame(height: 18).accessibilityElement().accessibilityLabel("Teinte").accessibilityValue("\(Int(valeur * 100)) %")
        .accessibilityAdjustableAction { valeur = min(1, max(0, valeur + ($0 == .increment ? 0.05 : -0.05))) }
    }
}

/// Les huit dernières couleurs, gardées d'un document à l'autre.
enum Recentes {
    static func cle(_ q: String) -> String { "plume.recentes." + q }
    static func lis(_ s: String) -> [Int] { s.split(separator: ",").compactMap { Int($0, radix: 16) } }
    static func ajoute(_ k: Int, _ quoi: String) {
        guard k >= 0 else { return }
        let u = UserDefaults.standard, l = lis(u.string(forKey: cle(quoi)) ?? "")
        u.set(([k] + l.filter { $0 != k }).prefix(8).map { String($0, radix: 16) }.joined(separator: ","), forKey: cle(quoi))
    }
}
struct RangeeRecentes: View {
    let choisie: Int?
    let choisis: (Int) -> Void
    @AppStorage private var su: String
    init(_ quoi: String, choisie: Int?, choisis: @escaping (Int) -> Void) { self.choisie = choisie; self.choisis = choisis; _su = AppStorage(wrappedValue: "", Recentes.cle(quoi)) }
    var body: some View {
        let l = Recentes.lis(su)
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Récentes").font(.system(size: pt(11), weight: .semibold)).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(l, id: \.self) { k in
                        Button { choisis(k) } label: {
                            Circle().fill(couleurDe(k)).overlay(Circle().strokeBorder(Color.primary.opacity(0.13))).frame(width: 22, height: 22)
                                .overlay(Circle().strokeBorder(.tint, lineWidth: 2).padding(-3).opacity(choisie == k ? 1 : 0))
                        }
                        .buttonStyle(Souple()).help(String(format: "#%06X", k)).accessibilityLabel(String(format: "Couleur récente %06X", k))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

/// Dix familles, du clair au foncé. « doux » : seulement des tons où le texte reste lisible, pour le surligneur.
struct Grille: View {
    var doux = false
    let choisie: Int?
    let choisis: (Int) -> Void
    private static let teintes: [Double] = [0, 0.055, 0.12, 0.2, 0.37, 0.48, 0.57, 0.66, 0.77, 0.91]
    private static let tons: [(Double, Double)] = [(0.13, 0.99), (0.30, 0.96), (0.52, 0.90), (0.70, 0.78), (0.74, 0.56), (0.72, 0.34)]
    private static let tonsDoux: [(Double, Double)] = [(0.16, 1), (0.28, 1), (0.40, 0.99), (0.54, 0.97)]
    static let gris = [0xFFFFFF, 0xECECEF, 0xD1D1D6, 0xC2C2C8, 0xAEAEB4, 0x8E8E93, 0x6E6E73, 0x48484A, 0x2C2C2E, 0x000000]
    private static let forte = [gris] + tons.map { t in teintes.map { Melange.code($0, t.0, t.1) } }
    private static let douce = tonsDoux.map { t in teintes.map { Melange.code($0, t.0, t.1) } }
    var body: some View {
        let l = doux ? Self.douce : Self.forte
        VStack(spacing: 0) {
            ForEach(l.indices, id: \.self) { y in
                HStack(spacing: 0) {
                    ForEach(l[y].indices, id: \.self) { x in
                        let k = l[y][x]
                        Button { choisis(k) } label: {
                            Rectangle().fill(couleurDe(k)).frame(maxWidth: .infinity).frame(height: 21)
                                .overlay { if choisie == k { RoundedRectangle(cornerRadius: 4).strokeBorder(.white, lineWidth: 2).shadow(color: .black.opacity(0.5), radius: 1).padding(1) } }.contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel(String(format: "Couleur %06X", k)).accessibilityAddTraits(choisie == k ? .isSelected : [])
                    }
                }
            }
        }
        .clipShape(.rect(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
    }
}

#if !os(macOS)
/// N'importe quelle couleur, avec le sélecteur de l'iPad.
struct Libre: View {
    let depart: Int
    let choisis: (Int) -> Void
    @State private var ouvert = false
    var body: some View {
        Button { ouvert = true } label: { Label("Autre couleur…", systemImage: "paintpalette").font(.system(size: pt(12))).frame(height: 36).contentShape(.rect) }.buttonStyle(.plain).foregroundStyle(.tint)
            .roue($ouvert, "Couleur", depart, "Annuler") { if $0 >= 0 { choisis($0) } }
    }
}
#else
/// N'importe quelle couleur : on glisse dans le carré, on écrit son code, ou on la prend à l'écran.
struct Libre: View {
    let depart: Int
    let choisis: (Int) -> Void
    @State private var ouvert = false
    @State private var t = 0.58
    @State private var s = 0.6
    @State private var b = 0.8
    @State private var code = ""
    private var k: Int { Melange.code(t, s, b) }
    private func prends(_ n: Int) { (t, s, b) = Melange.tsb(n); code = String(format: "%06X", n) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { if !ouvert { prends(max(0, depart)) }; ouvert.toggle() } label: { HStack(spacing: 5) { Text("Autre couleur"); Image(systemName: ouvert ? "chevron.up" : "chevron.down").font(.system(size: pt(8), weight: .semibold)) }.contentShape(.rect) }.accessibilityLabel("Autre couleur")
                Spacer()
                Button { NSColorSampler().show { c in if let c { Task { @MainActor in choisis(Melange.code(c)) } } } } label: { Label("Pipette", systemImage: "eyedropper").contentShape(.rect) }.help("Prendre une couleur à l'écran")
            }
            .buttonStyle(.plain).font(.system(size: pt(12))).foregroundStyle(.secondary)
            if ouvert {
                GeometryReader { g in
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(Color(hue: t, saturation: 1, brightness: 1))
                        Rectangle().fill(LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing))
                        Rectangle().fill(LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom))
                        Circle().strokeBorder(.white, lineWidth: 2).background(Circle().fill(couleurDe(k))).shadow(color: .black.opacity(0.3), radius: 2).frame(width: 16, height: 16)
                            .offset(x: s * g.size.width - 8, y: (1 - b) * g.size.height - 8)
                    }
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { s = min(1, max(0, $0.location.x / g.size.width)); b = min(1, max(0, 1 - $0.location.y / g.size.height)); code = String(format: "%06X", k) })
                }
                .frame(height: 96).clipShape(.rect(cornerRadius: 9, style: .continuous)).accessibilityLabel("Intensité et clarté")
                Arcenciel(valeur: Binding(get: { t }, set: { t = $0; code = String(format: "%06X", k) }))
                HStack(spacing: 8) {
                    Circle().fill(couleurDe(k)).overlay(Circle().strokeBorder(Color.primary.opacity(0.13))).frame(width: doigt(24), height: doigt(24))
                    TextField("Code", text: $code).textFieldStyle(.roundedBorder).font(.system(size: pt(12)).monospaced()).frame(width: 82)
                        .onSubmit { let c = code.filter(\.isHexDigit); if c.count == 6, let n = Int(c, radix: 16) { prends(n); choisis(n) } }
                    Spacer()
                    Button("Utiliser") { choisis(k) }.controlSize(.small).buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
#endif

struct Nuancier: View {
    let titre: String
    var actuelle: Int? = nil
    var sans = "Automatique"
    let choisis: (Int) -> Void
    private func prends(_ k: Int) { Recentes.ajoute(k, "texte"); choisis(k) }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(titre).font(.system(size: pt(13), weight: .semibold))
                Spacer()
                Button(sans) { choisis(-1) }.buttonStyle(.plain).font(.system(size: pt(12))).foregroundStyle(.tint)
            }
            RangeeRecentes("texte", choisie: actuelle, choisis: prends)
            Grille(choisie: actuelle, choisis: prends)
            Libre(depart: actuelle ?? 0x2C6FAE, choisis: prends)
        }
        .padding(16).frame(width: pt(292))
    }
}

// Les mêmes pièces sur les deux appareils ; sur iPad, un peu plus grandes pour le doigt.
#if os(macOS)
let gabaritsDuMoteur = "template/common/presnt"
let bordsAccueil = Edge.Set.all, pastilles: CGFloat = 44
extension View { func defilable() -> some View { self } }
func pt(_ x: CGFloat) -> CGFloat { x }
func doigt(_ x: CGFloat) -> CGFloat { x }
@MainActor func nuitDuSysteme() -> Bool { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
#endif
