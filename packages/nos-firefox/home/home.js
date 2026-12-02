"use strict";
// The nOS home and new tab page. Nothing here talks to the network; icons come from Firefox's own history.

const $ = id => document.getElementById(id);
const style = getComputedStyle(document.documentElement);
function setting(name, fallback) {
  const raw = style.getPropertyValue("--nos-" + name).trim();
  if (!raw) return fallback;
  try { return raw.startsWith('"') ? JSON.parse(raw) : Number(raw); } catch { return fallback; }
}
if (setting("motion", 1) === 0) document.documentElement.classList.add("still");

// Clock and greeting
function tick() {
  const now = new Date(), h = now.getHours();
  $("clock").textContent = now.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
  $("date").textContent = now.toLocaleDateString([], { weekday: "long", month: "long", day: "numeric" });
  $("hello").textContent = (h < 5 ? "Up late, " : h < 12 ? "Good morning, " : h < 18 ? "Good afternoon, " : "Good evening, ") + setting("name", "Player");
}
tick();
setInterval(tick, 1000);

// The same faces as the rest of nOS (Nos.Core Avatar.qml)
const SKINS = ["#ffc833", "#5fd0c0", "#ff9a7a", "#a98bff", "#8fd15b", "#7db8ff"];
const PEN = 'fill="none" stroke="#26282e" stroke-width="5" stroke-linecap="round"';
const BODIES = [
  '<circle cx="50" cy="50" r="46"/>',
  '<rect x="6" y="6" width="88" height="88" rx="30"/>',
  '<path d="M50 3c15 20 43 33 43 56a43 38 0 0 1-86 0C7 36 35 23 50 3z"/>',
  '<circle cx="50" cy="24" r="21"/><circle cx="24" cy="46" r="21"/><circle cx="76" cy="46" r="21"/><circle cx="34" cy="75" r="21"/><circle cx="66" cy="75" r="21"/><circle cx="50" cy="52" r="26"/>'];
const FACES = [
  `<circle cx="36" cy="50" r="6"/><circle cx="64" cy="50" r="6"/><path d="M38 66q12 11 24 0" ${PEN}/>`,
  `<path d="M28 52q8-11 16 0M56 52q8-11 16 0M42 67h16" ${PEN}/>`,
  '<circle cx="36" cy="50" r="10" fill="#fff"/><circle cx="64" cy="50" r="10" fill="#fff"/><circle cx="38" cy="51" r="5"/><circle cx="62" cy="51" r="5"/><circle cx="50" cy="70" r="5"/>',
  `<rect x="26" y="43" width="22" height="13" rx="6"/><rect x="52" y="43" width="22" height="13" rx="6"/><rect x="44" y="46" width="12" height="4"/><path d="M42 68q10 5 18-3" ${PEN}/>`];
function svg(text) { return new DOMParser().parseFromString(`<svg xmlns="http://www.w3.org/2000/svg" ${text}</svg>`, "image/svg+xml").documentElement; }
const pick = (list, name) => list[setting(name, 0)] ?? list[0];
$("face").append(svg(`viewBox="0 0 100 100"><g fill="${pick(SKINS, "skin")}">${pick(BODIES, "shape")}</g><g fill="#26282e">${pick(FACES, "face")}</g>`));

