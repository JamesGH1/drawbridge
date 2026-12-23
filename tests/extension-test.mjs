// Tries app/Extension/background.js against a pretend Safari. Run by tools/check.sh; needs Node, no Mac. Never part of the app.
import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";
import { setFlagsFromString } from "node:v8";
setFlagsFromString("--expose-gc");
const cleanMemory = runInNewContext("gc");
let failures = 0, listener, dropped, connections = 0;
const said = [];
const check = (name, ok) => { if (!ok) { failures++; console.log("FAILED: " + name); } };
// Two functions of their own, so that nothing here holds the line by accident.
const newPort = () => {
  const port = { heard: [], onDisconnect: { addListener: f => dropped = f } };
  port.onMessage = { addListener(f) { this.heard.push(f); }, heard: port.heard };
  return port;
};
const through = weak => message => weak.deref()?.heard.forEach(f => f(message));
const clockwork = { now: 0, look: null, runs: 0, late: [] };
let tabs = [], isFocused = true, slow = false;
const changed = [];
const browser = {
  windows: {
    getLastFocused: async what => {
      check("asks for the window in front only", JSON.stringify(what) === '{"populate":true}');
      if (slow) { slow = false; await new Promise(done => setImmediate(() => setImmediate(done))); }
      return { focused: isFocused, tabs: tabs.map(tab => ({ ...tab })) };
    },
  },
  tabs: { update: async (id, change) => { changed.push([id, change]); tabs.find(tab => tab.id === id).mutedInfo = { muted: change.muted }; } },
  runtime: {
    // As in the real Safari: it never says that it was delivered.
    sendNativeMessage: (_, message) => { said.push(message); return new Promise(() => {}); },
    // As in the real Safari, which holds the line only weakly: when the script lets go of it, it is gone without a word.
    connectNative: () => {
      connections++;
      const port = newPort();
      listener = through(new WeakRef(port));
      return port;
    },
  },
};
runInNewContext(readFileSync(new URL("../app/Extension/background.js", import.meta.url), "utf8"), {
  browser, setTimeout: (f, wait) => { if (wait === 1000) f(); else clockwork.late.push(f); }, Date: { now: () => clockwork.now },
  setInterval: f => { clockwork.look = f; clockwork.runs++; return 1; }, clearInterval: () => { clockwork.look = null; },
});
const tab = (id, index, more = {}) => ({ id, index, active: false, audible: false, mutedInfo: { muted: false }, title: "A secret title", url: "https://secret.example/", ...more });
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b), last = () => said.at(-1);
const settle = async () => { for (let n = 0; n < 12; n++) await new Promise(done => setImmediate(done)); };
const tell = async (name, userInfo) => { listener({ name, userInfo }); await settle(); };
const tick = async seconds => { clockwork.now += seconds * 1000; clockwork.look?.(); await settle(); };

