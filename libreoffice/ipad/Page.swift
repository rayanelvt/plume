import SwiftUI
import UIKit

/// La page : le moteur la dessine par carrés, l'iPad la fait défiler, zoomer et répondre au doigt, au Pencil, au clavier.
final class Page: Saisie, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    let defile = UIScrollView()
    private let fond = UIView(), ombres = CALayer(), carres = CALayer(), dessus = CALayer()
    private let choix = CAShapeLayer(), cadre = CAShapeLayer(), curseur = CALayer()
    private let debut = UIView(), fin = UIView()
    private var tuiles: [Cle: CALayer] = [:], sales: Set<Cle> = [], enCours: Set<Cle> = []
    private struct Cle: Hashable { let x, y: Int }
    private let rendu = DispatchQueue(label: "app.plume.rendu", qos: .userInteractive)
    private var tour = 0
    private(set) var peints = 0 // carrés dessinés : la vérification s'en sert
    private let bords = CAShapeLayer() // rien ne se dessine hors des pages
    private var dit = CGRect.null
    private let cote: CGFloat = 320
    private var twips: CGFloat = 4800 // un carré, en vingtièmes de point
    private var e: CGFloat { cote / twips } // points par vingtième
    private var taille = CGSize.zero
    private(set) var pages: [CGRect] = []
    var marge: CGFloat { calc ? 0 : 28 }
    var calc = false
    var clavier = true
    private(set) var selection: [CGRect] = [], objet = CGRect.null
    private var prises: [CGPoint] = [] // les poignées de l'objet choisi, données par le moteur
    private let ronds = CAShapeLayer(), encre = CAShapeLayer()
    private var fantome: UIView?, depart = CGRect.null, prise: CGPoint?, aimante = false
    private let outils = UIStackView(), tourne = UIImageView(), jette = UIButton(type: .system)
    private var angle0 = 0.0, cran = 0
    private var cellule = CGRect.null, curseurVisible = true
    private(set) var place = CGRect.zero
    var zoomChange: (Double) -> Void = { _ in }
    var defilement: () -> Void = {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        defile.delegate = self; defile.minimumZoomScale = 0.25; defile.maximumZoomScale = 4; defile.bouncesZoom = true
        defile.contentInsetAdjustmentBehavior = .never; defile.keyboardDismissMode = .none; defile.alwaysBounceVertical = true
        // Avec un clavier branché, l'iPad fait défiler à chaque espace et à chaque flèche : ici ces touches écrivent.
        defile.allowsKeyboardScrolling = false
        #if ESSAI
        if ProcessInfo.processInfo.environment["PLUME_ANCIEN"] != nil { defile.allowsKeyboardScrolling = true }
        #endif
        addSubview(defile); defile.addSubview(fond)
        for l in [ombres, carres, dessus] { fond.layer.addSublayer(l) }
        carres.mask = bords
        for l in [choix, cadre] { l.fillColor = nil; dessus.addSublayer(l) }
        ronds.lineWidth = 1.5; encre.fillColor = nil; encre.lineWidth = 2.5; encre.lineCap = .round; encre.lineJoin = .round; dessus.addSublayer(ronds); dessus.addSublayer(encre); prepareOutils()
        dessus.addSublayer(curseur); curseur.cornerRadius = 1
        for v in [debut, fin] { v.frame = CGRect(x: 0, y: 0, width: 44, height: 44); v.isHidden = true; let r = CALayer(); r.frame = CGRect(x: 16, y: 16, width: 12, height: 12); r.cornerRadius = 6; v.layer.addSublayer(r); fond.addSubview(v); v.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(poignee))) }
        let un = UITapGestureRecognizer(target: self, action: #selector(touche1)), long = UILongPressGestureRecognizer(target: self, action: #selector(appui)), tire = UIPanGestureRecognizer(target: self, action: #selector(glisse)), droit = UITapGestureRecognizer(target: self, action: #selector(clicDroit))
        droit.buttonMaskRequired = .secondary; droit.allowedTouchTypes = [UITouch.TouchType.indirectPointer.rawValue as NSNumber]
        un.delegate = self; tire.delegate = self; appuiLong = long; tire.maximumNumberOfTouches = 1; geste = tire
        for g in [un, long, tire, droit] { fond.addGestureRecognizer(g) }
        defile.panGestureRecognizer.require(toFail: tire)
        curseurClignote()
        NotificationCenter.default.addObserver(self, selector: #selector(clavierVient), name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clavierParti), name: UIResponder.keyboardDidHideNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clavierBouge), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
    }
    required init?(coder: NSCoder) { nil }
    private var geste: UIPanGestureRecognizer?
    private func curseurClignote() {
        let a = CAKeyframeAnimation(keyPath: "opacity"); a.values = [1, 1, 0, 0, 1]; a.keyTimes = [0, 0.5, 0.6, 0.9, 1]; a.duration = 1.06; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
        curseur.add(a, forKey: "bat")
    }

    /// La page noire : tout ce qui est dessiné s'inverse, à l'écran seulement.
    var nuit = false { didSet { if nuit != oldValue { feuille?.nuit = nuit; vide(); mesure(); montre() } } }
    func teinte(_ accent: UIColor, _ plan: UIColor) {
        ronds.strokeColor = accent.cgColor; ronds.fillColor = UIColor.white.cgColor; encre.strokeColor = UIColor(red: 0.2, green: 0.47, blue: 0.78, alpha: 1).cgColor
        backgroundColor = nuit ? UIColor(white: 0.11, alpha: 1) : plan; tintColor = accent
        choix.fillColor = accent.withAlphaComponent(0.2).cgColor; cadre.strokeColor = accent.cgColor; curseur.backgroundColor = accent.cgColor
        for v in [debut, fin] { v.layer.sublayers?.first?.backgroundColor = accent.cgColor }
    }

    // MARK: Taille et zoom

    var zoom: Double { Double(e) * 1500 }
    /// 100 % : un vingtième de point vaut un quinzième de point d'écran, comme sur Mac.
    func zoome(_ z: Double, autour p: CGPoint? = nil) {
        guard let feuille else { return }
        suit = false; let avant = e, t = max(cote * 1500 / 400, min(cote * 1500 / 20, (cote * 1500 / z).rounded())); if t == twips && tour > 0 { return }
        let v = p ?? CGPoint(x: defile.bounds.midX, y: defile.bounds.midY), d = CGPoint(x: (v.x - fond.frame.minX - marge) / avant, y: (v.y - fond.frame.minY - marge) / avant), o = CGPoint(x: v.x - defile.contentOffset.x, y: v.y - defile.contentOffset.y)
        twips = t; feuille.zoom = zoom.rounded(); feuille.tuile(de: Int32(cote * window0), pour: Int32(twips))
        vide(); mesure()
        defile.contentOffset = borne(CGPoint(x: d.x * e + marge + fond.frame.minX - o.x, y: d.y * e + marge + fond.frame.minY - o.y))
        zoomChange(zoom); montre()
    }
    private var window0: CGFloat { window?.screen.scale ?? 2 }
    private func borne(_ p: CGPoint) -> CGPoint { let i = defile.contentInset; return CGPoint(x: max(-i.left, min(p.x, max(-i.left, defile.contentSize.width + i.right - defile.bounds.width))), y: max(-i.top, min(p.y, max(-i.top, defile.contentSize.height + i.bottom - defile.bounds.height)))) }
    private var large: CGFloat = 0
    private var suit = true // la page suit la largeur tant que la personne n'a pas choisi son zoom
    func ajuste(haut: Bool = true) { // la page tient dans la largeur
        defer { suit = true }
        guard taille.width > 0, bounds.width > 0 else { return }
        let l = pages.map(\.width).max() ?? taille.width
        if calc { return zoome(100) }
        let z = Double((bounds.width - 2 * marge) / l) * 1500
        zoome(pages.isEmpty ? min(z, Double((bounds.height - 2 * marge) / taille.height) * 1500) : min(z, 130)); defile.contentOffset = borne(CGPoint(x: (defile.contentSize.width - defile.bounds.width) / 2, y: haut ? 0 : defile.contentOffset.y))
    }
    /// Relit la taille du document et de ses pages.
    func mesure() {
        guard let feuille else { return }
        taille = feuille.taille; pages = feuille.pages.map(\.cgRectValue)
        let l = pages.map(\.width).max() ?? taille.width, change = !calc && suit && large > 0 && abs(l - large) > 1; large = l
        if change { DispatchQueue.main.async { [weak self] in self?.ajuste(haut: false) } } // un autre format, une autre orientation : la page reste entière
        let t = CGSize(width: taille.width * e + 2 * marge, height: taille.height * e + 2 * marge)
        fond.transform = .identity; fond.frame = CGRect(x: max(0, (defile.bounds.width - t.width) / 2), y: calc ? 0 : max(0, (defile.bounds.height - t.height) / 2), width: t.width, height: t.height)
        defile.contentSize = CGSize(width: max(t.width, defile.bounds.width), height: max(fond.frame.maxY, 1)) // le clavier ne recentre pas la page
        CATransaction.begin(); CATransaction.setDisableActions(true)
        ombres.sublayers = (pages.isEmpty ? calc ? [] : [CGRect(origin: .zero, size: taille)] : pages).map { r in
            let l = CALayer(); l.frame = ecran(r); l.backgroundColor = (nuit ? UIColor.black : .white).cgColor; l.cornerRadius = 2
            l.shadowOpacity = 0.12; l.shadowRadius = 9; l.shadowOffset = CGSize(width: 0, height: 3); l.shadowPath = CGPath(rect: l.bounds, transform: nil); return l
        }
        let p = CGMutablePath(); if calc { p.addRect(CGRect(x: 0, y: 0, width: t.width, height: t.height)) } else { for r in pages.isEmpty ? [CGRect(origin: .zero, size: taille)] : pages { p.addRect(ecran(r)) } }; bords.path = p
        CATransaction.commit(); decore()
    }
    override func layoutSubviews() {
        super.layoutSubviews(); let l = defile.frame.width; defile.frame = bounds
        if l != bounds.width, feuille != nil { mesure(); if l == 0 { ajuste() } else if suit && !calc { ajuste(haut: false) } }
        montre()
    }
    func viewForZooming(in s: UIScrollView) -> UIView? { fond }
    func scrollViewDidEndZooming(_ s: UIScrollView, with v: UIView?, atScale k: CGFloat) {
        let p = s.pinchGestureRecognizer.map { $0.location(in: s) } ?? CGPoint(x: s.bounds.midX, y: s.bounds.midY)
        let z = zoom * Double(k), c = CGPoint(x: (p.x - fond.frame.minX) / k, y: (p.y - fond.frame.minY) / k), o = CGPoint(x: p.x - s.contentOffset.x, y: p.y - s.contentOffset.y), avant = e
        s.zoomScale = 1; mesure(); zoome(z)
        defile.contentOffset = borne(CGPoint(x: (c.x - marge) / avant * e + marge + fond.frame.minX - o.x, y: (c.y - marge) / avant * e + marge + fond.frame.minY - o.y)); montre(); defilement()
    }
    func scrollViewDidScroll(_ s: UIScrollView) {
        #if ESSAI
        if !s.isTracking, !s.isDecelerating { NSLog("ESSAI glisse y=%d bas=%d haut=%d %@", Int(s.contentOffset.y), Int(s.contentInset.bottom), Int(s.contentSize.height), Thread.callStackSymbols.dropFirst(2).prefix(9).map { String($0.split(separator: " ", omittingEmptySubsequences: true).dropFirst(3).joined(separator: " ").prefix(70)) }.joined(separator: " < ")) }
        #endif
        if s.zoomScale == 1 { montre(); defilement() } }

    /// Du document vers la vue, et retour.
    func ecran(_ r: CGRect) -> CGRect { CGRect(x: r.minX * e + marge, y: r.minY * e + marge, width: r.width * e, height: r.height * e) }
    func document(_ p: CGPoint) -> CGPoint { CGPoint(x: max(0, (p.x - marge) / e).rounded(), y: max(0, (p.y - marge) / e).rounded()) }
    /// Ce qu'on voit, en vingtièmes de point.
    var vu: CGRect { let r = defile.convert(defile.bounds, to: fond); return CGRect(x: (r.minX - marge) / e, y: (r.minY - marge) / e, width: r.width / e, height: r.height / e) }
    func surEcran(_ r: CGRect) -> CGRect { fond.convert(ecran(r), to: self) }

    #if ESSAI
    /// Où en est la page : défilement, curseur et poignée à l'écran, haut du clavier.
    var releve: String { let c = surEcran(place), w = fin.superview?.convert(fin.center, to: nil) ?? .zero, d = debut.superview?.convert(debut.center, to: nil) ?? .zero, z = convert(bounds, to: nil)
        return "clavier=\(isFirstResponder ? 1 : 0) cle=\(window?.isKeyWindow == true ? 1 : 0) y=\(Int(defile.contentOffset.y)) x=\(Int(defile.contentOffset.x)) curseur=\(Int(c.minY)) bas=\(Int(bounds.height - defile.contentInset.bottom)) choisi=\(selection.isEmpty ? 0 : 1) finx=\(Int(w.x)) finy=\(Int(w.y)) debx=\(Int(d.x)) deby=\(Int(d.y)) haut=\(Int(z.minY)) peints=\(peints) objet=\(objet.isNull ? 0 : 1) ox=\(Int(fond.convert(ecran(objet.isNull ? .zero : objet), to: nil).midX)) oy=\(Int(fond.convert(ecran(objet.isNull ? .zero : objet), to: nil).midY)) ol=\(objet.isNull ? 0 : Int(objet.width)) oh=\(objet.isNull ? 0 : Int(objet.height)) prises=\(prises.count) formes=\(Feuille.formesVues) nuit=\(nuit ? 1 : 0) tx=\(Int(tourne.convert(tourne.bounds, to: nil).midX)) ty=\(Int(tourne.convert(tourne.bounds, to: nil).midY)) sx=\(Int(jette.convert(jette.bounds, to: nil).midX)) sy=\(Int(jette.convert(jette.bounds, to: nil).midY)) rx=\(dessine == nil ? 0 : Int(ruban.convert(ruban.bounds, to: nil).midX)) ry=\(dessine == nil ? 0 : Int(ruban.convert(ruban.bounds, to: nil).midY)) ;" }
    #endif

    // MARK: Les carrés

    func vide() { tour += 1; tuiles.values.forEach { $0.removeFromSuperlayer() }; tuiles = [:]; sales = []; enCours = [] }
    func montre() {
        guard feuille != nil, taille.width > 0, bounds.width > 0 else { return }
        if vu != dit { dit = vu; feuille?.montre(vu.intersection(CGRect(origin: .zero, size: taille))) }
        let v = vu.insetBy(dx: -twips * 0.6, dy: -twips * 0.6), g = CGRect(origin: .zero, size: taille).intersection(v); if g.isNull { return }
        let xs = Int(g.minX / twips)...Int(g.maxX / twips), ys = Int(g.minY / twips)...Int(g.maxY / twips)
        for (k, l) in tuiles where !(xs.contains(k.x) && ys.contains(k.y)) && (abs(k.x - xs.lowerBound) > xs.count + 2 || abs(k.y - ys.lowerBound) > ys.count + 4) { l.removeFromSuperlayer(); tuiles[k] = nil; sales.remove(k) }
        for y in ys { for x in xs { let k = Cle(x: x, y: y); if (tuiles[k] == nil || sales.contains(k)) && !enCours.contains(k) { peins(k) } } }
    }
    private func peins(_ k: Cle) {
        guard let feuille else { return }
        enCours.insert(k); sales.remove(k)
        let t = tour, px = cote * window0, r = CGRect(x: CGFloat(k.x) * twips, y: CGFloat(k.y) * twips, width: twips, height: twips), f = CGRect(x: CGFloat(k.x) * cote + marge, y: CGFloat(k.y) * cote + marge, width: cote, height: cote)
        rendu.async { [weak self] in
            let i = feuille.image(r, pixels: CGSize(width: px, height: px))
            DispatchQueue.main.async {
                guard let self, t == self.tour else { return }
                self.enCours.remove(k); self.peints += 1
                CATransaction.begin(); CATransaction.setDisableActions(true)
                let l = self.tuiles[k] ?? { let l = CALayer(); l.frame = f; self.carres.addSublayer(l); self.tuiles[k] = l; return l }()
                l.contents = i?.cgImage
                CATransaction.commit()
                if self.sales.contains(k) { self.montre() }
            }
        }
    }
    private func salis(_ r: CGRect?) {
        for k in Set(tuiles.keys).union(enCours) where r == nil || r!.insetBy(dx: -30, dy: -30).intersects(CGRect(x: CGFloat(k.x) * twips, y: CGFloat(k.y) * twips, width: twips, height: twips)) { sales.insert(k) }
        montre()
    }

    // MARK: Les nouvelles du moteur

    static func rects(_ t: String) -> [CGRect] { t.split(separator: ";").compactMap { s in let n = s.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }; return n.count >= 4 ? CGRect(x: n[0], y: n[1], width: n[2], height: n[3]) : nil } }
    func nouvelle(_ g: Int32, _ t: String) {
        switch g {
        case 0: salis(t.hasPrefix("EMPTY") ? nil : Self.rects(t).first)
        case 1: if let r = Self.rects(t).first { let bouge = r != place; place = r; attend = false; decore(); if bouge { suis(r) } }
        case 2: selection = Self.rects(t).sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }; decore() // le moteur les donne dans le désordre
        case 5: curseurVisible = t == "true"; decore()
        case 6:
            let avant = objet; objet = Self.rects(t).first ?? .null; prises = objet.isNull ? [] : Self.poignees(t, objet); retireFantome(); decore()
            if avant.isNull != objet.isNull { UIView.animate(withDuration: 0.15) { [self] in outils.alpha = objet.isNull || calc ? 0 : 1 } }
            if avant.isNull, !objet.isNull { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in let t = feuille?.objetChoisi["angle"] != nil; tourne.isHidden = !t; outils.bounds.size.width = t ? 96 : 52 } } // une image ne tourne pas ainsi
        case 13: mesure(); montre()
        case 14: vide(); objet = .null; prises = []; outils.alpha = 0; cellule = .null; selection = []; mesure(); montre()
        case 17: cellule = Self.rects(t).first ?? .null; decore(); if !cellule.isNull { suis(cellule) }
        default: break
        }
    }
    private func decore() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let p = CGMutablePath(); for r in selection { p.addRoundedRect(in: ecran(r).insetBy(dx: 0, dy: -0.5), cornerWidth: 0, cornerHeight: 0) }; choix.path = p
        let q = CGMutablePath(); cadre.lineWidth = 2
        if !cellule.isNull { q.addRoundedRect(in: ecran(cellule), cornerWidth: 2, cornerHeight: 2) }
        if !objet.isNull { let r = ecran(objet); if min(r.width, r.height) > 6 { q.addRect(r) } }
        cadre.path = q
        let c0 = CGMutablePath(); if !objet.isNull, fantome == nil { for a in poigneesVues { c0.addEllipse(in: CGRect(x: a.x - 5.5, y: a.y - 5.5, width: 11, height: 11)) } }; ronds.path = c0
        if !objet.isNull { let r = ecran(objet), haut = r.minY - 58 > fond.convert(defile.bounds, from: defile).minY + 4; outils.center = CGPoint(x: max(56, min(fond.bounds.width - 56, r.midX)), y: haut ? r.minY - 40 : r.maxY + 40) }
        curseur.isHidden = !curseurVisible || !isFirstResponder && !selection.isEmpty || place.height < 1; let c = ecran(place); curseur.frame = CGRect(x: c.minX - 1, y: c.minY, width: 2, height: max(4, c.height)); endroit = fond.convert(curseur.frame, to: self)
        CATransaction.commit()
        debut.isHidden = selection.isEmpty || calc; fin.isHidden = debut.isHidden
        if let a = selection.first, let b = selection.max(by: { ($0.maxY, $0.maxX) < ($1.maxY, $1.maxX) }) { let x = ecran(a), y = ecran(b); if debut.gestureRecognizers?.first?.state != .changed { debut.center = CGPoint(x: x.minX, y: x.minY - 5) }; if fin.gestureRecognizers?.first?.state != .changed { fin.center = CGPoint(x: y.maxX, y: y.maxY + 5) } }
    }
    private static func coins(_ r: CGRect) -> [CGPoint] { [r.minX, r.midX, r.maxX].flatMap { x in [r.minY, r.midY, r.maxY].compactMap { y in x == r.midX && y == r.midY ? nil : CGPoint(x: x, y: y) } } }
    /// Quand le doigt vient de toucher la page : elle reste là, on regarde déjà le bon endroit.
    /// L'heure du dernier toucher ; tant que le moteur n'a pas répondu où est le nouveau curseur, « place » est encore l'ancien.
    private var doigt = -Double.infinity { didSet { attend = doigt > 0; Saisie.dernier = Date() } }
    private var attend = false
    private var auDoigt: Bool { CACurrentMediaTime() - doigt < 1.5 }
    #if ESSAI
    @discardableResult override func resignFirstResponder() -> Bool { let o = isFirstResponder, r = super.resignFirstResponder(); if o { NSLog("ESSAI clavier rendu %@", Thread.callStackSymbols.dropFirst().prefix(9).map { $0.split(separator: " ").dropFirst(3).joined(separator: " ").prefix(60) }.joined(separator: " < ")) }; return r }
    #endif
    override func insertText(_ t: String) { doigt = -.infinity; super.insertText(t) }
    override func setMarkedText(_ t: String?, selectedRange r: NSRange) { doigt = -.infinity; super.setMarkedText(t, selectedRange: r) }
    override func touche(_ c: Int32) { doigt = -.infinity; super.touche(c) }
    override func geste(_ g: String) { doigt = -.infinity; super.geste(g) }

    /// Garde le curseur à l'écran pendant qu'on écrit.
    private func suis(_ r: CGRect) {
        guard !defile.isDragging, !defile.isDecelerating, isFirstResponder, !auDoigt else { return }
        amene(r)
    }
    /// Déplace la page du strict nécessaire, et seulement si l'endroit est caché.
    private func amene(_ r: CGRect) {
        let c = fond.convert(ecran(r), to: defile), v = CGRect(x: defile.contentOffset.x, y: defile.contentOffset.y, width: defile.bounds.width, height: defile.bounds.height - defile.contentInset.bottom)
        guard v.height > 40, c.minY < v.minY || c.maxY > v.maxY || c.minX < v.minX || c.maxX > v.maxX else { return }
        var o = defile.contentOffset; let m = max(0, min(48, (v.height - c.height) / 2)), n = max(0, min(32, (v.width - c.width) / 2))
        if c.maxY > v.maxY { o.y += c.maxY + m - v.maxY } else if c.minY < v.minY { o.y -= v.minY - c.minY + m }
        if c.maxX > v.maxX { o.x += c.maxX + n - v.maxX } else if c.minX < v.minX { o.x -= v.minX - c.minX + n }
        defile.contentOffset = borne(o)
    }
    /// Le clavier de l'écran cache le bas de la page.
    var sousClavier: Bool { defile.contentInset.bottom > 120 }
    private var demandeA = 0.0
    /// Le clavier vient d'être demandé : il va peut-être monter.
    var clavierArrive: Bool { isFirstResponder && CACurrentMediaTime() - demandeA < 1.5 }
    /// Vrai tant que le clavier de l'écran n'a pas fini de descendre : une fenêtre ouverte avant se mesurerait dans la place qu'il laisse.
    private(set) var clavierVu = false
    @objc private func clavierVient() { clavierVu = true }
    @objc private func clavierParti() { clavierVu = false }
    /// Un toucher dans la marge peut être le premier de deux : le clavier attend un instant, l'en-tête va peut-être s'ouvrir.
    private var sursis = 0.0
    override var canBecomeFirstResponder: Bool { !Garde.retient && CACurrentMediaTime() >= sursis && super.canBecomeFirstResponder }
    @discardableResult override func becomeFirstResponder() -> Bool { if !isFirstResponder { demandeA = CACurrentMediaTime() }; return super.becomeFirstResponder() }
    @objc private func clavierBouge(_ n: Notification) {
        guard let f = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, let w = window else { return }
        // Un clavier flottant ou coupé en deux ne cache pas le bas de la page.
        let g = w.screen.coordinateSpace.convert(f, to: w), pose = f.height > 0 && f.width > w.screen.bounds.width - 2 && f.maxY > w.screen.bounds.height - 2
        let b = pose ? max(0, convert(bounds, to: w).maxY - g.minY) : 0; if defile.contentInset.bottom == b { return }
        defile.contentInset.bottom = b; defile.verticalScrollIndicatorInsets.bottom = b
        // L'endroit qu'on vient de toucher, pas celui où était le curseur avant.
        UIView.animate(withDuration: n.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25) { [self] in
            if b == 0 { let o = borne(defile.contentOffset); if o != defile.contentOffset { defile.contentOffset = o } }
            else if isFirstResponder {
                if auDoigt || attend { amene(CGRect(x: vise.x, y: vise.y - 10 / e, width: 1, height: 20 / e)) }
                // Le clavier revient après un menu : si on lisait ailleurs, on y reste ; écrire ramènera au curseur.
                else if CGRect(origin: defile.contentOffset, size: defile.bounds.size).intersects(fond.convert(ecran(place), to: defile).insetBy(dx: -1, dy: 0)) { amene(place) }
            }
        }
    }
    /// Une poignée ou le Pencil au bord de l'écran : la page avance doucement.
    private func bord(_ g: UIGestureRecognizer) {
        let y = g.location(in: self).y, bas = bounds.height - defile.contentInset.bottom
        if y > bas - 28 { defile.contentOffset = borne(CGPoint(x: defile.contentOffset.x, y: defile.contentOffset.y + 14)) } else if y < 20 { defile.contentOffset = borne(CGPoint(x: defile.contentOffset.x, y: defile.contentOffset.y - 14)) }
    }

    // MARK: Le doigt, le Pencil, la souris

    private var dernier = (TimeInterval.zero, CGPoint.zero, 0), vise = CGPoint.zero, quand = TimeInterval.zero
    /// Vrai dans la marge du haut d'une page, faux dans celle du bas, rien ailleurs.
    private func marge(_ d: CGPoint) -> Bool? {
        guard let r = pages.first(where: { $0.contains(d) }), let s = feuille?.situation else { return nil }
        func t(_ k: String) -> CGFloat { CGFloat((s["page." + k] as? NSNumber)?.doubleValue ?? 0) * 72 / 127 }
        let on = { (k: String) in (s["page." + k] as? Bool) == true }
        if d.y - r.minY < max(400, t("TopMargin") + (on("HeaderIsOn") ? t("HeaderHeight") : 0)) { return true }
        return r.maxY - d.y < max(400, t("BottomMargin") + (on("FooterIsOn") ? t("FooterHeight") : 0)) ? false : nil
    }
    @objc private func touche1(_ g: UITapGestureRecognizer) {
        // L'heure du doigt, pas celle où l'iPad s'en occupe : le clavier qui s'ouvre peut le retarder.
        let p = g.location(in: self), proche = quand - dernier.0 < 0.4 && hypot(p.x - dernier.1.x, p.y - dernier.1.y) < 24
        dernier = (quand, p, proche ? dernier.2 % 3 + 1 : 1)
        // Le clavier qui arrive peut déplacer la page entre deux touchers : le second vise le même endroit que le premier.
        if !proche { vise = document(g.location(in: fond)) }
        // Deux touchers dans la marge du haut ou du bas : l'en-tête ou le pied de page, comme dans Word.
        if dernier.2 == 2, !calc, let f = feuille, f.module?.hasSuffix("TextDocument") == true, let haut = marge(vise) {
            dernier.2 = 0; Fiches.entete(f, haut: haut, (self, CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2))); return
        }
        let d = vise, n = !calc && !objet.isNull && !proche && objet.contains(d) && !curseurVisible ? 2 : Int32(dernier.2) // toucher un cadre déjà choisi : on y écrit
        if dessine != nil { return }
        doigt = CACurrentMediaTime()
        if clavier, !isFirstResponder, !proche, !calc, let r = pages.first(where: { $0.contains(d) }), min(d.y - r.minY, r.maxY - d.y) < 1500 {
            sursis = CACurrentMediaTime() + 0.45; DispatchQueue.main.asyncAfter(deadline: .now() + 0.47) { [self] in if window != nil, dessine == nil { becomeFirstResponder() } }
        }
        if clavier { becomeFirstResponder() }
        let m: Int32 = g.modifierFlags.contains(.shift) ? 0x1000 : g.modifierFlags.contains(.command) ? 0x2000 : 0
        if m == 0, let f = feuille, f.module?.hasSuffix("PresentationDocument") == true, !f.dansCadre, dernier.2 > 1 || !objet.isNull && objet.contains(d) && f.cadreChoisi { f.ouvreCadre(); return } // une diapo : le second toucher ouvre le texte
        feuille?.souris(0, a: d, fois: n, bouton: 1, touches: m); feuille?.souris(1, a: d, fois: n, bouton: 1, touches: m)
        if n > 1 { fini() }
    }
    private func fini() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in if Pont.enMain { _ = Pont.surligne(Pont.feutre) } } }
    @objc private func appui(_ g: UILongPressGestureRecognizer) {
        // Sur un objet choisi, garder le doigt posé puis tirer le déplace ; le menu ne vient que si le doigt se lève sans avoir bougé.
        if tenu, g.state == .ended { tenu = false; let p = g.location(in: fond), d = document(p); lieuMenu = p; feuille?.souris(0, a: d, fois: 1, bouton: 4, touches: 0); feuille?.souris(1, a: d, fois: 1, bouton: 4, touches: 0); return }
        if g.state == .cancelled || g.state == .failed { tenu = false }
        guard g.state == .began, dessine == nil else { return }
        if !objet.isNull, objet.contains(document(g.location(in: fond))) { if geste?.state != .changed { tenu = true; UISelectionFeedbackGenerator().selectionChanged() }; return }
        let p = g.location(in: fond), d = document(p), dedans = selection.contains { $0.contains(d) } || objet.contains(d)
        #if ESSAI
        NSLog("ESSAI appui long dedans=%d choix=%d y=%.0f", dedans ? 1 : 0, selection.count, defile.contentOffset.y)
        #endif
        vise = d; doigt = CACurrentMediaTime(); UISelectionFeedbackGenerator().selectionChanged(); if clavier { becomeFirstResponder() }
        if !dedans { for n: Int32 in [1, 2] { feuille?.souris(0, a: d, fois: n, bouton: 1, touches: 0); feuille?.souris(1, a: d, fois: n, bouton: 1, touches: 0) } }
        if dedans || calc { feuille?.souris(0, a: d, fois: 1, bouton: 4, touches: 0); feuille?.souris(1, a: d, fois: 1, bouton: 4, touches: 0) }
        else if Pont.enMain { fini() }
        else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in feuille?.souris(0, a: d, fois: 1, bouton: 4, touches: 0); feuille?.souris(1, a: d, fois: 1, bouton: 4, touches: 0) } } // le mot est choisi : Copier, Couper, Coller
        lieuMenu = p
    }
    private(set) var lieuMenu = CGPoint.zero
    @objc private func clicDroit(_ g: UITapGestureRecognizer) { lieuMenu = g.location(in: fond); let d = document(lieuMenu); feuille?.souris(0, a: d, fois: 1, bouton: 4, touches: 0); feuille?.souris(1, a: d, fois: 1, bouton: 4, touches: 0) }
    func menu(_ m: NSMenu) { m.montre(CGRect(x: lieuMenu.x, y: lieuMenu.y, width: 1, height: 1), fond) }

    private var poigneeObjet = false, tenu = false
    private weak var appuiLong: UIGestureRecognizer?
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { g === geste && o === appuiLong && !objet.isNull && dessine == nil }
    /// Un doigt fait défiler ; il tire un objet choisi, ou écrit au feutre. Le Pencil et la souris choisissent du texte.
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g === geste else { return true }
        let q = pose
        if dessine != nil { return true }
        poigneeObjet = !objet.isNull && (ecran(objet).insetBy(dx: -22, dy: -22).contains(q) || priseSous(q) != nil)
        return poigneeObjet || Pont.enMain || fin1
    }
    private var fin1 = false
    /// Où le doigt s'est vraiment posé : le système ne prévient qu'après une vingtaine de points, et tout prenait ce retard.
    private var pose = CGPoint.zero
    /// Les boutons posés sur la page, pour VoiceOver.
    override var isAccessibilityElement: Bool { get { dessine == nil && objet.isNull && super.isAccessibilityElement } set { super.isAccessibilityElement = newValue } }
    override var accessibilityElements: [Any]? {
        get { var l: [Any] = []; if !objet.isNull, outils.alpha > 0 { if !tourne.isHidden { l.append(tourne) }; l.append(jette) }; if dessine != nil { l.append(ruban) }; return l.isEmpty ? super.accessibilityElements : l } // sinon la page elle-même, avec son clavier
        set { super.accessibilityElements = newValue }
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool { if let v = t.view, v.isDescendant(of: outils) { return false }; if t.phase == .began { quand = t.timestamp }; if g === geste { if g.state == .possible { pose = t.location(in: fond) }; fin1 = t.type != .direct || calc && !cellule.isNull && ecran(cellule).insetBy(dx: -10, dy: -10).contains(t.location(in: fond)) }; return true }
    @objc private func glisse(_ g: UIPanGestureRecognizer) {
        let p = g.location(in: fond), t = CGPoint(x: p.x - pose.x, y: p.y - pose.y); doigt = CACurrentMediaTime(); vise = document(p)
        if dessine != nil { return trace(g, p) }
        if poigneeObjet { return tireObjet(g, p, t) }
        switch g.state {
        case .began: becomeFirstResponder(); feuille?.souris(0, a: document(CGPoint(x: p.x - t.x, y: p.y - t.y)), fois: 1, bouton: 1, touches: 0)
        case .changed: bord(g); feuille?.souris(2, a: document(p), fois: 1, bouton: 1, touches: 0)
        case .ended, .cancelled: feuille?.souris(2, a: document(p), fois: 1, bouton: 1, touches: 0); feuille?.souris(1, a: document(p), fois: 1, bouton: 1, touches: 0); fini()
        default: break
        }
    }

    // MARK: Une forme ou une image choisie

    /// Les vraies poignées de la forme : aux deux bouts d'un trait, sur les côtés tournés d'une forme penchée.
    private static func poignees(_ t: String, _ r: CGRect) -> [CGPoint] {
        guard let e = try? NSRegularExpression(pattern: #""point"\s*:\s*\{\s*"x"\s*:\s*"?(-?\d+)"?\s*,\s*"y"\s*:\s*"?(-?\d+)"#), let k = t.range(of: "\"handles\"") else { return coins(r) }
        let z = String(t[k.lowerBound...]), l = r.insetBy(dx: -400, dy: -400)
        let p: [CGPoint] = e.matches(in: z, range: NSRange(z.startIndex..., in: z)).compactMap { m in guard let a = Range(m.range(at: 1), in: z), let b = Range(m.range(at: 2), in: z), let x = Double(z[a]), let y = Double(z[b]) else { return nil }; return CGPoint(x: x, y: y) }.filter { l.contains($0) }
        return p.count < 2 ? coins(r) : Array(p.prefix(16))
    }
    private func surPage(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * e + marge, y: p.y * e + marge) }
    /// Sur une petite forme, seulement les coins : le milieu reste libre pour la déplacer.
    private var poigneesVues: [CGPoint] {
        let l = prises.map(surPage), r = ecran(objet); guard min(r.width, r.height) < 60, l.count == 8 else { return l }
        return l.filter { a in abs(a.x - r.midX) > 2 && abs(a.y - r.midY) > 2 }
    }
    private func priseSous(_ q: CGPoint) -> CGPoint? {
        let r = ecran(objet), dedans = r.contains(q), loin = dedans ? max(9, min(20, min(r.width, r.height) / 4)) : 30
        return poigneesVues.map { ($0, hypot($0.x - q.x, $0.y - q.y)) }.filter { $0.1 < loin }.min { $0.1 < $1.1 }?.0
    }
    private func retireFantome() { fantome?.removeFromSuperview(); fantome = nil }
    /// La forme suit le doigt pendant le geste ; le moteur la pose à la fin.
    private func tireObjet(_ g: UIPanGestureRecognizer, _ p: CGPoint, _ t: CGPoint) {
        let a = CGPoint(x: p.x - t.x, y: p.y - t.y)
        if g.state == .began {
            #if ESSAI
            NSLog("ESSAI geste sur l'objet : départ %.0f %.0f", a.x, a.y)
            #endif
            tenu = false; depart = ecran(objet); prise = priseSous(a); aimante = false; retireFantome()
            if let v = fond.resizableSnapshotView(from: depart, afterScreenUpdates: false, withCapInsets: .zero) { v.frame = depart; v.alpha = 0.75; v.layer.shadowOpacity = 0.18; v.layer.shadowRadius = 10; v.layer.shadowOffset = CGSize(width: 0, height: 4); v.isUserInteractionEnabled = false; fond.addSubview(v); fantome = v }
            UIView.animate(withDuration: 0.12) { [self] in outils.alpha = 0 }
        }
        guard !depart.isNull else { return }
        var r = depart, but = CGPoint(x: (prise ?? a).x + t.x, y: (prise ?? a).y + t.y)
        if let c = prise, prises.count >= 8, abs(c.x - depart.minX) < 4 || abs(c.x - depart.maxX) < 4 || abs(c.y - depart.minY) < 4 || abs(c.y - depart.maxY) < 4 {
            let gx = abs(c.x - depart.midX) > 2, gy = abs(c.y - depart.midY) > 2
            let x0 = !gx || c.x > depart.midX ? depart.minX : depart.minX + t.x, x1 = gx && c.x > depart.midX ? depart.maxX + t.x : depart.maxX
            let y0 = !gy || c.y > depart.midY ? depart.minY : depart.minY + t.y, y1 = gy && c.y > depart.midY ? depart.maxY + t.y : depart.maxY
            r = CGRect(x: min(x0, x1), y: min(y0, y1), width: max(4, abs(x1 - x0)), height: max(4, abs(y1 - y0)))
        } else if prise == nil {
            r = depart.offsetBy(dx: t.x, dy: t.y)
            // Au milieu de la page, la forme s'aimante.
            if let f = pages.map(ecran).first(where: { $0.contains(CGPoint(x: r.midX, y: r.midY)) }), abs(f.midX - r.midX) < 7 {
                let k = f.midX - r.midX; r.origin.x += k; but.x += k; if !aimante { UISelectionFeedbackGenerator().selectionChanged(); aimante = true }
                let l = CGMutablePath(); l.move(to: CGPoint(x: f.midX, y: f.minY)); l.addLine(to: CGPoint(x: f.midX, y: f.maxY)); encre.lineWidth = 1; encre.path = l
            } else { aimante = false; encre.path = nil }
        }
        CATransaction.begin(); CATransaction.setDisableActions(true); fantome?.frame = r; ronds.path = nil
        let q = CGMutablePath(); if prise != nil && prises.count < 8 { q.move(to: prises.map(surPage).max { hypot($0.x - prise!.x, $0.y - prise!.y) < hypot($1.x - prise!.x, $1.y - prise!.y) } ?? a); q.addLine(to: but) } else { q.addRect(r) }; cadre.path = q; CATransaction.commit()
        if g.state == .changed { bord(g) }
        if g.state == .ended {
            encre.path = nil; encre.lineWidth = 2.5; let de = document(prise ?? a), vers = document(but), avant = objet; feuille?.tire(de: de, vers: vers); depart = .null
            // Il arrive au moteur d'ignorer le geste : on le refait une fois plutôt que de laisser la forme revenir en arrière.
            if hypot(vers.x - de.x, vers.y - de.y) > 60 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [self] in
                guard objet == avant, g.state != .began, g.state != .changed else { return }
                #if ESSAI
                NSLog("ESSAI geste refait")
                #endif
                feuille?.tire(de: de, vers: vers)
            } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [self] in if g.state != .changed, g.state != .began { retireFantome(); decore(); UIView.animate(withDuration: 0.15) { [self] in outils.alpha = objet.isNull ? 0 : 1 } } }
        } else if g.state == .cancelled || g.state == .failed { encre.path = nil; encre.lineWidth = 2.5; depart = .null; retireFantome(); decore(); outils.alpha = objet.isNull ? 0 : 1 }
    }
    private func prepareOutils() {
        outils.axis = .horizontal; outils.alpha = 0; outils.frame = CGRect(x: 0, y: 0, width: 96, height: 44); outils.distribution = .fillEqually
        let m = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial)); m.frame = outils.bounds; m.autoresizingMask = [.flexibleWidth, .flexibleHeight]; m.layer.cornerRadius = 22; m.clipsToBounds = true; m.isUserInteractionEnabled = false; outils.addSubview(m)
        outils.layer.shadowOpacity = 0.14; outils.layer.shadowRadius = 10; outils.layer.shadowOffset = CGSize(width: 0, height: 3)
        let f = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        tourne.image = UIImage(systemName: "arrow.trianglehead.2.clockwise.rotate.90", withConfiguration: f) ?? UIImage(systemName: "rotate.right", withConfiguration: f); tourne.contentMode = .center; tourne.tintColor = .label; tourne.isUserInteractionEnabled = true
        tourne.isAccessibilityElement = true; tourne.accessibilityTraits = .button; tourne.accessibilityLabel = "Tourner la forme"
        tourne.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(rotation))); tourne.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(quart)))
        jette.setImage(UIImage(systemName: "trash", withConfiguration: f), for: .normal); jette.tintColor = .systemRed; jette.accessibilityLabel = "Supprimer la forme"
        jette.addAction(UIAction { [weak self] _ in self?.feuille?.touche(1286, dans: 0) }, for: .touchUpInside)
        outils.addArrangedSubview(tourne); outils.addArrangedSubview(jette); fond.addSubview(outils)
    }
    private var angle: Double { (feuille?.objetChoisi["angle"] as? NSNumber)?.doubleValue ?? 0 }
    /// Un toucher : un quart de tour. En tirant : l'angle qu'on veut, par crans de 15 degrés.
    @objc private func quart() { doigt = CACurrentMediaTime(); feuille?.regleObjet(["angle": (angle + 270).truncatingRemainder(dividingBy: 360)]) }
    @objc private func rotation(_ g: UIPanGestureRecognizer) {
        doigt = CACurrentMediaTime(); let r = ecran(objet)
        if g.state == .began {
            angle0 = angle; cran = 0; retireFantome()
            if let v = fond.resizableSnapshotView(from: r, afterScreenUpdates: false, withCapInsets: .zero) { v.frame = r; v.alpha = 0.8; v.isUserInteractionEnabled = false; fond.addSubview(v); fantome = v }
        }
        let k = Int((g.translation(in: fond).x / 2.2 / 15).rounded()); if k != cran { cran = k; UISelectionFeedbackGenerator().selectionChanged() }
        fantome?.transform = CGAffineTransform(rotationAngle: CGFloat(cran) * .pi / 12)
        CATransaction.begin(); CATransaction.setDisableActions(true); cadre.path = nil; ronds.path = nil; CATransaction.commit()
        if g.state == .ended, cran != 0 { feuille?.regleObjet(["angle": (angle0 - Double(cran) * 15 + 720).truncatingRemainder(dividingBy: 360)]); DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [self] in retireFantome(); decore() } }
        else if g.state == .ended || g.state == .cancelled { retireFantome(); decore() }
    }

    // MARK: Dessiner au doigt

    private var dessine: Bool?, points: [CGPoint] = [] // fermé ou non
    private lazy var ruban: UIButton = {
        var c = UIButton.Configuration.borderedProminent(); c.title = "Dessinez sur la page. Terminé"; c.image = UIImage(systemName: "checkmark"); c.imagePadding = 8; c.cornerStyle = .capsule; c.buttonSize = .large
        let b = UIButton(configuration: c, primaryAction: UIAction { [weak self] _ in self?.finDessin() }); b.accessibilityLabel = "Terminer le dessin"; addSubview(b); return b
    }()
    func dessinez(ferme: Bool) {
        dessine = ferme; resignFirstResponder(); outils.alpha = 0; let t = ruban.intrinsicContentSize
        ruban.frame = CGRect(x: (bounds.width - t.width) / 2, y: 14, width: t.width, height: t.height); ruban.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]; ruban.isHidden = false; bringSubviewToFront(ruban)
    }
    private func finDessin() { dessine = nil; points = []; encre.path = nil; ruban.isHidden = true; outils.alpha = objet.isNull || calc ? 0 : 1 }
    private func trace(_ g: UIPanGestureRecognizer, _ p: CGPoint) {
        if g.state == .began { points = [pose] }
        if let d = points.last, hypot(p.x - d.x, p.y - d.y) > 1.5 { points.append(p) }
        let l = CGMutablePath(); if let a = points.first { l.move(to: a); for i in points.indices.dropFirst() { let b = points[i - 1], c = points[i]; l.addQuadCurve(to: CGPoint(x: (b.x + c.x) / 2, y: (b.y + c.y) / 2), control: b) }; l.addLine(to: points.last!) }
        if dessine == true, g.state == .ended { l.closeSubpath() }
        CATransaction.begin(); CATransaction.setDisableActions(true); encre.path = l; CATransaction.commit()
        guard g.state == .ended else { if g.state == .cancelled { points = []; encre.path = nil }; return }
        defer { points = [] }
        guard points.count > 2, let k = pages.firstIndex(where: { ecran($0).contains(points[0]) }) else { encre.path = nil; return }
        let o = pages[k], n = points.indices.map { i -> CGPoint in let a = points[max(0, i - 1)], b = points[i], c = points[min(points.count - 1, i + 1)]; return CGPoint(x: (a.x + 2 * b.x + c.x) / 4, y: (a.y + 2 * b.y + c.y) / 4) } // un trait adouci
        feuille?.regle("Dessin", avec: ["ferme": dessine == true, "page": k + 1, "points": n.flatMap { q -> [Int] in [Int((((q.x - marge) / e - o.minX) * 127 / 72).rounded()), Int((((q.y - marge) / e - o.minY) * 127 / 72).rounded())] }])
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in if points.isEmpty { encre.path = nil } }
    }

    @objc private func poignee(_ g: UIPanGestureRecognizer) {
        guard let v = g.view else { return }
        doigt = CACurrentMediaTime(); if g.state == .changed { bord(g) }
        let p = g.location(in: fond); v.center = p; vise = document(p)
        feuille?.choisis(v === debut ? 0 : 1, a: document(CGPoint(x: p.x, y: p.y + (v === debut ? 12 : -12))))
        if g.state == .ended { fini(); decore() }
    }
}