// Addresses
function address(text) {
  let t = text.trim();
  if (!t) return null;
  if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(t)) {
    if (/\s/.test(t) || !/^(localhost|[^/?#:]+\.[a-z0-9-]{2,}|\d+(\.\d+){3})(:\d+)?([/?#]|$)/i.test(t)) return null;
    t = (/^(localhost|\d+(\.\d+){3})/i.test(t) ? "http://" : "https://") + t;
  }
  try { const u = new URL(t); return u.protocol === "http:" || u.protocol === "https:" ? u.href : null; } catch { return null; }
}
const host = url => { try { return new URL(url).hostname.replace(/^www\./, ""); } catch { return ""; } };
function nice(url) { const h = host(url).split("."); const n = h.length > 1 ? h[h.length - 2] : h[0]; return n ? n[0].toUpperCase() + n.slice(1) : "Website"; }

$("find").addEventListener("submit", e => {
  e.preventDefault();
  const text = $("box").value.trim(), url = address(text);
  if (url) location.href = url;
  else if (text) browser.search.query({ text, disposition: "CURRENT_TAB" });
});

// Tiles. Until someone changes them they follow the most visited sites; after that the list is theirs.
const COLORS = ["#ffd25e", "#6fd3c5", "#ffa9bd", "#a9c8ff", "#c9ced8", "#b9e28a", "#cbb8ff", "#ffbf9b"];
const MOST = 24;
const STARTERS = ["YouTube", "https://www.youtube.com/", "Wikipedia", "https://www.wikipedia.org/", "Reddit", "https://www.reddit.com/", "GitHub", "https://github.com/", "Archive", "https://archive.org/", "Arch Wiki", "https://wiki.archlinux.org/"];
let sites = [], icons = {}, mine = false;
const hash = s => { let n = 7; for (const c of s) n = (n * 31 + c.charCodeAt(0)) >>> 0; return n; };

async function load() {
  const { sites: kept, icons: seenIcons = {} } = await browser.storage.local.get(["sites", "icons"]);
  let top = [];
  try { top = await browser.topSites.get({ includeFavicon: true, limit: 24 }); } catch { top = []; }
  icons = { ...seenIcons };
  for (const t of top) if (t.favicon?.startsWith("data:image/")) icons[host(t.url)] ??= t.favicon;
  mine = Array.isArray(kept);
  if (mine) sites = kept.filter(s => address(s.url ?? ""));
  else {
    const seen = new Set();
    sites = top.filter(t => address(t.url) && !seen.has(host(t.url)) && seen.add(host(t.url))).slice(0, 8).map(t => ({ url: t.url, name: nice(t.url) }));
    for (let i = 0; i < STARTERS.length && sites.length < 8; i += 2) if (!seen.has(host(STARTERS[i + 1]))) sites.push({ name: STARTERS[i], url: STARTERS[i + 1] });
  }
  draw();
  remember();
}
function remember() { return browser.storage.local.set({ shown: sites.map(s => host(s.url)) }); }
async function save() { await browser.storage.local.set({ sites }); await remember(); mine = true; draw(); }

function colors() {
  // Steady per site, but never the same as the two before it (above and to the left).
  const used = [];
  return sites.map(s => { let c = hash(host(s.url)) % COLORS.length; while (used.slice(-2).includes(c)) c = (c + 1) % COLORS.length; used.push(c); return COLORS[c]; });
}
function draw() {
  const box = $("tiles"), tint = colors();
  box.replaceChildren();
  sites.forEach((s, i) => {
    const a = document.createElement("a");
    a.className = i < 2 ? "tile wide" : "tile";
    a.href = s.url;
    a.draggable = true;
    a.style.setProperty("--tile", tint[i]);
    const name = document.createElement("span");
    name.className = "name";
    name.textContent = s.name;
    const mark = document.createElement("span");
    mark.className = "mark";
    const icon = icons[host(s.url)];
    if (icon) { const img = document.createElement("img"); img.src = icon; img.alt = ""; img.draggable = false; mark.append(img); }
    else mark.textContent = [...s.name][0]?.toUpperCase() ?? "?";
    const pen = document.createElement("button");
    pen.className = "pen";
    pen.type = "button";
    pen.title = "Change";
    pen.setAttribute("aria-label", "Change " + s.name);
    pen.tabIndex = -1;
    pen.append(svg('viewBox="0 0 24 24"><path d="M4 20l1-5L16 4l4 4L9 19z"/>'));
    pen.addEventListener("click", e => { e.preventDefault(); e.stopPropagation(); edit(i); });
    a.append(name, mark, pen);
    a.addEventListener("contextmenu", e => { if (e.shiftKey) return; e.preventDefault(); edit(i); });
    a.addEventListener("focus", () => $("hint").textContent = host(s.url) + ": Enter to open, E to change");
    a.addEventListener("dragstart", e => { e.dataTransfer.setData("text/x-nos-tile", String(i)); e.dataTransfer.effectAllowed = "move"; });
    a.addEventListener("dragover", e => { if (e.dataTransfer.types.includes("text/x-nos-tile")) { e.preventDefault(); a.classList.add("over"); } });
    a.addEventListener("dragleave", () => a.classList.remove("over"));
    a.addEventListener("drop", e => {
      const from = Number(e.dataTransfer.getData("text/x-nos-tile") || "-1");
      e.preventDefault();
      a.classList.remove("over");
      if (from < 0 || from === i || !sites[from]) return;
      sites.splice(i, 0, sites.splice(from, 1)[0]);
      save();
    });
    box.append(a);
  });
  if (sites.length < MOST) {
    const add = document.createElement("button");
    add.className = "tile add";
    add.type = "button";
    add.setAttribute("aria-label", "Add a website");
    add.append(svg('viewBox="0 0 24 24"><path d="M12 5v14M5 12h14"/>'));
    add.addEventListener("click", () => edit(-1));
    add.addEventListener("mouseenter", () => $("hint").textContent = "Add a website");
    add.addEventListener("focus", () => $("hint").textContent = "Add a website");
    box.append(add);
  }
}
$("tiles").addEventListener("mouseleave", () => $("hint").textContent = "");
$("tiles").addEventListener("wheel", e => { if (e.deltaY && !e.shiftKey) { $("tiles").scrollLeft += e.deltaY; e.preventDefault(); } }, { passive: false });

// Changing a tile
let editing = -1;
function edit(i) {
  editing = i;
  $("what").textContent = i < 0 ? "Add a website" : "Change this tile";
  $("name").value = i < 0 ? "" : sites[i].name;
  $("url").value = i < 0 ? "" : sites[i].url;
  $("drop").hidden = i < 0;
  $("oops").textContent = "";
  $("edit").showModal();
  (i < 0 ? $("url") : $("name")).focus();
}
$("cancel").addEventListener("click", () => $("edit").close());
$("drop").addEventListener("click", () => { sites.splice(editing, 1); $("edit").close(); save(); });
$("card").addEventListener("submit", e => {
  e.preventDefault();
  const url = address($("url").value);
  if (!url) { $("oops").textContent = "That does not look like a website. Try something like example.com"; $("url").focus(); return; }
  const s = { url, name: $("name").value.trim() || nice(url) };
  if (editing < 0) sites.push(s); else sites[editing] = s;
  $("edit").close();
  save();
});

// Arrow keys move between tiles; typing anywhere starts a search.
function move(dx, dy) {
  const cur = document.activeElement, c = cur.getBoundingClientRect();
  let best = null, score = Infinity;
  for (const t of document.querySelectorAll(".tile")) {
    if (t === cur) continue;
    const r = t.getBoundingClientRect(), ex = (r.left + r.right - c.left - c.right) / 2, ey = (r.top + r.bottom - c.top - c.bottom) / 2;
    const along = ex * dx + ey * dy, side = Math.abs(ex * dy) + Math.abs(ey * dx);
    if (along > 4 && along + side * 2 < score) { score = along + side * 2; best = t; }
  }
  if (best) best.focus(); else if (dy < 0) $("box").focus();
}
document.addEventListener("keydown", e => {
  if ($("edit").open || e.ctrlKey || e.altKey || e.metaKey) return;
  const here = document.activeElement;
  if (here === $("box")) {
    if (e.key === "ArrowDown") { e.preventDefault(); document.querySelector(".tile")?.focus(); }
    return;
  }
  const way = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
  if (way) {
    e.preventDefault();
    if (here.classList?.contains("tile")) move(...way); else document.querySelector(".tile")?.focus();
  } else if (here.matches?.("a.tile") && e.key.toLowerCase() === "e") {
    e.preventDefault();
    edit([...document.querySelectorAll("a.tile")].indexOf(here));
  } else if (e.key.length === 1 && e.key !== " " && here === document.body) $("box").focus();
});
load();