tabs = [tab(30, 2, { audible: true }), tab(10, 0), tab(20, 1, { active: true }), tab(40, 3, { mutedInfo: { muted: true } })];
await settle();
cleanMemory();
await tell("which", { ask: 5 });
check("it still hears the app after Safari has cleaned its memory", last()?.ask === 5);
check("numbers, in the order of the tabs", same(last(), { ask: 5, ids: [10, 20, 30, 40], current: 1, playing: [2], muted: [3] }));
check("no name and no address in it", !/secret/.test(JSON.stringify(said)));
await tell("mute", { ask: 6, id: 30, muted: true });
check("mutes that tab, and says so", same(changed, [[30, { muted: true }]]) && same(last(), { ask: 6, ids: [10, 20, 30, 40], current: 1, playing: [2], muted: [2, 3] }));
await tell("mute", { ask: 7, id: 30, muted: false });
check("gives the sound back", same(changed[1], [30, { muted: false }]) && same(last().muted, [3]));
tabs.find(tab => tab.id === 30).index = 0; tabs.find(tab => tab.id === 10).index = 2;
await tell("mute", { ask: 8, id: 30, muted: true });
check("moved meanwhile: still that very tab", same(changed[2], [30, { muted: true }]));
const before = said.length;
await tell("mute", { ask: 9, id: 10, muted: true }); await tell("mute", { ask: 9, id: 99, muted: true }); await tell("mute", { ask: 9, muted: true });
check("a quiet tab, one that is gone, none at all: nothing changes", changed.length === 3 && said.length === before);
await tell("something else", { ask: 10, id: 30, muted: false });
check("another word changes nothing", changed.length === 3);
await tell("mute", { ask: 11, id: 30, muted: "yes" });
check("only a plain yes mutes", same(changed[3], [30, { muted: false }]));
isFocused = false;
const silent = said.length;
await tell("which", { ask: 12 }); await tell("mute", { ask: 13, id: 30, muted: true });
check("a private window or another profile in front: not a word, and nothing is muted", said.length === silent && changed.length === 4);
isFocused = slow = true;
listener({ name: "which", userInfo: { ask: 14 } });
await tell("which", { ask: 15 });
check("one after the other", same(said.slice(silent).map(message => message.ask), [14, 15]));
const good = browser.windows.getLastFocused;
browser.windows.getLastFocused = async () => { throw new Error("Safari is busy"); };
await tell("which", { ask: 16 });
browser.windows.getLastFocused = good;
await tell("which", { ask: 17 });
check("an error now is no silence for ever", last().ask === 17);
// By itself, for three seconds after each question
const spoken = said.length;
await tick(.25);
check("nothing new: not a word", said.length === spoken);
tabs.find(tab => tab.id === 20).audible = true;
await tick(.25);
check("a tab begins to play: it says so by itself, under the last number", said.length === spoken + 1 && last().ask === 17 && last().playing.length === 2);
await tick(3); tabs.find(tab => tab.id === 20).audible = false; await tick(.25);
check("nobody asked again: it stops, and no clock runs", said.length === spoken + 1 && clockwork.look === null);
await tell("which", { ask: 18 }); await tell("which", { ask: 19 });
check("asked again: one clock, not two", last().ask === 19 && clockwork.runs === 2 && clockwork.look !== null);
browser.windows.getLastFocused = () => new Promise(() => {});
await tell("which", { ask: 20 });
browser.windows.getLastFocused = good;
await tell("which", { ask: 21 });
const stuck = last().ask;
clockwork.late.splice(0).forEach(f => f());
await settle();
check("Safari never answers a question of ours: after two seconds it goes on", stuck === 19 && last().ask === 21);
// Safari takes too long over a mute. Meanwhile the script looks by itself, he clicks another speaker, or the same one again.
tabs.find(tab => tab.id === 20).audible = true;
const stall = async (id, ask, meanwhile) => {
  let wake;
  browser.windows.getLastFocused = async what => { await new Promise(done => wake = done); return good(what); };
  await tell("mute", { ask, id, muted: true });
  browser.windows.getLastFocused = good;
  clockwork.late.splice(0).forEach(f => f());
  await settle();
  await meanwhile();
  wake();
  await settle();
};
const isMuted = id => tabs.find(tab => tab.id === id).mutedInfo.muted;
await stall(30, 22, () => tick(.25));
check("nobody clicked again: the slow mute still counts, and is told under its number", isMuted(30) && last().ask === 22 && last().muted.length === 2);
await tell("mute", { ask: 23, id: 30, muted: false });
await stall(30, 24, () => tell("mute", { ask: 25, id: 20, muted: true }));
await tick(.25);
check("another speaker clicked meanwhile: both count", isMuted(30) && isMuted(20) && last().ask === 25 && last().muted.length === 3);
await tell("mute", { ask: 26, id: 30, muted: false });
await stall(30, 27, () => tell("mute", { ask: 28, id: 30, muted: false }));
check("the same one clicked again: the slow mute does not undo that", !isMuted(30) && last().ask === 28);
await stall(30, 29, () => tick(6));
check("after more than five seconds a mute no longer counts", !isMuted(30));
dropped();
check("the line to the app is taken up again", connections === 2);
console.log(failures ? failures + " FAILED" : "the extension does what it should");
process.exit(failures ? 1 : 0);
