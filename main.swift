// What an empty toolbar does to a window whose content fills all of it.
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
let out = CommandLine.arguments[1], tag = CommandLine.arguments[2]
let wanted = Set(CommandLine.arguments[3].split(separator: ",").map(String.init))
func log(_ s: String) { print(s) }
@MainActor func pause(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
func post(_ t: CGEventType, _ p: CGPoint, _ b: CGMouseButton = .left, clicks: Int64 = 1) {
    let e = CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: b)!
    e.setIntegerValueField(.mouseEventClickState, value: clicks)
    e.post(tap: .cghidEventTap)
}
func run(_ path: String, _ args: [String]) {
    let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    try? p.run(); p.waitUntilExit()
}
func picture(_ name: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
    run("/usr/sbin/screencapture", ["-x", "-t", "png", "-R\(x),\(y),\(w),\(h)", "\(out)/\(tag)-\(name).png"])
}

final class Content: NSView {
    var color = NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1)
    var clear: CGFloat = 0
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    var row = false
    override func draw(_ r: NSRect) {
        color.setFill(); NSRect(x: clear, y: 0, width: bounds.width - clear, height: bounds.height).fill()
        guard row else { return }
        NSColor(white: 0.90, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: bounds.width, height: 52).fill()
        for i in 0..<9 { ("Label \(i)" as NSString).draw(at: NSPoint(x: 12 + CGFloat(i) * 60, y: 18), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black]) }
        for i in 0..<9 { ("Content \(i)" as NSString).draw(at: NSPoint(x: 12 + CGFloat(i) * 80, y: 70), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black]) }
    }
    func say(_ what: String, _ e: NSEvent) { log("    the content got \(what) (\(e.clickCount)) at \(Int(e.locationInWindow.x)),\(Int(bounds.height - e.locationInWindow.y)) from the top") }
    override func mouseDown(with e: NSEvent) { say("a press", e) }
    override func mouseDragged(with e: NSEvent) { say("a drag", e) }
    override func rightMouseDown(with e: NSEvent) { say("a right press", e) }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
}
final class Ghost: NSView {
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
}
final class Items: NSObject, NSToolbarDelegate {
    let height: CGFloat
    init(_ h: CGFloat) { height = h }
    let id = NSToolbarItem.Identifier("row")
    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { [id] }
    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { [id] }
    func toolbar(_ t: NSToolbar, itemForItemIdentifier i: NSToolbarItem.Identifier, willBeInsertedIntoToolbar f: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: i)
        let v = Ghost(frame: NSRect(x: 0, y: 0, width: 1, height: height))
        v.widthAnchor.constraint(equalToConstant: 1).isActive = true
        v.heightAnchor.constraint(equalToConstant: height).isActive = true
        item.view = v
        item.isBordered = false
        return item
    }
}

