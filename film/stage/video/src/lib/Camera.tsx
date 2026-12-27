// Camera moves around real footage. They frame and move the capture; they
// never redraw it. Frames are local to the enclosing Sequence.
import React from "react";
import { AbsoluteFill, Easing, interpolate, useCurrentFrame } from "remotion";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const EASE = Easing.bezier(0.65, 0, 0.35, 1);
const OUT = Easing.bezier(0.16, 1, 0.3, 1);

/** A camera position: `focus` (0..1 of the frame) is the point zoomed on. */
export type Key = { at: number; scale: number; focus?: [number, number] };

/** Pushes, pulls and pans: eases from each key to the next and holds between
 * the ends. Keys must be in time order. */
export const Camera: React.FC<{ keys: Key[]; children: React.ReactNode }> = ({ keys, children }) => {
  const frame = useCurrentFrame();
  const next = keys.findIndex((k) => k.at > frame);
  const b = next === -1 ? keys[keys.length - 1] : keys[next];
  const a = next <= 0 ? b : keys[next - 1];
  const p = a === b ? 1 : interpolate(frame, [a.at, b.at], [0, 1], { ...clamp, easing: EASE });
  const mix = (x: number, y: number) => x + (y - x) * p;
  const [ax, ay] = a.focus ?? [0.5, 0.5];
  const [bx, by] = b.focus ?? [0.5, 0.5];
  return (
    <AbsoluteFill
      style={{ scale: String(mix(a.scale, b.scale)), transformOrigin: `${mix(ax, bx) * 100}% ${mix(ay, by) * 100}%` }}
    >
      {children}
    </AbsoluteFill>
  );
};

/** A crash zoom on one moment (a tap, a result): in over 6 frames, a slow
 * settle back. Moves the whole picture, so use it at most 3 times a film. */
export const Punch: React.FC<{ at: number; peak?: number; focus?: [number, number]; children: React.ReactNode }> = ({
  at,
  peak = 1.12,
  focus = [0.5, 0.5],
  children,
}) => {
  const frame = useCurrentFrame();
  const s = interpolate(frame, [at, at + 6, at + 40], [1, peak, 1], { ...clamp, easing: OUT });
  return (
    <AbsoluteFill style={{ scale: String(s), transformOrigin: `${focus[0] * 100}% ${focus[1] * 100}%` }}>
      {children}
    </AbsoluteFill>
  );
};

/** A framed device swings in from an angle and settles flat, so the text on
 * it is read straight on. */
export const TiltIn: React.FC<{
  start?: number;
  dur?: number;
  rotateY?: number;
  rotateX?: number;
  children: React.ReactNode;
}> = ({ start = 0, dur = 90, rotateY = -28, rotateX = 8, children }) => {
  const frame = useCurrentFrame();
  const left = 1 - interpolate(frame, [start, start + dur], [0, 1], { ...clamp, easing: OUT });
  return (
    <AbsoluteFill style={{ perspective: 1800 }}>
      <AbsoluteFill
        style={{
          alignItems: "center",
          justifyContent: "center",
          transform: `rotateY(${rotateY * left}deg) rotateX(${rotateX * left}deg) scale(${1 - 0.08 * left})`,
        }}
      >
        {children}
      </AbsoluteFill>
    </AbsoluteFill>
  );
};
