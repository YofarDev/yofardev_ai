import React from "react";
import { AbsoluteFill, Easing, Img, interpolate, staticFile, useCurrentFrame } from "remotion";
import { ACCENT, PAPER } from "../lib/theme";
import { RiseWords } from "../lib/Type";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const EASE = Easing.bezier(0.65, 0, 0.35, 1);

/** The living room's own painted pieces (rive/ghibli/rig/assets), each at its
 * place in the painting (rive/ghibli/salon_boites.json), back to front. */
const LAYERS: { z: number; label: string; parts: [string, number, number, number, number][] }[] = [
  { z: -2, label: "sky", parts: [["ciel", 250, 150, 580, 620]] },
  { z: -1, label: "clouds", parts: [["nuage-gros", 298, 244, 743, 458], ["nuage-bas", 314, 449, 725, 551]] },
  { z: 0, label: "room", parts: [["avant", -126, -214, 955, 1407]] },
  {
    z: 1,
    label: "cat",
    parts: [["chat-queue", 700, 721, 804, 756], ["chat-corps", 636, 680, 802, 753], ["chat-tete", 640, 675, 697, 733], ["chat-oreille", 669, 675, 694, 701]],
  },
  {
    z: 2,
    label: "plants",
    parts: [["lierre-g", 18, 159, 117, 454], ["lierre-d", 639, 26, 753, 493], ["plante-a", -75, 800, 129, 980], ["plante-b", 76, 721, 265, 904], ["plante-c", 187, 697, 332, 875], ["plante-d", 258, 765, 419, 911]],
  },
];

const W = 702, H = 1248, X0 = 65;
const SCALE = 0.72;

/** The real painting comes apart into its layers, then closes again. */
const Exploded: React.FC<{ dur: number }> = ({ dur }) => {
  const frame = useCurrentFrame();
  const open = interpolate(frame, [20, 110, dur - 70, dur - 14], [0, 1, 1, 0], { ...clamp, easing: EASE });
  const turn = -34 * open + interpolate(frame, [0, dur], [3, -5], clamp);
  return (
    <div
      style={{
        position: "absolute", left: 1290 - (W * SCALE) / 2, top: 540 - (H * SCALE) / 2, width: W * SCALE, height: H * SCALE,
        transformStyle: "preserve-3d", transform: `perspective(2600px) rotateX(${7 * open}deg) rotateY(${turn}deg) scale(${1 - 0.1 * open})`,
      }}
    >
      {LAYERS.map((l) => (
        <div
          key={l.label}
          style={{
            position: "absolute", inset: 0, overflow: "hidden", borderRadius: 26,
            transform: `translateZ(${l.z * 210 * open}px)`,
            boxShadow: `inset 0 0 0 1.5px rgba(246,238,223,${0.34 * open})`,
          }}
        >
          {l.parts.map(([n, x0, y0, x1, y1]) => (
            <Img
              key={n}
              src={staticFile(`layers/${n}.webp`)}
              style={{ position: "absolute", left: (x0 - X0) * SCALE, top: y0 * SCALE, width: (x1 - x0) * SCALE, height: (y1 - y0) * SCALE }}
            />
          ))}
        </div>
      ))}
    </div>
  );
};

const LINES = ["Ten places. *One* Rive file.", "Voice on the *device.*", "Any LLM you *like.*"];

export const Hood: React.FC<{ dur: number }> = ({ dur }) => {
  const step = Math.round(dur / LINES.length);
  return (
    <AbsoluteFill>
      <Exploded dur={dur} />
      {LINES.map((t, i) => (
        <AbsoluteFill key={t} style={{ justifyContent: "center", paddingLeft: 150 }}>
          <RiseWords
            text={t} size={96} align="left" maxWidth={680} color={PAPER} accent={ACCENT.lamp}
            start={12 + i * step} stagger={3} dur={24} out={i < 2 ? (i + 1) * step - 6 : undefined} outDur={14}
          />
        </AbsoluteFill>
      ))}
    </AbsoluteFill>
  );
};
