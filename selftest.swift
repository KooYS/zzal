import Cocoa
import UniformTypeIdentifiers

/// `Zzal --selftest`: real Google search, private clipboard, temporary history. Never touches the user's own.
func selfTest() {
    func check(_ ok: Bool, _ name: String) {
        print(ok ? "ok   " : "FAIL ", name)
        if !ok { exit(1) }
    }
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("zzal-\(UUID().uuidString)")
    let board = NSPasteboard.withUniqueName()
    let history = History(dir: dir)

    let gif = Data(base64Encoded: "R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7")!
    let saved = try! history.save(gif)!
    check(saved.pathExtension == "gif", "GIF keeps its type")
    check(put(saved, on: board) && board.data(forType: .init(UTType.gif.identifier)) == gif, "GIF bytes reach the clipboard intact")
    check(try! history.save(Data("<html>".utf8)) == nil, "non-image is rejected")
    check(history.file(named: "../x.png") == nil && history.file(named: "index.html") == nil, "names outside history are rejected")

    // Three partial frames: a blue square moving over a red 40x20 canvas.
    let moving = Data(base64Encoded: "R0lGODlhKAAUAIEAAP8AAAAA/wAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQACgAAACwAAAAAKAAUAAAIOwABCBxIsKDBgwgTKlzIsKHDhxAjSpxIsaLFixgzatzI0WGAjwE6HgQZUmRBkiZPgkzJsqXLlzBjLgwIACH5BAEUAAIALBQACgAKAAQAgf8AAAAA/wAAAAAAAAgYAAEIBCBAQICDAQYSNIhQYUGECQc+RBgQACH5BAEeAAIALBoACgAKAAQAgf8AAAAA/wAAAAAAAAgYAAEIBCBAQICDAQYSNIhQYUGECQc+RBgQADs=")!
    let half = crop(moving, to: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))!
    let frames = CGImageSourceCreateWithData(half as CFData, nil)!
    check(CGImageSourceGetCount(frames) == 3, "cropped GIF keeps its frames")
    let delays = (0..<3).map { index -> Double in
        let info = CGImageSourceCopyPropertiesAtIndex(frames, index, nil) as? [CFString: Any]
        return (info?[kCGImagePropertyGIFDictionary] as? [CFString: Any])?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? 0
    }
    check(delays == [0.1, 0.2, 0.3], "cropped GIF keeps its timing \(delays)")
    let last = NSBitmapImageRep(cgImage: CGImageSourceCreateImageAtIndex(frames, 2, nil)!)
    let square = last.colorAt(x: 13, y: 1)!, canvas = last.colorAt(x: 2, y: 8)!
    check(last.pixelsWide == 20 && last.pixelsHigh == 10 && square.blueComponent > 0.8 && canvas.redComponent > 0.8, "cropped GIF frames are complete")
    check(crop(moving, to: CGRect(x: 2, y: 0, width: 1, height: 1)) == nil, "crop outside the image is refused")
    check(Shortcut().label == "⌥Z", "shortcut label")

    let zzal = Zzal(history: history, pasteboard: board)
    zzal.panel.ignoresMouseEvents = true // the window is on the real screen, so a passing scroll would land in it
    zzal.panel.orderFrontRegardless()

    Task { @MainActor in
        func wait(_ name: String, _ done: () async -> Bool) async {
            for _ in 0..<80 { if await done() { return check(true, name) }; try? await Task.sleep(nanoseconds: 250_000_000) }
            check(false, name)
        }
        func js(_ code: String) async -> Any? { try? await zzal.grid.evaluateJavaScript(code) }
        func snapshot(_ name: String) async {
            guard let i = CommandLine.arguments.firstIndex(of: "--shots"), let folder = CommandLine.arguments.dropFirst(i + 1).first else { return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            let image = try? await zzal.grid.takeSnapshot(configuration: nil)
            try? image?.tiffRepresentation?.write(to: URL(fileURLWithPath: "\(folder)/\(name).tiff"))
        }
        await wait("history opens first") { await js("document.querySelectorAll('main img').length") as? Int == 1 }

        zzal.field.stringValue = "무한도전 짤"
        zzal.search()
        check(zzal.status.isHidden, "searching shows no message")
        await wait("search fills the grid") { (await js("document.querySelectorAll('main img').length") as? Int ?? 0) > 20 }
        check(zzal.google.isHidden, "Google stays hidden")
        await wait("thumbnails render") { await js("[...document.images].filter(i => i.naturalWidth > 0).length > 8") as? Bool == true }
        let skew = await js("(() => { const d = [...document.images].filter(i => i.naturalWidth).map(i => Math.abs(i.naturalWidth / i.naturalHeight / parseFloat(i.closest('.tile').style.aspectRatio) - 1)).sort((a, b) => a - b); return d[d.length >> 1]; })()") as? Double
        check((skew ?? 1) < 0.03, "tile shapes match the images")
        check(zzal.grid.frame.height > 500, "grid fills the window")
        await snapshot("search")
        let top = await js("JSON.stringify([scrollY, ...[...document.querySelectorAll('section')].map(s => s.firstChild.getBoundingClientRect().top)])") as? String
        check(top == "[0,0,0,0]", "first row starts at the top \(top ?? "")")

        _ = await js("scrollTo(0, 1e6); 0")
        await wait("scrolling loads more") { zzal.items.count > 120 }
        check(Set(zzal.items.map(\.key)).count == zzal.items.count, "no result twice (\(zzal.items.count))")
        await wait("grid shows them all") { await js("document.querySelectorAll('main img').length") as? Int == zzal.items.count }

        // macOS may kill a page under memory pressure, and WebKit then reloads it.
        kill(zzal.grid.value(forKey: "_webProcessIdentifier") as! pid_t, SIGKILL)
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        await wait("results survive a page crash") { (await js("document.querySelectorAll('main img').length") as? Int ?? 0) > 20 }

        let found = zzal.items
        var full = 0
        for item in found.prefix(20) where await zzal.download(item.original) != nil { full += 1 }
        print("      originals reachable: \(full)/\(min(20, found.count))")

        let before = board.changeCount
        _ = await js("document.querySelector('.pick').click(); 0")
        var quiet = true
        await wait("one click copies") { quiet = quiet && zzal.status.isHidden; return board.changeCount != before && NSImage(pasteboard: board) != nil }
        print("      size:", NSImage(pasteboard: board)!.representations.map { "\($0.pixelsWide)x\($0.pixelsHigh)" })
        check(quiet && zzal.status.isHidden && zzal.grid.alphaValue == 1, "copying shows no message above the grid")
        await wait("toast says it was copied") { await js("document.getElementById('toast').className === 'on'") as? Bool == true }
        await snapshot("toast")
        check(zzal.panel.isVisible && zzal.items.count > 20, "window and results stay after copying")
        let kept = history.files().map { "\($0.lastPathComponent) \((try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate]) ?? "?")" }
        check(kept.count == 2 && !kept[0].hasPrefix(saved.lastPathComponent), "copied image is first in history \(kept)")

        check(zzal.panel.level == .normal, "window is not always on top")
        zzal.toggle()
        check(zzal.panel.isKeyWindow && zzal.items.count > 20, "shortcut brings an open window forward with its results")
        zzal.toggle()
        check(!zzal.panel.isVisible, "shortcut closes the focused window")
        zzal.toggle()
        await wait("history shows both, and they render") {
            await js("document.querySelectorAll('main img').length === 2 && [...document.querySelectorAll('main img')].every(i => i.naturalWidth > 0)") as? Bool == true
        }
        await snapshot("history")
        _ = await js("document.querySelectorAll('.pick')[1].click(); 0")
        await wait("clicking history copies it again and moves it first") {
            history.files().first?.lastPathComponent == saved.lastPathComponent
                && board.data(forType: .init(UTType.gif.identifier)) == gif
        }
        check(zzal.panel.isVisible && !zzal.panel.isKeyWindow, "window stays but gives the keyboard back")
        if let i = CommandLine.arguments.firstIndex(of: "--shots"), let frame = zzal.panel.contentView?.superview,
           let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
            frame.cacheDisplay(in: frame.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1] + "/window.png"))
        }
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton].compactMap(zzal.panel.standardWindowButton)
        check(buttons.count == 2 && buttons.allSatisfy { !$0.isHidden && $0.isEnabled }, "close and minimize buttons are usable")
        buttons[1].performClick(nil)
        await wait("minimize button works") { zzal.panel.isMiniaturized }
        zzal.toggle()
        await wait("shortcut brings it back") { !zzal.panel.isMiniaturized && zzal.panel.isVisible }
        buttons[0].performClick(nil)
        await wait("close button works") { !zzal.panel.isVisible }
        zzal.toggle()
        check(zzal.panel.isVisible, "closed window opens again")
        check(history.files().count == 2, "reuse adds no duplicate")

        // Crop the photo through the real screen: draw the top left quarter, then cut.
        _ = await js("document.querySelectorAll('.tile')[1].querySelector('[title=\"잘라서 쓰기\"]').click(); 0")
        await wait("crop screen opens") { await js("dialog.open && stage.querySelector('img').naturalWidth > 100") as? Bool == true }
        _ = await js("""
        dialog.setPointerCapture = () => {};
        window.go = (type, x, y) => { const b = stage.getBoundingClientRect();
          dialog.dispatchEvent(new PointerEvent(type, { clientX: b.left + b.width * x, clientY: b.top + b.height * y })) };
        go('pointerdown', .5, .5); go('pointerup', .5, .5); 0
        """)
        check(await js("dialog.open") as? Bool == true && history.files().count == 2, "a plain click cuts nothing")
        _ = await js("go('pointerdown', .75, .75); go('pointermove', .5, .5); go('pointermove', .25, .5); 0")
        await snapshot("crop")
        _ = await js("document.body.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true })); 0")
        check(await js("dialog.open") as? Bool == false && zzal.panel.isVisible, "Esc leaves the crop, not the window")
        _ = await js("dialog.showModal(); 0")
        let whole = NSBitmapImageRep(data: try! Data(contentsOf: history.files()[1]))!
        _ = await js("go('pointerup', .25, .5); 0")
        await wait("cut is copied and saved") { history.files().count == 3 }
        let piece = NSBitmapImageRep(data: board.data(forType: .png)!)!
        check(abs(piece.pixelsWide - whole.pixelsWide / 2) <= 1 && abs(piece.pixelsHigh - whole.pixelsHigh / 4) <= 1,
              "cut has the chosen size (\(piece.pixelsWide)x\(piece.pixelsHigh) of \(whole.pixelsWide)x\(whole.pixelsHigh))")

        let oldest = history.files().last!.lastPathComponent
        await wait("history shows the cut") { zzal.items.count == 3 }
        _ = await js("[...document.querySelectorAll('.tile')].find(t => t.querySelector('img').src.endsWith('\(oldest)')).querySelector('[title=\"맨 위에 고정\"]').click(); 0")
        await wait("pinned image goes first") { zzal.items.first?.key == oldest && zzal.items[0].pinned }
        let offsets = await js("""
        [...document.querySelectorAll('.tools button')].map(b => { const o = b.getBoundingClientRect(), i = b.firstChild.getBoundingClientRect();
          return Math.max(Math.abs(o.left + o.right - i.left - i.right), Math.abs(o.top + o.bottom - i.top - i.bottom)) / 2 }).sort().pop()
        """) as? Double
        check((offsets ?? 9) < 0.1, "button icons are centred")
        _ = await js("document.querySelectorAll('.tools button').forEach(b => b.style.opacity = 1); 0")
        await snapshot("pinned")
        try! history.togglePin(oldest)
        check(history.files().last?.lastPathComponent == oldest, "unpinning puts it back")
        try? FileManager.default.removeItem(at: dir)
        board.releaseGlobally()
        print("all passed")
        exit(0)
    }
    NSApp.run()
}
