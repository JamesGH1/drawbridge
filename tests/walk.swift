import AppKit

// Walks through the real panel with a pretend pointer: points, clicks, drags, closes, pulls. Run on the Mac by tools/build.sh; nothing is
// shown on the screen, and Safari is not asked anything. Never part of the app.
@main enum Walk {
    static var failures = 0
    static func check(_ name: String, _ ok: Bool) { if !ok { failures += 1; print("FAILED: \(name)") } }

    static let panel = Panel()
    static var list: TabList { panel.list }
    static var place = CGPoint(x: -500, y: -500), isDown = false

    static func rows(_ names: [String], current: Int = 0, playing: Set<Int> = [], muted: Set<Int> = []) -> [TabList.Row] {
        names.enumerated().map {
            TabList.Row(name: TabName(title: $1, site: ""), place: $0, isCurrent: $0 == current, sound: muted.contains($0) ? .muted : playing.contains($0) ? .playing : .none)
        }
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
        check("the last tab has no x", row("x").light == .only)

        // Sound: the speaker mutes, wherever it is, and nothing else does
        var turned: [TabList.Row] = []
        list.turned = { turned.append($0) }
        for speaker in [SoundSign.Place.onTheIcon, .beforeTheTitle] {
            SoundSign.place = speaker
            (picked, closed, turned) = ([], [], [])
            func onSpeaker(_ title: String) -> CGPoint {
                _ = titles()
                let view = row(title), box = view.convert(SoundSign.area(view.bounds), to: nil)
                return panel.convertPoint(toScreen: CGPoint(x: box.midX, y: box.midY))
            }
            list.show(rows(names, playing: [1, 2]), scrolls: false)
            settle(0.3)
            check("only tabs with sound wear the sign", names.map { row($0).sign.look?.sound } == [nil, .playing, .playing, nil, nil])
            point(at: middle(row("b")))
            check("pointed at the tab: the sign knows", row("b").sign.look?.isPointed == true && row("b").sign.look?.isOnSpeaker == false && row("c").sign.look?.isPointed == false)
            point(at: onSpeaker("b"))
            check("on the speaker, and the x is still there", row("b").light == .speaker(hasClose: true) && row("b").sign.look?.isOnSpeaker == true)
            check("the sign lets the click through to the row", under() === row("b"))
            press(row("b")); letGo(row("b"))
            check("a click mutes, and does nothing else", turned.map(\.place) == [1] && turned.last?.sound == .muted && picked.isEmpty && closed.isEmpty && row("b").sign.look?.sound == .muted)
            press(row("b")); letGo(row("b"))
            check("the next click, right after it, gives the sound back", turned.count == 2 && turned.last?.sound == .playing && row("b").sign.look?.sound == .playing)
            press(row("b")); point(at: middle(row("b"))); letGo(row("b"))
            check("pressed on the speaker, let go beside it: nothing", turned.count == 2 && picked.isEmpty)
            press(row("b")); point(at: onSpeaker("b")); letGo(row("b"))
            check("and the other way round", turned.count == 2 && picked.isEmpty)
            press(row("b"))
            list.show(rows(["new", "b", "c", "d", "e"], playing: [1, 2]).map { var row = $0; row.name.title = row.name.title == "b" ? "another" : row.name.title; return row }, scrolls: false)
            letGo(under()!)
            check("another tab came under the button: it is left alone", turned.count == 2)
            list.show(rows(names, playing: [1, 2]), scrolls: false)
            point(at: onSpeaker("d")); press(row("d")); letGo(row("d"))
            check("a quiet tab has no speaker: the click opens it", turned.count == 2 && picked == [3])
            point(at: middle(row("b"), fromRight: 26)); press(row("b")); letGo(row("b"))
            check("the x of a tab with sound closes", closed == [1] && turned.count == 2)
            settle(0.3)
            list.show(rows(["b"], playing: [0]), scrolls: false)
            point(at: onSpeaker("b"))
            check("the only tab: a speaker, no x", row("b").light == .speaker(hasClose: false))
            press(row("b")); letGo(row("b"))
            check("and it mutes", turned.count == 3)
            point(at: middle(row("b")))
            check("pointed at anywhere, its speaker shows", row("b").sign.look?.isPointed == true)
            list.show(rows(names, playing: [1]), scrolls: false)
            list.step(1); list.step(-9)
            for _ in 0..<1 { list.step(1) }  // the keys light the second tab while the pointer rests on its icon
            place = onSpeaker("b")
            list.step(-1); list.step(1)
            press(row("b")); letGo(row("b"))
            check("lit by the keys: a click on the icon mutes only where the speaker can be seen", turned.count == (speaker == .onTheIcon ? 3 : 4))
            picked = [3]; turned = Array(turned.prefix(3))
            place = CGPoint(x: -500, y: -500); list.mouseMoved(with: event(.mouseMoved))
            list.show(rows(names, playing: [1]), scrolls: false)
            _ = titles()
            point(at: onSpeaker("b"))
            let taken = row("b")
            press(taken)
            for step in 1...12 { move(taken, to: CGPoint(x: place.x, y: place.y - CGFloat(step))) }
            check("he can take the tab by its speaker", list.isDragging)
            letGo(taken)
            check("a drag mutes nothing", turned.count == 3 && !list.isDragging)
        }
        SoundSign.place = .onTheIcon
        (picked, closed, arranged) = ([2], [3, 4], [])
        settle(0.3)

        // The gear
        let gear = all(GearCell.self, in: list)[0]
        func middleOf(_ view: NSView) -> CGPoint { let box = view.convert(view.bounds, to: nil); return panel.convertPoint(toScreen: CGPoint(x: box.midX, y: box.midY)) }
        list.show(rows((0..<60).map { "tab \($0)" }), scrolls: false)
        settle()
        point(at: middleOf(gear))
        check("the gear stands free, whatever lies behind", under() === gear && gear.acceptsFirstMouse(for: nil) && all(TabRow.self, in: list).allSatisfy { $0.light == .none })
        check("under the tabs' icons", abs(gear.convert(gear.bounds, to: list).midX - 28) < 0.5)
        let page = list.page, table = all(NSScrollView.self, in: list)[0]
        var loudened: [Double] = [], placed: [SoundSign.Place] = []
        page.loudened = { loudened.append($0) }
        page.placed = { placed.append($0); SoundSign.place = $0; list.placeSigns() }
        list.about = { "how things stand" }
        page.fill(loudness: 0.6)
        page.fill(place: .onTheIcon)
        list.show(rows(names, playing: [1]), scrolls: false)
        let before = table.frame
        press(gear); letGo(gear)
        settle()
        check("the gear brings its page up, and the tabs stay above it", list.isPageOut && gear.isOpen && table.frame.minY == before.minY + page.height && table.frame.maxY == before.maxY && titles() == names)
        check("beside it stands how things are", all(NSTextField.self, in: list).contains { $0.stringValue == "how things stand" && !$0.isHidden })
        check("the page says what is chosen", page.rows.map(\.isChosen) == [true, false] && page.bar.level == 0.6)

        func onBar(_ part: CGFloat) -> CGPoint { let box = page.bar.convert(page.bar.bounds, to: nil); return panel.convertPoint(toScreen: CGPoint(x: box.minX + 26 + 11 + (box.width - 54 - 22) * part, y: box.midY)) }
        point(at: onBar(0.3))
        check("the slider takes the click itself, the first one too", under() === page.bar && page.bar.acceptsFirstMouse(for: nil))
        press(page.bar)
        check("pressed: it goes to the pointer, and nothing is saved yet", page.bar.level == 0.3 && loudened.isEmpty)
        move(page.bar, to: onBar(0.8))
        move(page.bar, to: CGPoint(x: place.x + 900, y: place.y))
        check("no louder than full", page.bar.level == 1)
        move(page.bar, to: onBar(0.8)); letGo(page.bar)
        check("he lets go: told once", loudened == [0.8])
        press(page.bar); move(page.bar, to: onBar(0.01)); letGo(page.bar)
        check("at the left end it is silent", loudened == [0.8, 0])

        page.fill(loudness: 0.4)
        point(at: onBar(0.4)); press(page.bar); move(page.bar, to: onBar(0.9))
        check("the slider is in his hand, and names no keys for that", page.bar.isHeld && !panel.isHeld && page.bar.level == 0.9)
        check("Esc puts the slider back, and only that", panel.putBack() && page.bar.level == 0.4 && !page.bar.isHeld && list.isPageOut)
        move(page.bar, to: onBar(0.7)); letGo(page.bar)
        check("and the rest of that pull does nothing", loudened == [0.8, 0] && page.bar.level == 0.4)

        let other = page.rows[1]
        point(at: middle(other))
        check("the other place takes the click itself, on its words too", under() === other && other.acceptsFirstMouse(for: nil))
        press(other); letGo(other)
        settle(0.05)
        check("chosen, and told", placed == [.beforeTheTitle] && page.rows.map(\.isChosen) == [false, true])
        check("the tabs show it at once: the title makes room", all(NSTextField.self, in: row("b")).contains { $0.stringValue == "b" && $0.frame.minX == 47 + SoundSign.shift } && SoundSign.shift > 0)
        press(other); point(at: middle(row("a"))); letGo(other)
        check("pressed there, let go elsewhere: nothing", placed.count == 1)
        point(at: middle(page.rows[0])); press(page.rows[0]); letGo(page.rows[0])
        check("and back", placed == [.beforeTheTitle, .onTheIcon] && SoundSign.place == .onTheIcon)
        picked = []
        point(at: middle(row("c"))); press(row("c")); letGo(row("c"))
        check("the tabs above it still open", picked == [2])

        check("Esc puts the page away, and only that", panel.putBack() && !list.isPageOut && !panel.putBack())
        settle()
        check("the tabs have their room back", table.frame == before && titles() == names)
        point(at: CGPoint(x: onBar(0.5).x, y: middleOf(gear).y + 40))
        check("nothing of the page is left under the pointer", !(under() is LoudnessBar || under() is PlaceRow))
        list.bring(page: true); settle()
        point(at: onBar(0.4)); press(page.bar); move(page.bar, to: onBar(0.9))
        panel.vanish()
        letGo(page.bar)
        check("the panel goes with the slider in his hand: its page too, and nothing is changed", !list.isPageOut && !page.bar.isHeld && loudened == [0.8, 0] && page.bar.level == 0.4)
        check("it doesn't come while the panel leaves", !list.bring(page: true))
        list.isLeaving = false
        list.bring(page: true); settle()
        point(at: middle(page.rows[1])); press(page.rows[1])
        list.isLeaving = true
        check("while the panel leaves the page takes no click", !(under() is PlaceRow))
        letGo(page.rows[1])
        check("nor the end of one", placed.count == 2)
        list.isLeaving = false
        list.bring(page: false); settle()
        point(at: middleOf(gear)); press(gear); letGo(gear); isDown = true; gear.mouseDown(with: event(.leftMouseDown, clicks: 2)); isDown = false; gear.mouseUp(with: event(.leftMouseUp, clicks: 2))
        check("a double click on the gear brings the page, and it stays", list.isPageOut)
        list.bring(page: false); settle()
        for height in [300, 350] as [CGFloat] {
            panel.place(Layout.over(window: CGRect(x: 0, y: 0, width: 1728, height: height), screen: screen)!)
            list.bring(page: true); settle()
            check("low windows: room for two tabs, or none of the favourites", table.frame.height >= 84 || list.favourites.isHidden)
            list.bring(page: false); settle()
        }
        panel.place(Layout.over(window: CGRect(x: 0, y: 0, width: 1728, height: 300), screen: screen)!)
        list.bring(page: true); settle()
        check("a low window: the favourites make room", list.favourites.isHidden && table.frame.height > 0 && table.frame.minY >= page.height)
        list.bring(page: false); settle()
        check("and come back", !list.favourites.isHidden)
        panel.place(layout(nil))
        (picked, closed) = ([2], [3, 4])
        list.show(rows(names), scrolls: false)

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
