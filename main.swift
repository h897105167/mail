// A probe of how macOS draws windows, sidebars, tabs, menus and controls.
import AppKit
import IOSurface
import QuartzCore

let argv = CommandLine.arguments
let outDir = argv.count > 1 ? argv[1] : "/tmp/probe-out"
let tag = argv.count > 2 ? argv[2] : "x"
let parts = Set((argv.count > 3 ? argv[3] : "colors,metrics").split(separator: ",").map(String.init))

let logPath = outDir + "/log-" + tag + "-" + parts.sorted().joined(separator: "_") + ".txt"
FileManager.default.createFile(atPath: logPath, contents: nil)
let logHandle = FileHandle(forWritingAtPath: logPath)!
func log(_ s: String) { logHandle.write((s + "\n").data(using: .utf8)!) }

@MainActor func pause(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }

/// The runner's shell may photograph the screen and move the pointer, this app may not.
@MainActor func shell(_ cmd: String) async {
    let id = UUID().uuidString
    let tmp = outDir + "/req/" + id + ".tmp"
    try? cmd.write(toFile: tmp, atomically: false, encoding: .utf8)
    try? FileManager.default.moveItem(atPath: tmp, toPath: outDir + "/req/" + id + ".sh")
    for _ in 0..<400 {
        if FileManager.default.fileExists(atPath: outDir + "/ack/" + id) { return }
        await pause(50)
    }
    log("TIMEOUT \(cmd)")
}

@MainActor func shoot(_ name: String, _ frame: NSRect, margin: CGFloat = 24) async {
    let screen = NSScreen.screens[0].frame
    let r = frame.insetBy(dx: -margin, dy: -margin).intersection(screen)
    let x = Int(r.minX), y = Int(screen.height - r.maxY), w = Int(r.width), h = Int(r.height)
    log("shot \(tag)-\(name) region=\(x),\(y),\(w),\(h) window=\(NSStringFromRect(frame))")
    await shell("/usr/sbin/screencapture -x -t png -R\(x),\(y),\(w),\(h) '\(outDir)/shots/\(tag)-\(name).png'")
}

func hex(_ c: NSColor) -> String {
    guard let s = c.usingColorSpace(.sRGB) else { return "?" }
    return String(format: "#%02x%02x%02x a=%.3f",
                  Int((s.redComponent * 255).rounded()), Int((s.greenComponent * 255).rounded()),
                  Int((s.blueComponent * 255).rounded()), s.alphaComponent)
}

@MainActor func setDark(_ dark: Bool) { NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua) }

// MARK: colors

@MainActor func dumpColors() {
    guard let list = NSColorList(named: "System") else { log("no System color list"); return }
    let looks: [NSAppearance.Name] = [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
                                      .vibrantLight, .vibrantDark]
    for look in looks {
        guard let a = NSAppearance(named: look) else { continue }
        log("== \(look.rawValue)")
        a.performAsCurrentDrawingAppearance {
            for key in list.allKeys {
                if let c = list.color(withKey: key) { log("  \(key): \(hex(c))") }
            }
            let more: [(String, NSColor)] = [
                ("systemFill", .systemFill), ("secondarySystemFill", .secondarySystemFill), ("tertiarySystemFill", .tertiarySystemFill),
                ("quaternarySystemFill", .quaternarySystemFill), ("quinarySystemFill", .quinarySystemFill), ("quinaryLabel", .quinaryLabel),
                ("separator", .separatorColor), ("windowBackground", .windowBackgroundColor), ("underPage", .underPageBackgroundColor),
                ("selectedContent", .selectedContentBackgroundColor), ("unemphasizedSelectedContent", .unemphasizedSelectedContentBackgroundColor),
                ("accent", .controlAccentColor), ("focus", .keyboardFocusIndicatorColor), ("label", .labelColor),
                ("secondaryLabel", .secondaryLabelColor), ("tertiaryLabel", .tertiaryLabelColor), ("quaternaryLabel", .quaternaryLabelColor),
            ]
            for (n, c) in more { log("  api \(n): \(hex(c))") }
            for (i, c) in NSColor.alternatingContentBackgroundColors.enumerated() { log("  alternating\(i): \(hex(c))") }
        }
    }
}

// MARK: a reference window out of AppKit's own parts

final class Item: NSObject {
    let title: String, symbol: String?, count: String?, children: [Item]
    init(_ title: String, _ symbol: String? = nil, _ count: String? = nil, _ children: [Item] = []) {
        self.title = title; self.symbol = symbol; self.count = count; self.children = children
    }
}