@MainActor final class Case {
    let w: NSWindow
    let content = Content()
    var keep: [AnyObject] = []
    var tokens: [NSObjectProtocol] = []
    init(_ name: String) {
        log("== \(tag) \(name)")
        w = NSWindow(contentRect: NSRect(x: 150, y: 150, width: 700, height: 420),
                     styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovable = false
        w.title = name
        w.isOpaque = false
        w.backgroundColor = .clear
        w.contentView = content
        w.collectionBehavior = [.fullScreenPrimary]
    }
    var buttons: [NSView] { [.closeButton, .miniaturizeButton, .zoomButton].compactMap { w.standardWindowButton($0) } }
    var container: NSView { buttons[0].superview!.superview! }
    var frame: NSView { w.contentView!.superview! }
    func toolbar(_ style: NSWindow.ToolbarStyle, item: CGFloat? = nil) {
        let t = NSToolbar(identifier: item.map { "t\($0)" } ?? "t")
        t.displayMode = .iconOnly
        if let item { let d = Items(item); keep.append(d); t.delegate = d }
        w.toolbar = t; w.toolbarStyle = style
    }
    func where_() -> String {
        let r = buttons.map { frame.convert($0.bounds, from: $0) }
        let down = { (b: NSRect) -> CGFloat in self.frame.isFlipped ? b.midY : self.frame.bounds.height - b.midY }
        let all = r[0].union(r[2])
        let areas = frame.trackingAreas.filter { ($0.owner as AnyObject?) === frame && abs($0.rect.height - all.height) < 0.6 }.map(\.rect)
        return "first button's middle \(r[0].midX),\(down(r[0])), \(r[1].midX - r[0].midX) apart, \(r[0].width) wide | container \(container.frame.height) | title bar \(w.frame.height - w.contentLayoutRect.height) | hover \(areas.contains(all) ? "OK" : "WRONG")"
    }
    var top: CGFloat { NSScreen.screens[0].frame.height - w.frame.maxY }
    func shot(_ name: String, _ width: Int = 260, _ height: Int = 90, margin: Int = 0) {
        picture(name, Int(w.frame.minX) - margin, Int(top) - margin, width + margin, height + margin)
    }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w.frame.minX + x, y: top + y) }
    func sidebar(_ width: CGFloat = 240) {
        let inside = NSViewController(); inside.view = NSView()
        let item = NSSplitViewItem(sidebarWithViewController: inside)
        item.canCollapse = false
        let split = NSSplitViewController(); split.addSplitViewItem(item)
        let ground = NSView(frame: NSRect(x: 0, y: 0, width: width, height: content.bounds.height))
        ground.autoresizingMask = [.height]
        split.view.frame = ground.bounds
        split.view.autoresizingMask = [.width, .height]
        ground.addSubview(split.view)
        content.addSubview(ground, positioned: .below, relativeTo: nil)
        item.maximumThickness = width; item.minimumThickness = width
        ground.layoutSubtreeIfNeeded()
        keep.append(split)
        content.clear = width; content.needsDisplay = true
    }
    func show() async { w.makeKeyAndOrderFront(nil); await pause(350) }
    func done() async { for t in tokens { NotificationCenter.default.removeObserver(t) }; w.orderOut(nil); await pause(80) }
}

@MainActor func geometry() async {
    let plain = Case("no toolbar"); await plain.show(); log("  \(plain.where_())"); await plain.done()
    let styles: [(String, NSWindow.ToolbarStyle)] = [("unified", .unified), ("compact", .unifiedCompact)]
    for (name, style) in styles {
        for item in [nil, 20, 24, 28, 32, 36, 40, 44, 48, 52] as [CGFloat?] {
            let c = Case("toolbar \(name), item \(item.map { "\(Int($0)) high" } ?? "none")")
            c.toolbar(style, item: item)
            await c.show()
            log("  \(c.where_())")
            if item == nil || item == 44 { c.shot("geometry-\(name)-\(item.map { "\(Int($0))" } ?? "none")") }
            await c.done()
        }
    }
}

