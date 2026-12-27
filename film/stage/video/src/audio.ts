// The sound edit: which stretch of which run's voice/foley plays where on the
// film's clock, and the designed hits. Font-free: scripts/edl.ts prints it
// for pipeline/mixfilm.py.
import { BAR } from "./lib/consts";
import { sections } from "./sections";
import { captured, hasSpeech } from "./data/events";
import { lampTaps, PLANS, TOUCHES } from "./plans";

export type Region = {
  tag: string;
  /** film frame the region starts at */
  at: number;
  /** the run's clock at that frame */
  atMs: number;
  frames: number;
  voice: number; // gain
  foley: number;
  /** ambient bed (file name in film.json bedsDir, without .wav) and level */
  bed?: string;
  bedLevel?: number;
  /** playback speed of the footage (typing sped up): ticks follow it */
  rate?: number;
};

export type Hit = { at: number; kind: "whoosh" | "boom" | "riser" | "shimmer" | "pop"; gain: number };

export function regions(): Region[] {
  return sections().flatMap((s) => {
    const segs = PLANS[s.id]?.().segs ?? [];
    return segs.map((g, i) => ({
      tag: g.tag,
      at: s.from + g.from,
      atMs: g.atMs,
      // the last shot of a section holds until the section ends
      frames: i === segs.length - 1 ? s.dur - g.from : g.dur,
      voice: captured(g.tag) && !hasSpeech(g.tag) ? 0 : 1,
      foley: s.id === "touch" || s.id === "storm" ? 1.1 : 0.8,
      rate: g.rate,
    }));
  });
}

export function hits(): Hit[] {
  const s = Object.fromEntries(sections().map((x) => [x.id, x]));
  return [
    { at: s.cold.from + lampTaps()[0], kind: "pop", gain: 0.25 },
    { at: s.title.from, kind: "boom", gain: 0.7 },
    { at: s.title.from, kind: "shimmer", gain: 0.45 },
    { at: s.listen.from, kind: "whoosh", gain: 0.3 },
    { at: s.tools.from, kind: "whoosh", gain: 0.3 },
    ...TOUCHES.map((_, i): Hit => ({ at: s.touch.from + i * BAR, kind: "whoosh", gain: i ? 0.16 : 0.35 })),
    { at: s.tour.from - BAR, kind: "riser", gain: 0.45 }, // out of the storm, into the tour
    { at: s.tour.from, kind: "boom", gain: 0.6 },
    { at: s.hood.from, kind: "whoosh", gain: 0.35 },
    { at: s.finale.from, kind: "whoosh", gain: 0.25 },
  ];
}
