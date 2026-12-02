'use strict';
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const esc = s => s.replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);

// ---------- State ----------
const DUOS = [['Lagoon', '#00b8a3', '#ffc833'], ['Sherbet', '#ff8a5c', '#ffd9e3'], ['Orchard', '#7ccb3f', '#ff9eb5'], ['Skate', '#5aa9ff', '#ffe04a'], ['Grape', '#a98bff', '#b9e94a'], ['Pebble', '#9aa5b8', '#f2b880']];
const defaults = { setup: false, name: 'Player', avatar: { s: 0, c: 0, f: 0 }, duo: 0, dark: false, sound: true, motion: !matchMedia('(prefers-reduced-motion: reduce)').matches, wifi: true, volume: 60, bright: 100 };
const fresh = new URLSearchParams(location.search).has('fresh'); // ?fresh ignores and never writes saved state
let S = { ...defaults };
if (!fresh) try { S = { ...S, ...JSON.parse(localStorage.getItem('nos') || '{}') }; } catch {}
function apply() {
  const d = document.documentElement;
  d.dataset.mode = S.dark ? 'dark' : 'light';
  d.dataset.motion = S.motion ? 'on' : 'off';
  d.style.setProperty('--a', DUOS[S.duo][1]);
  d.style.setProperty('--b', DUOS[S.duo][2]);
  $('#dim').style.opacity = (100 - S.bright) / 130;
  if (!fresh) try { localStorage.setItem('nos', JSON.stringify(S)); } catch {}
}

// ---------- Sound: every effect is synthesized here ----------
let ac;
function note(f, t = 0, len = .09, type = 'sine', vol = .16) {
  if (!S.sound || !ac) return;
  const o = ac.createOscillator(), g = ac.createGain(), at = ac.currentTime + t;
  o.type = type; o.frequency.value = f;
  g.gain.setValueAtTime(0, at);
  g.gain.linearRampToValueAtTime(vol * S.volume / 100, at + .006);
  g.gain.exponentialRampToValueAtTime(.0001, at + len);
  o.connect(g).connect(ac.destination); o.start(at); o.stop(at + len + .02);
}
const sfx = {
  tick: () => note(1250, 0, .035, 'triangle', .07),
  tap: () => { note(620, 0, .06, 'triangle'); note(930, .04, .07, 'triangle'); },
  open: () => [440, 660, 990].forEach((f, i) => note(f, i * .05, .13)),
  close: () => [700, 470].forEach((f, i) => note(f, i * .06, .1)),
  home: () => { note(523, 0, .16); note(784, .07, .2); },
  wall: () => note(170, 0, .08, 'triangle', .2),
  oops: () => [392, 370, 294].forEach((f, i) => note(f, i * .11, .16, 'triangle')),
  boot: () => [392, 587, 494, 784, 1175].forEach((f, i) => note(f, i * .12, .45, 'sine', .14)),
};

