# What Drawbridge may never do

Drawbridge sits beside the browser people log in to everything with, so these rules come before any feature. Only James, for whom it
was made, changes them, and a change is written here with its date.

| Never | What holds it |
| --- | --- |
| Reach the internet | macOS: both halves run in Apple's sandbox without the network permission. Having Safari or macOS open an address is the way round, and only our code holds that: his favourites. The extension's script runs in Safari itself: there Safari holds it, by the extension's own rule that it may load nothing but its one script |
| Read James's files | macOS: the same sandbox (it can list the keychain folder, whose contents are encrypted). It has a folder of its own, where it saves four things: his list of favourites and the width he pulled the panel to (James, 2026-12-22), how loud the click sounds are and which of the two places the speaker has (James, 2026-12-23: "I want a volume slider for the sounds and i want to select between the 2 modes"). macOS keeps the place of its menu bar icon there too |
| Control any app but Safari | macOS: the permission names Safari alone, and James can take it back in System Settings |
| Read a page's text or source, or run a script in it | **Our code only.** Safari's permission would allow it |
| Touch a page from inside Safari | **Safari:** the small extension (James, 2026-12-23: "let's proceed") asks for no website, so Safari gives it none ("does not have permission to read, alter, or transmit content from any webpages", its settings on his Mac). It has no button, because a click on one showed it that tab's name in a test |
| Let the extension say more than numbers | Our code, on both sides (`SoundReport.swift`): Safari's own number for each tab of the window in front, which is in front, which play, which are muted. They go through one mailbox: of all sealed programs, macOS lets only the app open it and only the extension write to it. A program that is not sealed, or claims the same right, could take the mailbox first, listen in on those numbers or send wrong ones: the worst it gets is a sign on the wrong tab, and his click muting that one |
| Mute a tab, except the one whose speaker he clicks | Our code: by Safari's own number for the tab that wears the sign, only one that plays or is muted, and only in the window in front |
| Keep a tab's address | Our code: `sites` in `Safari.swift` cuts it down to the site's name (`github.com`) and lets go of the rest at once (James, 2026-12-22, for the icons; before: never read). **Except the page he is on when he presses +:** its whole address and title are saved, on his Mac only (his request, 2026-12-22) |
| Open any address but James's favourites | Our code: https only, and only from his list, which changes only when he presses +, drags, or removes one (his request, 2026-12-22; before, that same day: a list fixed when the app was built) |
| Watch the keyboard, the clipboard or the screen | Our code asks for none of it; macOS would ask James first for keyboard and screen. **Except keys it names to macOS beforehand** (James, 2026-12-22): Option-Command-Up and -Down while Safari is in front, to call the panel; and Up, Down, Esc, and Return once an arrow has chosen a tab, only while the panel is out and he is at it (he called it, his pointer is on it, or he has a tab or its edge in his hand). A panel he called by key goes when he clicks elsewhere, or after 10 seconds without a key, unless he has moved his pointer onto it. macOS hands it those keys and nothing else he types, so it cannot see a password. It never takes the keyboard from Safari |
| Close a tab, except the one whose x (or middle button) he clicks | Our code (James, 2026-12-22). When it cannot tell which tab he meant, it closes none; never the last one of a window |
| Move a tab in Safari | Our code: his order is only shown in the panel. He allowed it on 2026-12-22; it is not used, because Safari would load the page again |
| Contain anyone else's code, or update itself | Our code; it changes only when James has a new version built |
| Keep or log tab names and sites | Our code: only the front window's, only in memory, dropped when Safari is no longer in front. **Except one number for each tab of a window he has put in his own order,** private windows too: made from its title with a key that dies with the app, never saved, and kept until Safari is started again or Drawbridge quits. No title can be read back from the number |

What only our code holds is checked before anything goes out, and again on GitHub, by `tools/check-rules.sh` (forbidden words, a fixed list of the
texts in the file that talks to Safari and of the keys, the parts that hold a promise by themselves unchanged, exact permissions, the whole of the extension), and by a fresh AI model
before an install when those parts change.

## What it does use

- The names, sites and order of the tabs in Safari's front window, and which one is in front. Private windows too.
- The icons of common sites, packed in when it is built. `tools/get-icons.py` fetches them beforehand, never the app: from the
  sites themselves, a few from DuckDuckGo's icon service.
- Which tabs of the front window play sound or are muted, while the panel is out or the pointer near it. Only in memory, dropped with the tabs. In private windows too
  while "Allow in Private Browsing" is ticked for it in Safari's settings.
- Where the pointer is, and where Safari's window is. macOS gives both to any app.

## Honest limits

- The permission to talk to Safari is wider than the use we make of it (reading pages, opening addresses). A bug could not send anything out
  by itself, but Safari can open addresses, so code that broke the rules on purpose could misuse it. That is why the app
  stays short and is read whole.
- The sandbox also lets an app ask macOS to open other apps or a web address. Ours never does (`check-rules.sh` refuses it).
- A favourite is saved with its whole address, for good, also when + is pressed in a private window. A page whose address carries a login code should not be made one.
- By Safari's open source an extension without any permission can still open an address, close a tab or read which tabs there are. Ours has the words for none of it, and
  `check-rules.sh` knows its script by a number.
- A sign finds its row by the number of tabs and the one in front. When one tab closes and another opens at the same moment it can sit on the wrong row for about half a second,
  and a click then mutes the playing tab the sign belongs to.
- It is signed on the Mac it is built on, with its owner's certificate or none, and not checked by Apple. A program that already runs there as its owner could replace it, or, where the certificate's key may be used
  without asking, sign something that passes for it and so talk to Safari.
- "Allow JavaScript from Apple Events" in Safari's Developer settings should stay off. Drawbridge does not need it.

## Tested

2026-12-21, on the Mac, with a throwaway app under the same sandbox: the internet, `Library/Safari`, `Documents`,
`.ssh` and `.zshrc` were blocked, while a normal program on the same Mac reached the internet.
