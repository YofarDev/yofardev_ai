import { FPS } from "./consts";
import type { Seg } from "./segtypes";

/** One run played at changing speeds, as back-to-back segments: `parts` are
 * [run ms to cover, rate] in order. Render with <Segments fade={0}>. Run
 * voice is not time-stretched: ramp only over stretches with no speech. */
export function speedRamp(from: number, tag: string, atMs: number, parts: [number, number][], fps = FPS): Seg[] {
  let at = from;
  let ms = atMs;
  return parts.map(([runMs, rate]) => {
    const dur = Math.round((runMs / rate / 1000) * fps);
    const seg: Seg = { from: at, dur, tag, atMs: ms, rate };
    at += dur;
    ms += runMs;
    return seg;
  });
}
