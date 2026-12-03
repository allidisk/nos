// nOS starting points. Every one can be changed in Firefox.
pref("browser.tabs.inTitlebar", 0);                       // use the nOS window frame
pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);

// No ads in the address bar (the new tab page is set up in firefox-style)
pref("browser.urlbar.suggest.quicksuggest.sponsored", false);
pref("browser.urlbar.suggest.quicksuggest.nonsponsored", false);
pref("browser.toolbars.bookmarks.visibility", "never");

// Privacy
pref("privacy.globalprivacycontrol.enabled", true);

// Follow the system
pref("layout.css.prefers-color-scheme.content-override", 2);
pref("widget.use-xdg-desktop-portal.file-picker", 1);
pref("media.ffmpeg.vaapi.enabled", true);

// The nOS home page (an ordinary add-on: turn it off under Add-ons to get Firefox's page back)
pref("extensions.startupScanScopes", 4);                  // find it in existing profiles too
pref("extensions.installedDistroAddon.home@nos.invalid", true);

// nOS Controller: moving around web pages with a controller (also an ordinary add-on)
pref("extensions.installedDistroAddon.pad@nos.invalid", true);
