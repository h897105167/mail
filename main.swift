// Which way keeps a window's three buttons where a taller toolbar row wants them?
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
let out = CommandLine.arguments[1], tag = CommandLine.arguments[2]
let wanted = Set(CommandLine.arguments[3].split(separator: ",").map(String.init))
func log(_ s: String) { print(s) }
@MainActor func pause(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
func post(_ t: CGEventType, _ p: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!.post(tap: .cghidEventTap)
}
func run(_ path: String, _ args: [String]) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    try? p.run(); p.waitUntilExit()
}

final class Content: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ r: NSRect) { NSColor.textBackgroundColor.setFill(); bounds.fill() }
    override func mouseDown(with e: NSEvent) { log("    the content got the click at \(e.locationInWindow)") }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
}

let band: CGFloat = 44, x0: CGFloat = 20

@MainActor final class Case {
    let w: NSWindow
    var native: [NSPoint] = []
    var tokens: [NSObjectProtocol] = []
    var applied = 0
    var busy = false
    init(_ name: String) {
        w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 700, height: 420),
                     styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovable = false
        w.title = name
        w.contentView = Content()
        w.collectionBehavior = [.fullScreenPrimary]
    }
    var buttons: [NSView] { [.closeButton, .miniaturizeButton, .zoomButton].compactMap { w.standardWindowButton($0) } }
    var container: NSView { buttons[0].superview!.superview! }
    var frame: NSView { w.contentView!.superview! }
    func hand() {
        busy = true
        defer { busy = false }
        if native.isEmpty { native = buttons.map { $0.frame.origin } }
        applied += 1
        let c = container
        var f = c.frame
        f.size.height = band
        f.origin.y = w.frame.height - band
        c.frame = f
        for (b, o) in zip(buttons, native) {
            b.setFrameOrigin(NSPoint(x: x0 + o.x - native[0].x, y: ((band - b.frame.height) / 2).rounded()))
        }
    }
    func watch() {
        for v in [container] + buttons {
            v.postsFrameChangedNotifications = true
            tokens.append(NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: v, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.busy, !self.w.styleMask.contains(.fullScreen) else { return }
                    self.hand()
                }
            })
        }
    }
    func rects() -> [NSRect] { buttons.map { frame.convert($0.bounds, from: $0) } }
    func hover() -> [NSRect] {
        let h = rects()[0].height
        return frame.trackingAreas.filter { ($0.owner as AnyObject?) === frame && abs($0.rect.height - h) < 0.6 }.map(\.rect)
    }
    func top(_ r: NSRect) -> String {
        let y = frame.isFlipped ? r.minY : frame.bounds.height - r.maxY
        return "(\(r.minX),\(y) \(r.width)x\(r.height))"
    }
    func report(_ label: String) {
        let r = rects()
        let centres = r.map { b -> String in
            "\(b.midX),\(frame.isFlipped ? b.midY : frame.bounds.height - b.midY)"
        }.joined(separator: " ")
        let all = r[0].union(r[2])
        let h = hover()
        log("  \(label): centres \(centres) | container \(container.frame.height) high | title bar \(w.frame.height - w.contentLayoutRect.height) | hover \(h.map(top)) \(h.contains(all) ? "OK" : "not on the buttons \(top(all))")")
    }
    func hits() {
        let rows: [CGFloat] = [8, 22, 38], columns: [CGFloat] = [120, 300, 500, 690]
        for y in rows {
            let down: CGFloat = frame.isFlipped ? y : frame.bounds.height - y
            let found = columns.map { x -> String in
                let v = frame.hitTest(NSPoint(x: x, y: down))
                return "\(Int(x)): \(v.map { String(describing: type(of: $0)) } ?? "nothing")"
            }
            log("  what is under the pointer \(Int(y)) px down: \(found.joined(separator: ", "))")
        }
    }
    func shot(_ name: String) {
        let f = w.frame, H = NSScreen.screens[0].frame.height
        run("/usr/sbin/screencapture", ["-x", "-t", "png", "-R\(Int(f.minX)),\(Int(H - f.maxY)),220,90", "\(out)/\(tag)-\(name).png"])
    }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w.frame.minX + x, y: NSScreen.screens[0].frame.height - w.frame.maxY + y) }
    func sidebar() {
        let inside = NSViewController(); inside.view = NSView()
        let item = NSSplitViewItem(sidebarWithViewController: inside)
        item.canCollapse = false
        let split = NSSplitViewController(); split.addSplitViewItem(item)
        let ground = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: w.contentView!.bounds.height))
        ground.autoresizingMask = [.height]
        split.view.frame = ground.bounds
        split.view.autoresizingMask = [.width, .height]
        ground.addSubview(split.view)
        w.contentView!.addSubview(ground, positioned: .below, relativeTo: nil)
        item.maximumThickness = 240; item.minimumThickness = 240
        ground.layoutSubtreeIfNeeded()
        keep.append(split)
    }
    var keep: [AnyObject] = []

    /// What AppKit does to the buttons at moments of its own. `again` puts them back by hand before each.
    func moments(again: Bool) async {
        func check(_ label: String, _ wait: UInt64 = 400, _ act: () async -> Void) async {
            if again { hand() }
            let before = applied
            await act()
            report("\(label), at once")
            await pause(wait)
            report("\(label), later" + (tokens.isEmpty ? "" : " [put back \(applied - before) times]"))
        }
        await check("our sidebar goes in") { sidebar() }
        await check("dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        await check("light") { NSApp.appearance = NSAppearance(named: .aqua) }
        await check("a new title") { w.title = "Another title" }
        let other = NSWindow(contentRect: NSRect(x: 40, y: 60, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        await check("another window in front") { other.makeKeyAndOrderFront(nil) }
        await check("in front again") { other.orderOut(nil); w.makeKeyAndOrderFront(nil) }
        await check("a larger size") { var f = w.frame; f.size.width += 60; f.size.height += 40; w.setFrame(f, display: true) }
        await check("the edge dragged by the pointer", 700) {
            let from = point(w.frame.width, w.frame.height)
            post(.mouseMoved, from); await pause(150); post(.leftMouseDown, from); await pause(80)
            for i in 1...10 { post(.leftMouseDragged, CGPoint(x: from.x - CGFloat(i * 5), y: from.y - CGFloat(i * 3))); await pause(20) }
            post(.leftMouseUp, CGPoint(x: from.x - 50, y: from.y - 30)); await pause(200)
        }
        await check("full screen", 200) { w.toggleFullScreen(nil); await pause(2200) }
        await check("out of full screen", 300) { w.toggleFullScreen(nil); await pause(2200) }
        await check("minimised and back", 1200) { w.miniaturize(nil); await pause(1200); w.deminiaturize(nil) }
    }
    func done() { for t in tokens { NotificationCenter.default.removeObserver(t) }; w.orderOut(nil) }
}

@MainActor func start(_ name: String) async -> Case {
    log("== \(tag) \(name)")
    let c = Case(name)
    c.w.makeKeyAndOrderFront(nil)
    await pause(400)
    c.report("as AppKit places them")
    return c
}

@MainActor func all() async {
    if wanted.contains("hand") {
        let c = await start("moved by hand, put back only when we hear of it")
        await c.moments(again: true)
        c.hand()
        let spots: [(String, CGFloat, CGFloat)] = [("a", 27, 17), ("b", 27, 27), ("c", 38.5, 22), ("d", 73, 27)]
        for (n, x, y) in spots {
            post(.mouseMoved, c.point(300, 300)); await pause(200)
            post(.mouseMoved, c.point(x, y)); await pause(350)
            c.shot("hand-pointer-\(n)")
        }
        c.done()
    }
    if wanted.contains("watch") {
        let c = await start("moved by hand and watched")
        c.hand(); c.watch()
        await c.moments(again: false)
        c.done()
    }
    if wanted.contains("hover") {
        let c = await start("ways to move the hover area")
        c.hand(); c.report("moved")
        let f = c.frame, w = c.w
        let ways: [(String, () -> Void)] = [
            ("updateTrackingAreas of the frame", { f.updateTrackingAreas() }),
            ("updateTrackingAreas of container and buttons", { c.container.updateTrackingAreas(); c.buttons.forEach { $0.updateTrackingAreas() } }),
            ("cursor rects", { w.invalidateCursorRects(for: f); w.resetCursorRects() }),
            ("a live resize's start and end", { f.viewWillStartLiveResize(); f.viewDidEndLiveResize() }),
            ("the window's own frame again", { w.setFrame(w.frame, display: true) }),
            ("a frame one point larger and back", { var r = w.frame; r.size.height += 1; w.setFrame(r, display: false); r.size.height -= 1; w.setFrame(r, display: false); c.hand() }),
            ("the style mask again", { w.styleMask.remove(.resizable); w.styleMask.insert(.resizable); c.hand() }),
            ("movable on and off", { w.isMovable = true; w.isMovable = false }),
            ("ignoresMouseEvents on and off", { w.ignoresMouseEvents = true; w.ignoresMouseEvents = false }),
            ("the private call", { let s = NSSelectorFromString("_updateMouseTracking"); if f.responds(to: s) { f.perform(s) } else { log("    has no _updateMouseTracking") } }),
        ]
        for (name, way) in ways {
            // Back to a stale area: AppKit's place, its own rebuild, then ours.
            c.container.frame.size.height = 32; c.container.frame.origin.y = w.frame.height - 32
            for (b, o) in zip(c.buttons, c.native) { b.setFrameOrigin(o) }
            let s = NSSelectorFromString("_updateMouseTracking"); if f.responds(to: s) { f.perform(s) }
            c.hand()
            way()
            c.report(name)
            await pause(120)
            c.report(name + ", later")
        }
        c.done()
    }
    if wanted.contains("accessory") {
        let sides: [(String, NSLayoutConstraint.Attribute, Bool)] = [("left", .left, false), ("right", .right, false), ("left, adjusts itself", .left, true)]
        for (name, side, auto) in sides {
            let c = await start("a title bar accessory \(band) high, \(name)")
            let vc = NSTitlebarAccessoryViewController()
            vc.view = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: band))
            vc.layoutAttribute = side
            vc.automaticallyAdjustsSize = auto
            c.w.addTitlebarAccessoryViewController(vc)
            c.report("added, at once"); await pause(400); c.report("added, later")
            c.hits()
            if name == "left" { await c.moments(again: false); c.hits() }
            c.done()
        }
    }
    if wanted.contains("toolbar") {
        let styles: [(String, NSWindow.ToolbarStyle)] = [("unified", .unified), ("compact", .unifiedCompact)]
        for (name, style) in styles {
            let c = await start("an empty toolbar, \(name)")
            c.w.toolbar = NSToolbar(identifier: "t"); c.w.toolbarStyle = style
            c.report("added, at once"); await pause(400); c.report("added, later")
            c.hits()
            post(.mouseMoved, c.point(300, 22)); post(.leftMouseDown, c.point(300, 22)); await pause(60); post(.leftMouseUp, c.point(300, 22)); await pause(200)
            c.shot("toolbar-\(name)")
            if name == "unified" { await c.moments(again: false) }
            c.done()
        }
    }
    log("== done")
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.appearance = NSAppearance(named: .aqua)
app.activate(ignoringOtherApps: true)
Task { @MainActor in await all() }
app.run()
