// Asks nOS to open its on-screen keyboard (through a small helper, /usr/lib/nos/firefox-keyboard) when a text field is pressed with A.
browser.runtime.onMessage.addListener(m => {
  if (m && m.keyboard) return browser.runtime.sendNativeMessage("org.nos.keyboard", { open: true }).catch(() => {});
});
