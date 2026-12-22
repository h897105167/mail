// What AppKit says of a window's zoomed state on the way into full screen and out of it, and what
// winit's handling makes of the window: it notes isZoomed as full screen begins and zooms the window
// when that differs at the end.
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
@MainActor func pause(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
func text(_ r: NSRect) -> String { "(\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height)))" }

@MainActor final class Delegate: NSObject, NSWindowDelegate {
    let like: String
    var zoomed = false, last = "", entered = false, left = false, full = false
    init(_ like: String) { self.like = like }
    func note(_ name: String, _ w: NSWindow) {
        let line = "zoomed \(w.isZoomed) frame \(text(w.frame)) bit \(w.styleMask.contains(.fullScreen))"
        if line != last || !name.hasPrefix("resize") { print("    \(name): \(line)") }
        last = line
    }
    func windowWillEnterFullScreen(_ n: Notification) { let w = n.object as! NSWindow; note("will enter", w); zoomed = w.isZoomed; full = true }
    func windowDidEnterFullScreen(_ n: Notification) { note("did enter", n.object as! NSWindow); entered = true }
    func windowWillExitFullScreen(_ n: Notification) { note("will exit", n.object as! NSWindow) }
    func windowDidExitFullScreen(_ n: Notification) {
        let w = n.object as! NSWindow
        note("did exit", w)
        full = false
        if like == "winit" {
            let mask = w.styleMask
            w.styleMask = mask
            w.makeFirstResponder(w.contentView)
            note("mask set", w)
            if w.isZoomed != zoomed { print("    winit zooms, it noted \(zoomed)"); w.zoom(nil); note("after zoom", w) }
        }
        left = true
    }
    func windowDidResize(_ n: Notification) { note("resize", n.object as! NSWindow) }
}

@MainActor func one(_ kind: String, _ frame: NSRect, _ like: String, _ way: String) async {
    print("== \(kind) \(text(frame)) handled like \(like), by \(way)")
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
        styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.collectionBehavior.insert(.fullScreenPrimary)
    if kind != "system" { w.styleMask.insert(.fullSizeContentView); w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden }
    if kind == "toolbar" { let t = NSToolbar(identifier: "row"); t.displayMode = .iconOnly; w.toolbarStyle = .unified; w.toolbar = t }
    let d = Delegate(like); w.delegate = d
    w.setFrame(frame, display: true)
    w.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    await pause(700)
    let before = w.frame
    print("    screen \(text(w.screen!.frame)) free \(text(w.screen!.visibleFrame)) min \(w.contentMinSize)")
    d.note("shown", w)
    if way == "toggle" { w.toggleFullScreen(nil) } else { AXUIElementSetAttributeValue(axWindow(), "AXFullScreen" as CFString, kCFBooleanTrue) }
    for _ in 0..<60 { if d.entered { break }; await pause(100) }
    await pause(900)
    d.note("in full screen", w)
    if way == "toggle" { w.toggleFullScreen(nil) } else { AXUIElementSetAttributeValue(axWindow(), "AXFullScreen" as CFString, kCFBooleanFalse) }
    for _ in 0..<60 { if d.left { break }; await pause(100) }
    await pause(900)
    d.note("left", w)
    print(w.frame == before ? "OK  the window is as before" : "NO  the window was \(text(before)) and is \(text(w.frame))")
    w.orderOut(nil); w.close()
    await pause(300)
}
func axWindow() -> AXUIElement {
    var v: AnyObject?
    AXUIElementCopyAttributeValue(AXUIElementCreateApplication(getpid()), kAXWindowsAttribute as CFString, &v)
    return (v as! [AXUIElement])[0]
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
Task { @MainActor in
    await pause(500)
    let free = NSScreen.main!.visibleFrame
    let small = NSRect(x: 100, y: free.minY + 90, width: 700, height: 420)
    let large = NSRect(x: 10, y: free.minY + 12, width: free.width - 24, height: free.height - 15)
    for (kind, frame, like) in [("system", small, "nothing"), ("system", small, "winit"), ("system", large, "nothing"), ("system", large, "winit"),
                                ("toolbar", small, "winit"), ("toolbar", large, "winit"), ("plain full size", large, "winit")] {
        await one(kind, frame, like, "toggle")
    }
    exit(0)
}
app.run()