// ---------- Icons ----------
const svg = p => `<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${p}</svg>`;
const line = p => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p}</svg>`;
const I = {
  files: svg('<path d="M2 6a3 3 0 0 1 3-3h4l3 3h7a3 3 0 0 1 3 3v9a3 3 0 0 1-3 3H5a3 3 0 0 1-3-3z"/>'),
  store: svg('<path d="M4 8h16l1 11a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/><path d="M8 9V7a4 4 0 0 1 8 0v2" fill="none" stroke="currentColor" stroke-width="2.4"/>'),
  doodle: svg('<path d="m4 16 11-11 4 4L8 20l-5 1z"/><circle cx="19.5" cy="4.5" r="2.8"/>'),
  activity: svg('<rect x="3" y="12" width="5" height="9" rx="2"/><rect x="9.5" y="3" width="5" height="18" rx="2"/><rect x="16" y="8" width="5" height="13" rx="2"/>'),
  settings: svg('<circle cx="8" cy="7" r="4"/><circle cx="16" cy="17" r="4"/><rect x="10" y="5.5" width="12" height="3" rx="1.5"/><rect x="2" y="15.5" width="12" height="3" rx="1.5"/>'),
  term: line('<path d="m4 7 5 5-5 5M12 18h8"/>'),
  wobble: svg('<path d="M12 2c6 0 5 5 8 7s2 9-3 10-5 4-9 2-6-4-5-9S6 2 12 2z"/><circle cx="9" cy="11" r="1.5" fill="#fff"/><circle cx="15" cy="11" r="1.5" fill="#fff"/>'),
  x: line('<path d="M5 5l14 14M19 5 5 19"/>'), min: line('<path d="M4 18h16"/>'), max: line('<rect x="4" y="4" width="16" height="16" rx="4"/>'),
  wifi: line('<path d="M3 9a13 13 0 0 1 18 0M7 13.5a7 7 0 0 1 10 0M12 18.5v0"/>'),
  moon: svg('<path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.500 10.500z"/>'),
  sound: line('<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M17 9a4 4 0 0 1 0 6"/>'),
  sun: line('<circle cx="12" cy="12" r="4"/><path d="M12 3v1M12 20v1M3 12h1M20 12h1M5.600 5.600l.7.7M17.700 17.700l.7.7M5.600 18.400l.7-.7M17.700 6.300l.7-.7"/>'),
};

// ---------- Avatar ----------
const SKIN = ['#ffc833', '#5fd0c0', '#ff9a7a', '#a98bff', '#8fd15b', '#7db8ff'];
const BODY = ['<circle cx="50" cy="50" r="46"/>', '<rect x="6" y="6" width="88" height="88" rx="30"/>', '<path d="M50 3c15 20 43 33 43 56a43 38 0 0 1-86 0C7 36 35 23 50 3z"/>', '<g><circle cx="50" cy="24" r="21"/><circle cx="24" cy="46" r="21"/><circle cx="76" cy="46" r="21"/><circle cx="34" cy="75" r="21"/><circle cx="66" cy="75" r="21"/><circle cx="50" cy="52" r="26"/></g>'];
const FACE = [
  '<circle cx="36" cy="50" r="6"/><circle cx="64" cy="50" r="6"/><path d="M38 66q12 11 24 0" fill="none" stroke="#26282e" stroke-width="5" stroke-linecap="round"/>',
  '<path d="M28 52q8-11 16 0M56 52q8-11 16 0M42 67h16" fill="none" stroke="#26282e" stroke-width="5" stroke-linecap="round"/>',
  '<circle cx="36" cy="50" r="10" fill="#fff"/><circle cx="64" cy="50" r="10" fill="#fff"/><circle cx="38" cy="51" r="5"/><circle cx="62" cy="51" r="5"/><circle cx="50" cy="70" r="5"/>',
  '<rect x="26" y="43" width="22" height="13" rx="6"/><rect x="52" y="43" width="22" height="13" rx="6"/><rect x="44" y="46" width="12" height="4"/><path d="M42 68q10 5 18-3" fill="none" stroke="#26282e" stroke-width="5" stroke-linecap="round"/>'];
const avatar = (a = S.avatar) => `<svg viewBox="0 0 100 100" aria-hidden="true"><g fill="${SKIN[a.c]}">${BODY[a.s]}</g><g fill="#26282e">${FACE[a.f]}</g></svg>`;

// ---------- Apps ----------
const APPS = {
  files: { n: 'Files', c: '#ffd25e', d: 'Everything you keep, in one place', w: 640, h: 430 },
  store: { n: 'nOS Market', c: '#6fd3c5', d: 'Find something new', w: 720, h: 500 },
  doodle: { n: 'Doodle', c: '#ffa9bd', d: 'Draw first, think later', w: 680, h: 500 },
  activity: { n: 'Activity', c: '#a9c8ff', d: 'What you have been up to', w: 560, h: 430 },
  settings: { n: 'Settings', c: '#c9ced8', d: 'Make it yours', w: 720, h: 490 },
  term: { n: 'Terminal', c: '#b9e28a', d: 'For when you want to type at it', w: 620, h: 400 },
  wobble: { n: 'Wobble', c: '#cbb8ff', d: 'This one always gets stuck. Try it!', w: 400, h: 300 },
};
const ico = id => `<div class="ico" style="--c:${APPS[id].c}">${I[id]}</div>`;

const VIEWS = {
  files(b) {
    const items = [['Pictures', 'files', '#ffd25e'], ['Music', 'sound', '#a9c8ff'], ['Drawings', 'doodle', '#ffa9bd'], ['Downloads', 'store', '#6fd3c5'], ['Projects', 'term', '#b9e28a'], ['Old things', 'moon', '#cbb8ff']];
    b.innerHTML = `<div class="cards">${items.map(([n, i, c], k) => `<button class="cardx" data-n="${n}"><div class="art" style="--c:${c}">${I[i]}</div><div>${n}<br><span class="muted">${3 + k * 4} things</span></div></button>`).join('')}</div>`;
    b.onclick = e => { const x = e.target.closest('[data-n]'); if (x) toast(`${x.dataset.n} will open here in the real nOS.`); };
  },
  store(b) {
    const items = [['Inkpot', 'Paint and sketch', 'doodle', '#ffa9bd'], ['Tape Deck', 'Music player', 'sound', '#a9c8ff'], ['Night Owl', 'Stargazing', 'moon', '#cbb8ff'], ['Sunny', 'Weather', 'sun', '#ffd25e'], ['Tidy', 'File helper', 'files', '#b9e28a'], ['Blobby', 'Desktop pet', 'wobble', '#6fd3c5']];
    b.innerHTML = `<h2 style="margin:4px 0 16px">New this week</h2><div class="cards">${items.map(([n, d, i, c]) => `<div class="cardx"><div class="art" style="--c:${c}">${I[i]}</div><div>${n}<br><span class="muted">${d}</span></div><button class="btn" data-get="${n}">Get</button></div>`).join('')}</div>`;
    b.onclick = e => {
      const x = e.target.closest('[data-get]'); if (!x || x.disabled) return;
      x.disabled = true; let p = 0;
      const t = setInterval(() => { p = Math.min(100, p + 12); x.textContent = `${p}%`; if (p === 100) { clearInterval(t); x.textContent = 'Ready'; x.classList.add('go'); sfx.open(); toast(`${x.dataset.get} is ready to play with.`); } }, 120);
    };
  },
  activity(b) {
    const v = [2, 3.5, 1, 4, 2.5, 6, 5], d = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    b.innerHTML = `<h2>Saturday was your big day</h2><p class="muted" style="margin-bottom:20px">Sample data: 24 hours this week, mostly in Doodle.</p><div class="bars">${v.map((h, i) => `<div class="${h === 6 ? 'hi' : ''}">${h}h<i style="height:${h / 6 * 70}%;--i:${i}"></i>${d[i]}</div>`).join('')}</div>`;
  },
  settings(b) {
    b.classList.add('side');
    const tabs = ['You', 'Colors', 'Sound & motion', 'Themes', 'About']; let cur = 'Colors';
    const sw = (k, n, d) => `<div class="opt"><div>${n}<br><span class="muted">${d}</span></div><button class="sw" data-k="${k}" aria-label="${n}" aria-pressed="${S[k]}"></button></div>`;
    const pane = {
      'You': () => `<h2>${esc(S.name)}</h2><div style="width:150px">${avatar()}</div><button class="btn" data-redo style="justify-self:start">Change name and look</button>`,
      'Colors': () => `<h2>Pick a pair</h2><div class="row" style="justify-content:flex-start;gap:20px">${duos()}</div>${sw('dark', 'Dark mode', 'Easier on your eyes at night')}`,
      'Sound & motion': () => `<h2>Sound and motion</h2>${sw('sound', 'Interface sounds', 'Little clicks and chimes')}${sw('motion', 'Motion', 'Bounces, pops and floating shapes')}`,
      'Themes': () => `<h2>Themes</h2><div class="cards"><div class="cardx"><div class="art" style="--c:var(--a)">${I.max}</div><div>Crisp<br><span class="muted">In use</span></div></div>${[['Slate', '#7fc4e8'], ['Drift', '#dfe9f0'], ['Indigo', '#8f86d9']].map(([n, c]) => `<div class="cardx" style="opacity:.6"><div class="art" style="--c:${c}">${I.moon}</div><div>${n}<br><span class="muted">Coming later</span></div></div>`).join('')}</div>`,
      'About': () => `<h2>nOS</h2><p>Mockup 0. An independent project with original art and sound.</p><button class="btn" data-reset style="justify-self:start">Start over</button>`,
    };
    const draw = () => { b.innerHTML = `<nav>${tabs.map(t => `<button data-t="${t}" aria-current="${t === cur}">${t}</button>`).join('')}</nav><div class="pane">${pane[cur]()}</div>`; };
    b.redraw = draw; draw();
    b.onclick = e => {
      const x = e.target.closest('button'); if (!x) return;
      if (x.dataset.t) { cur = x.dataset.t; draw(); $('[aria-current=true]', b).focus({ preventScroll: true }); }
      else if (x.dataset.k) toggle(x.dataset.k);
      else if (x.dataset.duo) setDuo(+x.dataset.duo);
      else if ('redo' in x.dataset) welcome();
      else if ('reset' in x.dataset) ask('Start over?', 'This resets the mockup to the first-run welcome.', 'Cancel', 'Start over', () => { if (!fresh) try { localStorage.removeItem('nos'); } catch {} location.reload(); });
    };
  },
  doodle(b) {
    b.classList.add('draw');
    const cols = ['#26282e', '#00b8a3', '#ffc833', '#ff7a66', '#a98bff', '#5aa9ff']; let col = cols[0], last;
    b.innerHTML = `<canvas width="1200" height="750" aria-label="Drawing area"></canvas><div class="row">${cols.map((c, i) => `<button class="sw2" style="background:${c}" data-c="${c}" aria-label="Color ${i + 1}" aria-pressed="${!i}"></button>`).join('')}<button class="btn" data-clear>Shake clean</button></div>`;
    const cv = $('canvas', b), g = cv.getContext('2d'); g.lineCap = g.lineJoin = 'round'; g.lineWidth = 14;
    const pt = e => { const r = cv.getBoundingClientRect(); return [(e.clientX - r.left) * cv.width / r.width, (e.clientY - r.top) * cv.height / r.height]; };
    const to = p => { g.strokeStyle = col; g.beginPath(); g.moveTo(...last); g.lineTo(...p); g.stroke(); last = p; };
    cv.onpointerdown = e => { cv.setPointerCapture(e.pointerId); last = pt(e); to(last); };
    cv.onpointermove = e => { if (last) to(pt(e)); };
    cv.onpointerup = cv.onpointercancel = () => { last = null; };
    b.onclick = e => {
      const x = e.target.closest('button'); if (!x) return;
      if (x.dataset.c) { col = x.dataset.c; $$('.sw2', b).forEach(y => y.setAttribute('aria-pressed', y === x)); }
      else { g.clearRect(0, 0, cv.width, cv.height); cv.animate([{ transform: 'rotate(-2deg)' }, { transform: 'rotate(2deg)' }, { transform: 'none' }], { duration: S.motion ? 220 : 1 }); }
    };
  },
  term(b) {
    b.classList.add('term');
    b.innerHTML = `<div>Hello, ${esc(S.name)}. This is a pretend terminal.\nTry: <em>help</em></div><label><em>${esc(S.name.toLowerCase().replace(/\s+/g, '-'))}@nos</em> ~&gt; <input aria-label="Command" autocomplete="off" spellcheck="false"></label>`;
    const out = b.firstChild, inp = $('input', b);
    const cmds = { help: () => 'help, about, date, dark, party, clear', about: () => 'nOS mockup 0, running in a browser tab.', date: () => new Date().toLocaleString(), dark: () => { toggle('dark'); return S.dark ? 'Lights off.' : 'Lights on.'; }, party: () => { setDuo((S.duo + 1) % DUOS.length); sfx.boot(); return 'New colors!'; } };
    inp.onkeydown = e => {
      if (e.key !== 'Enter') return;
      const v = inp.value.trim(); inp.value = '';
      if (v === 'clear') { out.textContent = ''; return; }
      const r = !v ? '' : Object.hasOwn(cmds, v) ? cmds[v]() : `I don't know "${v}" yet. Try help.`;
      out.append(`\n> ${v}\n${r}`); b.scrollTop = b.scrollHeight;
    };
    setTimeout(() => inp.focus(), 50);
  },
};

