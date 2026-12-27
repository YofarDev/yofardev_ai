import React from "react";
import { AbsoluteFill, interpolate, Sequence, useCurrentFrame } from "remotion";
import { captured, events } from "../data/events";
import { Wordmark } from "../lib/Cards";
import { Segments } from "../lib/Clip";
import { Phone } from "../lib/Phone";
import type { Seg } from "../lib/segtypes";
import { ACCENT, BAR, BODY, CLIP_ASPECT, END_LINE, HOOK, INK, PAPER } from "../lib/theme";
import { useReadable } from "../lib/readable";
import { ToolChip } from "../lib/ToolChip";
import { RiseWords } from "../lib/Type";
import {
  coldPlan, endCardAt, finalePlan, lampTaps, listenPlan, listenTurn2, stormPlan, titlePlan, toolsMarks, toolsPlan, TOUCHES, touchPlan, tourPlan,
} from "../plans";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const [AW, AH] = CLIP_ASPECT;

/** The footage itself, out of focus, as the light around the phone: when the
 * lamp goes off, the whole picture dims. */
const Around: React.FC<{ segs: Seg[]; dim?: number; blur?: number }> = ({ segs, dim = 0.5, blur = 9 }) => {
  const w = 240;
  const h = (w * AH) / AW;
  const k = 1920 / w;
  return (
    <AbsoluteFill style={{ overflow: "hidden", background: INK }}>
      <div
        style={{
          position: "absolute", left: 960 - w / 2, top: 540 - h * 0.5, width: w, height: h,
          transform: `scale(${k * 1.12})`, filter: `blur(${blur}px) saturate(1.15)`,
        }}
      >
        {segs.every((s) => captured(s.tag)) && <Segments segs={segs} fade={8} />}
      </div>
      <AbsoluteFill style={{ background: `rgba(14,10,20,${dim})` }} />
      <AbsoluteFill style={{ background: "radial-gradient(ellipse at 50% 50%, transparent 45%, rgba(8,5,12,0.6) 100%)" }} />
    </AbsoluteFill>
  );
};

const Handset: React.FC<{ segs: Seg[]; accent: string; x?: number; height?: number; scale?: number; fade?: number }> = ({
  segs, accent, x = 0, height = 940, scale = 1, fade,
}) => (
  <Phone height={height} accent={accent} x={x} scale={scale} float={0.5} sheen={0.25}>
    {segs.every((s) => captured(s.tag)) ? <Segments segs={segs} fade={fade} /> : <AbsoluteFill style={{ background: "#2b2436" }} />}
  </Phone>
);

const Side: React.FC<{ text: string; accent: string; start: number; out?: number; size?: number; left?: number; width?: number }> = ({ text, accent, start, out, size = 104, left = 150, width = 760 }) => (
  <AbsoluteFill style={{ justifyContent: "center", paddingLeft: left }}>
    <RiseWords text={text} size={size} align="left" maxWidth={width} color={PAPER} accent={accent} start={start} stagger={3} dur={26} out={out} outDur={16} />
  </AbsoluteFill>
);

const PHONE_X = 430;

export const Cold: React.FC<{ dur: number }> = ({ dur }) => {
  const frame = useCurrentFrame();
  const { segs } = coldPlan();
  const s = interpolate(frame, [0, dur], [1.06, 1], clamp);
  return (
    <AbsoluteFill>
      <Around segs={segs} dim={0.42} />
      <Handset segs={segs} accent={ACCENT.lamp} x={PHONE_X} scale={s} />
      <Side text={HOOK.replace("lives", "*lives*")} accent={ACCENT.lamp} start={lampTaps()[0] + 50} size={116} />
    </AbsoluteFill>
  );
};

export const Title: React.FC<{ dur: number }> = ({ dur }) => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill>
      <Around segs={titlePlan().segs} dim={0.5} blur={4} />
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", scale: String(interpolate(frame, [0, dur], [1, 1.05])) }}>
        <Wordmark accent={ACCENT.lamp} size={210} />
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

export const Listen: React.FC<{ dur: number }> = ({ dur }) => {
  const { segs } = listenPlan();
  const t = listenTurn2();
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill>
      <Around segs={segs} />
      <Handset segs={segs} accent={ACCENT.lamp} x={PHONE_X} scale={interpolate(frame, [0, dur], [1, 1.05], clamp)} />
      <Side text="He *talks.*" accent={ACCENT.lamp} start={30} out={t - 10} size={132} />
      <Side text="He takes it *personally.*" accent={ACCENT.lamp} start={t + 20} />
    </AbsoluteFill>
  );
};