/// Ways to have no toolbar in full screen, and what comes back after it.
final class Hides: NSObject, NSWindowDelegate {
    func window(_ w: NSWindow, willUseFullScreenPresentationOptions o: NSApplication.PresentationOptions) -> NSApplication.PresentationOptions {
        log("    proposed \(o.rawValue), menu bar hides itself: \(o.contains(.autoHideMenuBar))")
        return o.contains(.autoHideMenuBar) ? o.union(.autoHideToolbar) : o
    }
}
@MainActor func fullscreen() async {
    enum Way: String, CaseIterable { case none = "no-toolbar", kept = "kept-will-exit", keptDid = "kept-did-exit", noID = "new-without-id-will-exit", noIDDid = "new-without-id-did-exit", shown = "new-made-visible", hides = "hides-with-menu-bar" }
    let screen = NSScreen.screens[0].frame
    let hides = Hides()
    for way in Way.allCases {
        let c = Case("full screen, \(way.rawValue)")
        var made = 0
        let fresh = { () -> NSToolbar in
            made += 1
            let plain = way == .noID || way == .noIDDid
            let t = plain ? NSToolbar() : NSToolbar(identifier: way == .shown ? "\(way.rawValue)-\(made)" : way.rawValue)
            t.displayMode = .iconOnly
            return t
        }
        let first = fresh()
        if way != .none { c.w.toolbar = first; c.w.toolbarStyle = .unified }
        if way == .hides { c.w.delegate = hides }
        let on = { (name: Notification.Name, act: @escaping @MainActor () -> Void) in
            c.tokens.append(NotificationCenter.default.addObserver(forName: name, object: c.w, queue: nil) { _ in MainActor.assumeIsolated { act() } })
        }
        let back: @MainActor () -> Void = {
            c.w.toolbar = way == .kept || way == .keptDid ? first : fresh()
            if way == .shown { c.w.toolbar?.isVisible = true }
        }
        if way != .none && way != .hides {
            on(NSWindow.willEnterFullScreenNotification) { c.w.toolbar = nil }
            on(way == .keptDid || way == .noIDDid ? NSWindow.didExitFullScreenNotification : NSWindow.willExitFullScreenNotification, back)
        }
        await c.show()
        log("  before: \(c.where_())")
        for round in 1...2 {
            post(.mouseMoved, CGPoint(x: 400, y: 400))
            c.w.toggleFullScreen(nil)
            if round == 1 {
                for i in 0..<5 { picture("fs-\(way.rawValue)-entering-\(i)", 0, 0, Int(screen.width), 420); await pause(40) }
                await pause(1200)
            } else { await pause(1800) }
            log("  in full screen: title bar \(c.w.frame.height - c.w.contentLayoutRect.height), toolbar \(c.w.toolbar.map { $0.isVisible ? "visible" : "hidden" } ?? "none")")
            if round == 1 {
                picture("fs-\(way.rawValue)", 0, 0, Int(screen.width), 120)
                post(.mouseMoved, CGPoint(x: 400, y: 2)); await pause(60); post(.mouseMoved, CGPoint(x: 402, y: 0)); await pause(900)
                picture("fs-\(way.rawValue)-pointer-at-top", 0, 0, Int(screen.width), 120)
                post(.mouseMoved, CGPoint(x: 400, y: 400)); await pause(700)
            }
            c.w.toggleFullScreen(nil)
            if round == 1 {
                for i in 0..<9 { picture("fs-\(way.rawValue)-leaving-\(i)", 0, 0, Int(screen.width), 420); await pause(40) }
                await pause(700)
            } else { await pause(1700) }
            log("  after, round \(round): \(c.where_()), toolbar \(c.w.toolbar.map { $0.isVisible ? "visible" : "hidden" } ?? "none")")
        }
        await c.done()
    }
}

/// Full screen again: the menu bar hiding or staying, and the title bar that the pointer brings down.
final class Hides2: NSObject, NSWindowDelegate {
    var asked = 0
    func window(_ w: NSWindow, willUseFullScreenPresentationOptions o: NSApplication.PresentationOptions) -> NSApplication.PresentationOptions {
        asked += 1
        log("    proposed \(o.rawValue): menu bar hides itself \(o.contains(.autoHideMenuBar)), Dock hides itself \(o.contains(.autoHideDock))")
        return o.contains(.autoHideMenuBar) ? o.union(.autoHideToolbar) : o
    }
}
@MainActor func reveal(_ menuBar: String) async {
    enum Way: String, CaseIterable { case none = "no-toolbar", hides = "option", hidesOpaque = "option-opaque-bar", keptDid = "taken-out", invisible = "made-invisible" }
    let screen = NSScreen.screens[0].frame
    let hides = Hides2()
    for way in Way.allCases {
        let c = Case("\(menuBar), \(way.rawValue)")
        c.content.color = .white
        c.content.row = true
        let bar = NSToolbar(identifier: "\(menuBar)-\(way.rawValue)"); bar.displayMode = .iconOnly
        if way != .none { c.w.toolbar = bar; c.w.toolbarStyle = .unified }
        c.w.delegate = hides
        let on = { (name: Notification.Name, act: @escaping @MainActor () -> Void) in
            c.tokens.append(NotificationCenter.default.addObserver(forName: name, object: c.w, queue: nil) { _ in MainActor.assumeIsolated { act() } })
        }
        switch way {
        case .keptDid:
            on(NSWindow.willEnterFullScreenNotification) { c.w.toolbar = nil }
            on(NSWindow.didExitFullScreenNotification) { c.w.toolbar = bar }
        case .invisible:
            on(NSWindow.willEnterFullScreenNotification) { bar.isVisible = false }
            on(NSWindow.didExitFullScreenNotification) { bar.isVisible = true }
        case .hidesOpaque:
            on(NSWindow.willEnterFullScreenNotification) { c.w.titlebarAppearsTransparent = false }
            on(NSWindow.willExitFullScreenNotification) { c.w.titlebarAppearsTransparent = true }
        default: break
        }
        await c.show()
        log("  before: \(c.where_())")
        post(.mouseMoved, CGPoint(x: 400, y: 400))
        c.w.toggleFullScreen(nil)
        await pause(1500)
        log("  in full screen: title bar \(c.w.frame.height - c.w.contentLayoutRect.height), toolbar \(c.w.toolbar.map { $0.isVisible ? "visible" : "hidden" } ?? "none"), window \(c.w.frame), content \(c.content.frame), safe area top \(c.content.safeAreaInsets.top)")
        picture("\(menuBar)-\(way.rawValue)", 0, 0, Int(screen.width), 140)
        post(.mouseMoved, CGPoint(x: 400, y: 2)); await pause(60); post(.mouseMoved, CGPoint(x: 402, y: 0)); await pause(1000)
        picture("\(menuBar)-\(way.rawValue)-pointer-at-top", 0, 0, Int(screen.width), 140)
        for y in [40, 60, 85] {
            let p = CGPoint(x: 300, y: y)
            post(.mouseMoved, p); await pause(120)
            log("    a press \(y) px below the screen's top")
            post(.leftMouseDown, p); await pause(30); post(.leftMouseUp, p); await pause(250)
        }
        post(.mouseMoved, CGPoint(x: 400, y: 400)); await pause(700)
        c.w.toggleFullScreen(nil)
        await pause(1500)
        log("  after: \(c.where_()), toolbar \(c.w.toolbar.map { $0.isVisible ? "visible" : "hidden" } ?? "none")")
        await c.done()
    }
}

