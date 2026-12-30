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

/// Les couleurs calculées : d'une teinte, une palette entière, toujours lisible sur du blanc.
enum Palettes {
    static func couleur(_ h: Double, _ s: Double, _ l: Double) -> Int {
        let h = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60, c = (1 - abs(2 * l - 1)) * s, x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)), m = l - c / 2
        let (r, v, b): (Double, Double, Double) = h < 1 ? (c, x, 0) : h < 2 ? (x, c, 0) : h < 3 ? (0, c, x) : h < 4 ? (0, x, c) : h < 5 ? (x, 0, c) : (c, 0, x)
        func o(_ q: Double) -> Int { min(255, max(0, Int(((q + m) * 255).rounded()))) }
        return o(r) << 16 | o(v) << 8 | o(b)
    }
    static func clarte(_ k: Int) -> Double {
        func q(_ d: Int) -> Double { let v = Double(k >> d & 255) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * q(16) + 0.7152 * q(8) + 0.0722 * q(0)
    }
    static func contraste(_ a: Int, _ b: Int) -> Double { let x = clarte(a), y = clarte(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
    /// La même teinte, assez foncée (ou assez claire) pour se lire sur ce fond.
    static func lisible(_ h: Double, _ s: Double, _ l: Double, sur f: Int, _ mini: Double = 4.5) -> Int {
        let nuit = clarte(f) < 0.2; var l = l, k = couleur(h, s, l)
        while contraste(k, f) < mini, l > 0.05, l < 0.95 { l += nuit ? 0.02 : -0.02; k = couleur(h, s, l) }
        return k
    }
    static func teinte(_ k: Int) -> (h: Double, s: Double) {
        let r = Double(k >> 16 & 255) / 255, v = Double(k >> 8 & 255) / 255, b = Double(k & 255) / 255, M = max(r, v, b), m = min(r, v, b), d = M - m; guard d > 0.001 else { return (0, 0) }
        let h = M == r ? (v - b) / d : M == v ? (b - r) / d + 2 : (r - v) / d + 4, l = (M + m) / 2
        return ((h * 60 + 360).truncatingRemainder(dividingBy: 360), min(1, d / (1 - abs(2 * l - 1))))
    }
    static func mele(_ a: Int, _ b: Int, _ n: Double) -> Int {
        var r = 0
        for d in [16, 8, 0] { let x = Double(a >> d & 255), y = Double(b >> d & 255), v = x * (1 - n) + y * n; r |= Int(v.rounded()) << d }
        return r
    }
    /// encre, titre, accent, clair, doux, second
    static func palette(_ h: Double, _ s: Double, _ l: Double, titre: (Double, Double, Double)) -> [Int] {
        let g = min(1, s * 1.4)
        return [couleur(h, 0.12 * g, 0.17), lisible(h + titre.0, titre.1, titre.2, sur: 0xFFFFFF), lisible(h, s, l, sur: 0xFFFFFF), couleur(h, 0.6 * g, 0.965), couleur(h, 0.45 * g, 0.87), lisible(h, 0.12 * g, 0.46, sur: 0xFFFFFF)]
    }
    static func palette(depuis k: Int) -> [Int] { let t = teinte(k); return palette(t.h, t.s, 0.42, titre: (0, t.s * 0.7, 0.22)) }
    static let noms = ["Rouge", "Vermillon", "Corail", "Orange", "Ambre", "Or", "Citron", "Anis", "Tilleul", "Pomme", "Prairie", "Fougère", "Trèfle", "Sapin", "Jade", "Menthe", "Eucalyptus", "Lagon", "Turquoise", "Canard", "Ciel", "Azur", "Cobalt", "Saphir", "Indigo", "Iris", "Violette", "Améthyste", "Prune", "Lilas", "Orchidée", "Magenta", "Fuchsia", "Pivoine", "Framboise", "Rubis"]
    static func pastille(_ i: Int) -> Int { couleur(Double(i) * 10, 0.7, 0.55) }
}
/// La rangée de couleurs qui trie les thèmes.
struct TriTeinte: View {
    @Binding var choix: Int
    init(choix: Binding<Int>) { _choix = choix }
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                Button { choix = -1 } label: { Text("Toutes").font(.system(size: pt(12), weight: .medium)).padding(.horizontal, 11).frame(height: doigt(26)).background(Color.primary.opacity(choix < 0 ? 0.1 : 0.04), in: .capsule).contentShape(.rect) }.buttonStyle(.plain).accessibilityAddTraits(choix < 0 ? .isSelected : [])
                ForEach(0..<Palettes.noms.count, id: \.self) { i in
                    Button { choix = choix == i ? -1 : i } label: { Circle().fill(couleurDe(Palettes.pastille(i))).frame(width: 22, height: 22).padding(4).overlay(Circle().strokeBorder(Color.primary.opacity(choix == i ? 0.6 : 0), lineWidth: 2)).frame(width: doigt(28), height: doigt(28)).contentShape(.rect) }
                        .buttonStyle(.plain).accessibilityLabel(Palettes.noms[i]).accessibilityAddTraits(choix == i ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.never)
    }
}
