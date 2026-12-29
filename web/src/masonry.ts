/** Very wide or very tall pictures are cropped to fit, so one cannot fill the window. */
export const tileRatio = (ratio: number) => Math.min(3, Math.max(0.4, ratio));

export const columnCount = (width: number) => Math.max(2, Math.floor(width / 145));

/** Puts the next tile in the shortest column, the leftmost on a tie, and returns that column. */
export function place<T extends { height: number }>(columns: T[], ratio: number): T {
  const column = columns.reduce((a, b) => (b.height < a.height ? b : a));
  column.height += 1 / ratio + 0.04; // 0.04: the gap, as a share of the column width
  return column;
}
