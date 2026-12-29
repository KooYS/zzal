// Everything that crosses between this page and the Swift app.
import type { Area } from './crop-area.ts';

/** One tile, as `Item.json` in main.swift sends it. */
export interface Item {
  /** What the grid shows: a thumbnail URL, or a file name in the history folder. */
  key: string;
  original: string;
  ratio: number;
  saved: boolean;
  pinned: boolean;
  gif: boolean;
}

export type TileAction = 'copy' | 'drag' | 'crop' | 'pin' | 'delete';

/** Page to app. */
export type Message =
  | { action: TileAction; key: string }
  | { action: 'more' }
  | ({ action: 'cut' } & Area);

/** App to page: the functions Swift calls by name. */
export interface PageApi {
  show(items: Item[], empty: string, keepScroll: boolean): void;
  more(items: Item[]): void;
  toast(text: string): void;
  openCrop(src: string): void;
}

declare const webkit: { messageHandlers: { zzal: { postMessage(message: Message): void } } };

export const send = (message: Message) => webkit.messageHandlers.zzal.postMessage(message);
export const expose = (api: PageApi) => Object.assign(window, api);