// ---------- Shared controls ----------
const duos = () => DUOS.map(([n, a, c], i) => `<button class="duo" data-duo="${i}" aria-label="${n}" title="${n}" aria-pressed="${i === S.duo}"><i style="background:${a}"></i><i style="background:${c}"></i></button>`).join('');
function refresh() { $$('.body').forEach(b => b.redraw && b.redraw()); if (!$('#quick').hidden) drawQuick(); drawDock(); }
function keepFocus(fn) { // redrawing must not lose the keyboard or gamepad position
  const f = document.activeElement, host = f && f.closest('.body, #quick'), key = f && ['k', 'duo'].find(k => f.dataset[k] !== undefined), val = key && f.dataset[key];
  fn(); if (host && key) $(`[data-${key}="${val}"]`, host)?.focus({ preventScroll: true });
}
function toggle(k) { S[k] = !S[k]; apply(); keepFocus(refresh); sfx.tap(); }
function setDuo(i) { S.duo = i; apply(); keepFocus(refresh); }
function toast(t) { const d = document.createElement('div'); d.textContent = t; $('#toast').append(d); setTimeout(() => d.remove(), 3200); }
let askReturn;
function ask(h, p, no, yes, fn) {
  const el = $('#ask'); askReturn = document.activeElement;
  el.innerHTML = `<div><div class="msg"><h2>${esc(h)}</h2><p class="muted">${esc(p)}</p></div><div class="two"><button data-no>${esc(no)}</button><button data-yes>${esc(yes)}</button></div></div>`;
  el.hidden = false; $('[data-yes]', el).focus();
  el.onclick = e => { const x = e.target.closest('button'); if (!x) return; closeAsk(); if ('yes' in x.dataset) fn(); };
}
function closeAsk() { $('#ask').hidden = true; if (askReturn?.isConnected) askReturn.focus(); }

