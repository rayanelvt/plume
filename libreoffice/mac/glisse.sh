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
