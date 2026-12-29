// Runs inside Google's results page, not in ours.

export type Result = [thumb: string, original: string, width: number, height: number];

// The data Google embeds in its page: [thumbnail, height, width], [original, height, width].
const pair =
  /\["(https:\/\/encrypted-tbn\d\.gstatic\.com\/images\?[^"]+)",(\d+),(\d+)\]\s*,\s*\["(https?:[^"]+)",(\d+),(\d+)\]/g;

const plain = (text: string) => text.replace(/\\u([0-9a-f]{4})/gi, (_, hex: string) => String.fromCharCode(parseInt(hex, 16)));

export function readResults(text: string): Result[] {
  const found = new Map<string, Result>();
  for (const [, thumb = '', , , original = '', height, width] of text.matchAll(pair))
    found.set(plain(thumb), [plain(thumb), plain(original), Number(width), Number(height)]);
  return [...found.values()];
}

export const readPage = () => readResults([...document.scripts].map(script => script.textContent).join('\n'));