// ---------- Windows ----------
const wins = {}; let z = 10, count = 0;
function openApp(id) {
  closeHome(); closeQuick();
  if (id === 'wobble') { sfx.oops(); return ask('Wobble got stuck', 'It stopped answering. Nothing else was affected.', 'Wait a bit', 'Close it', () => toast('Closed Wobble. All good!')); }
  if (wins[id]) { wins[id].hidden = false; return focusWin(id); }
  const a = APPS[id], el = document.createElement('section'), k = count++ % 6;
  const w = Math.min(a.w, innerWidth - 24), h = Math.min(a.h, innerHeight - 130);
  el.className = 'win'; el.setAttribute('aria-label', a.n);
  el.style.cssText = `width:${w}px;height:${h}px;left:${Math.max(12, (innerWidth - w) / 2 - 60 + k * 34)}px;top:${Math.max(12, (innerHeight - 100 - h) / 2 - 40 + k * 26)}px`;
  el.innerHTML = `<div class="bar2">${ico(id)}<span>${a.n}</span><button class="wb" data-w="min" aria-label="Minimize">${I.min}</button><button class="wb" data-w="max" aria-label="Maximize">${I.max}</button><button class="wb x" data-w="x" aria-label="Close">${I.x}</button></div><div class="body"></div>`;
  wins[id] = el; $('#wins').append(el);
  VIEWS[id]($('.body', el)); drag(el); sfx.open();
  el.addEventListener('pointerdown', () => focusWin(id));
  $('.bar2', el).addEventListener('click', e => { const x = e.target.closest('[data-w]'); if (x) ({ x: () => closeWin(id), min: () => { el.hidden = true; sfx.close(); topmost(); }, max: () => { el.classList.toggle('max'); sfx.tap(); } })[x.dataset.w](); });
  $('.bar2', el).addEventListener('dblclick', e => { if (!e.target.closest('button')) el.classList.toggle('max'); });
  focusWin(id);
}
function focusWin(id) { $$('.win').forEach(w => w.classList.remove('top')); const w = wins[id]; w.classList.add('top'); w.style.zIndex = ++z; drawDock(); }
function topmost() { const id = Object.keys(wins).filter(k => !wins[k].hidden).sort((a, b) => wins[b].style.zIndex - wins[a].style.zIndex)[0]; id ? focusWin(id) : drawDock(); }
function closeWin(id) { const el = wins[id]; delete wins[id]; el.classList.add('bye'); sfx.close(); setTimeout(() => el.remove(), 160); topmost(); }
function drag(el) {
  const bar = $('.bar2', el); let o;
  bar.onpointerdown = e => { if (e.target.closest('button') || el.classList.contains('max')) return; o = [e.clientX - el.offsetLeft, e.clientY - el.offsetTop]; bar.setPointerCapture(e.pointerId); el.classList.add('held'); };
  bar.onpointermove = e => { if (!o) return; el.style.left = Math.min(innerWidth - 90, Math.max(90 - el.offsetWidth, e.clientX - o[0])) + 'px'; el.style.top = Math.min(innerHeight - 130, Math.max(0, e.clientY - o[1])) + 'px'; };
  bar.onpointerup = bar.onpointercancel = () => { o = null; el.classList.remove('held'); };
}