export const Tools: React.FC<{ dur: number }> = () => {
  const { segs } = toolsPlan();
  const m = toolsMarks();
  const chip = 'getCurrentWeather("Tokyo")';
  useReadable(chip, m.send + 50, m.start + 170);
  return (
    <AbsoluteFill>
      <Around segs={segs} />
      <Handset segs={segs} accent={ACCENT.cafe} x={-PHONE_X} />
      <Side text="He looks things *up.*" accent={ACCENT.cafe} start={24} left={1110} />
      <ToolChip fn="getCurrentWeather" args={'"Tokyo"'} accent={ACCENT.cafe} start={m.send + 14} done={m.start - 20} end={m.start + 170} x={1110} y={770} />
    </AbsoluteFill>
  );
};

/** The app window at capture (points). */
const WINDOW = [576, 1020];

/** Seven touches, one bar each, pushed towards the finger. */
export const Touch: React.FC<{ dur: number }> = () => {
  const { segs } = touchPlan();
  const pushed = segs.map((s, i): Seg => {
    // the finger's place, in window points (the curtain and the window: a drag)
    const tap = events(TOUCHES[i]).find((e) => e.type === "tap");
    const focus: [number, number] = tap?.x && tap.y ? [tap.x / WINDOW[0], tap.y / WINDOW[1]] : [0.45, 0.3];
    // the kettle and its steam are small, at the edge of the hearth
    return { ...s, zoom: 1.04, zoomTo: TOUCHES[i] === "touch_kettle" ? 1.95 : 1.42, focus };
  });
  return (
    <AbsoluteFill>
      <Around segs={segs} dim={0.36} />
      <Handset segs={pushed} accent={ACCENT.day} x={PHONE_X} fade={4} />
      <Side text="Go on, *touch* things." accent={ACCENT.day} start={24} out={BAR * 3 - 20} />
    </AbsoluteFill>
  );
};

export const Storm: React.FC<{ dur: number }> = ({ dur }) => {
  const frame = useCurrentFrame();
  const { segs } = stormPlan();
  return (
    <AbsoluteFill>
      <Around segs={segs} dim={0.3} blur={7} />
      <Handset segs={segs} accent={ACCENT.storm} height={960} scale={interpolate(frame, [0, dur], [1, 1.07], clamp)} />
    </AbsoluteFill>
  );
};

export const Tour: React.FC<{ dur: number }> = ({ dur }) => {
  const { segs } = tourPlan();
  return (
    <AbsoluteFill>
      <Around segs={segs} dim={0.32} />
      <Handset segs={segs} accent={ACCENT.tour} x={PHONE_X} height={960} />
      <Side text="One reply. *One* *take.*" width={560} accent={ACCENT.tour} start={Math.round(dur * 0.16)} out={Math.round(dur * 0.42)} />
    </AbsoluteFill>
  );
};

const ADDRESS = "github.com/YofarDev/yofardev_ai";

export const Finale: React.FC<{ dur: number }> = ({ dur }) => {
  const frame = useCurrentFrame();
  const { segs } = finalePlan();
  const at = endCardAt();
  const gone = interpolate(frame, [at - 20, at + 10], [0, 1], clamp);
  useReadable(ADDRESS, at + 90);
  return (
    <AbsoluteFill>
      <Around segs={segs} dim={0.36 + 0.22 * gone} blur={9 - 5 * gone} />
      <div style={{ position: "absolute", inset: 0, opacity: 1 - gone }}>
        {gone < 1 && <Handset segs={segs} accent={ACCENT.fire} />}
      </div>
      <Sequence from={at} layout="none">
        <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", scale: String(interpolate(frame, [at, dur], [1, 1.05], clamp)) }}>
          <Wordmark accent={ACCENT.fire} sub={END_LINE} size={200} />
          <div style={{ marginTop: 26, fontFamily: BODY, fontWeight: 500, fontSize: 34, color: PAPER, opacity: interpolate(frame, [at + 60, at + 90], [0, 1], clamp) }}>
            {ADDRESS}
          </div>
        </AbsoluteFill>
      </Sequence>
    </AbsoluteFill>
  );
};
