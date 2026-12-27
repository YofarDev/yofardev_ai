// The film's sections on the bar grid. Footage-driven ones round up to whole
// bars (the music is composed to this table: scripts/sections.ts prints it
// into ../music/sections.json). `role` picks the music for the section
// (music/styles/storybook.py: intro, hit, verse, verse2, groove, build,
// climax, breakdown, finale); without it the id decides, else `verse`.
import { BAR_EXACT } from "./lib/consts";
import { listenPlan, toolsPlan, tourPlan } from "./plans";

// unrounded, so a drop-in track's fractional BPM does not drift bar after bar
const barStart = (n: number) => Math.round(n * BAR_EXACT);
const bars = (frames: number) => Math.max(1, Math.ceil(frames / BAR_EXACT));

export type Section = { id: string; bars: number; from: number; dur: number; startBar: number; role?: string };

export function sections(): Section[] {
  const table: [string, number, string?][] = [
    ["cold", 3, "intro"],
    ["title", 2, "hit"],
    ["listen", bars(listenPlan().dur), "verse"],
    ["tools", bars(toolsPlan().dur), "verse2"],
    ["touch", 7, "groove"],
    ["storm", 4, "breakdown"],
    ["tour", bars(tourPlan().dur), "climax"],
    ["hood", 5, "verse"],
    ["finale", 5, "finale"],
  ];
  let at = 0;
  return table.map(([id, b, role]) => {
    const s: Section = { id, bars: b, from: barStart(at), dur: barStart(at + b) - barStart(at), startBar: at + 1 };
    if (role) s.role = role;
    at += b;
    return s;
  });
}

export const total = () => sections().reduce((s, x) => s + x.dur, 0);
