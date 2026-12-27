# Une vraie souris pour les essais : glisse x1 y1 x2 y2 [secondes d'appui avant de relâcher]
cat > /tmp/glisse.swift <<'S'
import CoreGraphics
import Foundation
func e(_ t: CGEventType, _ x: Double, _ y: Double) { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)?.post(tap: .cghidEventTap); usleep(40000) }
let a = CommandLine.arguments.dropFirst().compactMap(Double.init)
e(.mouseMoved, a[0], a[1]); e(.leftMouseDown, a[0], a[1])
if a[0] != a[2] || a[1] != a[3] { for i in 1...12 { let t = Double(i) / 12; e(.leftMouseDragged, a[0] + (a[2] - a[0]) * t, a[1] + (a[3] - a[1]) * t) } }
if a.count > 4 { usleep(UInt32(a[4] * 1_000_000)) }
e(.leftMouseUp, a[2], a[3])
S
swiftc -o /tmp/glisse /tmp/glisse.swift &
cat > /tmp/droit.swift <<'S'
import CoreGraphics
import Foundation
let a = CommandLine.arguments.dropFirst().compactMap(Double.init), p = CGPoint(x: a[0], y: a[1])
for (t, b) in [(CGEventType.mouseMoved, CGMouseButton.left), (.rightMouseDown, .right), (.rightMouseUp, .right)] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: b)?.post(tap: .cghidEventTap); usleep(80000) }
S
swiftc -o /tmp/droit /tmp/droit.swift; wait %1 2>/dev/null; true
# presse « Nom » : clique au milieu de la pièce qui porte ce nom, où qu'elle soit.
cat > /tmp/presse.swift <<'P'
import AppKit
let a = CommandLine.arguments, nom = a[1], droit = a.count > 2
let pid = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == "app.plume.suite" }.last?.processIdentifier ?? 0
func lit(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
var file: [AXUIElement] = (lit(AXUIElementCreateApplication(pid), "AXWindows") as? [AXUIElement]) ?? [], n = 0, bons: [(CGRect, String)] = []
while !file.isEmpty && n < 6000 {
    let e = file.removeFirst(); n += 1
    let role = lit(e, "AXRole") as? String ?? ""
    if ["AXTextArea", "AXTable", "AXScrollBar"].contains(role) { continue }
    if ["AXDescription", "AXTitle", "AXValue", "AXHelp"].contains(where: { (lit(e, $0) as? String) == nom }) {
        var p = CGPoint.zero, s = CGSize.zero
        if let x = lit(e, "AXPosition"), let y = lit(e, "AXSize") { AXValueGetValue(x as! AXValue, .cgPoint, &p); AXValueGetValue(y as! AXValue, .cgSize, &s) }
        if s.width > 0 { bons.append((CGRect(origin: p, size: s), role)) }
    }
    file += (lit(e, "AXChildren") as? [AXUIElement]) ?? []
}
guard let b = bons.first(where: { $0.1.contains("Button") }) ?? bons.first else { print("introuvable :", nom, "sur", n, "confiance", AXIsProcessTrusted()); exit(0) }
let c = CGPoint(x: b.0.midX, y: b.0.midY); print("presse", nom, b.1, Int(c.x), Int(c.y))
for t in [CGEventType.mouseMoved, droit ? .rightMouseDown : .leftMouseDown, droit ? .rightMouseUp : .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: c, mouseButton: droit ? .right : .left)?.post(tap: .cghidEventTap); usleep(90000) }
P
swiftc -O -o /tmp/presse /tmp/presse.swift
va() { /tmp/presse "$@"; sleep 1.3; }
