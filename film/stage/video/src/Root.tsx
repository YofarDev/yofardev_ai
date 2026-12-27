import React from "react";
import { Composition } from "remotion";
import { Film, FILM_FRAMES } from "./Film";
import { FPS, WIDTH, HEIGHT } from "./lib/consts";

export const RemotionRoot: React.FC = () => (
  <Composition id="Film" component={Film} durationInFrames={FILM_FRAMES} fps={FPS} width={WIDTH} height={HEIGHT} />
);
