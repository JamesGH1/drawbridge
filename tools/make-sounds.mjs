#!/usr/bin/env node
// Makes the app's two sounds, app/Sounds/mute.wav and unmute.wav, out of nothing but these lines. James picked them on 2026-12-23 from the
// fourteen pairs in docs/looks/sound-2.html (13 and 1, "soft"), whose lines these are; the two notes "a little bit" softer still.
import { writeFileSync, mkdirSync } from "node:fs";
const RATE = 44100, silence = seconds => new Float32Array(Math.ceil(seconds * RATE));

/** One tone that dies away; `stop`: when a hand ends it. */
function tone(out, at, pitch, loud, decay, { attack = .002, stop = 9 } = {}) {
  for (let n = Math.round(at * RATE), t = 0, phase = 0; n < out.length && (t < attack * 4 || t < decay * 9); n++, t += 1 / RATE) {
    phase += 2 * Math.PI * pitch / RATE;
    out[n] += loud * Math.min(1, t / attack) * Math.exp(-t / decay) * (t > stop ? Math.exp(-(t - stop) / .012) : 1) * Math.sin(phase);
  }
}
/** Something struck: its overtones as [times the pitch, loudness, decay]. */
const struck = (out, at, pitch, loud, overtones, more) => overtones.forEach(([times, part, decay]) => tone(out, at, pitch * times, loud * part, decay, more));
/** A room around it. */
function room(out, wet, size, dies) {
  const lines = [.0297, .0371, .0411, .0437].map(s => ({ buffer: new Float32Array(Math.round(s * size * RATE)), at: 0, last: 0 }));
  for (let n = 0; n < out.length; n++) {
    let sum = 0;
    for (const line of lines) {
      const old = line.buffer[line.at]; line.last += (old - line.last) * .45; sum += old;
      line.buffer[line.at] = out[n] + line.last * dies; line.at = (line.at + 1) % line.buffer.length;
    }
    out[n] += sum * wet / 4;
  }
}
/** As loud to the ear as asked: the loudest 50 ms, without the bass that small speakers don't play; and a clean end. */
function finish(out, loud) {
  const end = .012 * RATE, span = .05 * RATE, heard = new Float32Array(out.length);
  for (let n = 0; n < end; n++) out[out.length - 1 - n] *= n / end;
  let low = 0, sum = 0, most = 0, peak = 0;
  for (let n = 0; n < out.length; n++) {
    low += (out[n] - low) * .055; heard[n] = (out[n] - low) ** 2; sum += heard[n] - (n >= span ? heard[Math.floor(n - span)] : 0);
    most = Math.max(most, sum); peak = Math.max(peak, Math.abs(out[n]));
  }
  return out.map(x => x * Math.min(.13 / Math.sqrt(most / span), .85 / peak) * loud);
}
function save(name, out) {
  const wav = Buffer.alloc(44 + out.length * 2);
  wav.write("RIFF"); wav.writeUInt32LE(36 + out.length * 2, 4); wav.write("WAVEfmt ", 8); wav.writeUInt32LE(16, 16); wav.writeUInt16LE(1, 20); wav.writeUInt16LE(1, 22);
  wav.writeUInt32LE(RATE, 24); wav.writeUInt32LE(RATE * 2, 28); wav.writeUInt16LE(2, 32); wav.writeUInt16LE(16, 34); wav.write("data", 36); wav.writeUInt32LE(out.length * 2, 40);
  out.forEach((x, n) => wav.writeInt16LE(Math.round(Math.max(-1, Math.min(1, x)) * 32767), 44 + n * 2));
  writeFileSync(new URL(`../app/Sounds/${name}.wav`, import.meta.url), wav);
}

mkdirSync(new URL("../app/Sounds/", import.meta.url), { recursive: true });
// As loud as they ever get. At 0.6 of his slider, which is squared, they are as soft as he picked them: .45.
const FULL = .45 / .36;

// Mute: an old bell, and the hand that stops it.
const bell = silence(.55);
struck(bell, 0, 233.1, 1, [[.5, .5, .5], [1, 1, .42], [1.19, .55, .34], [1.5, .35, .26], [2, .6, .24], [2.74, .3, .13], [4.07, .16, .07]], { attack: .003, stop: .13 });
tone(bell, 0, 87, .5, .09);
room(bell, .3, 1.5, .78);
save("mute", finish(bell, FULL));

// The sound is back: two notes on soft wood, a step up. Quieter than the bell, and with a rounder touch than the ones he heard.
const wood = [[1, 1, .11], [3.93, .22, .03], [9.2, .05, .01]], notes = silence(.46);
struck(notes, 0, 587.3, .9, wood, { attack: .004 });
struck(notes, .085, 880, 1, wood, { attack: .004 });
save("unmute", finish(notes, FULL * .8));
