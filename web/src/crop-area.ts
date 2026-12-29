export interface Point { x: number; y: number }
/** Fractions of the image, from its top left corner. */
export interface Area extends Point { w: number; h: number }
interface Size { width: number; height: number }

const limit = (value: number) => Math.min(1, Math.max(0, value));

/** Where the pointer is on the image. Outside it counts as the nearest edge. */
export const pointIn = (rect: Size & { left: number; top: number }, clientX: number, clientY: number): Point => ({
  x: limit((clientX - rect.left) / rect.width),
  y: limit((clientY - rect.top) / rect.height),
});

/** The box between two corners, whichever way it was dragged. */
export const areaBetween = (a: Point, b: Point): Area => ({
  x: Math.min(a.x, b.x),
  y: Math.min(a.y, b.y),
  w: Math.abs(b.x - a.x),
  h: Math.abs(b.y - a.y),
});

/** Under 8 px either way is a click or a slip, not a crop. */
export const isBigEnough = (area: Area, shown: Size) => area.w * shown.width >= 8 && area.h * shown.height >= 8;
