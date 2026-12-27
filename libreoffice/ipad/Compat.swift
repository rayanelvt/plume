import QuickLookThumbnailing
import SwiftUI
import UIKit

// Les noms du Mac dont le code commun se sert (mac/Ruban.swift, Vues.swift, Couleurs.swift), rendus par leurs équivalents de l'iPad.

typealias NSColor = UIColor
typealias NSImage = UIImage
typealias NSView = UIView
typealias NSPoint = CGPoint
typealias NSViewRepresentable = UIViewRepresentable

let gabaritsDuMoteur = "share/template/common/presnt"
let bordsAccueil = Edge.Set.bottom, pastilles: CGFloat = 6
extension View { func defilable() -> some View { ScrollView(.horizontal) { self }.scrollIndicators(.never).scrollBounceBehavior(.basedOnSize, axes: .horizontal) } }
func pt(_ x: CGFloat) -> CGFloat { (x * 1.18 * 2).rounded() / 2 }
func doigt(_ x: CGFloat) -> CGFloat { (x * 1.36).rounded() }
@MainActor func nuitDuSysteme() -> Bool { UITraitCollection.current.userInterfaceStyle == .dark }

extension UIColor {
    enum Espace { case sRGB }
    convenience init(colorSpace: Espace, hue: Double, saturation: Double, brightness: Double, alpha: Double) { self.init(hue: hue, saturation: saturation, brightness: brightness, alpha: alpha) }
    convenience init(srgbRed r: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { self.init(red: r, green: green, blue: blue, alpha: alpha) }
    func usingColorSpace(_ e: Espace) -> UIColor? { self }
    private var rvb: (CGFloat, CGFloat, CGFloat) { var r: CGFloat = 0, v: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; getRed(&r, green: &v, blue: &b, alpha: &a); return (r, v, b) }
    private var tsb: (CGFloat, CGFloat, CGFloat) { var t: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; getHue(&t, saturation: &s, brightness: &b, alpha: &a); return (t, s, b) }
    var redComponent: CGFloat { rvb.0 }
    var greenComponent: CGFloat { rvb.1 }
    var blueComponent: CGFloat { rvb.2 }
    var hueComponent: CGFloat { tsb.0 }
    var saturationComponent: CGFloat { tsb.1 }
    var brightnessComponent: CGFloat { tsb.2 }
}
extension Color { init(nsColor c: UIColor) { self.init(uiColor: c) } }
extension Image { init(nsImage i: UIImage) { self.init(uiImage: i) } }
extension UIImage {
    convenience init?(systemSymbolName n: String, accessibilityDescription: String?) { self.init(systemName: n) }
    convenience init?(contentsOf u: URL) { self.init(contentsOfFile: u.path) }
}
extension UIView { var isFlipped: Bool { true } }
extension QLThumbnailRepresentation { var nsImage: UIImage { uiImage } }

@MainActor final class NSFontManager {
    static let shared = NSFontManager()
    var availableFontFamilies: [String] { UIFont.familyNames }
}

/// La case à cocher du Mac.
struct Case: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle() } label: { HStack(spacing: 6) { Image(systemName: c.isOn ? "checkmark.square.fill" : "square").font(.system(size: pt(14))).foregroundStyle(c.isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)); c.label } }.buttonStyle(.plain)
    }
}
extension ToggleStyle where Self == Case { static var checkbox: Case { Case() } }

/// La pipette, dans le sélecteur de couleurs de l'iPad.
@MainActor final class NSColorSampler: NSObject, UIColorPickerViewControllerDelegate {
    private static var actif: NSColorSampler?
    private var suite: ((UIColor?) -> Void)?
    func show(_ f: @escaping (UIColor?) -> Void) {
        guard let h = dessus() else { return }
        suite = f; Self.actif = self
        let v = UIColorPickerViewController(); v.supportsAlpha = false; v.delegate = self
        h.present(v, animated: true)
    }
    func colorPickerViewControllerDidFinish(_ v: UIColorPickerViewController) { suite?(v.selectedColor); Self.actif = nil }
}

/// L'écran le plus en avant, bulles comprises.
@MainActor func dessus() -> UIViewController? {
    let f = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    var v = f?.rootViewController
    while let p = v?.presentedViewController, !p.isBeingDismissed { v = p }
    return v
}

// MARK: Menus

/// Un menu du Mac, montré par le menu natif de l'iPad.
@MainActor class NSMenuItem: NSObject {
    enum Etat { case on, off }
    let title: String, action: Selector?
    weak var target: AnyObject?
    var representedObject: Any?, isEnabled = true, state = Etat.off, image: UIImage?, submenu: NSMenu?
    fileprivate var trait = false
    init(title: String, action: Selector?, keyEquivalent: String) { self.title = title; self.action = action }
    static func separator() -> NSMenuItem { let x = NSMenuItem(title: "", action: nil, keyEquivalent: ""); x.trait = true; return x }
}
@MainActor class NSMenu: NSObject {
    let title: String
    var autoenablesItems = true
    private(set) var items: [NSMenuItem] = []
    init(title: String) { self.title = title }
    override convenience init() { self.init(title: "") }
    func addItem(_ x: NSMenuItem) { items.append(x) }
    fileprivate var uikit: [UIMenuElement] {
        var groupes: [[UIMenuElement]] = [[]]
        for x in items {
            if x.trait { groupes.append([]); continue }
            if let s = x.submenu { groupes[groupes.count - 1].append(UIMenu(title: x.title, children: s.uikit)); continue }
            let a = UIAction(title: x.title, image: x.image, attributes: x.isEnabled ? [] : .disabled, state: x.state == .on ? .on : .off) { _ in if let s = x.action { _ = x.target?.perform(s) } }
            groupes[groupes.count - 1].append(a)
        }
        groupes.removeAll(where: \.isEmpty)
        return groupes.count < 2 ? groupes.first ?? [] : groupes.map { UIMenu(title: "", options: .displayInline, children: $0) }
    }
    func popUp(positioning: NSMenuItem?, at p: CGPoint, in v: UIView) { montre(CGRect(x: 0, y: 0, width: max(1, v.bounds.width), height: max(1, v.bounds.height)), v) }
    func montre(_ r: CGRect, _ v: UIView) {
        let b = UIButton(type: .custom); b.frame = r; b.showsMenuAsPrimaryAction = true
        b.menu = UIMenu(title: title, children: uikit); b.preferredMenuElementOrder = .fixed
        // La vue d'ancrage ne répond pas au toucher : le bouton se pose dans la fenêtre, au même endroit.
        guard let f = v.window else { return }
        b.frame = v.convert(r, to: f); f.addSubview(b)
        b.performPrimaryAction()
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { b.removeFromSuperview() }
        b.isUserInteractionEnabled = false
    }
}