final class SidebarVC: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let items = [
        Item("Favorites", nil, nil, [Item("Inbox", "tray", "12"), Item("Starred", "star"), Item("Sent", "paperplane"),
                                     Item("Drafts", "doc", "3")]),
        Item("On My Mac", nil, nil, [Item("Archive", "archivebox"), Item("Receipts", "folder", "128"),
                                     Item("Junk", "xmark.bin"), Item("Trash", "trash")]),
    ]
    let outline = NSOutlineView()
    let scroll = NSScrollView()
    override func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("c"))
        column.isEditable = false
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.rowSizeStyle = .default
        outline.floatsGroupRows = false
        outline.dataSource = self
        outline.delegate = self
        scroll.documentView = outline
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        view = scroll
    }
    func fill() {
        outline.reloadData()
        for i in items { outline.expandItem(i) }
        outline.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
    }
    func outlineView(_ o: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { (item as? Item)?.children.count ?? items.count }
    func outlineView(_ o: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { ((item as? Item)?.children ?? items)[index] }
    func outlineView(_ o: NSOutlineView, isItemExpandable item: Any) -> Bool { !(item as! Item).children.isEmpty }
    func outlineView(_ o: NSOutlineView, isGroupItem item: Any) -> Bool { (item as! Item).symbol == nil }
    func outlineView(_ o: NSOutlineView, viewFor col: NSTableColumn?, item: Any) -> NSView? {
        let it = item as! Item
        let cell = NSTableCellView()
        let text = NSTextField(labelWithString: it.title)
        text.lineBreakMode = .byTruncatingTail
        text.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(text)
        cell.textField = text
        var leading = cell.leadingAnchor
        var gap: CGFloat = 0
        if let symbol = it.symbol {
            let image = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
            image.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(image)
            cell.imageView = image
            NSLayoutConstraint.activate([image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                                         image.widthAnchor.constraint(equalToConstant: 20),
                                         image.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
            leading = image.trailingAnchor
            gap = 5
        }
        var trailing: [NSLayoutConstraint] = [text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -4)]
        if let count = it.count {
            let badge = NSTextField(labelWithString: count)
            badge.textColor = .secondaryLabelColor
            badge.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            badge.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(badge)
            trailing = [badge.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                        badge.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                        text.trailingAnchor.constraint(lessThanOrEqualTo: badge.leadingAnchor, constant: -4)]
        }
        NSLayoutConstraint.activate(trailing + [text.leadingAnchor.constraint(equalTo: leading, constant: gap),
                                                text.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
        return cell
    }
    func describe() {
        let size = outline.effectiveRowSizeStyle.rawValue
        let mode = UserDefaults.standard.integer(forKey: "NSTableViewDefaultSizeMode")
        log("sidebar effective=\(size) rowHeight=\(outline.rowHeight) spacing=\(NSStringFromSize(outline.intercellSpacing)) indent=\(outline.indentationPerLevel) mode=\(mode)")
        for r in 0..<outline.numberOfRows {
            guard let row = outline.rowView(atRow: r, makeIfNecessary: true) else { continue }
            let cell = outline.view(atColumn: 0, row: r, makeIfNecessary: true) as? NSTableCellView
            var line = "  row \(r) frame=" + NSStringFromRect(row.frame)
            line += " selected=\(row.isSelected) emphasized=\(row.isEmphasized)"
            if let cell {
                line += " cell=" + NSStringFromRect(cell.frame) + " style=\(cell.backgroundStyle.rawValue)"
                if let t = cell.textField {
                    line += " text=" + NSStringFromRect(t.frame) + " font=" + (t.font?.description ?? "-")
                    line += " color=" + (t.textColor.map { hex($0) } ?? "-")
                }
                if let i = cell.imageView {
                    line += " image=" + NSStringFromRect(i.frame) + " tint=" + (i.contentTintColor.map { hex($0) } ?? "-")
                }
            }
            log(line)
        }
    }
}

final class ListVC: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    let table = NSTableView()
    let scroll = NSScrollView()
    override func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("m"))
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .inset
        table.rowHeight = 64
        table.dataSource = self
        table.delegate = self
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        view = scroll
    }
    func numberOfRows(in tableView: NSTableView) -> Int { 24 }
    func tableView(_ t: NSTableView, viewFor c: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let sender = NSTextField(labelWithString: "Ada Lovelace")
        sender.font = .systemFont(ofSize: 13, weight: .semibold)
        let subject = NSTextField(labelWithString: "Notes on the engine, part \(row + 1)")
        subject.font = .systemFont(ofSize: 12)
        let preview = NSTextField(labelWithString: "The engine weaves algebraic patterns")
        preview.font = .systemFont(ofSize: 12)
        preview.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [sender, subject, preview])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 2
        stack.frame = NSRect(x: 12, y: 6, width: 280, height: 52)
        stack.translatesAutoresizingMaskIntoConstraints = true
        cell.addSubview(stack)
        cell.textField = sender
        return cell
    }
}

final class DetailVC: NSViewController {
    let scroll = NSTextView.scrollableTextView()
    override func loadView() {
        let text = scroll.documentView as! NSTextView
        text.string = (1...80).map { "Line \($0) of a message that is long enough to scroll in its window." }.joined(separator: "\n")
        text.font = .systemFont(ofSize: 13)
        text.textContainerInset = NSSize(width: 16, height: 16)
        view = scroll
    }
}

final class Bar: NSObject, NSToolbarDelegate {
    let ids = ["square.and.pencil", "archivebox", "trash", "arrowshape.turn.up.left", "arrowshape.turn.up.right", "star"]
    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator] + ids.map { NSToolbarItem.Identifier($0) } + [.flexibleSpace, NSToolbarItem.Identifier("search")]
    }
    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(t) }
    @objc func act(_ sender: Any?) {}
    func toolbar(_ t: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if id.rawValue == "search" { return NSSearchToolbarItem(itemIdentifier: id) }
        let item = NSToolbarItem(itemIdentifier: id)
        item.image = NSImage(systemSymbolName: id.rawValue, accessibilityDescription: id.rawValue)
        item.label = id.rawValue
        item.isBordered = true
        item.autovalidates = false
        item.target = self
        item.action = #selector(act(_:))
        return item
    }
}

@MainActor enum Held {
    static let bar = Bar()
    static var keep: [Any] = []
    static let menuTarget = Menus()
}