/// Une boîte de dialogue du moteur, dessinée par lui.
final class VueDialogue: Saisie {
    private var i: UIImage?, touche = Date.distantPast
    /// Le clavier vient quand on touche une case où écrire, pas pour un bouton.
    func ecrit(_ oui: Bool) { if oui { if Date().timeIntervalSince(touche) < 1.5 { becomeFirstResponder() } } else { resignFirstResponder() } }
    override init(frame: CGRect) { super.init(frame: frame); isOpaque = true; backgroundColor = .white; autocapitalizationType = .none }
    required init?(coder: NSCoder) { nil }
    var taille = CGSize.zero
    private static let rendu = DispatchQueue(label: "app.plume.dialogues", qos: .userInteractive)
    private var attend = false
    func peins() {
        guard let feuille, !attend, taille.width > 0 else { return }
        attend = true; let c = cible, t = taille, e = 2.0
        Self.rendu.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            DispatchQueue.main.async { self?.attend = false }
            let i = feuille.image(de: c, taille: t, echelle: e)
            DispatchQueue.main.async { if let i { self?.layer.contents = i.cgImage; self?.i = i } }
        }
    }
    private func lieu(_ t: Set<UITouch>) -> CGPoint { let p = t.first?.location(in: self) ?? .zero; return CGPoint(x: p.x * taille.width / max(1, bounds.width), y: p.y * taille.height / max(1, bounds.height)) }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { touche = Date(); feuille?.souris(0, dans: cible, a: lieu(t), fois: Int32(min(2, t.first?.tapCount ?? 1))) }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { feuille?.souris(2, dans: cible, a: lieu(t), fois: 1) }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { feuille?.souris(1, dans: cible, a: lieu(t), fois: 1); peins() }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { touchesEnded(t, with: e) }
}
