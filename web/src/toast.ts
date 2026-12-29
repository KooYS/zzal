import { $ } from './dom.ts';

let timer: ReturnType<typeof setTimeout> | undefined;

export function toast(text: string) {
  const el = $('#toast');
  el.textContent = text;
  el.classList.add('on');
  clearTimeout(timer);
  timer = setTimeout(() => el.classList.remove('on'), 1600);
}
