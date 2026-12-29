import Carbon.HIToolbox
import Cocoa
import CryptoKit
import ServiceManagement
import UniformTypeIdentifiers
import WebKit

/// File extension for image data, or nil when macOS cannot decode it.
func imageExtension(_ data: Data) -> String? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          CGImageSourceCreateImageAtIndex(source, 0, nil) != nil,
          let id = CGImageSourceGetType(source) as String? else { return nil }
    return UTType(id)?.preferredFilenameExtension
}

// MARK: - History: one file per image, named by content hash, pinned first, then newest by modification date

struct History {
    let dir: URL

    init(dir: URL) {
        self.dir = dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    /// Returns nil when the data is not an image macOS can decode.
    func save(_ data: Data) throws -> URL? {
        guard let ext = imageExtension(data) else { return nil }
        let hash = SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
        let file = dir.appendingPathComponent("\(hash).\(ext)")
        try data.write(to: file, options: .atomic)
        return file
    }

    private var pinList: URL { dir.appendingPathComponent("pins.txt") }

    func pins() -> Set<String> {
        Set(((try? String(contentsOf: pinList, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init))
    }

    func togglePin(_ name: String) throws {
        try pins().symmetricDifference([name]).sorted().joined(separator: "\n").write(to: pinList, atomically: true, encoding: .utf8)
    }

    func touch(_ file: URL) {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
    }

    func files() -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)) ?? []
        func date(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        }
        let pins = pins()
        let dated = all.filter { !["html", "txt"].contains($0.pathExtension) }
            .map { (file: $0, pinned: pins.contains($0.lastPathComponent), date: date($0)) }
        return dated.sorted { $0.pinned != $1.pinned ? $0.pinned : $0.date > $1.date }.map(\.file)
    }

    /// Only names that are really in the history resolve, so a link can never point outside it.
    func file(named name: String) -> URL? { files().first { $0.lastPathComponent == name } }

    // ponytail: shows the latest 300, add paging or tags if the grid gets hard to scan
    func items() -> [Item] {
        let pins = pins()
        return files().prefix(300).map { file in
            let source = CGImageSourceCreateWithURL(file as CFURL, nil)
            let info = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) } as? [CFString: Any]
            return Item(key: file.lastPathComponent, original: file,
                        width: info?[kCGImagePropertyPixelWidth] as? Double ?? 1,
                        height: info?[kCGImagePropertyPixelHeight] as? Double ?? 1,
                        pinned: pins.contains(file.lastPathComponent))
        }
    }
}

/// One tile, `Item` in web/src/bridge.ts. `key` is what the grid shows: a thumbnail URL, or a file name in the history folder.
struct Item {
    let key: String
    let original: URL
    let width, height: Double
    var pinned = false
    var json: [String: Any] {
        ["key": key, "ratio": width / height, "saved": original.isFileURL, "pinned": pinned,
         "gif": original.path.lowercased().hasSuffix(".gif"), "original": original.absoluteString]
    }
}

func put(_ file: URL, on pasteboard: NSPasteboard) -> Bool {
    guard let data = try? Data(contentsOf: file), let tiff = NSImage(data: data)?.tiffRepresentation else { return false }
    let item = NSPasteboardItem()
    if file.pathExtension == "gif" {
        // Chat apps only keep the animation when they get the file or the raw GIF.
        item.setString(file.absoluteString, forType: .fileURL)
        item.setData(data, forType: NSPasteboard.PasteboardType(UTType.gif.identifier))
    } else if let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
        item.setData(png, forType: .png)
    }
    item.setData(tiff, forType: .tiff)
    pasteboard.clearContents()
    return pasteboard.writeObjects([item])
}

// MARK: - Window

