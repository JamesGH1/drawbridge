// The half of Drawbridge that lives in Safari, all of it. It has no access to any website: no page, no address, no name. It answers the app's two
// messages with numbers: Safari's own number for each tab of the window in front, which tab is in front, which play, which are muted. It has no
// button, so nobody can give it access to a page by clicking on it. Safari doesn't tell when a tab begins to play, so after each question it looks
// by itself for three seconds more, and speaks when something has changed. The app asks again while its panel is out; else nothing runs here.

/** The tabs of the window he looks at. None when that is a private window he has not allowed it in, or belongs to another profile: Safari then names one behind it, or none. */
async function tabsInFront() {
  const front = await browser.windows.getLastFocused({ populate: true });
  return front?.focused ? front.tabs.sort((a, b) => a.index - b.index) : null;
}

let ask = 0, until = 0, clock = null, last = "";
// The app's messages, counted as they come; the newest that was answered; and for each tab his newest click on its speaker.
let heard = 0, answered = 0;
const wanted = {};

async function say(isAnswer) {
  const tabs = await tabsInFront();
  if (!tabs) return;
  const places = is => tabs.flatMap((tab, place) => is(tab) ? [place] : []);
  const now = {
    ids: tabs.map(tab => tab.id), current: tabs.findIndex(tab => tab.active),
    playing: places(tab => tab.audible === true), muted: places(tab => tab.mutedInfo?.muted === true),
  };
  if (!isAnswer && JSON.stringify(now) === last) return;
  last = JSON.stringify(now);
  // Not waited for: nothing here depends on it.
  browser.runtime.sendNativeMessage("drawbridge", { ask, ...now }).catch(() => {});
}

async function answer({ name, userInfo }, turn, at) {
  if (name === "mute") {
    const tab = (await tabsInFront())?.find(tab => tab.id === userInfo.id);
    // Only the tab whose speaker he saw; and not when Safari took so long that he has clicked it again, or gone on to something else.
    if (!tab || wanted[tab.id] !== turn || Date.now() - at > 5000 || !(tab.audible || tab.mutedInfo?.muted)) return;
    await browser.tabs.update(tab.id, { muted: userInfo.muted === true });
  }
  // Overtaken by a newer question: that one's number stays.
  if (turn < answered) return;
  answered = turn;
  ask = userInfo.ask;
  until = Date.now() + 3000;
  clock ??= setInterval(look, 250);
  await say(true);
}

function look() {
  if (Date.now() < until) return next(() => say(false));
  clearInterval(clock);
  clock = null;
}

// One after the other, or an old answer could overtake a newer one; and none of them can hold up the rest for more than two seconds.
let line = Promise.resolve();
const pause = () => new Promise(done => setTimeout(done, 2000));
const next = work => { line = line.then(() => Promise.race([work(), pause()])).catch(() => {}); };

// The line to the app. Held out here for good: Safari itself holds it only weakly, and its memory cleaner would take it down without a word.
let app = null;
function listen() {
  app = browser.runtime.connectNative("drawbridge");
  app.onMessage.addListener(message => {
    const turn = ++heard, at = Date.now();
    if (message.name === "mute") wanted[message.userInfo.id] = turn;
    next(() => answer(message, turn, at));
  });
  app.onDisconnect.addListener(() => setTimeout(listen, 1000));
}
listen();
