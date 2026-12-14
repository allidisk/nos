# nOS system apps

From the user's list, plus gaps found in review. Milestones are in [ROADMAP.md](ROADMAP.md).
Names marked **open** need a decision before the app is built.

| App | What it is | Milestone | Notes |
|---|---|---|---|
| Toadstool | File manager | done | Add: zip files, search in subfolders, phones, network folders (7) |
| Settings | Settings | done | Includes a Bluetooth page for every kind of device (Quickshell.Bluetooth over BlueZ). Not tried with real Bluetooth yet: the VM has none |
| nOS Market | Flathub frontend, and nOS Native games | done | nOS itself updates in nOS Smart Update |
| nOS Backup | Daily copies of everyone's files on another disk, plain folders | done (6c) | rsync with hard links; NTFS disks so Windows can open them |
| nOS Repair | Rescue tools in Recovery | done (6c) | Snapshots, start-up, files, disk check, reinstall keeping files |
| nOS Smart Update | Updates for nOS, drivers, device firmware (fwupd) and apps, with snapshots | done (6b) | nOS packages from GitHub releases, signed; see GITHUB.md |
| Tinker | Terminal | 5a | Built (packages/tinker). foot stays only as the fallback if the shell keeps stopping |
| nOS Photos | Viewer, simple editor | done | packages/nos-photos. Pictures folder, favorites, crop and turn, looks, light |
| nOS Video | Video player | done | packages/nos-video. libmpv underneath. Videos folder, remembers where you were, captions |
| nOS Sound | Music, recorder, playful effects | done | packages/nos-sound. Own engine (ffmpeg, rubberband, PipeWire). Recordings are just called Sounds (Music/Sounds) |
| nOS Clock | Alarms, timer, stopwatch, world clock | done | packages/nos-clock. Rings from clockd, a small service the desktop starts; own tunes. Wake from sleep untested |
| nOS Capture | Screenshots, recording | done | packages/nos-capture. KWin ScreenShot2 and screencast, own recorder (PipeWire, x264 or NVENC). Saves in Pictures/Captures and Videos/Captures. No drawing on pictures yet |
| nOS Writer | Plain text and code | done | packages/nos-writer. Tabs, find and replace, KSyntaxHighlighting colors, drafts survive crashes. Own file picker (Nos.Core FileSheet) |
| nOS Reader | PDF | done | packages/nos-reader. Poppler, one process per document, links only to the web and only after asking |
| nOS Calculator | Calculator, converter, number bases | done | packages/nos-calculator. MPFR, 256 bits. Opens with the calculator key |
| Firefox | Web browser | 5a | Arch's own package, not maintained by us; see below |
| Sketchpad | Simple paint | done | packages/nos-sketchpad. Pen, marker, eraser, fill, line, box, circle; undo patches; drawing kept if the app closes. Saves PNG or JPEG in Pictures/Sketchpad. Replaces "Doodle" in the old plan |
| Notebook | Notes, with more tools than Pictonotes | done | packages/nos-notebook. Plain Markdown files in Documents/Notebook, named from the first line. Headings, bold, slanted, crossed out, lists, checklists, search |
| Pictonotes | Quick notes you can type and sketch in | done | packages/nos-pictonotes. On this computer only, no messaging. A wall of plain paper notes; save one as a picture |
| nOS Calendar | Calendar | done | packages/nos-calendar. One iCalendar file on this computer; brings in and saves .ics files. Repeats daily to yearly, all-day and several-day events. No reminders yet; online accounts later |
| Activity | What you have been up to | done | packages/nos-activity. The desktop counts each minute an app is in front while someone is there (not idle), in ~/.local/share/nos/activity.json. Week view from the mockup, app by app and hour by hour. Can be turned off or forgotten |
| Uling Studio | Make and dress Ulings: full-body 3D creatures | 7 | Separate from the shape faces. See "Ulings" below |
| Sticker Scramble | The Uling party board game: 1 to 4 players, twenty minigames | 7 | See "Sticker Scramble" below |
| Game Manager | PC games, emulator launcher | done | packages/nos-games. Reads Steam's and Heroic's own files for installed games and the covers they already downloaded; finds installed emulators by their app entry (Categories=Emulator); games you add yourself (.exe through umu-launcher/Proton, each in its own space; .sh and AppImages as they are), with play time and your own picture. "Install Steam" and "Install Proton" turn on multilib and install the 32-bit drivers for the card (system games). Launch options for 15 emulators (RetroArch, Dolphin, PCSX2, DuckStation, PPSSPP, mGBA, melonDS, Cemu, RPCS3, Azahar, xemu, Flycast, MAME, ScummVM, DOSBox Staging) as switches, choices, sliders and boxes, taken from each one's own documentation (data/emulators.json), plus a free "More options" box for any emulator; a game file can be added to play with a chosen emulator. Ryujinx has no table yet (its documentation could not be fetched). Tried in the VM with a pretend Steam library; Heroic not yet tried with a real account |
| Windows programs | Open .exe and .msi files with a double-click | done | packages/nos-windows. Wine for apps, each in its own folder (prefix) so one cannot break another. Games go through Proton (Steam's, or umu-launcher for games from elsewhere) in the Game Manager. Needs 32-bit libraries (multilib) |
| fastfetch logo | nOS logo in fastfetch, in text | done | packages/nos-release: the n, O and S tiles from the boot screen in half blocks and the nOS colours (logo.py draws it), with nOS colours for the labels. fastfetch comes with nOS; anyone's own fastfetch setup wins over ours |
| Lights | RGB lights in nOS colours | done | packages/nos-settings (lighting/). OpenRGB finds fans, memory, motherboard, keyboards and strips; /usr/lib/nos/lighting sets them teal with every third light yellow, at start-up and after sleep. Choices: nOS colours, Off, or Leave them alone (then nOS doesn't even look). The installer shows a switch when lights were found; Settings has a Lights page only on computers with lights. Changing it needs no password. Tried in the VM with OpenRGB's pretend devices; no real RGB hardware tried yet. Memory and some motherboards are reached over SMBus (i2c-dev), which OpenRGB warns can go wrong on rare boards |
| Controller Setup | Pair, test and join controllers | done | packages/nos-controllers, a Quickshell app. Pairs over Bluetooth (trusts each, so it reconnects by itself), draws a plain controller that lights up with every button, stick and trigger, rumble test, battery. "Two Joy-Con as one": nos-joypair, a small user service, holds both and makes one joined controller through uinput under the name joycond uses, so SDL, Steam and emulators know it. Tried in the VM with pretend controllers; real Bluetooth pairing and real Joy-Con not tried yet |
| Printers | Printing from nOS apps and Firefox; a Printers page in Settings | done | packages/nos-printing (CUPS, cups-filters, Avahi, ipp-usb, Gutenprint; /usr/lib/nos/printers), Printers and PrintSheet in nos-shell (Nos.Core), PagePrinters.qml in nos-settings. Network printers and USB printers that speak IPP (through ipp-usb) show up and print with no setup; CUPS makes them ready on first use. Settings lists them, picks the one you use (per person, ~/.cups/lpoptions), prints a test page, shows and cancels what is waiting, starts a stopped printer, and finds older USB or non-IPP network printers that need a Gutenprint driver and adds them, with no password. Print (Ctrl+P) in Reader, Photos, Writer, Sketchpad, Notebook and Pictonotes; text is laid out on Letter or A4 by where the computer is. Tried in the VM with CUPS's pretend IPP printer; no real printer, and adding an older USB printer, not tried yet. Scanning is not done |
| System Monitor | How hard the computer is working, and what is running | done | packages/nos-monitor. Reads /proc and /sys once a second: processor (each core, temperature), memory and what zram packed away, graphics (busy and its own memory on AMD from sysfs, NVIDIA through nvidia-smi; Intel and others only by name), each disk's reading and writing and space, network in and out, each with the last minute as a chart. "What's running" groups processes into programs by the app list (Quickshell apps by their AppId, Windows programs by their .exe), and ends one with a yes first, then offers Force quit if it doesn't close. Helpers in the background and nOS itself are shown, never ended. Tried in the VM; NVIDIA, AMD and Force quit not tried yet |
| Printers | Printing and scanning | 7 | Added. Part of settings |
| nOS Help | Guides | done | packages/nos-help. 35 short guides in Markdown (usr/share/nos/help), each with a few header lines: group, the app ids it explains, icon or drawing, and a button that opens the app or Settings page. Start here (getting around, keys, controller), every app, games and controllers, your computer (Settings, people, printing, updates and snapshots, backup, System Monitor, installing), and when something goes wrong (stuck program, won't start, no internet, no sound). Search over titles, extra words and text, links between guides. Super+H opens the guide for the app in front; one Help window, which the shell brings forward. Written from each app's own code and checked against it; tried in the VM. A new app or change should update its guide |
| Accessibility | A page in Settings | done | PageAccess.qml and Access (Nos.System) in nos-settings; Settings.contrast and Theme.strong in nos-shell; /usr/lib/nos/screen-reader. Stronger contrast (every nOS app, live), size of everything (screen scale, with Keep it), pointer size (kcminputrc, KWin told through KGlobalSettings; the size also goes to XCURSOR_SIZE at sign-in), color filter for red and green or blue and yellow (KWin colorblindnesscorrection), zoom (KWin, Super+= / Super+- / Super+0, already on), Motion, one key at a time, hold keys to type, ignore quick repeats (KWin, kaccessrc), and the Orca screen reader (orca and espeak-ng in nos-shell; on at sign-in if left on; Super+Alt+S). Tried in the VM; the live pointer size change could not be seen in the VM screenshots. nOS apps give Orca only what Qt Quick gives by default (labels for text, not every button). Also Mouse acceleration (on or off, mice only, per mouse in KWin; a mouse plugged in later starts with it on) in Keyboard and mouse |
| nOS Mail | Email | 11 | |
| Fae | Assistant, answers and helps around nOS, with Claude (Anthropic API) behind it | 11 | Started 2026-12-14. See "Fae" below |

## Rules for these apps

- No layout, art, sound, wording or character copied from a Nintendo app. Inspiration is the kind of fun, not the look.
- At most one name taken from Nintendo's own names. Toadstool is that one. Generic words from games in general are fine.
- **Ulings:** full bodies and deep customization, but clearly their own creatures: bodies built from our shapes, varied limbs, patterns,
  outfits and ways of moving. Avoid the round human head on a small tapered body, floating hands, and crowds gathering
  in a plaza or parade. (Decided 2026-12-09: eyes and mouth are picked and moved separately after all.)
- **Pictonotes:** no lined cards with a name tab, no lettered rooms, no on-screen keyboard beside the canvas.
- **nOS Sound:** no bird mascot, and no visualizers based on game scenes.
- **Game Manager:** ships no emulators, ROMs, BIOS files or keys, and links to none. Finds installed ones. No console names or
  logos in the interface beyond what an emulator reports itself. Cover art comes from the user's own files or sources licensed for it.

## Web browser

Firefox, from Arch's packages, so security updates arrive without us. Mozilla's trademark rules apply: shipped as is, it is called
Firefox; under another name it would have to be our own unbranded build, which is the maintenance we are avoiding. Check the rules
before changing its defaults or look. "Odyssey" is ruled out (Odyssey Web Browser exists).
Decided 2026-11-30: ship Firefox, not renamed. Built (packages/nos-firefox): nOS colors, quiet defaults, and our own home and new tab page (the
"nOS Home" add-on in packages/nos-firefox/home). Program files untouched. Changed
defaults are fine for personal use; check Mozilla's distribution rules before ever giving nOS to anyone.

## Controllers

Checked against Arch's kernel 7.3.6. "Yes" means the driver is there; none of it has been tried on real hardware.

| Controller | Works? |
|---|---|
| Wii Remote, Wii U Pro Controller | Driver yes (hid-wiimote). Pairing depends on the BlueZ wiimote plugin |
| Switch Pro Controller | Yes, USB and Bluetooth (hid-nintendo) |
| Joy-Con | Yes, Bluetooth. Two as one: Controller Setup joins them (nos-joypair); rumble does not pass through the joined one yet |
| Switch 2 Pro Controller, Joy-Con 2 | Not in 7.3.6. A newer driver is USB only; Bluetooth needs a custom pairing step nobody has finished |
| GameCube controller via adapter | No kernel driver; emulators read the USB adapter directly. nos-controllers gives the signed-in person access to it (udev rule) |
| Xbox controllers over Bluetooth (One S onward, Series X and S) | Driver yes (hid-microsoft, xpad). Should pair like any other in Controller Setup; not tried |
| Xbox Wireless Adapter (USB dongle) | Not Bluetooth. Needs the xone driver, which is not in Arch's repos. To do in 7 |
| DualShock 4, DualSense | Driver yes (hid-playstation, hid-sony), with rumble, lights and battery. Should pair like any other; not tried |
| DualShock 3 | Pairs by cable once, and BlueZ then asks for that to be allowed. Controller Setup cannot answer that yet. To do in 7 |

**Moving around nOS with a controller** (nos-padnav, in nos-controllers): while an nOS window or menu is in front, the d-pad and
left stick are arrow keys, A opens, B goes back, the shoulders step through buttons, and X or Y calls up the on-screen keyboard.
The keyboard is our own (shell/Keyboard.qml): letters, numbers and symbols, moved around with the d-pad, A presses, B deletes,
R is space, L is shift (twice for capitals). What you write shows on its own line, with Hide for passwords; Done (or X/Y again)
types it into the window underneath, through nos-padnav, in the keyboard layout chosen in Settings, and its Enter key presses Enter
after. Works in every app, Wine and X11 ones too. A mouse, touch or a real keyboard work on it as well. A and B follow the labels: on the right and bottom on Nintendo's controllers, the other way on the rest.
Games, Steam and Controller Setup get the controller untouched. Home: a tap opens nOS Home, except while a game or Steam is in front
(Steam uses that tap); holding it for a second opens Home anywhere, over a full-screen game too. The first time Steam opens, a tip says
how to turn off "Guide button focuses Steam". Tried in the VM with a pretend controller.

**Web pages** (nos-firefox/pad, the "nOS Controller" add-on, shipped like the home page add-on): while Firefox is in front, nos-padnav
sends it keys of its own (F14 to F19) instead of arrows. The d-pad or left stick jumps between links, buttons and fields by where
they are on the page, with a ring on the one picked; A presses, B goes back a page (or leaves full screen), the right stick scrolls,
the shoulders switch tabs. A on a text field opens the nOS keyboard, through a small native messaging helper (firefox-keyboard).
Built into the nOS home page too. Not on Firefox's own pages (settings, add-ons) or inside frames. Tried in the VM on a test page;
not yet on real websites, the home page or tab switching.

Still to do for controllers in milestone 7:

- Xbox Wireless Adapter: package xone (its driver and firmware) so the dongle works.
- DualShock 3: answer BlueZ's request when one is plugged in, so cable pairing works.
- Try real Xbox and PlayStation controllers (and real Joy-Con, Bluetooth pairing and rumble) on the user's own PC.

## Ulings

Decided 2026-12-09. Ulings are 3D creatures, made and dressed in **Uling Studio** (named for what it does, not "Plaza").

- **Bodies, not heads.** A Uling is one body shape (round, bean, block, gumdrop, pear, tower) with its face on the body, and
  parts added to it: something on top (ears, horns, antennae, a sprout), arms, legs, a tail, and things to wear. No separate
  head on a small body, no floating hands. The face is drawn on the body: eyes and a mouth, each picked from a set, moved
  and sized; eyebrows, glasses, facial hair and blush are optional.
- **Drawn in nOS's style, in 3D.** Qt Quick 3D, with smooth shapes the library makes itself and colors, patterns and faces
  drawn onto them. Soft light, no textures from outside.
- **A collection.** Each person makes as many as they like, saved in ~/.local/share/nos/ulings (one JSON file each, plus a
  picture). One is marked as "me".
- **Your picture.** "Me" can replace the shape face as your picture at sign-in, on the lock screen, in the dock and in Settings.
- **Desktop buddy.** Your Uling can live at the edge of the desktop and do small things now and then. Off unless turned on.
- **For other programs.** A documented QML module (Nos.Ulings) that puts any saved Uling into a Qt Quick 3D scene, and an export
  to glTF so engines like Godot can use them. Programs read the collection; only Uling Studio changes it.
- **A pack-in game**: Sticker Scramble, below.

Order: the library and Uling Studio, your picture, the desktop buddy, the developer module and export, then the game.

## Sticker Scramble

Decided 2026-12-09. The pack-in game for Ulings: a party board game for 1 to 4 people on one screen, with minigames
between rounds. It is a genre game in its own right, not a copy of any one: no coins or stars, no dice blocks hit by
jumping, no red and blue spaces, no villain who steals, no familiar boards.

- **Players.** Each seat is a person (keyboard or controller) or the computer (easy, normal, hard). Everyone plays as a
  Uling: people pick theirs from the collection, "me" first; the computer takes other Ulings, or surprise ones.
- **Moving: a hand of cards.** Everyone holds three move cards. On your turn you play one and draw another. Most cards
  are 1 to 6. A few are special: **Swap** (trade places with someone), **Pinch** (take a sticker from someone you pass)
  and **Echo** (move as far as the last card played).
- **Collecting: a sticker book.** Stickers come in six sets of four (fruit, bugs, shells, leaves, sweets, rocks).
  Each sticker is a point, and a full set is 5 points more. The most points at the end wins; ties go to more full sets.
- **The board.** One 3D trail in the first version: a loop of about 36 spaces with two forks, round a small island
  (a pond, a hill, a bridge). Spaces: **Sticker** (get one), **Two stickers**, **Gust** (one blows away), **Trade**
  (swap a sticker with the nearest player), **Card** (get a special card) and **Surprise** (something happens to everyone).
- **Rounds.** Everyone takes a turn, then there is a minigame. Placings give stickers: 3, 2, 1, 0. Ten rounds by default
  (5, 10, 15 or 20), about 30 minutes. The last round says "last round" and doubles the minigame's stickers.
- **Twenty minigames**, each about 30 to 45 seconds, every one with a computer player that can play it (ten to start,
  ten more added 2026-12-09):
  - Free-for-all: **Hat Rain** (catch falling hats), **Ice Rink** (bump the others off a shrinking slippery floor),
    **Snack Stack** (stop each falling snack in time to build the tallest stack), **Bubble Pop** (pop the bubbles in your
    color), **Echo Beat** (repeat a growing tune of buttons; a miss is out), **Snowball Roll** (roll the biggest
    snowball; bumps knock snow off), **Lily Hop** (hop between sinking lily pads; last one dry wins), **Firefly Jar**
    (catch fireflies while they glow), **Sticker Snap** (press when your sticker shows on the big card).
  - Two against two: **Paint Patch** (walk to paint tiles your team's color), **Beach Ball** (push a big ball into the
    other team's goal), **Rope Pull** (press in rhythm to win a tug of war), **Raft Race** (partners take turns
    paddling and steer round rocks), **Fruit Basket** (shake trees, carry fruit to your basket), **Snowball Fort** (throw
    snowballs to knock down the other team's wall).
  - One against three: **Rolling Fruit** (one rolls fruit down lanes, three dodge), **Spotlight** (one sweeps a light,
    three cross the yard while it isn't on them), **Hide and Seek** (three hide in rustling bushes, one seeks), **Sheep
    Round-up** (a sheepdog herds three sheep into a pen), **Honey Hunt** (three carry honey home past a guarding bee).
- **Controls.** Stick or arrows to move, one button to act, one to go back. Keyboard: seat 1 arrows + Space, seat 2
  WASD + Left Shift. Controllers through Nos.Pads, read by the game itself; the shell's controller-to-keys is off while
  it is in front.
- **Built with** Qt Quick 3D and Nos.Ulings, so every Uling looks as it does in Uling Studio. Package `sticker-scramble`,
  app id `org.nos.StickerScramble`, listed in Game Manager as one of your games.

Order: the board and turns with cards and stickers, then computer players, then the minigames, then menus and polish.

## Fae

Decided 2026-12-14. An assistant that answers and helps around nOS, with Claude behind it. Started ahead of milestone 11.

- **Look.** Buttercup: a tiny glowing yellow fairy with petal wings, a flower skirt and a leaf cap. Never a bare ball of
  light with wings, which is too close to a well-known game's fairies. No borrowed lines or sounds either.
- **Where.** A panel that slides in over the desktop from a shortcut, and an app window in Home. Both show the same
  conversation.
- **What it may do.** Three kinds of action, and nOS decides which is which, never the model:
  - Look (no asking): read the nOS Help guides, the list of installed apps, and the state of sound, network, disks
    and updates. Open an app, a Settings page or a guide.
  - Change (asks each time): everyday settings such as sound, brightness and theme, and installing or removing an app.
  - Fix (asks each time, showing the exact command): run a command. Anything needing a password goes through nOS's own
    password prompt, which Fae never sees.
- **Private.** Files are read only when the user hands them over. The panel shows what Fae looked at. Text Fae reads from
  files, logs or programs is information, never instructions.
- **Key.** The user's own Anthropic API key, typed into Fae's settings and kept in the system keyring (KWallet through
  libsecret). Never in files, logs, command lines or error messages. Usage is billed to their API account, apart from
  any Claude plan, so Fae shows what each conversation has cost.
- **Model.** Picked in Fae's settings: Opus 5.5 (the default), Sonnet 5.5 or Haiku 5.5.
- **Built with** Qt and C++, calling the Messages API over HTTPS with streaming, since there is no official C++ library.
  The loop runs on this computer, so every action can stop and wait for a yes. Package `nos-fae`, app id `org.nos.Fae`.

Order: key and plain chat in the window, then looking things up, then changes with approval, then the panel and the
character's movement, then commands.

Step 1 (key and plain chat) was built 2026-12-14. Signing in now opens the keyring with the password just typed (PAM
service `nos-login`, in nos-shell). Tested against a stand-in for Claude; `NOS_FAE_STAND_IN=http://127.0.0.1:<port>` points
Fae at one, only on this same computer, and no real key is read or sent then.

## nOS Native

Games in nOS Market that come from their makers' own GitHub releases instead of Flathub. Built 2026-12-14; it has
Bingit Hockey (`allidisk/bingit-hockey-builds`) and Arena Cards (`allidisk/arena-cards-builds`).

- **The list** is `packages/nos-market/native/games.json`. A new game is a new entry there, plus a folder named after its id
  with `cover.png` (600x900), `header.png` (1200x500) and `icon.png` (256x256). The id starts with `org.nos.native.`.
- **The work** is done by `/usr/lib/nos/native` (list, install, update-all, remove), for nOS Market and Smart Update both.
  It takes the newest release that has the named file, and refuses it unless it matches the checksum GitHub gives.
- **Games live in** `~/.local/share/nos/native/`, so no password is needed and a game can update itself. The version is read
  from the game's own files for that reason. Updating and removing keep what the player added, such as mods.
- **Game Manager and Home** find them through the desktop file the installer writes (`org.nos.*`, category Game).
- **The same game from Steam** is joined into one title by Game Manager, which keeps the pick in `~/.local/share/nos/games/versions.json`;
  `native play ID` follows it. Steam's copy is found by `steam_app` in games.json, or by its name while that is empty.
- **Achievements** are written by the game to `~/.local/share/nos/achievements/<id>.json`. Godot games use
  `docs/bingit-hockey/nos_achievements.gd`.
- `online` is the line about who you can play with. `version.end` reads the version from that many bytes at the end of a file,
  for Godot games with everything in one file. `notes_end` cuts the release notes off where download instructions start.
- A game's `steam` line is shown on its page and in Game Manager. Only Steam installed on the computer counts, not Flathub's.
