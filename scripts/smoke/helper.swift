// scripts/smoke.sh'in yardımcısı. Koordinatlar nokta, sol üst köşe orijinli (CGWindow düzlemi).
//   wins                          ekrandaki DockPet pencereleri: kimlik x y g y katman [tam] (tam: bir ekranı kaplıyor)
//   unlocked                      ekran açıksa 0, kilitliyse 1 ile çıkar
//   nudge                         imleci oynatmadan fare olayı gönderir (sistemin boşta süresi sıfırlanır)
//   drag x1 y1 x2 y2              basıp adım adım sürükler, bırakır, imleci geri koyar
//   window x y w h saniye         düz renkli çerçevesiz pencere (pencere oyunları için); süre dolunca kapanır
//   dragsrc dosya x y saniye      120×80 pencere; drag ile içinden çekilince dosyayı sürükler
import AppKit

let a = Array(CommandLine.arguments.dropFirst())
func num(_ i: Int) -> Double {
    guard i < a.count, let v = Double(a[i]) else { FileHandle.standardError.write("helper: eksik/yanlış sayı\n".data(using: .utf8)!); exit(2) }
    return v
}
let src = CGEventSource(stateID: .hidSystemState)
func mouse(_ t: CGEventType, _ p: CGPoint) {
    CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
}
/// CG düzlemindeki dikdörtgeni Cocoa'ya çevirir (ana ekranın yüksekliğine göre)
func cocoa(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> NSRect {
    NSRect(x: x, y: (NSScreen.screens.first?.frame.height ?? 0) - y - h, width: w, height: h)
}
func show(_ r: NSRect, _ secs: Double, _ view: NSView? = nil) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let w = NSWindow(contentRect: r, styleMask: [.borderless], backing: .buffered, defer: false)
    w.backgroundColor = NSColor(calibratedRed: 0.35, green: 0.55, blue: 0.85, alpha: 1)
    if let view { w.contentView = view; w.level = .floating }
    w.orderFrontRegardless()
    DispatchQueue.main.asyncAfter(deadline: .now() + secs) { exit(0) }
    app.run()
    exit(0)
}
final class DragSource: NSView, NSDraggingSource {
    var url: URL!
    override func draw(_ r: NSRect) { NSColor.systemOrange.setFill(); r.fill() }
    func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation { .copy }
    override func mouseDown(with e: NSEvent) {
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(NSRect(x: 30, y: 10, width: 60, height: 60), contents: NSWorkspace.shared.icon(forFile: url.path))
        beginDraggingSession(with: [item], event: e, source: self)
    }
}

switch a.first {
case "wins":
    let screens = NSScreen.screens.map(\.frame.size)
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list where (w[kCGWindowOwnerName as String] as? String) == "DockPet" {
        guard let b = w[kCGWindowBounds as String] as? [String: CGFloat], let id = w[kCGWindowNumber as String] as? Int else { continue }
        let size = CGSize(width: b["Width"]!, height: b["Height"]!)
        print(id, Int(b["X"]!), Int(b["Y"]!), Int(size.width), Int(size.height), w[kCGWindowLayer as String] ?? 0,
              screens.contains(size) ? "tam" : "")
    }
case "unlocked":
    let d = (CGSessionCopyCurrentDictionary() as? [String: Any]) ?? [:]
    exit((d["CGSSessionScreenIsLocked"] as? Bool ?? false) ? 1 : 0)
case "nudge":
    mouse(.mouseMoved, CGEvent(source: nil)!.location)
    usleep(200_000)
case "drag":
    let from = CGPoint(x: num(1), y: num(2)), to = CGPoint(x: num(3), y: num(4)), back = CGEvent(source: nil)!.location
    mouse(.mouseMoved, from); usleep(200_000)
    mouse(.leftMouseDown, from); usleep(150_000)
    for i in 1...40 {
        let u = CGFloat(i) / 40
        mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * u, y: from.y + (to.y - from.y) * u)); usleep(25_000)
    }
    usleep(400_000)
    mouse(.leftMouseUp, to); usleep(300_000)
    mouse(.mouseMoved, back)
case "window":
    show(cocoa(num(1), num(2), num(3), num(4)), num(5))
case "dragsrc":
    guard a.count > 1 else { exit(2) }
    let v = DragSource(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
    v.url = URL(fileURLWithPath: a[1])
    show(cocoa(num(2), num(3), 120, 80), num(4), v)
default:
    print("kullanım: helper wins | unlocked | nudge | drag x1 y1 x2 y2 | window x y w h sn | dragsrc dosya x y sn")
    exit(2)
}