@MainActor func reference(_ title: String, at origin: NSPoint, size: NSSize = NSSize(width: 1000, height: 600),
                          toolbar: Bool = true) -> (NSWindow, SidebarVC, ListVC) {
    let w = NSWindow(contentRect: NSRect(origin: origin, size: size),
                     styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                     backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.title = title
    w.tabbingMode = .disallowed
    let split = NSSplitViewController()
    let side = SidebarVC(), list = ListVC(), detail = DetailVC()
    let a = NSSplitViewItem(sidebarWithViewController: side)
    a.minimumThickness = 240; a.maximumThickness = 240
    let b = NSSplitViewItem(contentListWithViewController: list)
    b.minimumThickness = 320; b.maximumThickness = 320
    let c = NSSplitViewItem(viewController: detail)
    split.addSplitViewItem(a); split.addSplitViewItem(b); split.addSplitViewItem(c)
    w.contentViewController = split
    if toolbar {
        let t = NSToolbar(identifier: "t" + title)
        t.delegate = Held.bar
        t.displayMode = .iconOnly
        w.toolbar = t
        w.toolbarStyle = .unified
        w.subtitle = "128 messages, 12 unread"
    } else {
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
    }
    w.setFrame(NSRect(origin: origin, size: size), display: true)
    side.fill()
    list.table.reloadData()
    list.table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
    Held.keep.append(split)
    return (w, side, list)
}

@MainActor func describeViews(_ v: NSView, _ depth: Int = 0, _ limit: Int = 14) {
    if depth > limit { return }
    var extra = ""
    if let e = v as? NSVisualEffectView { extra = " material=\(e.material.rawValue) blending=\(e.blendingMode.rawValue) state=\(e.state.rawValue)" }
    if String(describing: type(of: v)).contains("Glass") { extra += " glass" }
    if let l = v.layer { extra += " layer=\(type(of: l)) z=\(l.zPosition) r=\(l.cornerRadius)" + (l.backgroundColor.map { " bg=\(hex(NSColor(cgColor: $0) ?? .clear))" } ?? "") }
    let f = v.convert(v.bounds, to: nil)
    log(String(repeating: "  ", count: depth) + "\(type(of: v)) \(NSStringFromRect(f))\(v.isHidden ? " hidden" : "") alpha=\(v.alphaValue)\(extra)")
    if v is NSTableView || v is NSTextView { return }
    for s in v.subviews { describeViews(s, depth + 1, limit) }
}

@MainActor func describeWindow(_ name: String, _ w: NSWindow, views: Bool = true) {
    log("-- window \(name) frame=\(NSStringFromRect(w.frame)) contentLayoutRect=\(NSStringFromRect(w.contentLayoutRect)) opaque=\(w.isOpaque) bg=\(hex(w.backgroundColor)) key=\(w.isKeyWindow) main=\(w.isMainWindow)")
    let kinds: [(String, NSWindow.ButtonType)] = [("close", .closeButton), ("mini", .miniaturizeButton), ("zoom", .zoomButton)]
    for (n, k) in kinds {
        if let b = w.standardWindowButton(k) { log("   button \(n) window=\(NSStringFromRect(b.convert(b.bounds, to: nil)))") }
    }
    if views, let root = w.contentView?.superview { describeViews(root) }
}

// MARK: backdrops

final class Fields: NSView {
    let colors: [NSColor]
    init(_ colors: [NSColor]) { self.colors = colors; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ r: NSRect) {
        let h = bounds.height / CGFloat(colors.count)
        for (i, c) in colors.enumerated() { c.setFill(); NSRect(x: 0, y: CGFloat(i) * h, width: bounds.width, height: h).fill() }
    }
}

@MainActor func backdrop(_ colors: [NSColor]) -> NSWindow {
    let w = NSWindow(contentRect: NSScreen.screens[0].visibleFrame, styleMask: [.borderless], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.contentView = Fields(colors)
    return w
}

func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor { NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }

@MainActor func wallpaper(_ c: NSColor) async {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 256, pixelsHigh: 256, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    c.setFill(); NSRect(x: 0, y: 0, width: 256, height: 256).fill()
    NSGraphicsContext.restoreGraphicsState()
    let url = URL(fileURLWithPath: outDir + "/wall-\(UUID().uuidString).png")
    try? rep.representation(using: .png, properties: [:])?.write(to: url)
    do { try NSWorkspace.shared.setDesktopImageURL(url, for: NSScreen.screens[0], options: [.imageScaling: NSImageScaling.scaleAxesIndependently.rawValue, .allowClipping: true]) }
    catch { log("wallpaper failed \(error)") }
    await pause(2500)
}

// MARK: our window's structure: winit's view with a layer of our own pixels, and the system's material under it

final class HostView: NSView {
    var downs = 0
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) { downs += 1 }
}
final class PassThrough: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@MainActor final class OurWindow {
    let window: NSWindow
    let host = HostView()
    let content = CALayer()
    var holder: NSView?
    var split: NSSplitViewController?
    static let side: CGFloat = 240

    @MainActor init(at origin: NSPoint, size: NSSize = NSSize(width: 1000, height: 600)) {
        window = NSWindow(contentRect: NSRect(origin: origin, size: size),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.tabbingMode = .disallowed
        host.wantsLayer = true
        window.contentView = host
        window.setFrame(NSRect(origin: origin, size: size), display: true)
        content.anchorPoint = .zero
        content.isGeometryFlipped = true
        content.contentsGravity = .topLeft
        host.layer!.addSublayer(content)
    }

    /// The window's pixels: clear over the sidebar but for rows and text, solid beside it.
    @MainActor func draw(dark: Bool, active: Bool = true) {
        let scale = window.backingScaleFactor
        let size = host.bounds.size
        let w = Int(size.width * scale), h = Int(size.height * scale)
        let surface = IOSurface(properties: [.width: w, .height: h, .bytesPerElement: 4, .pixelFormat: 0x4247_5241 as UInt32])!
        surface.lock(options: [], seed: nil)
        let ctx = CGContext(data: surface.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: surface.bytesPerRow,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.translateBy(x: 0, y: CGFloat(h)); ctx.scaleBy(x: scale, y: -scale)
        ctx.setFillColor((dark ? rgb(0x1e, 0x1e, 0x1e) : .white).usingColorSpace(.sRGB)!.cgColor)
        ctx.fill(CGRect(x: OurWindow.side, y: 0, width: size.width - OurWindow.side, height: size.height))
        // A selected row and a hovered one, as washes over the material.
        let wash = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12) : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.09)
        ctx.setFillColor(wash.cgColor)
        ctx.addPath(CGPath(roundedRect: CGRect(x: 10, y: 80, width: OurWindow.side - 20, height: 32), cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.fillPath()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        let ink = dark ? NSColor(white: 1, alpha: 0.85) : NSColor(white: 0, alpha: 0.85)
        ("Inbox" as NSString).draw(at: NSPoint(x: 48, y: 88), withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: ink])
        ("Drafts" as NSString).draw(at: NSPoint(x: 48, y: 120), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: ink])
        ("Content" as NSString).draw(at: NSPoint(x: 280, y: 88), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: ink])
        NSGraphicsContext.restoreGraphicsState()
        surface.unlock(options: [], seed: nil)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        content.frame = host.layer!.bounds
        content.contentsScale = scale
        content.contents = surface
        CATransaction.commit()
    }

    @MainActor func material(_ kind: String, z: CGFloat = 1) {
        holder?.removeFromSuperview(); holder = nil; split = nil
        content.zPosition = z
        guard kind != "none" else { return }
        let full = kind == "full"
        let frame = NSRect(x: 0, y: 0, width: full ? host.bounds.width : OurWindow.side, height: host.bounds.height)
        let h = PassThrough(frame: frame)
        h.autoresizingMask = full ? [.width, .height] : [.height]
        var v: NSView
        switch kind {
        case "strip", "full":
            let s = NSSplitViewController()
            let vc = NSViewController(); vc.view = NSView()
            let item = NSSplitViewItem(sidebarWithViewController: vc)
            item.canCollapse = false
            item.minimumThickness = OurWindow.side; item.maximumThickness = OurWindow.side
            s.addSplitViewItem(item)
            if full {
                let body = NSViewController(); body.view = NSView()
                s.addSplitViewItem(NSSplitViewItem(viewController: body))
            }
            split = s
            v = s.view
        case "glass":
            let c = NSClassFromString("NSGlassEffectView") as? NSView.Type
            guard let c else { log("no NSGlassEffectView"); return }
            v = c.init(frame: h.bounds)
            v.setValue(0, forKey: "cornerRadius")
        default:
            let e = NSVisualEffectView(frame: h.bounds)
            e.material = .sidebar; e.blendingMode = .behindWindow; e.state = .followsWindowActiveState
            v = e
        }
        v.frame = h.bounds
        v.autoresizingMask = [.width, .height]
        h.addSubview(v)
        host.addSubview(h, positioned: .below, relativeTo: nil)
        holder = h
        host.layoutSubtreeIfNeeded()
    }
}