// ---------- Dock ----------
const DOCK = ['files', 'store', 'doodle', 'activity', 'settings', 'term'];
$('#dock').innerHTML = `<div class="bar"><button class="homebtn" aria-label="Home"><i></i><i></i><i></i><i></i></button></div><div class="bar">${DOCK.map(id => `<button class="dk" data-app="${id}" aria-label="${APPS[id].n}">${ico(id)}<span class="tip">${APPS[id].n}</span></button>`).join('')}</div><button class="bar status" aria-label="Quick settings">${I.wifi}${I.sound}<span></span><div class="av"></div></button>`;
$('#dock').onclick = e => {
  const x = e.target.closest('button'); if (!x) return;
  if (x.matches('.homebtn')) return toggleHome();
  if (x.matches('.status')) return toggleQuick();
  const id = x.dataset.app, w = wins[id];
  if (w && !w.hidden && w.classList.contains('top') && $('#home').hidden) { w.hidden = true; sfx.close(); topmost(); } else openApp(id);
};
function drawDock() {
  $$('.dk').forEach(d => { const w = wins[d.dataset.app]; d.classList.toggle('open', !!w); d.classList.toggle('active', !!w && !w.hidden && w.classList.contains('top')); });
  $('.status .av').innerHTML = avatar();
  const [wifi, snd] = $$('.status > svg'); wifi.style.opacity = S.wifi ? 1 : .25; snd.style.opacity = S.sound ? 1 : .25;
}
function clock() {
  const n = new Date(), t = n.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  $('#hello .time').textContent = t; $('.status span').textContent = t;
  $('#hello .date').textContent = n.toLocaleDateString([], { weekday: 'long', month: 'long', day: 'numeric' });
}