/// What the toolbar does to the sizes a window reports and keeps.
@MainActor func sizes() async {
    func say(_ c: Case, _ when: String) {
        let w = c.w
        log("  \(when): frame \(Int(w.frame.minX)),\(Int(w.frame.minY)) \(w.frame.width)x\(w.frame.height) | content view \(c.content.frame) | contentRect for the frame \(w.contentRect(forFrameRect: w.frame).size) | frame for 700x420 \(w.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 700, height: 420)).size) | min \(w.minSize) content min \(w.contentMinSize)")
    }
    for with in [false, true] {
        let c = Case("sizes, \(with ? "with" : "without") the toolbar")
        say(c, "created")
        c.w.contentMinSize = NSSize(width: 360, height: 300)
        if with {
            c.toolbar(.unified)
            say(c, "toolbar set, not shown")
            log("  read at once: \(c.where_())")
            c.w.layoutIfNeeded()
            log("  after layoutIfNeeded: \(c.where_())")
        }
        await c.show()
        say(c, "shown")
        c.w.setContentSize(NSSize(width: 650, height: 400)); say(c, "setContentSize 650x400")
        c.w.setContentSize(NSSize(width: 700, height: 420)); say(c, "setContentSize 700x420")
        // drag the lower right corner far up and left
        let corner = c.point(c.w.frame.width - 3, c.w.frame.height - 3)
        post(.mouseMoved, corner); await pause(150)
        post(.leftMouseDown, corner); await pause(80)
        for i in 1...12 { post(.leftMouseDragged, CGPoint(x: corner.x - CGFloat(i * 40), y: corner.y - CGFloat(i * 30))); await pause(25) }
        post(.leftMouseUp, CGPoint(x: corner.x - 480, y: corner.y - 360)); await pause(300)
        say(c, "dragged as small as it goes")
        c.w.setContentSize(NSSize(width: 700, height: 420))
        if with {
            c.w.toolbar = nil; say(c, "toolbar taken away while shown")
            log("  read at once: \(c.where_())")
            c.toolbar(.unified); say(c, "toolbar set while shown")
            log("  read at once: \(c.where_())")
            c.w.layoutIfNeeded()
            log("  after layoutIfNeeded: \(c.where_())")
            // the frame preference switched to the system's title bar and back
            c.w.styleMask.remove(.fullSizeContentView); c.w.toolbar = nil; say(c, "system frame")
            c.w.styleMask.insert(.fullSizeContentView); c.toolbar(.unified); say(c, "integrated again")
        }
        await c.done()
    }
}