// MARK: controls

final class Flipped: NSView { override var isFlipped: Bool { true } }

@MainActor func controls() -> (NSWindow, [(String, NSView)]) {
    let w = NSWindow(contentRect: NSRect(x: 40, y: 60, width: 900, height: 620), styleMask: [.titled, .closable, .miniaturizable, .resizable],
                     backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.title = "Controls"
    let root = Flipped(frame: NSRect(x: 0, y: 0, width: 900, height: 620))
    w.contentView = root
    var all: [(String, NSView)] = []
    func put(_ name: String, _ v: NSView, _ x: CGFloat, _ y: CGFloat, width: CGFloat? = nil) {
        var s = v.fittingSize
        let i = v.intrinsicContentSize
        if s.width < 2 { s = i }
        v.frame = NSRect(x: x, y: y, width: width ?? s.width, height: s.height)
        root.addSubview(v)
        all.append((name, v))
    }
    func button(_ t: String) -> NSButton { NSButton(title: t, target: nil, action: nil) }
    let d = button("Default"); d.keyEquivalent = "\r"; put("default", d, 20, 20)
    put("push", button("Cancel"), 130, 20)
    let dis = button("Disabled"); dis.isEnabled = false; put("disabled", dis, 230, 20)
    let des = button("Delete"); des.hasDestructiveAction = true; put("destructive", des, 340, 20)
    let sizes: [(String, NSControl.ControlSize)] = [("Mini", .mini), ("Small", .small), ("Regular", .regular), ("Large", .large)]
    for (n, (label, size)) in sizes.enumerated() {
        let b = button(label); b.controlSize = size; put("push-\(label)", b, 20 + CGFloat(n) * 110, 64)
        let p = button(label); p.controlSize = size; p.keyEquivalent = "\r"; put("default-\(label)", p, 470 + CGFloat(n) * 105, 64)
    }
    if let xl = NSControl.ControlSize(rawValue: 4) { let b = button("Extra"); b.controlSize = xl; put("push-xl", b, 470, 14) }
    let glass = button("Glass"); if let s = NSButton.BezelStyle(rawValue: 16) { glass.bezelStyle = s }; put("glass", glass, 580, 14)
    let help = NSButton(title: "", target: nil, action: nil); help.bezelStyle = .helpButton; put("help", help, 690, 20)
    for (n, st) in [NSControl.StateValue.off, .on, .mixed].enumerated() {
        let c = NSButton(checkboxWithTitle: "Check", target: nil, action: nil); c.allowsMixedState = true; c.state = st; put("check\(n)", c, 20 + CGFloat(n) * 90, 112)
    }
    for (n, st) in [NSControl.StateValue.off, .on].enumerated() {
        let c = NSButton(radioButtonWithTitle: "Radio", target: nil, action: nil); c.state = st
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 90, height: 20)); c.frame = box.bounds; box.addSubview(c)
        put("radio\(n)", c, 300 + CGFloat(n) * 90, 112)
        let s = NSSwitch(); s.state = st; put("switch\(n)", s, 500 + CGFloat(n) * 70, 110)
        let m = NSSwitch(); m.controlSize = .mini; m.state = st; put("switch-mini\(n)", m, 660 + CGFloat(n) * 60, 110)
    }
    let pop = NSPopUpButton(title: "Pop-up", target: nil, action: nil); pop.addItems(withTitles: ["One", "Two", "Three"]); put("popup", pop, 20, 156)
    let pull = NSPopUpButton(frame: .zero, pullsDown: true); pull.addItems(withTitles: ["Pull-down", "Two"]); put("pulldown", pull, 140, 156)
    let field = NSTextField(string: "Text field"); put("field", field, 280, 156, width: 160)
    let ph = NSTextField(string: ""); ph.placeholderString = "Placeholder"; put("field-empty", ph, 460, 156, width: 160)
    let search = NSSearchField(string: ""); search.placeholderString = "Search"; put("search", search, 640, 156, width: 200)
    func seg() -> NSSegmentedControl {
        let s = NSSegmentedControl(labels: ["Day", "Week", "Month"], trackingMode: .selectOne, target: nil, action: nil); s.selectedSegment = 1; return s
    }
    put("segmented", seg(), 20, 204)
    let roles = seg()
    if roles.responds(to: NSSelectorFromString("setRole:")) {
        for r in 0..<3 { let s = seg(); s.setValue(r, forKey: "role"); put("segmented-role\(r)", s, 200 + CGFloat(r) * 190, 204) }
    } else { log("no segmented role here") }
    let sl = NSSlider(value: 40, minValue: 0, maxValue: 100, target: nil, action: nil); put("slider", sl, 20, 248, width: 180)
    let pr = NSProgressIndicator(); pr.isIndeterminate = false; pr.doubleValue = 40; put("progress", pr, 230, 250, width: 180)
    let st = NSStepper(); put("stepper", st, 440, 246)
    let combo = NSComboBox(string: "Combo"); put("combo", combo, 480, 246, width: 140)
    let date = NSDatePicker(); date.dateValue = Date(timeIntervalSince1970: 1_797_000_000); put("date", date, 640, 246)
    let tabs = NSTabView(frame: NSRect(x: 20, y: 290, width: 420, height: 150))
    for t in ["General", "Accounts", "Rules"] { let i = NSTabViewItem(identifier: t); i.label = t; i.view = NSView(); tabs.addTabViewItem(i) }
    root.addSubview(tabs); all.append(("tabview", tabs))
    let box = NSBox(frame: NSRect(x: 460, y: 290, width: 400, height: 150)); box.title = "Group"; root.addSubview(box); all.append(("box", box))
    let token = NSTokenField(string: "Ada, Charles"); put("tokens", token, 20, 460, width: 200)
    let color = NSColorWell(); put("well", color, 240, 456)
    return (w, all)
}

