# Notes on Safari and macOS

What it took to build a panel over Safari, in case it saves somebody a day. **[seen]** worked or failed on one Mac (macOS 27.3, Safari 27.3, December 2026);
**[read]** comes from documents or source code and was not tried.

## Safari's tabs

- They cannot be hidden. The tab layouts are Separate, Compact and Vertical, and hiding the tabs would not make the page taller: they share their row
  with the address [seen]. An extension cannot do it either: no `tabs.hide`, no `sidebarAction` (MDN) [read].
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

## Which tab is playing sound?

All [read], nothing tried yet.

- Safari's dictionary has nothing about sound. It has a hidden `pid` for each tab (code `wpid`): the process of its page.
- While a page plays, WebKit raises a RunningBoard assertion called "WebKit Media Playback", and `IOPMCopyAssertionsByProcess` lists it without a permission. In
  the samples we found it names Safari and its shared GPU process, not the page's own. It is said to stay about 5 s after a pause.
- Core Audio's process list shows one process for all of Safari's sound: `com.apple.WebKit.GPU`.
- A web extension gets `audible` for each tab, by WebKit's code even without access to the website (address and title are then left out).