/// What a press in the toolbar's place does.
@MainActor func events() async {
    let c = Case("presses in the toolbar's place")
    c.toolbar(.unified)
    await c.show()
    let start = c.w.frame
    for y in [6, 26, 48, 60] as [CGFloat] {
        let p = c.point(300, y)
        post(.mouseMoved, p); await pause(60)
        post(.leftMouseDown, p); await pause(30); post(.leftMouseUp, p); await pause(700)
        log("  a drag from \(Int(y)) px down")
        post(.leftMouseDown, p); await pause(40)
        for i in 1...4 { post(.leftMouseDragged, CGPoint(x: p.x + CGFloat(i * 10), y: p.y + CGFloat(i * 6))); await pause(25) }
        post(.leftMouseUp, CGPoint(x: p.x + 40, y: p.y + 24)); await pause(150)
        log("  the window \(c.w.frame == start ? "stayed" : "moved to \(c.w.frame)")")
        c.w.setFrame(start, display: true)
        await pause(600)
        log("  a double-click \(Int(y)) px down")
        post(.leftMouseDown, p, clicks: 1); post(.leftMouseUp, p, clicks: 1); await pause(60)
        post(.leftMouseDown, p, clicks: 2); post(.leftMouseUp, p, clicks: 2); await pause(500)
        log("  the window \(c.w.frame == start ? "stayed" : "changed to \(c.w.frame)"), minimised: \(c.w.isMiniaturized)")
        c.w.setFrame(start, display: true)
        post(.rightMouseDown, p, .right); await pause(40); post(.rightMouseUp, p, .right); await pause(250)
    }
    c.shot("after-right-press", 700, 200)
    await c.done()
}