// MARK: the run

@MainActor func activate(_ w: NSWindow) async {
    w.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    await pause(250)
    if !NSApp.isActive {
        await shell("open '\(Bundle.main.bundlePath)'; sleep 0.3")
        w.makeKeyAndOrderFront(nil)
        await pause(250)
    }
    if !NSApp.isActive || !w.isKeyWindow { log("NOT ACTIVE app=\(NSApp.isActive) key=\(w.isKeyWindow)") }
}

@MainActor func deactivate() async {
    // The other copy has a small window of its own away from ours.
    await shell("open '\(outDir)/../other/Probe.app'; sleep 0.6")
    await pause(300)
}

@MainActor func footprint() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let r = withUnsafeMutablePointer(to: &info) { p in
        p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
    }
    return r == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

final class Menus: NSObject { @objc func act(_ s: Any?) {} }

@MainActor func sampleMenu() -> NSMenu {
    let m = NSMenu()
    m.autoenablesItems = false
    let rows: [(String, String, String)] = [("Reply", "r", "arrowshape.turn.up.left"), ("Forward", "F", "arrowshape.turn.up.right"), ("-", "", ""),
                        ("Mark as Unread", "U", ""), ("Move to", "", "folder"), ("-", "", ""), ("Delete", "\u{8}", "trash")]
    for (t, k, sym) in rows {
        if t == "-" { m.addItem(.separator()); continue }
        let i = NSMenuItem(title: t, action: #selector(Menus.act(_:)), keyEquivalent: k); i.target = Held.menuTarget
        if !sym.isEmpty { i.image = NSImage(systemSymbolName: sym, accessibilityDescription: nil) }
        if t == "Move to" { let s = NSMenu(); s.addItem(withTitle: "Archive", action: nil, keyEquivalent: ""); i.submenu = s }
        m.addItem(i)
    }
    m.items[1].isEnabled = false
    return m
}

@MainActor func standardMenuBar() {
    let main = NSMenu()
    func top(_ title: String, _ build: (NSMenu) -> Void) {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""); let m = NSMenu(title: title); build(m); i.submenu = m; main.addItem(i)
        if title == "Window" { NSApp.windowsMenu = m }
        if title == "Help" { NSApp.helpMenu = m }
    }
    func add(_ m: NSMenu, _ t: String, _ a: String?, _ k: String = "", _ mask: NSEvent.ModifierFlags = .command) {
        let i = NSMenuItem(title: t, action: a.map { NSSelectorFromString($0) }, keyEquivalent: k); i.keyEquivalentModifierMask = mask; m.addItem(i)
    }
    top("Probe") { m in
        add(m, "About Probe", "orderFrontStandardAboutPanel:"); m.addItem(.separator())
        add(m, "Settings…", "act:", ","); m.items.last!.target = Held.menuTarget; m.addItem(.separator())
        let s = NSMenuItem(title: "Services", action: nil, keyEquivalent: ""); let sm = NSMenu(); s.submenu = sm; NSApp.servicesMenu = sm; m.addItem(s); m.addItem(.separator())
        add(m, "Hide Probe", "hide:", "h"); add(m, "Hide Others", "hideOtherApplications:", "h", [.command, .option]); add(m, "Show All", "unhideAllApplications:")
        m.addItem(.separator()); add(m, "Quit Probe", "terminate:", "q")
    }
    top("File") { m in
        let files: [(String, String)] = [("New Message", "n"), ("New Tab", "t"), ("Open…", "o"), ("Save…", "s"), ("Print…", "p")]
        for (t, k) in files { add(m, t, "act:", k); m.items.last!.target = Held.menuTarget }
        add(m, "Close", "performClose:", "w")
    }
    top("Edit") { m in
        add(m, "Undo", "undo:", "z"); add(m, "Redo", "redo:", "Z"); m.addItem(.separator())
        add(m, "Cut", "cut:", "x"); add(m, "Copy", "copy:", "c"); add(m, "Paste", "paste:", "v"); add(m, "Delete", "delete:"); add(m, "Select All", "selectAll:", "a")
    }
    top("View") { m in add(m, "Show Toolbar", "toggleToolbarShown:"); add(m, "Hide Sidebar", "toggleSidebar:", "s", [.command, .control]) }
    top("Window") { m in add(m, "Minimize", "performMiniaturize:", "m"); add(m, "Zoom", "performZoom:"); m.addItem(.separator()); add(m, "Bring All to Front", "arrangeInFront:") }
    top("Help") { m in add(m, "Probe Help", "showHelp:", "?") }
    NSApp.mainMenu = main
}

