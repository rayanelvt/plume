import UIKit

/// Le clavier : ce qu'on tape part au moteur, lettre par lettre, accents composés compris. Partagé par la page et les boîtes de dialogue.
class Saisie: UIView, UITextInput {
    var feuille: Feuille?
    var cible: UInt32 = 0
    private var marque = ""
    /// Le dernier geste : rien de lourd ne se prépare pendant qu'on écrit ou qu'on touche la page.
    static var dernier = Date.distantPast
    static var occupe: Bool { dernier.timeIntervalSinceNow > -4 }
    override var canBecomeFirstResponder: Bool { true }
    var hasText: Bool { true }
    var autocorrectionType: UITextAutocorrectionType = .no
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no // le moteur s'en occupe
    var smartDashesType: UITextSmartDashesType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .sentences

    func insertText(_ t: String) {
        Self.dernier = Date()
        if t == "\n" { return touche(1280) }
        if t == "\t" { return touche(1282) }
        marque = ""; feuille?.ecris(t, fini: true, dans: cible)
    }
    func deleteBackward() { if marque.isEmpty { touche(1283) } else { setMarkedText("", selectedRange: NSRange()) } }
    func touche(_ c: Int32) { Self.dernier = Date(); feuille?.touche(c, dans: cible) }

    func setMarkedText(_ t: String?, selectedRange: NSRange) { Self.dernier = Date(); marque = t ?? ""; feuille?.ecris(marque, fini: marque.isEmpty, dans: cible) }
    func unmarkText() { if !marque.isEmpty { let m = marque; marque = ""; feuille?.ecris(m, fini: true, dans: cible) } }

    // Les touches d'un clavier relié à l'iPad : flèches, raccourcis.
    private static let codes: [UIKeyboardHIDUsage: Int32] = [.keyboardDownArrow: 1024, .keyboardUpArrow: 1025, .keyboardLeftArrow: 1026, .keyboardRightArrow: 1027, .keyboardHome: 1028, .keyboardEnd: 1029, .keyboardPageUp: 1030, .keyboardPageDown: 1031,
        .keyboardEscape: 1281, .keyboardDeleteForward: 1286, .keyboardReturnOrEnter: 1280, .keyboardTab: 1282, .keyboardDeleteOrBackspace: 1283]
    private static let gestes = ["c": "Copy", "x": "Cut", "v": "Paste", "z": "Undo", "y": "Redo", "s": "Save", "a": "SelectAll", "b": "Bold", "i": "Italic", "u": "Underline", "p": "Print", "f": "SearchDialog", "k": "HyperlinkDialog", "o": "Open", "w": "CloseDoc", "l": "LeftPara", "e": "CenterPara", "r": "RightPara", "j": "JustifyPara"]
    override func pressesBegan(_ l: Set<UIPress>, with event: UIPressesEvent?) {
        for p in l { if let k = p.key, prends(k) { return } }
        super.pressesBegan(l, with: event)
    }
    private func prends(_ k: UIKey) -> Bool {
        let m = k.modifierFlags; var mod: Int32 = 0
        if m.contains(.shift) { mod |= 0x1000 }; if m.contains(.command) { mod |= 0x2000 }; if m.contains(.alternate) { mod |= 0x4000 }; if m.contains(.control) { mod |= 0x8000 }
        if var c = Self.codes[k.keyCode] {
            if mod & 0xE000 == 0, [1280, 1282, 1283].contains(c), !marque.isEmpty { return false }
            // Comme sur Mac : ⌘ et une flèche vont au bout de la ligne ou du texte, ⌥ de mot en mot.
            if m.contains(.command), let n = [1026: 1028, 1027: 1029][c] { c = Int32(n); mod &= ~0x2000 }
            else if m.contains(.command), let n = [1025: 1028, 1024: 1029][c] { c = Int32(n) }
            else if m.contains(.alternate), c == 1026 || c == 1027 || c == 1283 { mod = mod & ~0x4000 | 0x2000 }
            touche(c | mod); return true
        }
        guard m.contains(.command), let c = k.charactersIgnoringModifiers.lowercased().first else { return false }
        if c == "z", m.contains(.shift) { geste("Redo"); return true }
        if c == "v", m.contains(.shift) || m.contains(.alternate) { geste("PasteUnformatted"); return true }
        if !m.contains(.shift), !m.contains(.alternate), let g = Self.gestes[String(c)] { geste(g); return true }
        guard let a = c.asciiValue else { return false }
        if a >= 97 && a <= 122 { touche(512 + Int32(a) - 97 | mod); return true }
        if a >= 48 && a <= 57 { touche(256 + Int32(a) - 48 | mod); return true }
        return false
    }
    func geste(_ g: String) { feuille?.lance(g, avec: [:]) }

