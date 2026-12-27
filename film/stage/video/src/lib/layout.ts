// Sample overlay text in composition coordinates. Footage still needs human review.
const rgb = (css: string) => (css.match(/[\d.]+/g) ?? []).map(Number);
const light = (color: number[]) =>
  color.slice(0, 3).reduce((sum, channel, i) => {
    const n = channel / 255;
    return sum + [0.2126, 0.7152, 0.0722][i] * (n <= 0.04045 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4);
  }, 0);

export function inspectLayout(root: HTMLElement, frame: number) {
  const box = root.getBoundingClientRect();
  if (!box.width || !box.height) return;
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  const seen: DOMRect[] = [];
  const covers = Array.from(root.querySelectorAll<HTMLElement>("[data-qa-opaque]"));
  const report = (issue: string) => console.log("LAYOUT " + JSON.stringify({ frame, issue }));
  if (/notcapturedyet|github\.com\/you\/app|onelinethatsayswhatthisappis|loremipsum|__APP__/i.test((root.textContent ?? "").replace(/\s/g, ""))) {
    report("placeholder");
  }
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const element = node.parentElement;
    if (!element || !node.textContent?.trim() || element.closest('[data-moving="true"],style,script,svg')) continue;
    const range = document.createRange();
    range.selectNodeContents(node);
    const rect = range.getBoundingClientRect();
    let background: number[] | undefined;
    let opacity = 1;
    let clipped = false;
    for (let p: HTMLElement | null = element; p && p !== root; p = p.parentElement) {
      const css = getComputedStyle(p);
      opacity *= Number(css.opacity);
      const bg = rgb(css.backgroundColor);
      if (!background && bg.length >= 3 && (bg[3] ?? 1) === 1) background = bg;
      if (css.overflow === "hidden" || css.overflow === "clip") {
        const parent = p.getBoundingClientRect();
        clipped ||= rect.left < parent.left - 2 || rect.right > parent.right + 2 ||
          rect.top < parent.top - 2 || rect.bottom > parent.bottom + 2;
      }
    }
    if (opacity < 0.95) continue;
    const style = getComputedStyle(element);
    if (!rect.width || !rect.height || style.visibility === "hidden") {
      report("hidden text");
      continue;
    }
    if (clipped || rect.left < box.left - 1 || rect.top < box.top - 1 ||
        rect.right > box.right + 1 || rect.bottom > box.bottom + 1) report("overflow or clipping");
    else if (rect.left < box.left + box.width * 0.05 || rect.top < box.top + box.height * 0.05 ||
        rect.right > box.right - box.width * 0.05 || rect.bottom > box.bottom - box.height * 0.05) report("safe margin");
    if (seen.some(r => Math.min(r.right, rect.right) - Math.max(r.left, rect.left) > Math.min(r.width, rect.width) * 0.25 &&
      Math.min(r.bottom, rect.bottom) - Math.max(r.top, rect.top) > Math.min(r.height, rect.height) * 0.25)) report("text overlap");
    for (const cover of covers) {
      if (cover.contains(node) || !(node.compareDocumentPosition(cover) & Node.DOCUMENT_POSITION_FOLLOWING)) continue;
      const r = cover.getBoundingClientRect();
      if (rect.left < r.right && rect.right > r.left && rect.top < r.bottom && rect.bottom > r.top &&
          Number(getComputedStyle(cover).opacity) > 0.9) report("possible covered text");
    }
    seen.push(rect);
    if (background) {
      const fg = rgb(style.color);
      const alpha = (fg[3] ?? 1) * opacity;
      const a = light(background);
      const b = light(fg.map((c, i) => c * alpha + background![i] * (1 - alpha)));
      if ((Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05) < (parseFloat(style.fontSize) >= 24 ? 3 : 4.5)) {
        report("low contrast");
      }
    } else report("check contrast on footage or gradient");
  }
  console.log("LAYOUT " + JSON.stringify({ frame, issue: "sampled" }));
}
