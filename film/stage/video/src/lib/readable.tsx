// Reading time. Text components report what is fully readable on screen;
// qa/readcheck.py renders sampled frames with REMOTION_READCHECK=1, reads the
// log lines and fails text that does not stay long enough. A film's own text
// component joins in with one line: useReadable(text, fullyInFrame, outFrame).
import React, { createContext, useContext } from "react";
import { WIDTH, HEIGHT } from "./consts";
import { inspectLayout } from "./layout";
import { useCurrentFrame } from "remotion";

const Clock = createContext({ frame: 0, settled: true });

/** Put once around the whole film: gives the film's own frame number. */
export const ReadClock: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const frame = useCurrentFrame();
  const root = React.useRef<HTMLDivElement>(null);
  React.useLayoutEffect(() => {
    if (root.current && process.env.REMOTION_READCHECK) inspectLayout(root.current, frame);
  }, [frame]);
  return <Clock.Provider value={{ frame, settled: true }}>
    <div ref={root} style={{position: "absolute", inset: 0, width: WIDTH, height: HEIGHT}}>{children}</div>
  </Clock.Provider>;
};

/** `settled={false}` while a transition blurs or moves the scene. */
export const ReadSettled: React.FC<{ settled: boolean; children: React.ReactNode }> = ({ settled, children }) => {
  const { frame } = useContext(Clock);
  return <Clock.Provider value={{ frame, settled }}>
    <div data-moving={!settled} style={{display: "contents"}}>{children}</div>
  </Clock.Provider>;
};

/** `from` / `to` are local frames: readable from `from` until `to`. */
export function useReadable(text: string, from: number, to = Infinity) {
  const local = useCurrentFrame();
  const { frame, settled } = useContext(Clock);
  if (process.env.REMOTION_READCHECK && text && settled && local >= from && local < to) {
    console.log(`READ ${JSON.stringify({ f: frame, text })}`);
  }
}
