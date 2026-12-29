// Crop works like a screenshot: drag over the part, let go, copied. The drag may start or end outside the image.
import { send } from './bridge.ts';
import { areaBetween, isBigEnough, pointIn, type Area, type Point } from './crop-area.ts';
import { $ } from './dom.ts';

const dialog = $<HTMLDialogElement>('#dialog');
const stage = $('#stage');
const box = $('#box');
let from: Point | null = null;
let area: Area | null = null;

export function openCrop(src: string) {
  $<HTMLImageElement>('#stage img').src = src;
  reset();
  if (!dialog.open) dialog.showModal();
}

function reset() {
  from = null;
  box.hidden = true;
}

const at = (e: PointerEvent) => pointIn(stage.getBoundingClientRect(), e.clientX, e.clientY);

dialog.onpointerdown = e => {
  if (e.button !== 0) return;
  from = at(e);
  area = null;
  dialog.setPointerCapture(e.pointerId);
};
dialog.onpointermove = e => {
  if (!from) return;
  area = areaBetween(from, at(e));
  const percent = (value: number) => `${value * 100}%`;
  Object.assign(box.style, { left: percent(area.x), top: percent(area.y), width: percent(area.w), height: percent(area.h) });
  box.hidden = false;
};
dialog.onpointerup = () => {
  const cut = from && area && isBigEnough(area, { width: stage.clientWidth, height: stage.clientHeight }) ? area : null;
  reset();
  if (!cut) return; // a plain click changes nothing
  dialog.close();
  send({ action: 'cut', ...cut });
};
dialog.onpointercancel = reset;
// Esc leaves the crop, not the window.
document.onkeydown = e => {
  if (e.key !== 'Escape' || !dialog.open) return;
  e.preventDefault();
  dialog.close();
};
