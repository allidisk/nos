"use strict";
// Remembers a website's own icon when it is visited, only for websites that have a tile on the home page.
const host = url => { try { return new URL(url).hostname.replace(/^www\./, ""); } catch { return ""; } };
browser.tabs.onUpdated.addListener(async (id, change, tab) => {
  const icon = change.favIconUrl, h = host(tab.url);
  if (tab.incognito || !h || !icon?.startsWith("data:image/") || icon.length > 100000) return;
  const { shown = [], icons = {} } = await browser.storage.local.get(["shown", "icons"]);
  if (!shown.includes(h) || icons[h] === icon) return;
  const kept = Object.fromEntries(Object.entries(icons).filter(([k]) => shown.includes(k)));
  kept[h] = icon;
  await browser.storage.local.set({ icons: kept });
}, { properties: ["favIconUrl"] });
