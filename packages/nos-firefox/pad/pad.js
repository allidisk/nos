// nOS controller navigation for web pages.
// nOS's controller service (nos-padnav) turns the controller into keys while Firefox is in front:
//   F14 F15 F16 F17: up, down, left, right (d-pad or left stick)    F18: A    F19: B
// (The right stick arrives as ordinary arrow keys, which scroll the page; the shoulders as Ctrl+Tab, which switch tabs.)
// This moves a ring between links, buttons and fields by where they are on the page.
(() => {
  if (window.top !== window || window.__nosPad) return;
  window.__nosPad = true;

  const KEYS = { F14: [0, -1], F15: [0, 1], F16: [-1, 0], F17: [1, 0] };
  const PICKABLE = "a[href], button, input:not([type=hidden]), select, textarea, summary, [contenteditable=''], [contenteditable=true], " +
    "[role=button], [role=link], [role=tab], [role=menuitem], [role=checkbox], [role=switch], [role=option], [tabindex]:not([tabindex='-1'])";
  let current = null;

  // The ring, in a shadow root so the page's styles cannot reach it.
  const host = document.createElement("nos-pad-ring");
  const shadow = host.attachShadow({ mode: "closed" });
  const ring = document.createElement("div");
  shadow.append(ring);
  ring.style.cssText = "position:fixed;pointer-events:none;z-index:2147483647;border:4px solid #00b8a3;border-radius:12px;" +
    "box-shadow:0 0 0 2px #ffffff,0 0 0 6px rgba(0,0,0,.18);transition:left .08s,top .08s,width .08s,height .08s;display:none;box-sizing:border-box";
  let shown = false;
  function place() {
    if (!shown) return;
    if (!current || !current.isConnected) { ring.style.display = "none"; return; }
    const r = current.getBoundingClientRect();
    Object.assign(ring.style, { display: "block", left: r.left - 6 + "px", top: r.top - 6 + "px", width: r.width + 12 + "px", height: r.height + 12 + "px" });
    requestAnimationFrame(place);
  }
  function show() {
    if (!host.isConnected) document.documentElement.append(host);
    if (!shown) { shown = true; requestAnimationFrame(place); }
  }
  function hide() { shown = false; ring.style.display = "none"; }
  addEventListener("mousemove", hide, { passive: true });
  addEventListener("mousedown", hide, { passive: true });

  function usable(el) {
    if (el.disabled || el === host) return false;
    const r = el.getBoundingClientRect();
    if (r.width < 2 || r.height < 2) return false;
    const s = getComputedStyle(el);
    return s.visibility !== "hidden" && s.display !== "none" && Number(s.opacity) > 0.05;
  }
  function all() {
    // Leave out anything inside another pickable thing, like a button inside a link.
    return [...document.querySelectorAll(PICKABLE)].filter(el => usable(el) && !el.parentElement?.closest(PICKABLE));
  }
  function onScreen(r) { return r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth; }

  function first() {
    const seen = all().map(el => [el, el.getBoundingClientRect()]).filter(([, r]) => onScreen(r));
    seen.sort((a, b) => (a[1].top - b[1].top) || (a[1].left - b[1].left));
    return seen[0]?.[0] ?? null;
  }

  // The nearest one in that direction: distance along it, plus twice the distance across (0 when they line up).
  function next(dx, dy) {
    const a = current.getBoundingClientRect();
    let best = null, score = Infinity;
    for (const el of all()) {
      if (el === current) continue;
      const b = el.getBoundingClientRect();
      let along, across;
      if (dy) {
        along = dy > 0 ? b.top - a.bottom : a.top - b.bottom;
        across = Math.max(0, b.left - a.right, a.left - b.right);
        if (along < -Math.min(a.height, b.height) / 2) continue;
      } else {
        along = dx > 0 ? b.left - a.right : a.left - b.right;
        across = Math.max(0, b.top - a.bottom, a.top - b.bottom);
        if (along < -Math.min(a.width, b.width) / 2) continue;
      }
      const s = Math.max(0, along) + across * 2;
      if (s < score) { score = s; best = el; }
    }
    return best;
  }

  function pick(el) {
    if (document.activeElement && document.activeElement !== el && typing(document.activeElement)) document.activeElement.blur();
    current = el;
    const r = el.getBoundingClientRect();
    if (r.top < 0 || r.bottom > innerHeight || r.left < 0 || r.right > innerWidth) el.scrollIntoView({ block: "center", inline: "nearest", behavior: "smooth" });
    show();
  }

  function move(dx, dy) {
    if (!current || !current.isConnected || !usable(current) || !shown) {
      const f = first();
      if (f) { pick(f); return; }
    }
    const n = current ? next(dx, dy) : null;
    if (n) pick(n);
    else if (dy) scrollBy({ top: dy * innerHeight * 0.6, behavior: "smooth" });   // nothing that way: read on
  }

  function typing(el) {
    if (el.isContentEditable || el.tagName === "TEXTAREA") return true;
    return el.tagName === "INPUT" && !["button", "submit", "reset", "checkbox", "radio", "range", "color", "file", "image"].includes(el.type);
  }
  function press() {
    if (!current || !current.isConnected || !shown) { move(0, 1); return; }
    const el = current;
    if (typing(el)) {
      el.focus();
      // Opens the nOS on-screen keyboard; what is written there is typed into this field.
      try { browser.runtime.sendMessage({ keyboard: true }).catch(() => {}); } catch (e) {}
    } else if (el.tagName === "SELECT") {
      el.focus();
      try { el.showPicker(); } catch (e) {}
    } else {
      el.focus({ preventScroll: true });
      el.click();
    }
  }
  function back() {
    if (document.fullscreenElement) document.exitFullscreen();
    else if (document.activeElement && typing(document.activeElement)) document.activeElement.blur();
    else history.back();
  }

  addEventListener("keydown", e => {
    const dir = KEYS[e.code];
    if (dir) move(...dir);
    else if (e.code === "F18") { if (!e.repeat) press(); }
    else if (e.code === "F19") { if (!e.repeat) back(); }
    else return;
    e.preventDefault();
    e.stopImmediatePropagation();
  }, true);
  addEventListener("keyup", e => {
    if (KEYS[e.code] || e.code === "F18" || e.code === "F19") { e.preventDefault(); e.stopImmediatePropagation(); }
  }, true);
})();
