// Bundles the page into one HTML file, because WebKit blocks module scripts on file:// pages.
import { buildSync } from 'esbuild';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const bundle = (entry, options) =>
  buildSync({ entryPoints: [entry], bundle: true, minify: true, format: 'iife', target: 'safari17', write: false, ...options })
    .outputFiles[0].text;

const page = readFileSync('index.html', 'utf8')
  .replace('/* style.css */', () => readFileSync('style.css', 'utf8'))
  .replace('/* main.ts */', () => bundle('src/main.ts'));

mkdirSync('dist', { recursive: true });
writeFileSync('dist/index.html', page);
// The last expression is what evaluateJavaScript hands back to Swift.
writeFileSync('dist/google.js', bundle('src/google.ts', { globalName: 'zzal', footer: { js: 'zzal.readPage();' } }));
