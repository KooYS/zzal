import { send, type Item, type TileAction } from './bridge.ts';
import { $, make } from './dom.ts';
import { columnCount, place, tileRatio } from './masonry.ts';

const icons = {
  crop: '<svg viewBox="0 0 12 12"><path d="M3 .9V9h8.1M.9 3H9v8.1"/></svg>',
  delete: '<svg viewBox="0 0 12 12"><path d="M2.5 2.5l7 7M9.5 2.5l-7 7"/></svg>',
  pin: '<svg class="star" viewBox="0 0 12 12"><path d="M6 1l1.5 3.3 3.6.4-2.7 2.4.8 3.5L6 8.8l-3.2 1.8.8-3.5L.9 4.7l3.6-.4z"/></svg>',
} satisfies Partial<Record<TileAction, string>>;

let shown: Item[] = [];
let emptyText = '';
let columns: { el: HTMLElement; height: number }[] = [];
let asked = false;

export function show(items: Item[], empty: string, keepScroll: boolean) {
  const top = keepScroll ? scrollY : 0;
  shown = [];
  emptyText = empty;
  document.querySelector('body > p')?.remove();
  if (!items.length) document.body.append(make('p', { textContent: empty }));
  columns = Array.from({ length: columnCount(innerWidth) }, () => ({ el: make('section'), height: 0 }));
  $('main').replaceChildren(...columns.map(column => column.el));
  more(items);
  scrollTo(0, top);
}

export function more(items: Item[]) {
  shown.push(...items);
  for (const item of items) {
    const ratio = tileRatio(item.ratio);
    place(columns, ratio).el.append(tile(item, ratio));
  }
  asked = !items.length; // nothing new came back: stop asking
}

function tile(item: Item, ratio: number) {
  const { key } = item;
  const cell = make('div', { className: 'tile' });
  cell.style.aspectRatio = String(ratio);

  const img = make('img', { loading: 'lazy', alt: '', src: key });
  // The real file is only known to the app, so it runs the drag.
  img.ondragstart = e => {
    e.preventDefault();
    send({ action: 'drag', key });
  };
  if (item.gif && !item.saved) {
    cell.onmouseenter = () => { img.src = item.original; };
    cell.onmouseleave = () => { img.src = key; };
    img.onerror = () => { if (img.src !== key) img.src = key; };
  }

  const pick = make('button', { className: 'pick', ariaLabel: '이 짤 복사', onclick: () => send({ action: 'copy', key }) });
  pick.append(img);

  const tools = make('div', { className: 'tools' });
  const tool = (title: string, action: keyof typeof icons, on = false) =>
    tools.append(make('button', {
      innerHTML: icons[action], title, ariaLabel: title, className: on ? 'on' : '', onclick: () => send({ action, key }),
    }));
  tool('잘라서 쓰기', 'crop');
  if (item.saved) {
    tool('히스토리에서 삭제', 'delete');
    tool(item.pinned ? '고정 풀기' : '맨 위에 고정', 'pin', item.pinned);
  }

  cell.append(pick, tools);
  if (item.gif) cell.append(make('span', { className: 'gif', textContent: 'GIF' }));
  return cell;
}

addEventListener('scroll', () => {
  if (asked || scrollY + innerHeight <= document.documentElement.scrollHeight - 900) return;
  asked = true;
  send({ action: 'more' });
});

let width = innerWidth;
addEventListener('resize', () => {
  if (innerWidth === width) return;
  width = innerWidth;
  show(shown, emptyText, true);
});