/// The window's corner, and whether anything is drawn over the content.
@MainActor func looks() async {
    let screen = NSScreen.screens[0].frame
    let back = NSWindow(contentRect: screen, styleMask: [.borderless], backing: .buffered, defer: false)
    back.isReleasedWhenClosed = false
    back.backgroundColor = NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
    back.orderFront(nil)
    for (mode, look) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
        NSApp.appearance = NSAppearance(named: look)
        for (name, style) in [("none", nil), ("unified", NSWindow.ToolbarStyle.unified), ("compact", NSWindow.ToolbarStyle.unifiedCompact)] as [(String, NSWindow.ToolbarStyle?)] {
            let c = Case("looks, \(mode), \(name)")
            c.content.color = mode == "light" ? .white : NSColor(srgbRed: 0.118, green: 0.118, blue: 0.118, alpha: 1)
            if let style { c.toolbar(style) }
            await c.show()
            c.shot("plain-\(mode)-\(name)", 710, 100, margin: 10)
            c.sidebar(); await pause(500)
            log("  with a sidebar: \(c.where_())")
            c.shot("sidebar-\(mode)-\(name)", 710, 430, margin: 10)
            if mode == "light" && style == .unified {
                let other = NSWindow(contentRect: NSRect(x: 20, y: 20, width: 120, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
                other.isReleasedWhenClosed = false
                other.makeKeyAndOrderFront(nil); await pause(350)
                c.shot("inactive-\(mode)-\(name)", 710, 100, margin: 10)
                other.orderOut(nil)
            }
            await c.done()
        }
    }
    NSApp.appearance = NSAppearance(named: .aqua)
    back.orderOut(nil)
}

@MainActor func times() async {
    log("== \(tag) time to add a toolbar")
    for _ in 0..<3 {
        let c = Case("time")
        let t = DispatchTime.now().uptimeNanoseconds
        c.toolbar(.unified)
        let a = DispatchTime.now().uptimeNanoseconds
        c.w.makeKeyAndOrderFront(nil)
        let b = DispatchTime.now().uptimeNanoseconds
        log("  added in \(Double(a - t) / 1e6) ms, shown in \(Double(b - a) / 1e6) ms")
        await pause(100)
        await c.done()
    }
}

/// When the bar that comes down in full screen gets a ground of its own, and the frame setting switched there.
@MainActor func opaque() async {
    enum Way: String, CaseIterable { case will = "ground-as-it-enters", did = "ground-once-entered", on = "switched-on-there", off = "switched-off-there" }
    let screen = NSScreen.screens[0].frame
    let hides = Hides()
    for way in Way.allCases {
        let c = Case("ground, \(way.rawValue)")
        c.content.color = .white
        c.content.row = true
        c.w.delegate = hides
        var integrated = way != .on
        let toolbar = { () -> NSToolbar in let t = NSToolbar(); t.displayMode = .iconOnly; return t }
        let apply = {
            let there = c.w.styleMask.contains(.fullScreen)
            let frame = c.w.frame
            c.w.toolbar = integrated ? toolbar() : nil
            c.w.toolbarStyle = integrated ? .unified : .automatic
            if integrated { c.w.styleMask.insert(.fullSizeContentView) } else { c.w.styleMask.remove(.fullSizeContentView) }
            if !there { c.w.setFrame(frame, display: true) }
            c.w.titlebarAppearsTransparent = integrated && !there
            c.w.titleVisibility = integrated ? .hidden : .visible
        }
        apply()
        let on = { (name: Notification.Name, act: @escaping @MainActor () -> Void) in
            c.tokens.append(NotificationCenter.default.addObserver(forName: name, object: c.w, queue: nil) { _ in MainActor.assumeIsolated {
                log("    \(name.rawValue): the mask has full screen \(c.w.styleMask.contains(.fullScreen))")
                act()
            } })
        }
        on(NSWindow.willEnterFullScreenNotification) { if way == .will { c.w.titlebarAppearsTransparent = false } }
        on(NSWindow.didEnterFullScreenNotification) { c.w.titlebarAppearsTransparent = false }
        on(NSWindow.willExitFullScreenNotification) { c.w.titlebarAppearsTransparent = integrated }
        on(NSWindow.didExitFullScreenNotification) { }
        await c.show()
        log("  before: \(c.where_()), frame \(c.w.frame)")
        post(.mouseMoved, CGPoint(x: 400, y: 400))
        c.w.toggleFullScreen(nil)
        for i in 0..<6 { picture("\(way.rawValue)-entering-\(i)", 0, 0, Int(screen.width), 420); await pause(30) }
        await pause(1200)
        if way == .on || way == .off { integrated.toggle(); apply(); await pause(500) }
        log("  in full screen: title bar \(c.w.frame.height - c.w.contentLayoutRect.height), toolbar \(c.w.toolbar.map { $0.isVisible ? "visible" : "hidden" } ?? "none"), content \(c.content.frame), window \(c.w.frame)")
        picture("\(way.rawValue)", 0, 0, Int(screen.width), 140)
        post(.mouseMoved, CGPoint(x: 400, y: 2)); await pause(60); post(.mouseMoved, CGPoint(x: 402, y: 0)); await pause(1000)
        picture("\(way.rawValue)-pointer-at-top", 0, 0, Int(screen.width), 140)
        post(.mouseMoved, CGPoint(x: 400, y: 400)); await pause(800)
        picture("\(way.rawValue)-pointer-gone", 0, 0, Int(screen.width), 140)
        c.w.toggleFullScreen(nil)
        for i in 0..<10 { picture("\(way.rawValue)-leaving-\(i)", 0, 0, Int(screen.width), 420); await pause(30) }
        await pause(900)
        picture("\(way.rawValue)-after", 0, 0, Int(screen.width), 420)
        log("  after: \(c.where_()), frame \(c.w.frame)")
        await c.done()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.appearance = NSAppearance(named: .aqua)
app.activate(ignoringOtherApps: true)
Task { @MainActor in
    await pause(300)
    if wanted.contains("geometry") { await geometry() }
    if wanted.contains("events") { await events() }
    if wanted.contains("looks") { await looks() }
    if wanted.contains("times") { await times() }
    if wanted.contains("sizes") { await sizes() }
    if wanted.contains("fullscreen") { await fullscreen() }
    if wanted.contains("opaque") { await opaque() }
    for bar in ["hiding", "staying"] where wanted.contains(bar) { await reveal(bar) }
    log("== done")
    exit(0)
}
app.run()