@MainActor func dumpMenu(_ m: NSMenu, _ depth: Int = 0) {
    for i in m.items {
        log(String(repeating: "  ", count: depth) + (i.isSeparatorItem ? "---" : "\(i.title) action=\(i.action.map { NSStringFromSelector($0) } ?? "-") key=\(i.keyEquivalent) mask=\(i.keyEquivalentModifierMask.rawValue) image=\(i.image != nil) hidden=\(i.isHidden)"))
        if let s = i.submenu, depth < 2 { dumpMenu(s, depth + 1) }
    }
}

@MainActor func run() async {
    let info = ProcessInfo.processInfo
    log("macOS \(info.operatingSystemVersionString)")
    for s in NSScreen.screens { log("screen \(NSStringFromRect(s.frame)) visible=\(NSStringFromRect(s.visibleFrame)) scale=\(s.backingScaleFactor) refresh=\(s.maximumFramesPerSecond)") }
    log("reduceTransparency=\(NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency) increaseContrast=\(NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)")
    log("scrollers style=\(NSScroller.preferredScrollerStyle.rawValue) legacy=\(NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)) overlay=\(NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay))")
    log("AppleShowScrollBars=\(UserDefaults.standard.string(forKey: "AppleShowScrollBars") ?? "-") AppleAccentColor=\(UserDefaults.standard.object(forKey: "AppleAccentColor") ?? "-")")
    standardMenuBar()
    await pause(800)

    if parts.contains("colors") { dumpColors() }
    if parts.contains("other") {
        let s = NSScreen.screens[0].frame
        let w = NSWindow(contentRect: NSRect(x: s.maxX - 90, y: 2, width: 88, height: 30), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.title = "Other"
        w.makeKeyAndOrderFront(nil)
        await pause(1_200_000)
        NSApp.terminate(nil); return
    }

    if parts.contains("mem") {
        // One way of drawing the sidebar for each process.
        let kind = argv.count > 4 ? argv[4] : "none"
        let o = OurWindow(at: NSPoint(x: 60, y: 60))
        o.draw(dark: false)
        await activate(o.window)
        await pause(2500)
        let before = footprint()
        o.material(kind)
        await pause(3500)
        log(String(format: "mem %@ before=%.2f after=%.2f MiB", kind, before, footprint()))
        NSApp.terminate(nil); return
    }

    let blue = rgb(0x20, 0x40, 0xe0)
    if parts.contains("ref") || parts.contains("ours") { await wallpaper(blue) }
    let red = backdrop([rgb(230, 40, 30), rgb(240, 200, 20), rgb(20, 170, 60)])

    if parts.contains("ref") {
        for toolbar in [true, false] {
            let (w, side, list) = reference(toolbar ? "Inbox" : "Plain", at: NSPoint(x: 60, y: 60), toolbar: toolbar)
            let kind = toolbar ? "ref-toolbar" : "ref-plain"
            for dark in [false, true] {
                setDark(dark)
                let mode = dark ? "dark" : "light"
                await activate(w)
                w.makeFirstResponder(list.table)
                await pause(500)
                await shoot("\(kind)-\(mode)-active", w.frame)
                if !dark { describeWindow(kind, w); side.describe() }
                w.makeFirstResponder(side.outline)
                await pause(300)
                await shoot("\(kind)-\(mode)-active-sidefocus", w.frame)
                red.orderFront(nil); w.makeKeyAndOrderFront(nil)
                await pause(600)
                await shoot("\(kind)-\(mode)-active-fields", w.frame)
                await deactivate()
                await shoot("\(kind)-\(mode)-inactive-fields", w.frame)
                red.orderOut(nil)
                await pause(400)
                await shoot("\(kind)-\(mode)-inactive", w.frame)
            }
            w.orderOut(nil)
        }
        setDark(false)
    }

    if parts.contains("tabs") {
        for dark in [false, true] {
            setDark(dark)
            let mode = dark ? "dark" : "light"
            let (a, _, _) = reference("Inbox", at: NSPoint(x: 60, y: 60))
            let (b, _, _) = reference("Calendar", at: NSPoint(x: 60, y: 60))
            let (c, _, _) = reference("Contacts", at: NSPoint(x: 60, y: 60))
            for w in [a, b, c] { w.tabbingMode = .preferred }
            await activate(a)
            a.addTabbedWindow(b, ordered: .above)
            b.addTabbedWindow(c, ordered: .above)
            a.makeKeyAndOrderFront(nil)
            await pause(1200)
            await shoot("tabs-\(mode)-active", a.frame)
            if !dark { describeWindow("tabs", a) }
            let f = a.frame, h = NSScreen.screens[0].frame.height
            await shell("\(outDir)/mouse move \(f.midX) \(h - f.maxY + 68)")
            await pause(700)
            await shoot("tabs-\(mode)-hover", a.frame)
            b.makeKeyAndOrderFront(nil)
            await shell("\(outDir)/mouse move 5 400")
            await pause(900)
            await shoot("tabs-\(mode)-second", b.frame)
            a.makeKeyAndOrderFront(nil)
            await pause(900)
            await shell("\(outDir)/mouse move 5 400")
            await deactivate()
            await shoot("tabs-\(mode)-inactive", a.frame)
            for w in [c, b, a] { w.close() }
            await pause(300)
        }
        setDark(false)
    }

    if parts.contains("ours") {
        let o = OurWindow(at: NSPoint(x: 60, y: 60))
        let solid: [(String, (Bool) -> (Bool, NSColor))] = [
            ("opaque-window", { _ in (true, .windowBackgroundColor) }),
            ("opaque-content", { d in (true, d ? rgb(0x1e, 0x1e, 0x1e) : .white) }),
            ("clear", { _ in (false, .clear) }),
        ]
        for kind in ["strip"] {
            for (ground, make) in solid {
                for dark in [false, true] {
                    setDark(dark)
                    let mode = dark ? "dark" : "light"
                    let (opaque, color) = make(dark)
                    o.window.isOpaque = opaque
                    o.window.backgroundColor = color
                    o.draw(dark: dark)
                    o.material(kind)
                    await activate(o.window)
                    await pause(300)
                    await shoot("ours-\(kind)-\(ground)-\(mode)-active", o.window.frame)
                    if !dark && ground == "opaque-window" {
                        describeWindow("ours \(kind)", o.window)
                        let p = NSPoint(x: 100, y: 300)
                        log("hitTest over sidebar -> \(o.host.superview!.hitTest(p).map { String(describing: type(of: $0)) } ?? "nil")")
                    }
                    red.orderFront(nil); o.window.makeKeyAndOrderFront(nil)
                    await pause(500)
                    await shoot("ours-\(kind)-\(ground)-\(mode)-active-fields", o.window.frame)
                    await deactivate()
                    await shoot("ours-\(kind)-\(ground)-\(mode)-inactive-fields", o.window.frame)
                    red.orderOut(nil)
                }
            }
        }
        // The pointer reaches our view through the material, and the material follows the window's height.
        setDark(false)
        o.window.isOpaque = true; o.window.backgroundColor = .white
        o.draw(dark: false); o.material("strip")
        await activate(o.window)
        let f = o.window.frame, h = NSScreen.screens[0].frame.height
        await shell("\(outDir)/mouse click \(f.minX + 100) \(h - f.maxY + 300)")
        await pause(400)
        log("clicks that reached our view over the sidebar: \(o.host.downs)")
        o.window.setFrame(NSRect(x: 60, y: 60, width: 1000, height: 420), display: true)
        o.draw(dark: false)
        await pause(400)
        await shoot("ours-strip-resized", o.window.frame)
        o.window.toggleFullScreen(nil)
        await pause(2500)
        o.draw(dark: false)
        await pause(300)
        await shoot("ours-strip-fullscreen", NSScreen.screens[0].frame, margin: 0)
        o.window.toggleFullScreen(nil)
        await pause(2000)
        o.window.orderOut(nil)
    }

    if parts.contains("controls") {
        let (w, all) = controls()
        for dark in [false, true] {
            setDark(dark)
            let mode = dark ? "dark" : "light"
            await activate(w)
            w.makeFirstResponder(nil)
            await pause(500)
            await shoot("controls-\(mode)", w.frame)
            if !dark { for (n, v) in all { log("control \(n) frame=\(NSStringFromRect(v.frame)) alignment=\(NSStringFromRect(v.alignmentRect(forFrame: v.frame))) font=\((v as? NSControl)?.font?.pointSize ?? 0)") } }
            if let field = all.first(where: { $0.0 == "field" })?.1 { w.makeFirstResponder(field); await pause(500); await shoot("controls-\(mode)-focus", w.frame) }
            await deactivate()
            await shoot("controls-\(mode)-inactive", w.frame)
        }
        setDark(false)
        w.orderOut(nil)
    }

    if parts.contains("menus") {
        dumpMenu(NSApp.mainMenu!)
        let (w, _, _) = reference("Menus", at: NSPoint(x: 60, y: 60))
        for dark in [false, true] {
            setDark(dark)
            let mode = dark ? "dark" : "light"
            await activate(w)
            let menu = sampleMenu()
            Timer.scheduledTimer(withTimeInterval: 0.05, repeats: false) { _ in
                MainActor.assumeIsolated { _ = menu.popUp(positioning: nil, at: NSPoint(x: 700, y: 400), in: w.contentView!) }
            }
            await pause(900)
            let f = w.frame, h = NSScreen.screens[0].frame.height
            await shell("\(outDir)/mouse move \(f.minX + 760) \(h - f.minY - 400 + 90)")
            await pause(500)
            await shoot("menu-\(mode)", w.frame)
            menu.cancelTracking()
            await pause(400)
            let alert = NSAlert()
            alert.messageText = "Delete this message?"
            alert.informativeText = "It moves to the Trash, and you can restore it from there."
            alert.addButton(withTitle: "Delete"); alert.addButton(withTitle: "Cancel")
            alert.buttons[0].hasDestructiveAction = true
            alert.beginSheetModal(for: w) { _ in }
            await pause(1200)
            await shoot("alert-\(mode)", w.frame)
            log("alert \(NSStringFromRect(alert.window.frame)) buttons=\(alert.buttons.map { NSStringFromRect($0.convert($0.bounds, to: nil)) })")
            w.endSheet(alert.window)
            await pause(600)
        }
        for t in ["Probe", "File", "Edit", "View", "Window"] {
            await shell("osascript -e 'tell application \"System Events\" to click menu bar item \"\(t)\" of menu bar 1 of process \"Probe\"' >/dev/null 2>&1 & sleep 1.5")
            await pause(300)
            await shoot("menubar-\(t)", NSRect(x: 0, y: NSScreen.screens[0].frame.height - 520, width: 760, height: 520), margin: 0)
            await shell("osascript -e 'tell application \"System Events\" to key code 53'")
            await pause(500)
        }
        dumpMenu(NSApp.mainMenu!)
        w.orderOut(nil)
    }

    if parts.contains("scrollers") {
        let w = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 700, height: 420), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        var views: [NSScrollView] = []
        for (n, style) in [NSScroller.Style.legacy, .overlay].enumerated() {
            let s = NSTextView.scrollableTextView()
            s.frame = NSRect(x: 10 + CGFloat(n) * 345, y: 10, width: 335, height: 400)
            s.scrollerStyle = style
            s.autohidesScrollers = false
            let t = s.documentView as! NSTextView
            t.string = (1...90).map { "Line \($0) of the text beside the scroll bar" }.joined(separator: "\n")
            w.contentView!.addSubview(s)
            views.append(s)
        }
        for dark in [false, true] {
            setDark(dark)
            let mode = dark ? "dark" : "light"
            await activate(w)
            for s in views { s.scrollerStyle = views.firstIndex(of: s) == 0 ? .legacy : .overlay }
            await pause(300)
            await shoot("scrollers-\(mode)-rest", w.frame)
            for s in views { s.flashScrollers() }
            await pause(150)
            await shoot("scrollers-\(mode)-flash", w.frame)
            let f = w.frame, h = NSScreen.screens[0].frame.height
            for (n, s) in views.enumerated() {
                let v = s.verticalScroller!
                let r = v.convert(v.bounds, to: nil)
                log("scroller \(n) frame=\(NSStringFromRect(r)) style=\(v.scrollerStyle.rawValue) knob=\(NSStringFromRect(v.rect(for: .knob))) slot=\(NSStringFromRect(v.rect(for: .knobSlot))) prop=\(v.knobProportion)")
                let x = f.minX + r.midX, y = h - f.minY - r.maxY + 30
                await shell("\(outDir)/mouse scroll \(f.minX + r.minX - 40) \(y + 100) -40")
                await pause(150)
                await shoot("scrollers-\(mode)-scroll\(n)", w.frame)
                await shell("\(outDir)/mouse move \(x) \(y)")
                await pause(500)
                await shoot("scrollers-\(mode)-hover\(n)", w.frame)
                // The overlay bar only widens under the pointer while it shows.
                await shell("\(outDir)/mouse scroll \(f.minX + r.minX - 40) \(y + 100) -40; \(outDir)/mouse move \(x - 1) \(y); \(outDir)/mouse move \(x) \(y); \(outDir)/mouse move \(x) \(y + 1)")
                await shoot("scrollers-\(mode)-over\(n)-a", w.frame)
                await pause(400)
                await shoot("scrollers-\(mode)-over\(n)-b", w.frame)
                await shell("\(outDir)/mouse move 5 400")
                await pause(200)
            }
        }
        w.orderOut(nil)
    }

    log("done")
    NSApp.terminate(nil)
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) { Task { @MainActor in await run() } }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
    // With this in the responder chain a tab bar has its button for a new tab.
    @objc func newWindowForTab(_ sender: Any?) {}
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