// ---------- Home ----------
function toggleHome() { $('#home').hidden ? openHome() : closeHome(true); }
function openHome() {
  closeQuick(); const el = $('#home'), order = ['doodle', 'files', 'store', 'settings', 'activity', 'term', 'wobble'];
  el.innerHTML = `<header><h1>Hi, ${esc(S.name)}</h1><p class="muted"></p></header><div class="mosaic">${order.map((id, i) => `<button class="tile ${id !== 'settings' && id !== 'activity' ? 'wide' : ''}" data-app="${id}" style="--c:${APPS[id].c};--i:${i}"><b>${APPS[id].n}</b>${I[id]}</button>`).join('')}</div><div class="hints"><span><kbd>Arrows</kbd>Move</span><span><kbd>Enter</kbd>Open</span><span><kbd>Esc</kbd>Back</span></div>`;
  el.hidden = false; sfx.home();
  const say = e => { const t = e.target.closest('.tile'); if (t) $('header p', el).textContent = APPS[t.dataset.app].d; };
  el.onpointerover = say; el.addEventListener('focusin', say);
  el.onclick = e => { const t = e.target.closest('.tile'); if (t) openApp(t.dataset.app); };
  $('.tile', el).focus();
}
function closeHome(s) { if ($('#home').hidden) return; $('#home').hidden = true; if (s) { sfx.close(); $('.homebtn').focus(); } }

