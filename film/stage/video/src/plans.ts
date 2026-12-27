// Every cut hangs on a harness event (src/data/events.ts), never on
// hand-typed seconds: the fallbacks only apply until the run is captured.
import { BAR, FPS } from "./lib/consts";
import { after, ev, events } from "./data/events";
import type { Seg } from "./lib/segtypes";

const f = (ms: number) => Math.round((ms / 1000) * FPS);
type Plan = { segs: Seg[]; dur: number };

/** Back-to-back segments from [tag, startMs, endMs]. */
function chain(cuts: [string, number, number][]): Plan {
  let from = 0;
  const segs = cuts.map(([tag, a, b]) => {
    const atMs = Math.max(0, a);
    const seg: Seg = { from, dur: f(b - atMs), tag, atMs };
    from += seg.dur;
    return seg;
  });
  return { segs, dur: from };
}

/** The lamp goes off 0.7 s in, on again, and the light stays for the title. */
export function coldPlan(): Plan {
  const start = ev("lamp", "tap", 0, 1500) - 700;
  return chain([["lamp", start, start + (3 * BAR * 1000) / FPS]]);
}
/** Frames of the two taps in the cold open. */
export const lampTaps = () => [0, 1].map((n) => f(ev("lamp", "tap", n, 1500 + n * 3700) - coldPlan().segs[0].atMs));

export function titlePlan(): Plan {
  const start = coldPlan().segs[0].atMs + (3 * BAR * 1000) / FPS;
  return chain([["lamp", start, start + (2 * BAR * 1000) / FPS]]);
}

/** One exchange: the line is sent, the wait is cut, he answers. */
function turn(tag: string, n: number, lead: number, tail: number): [string, number, number][] {
  const send = ev(tag, "send", n, 2000 + n * 9000);
  const start = after(tag, "start", send, send + 2500);
  const end = lastStop(tag, start, start + 2600) + tail;
  if (start - send < 1700) return [[tag, send - lead, end]];
  return [
    [tag, send - lead, send + 600],
    [tag, start - 700, end],
  ];
}

/** The end of the speech that begins at `start`: the last stop before the
 * next line is typed. */
function lastStop(tag: string, start: number, fallback: number): number {
  const next = after(tag, "typing", start, Infinity);
  const stops = events(tag).filter((e) => e.type === "stop" && e.ms > start && e.ms < next);
  return stops.length ? stops[stops.length - 1].ms : fallback;
}

export function listenPlan(): Plan {
  return chain([...turn("hello", 0, 900, 500), ...turn("hello", 1, 700, 600), ...turn("hello", 2, 700, 900)]);
}
/** Frame the second exchange starts at: the caption changes there. */
export const listenTurn2 = () => chain(turn("hello", 0, 900, 500)).dur;

export function toolsPlan(): Plan {
  const send = ev("weather", "send", 0, 3500);
  const start = after("weather", "start", send, send + 3500);
  return chain([["weather", Math.max(send - 2300, start - 6500), lastStop("weather", start, start + 4000) + 900]]);
}
export function toolsMarks() {
  const at = toolsPlan().segs[0].atMs;
  const send = ev("weather", "send", 0, 3500);
  return { send: f(send - at), start: f(after("weather", "start", send, send + 3500) - at) };
}

export const TOUCHES = [
  "touch_owl", "touch_kettle", "touch_curtain", "touch_window", "touch_gull", "touch_squirrel", "touch_plant",
];
/** One bar per touch; the finger lands on the second beat's eighth. Wiping the
 * window takes longer than a bar: that one ends on the clear glass. */
export function touchPlan(): Plan {
  return chain(
    TOUCHES.map((tag) => {
      const wiped = ev(tag, "dragEnd", 0, 0);
      const at = wiped ? wiped + 350 - (BAR * 1000) / FPS : ev(tag, "tap", 0, 1500) - 450;
      return [tag, at, at + (BAR * 1000) / FPS];
    }),
  );
}

export function stormPlan(): Plan {
  // lightning on the third bar's downbeat, thunder and calm after it
  const start = ev("storm", "tap", 0, 9000) - (2 * BAR * 1000) / FPS;
  return chain([["storm", start, start + (4 * BAR * 1000) / FPS]]);
}

/** One uncut take, from the end of the typing. */
export function tourPlan(): Plan {
  const send = ev("tour", "send", 0, 3000);
  return chain([["tour", send - 1500, lastStop("tour", after("tour", "start", send, send + 2000), send + 27000) + 1300]]);
}

/** The goodnight, then the fire keeps going under the end card. */
export function finalePlan(): Plan {
  const send = ev("goodnight", "send", 0, 2500);
  const start = after("goodnight", "start", send, send + 2000);
  const from = Math.max(send - 700, start - 2600);
  return chain([["goodnight", from, from + (5 * BAR * 1000) / FPS]]);
}
export function endCardAt(): number {
  const start = after("goodnight", "start", ev("goodnight", "send", 0, 2500), 4500);
  return f(lastStop("goodnight", start, start + 3200) + 350 - finalePlan().segs[0].atMs);
}

/** Section id -> its footage, for the sound edit. */
export const PLANS: Record<string, () => Plan> = {
  cold: coldPlan, title: titlePlan, listen: listenPlan, tools: toolsPlan,
  touch: touchPlan, storm: stormPlan, tour: tourPlan, finale: finalePlan,
};