    // Le minimum attendu par le système : le texte vit dans le moteur, ici seulement ce qui se compose.
    private final class Lieu: UITextPosition { let n: Int; init(_ n: Int) { self.n = n } }
    private final class Etendue: UITextRange {
        let a: Lieu, b: Lieu
        init(_ a: Int, _ b: Int) { self.a = Lieu(a); self.b = Lieu(b) }
        override var start: UITextPosition { a }
        override var end: UITextPosition { b }
        override var isEmpty: Bool { a.n == b.n }
    }
    private func n(_ p: UITextPosition) -> Int { (p as? Lieu)?.n ?? 0 }
    var endroit = CGRect(x: 0, y: 0, width: 2, height: 20)
    weak var inputDelegate: UITextInputDelegate?
    lazy var tokenizer: UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
    var markedTextStyle: [NSAttributedString.Key: Any]?
    var markedTextRange: UITextRange? { marque.isEmpty ? nil : Etendue(0, marque.utf16.count) }
    var selectedTextRange: UITextRange? { get { Etendue(marque.utf16.count, marque.utf16.count) } set {} }
    var beginningOfDocument: UITextPosition { Lieu(0) }
    var endOfDocument: UITextPosition { Lieu(marque.utf16.count) }
    func text(in r: UITextRange) -> String? { let s = marque as NSString, a = max(0, min(n(r.start), s.length)), b = max(a, min(n(r.end), s.length)); return s.substring(with: NSRange(location: a, length: b - a)) }
    func replace(_ r: UITextRange, withText t: String) { insertText(t) }
    func textRange(from a: UITextPosition, to b: UITextPosition) -> UITextRange? { Etendue(min(n(a), n(b)), max(n(a), n(b))) }
    func position(from p: UITextPosition, offset o: Int) -> UITextPosition? { let x = n(p) + o; return x < 0 || x > marque.utf16.count ? nil : Lieu(x) }
    func position(from p: UITextPosition, in d: UITextLayoutDirection, offset o: Int) -> UITextPosition? { position(from: p, offset: d == .left || d == .up ? -o : o) }
    func compare(_ a: UITextPosition, to b: UITextPosition) -> ComparisonResult { n(a) < n(b) ? .orderedAscending : n(a) > n(b) ? .orderedDescending : .orderedSame }
    func offset(from a: UITextPosition, to b: UITextPosition) -> Int { n(b) - n(a) }
    func position(within r: UITextRange, farthestIn d: UITextLayoutDirection) -> UITextPosition? { d == .left || d == .up ? r.start : r.end }
    func characterRange(byExtending p: UITextPosition, in d: UITextLayoutDirection) -> UITextRange? { nil }
    func baseWritingDirection(for p: UITextPosition, in d: UITextStorageDirection) -> NSWritingDirection { .natural }
    func setBaseWritingDirection(_ w: NSWritingDirection, for r: UITextRange) {}
    func firstRect(for r: UITextRange) -> CGRect { endroit }
    func caretRect(for p: UITextPosition) -> CGRect { endroit }
    func selectionRects(for r: UITextRange) -> [UITextSelectionRect] { [] }
    func closestPosition(to p: CGPoint) -> UITextPosition? { Lieu(marque.utf16.count) }
    func closestPosition(to p: CGPoint, within r: UITextRange) -> UITextPosition? { r.end }
    func characterRange(at p: CGPoint) -> UITextRange? { nil }
}