// ---------- Quick settings ----------
function drawQuick() {
  const t = (k, n, i) => `<button data-k="${k}" aria-pressed="${S[k]}">${i}${n}</button>`;
  $('#quick').innerHTML = `<div class="row" style="justify-content:flex-start"><div class="av">${avatar()}</div><div>${esc(S.name)}<br><span class="muted">Having a nice day</span></div></div><div class="tog">${t('wifi', 'Wi-Fi', I.wifi)}${t('dark', 'Dark', I.moon)}${t('sound', 'Sounds', I.sound)}</div>${[['volume', 'Volume', I.sound, 0], ['bright', 'Brightness', I.sun, 20]].map(([k, n, i, m]) => `<label class="slide">${i}<input type="range" min="${m}" max="100" value="${S[k]}" data-r="${k}" aria-label="${n}" style="--v:${(S[k] - m) / (100 - m) * 100}%"></label>`).join('')}`;
}
function toggleQuick() { const q = $('#quick'); if (q.hidden) { drawQuick(); q.hidden = false; sfx.tap(); $('.tog button').focus({ preventScroll: true }); } else { closeQuick(); sfx.close(); } }
function closeQuick() { $('#quick').hidden = true; }
$('#quick').onclick = e => { const x = e.target.closest('[data-k]'); if (x) toggle(x.dataset.k); };
$('#quick').oninput = e => { const r = e.target; S[r.dataset.r] = +r.value; r.style.setProperty('--v', (r.value - r.min) / (r.max - r.min) * 100 + '%'); apply(); };
$('#quick').onchange = () => sfx.tap();
document.addEventListener('pointerdown', e => { if (!e.target.closest('#quick, .status')) closeQuick(); });

// ---------- Welcome ----------
function welcome() {
  const el = $('#welcome'); let step = 0; el.classList.remove('bye'); el.hidden = false;
  const draw = () => {
    const pick = (k, list, mk) => `<div class="row">${list.map((_, i) => `<button class="pick" data-p="${k}" data-i="${i}" aria-label="${{ s: 'Shape', c: 'Color', f: 'Face' }[k]} ${i + 1}" aria-pressed="${S.avatar[k] === i}">${mk(i)}</button>`).join('')}</div>`;
    const views = [
      () => `<h1>Who's this?</h1><div style="width:150px">${avatar()}</div>${pick('s', BODY, i => avatar({ ...S.avatar, s: i }))}${pick('f', FACE, i => avatar({ ...S.avatar, f: i }))}${pick('c', SKIN, i => avatar({ ...S.avatar, c: i }))}`,
      () => `<div style="width:130px">${avatar()}</div><h1>What should we call you?</h1><input class="field" maxlength="14" value="${esc(S.name)}" aria-label="Name">`,
      () => `<h1>Pick your pair</h1><p class="muted">These colors follow you everywhere.</p><div class="row" style="gap:22px">${duos()}</div>`];
    el.innerHTML = `<div class="step">${views[step]()}<div class="row">${step ? '<button class="btn" data-back>Back</button>' : ''}<button class="btn go" data-next>${step === 2 ? 'All done!' : 'Next'}</button></div><div class="dots">${[0, 1, 2].map(i => `<i class="${i === step ? 'on' : ''}"></i>`).join('')}</div></div>`;
  };
  const go = n => {
    if (step === 1) S.name = $('.field', el).value.trim() || 'Player';
    if (n > 2) { S.setup = true; apply(); refresh(); sfx.boot(); el.classList.add('bye'); setTimeout(() => { el.hidden = true; }, 450); return toast(`Welcome, ${S.name}!`); }
    step = n; draw(); const f = $('.field', el); f ? (f.focus(), f.select()) : $('.go', el).focus();
  };
  el.onclick = e => {
    const x = e.target.closest('button'); if (!x) return;
    if (x.dataset.p) { S.avatar = { ...S.avatar, [x.dataset.p]: +x.dataset.i }; draw(); $(`[data-p=${x.dataset.p}][data-i="${x.dataset.i}"]`, el).focus(); }
    else if (x.dataset.duo) { setDuo(+x.dataset.duo); draw(); $(`[data-duo="${S.duo}"]`, el).focus(); }
    else go(step + ('next' in x.dataset ? 1 : -1));
  };
  el.onkeydown = e => { if (e.key === 'Enter' && e.target.matches('.field')) { e.preventDefault(); go(step + 1); }; };
  draw(); $('.go', el).focus();
}