/// Built from web/ by build.sh. Without these files there is no app to show, so a broken build stops here.
func webFile(_ name: String) -> String {
    try! String(contentsOf: Bundle.main.resourceURL!.appendingPathComponent(name), encoding: .utf8)
}
let gridHTML = webFile("index.html")
/// Google's results as [thumbnail, original, width, height].
/// ponytail: first 100 results only, scroll the hidden page for more if that is ever too few
let resultsJS = webFile("google.js")

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }

    // A menu bar app that never activates has no Edit menu, so its shortcuts are routed here.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch Int(event.keyCode) {
        case kVK_ANSI_C: return NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: self)
        case kVK_ANSI_V: return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: self)
        case kVK_ANSI_X: return NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: self)
        case kVK_ANSI_A: return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: self)
        default: return super.performKeyEquivalent(with: event)
        }
    }
}

// The panel stays open without keyboard focus, so the first click has to count.
final class GridView: WKWebView {
    /// AppKit starts a drag from the mouse event behind it, which JavaScript cannot pass on.
    private(set) var lastMouse: NSEvent?
    override func mouseDown(with event: NSEvent) { lastMouse = event; super.mouseDown(with: event) }
    override func mouseDragged(with event: NSEvent) { lastMouse = event; super.mouseDragged(with: event) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class SearchField: NSSearchField {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class Zzal: NSObject, NSApplicationDelegate, NSMenuDelegate, NSDraggingSource,
    WKNavigationDelegate, WKScriptMessageHandler {
    let history: History
    let pasteboard: NSPasteboard
    let panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 640),
                      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
    let field = SearchField()
    let status = NSTextField(labelWithString: "")
    /// Our own page, the only thing normally visible.
    let grid: GridView
    /// Runs the search out of sight. Shown only when Google wants a human check.
    let google: WKWebView
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var items: [Item] = []
    var emptyText: String?
    var copiedSinceOpen = false
    var showingHistory = true
    var loading = false
    var query = ""
    var page = 0
    var cropping: Data?
    let hotKey = HotKey()

    init(history: History, pasteboard: NSPasteboard) {
        self.history = history
        self.pasteboard = pasteboard
        // Both pages spend most of their life hidden. WebKit suspending them crashed the app once
        // (ProcessThrottler::sendPrepareToSuspendIPC), so keep them scheduled.
        let gridConfig = WKWebViewConfiguration()
        gridConfig.preferences.inactiveSchedulingPolicy = .none
        grid = GridView(frame: .zero, configuration: gridConfig)
        let config = WKWebViewConfiguration()
        config.preferences.inactiveSchedulingPolicy = .none
        config.applicationNameForUserAgent = "Version/26.0 Safari/605.1.15"
        google = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 720), configuration: config)
        super.init()

        field.placeholderString = "짤 검색"
        field.font = .systemFont(ofSize: 16)
        field.controlSize = .large
        field.sendsWholeSearchString = true
        field.target = self
        field.action = #selector(search)
        status.textColor = .secondaryLabelColor
        status.isHidden = true
        google.navigationDelegate = self
        google.isHidden = true
        grid.navigationDelegate = self
        grid.configuration.userContentController.add(self, name: "zzal")
        grid.setValue(false, forKey: "drawsBackground")

        let stack = NSStackView(views: [field, status, grid, google])
        stack.orientation = .vertical
        stack.distribution = .fill
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 34, left: 0, bottom: 0, right: 0)
        field.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -16).isActive = true
        for page in [grid, google] {
            page.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            page.setContentHuggingPriority(.init(1), for: .vertical)
        }
        field.setContentHuggingPriority(.required, for: .vertical)
        status.setContentHuggingPriority(.required, for: .vertical)
        let blur = NSVisualEffectView()
        blur.material = .popover
        blur.state = .active
        stack.translatesAutoresizingMaskIntoConstraints = false
        blur.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: blur.topAnchor), stack.bottomAnchor.constraint(equalTo: blur.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: blur.leadingAnchor), stack.trailingAnchor.constraint(equalTo: blur.trailingAnchor),
        ])
        panel.contentView = blur
        panel.title = "짤"
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        // The app is never active, and panels hide in inactive apps by default.
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.minSize = NSSize(width: 320, height: 320)
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.setContentSize(NSSize(width: 460, height: 640))
        panel.center()

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.title = "짤"

        // Loaded from the history folder so saved images can be shown by file name.
        let page = history.dir.appendingPathComponent("index.html")
        do {
            try gridHTML.write(to: page, atomically: true, encoding: .utf8)
            grid.loadFileURL(page, allowingReadAccessTo: history.dir)
        } catch { fail("히스토리 폴더를 열지 못했어요") }
    }

    // MARK: Menu and launch

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            return item
        }
        _ = add("짤 찾기 (\(Shortcut.saved.label))", #selector(toggle))
        menu.addItem(.separator())
        _ = add("단축키 바꾸기…", #selector(changeShortcut))
        add("로그인할 때 켜기", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        HotKey.handler = { [weak self] in self?.toggle() }
        if !hotKey.register(.saved) { fail("\(Shortcut.saved.label)를 다른 앱이 쓰고 있어요. 메뉴바의 짤에서 바꿔 주세요") }
        // On by default, once, and only for the installed copy.
        if Bundle.main.bundlePath.hasPrefix("/Applications/"), !UserDefaults.standard.bool(forKey: "loginOffered") {
            UserDefaults.standard.set(true, forKey: "loginOffered")
            try? SMAppService.mainApp.register()
        }
        let launch = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = launch?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !atLogin { toggle() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !panel.isKeyWindow { toggle() }
        return false
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { warn("자동 실행을 바꾸지 못했어요", "시스템 설정 > 일반 > 로그인 항목에서 바꿔 주세요.") }
    }

    func warn(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc func changeShortcut() {
        let old = Shortcut.saved
        var picked: Shortcut?
        let alert = NSAlert()
        alert.messageText = "새 단축키를 눌러 주세요"
        alert.informativeText = "지금은 \(old.label)예요. ⌘, ⌥, ⌃ 중 하나와 함께 눌러야 해요."
        alert.addButton(withTitle: "저장").isEnabled = false
        alert.addButton(withTitle: "취소")
        hotKey.unregister() // so the current one can be pressed here too
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let shortcut = Shortcut(event) else { return event }
            picked = shortcut
            alert.messageText = "새 단축키: \(shortcut.label)"
            alert.buttons[0].isEnabled = true
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
        let save = alert.runModal() == .alertFirstButtonReturn
        if let keys { NSEvent.removeMonitor(keys) }
        if save, let picked, hotKey.register(picked) {
            Shortcut.saved = picked
        } else {
            _ = hotKey.register(old)
            if save { warn("그 단축키는 쓸 수 없어요", "다른 앱이 쓰고 있어요. 다른 조합을 골라 주세요.") }
        }
        NSApp.deactivate()
    }

    // MARK: Window

    @objc func toggle() {
        // Open but behind another window, or without focus: bring it back instead of closing it.
        if panel.isKeyWindow { return panel.orderOut(nil) }
        if copiedSinceOpen && !panel.isVisible {
            copiedSinceOpen = false
            field.stringValue = ""
            showHistory()
        }
        if panel.isMiniaturized { panel.deminiaturize(nil) }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    func say(_ message: String) {
        status.stringValue = message
        status.isHidden = message.isEmpty
    }

    func fail(_ message: String) {
        say(message)
        grid.alphaValue = 1
        NSSound.beep()
    }

    func show(_ items: [Item], empty: String, keepScroll: Bool = false) {
        self.items = items
        emptyText = empty
        grid.alphaValue = 1
        google.isHidden = true
        grid.isHidden = false
        grid.callAsyncJavaScript("show(items, empty, keepScroll)",
                                 arguments: ["items": items.map(\.json), "empty": empty, "keepScroll": keepScroll], in: nil, in: .page)
    }

    func showHistory(keepScroll: Bool = false) {
        google.stopLoading()
        loading = false
        showingHistory = true
        say("")
        show(history.items(), empty: "아직 쓴 짤이 없어요. 위에서 검색해 보세요.", keepScroll: keepScroll)
    }

    @objc func search() {
        query = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return showHistory() }
        showingHistory = false
        page = 0
        say("")
        grid.alphaValue = 0.4 // searching: the old results fade instead of a message pushing them down
        load()
    }

    func load() {
        loading = true
        var url = URLComponents(string: "https://www.google.com/search")!
        url.queryItems = [URLQueryItem(name: "udm", value: "2"), URLQueryItem(name: "q", value: query)]
        if page > 0 { url.queryItems!.append(URLQueryItem(name: "start", value: String(page * 20))) }
        // URLComponents leaves "+" alone, which Google would read as a space.
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        google.load(URLRequest(url: url.url!))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView == grid {
            // Finishing again means WebKit reloaded a killed page: put back what was on screen.
            if let emptyText { show(items, empty: emptyText) } else { showHistory() }
            return
        }
        google.evaluateJavaScript(resultsJS) { [self] result, _ in
            loading = false
            guard !showingHistory else { return } // went back while Google was loading
            let found = (result as? [[Any]] ?? []).compactMap { row -> Item? in
                guard row.count == 4, let thumb = row[0] as? String, let original = (row[1] as? String).flatMap(URL.init(string:)),
                      let width = row[2] as? Double, let height = row[3] as? Double, width > 0, height > 0 else { return nil }
                return Item(key: thumb, original: original, width: width, height: height)
            }
            if found.isEmpty, google.url?.path != "/search" {
                grid.isHidden = true
                google.isHidden = false
                return say("구글이 사람인지 확인하고 있어요. 확인을 마치면 짤이 나와요")
            }
            say("")
            if page > 0 {
                let known = Set(items.map(\.key))
                let new = found.filter { !known.contains($0.key) }
                items += new
                google.isHidden = true
                grid.isHidden = false
                grid.callAsyncJavaScript("more(items)", arguments: ["items": new.map(\.json)], in: nil, in: .page)
                return
            }
            show(found, empty: "짤을 찾지 못했어요. 다른 말로 검색해 보세요.")
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        if action == "more" {
            guard !showingHistory, !loading else { return }
            page += 1
            return load()
        }
        if action == "cut" {
            guard let x = body["x"] as? Double, let y = body["y"] as? Double, let w = body["w"] as? Double, let h = body["h"] as? Double,
                  let data = cropping, let piece = crop(data, to: CGRect(x: x, y: y, width: w, height: h)),
                  let file = try? history.save(piece) else { return fail("자르지 못했어요") }
            finish(file)
            if showingHistory { showHistory() }
            return
        }
        guard let item = items.first(where: { $0.key == body["key"] as? String }) else { return }
        switch action {
        case "copy": Task { @MainActor in await copy(item) }
        case "drag": Task { @MainActor in await drag(item) }
        case "crop": Task { @MainActor in await openCrop(item) }
        case "pin" where item.original.isFileURL:
            do { try history.togglePin(item.key) } catch { return fail("고정하지 못했어요") }
            showHistory(keepScroll: true)
        case "delete":
            guard let file = history.file(named: item.key) else { return }
            if item.pinned { try? history.togglePin(item.key) }
            try? FileManager.default.trashItem(at: file, resultingItemURL: nil)
            showHistory(keepScroll: true)
        default: break
        }
    }

    // MARK: Using an image

    /// The original when the site allows it, otherwise Google's smaller copy.
    @MainActor func data(for item: Item) async -> Data? {
        if item.original.isFileURL { return try? Data(contentsOf: item.original) }
        // Sites that block outside links often answer with a warning picture, so the shape has to match.
        if let data = await download(item.original), imageExtension(data) != nil, let size = NSBitmapImageRep(data: data),
           abs(Double(size.pixelsWide) / Double(size.pixelsHigh) / (item.width / item.height) - 1) <= 0.03 { return data }
        if let thumb = URL(string: item.key), let data = await download(thumb), imageExtension(data) != nil { return data }
        return nil
    }

    @MainActor func copy(_ item: Item) async {
        if item.original.isFileURL { return finish(item.original) }
        guard let data = await data(for: item), let file = try? history.save(data) else { return fail("이미지를 받지 못했어요") }
        finish(file)
    }

    @MainActor func openCrop(_ item: Item) async {
        guard let data = await data(for: item), let ext = imageExtension(data) else { return fail("이미지를 받지 못했어요") }
        // Hidden, so it is never listed as history. The page may only read files in this folder.
        let name = ".crop.\(ext)"
        do { try data.write(to: history.dir.appendingPathComponent(name)) } catch { return fail("자르기 화면을 열지 못했어요") }
        cropping = data
        if panel.isKeyWindow { panel.makeFirstResponder(grid) }
        _ = try? await grid.callAsyncJavaScript("openCrop(src)", arguments: ["src": "\(name)?\(UUID().uuidString)"], in: nil, contentWorld: .page)
    }

    @MainActor func drag(_ item: Item) async {
        guard let data = await data(for: item) else { return fail("이미지를 받지 못했어요") }
        // Let go before the download finished: nothing to carry any more.
        guard NSEvent.pressedMouseButtons & 1 == 1, let event = grid.lastMouse, let image = NSImage(data: data) else { return }
        guard let file = item.original.isFileURL ? item.original : try? history.save(data) else { return }
        let point = grid.convert(panel.mouseLocationOutsideOfEventStream, from: nil)
        let size = NSSize(width: 120, height: 120 * image.size.height / max(1, image.size.width))
        let dragged = NSDraggingItem(pasteboardWriter: file as NSURL)
        dragged.setDraggingFrame(NSRect(x: point.x - 60, y: point.y - size.height / 2, width: size.width, height: size.height), contents: image)
        grid.beginDraggingSession(with: [dragged], event: event, source: self)
        history.touch(file)
        copiedSinceOpen = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    func download(_ url: URL) async -> Data? {
        guard url.scheme == "https" || url.scheme == "http" else { return nil }
        guard let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 5)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    func finish(_ file: URL) {
        guard put(file, on: pasteboard) else { return fail("복사하지 못했어요") }
        history.touch(file)
        copiedSinceOpen = true
        say("")
        grid.evaluateJavaScript("toast('복사했어요! ⌘V로 붙여넣으세요')")
        // Reordering without taking focus hands the keyboard back to the chat app, so ⌘V lands there.
        if panel.isKeyWindow {
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }

    // The hidden page stays on Google, the grid stays on its own file.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, let target = action.targetFrame else { return decisionHandler(.cancel) }
        if webView == grid { return decisionHandler(url.isFileURL ? .allow : .cancel) }
        let host = "." + (url.host ?? "")
        let isGoogle = url.scheme == "https" && (host.hasSuffix(".google.com") || host.hasSuffix(".google.co.kr"))
        decisionHandler(!target.isMainFrame || isGoogle ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let code = (error as NSError).code
        // Cancelled loads (a newer search, or a blocked link) are not failures.
        if code != NSURLErrorCancelled && code != 102 {
            loading = false
            fail("검색하지 못했어요. 인터넷 연결을 확인해 주세요")
        }
    }
}

// MARK: - Start

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

if CommandLine.arguments.contains("--selftest") {
    selfTest()
} else {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let zzal = Zzal(history: History(dir: support.appendingPathComponent("Zzal")), pasteboard: .general)
    app.delegate = zzal
    withExtendedLifetime(zzal) { app.run() }
}
