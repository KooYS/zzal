import assert from 'node:assert/strict';
import { test } from 'node:test';
import { areaBetween, isBigEnough, pointIn } from '../src/crop-area.ts';
import { readResults } from '../src/google.ts';
import { columnCount, place, tileRatio } from '../src/masonry.ts';

test('a crop is the same whichever way it is dragged', () => {
  const a = { x: 0.25, y: 0.5 }, b = { x: 0.75, y: 0.625 };
  assert.deepEqual(areaBetween(a, b), { x: 0.25, y: 0.5, w: 0.5, h: 0.125 });
  assert.deepEqual(areaBetween(b, a), areaBetween(a, b));
});

test('a drag that leaves the image stops at its edge', () => {
  const rect = { left: 100, top: 50, width: 200, height: 100 };
  assert.deepEqual(pointIn(rect, 150, 100), { x: 0.25, y: 0.5 });
  assert.deepEqual(pointIn(rect, 0, 999), { x: 0, y: 1 });
});

test('a click or a slip is not a crop', () => {
  const shown = { width: 100, height: 100 };
  assert.equal(isBigEnough({ x: 0, y: 0, w: 0.08, h: 0.08 }, shown), true);
  assert.equal(isBigEnough({ x: 0, y: 0, w: 0.9, h: 0.07 }, shown), false);
});

test('tiles go to the shortest column, leftmost on a tie', () => {
  const columns = [0, 1, 2].map(id => ({ id, height: 0 }));
  // A tall one first, then two square ones, then the next goes under a square.
  assert.deepEqual([0.5, 1, 1, 1].map(ratio => place(columns, ratio).id), [0, 1, 2, 1]);
});

test('extreme shapes and narrow windows stay usable', () => {
  assert.deepEqual([0.1, 1.5, 9].map(tileRatio), [0.4, 1.5, 3]);
  assert.deepEqual([200, 460, 1000].map(columnCount), [2, 3, 6]);
});

test('reads pictures out of the results page', () => {
  const thumb = String.raw`https://encrypted-tbn0.gstatic.com/images?q\u003dtbn:abc\u0026s`;
  const row = `["${thumb}",180,320],["https://example.com/a.jpg?w\\u003d1",720,1280]`;
  const expected = ['https://encrypted-tbn0.gstatic.com/images?q=tbn:abc&s', 'https://example.com/a.jpg?w=1', 1280, 720];
  assert.deepEqual(readResults(`x${row}y${row}`), [expected]); // listed twice, kept once
  assert.deepEqual(readResults('<html>nothing here</html>'), []);
});