// ---------- Keyboard and gamepad ----------
const scope = () => [$('#boot'), $('#welcome'), $('#ask'), $('#quick'), $('#home')].find(e => !e.hidden && !e.classList.contains('bye'));
function move(dx, dy, root = document) {
  const list = $$('button, input', root).filter(e => e.offsetParent !== null && !e.disabled && !e.closest('.bye')), cur = document.activeElement;
  if (!list.includes(cur)) return list[0]?.focus();
  const c = r => [r.left + r.width / 2, r.top + r.height / 2], [x, y] = c(cur.getBoundingClientRect()); let best, score = 1e9;
  for (const e of list) {
    if (e === cur) continue;
    const [ex, ey] = c(e.getBoundingClientRect()), f = (ex - x) * dx + (ey - y) * dy, side = Math.abs((ex - x) * dy) + Math.abs((ey - y) * dx);
    if (f > 4 && f + side * 2 < score) { score = f + side * 2; best = e; }
  }
  if (best) { best.focus(); best.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: S.motion ? 'smooth' : 'auto' }); sfx.tick(); }
  else { sfx.wall(); if (S.motion) cur.animate([{ translate: '0' }, { translate: `${dx * 8}px ${dy * 8}px` }, { translate: '0' }], 140); }
}
function back() {
  if (!$('#ask').hidden) { closeAsk(); sfx.close(); }
  else if (!$('#quick').hidden) { closeQuick(); sfx.close(); $('.status').focus(); }
  else if (!$('#home').hidden) closeHome(true);
}
document.addEventListener('keydown', e => {
  const s = scope(), d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
  if (d && s && !e.target.matches('input')) { e.preventDefault(); move(...d, s); }
  else if (e.key === 'Escape') back();
  else if (e.ctrlKey && e.code === 'Space' && (!s || s.id === 'home' || s.id === 'quick')) { e.preventDefault(); toggleHome(); }
  else if (e.key === 'Tab' && s && (s.id === 'ask' || s.id === 'welcome')) {
    const f = $$('button, input', s), i = f.indexOf(document.activeElement); e.preventDefault(); f[(i + (e.shiftKey ? f.length - 1 : 1)) % f.length].focus();
  }
});
const held = {}; let padOn = false;
function pad() {
  const g = navigator.getGamepads && [...navigator.getGamepads()].find(Boolean);
  if (g) {
    const b = i => g.buttons[i]?.pressed, ax = g.axes[0] || 0, ay = g.axes[1] || 0, now = performance.now();
    const map = { l: [b(14) || ax < -.6, () => move(-1, 0, scope())], r: [b(15) || ax > .6, () => move(1, 0, scope())], u: [b(12) || ay < -.6, () => move(0, -1, scope())], d: [b(13) || ay > .6, () => move(0, 1, scope())], ok: [b(0), () => { const f = document.activeElement; f?.matches('button') && f.click(); }], no: [b(1), back], hm: [b(9) || b(16), () => { const s = scope(); if (!s || s.id === 'home' || s.id === 'quick') toggleHome(); }] };
    for (const k in map) { if (!map[k][0]) held[k] = 0; else if (!held[k] || (k.length === 1 && now > held[k])) { const first = !held[k]; held[k] = now + (first ? 380 : 120); map[k][1](); } }
  }
  if (padOn) requestAnimationFrame(pad);
}
addEventListener('gamepadconnected', () => { toast('Gamepad connected. Press Start for Home.'); if (!padOn) { padOn = true; pad(); } });
addEventListener('gamepaddisconnected', () => { if (![...navigator.getGamepads()].some(Boolean)) padOn = false; });

let lastHover;
document.addEventListener('pointerover', e => { const b = e.target.closest?.('button'); if (b && b !== lastHover) sfx.tick(); lastHover = b; });

// ---------- Start ----------
$('#start').onclick = () => {
  try { ac = new AudioContext(); } catch {}
  sfx.boot(); const b = $('#boot'); b.classList.add('bye');
  if (!S.setup) welcome();
  setTimeout(() => { b.hidden = true; }, 450);
};
apply(); drawDock(); clock(); setInterval(clock, 1000); $('#start').focus();
