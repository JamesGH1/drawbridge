# Notes on Safari and macOS

What it took to build a panel over Safari, in case it saves somebody a day. **[seen]** worked or failed on one Mac (macOS 27.3, Safari 27.3, December 2026);
**[read]** comes from documents or source code and was not tried.

## Safari's tabs

- **They can be hidden, all of them,** though Safari's settings offer only Separate, Compact and Vertical [seen]. Safari 27.3 keeps the layout as a number, `TabBarStyle` (0, 1, 2), and
  doesn't check it. With 3 none of its three tab bars feels meant: no row, no icon column, just the toolbar, and the page over the whole width.
  - To look at it once, saving nothing: quit Safari, then `open -a Safari --args -TabBarStyle 3`.
  - To keep it: `defaults write com.apple.Safari TabBarStyle -int 3`, then start Safari again. macOS refuses this unless the terminal has Full Disk Access (System Settings > Privacy & Security). That
    opens **all** your files to everything you run in that terminal, so give it for this one line and take it back. Leave `sshd-keygen-wrapper` off in that list: it opens
    them to everybody who comes in over the network.
  - To undo it: View > Tab Layout, and choose one.
  - Its price: no promise from Apple, so an update may end it; and with no tabs on the screen you need another way to them (Drawbridge, Ctrl-Tab, Shift-Cmd-\).
- It does not make the page taller: tabs in Compact share their row with the address [seen]. An extension can't hide them: no `tabs.hide`, no `sidebarAction` (MDN) [read].
- How it was found: `dyld_info -disassemble` and `-section __TEXT __cstring` read Safari's framework straight out of macOS's shared cache, by its path under `/System/Library/PrivateFrameworks`.
- **Moving a tab from outside loads its page again,** with a new process, every time (7 moves, simple and real websites) [seen]. That loses a half-filled
  form. So Drawbridge keeps an order of its own and never tells Safari.
- Closing a tab from outside takes about 20 ms, and the tab in front stays in front [seen].

## Apple events from a sandboxed app

- Events built by hand with `NSAppleEventDescriptor` work from the sandbox, with `com.apple.security.automation.apple-events` and Safari named in
  `com.apple.security.temporary-exception.apple-events` [seen]. The codes are in Safari's `Safari.sdef`.
- Safari's window id is macOS's own window number, so `CGWindowListCopyWindowInfo` finds the front window without asking for any name [seen].
- `AEDeterminePermissionToAutomateTarget` sometimes never returns: give it a queue of its own [read]. Ask Safari nothing while macOS's question is on
  the screen: that can close it [read].
- An app signed without a certificate counts as a new app after every build, so macOS asks again. `tccutil reset AppleEvents <id>` first, or it may refuse
  in silence. What the app saved in its container survives [seen].

## A panel in an app that is never in front

- A borderless `.nonactivatingPanel` that cannot become key leaves the keyboard with Safari. A click counts the first time only if the very view under the
  pointer returns true from `acceptsFirstMouse` [seen].
- `NSEvent.addGlobalMonitorForEvents` sees the pointer in a sandboxed app without any permission [seen]. It does not see movement over your own panel: use
  a tracking area there.
- For a smooth slide, animate the content (`sublayerTransform.translation.x`) and leave the window where it is. It can turn back halfway: start from the
  presentation layer's value. A duration of 0 means "default" to Core Animation, not "at once" [seen].
- `RegisterEventHotKey` hands an app only the keys it names, without a permission. The sandbox accepts plain arrows, Return and Esc too [seen: accepted].
  A held key does not repeat by itself [read].
- In a drag, remember where the button went down, not where the pointer is when the drag begins: a quick hand is already further [seen].

## How long should a hover panel wait?

Read in the browsers' source or notes in December 2026, not tried in them.

| | Brave | Zen | Firefox | Chrome | Drawbridge |
| --- | --- | --- | --- | --- | --- |
| Rest before it comes | 0 | 0 | 0.2 s | 0.05 to 0.2 s | 0.05 s |
| Stays after leaving | 0 | 0.15 s | 0 | 0 | 0.25 s |
| Slide in / out | 0.12 s | 0.25 / 0.15 s | 0.2 s | 0.25 / 0.2 s | 0.26 / 0.18 s |
| Edge strip | 7 pt | 5 pt | none | none | 4 pt |

The top complaint everywhere is a panel that opens by accident.

## Which tab is playing sound, and muting it

- Safari's dictionary has nothing about sound, and macOS's own ways (`IOPMCopyAssertionsByProcess`, Core Audio's process list) name Safari's one shared sound process, not the tab [read].
- **An extension without any permission for websites can do both** [seen]: `audible` and `mutedInfo` come with every tab, address and title are left out, and `tabs.update(id, { muted: true })` is Safari's own
  mute. A muted tab still counts as `audible`. Safari sends no event when sound begins or ends, so it has to ask: about 1 ms.
- Give it no button: a click on one hands the extension that tab's title and address [seen: the title].
- `lastFocusedWindow` skips a private window the extension may not see, and names the one behind it: look at `focused` [read in WebKit]. `windows.getLastFocused` throws "Window not found" in a profile
  without a window [seen].

### From the extension to the app, without a developer team

- An app group is refused to an extension that is signed without a team ("Group containers identifiers should be prefixed by requestor's team ID"), though a plain sealed app gets it [seen]. What
  works: one named port, with `com.apple.security.temporary-exception.mach-register.global-name` for the app, `...mach-lookup.global-name` for the extension, and `CFMessagePort` [seen].
- To the extension: `SFSafariApplication.dispatchMessage`. It is dear, about 40 ms of work in Safari's helpers each time, so send few [seen].
- **Hold the port of `runtime.connectNative` in a variable outside any function.** Safari holds it only weakly: kept inside a function, it goes at the next memory cleaning, a second or two later, without a word,
  and no message arrives any more [seen, and read in `WebExtensionAPIPortCocoa.mm`].
- A page that stays loaded (manifest version 2, `persistent`) hears every message; a sleeping one misses them [read].
