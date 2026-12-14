// Prints each text of the DOM wrapper drawing, one JSON object a line, in dp (CSS px).
// Usage: node dom.js <server root url> <case> <0|1 dark> <out folder>
const { chromium } = require('playwright');

// textsGet: the text nodes a person can see (not covered, not hidden).
function textsGet() {
  const res = [];
  const hex = s => '#' + s.match(/\d+/g).slice(0, 3).map(n => (+n).toString(16).padStart(2, '0')).join('');
  const w = document.createTreeWalker(document.getElementById('phone'), NodeFilter.SHOW_TEXT);
  for (let n = w.nextNode(); n; n = w.nextNode()) {
    const t = n.textContent.trim();
    const r = document.createRange(); r.selectNodeContents(n);
    const box = r.getBoundingClientRect();
    const el = n.parentElement, cs = getComputedStyle(el);
    if (!t || !box.width || cs.visibility === 'hidden' || +cs.opacity === 0) continue;
    const hit = document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2);
    if (hit && !el.contains(hit) && !hit.contains(el)) continue;
    res.push({ text: t, x: box.x, y: box.y, w: box.width, h: box.height, size: parseFloat(cs.fontSize),
      weight: +cs.fontWeight, icon: cs.fontFamily.includes('Symbols'), color: hex(cs.color), pop: !!el.closest('.scrim') });
  }
  return res;
}

// inputsGet: the value (or placeholder) of each text field, placed as its first line.
function inputsGet() {
  const res = [];
  const hex = s => '#' + s.match(/\d+/g).slice(0, 3).map(n => (+n).toString(16).padStart(2, '0')).join('');
  for (const el of document.querySelectorAll('#phone input:not([type=range]):not([type=checkbox]):not([type=radio]), #phone textarea')) {
    const t = el.value || el.placeholder;
    const box = el.getBoundingClientRect(), cs = getComputedStyle(el);
    const hit = document.elementFromPoint(box.x + 4, box.y + box.height / 2);
    if (!t || (hit && !el.contains(hit) && !hit.contains(el))) continue;
    const col = el.value ? cs.color : getComputedStyle(el, '::placeholder').color;
    const size = parseFloat(cs.fontSize), lh = parseFloat(cs.lineHeight) || box.height;
    const top = box.y + parseFloat(cs.paddingTop) + parseFloat(cs.borderTopWidth);
    const mid = el.tagName === 'INPUT' ? box.y + box.height / 2 : top + lh / 2;
    res.push({ text: t, x: box.x + parseFloat(cs.paddingLeft), y: mid - size * 0.69, w: null, h: size * 1.38,
      size, weight: +cs.fontWeight, icon: false, color: hex(col), input: true, pop: !!el.closest('.scrim') });
  }
  return res;
}

// main: draws the case, waits for motion to end, saves the shot, prints the texts.
async function main() {
  const [root, c, dark, out] = process.argv.slice(2);
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 412, height: 915 }, deviceScaleFactor: 2 });
  p.on('pageerror', e => console.error('error:', e.message));
  await p.goto(`${root}/check/page.html?case=${c}&dark=${dark || 0}`);
  await p.waitForSelector('body[data-ready="1"]', { timeout: 10000 });
  await p.waitForTimeout(1500);
  await p.screenshot({ path: `${out}/${c}-dom.png` });
  const texts = [...await p.evaluate(textsGet), ...await p.evaluate(inputsGet)];
  texts.forEach(o => console.log(JSON.stringify(o)));
  await b.close();
}

main();
