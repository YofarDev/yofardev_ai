import React from "react";
import { AbsoluteFill, interpolateColors, Sequence, useCurrentFrame } from "remotion";
import { Backdrop, Grain } from "./lib/Backdrop";
import { ReadClock } from "./lib/readable";
import { ACCENT } from "./lib/theme";
import { Transition, TRANSITION, type TransitionKind } from "./lib/transitions";
import { Cold, Finale, Listen, Storm, Title, Tools, Touch, Tour } from "./scenes/Stage";
import { Hood } from "./scenes/Hood";
import { sections, total } from "./sections";

/** One scene component per section id. */
const SCENES: Record<string, React.FC<{ dur: number }>> = {
  cold: Cold,
  title: Title,
  listen: Listen,
  tools: Tools,
  touch: Touch,
  storm: Storm,
  tour: Tour,
  hood: Hood,
  finale: Finale,
};

/** How each section arrives ("push" when absent). */
const TRANSITIONS: Record<string, TransitionKind> = { tools: "wipe", touch: "slide", tour: "iris", hood: "wipe" };

/** The backdrop's accent per section (cross-faded). */
const ACCENTS: Record<string, string> = {
  cold: ACCENT.lamp,
  title: ACCENT.lamp,
  listen: ACCENT.lamp,
  tools: ACCENT.cafe,
  touch: ACCENT.day,
  storm: ACCENT.storm,
  tour: ACCENT.tour,
  hood: ACCENT.lamp,
  finale: ACCENT.fire,
};

const AccentBackdrop: React.FC = () => {
  const frame = useCurrentFrame();
  const s = sections();
  const stops = s.map((x) => x.from + 20);
  const colors = s.map((x) => ACCENTS[x.id] ?? ACCENT.lamp);
  const accent = s.length > 1 ? interpolateColors(frame, stops, colors) : colors[0];
  return <Backdrop accent={accent} />;
};

export const Film: React.FC = () => {
  const s = sections();
  return (
    <ReadClock>
      <AbsoluteFill>
        <AccentBackdrop />
        {s.map((x, i) => {
          const C = SCENES[x.id];
          const next = s[i + 1];
          const enter = i === 0 ? undefined : (TRANSITIONS[x.id] ?? "push");
          const exit = next ? (TRANSITIONS[next.id] ?? "push") : undefined;
          // a two-scene transition needs the outgoing scene a little longer
          const tail = exit && exit !== "push" ? TRANSITION : 0;
          return (
            <Sequence key={x.id} from={x.from} durationInFrames={x.dur + tail} name={x.id}>
              <Transition dur={x.dur} enter={enter} exit={exit}>
                <C dur={x.dur} />
              </Transition>
            </Sequence>
          );
        })}
        <Grain opacity={0.06} />
      </AbsoluteFill>
    </ReadClock>
  );
};

export const FILM_FRAMES = total();
