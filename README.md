<img src="assets/icon.svg" width="64" height="64" alt="">

# Drawbridge

Safari's tabs, out of sight until you want them. Rest the pointer on the left edge of the window and they slide out over the page, with their icons
and full titles, and your favourites above them. Move away and they are gone. Small, native, and sealed.

<img src="assets/demo.svg" width="720" alt="A drawing of a browser window: the pointer touches the left edge, a panel with tabs slides out over the page, a tab is clicked, the panel slides away.">

*A drawing with made-up tabs, not a screenshot.*

## What it does

- **Point at the left edge** of Safari's window and click a tab. From the keyboard: ⌥⌘↓, then the arrows and Return; Esc sends it away.
- **Drag tabs** into your own order, close them with the x or the middle button.
- **Pull the panel's edge** to make it wider. Double-click puts it back.
- **Favourites:** + adds the page you are on, a right-click offers to remove one, dragging moves it.

## Sealed on purpose

An extension that shows your tabs can often see every website you open. Drawbridge is not an extension. It is an app in Apple's sandbox, allowed to talk to
Safari and to nothing else:

- no permission for the network, your files, the screen, the keyboard or Accessibility;
- it never reads a page's text or source and never runs a script in one;
- of each tab's address it keeps only the site's name, to choose an icon, and only while Safari is in front. The one exception: press + and that page's whole
  address is saved as a favourite;
- it saves two things: your favourites, and how wide you pulled the panel.

macOS enforces the network, the files and the other apps, and would ask you before the screen or the keyboard. The rest only the code holds: **the permission to talk to Safari would also allow reading pages,**
and Drawbridge simply never asks. [SAFETY.md](SAFETY.md) says what is held by what, and where the limits are. `tools/check-rules.sh` catches slips against
those rules, though not a determined cheat, and `tools/check-rules-test.sh` breaks them one by one to see that it does (both need GNU grep and sed, so Linux or
Homebrew's). There is no third-party code in the app.

## Build it

You need a Mac with an Apple chip, macOS 27, and Apple's Command Line Tools (`xcode-select --install`). There is no download: you build it yourself, best in a
folder that iCloud doesn't sync.

```sh
git clone https://github.com/JamesGH1/drawbridge.git
cd drawbridge
tools/build.sh            # compiles, runs the tests, leaves .build/Drawbridge.app
tools/build.sh install    # the same, then puts it in Applications and opens it
```

macOS then asks once whether Drawbridge may control Safari. It asks again after every new build, because the app is signed on your own Mac, without a
certificate. If nothing happens at the edge, the second line of the app's menu in the menu bar says why.

**Icons.** Website logos belong to their owners, so none are in this repo: each site gets a coloured letter. To pack in the real ones, edit
`icons/sites.txt`, then `brew install imagemagick librsvg`, run `python3 tools/get-icons.py`, and build again.

**To remove it:** quit it, run `tccutil reset AppleEvents com.james.drawbridge` so that macOS forgets the permission, delete it from Applications, and delete
`~/Library/Containers/com.james.drawbridge`.

## Where it stands

Version 0.4, early, made for one person's MacBook Pro with macOS 27.3 and Safari 27.3. The panel, switching tabs and the favourites are in use there. Dragging
and closing tabs, the keys and the width are new: they pass their tests but have hardly been tried. Full screen, a second screen, private windows, tab
groups and pinned tabs are untried. The build script was split off from the author's own on 2026-12-23 and has not run on a Mac in this form. No promises of support.

The code is written by AI models, directed by James. The comments and `SAFETY.md` speak of him because it was made for him. Things we found out about Safari
and macOS that may save you a day: [docs/notes.md](docs/notes.md). This is a cleaned copy of a private repo, so changes arrive in batches.

[MIT licence](LICENSE). The symbol in the app's icon is `panel-left-open` from [Lucide](https://github.com/lucide-icons/lucide), under [its own licence](assets/lucide-licence.txt). Not
affiliated with Apple.
