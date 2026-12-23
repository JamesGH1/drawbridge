import AppKit

// Walks through the real panel with a pretend pointer: points, clicks, drags, closes, pulls. Run on the Mac by tools/build.sh; nothing is
// shown on the screen, and Safari is not asked anything. Never part of the app.
@main enum Walk {
    static var failures = 0
    static func check(_ name: String, _ ok: Bool) { if !ok { failures += 1; print("FAILED: \(name)") } }

    static let panel = Panel()
    static var list: TabList { panel.list }
    static var place = CGPoint(x: -500, y: -500), isDown = false

    static func rows(_ names: [String], current: Int = 0) -> [TabList.Row] {
        names.enumerated().map { TabList.Row(name: TabName(title: $1, site: ""), place: $0, isCurrent: $0 == current) }
    }

    static func all<T: NSView>(_ type: T.Type, in view: NSView) -> [T] { ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { all(type, in: $0) } }
    /// The titles as they stand on the screen, from the top; a row in his hand is not one of them.
    static func titles() -> [String] {
        settle()
        return all(TabRow.self, in: list).filter { $0.superview is NSTableRowView && $0.alphaValue > 0 }
            .sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }.compactMap { $0.accessibilityLabel() }
    }
    static func row(_ title: String) -> TabRow { all(TabRow.self, in: list).first { $0.accessibilityLabel() == title && $0.superview is NSTableRowView }! }

    static func settle(_ seconds: TimeInterval = 0.35) {
        panel.contentView?.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
        panel.contentView?.layoutSubtreeIfNeeded()
    }

    static func middle(_ view: NSView, fromRight: CGFloat? = nil) -> CGPoint {
        let box = view.convert(view.bounds, to: nil)
        return panel.convertPoint(toScreen: CGPoint(x: fromRight.map { box.maxX - $0 } ?? box.minX + 80, y: box.midY))
    }

    static func event(_ kind: NSEvent.EventType, clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(with: kind, location: panel.convertPoint(fromScreen: place), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
    }
    static func middleButton(_ kind: CGEventType) -> NSEvent {
        // Without a window of its own, such an event gives its place on the screen, counted from the top of the first one.
        let at = panel.convertPoint(fromScreen: place), top = NSScreen.screens.first?.frame.height ?? 0
        return NSEvent(cgEvent: CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: CGPoint(x: at.x, y: top - at.y), mouseButton: .center)!)!
    }
    static func point(at new: CGPoint) { place = new; list.mouseMoved(with: event(.mouseMoved)) }
    /// To the very view under the pointer, as macOS does.
    static func press(_ view: NSView, clicks: Int = 1) { isDown = true; view.mouseDown(with: event(.leftMouseDown, clicks: clicks)) }
    static func move(_ view: NSView, to new: CGPoint) { place = new; view.mouseDragged(with: event(.leftMouseDragged)); list.followPointer(after: 1 / 60) }
    static func letGo(_ view: NSView) { isDown = false; view.mouseUp(with: event(.leftMouseUp)) }
    static func under() -> NSView? { panel.contentView?.hitTest(panel.convertPoint(fromScreen: place)) }

    static func main() {
        _ = NSApplication.shared
        Pointer.place = { place }
        Pointer.isDown = { isDown }
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        func layout(_ width: CGFloat?) -> Layout { Layout.over(window: CGRect(x: 0, y: 0, width: 1728, height: 700), screen: screen, wanted: width)! }
        panel.place(layout(nil))
        list.isLeaving = false
        var picked: [Int] = [], closed: [Int] = [], arranged: [[Int]] = [], pulled: [CGFloat?] = []
        list.picked = { picked.append($0.place) }
        list.closed = { closed.append($0.place) }
        list.arranged = { arranged.append($0) }
        panel.pulled = { pulled.append($0) }

        let names = ["a", "b", "c", "d", "e"]
        list.show(rows(names), scrolls: true)
        check("shows the tabs in order", titles() == names)

        // Pointing and clicking
        point(at: middle(row("c")))
        check("the row under the pointer is lit, with an x", row("c").light == .rowAndClose && row("b").light == .none)
        check("the click reaches that row", under() === row("c"))
        press(row("c")); letGo(row("c"))
        check("a click opens", picked == [2] && closed.isEmpty)
        point(at: middle(row("d"), fromRight: 26))
        check("the x is lit under the pointer", row("d").light == .close)
        press(row("d")); letGo(row("d")); press(row("d")); letGo(row("d"))
        check("the x closes, once for a double click", closed == [3] && picked == [2])
        press(row("d")); point(at: middle(row("d"))); letGo(row("d"))
        check("pressed on the x, let go beside it: nothing", closed == [3] && picked == [2])

        settle(0.3)
        point(at: middle(row("d"), fromRight: 26))
        press(row("d"))
        list.show(rows(["b", "c", "d", "e", "f"]), scrolls: false)  // one closed, one opened meanwhile: another tab is in this row now
        letGo(under()!)
        check("the row became another tab under the button: nothing is closed", closed == [3])
        list.show(rows(names), scrolls: false)
        point(at: middle(row("e")))
        row("e").otherMouseDown(with: middleButton(.otherMouseDown)); row("e").otherMouseUp(with: middleButton(.otherMouseUp))
        check("the middle button closes", closed == [3, 4])

        // Tabs come and go
        point(at: middle(row("d")))
        list.show(rows(["a", "b", "c", "e"]), scrolls: false)
        check("one closed: the others move up", titles() == ["a", "b", "c", "e"])
        check("the next one is under the pointer, ready to close", row("e").light == .rowAndClose)
        list.show(rows(["a", "new", "b", "c", "e"]), scrolls: false)
        check("one opened", titles() == ["a", "new", "b", "c", "e"])
        list.show(rows(["x", "y"]), scrolls: false)
        check("all others", titles() == ["x", "y"])
        list.show(rows(["x"]), scrolls: false)
        point(at: middle(row("x")))
        check("the last tab has no x", row("x").light == .row)

        // Dragging
        list.show(rows(names), scrolls: false)
        _ = titles()
        point(at: middle(row("a")))
        var held = row("a")
        let from = place
        press(held)
        move(held, to: CGPoint(x: from.x + 5, y: from.y - 5))
        check("a trembling click is no drag", !list.isDragging)
        for step in 1...20 { move(held, to: CGPoint(x: from.x + 10, y: from.y - CGFloat(step) * 4)) }  // 80 pt: two rows down
        check("in his hand: the others made room", list.isDragging && titles() == ["b", "c", "d", "e"])
        letGo(held)
        check("dropped two lower", titles() == ["b", "c", "a", "d", "e"] && arranged == [[1, 2, 0, 3, 4]] && !list.isDragging)
        check("a drag opens nothing", picked == [2])
        list.show([1, 2, 0, 3, 4].map { rows(names)[$0] }, scrolls: false)
        check("the answer changes nothing", titles() == ["b", "c", "a", "d", "e"])

        held = row("e")
        point(at: middle(held))
        press(held)
        for _ in 1...10 { move(held, to: CGPoint(x: place.x, y: place.y + 20)) }
        check("Esc puts it back", list.putBack() && titles() == ["b", "c", "a", "d", "e"] && !list.isDragging)
        move(held, to: CGPoint(x: place.x, y: place.y - 60))
        letGo(held)
        check("and the rest of that drag does nothing", arranged.count == 1 && picked == [2] && !list.isDragging && titles() == ["b", "c", "a", "d", "e"])

        held = row("b")
        point(at: middle(held))
        press(held)
        move(held, to: CGPoint(x: place.x, y: place.y - 50))
        isDown = false
        list.followPointer(after: 1 / 60)
        check("the button came up unseen: dropped all the same", !list.isDragging && arranged.count == 2)
        point(at: middle(row("d")))
        press(row("d"))
        move(row("d"), to: CGPoint(x: place.x, y: place.y - 30))
        panel.vanish()
        check("the panel goes in the middle of a drag: nothing left over", !list.isDragging && arranged.count == 2)
        list.isLeaving = false
        isDown = false

        // A long list
        let many = (0..<80).map { "tab \($0)" }
        list.show(rows(many), scrolls: true)
        _ = titles()
        held = row("tab 0")
        point(at: middle(held))
        press(held)
        let bottom = panel.convertPoint(toScreen: list.convert(CGPoint(x: 100, y: 6), to: nil))
        for _ in 1...600 { move(held, to: bottom) }  // ten seconds at the lower end
        letGo(held)
        check("dragged to the very end of a long list", arranged.last?.last == 0 && arranged.last?.count == 80)

        // Keys
        list.show(rows(names, current: 1), scrolls: true)
        _ = titles()
        place = CGPoint(x: -500, y: -500)
        list.markCurrent()
        check("called: the tab in front is lit, but Return is not taken yet", row("b").light == .row && !list.isChosen)
        list.step(1); list.step(1)
        check("two down, and Return would open it", row("d").light == .row && row("b").light == .none && list.isChosen)
        place = CGPoint(x: -400, y: -400)
        list.show(rows(names + ["f"], current: 1), scrolls: false)
        check("the pointer moves over the page: the chosen one stays chosen", row("d").light == .row && list.isChosen)
        list.show(rows(["a", "new", "b", "c", "d", "e"], current: 2), scrolls: false)
        check("a tab opened above it: the same one stays chosen", row("d").light == .row && row("c").light == .none && list.isChosen)
        list.show(rows(["a", "new", "b", "d", "c", "d", "e"], current: 2), scrolls: false)
        check("a tab of the same name lands on its old place: one is lit, and that one is chosen", all(TabRow.self, in: list).filter { $0.light == .row }.count == 1 && list.isChosen)
        list.show(rows(["a", "new", "b", "c", "d", "e"], current: 2), scrolls: false)
        list.show(rows(["a", "new", "b", "c", "d2", "e"], current: 2), scrolls: false)
        check("it renamed itself: still chosen", row("d2").light == .row && list.isChosen)
        list.show(rows(["a", "new", "b", "c", "e"], current: 2), scrolls: false)
        settle()
        check("it is gone: none is chosen", !list.isChosen && row("e").light == .none)
        list.show(rows(names, current: 1), scrolls: false)
        for _ in 1...9 { list.step(1) }
        check("stops at the end", row("e").light == .row)
        for _ in 1...9 { list.step(-1) }
        check("stops at the top", row("a").light == .row)
        picked = []
        list.openMarked()
        check("Return opens the lit one", picked == [0])
        point(at: middle(row("c")))
        check("the pointer moves: it leads again", row("c").light == .rowAndClose && !list.isChosen)
        list.openMarked()
        check("Return means nothing then", picked == [0])

        // Pulling the edge
        let edge = all(PanelEdge.self, in: panel.contentView!)[0]
        func grab() { place = panel.convertPoint(toScreen: edge.convert(CGPoint(x: edge.bounds.midX, y: edge.bounds.midY), to: nil)) }
        grab()
        check("the edge takes the click itself, also on its bar", under() === edge && edge.acceptsFirstMouse(for: nil))
        press(edge); letGo(edge)
        check("a click on the edge changes nothing", pulled.isEmpty)
        press(edge); move(edge, to: CGPoint(x: place.x + 90, y: place.y)); settle(0.05)
        check("follows the hand", list.frame.width == 378 && panel.isHeld)
        move(edge, to: CGPoint(x: place.x + 900, y: place.y))
        check("no wider than the limit", list.frame.width == Layout.widths.upperBound && panel.frame.width > list.frame.maxX)
        move(edge, to: CGPoint(x: place.x - 1200, y: place.y))
        check("no narrower", list.frame.width == Layout.widths.lowerBound)
        letGo(edge)
        check("kept when he lets go", pulled == [Layout.widths.lowerBound] && !panel.isHeld)
        panel.place(layout(200))
        check("narrow: still all there", titles() == names && list.frame.width == 200)
        grab()
        press(edge, clicks: 2); letGo(edge)
        check("a double click puts it back", pulled.count == 2 && pulled[1] == nil)
        panel.place(layout(nil))

        grab()
        press(edge); move(edge, to: CGPoint(x: place.x + 60, y: place.y))
        check("Esc while pulling puts it back", panel.isHeld && panel.putBack() && !panel.isHeld && list.frame.width == 288)
        move(edge, to: CGPoint(x: place.x + 60, y: place.y)); letGo(edge)
        check("and the rest of that pull does nothing", list.frame.width == 288 && pulled.count == 2)
        grab()
        press(edge); move(edge, to: CGPoint(x: place.x + 60, y: place.y))
        panel.leave()
        check("the panel leaves in the middle of a pull: nothing left over", !panel.isHeld)
        letGo(edge)
        list.isLeaving = false
        panel.place(layout(nil))

        // Nothing stays behind
        list.forget()
        settle()
        let words = all(NSTextField.self, in: panel.contentView!).map(\.stringValue) + all(NSView.self, in: panel.contentView!).compactMap(\.toolTip)
        check("forget: no title is left", !words.contains { names.contains($0) || many.contains($0) } && all(TabRow.self, in: list).isEmpty)

        print(failures == 0 ? "walk done, nothing wrong" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
