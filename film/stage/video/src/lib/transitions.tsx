// How one section hands over to the next. "push" is the default (each scene
// blurs out, the next blurs in). The others show both scenes at once, each
// clipped or moved so they never overlap: scenes need no background of their
// own. The incoming scene always starts on its downbeat, where the hits are.
import React from "react";
import { AbsoluteFill, Easing, interpolate, useCurrentFrame } from "remotion";
import { ReadSettled } from "./readable";

export type TransitionKind = "push" | "wipe" | "iris" | "slide";

/** Frames the two-scene transitions last. */
export const TRANSITION = 30;
const PUSH = 22;
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const EASE = Easing.bezier(0.65, 0, 0.35, 1);

const entering = (kind: TransitionKind, p: number): React.CSSProperties => {
  if (kind === "push") {
    return { scale: String(1.035 - 0.035 * p), filter: p < 1 ? `blur(${(1 - p) * 14}px)` : undefined };
  }
  if (p >= 1) return {};
  if (kind === "wipe") return { clipPath: `inset(0 ${(1 - p) * 100}% 0 0)` };
  if (kind === "iris") return { clipPath: `circle(${p * 1120}px at 50% 50%)` };
  return { translate: `0 ${(1 - p) * 100}%` };
};

const leaving = (kind: TransitionKind, p: number): React.CSSProperties => {
  if (kind === "push") {
    return { scale: String(1 - 0.03 * p), filter: p > 0 ? `blur(${p * 14}px)` : undefined };
  }
  if (p <= 0) return {};
  if (kind === "wipe") return { clipPath: `inset(0 0 0 ${p * 100}%)` };
  if (kind === "iris") {
    const hole = `radial-gradient(circle at 50% 50%, transparent ${p * 1120}px, black ${p * 1120 + 1}px)`;
    return { maskImage: hole, WebkitMaskImage: hole };
  }
  return { translate: `0 ${-p * 100}%` };
};

/** Wraps a section's scene. `dur` is the section's own length; for a
 * two-scene exit its Sequence must run TRANSITION frames longer. `enter` /
 * `exit` are undefined on the first / last section. */
export const Transition: React.FC<{
  dur: number;
  enter?: TransitionKind;
  exit?: TransitionKind;
  children: React.ReactNode;
}> = ({ dur, enter, exit, children }) => {
  const frame = useCurrentFrame();
  const inDur = enter === "push" ? PUSH : TRANSITION;
  const outFrom = exit === "push" ? dur - PUSH : dur;
  const inP = enter
    ? interpolate(frame, [0, inDur], [0, 1], {
        ...clamp,
        easing: enter === "push" ? Easing.bezier(0.16, 1, 0.3, 1) : EASE,
      })
    : 1;
  const outDur = exit === "push" ? PUSH : TRANSITION;
  const outP = exit
    ? interpolate(frame, [outFrom, outFrom + outDur], [0, 1], {
        ...clamp,
        easing: exit === "push" ? Easing.bezier(0.7, 0, 0.84, 0) : EASE,
      })
    : 0;
  const settled = (!enter || frame >= inDur / 2) && (!exit || frame < outFrom);
  return (
    <ReadSettled settled={settled}>
      <AbsoluteFill style={enter && inP < 1 ? entering(enter, inP) : undefined}>
        <AbsoluteFill style={exit && outP > 0 ? leaving(exit, outP) : undefined}>{children}</AbsoluteFill>
      </AbsoluteFill>
    </ReadSettled>
  );
};
