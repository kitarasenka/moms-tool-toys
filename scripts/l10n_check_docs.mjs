#!/usr/bin/env node
// Проверка переводов лендинга: node scripts/l10n_check_docs.mjs [--dump keys.json]
// Ключи — русский текст из docs/index.html: T('…'), TP('…|…|…', n), K('…') и статичные элементы с data-i18n
// (innerHTML со сжатыми пробелами) / data-i18n-<атрибут>. Словари — docs/i18n/<язык>.js (I18N = {…}).
// Проверяет: у каждого языка есть все ключи, подстановки {n} совпадают, множественные формы полные,
// в переводах нет кириллицы (кроме «примеров» в кавычках), в index.html нет русского текста вне T()/K()/TP().
import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';

const root = path.join(path.dirname(new URL(import.meta.url).pathname), '..', 'docs');
const html = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
const LANGS = ['en', 'zh-Hans', 'de', 'fr', 'ar'];
const CYR = /[А-Яа-яЁё]/;

const unq = lit => vm.runInNewContext(lit); // JS-литерал строки → значение
const STR = String.raw`'(?:[^'\\]|\\.)*'`;
const keys = new Map(), plural = new Set();
const add = (k, where) => { if (!keys.has(k)) keys.set(k, where); };
const lineOf = i => html.slice(0, i).split('\n').length;

for (const m of html.matchAll(new RegExp(String.raw`\b(T|TP|K)\((${STR})`, 'g'))) {
  const k = unq(m[2]); add(k, lineOf(m.index)); if (m[1] === 'TP') plural.add(k);
}
for (const m of html.matchAll(/<(\w+)([^>]*\sdata-i18n(?=[\s>])[^>]*)>([\s\S]*?)<\/\1>/g)) add(m[3].trim().replace(/\s+/g, ' '), lineOf(m.index));
for (const m of html.matchAll(/data-i18n-([a-z-]+)[^>]*?\s\1="([^"]*)"/g)) add(m[2], lineOf(m.index));

if (process.argv.includes('--dump')) {
  const out = process.argv[process.argv.indexOf('--dump') + 1];
  fs.writeFileSync(out, JSON.stringify([...keys.keys()].map(k => ({k, plural: plural.has(k), line: keys.get(k)})), null, 1));
  console.log(`ключей: ${keys.size} (множественных: ${plural.size}) → ${out}`);
}

const problems = [];
const ph = s => (s.match(/\{\d+\}/g) || []).sort().join();
const cyrOutsideQuotes = s => CYR.test(s.replace(/«[^»]*»|“[^”]*”|„[^“]*“|"[^"]*"|<code>[\s\S]*?<\/code>/g, ''));
for (const lang of LANGS) {
  const file = path.join(root, 'i18n', `${lang}.js`);
  if (!fs.existsSync(file)) { problems.push(`[${lang}] нет файла ${file}`); continue; }
  const ctx = {I18N: {}};
  vm.runInNewContext(fs.readFileSync(file, 'utf8'), ctx);
  const dict = ctx.I18N;
  const cats = new Intl.PluralRules(lang === 'zh-Hans' ? 'zh' : lang).resolvedOptions().pluralCategories;
  for (const [k, line] of keys) {
    const v = dict[k];
    if (v === undefined) { problems.push(`[${lang}] нет перевода (стр. ${line}): ${JSON.stringify(k)}`); continue; }
    if (plural.has(k)) {
      if (typeof v !== 'object') { problems.push(`[${lang}] нужны множественные формы: ${JSON.stringify(k)}`); continue; }
      for (const c of cats) if (!(c in v) && !('other' in v)) problems.push(`[${lang}] нет формы ${c}: ${JSON.stringify(k)}`);
      for (const f of Object.values(v)) if (cyrOutsideQuotes(f)) problems.push(`[${lang}] кириллица: ${JSON.stringify(k)} → ${f}`);
      continue;
    }
    if (typeof v !== 'string') { problems.push(`[${lang}] перевод не строка: ${JSON.stringify(k)}`); continue; }
    if (ph(k) !== ph(v)) problems.push(`[${lang}] подстановки ${ph(k)} ≠ ${ph(v)}: ${JSON.stringify(k)} → ${JSON.stringify(v)}`);
    if (!v.trim() && k.trim()) problems.push(`[${lang}] пустой перевод: ${JSON.stringify(k)}`);
    if (cyrOutsideQuotes(v)) problems.push(`[${lang}] кириллица: ${JSON.stringify(k)} → ${JSON.stringify(v)}`);
    // HTML-теги перевода совпадают с ключом
    const tags = s => (s.match(/<\/?[a-z][^>]*>/g) || []).join('').replace(/\s(placeholder|title|alt|aria-label)="[^"]*"/g, '');
    if (tags(k) !== tags(v)) problems.push(`[${lang}] HTML-разметка отличается: ${JSON.stringify(k)} → ${JSON.stringify(v)}`);
  }
  for (const k of Object.keys(dict)) if (!keys.has(k)) problems.push(`[${lang}] лишний ключ: ${JSON.stringify(k)}`);
}

// Русский текст вне T()/TP()/K(): скрипты без комментариев, литералов-ключей и строк с // l10n:skip; статичный HTML
// без элементов data-i18n.
let rest = html
  .replace(/<style>[\s\S]*?<\/style>/, '')
  .replace(new RegExp(String.raw`\b(T|TP|K)\(${STR}`, 'g'), '$1(\'\'')
  .replace(/<(\w+)([^>]*\sdata-i18n(?=[\s>])[^>]*)>[\s\S]*?<\/\1>/g, '')
  .replace(/data-i18n-([a-z-]+)([^>]*?)\s\1="[^"]*"/g, '');
rest = rest.split('\n').map(l => l.includes('l10n:skip') ? '' : l).join('\n')
  .replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|[^:'"`\\])\/\/.*$/gm, '$1');
rest.split('\n').forEach((l, i) => { if (CYR.test(l)) problems.push(`русский текст вне T(): ${l.trim().slice(0, 160)}`); });

if (problems.length) {
  console.log(problems.slice(0, 200).join('\n'));
  if (problems.length > 200) console.log(`… и ещё ${problems.length - 200}`);
  console.log(`✗ ${problems.length} проблем (ключей: ${keys.size})`);
  process.exit(1);
}
console.log(`✓ лендинг: ${keys.size} ключей (множественных: ${plural.size}) × ${LANGS.length} языков`);
