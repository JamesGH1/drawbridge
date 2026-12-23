import CoreGraphics
import Foundation

// Checks the decisions in app/Sources/Rules.swift. Built and run on the Mac by tools/build.sh.
var failures = 0
func check(_ name: String, _ ok: Bool) { if !ok { failures += 1; print("FAILED: \(name)") } }

@main enum Tests {
    static func main() {
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let window = CGRect(x: 0, y: 0, width: 1728, height: 1084)
        let l = Layout.over(window: window, screen: screen)!
        check("a sixth of the screen", l.panel.width == 288)
        check("below Safari's bars", l.panel.maxY == window.maxY - Layout.bars)
        check("strip reaches the very edge", l.strip.contains(CGPoint(x: 0, y: 500)))
        check("strip is thin", !l.strip.contains(CGPoint(x: 6, y: 500)))
        check("no strip beside the window buttons", !l.strip.contains(CGPoint(x: 0, y: window.maxY - 20)))
        check("small window: no panel", Layout.over(window: CGRect(x: 0, y: 0, width: 400, height: 900), screen: screen) == nil)
        let off = Layout.over(window: CGRect(x: -200, y: 0, width: 1400, height: 1000), screen: screen)!
        check("window half off the screen: panel still on it", off.panel.minX >= 0 && off.strip.contains(CGPoint(x: 0, y: 500)))
        let second = Layout.over(window: CGRect(x: 1928, y: 100, width: 1200, height: 900), screen: CGRect(x: 1728, y: 0, width: 1920, height: 1080))!
        check("second screen", second.panel.minX == 1936 && second.panel.width == 320)

        let wide = Layout.over(window: window, screen: screen, wanted: 420)!
        check("as wide as he pulled it", wide.panel.width == 420 && wide.strip == l.strip)
        check("never wider than the limit", Layout.over(window: window, screen: screen, wanted: 9000)!.panel.width == Layout.widths.upperBound && wide.most == Layout.widths.upperBound)
        check("never narrower", Layout.over(window: window, screen: screen, wanted: -5)!.panel.width == Layout.widths.lowerBound)
        let small = Layout.over(window: CGRect(x: 0, y: 0, width: 600, height: 900), screen: screen, wanted: 500)!
        check("a small window keeps its page in sight", small.panel.width == 360 && small.most == 360)
        check("a slip to the left is forgiven", l.keeps(CGPoint(x: -30, y: 500)) && !l.keeps(CGPoint(x: -60, y: 500)))
        check("beside it on the right: gone", l.keeps(CGPoint(x: l.panel.maxX + 20, y: 500)) && !l.keeps(CGPoint(x: l.panel.maxX + 30, y: 500)))

        let edge = CGPoint(x: 1, y: 500), page = CGPoint(x: 900, y: 500), inside = CGPoint(x: 150, y: 500)
        var r = Reveal()
        check("does not come at once", r.pointer(at: edge, layout: l, buttonDown: false, now: 0) == .stay && r.isCounting)
        check("comes after a rest", r.pointer(at: edge, layout: l, buttonDown: false, now: 0.06) == .come && r.isOut)
        check("stays while pointed at", r.pointer(at: inside, layout: l, buttonDown: false, now: 5) == .stay)
        check("a slip is forgiven", r.pointer(at: page, layout: l, buttonDown: false, now: 5.1) == .stay)
        check("back in time", r.pointer(at: inside, layout: l, buttonDown: false, now: 5.2) == .stay && !r.isCounting)
        check("away: counts", r.pointer(at: page, layout: l, buttonDown: false, now: 6) == .stay)
        check("away: leaves", r.pointer(at: page, layout: l, buttonDown: false, now: 6.3) == .leave && !r.isOut)
        r.reset()
        _ = r.pointer(at: edge, layout: l, buttonDown: false, now: 10)
        check("passing over does nothing", r.pointer(at: page, layout: l, buttonDown: false, now: 10.03) == .stay && !r.isCounting)
        check("a drag does nothing", r.pointer(at: edge, layout: l, buttonDown: true, now: 11) == .stay
            && r.pointer(at: edge, layout: l, buttonDown: true, now: 12) == .stay)

        r.call()
        check("called by a key: stays without the pointer", r.pointer(at: page, layout: l, buttonDown: false, now: 20) == .stay
            && r.pointer(at: page, layout: l, buttonDown: false, now: 30) == .stay && r.isOut && r.isCalled)
        check("called, the pointer only beside it: still called", r.pointer(at: CGPoint(x: l.panel.maxX + 10, y: 500), layout: l, buttonDown: false, now: 30.5) == .stay && r.isCalled)
        check("called, visited, left: leaves", r.pointer(at: inside, layout: l, buttonDown: false, now: 31) == .stay && !r.isCalled
            && r.pointer(at: page, layout: l, buttonDown: false, now: 32) == .stay && r.pointer(at: page, layout: l, buttonDown: false, now: 32.3) == .leave)
        r.call()
        r.dismiss()
        check("sent away: not back while the pointer rests at the edge", !r.isOut && r.pointer(at: edge, layout: l, buttonDown: false, now: 40) == .stay
            && r.pointer(at: edge, layout: l, buttonDown: false, now: 41) == .stay && !r.isOut)
        check("back after leaving the edge", r.pointer(at: page, layout: l, buttonDown: false, now: 42) == .stay
            && r.pointer(at: edge, layout: l, buttonDown: false, now: 43) == .stay && r.pointer(at: edge, layout: l, buttonDown: false, now: 43.1) == .come)

        func n(_ all: String...) -> [TabName] { all.map { TabName(title: $0, site: String($0.prefix(1))) } }
        check("close: same place", TabFinder.sure(1, was: n("a", "b", "c"), now: n("a", "b", "c")) == 1)
        check("close: it renamed itself", TabFinder.sure(1, was: n("a", "b1", "c"), now: n("a", "b2", "c")) == 1)
        check("close: another page in its place: no", TabFinder.sure(1, was: n("a", "b", "c"), now: n("a", "x", "c")) == nil)
        check("close: everything shifted: found again by its name", TabFinder.sure(1, was: n("a", "b1", "b2"), now: n("b1", "b2", "c")) == 0)
        check("close: one opened before it", TabFinder.sure(1, was: n("a", "b", "c"), now: n("a", "new", "b", "c")) == 2)
        check("close: twins and one gone: no", TabFinder.sure(0, was: n("a", "a", "c"), now: n("a", "c")) == nil)
        check("close: twins, one gone and another opened: no", TabFinder.sure(0, was: n("a", "a", "c"), now: n("a", "c", "d")) == nil)
        check("close: another one renamed itself meanwhile", TabFinder.sure(0, was: n("a", "b1", "c"), now: n("a", "b2", "c")) == 0)
        check("close: gone already", TabFinder.sure(1, was: n("a", "b", "c"), now: n("a", "c")) == nil && TabFinder.sure(7, was: n("a"), now: n("a")) == nil)

        func order(_ places: [Int], _ prints: [Int]) -> TabOrder { TabOrder(places, prints: prints)! }
        check("Safari's own order is no order of his", TabOrder([0, 1, 2], prints: [5, 6, 7]) == nil && TabOrder([], prints: []) == nil)
        check("nonsense is refused", TabOrder([0, 0, 2], prints: [5, 6, 7]) == nil && TabOrder([1, 0], prints: [5, 6, 7]) == nil)
        var o = order([2, 0, 1], [10, 11, 12])
        o.follow([10, 11, 12])
        check("order: nothing new", o.places == [2, 0, 1])
        o.follow([10, 99, 12])
        check("order: a tab went to another page", o.places == [2, 0, 1])
        o.follow([10, 99, 12, 13])
        check("order: opened at the end", o.places == [2, 0, 1, 3])
        o.follow([10, 50, 99, 12, 13])
        check("order: opened beside its page", o.places == [3, 0, 1, 2, 4])
        o.follow([50, 99, 12, 13])
        check("order: one closed", o.places == [2, 0, 1, 3])
        o.follow([13, 50, 99, 12])
        check("order: moved in Safari", o.places == [3, 1, 2, 0])
        o.follow([1, 2, 3])
        check("order: still one of each", o.places.sorted() == [0, 1, 2])
        o.follow([])
        o.follow([4, 5])
        check("order: emptied and filled", o.places == [0, 1])
        var twins = order([1, 0, 2], [7, 7, 8])
        twins.follow([7, 8])
        check("order: twins", twins.places.sorted() == [0, 1])

        check("same place", TabFinder.place(of: "B", near: 1, of: 3, in: ["A", "B", "C"]) == 1)
        check("a tab opened before it", TabFinder.place(of: "B", near: 1, of: 3, in: ["A", "new", "B", "C"]) == 2)
        check("nearest of two alike", TabFinder.place(of: "B", near: 3, of: 5, in: ["B", "x", "x", "x", "B"]) == 4)
        check("closed meanwhile: none", TabFinder.place(of: "B", near: 1, of: 3, in: ["A", "C"]) == nil)
        check("renamed itself: same place", TabFinder.place(of: "(1) Inbox", near: 1, of: 3, in: ["A", "(2) Inbox", "C"]) == 1)

        check("letter from the site", Badge(title: "A long video - YouTube").letter == "Y")
        check("same site, same colour", Badge(title: "One - YouTube").colour == Badge(title: "Two - YouTube").colour)
        check("counter in front", Badge(title: "(3) Inbox").letter == "3")
        check("no letters", Badge(title: "—").letter == "•" && Badge(title: "").letter == "•")
        check("title ending in a dash", Badge(title: "Hello - ").letter == "•" || Badge(title: "Hello - ").letter == "H")
        check("site from a long address", SiteName.of("https://www.github.com/a/b?token=secret#x") == "github.com")
        check("user and port dropped", SiteName.of("https://me:pass@Example.com:8443/") == "example.com")
        check("not a website: nothing", ["favorites://", "about:blank", "", "file:///Users/x", "https://a b/"].allSatisfy { SiteName.of($0) == "" })
        check("icon names, nearest first", SiteName.files(for: "gist.github.com") == ["gist_github_com", "github_com"])
        check("no icon for a bare name", SiteName.files(for: "localhost").isEmpty)
        check("letter from the site when known", Badge(title: "Front page", site: "bbc.com").letter == "B")
        check("letter from the site's own name", Badge(title: "x", site: "app.slack.com").letter == "S")
        let added = Favourite.page(title: "A page", address: "https://me:pw@www.example.org/a?b=c#d")
        check("a page becomes a favourite, without its password", added?.address == "https://www.example.org/a?b=c#d" && added?.name == "A page")
        check("no title: the site's name", Favourite.page(title: "", address: "https://www.example.org/")?.name == "example.org")
        check("not a website: no favourite", ["favorites://", "http://example.org/", "javascript:alert(1)", "file:///etc/passwd", "", "about:blank"]
            .allSatisfy { Favourite.page(title: "x", address: $0) == nil })
        check("the first favourites are good addresses", !Favourite.packed.isEmpty && Favourite.packed.allSatisfy { Favourite.page(title: $0.name, address: $0.address) == $0 })
        check("drag forward and back", moving([1, 2, 3, 4], from: 0, to: 2) == [2, 3, 1, 4] && moving([1, 2, 3, 4], from: 3, to: 1) == [1, 4, 2, 3])
        check("drag to nowhere", moving([1, 2], from: 0, to: 5) == [1, 2])
        // What the extension may say
        let said: [String: Any] = ["ask": 7, "ids": [11, 12, 13, 14, 15], "current": 1, "playing": [2, 4], "muted": [0, 4]]
        var report = SoundReport(said)
        check("a report: playing, muted, both, quiet", report?[2] == .playing && report?[0] == .muted && report?[4] == .muted && report?[3] == TabSound.none)
        check("Safari's own number for a tab", report?.id(2) == 13 && report?.id(5) == nil)
        check("it fits these tabs only", report!.fits(count: 5, current: 1) && !report!.fits(count: 6, current: 1) && !report!.fits(count: 5, current: 2) && report!.fits(count: 5, current: nil))
        report!.turn(2, muted: true); report!.turn(4, muted: false)
        check("his click shows at once", report![2] == .muted && report![4] == .playing)
        report!.move(front: 3); report!.move(front: 99); report!.move(front: nil)
        check("another tab in front: the signs stay", report!.fits(count: 5, current: 3) && report![2] == .muted)
        func with(_ key: String, _ value: Any) -> SoundReport? { SoundReport(said.merging([key: value]) { $1 }) }
        check("numbers only: no words get through", with("title", "Inbox") == nil && with("playing", ["Inbox"]) == nil && with("current", "https://a.b") == nil && with("ids", ["a", "b", "c", "d", "e"]) == nil && SoundReport("x") == nil && SoundReport(nil) == nil)
        check("no number out of range", with("playing", [5]) == nil && with("muted", [-1]) == nil && with("current", 5) == nil && with("ids", [1, 1, 2, 3, 4]) == nil)
        check("a window without tabs", SoundReport(["ask": 1, "ids": [Int](), "current": -1, "playing": [Int](), "muted": [Int]()])?.fits(count: 3, current: 0) == false)
        check("the way through the mailbox changes nothing", report == (try? JSONDecoder().decode(SoundReport.self, from: JSONEncoder().encode(report!))))

        // Which answers count
        var asked = Questions()
        let one = asked.next(window: 5, now: 0), two = asked.next(window: 5, now: 0.5)
        check("an answer counts, also a late one, and one that comes twice", asked.takes(one) && asked.takes(two) && asked.takes(two))
        check("an older one after a newer one doesn't", !asked.takes(one))
        check("nor one that was never asked", !asked.takes(99))
        let before = asked.next(window: 5, now: 1), click = asked.next(window: 5, isClick: true, now: 1)
        check("from before his click: no longer", !asked.takes(before) && asked.takes(click))
        let here = asked.next(window: 5, now: 2), there = asked.next(window: 6, now: 2)
        check("about another window: no longer", !asked.takes(here) && asked.takes(there) && asked.window == 6)
        check("asked again now and then, at once in another window", !asked.isDue(window: 6, now: 3.9) && asked.isDue(window: 6, now: 4) && asked.isDue(window: 7, now: 2.1))
        _ = asked.next(window: 6, now: 10); _ = asked.next(window: 6, now: 12)
        check("silence is noticed, from the first question without an answer", !asked.isSilent(now: 13.9) && asked.isSilent(now: 14))
        asked.rest()
        check("nobody asks: no silence", !asked.isSilent(now: 99))
        check("and it is over with the next answer", asked.takes(asked.next(window: 6, now: 100)) && !asked.isSilent(now: 200))

        // A site's own colour
        func icon(_ parts: [([UInt8], Int)]) -> Tone { Tone(pixels: parts.flatMap { Array(repeating: $0.0, count: $0.1) }.flatMap { $0 }) }
        let red = icon([([255, 255, 255, 255], 700), ([255, 0, 51, 255], 300)]), blue = icon([([0, 0, 0, 0], 500), ([23, 103, 206, 255], 500)])
        check("the colour in a white icon", red.hue > 0.93 && red.saturation > 0.9)
        check("nothing counts where the icon is clear", abs(blue.hue - 0.594) < 0.02)
        check("half clear pixels keep their hue", abs(icon([([12, 52, 103, 128], 400)]).hue - 0.594) < 0.02)
        check("black and white: grey", icon([([255, 255, 255, 255], 500), ([20, 20, 22, 255], 500)]).saturation == 0)
        check("the stronger of two", abs(icon([([30, 215, 96, 255], 700), ([255, 0, 0, 255], 300)]).hue - 0.39) < 0.03)
        for n in 0..<48 {
            for tone in [Tone(hue: Double(n) / 48, saturation: 0.8), Tone(hue: Double(n) / 48, saturation: 0.3), Tone(hue: 0, saturation: 0)] {
                for use in [Tone.Use.onDark, .onLight, .behindWhite] {
                    let colour = tone.colour(use)
                    if abs(Tone.luminance(colour) - use.rawValue) > 0.01 || !colour.allSatisfy((0...1).contains) { check("hue \(n) is as light as it should be \(use)", false) }
                }
            }
        }
        check("white on a tile is easy to read", 1.05 / (Tone.Use.behindWhite.rawValue + 0.05) > 4.5)
        check("colour in range", (0..<360).contains(Badge(title: "Ünïcödé 漢字 🎉").colour))
        print(failures == 0 ? "tests passed" : "\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}
