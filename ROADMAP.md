# nOS roadmap

A desktop Linux distribution that asks: what if a toy-maker's design philosophy shaped a whole desktop?

## Who it is for

One person, on their own PC (decided 2026-11-30). A public release is unlikely but not ruled out, so nothing here should make one
impossible: keep sources and licenses recorded, keep secrets and personal details out of the project, keep names easy to change.

The target machine: Intel i5-12600K, RTX 3060, 32 GB memory, Intel AX211 Wi-Fi and Bluetooth, Realtek 2.5 Gb network, 2560x1440,
Windows on the same PC. That machine is tested first and properly; everything else is a bonus.

## Ground rules

- nOS is an independent fan-spirited project. It never claims or implies any link to Nintendo.
- No Nintendo code, firmware, fonts, icons, sounds, music, characters, logos or product names ship in nOS.
- Toadstool (the file manager) uses a plain folder icon. No mushrooms, spots, faces or character references anywhere near it.
- Everything visible or audible is original or openly licensed, and its source and license are recorded.
- Updates: security fixes come straight from Arch. nOS packages are built on this PC; no public server.
- We borrow principles (clarity, warmth, play, immediate response), not layouts or assets traced from a console.
- It must be a good desktop first: real windows, files, multitasking, keyboard access and a terminal.

## Design principles

1. **Flat and crisp.** Solid color, big shapes, few lines. Depth only when something is being held or moved.
2. **Everything answers.** Every action has a small motion and a small sound. Both can be turned off.
3. **One glance.** If a screen needs explaining, simplify the screen.
4. **Plain, friendly words.** Say what happened and what to do next.
5. **Any input.** Mouse, keyboard, touch and gamepad can all drive the shell.
6. **Yours.** A pair of colors and an avatar, picked at setup, run through the whole system.

## Technical base (proposed)

A live ISO that boots straight to the nOS desktop, with a graphical installer (our own, packages/nos-installer). Arch via
archiso, KWin on Wayland, a custom QML shell using Quickshell, Plymouth, greetd with our own login screen, KWin's screen locker with our own look, PipeWire, Flathub.

## Milestones

| # | Milestone | Done when |
|---|---|---|
| 0 | Clickable mockup | We agree on the look, sound and flow |
| 1 | Build environment (done 2026-11-30) | WSL builds and QEMU for Windows boots a stock archiso image |
| 2 | Bare nOS (done 2026-11-30) | Our own ISO boots to a console with nOS identity |
| 3 | Shell core (done 2026-11-30) | Home, dock, windows, quick settings and notifications run on KWin |
| 4 | First impression (done 2026-11-30) | Boot animation, user select and login screen, lock screen (Super+L, idle, sleep), and the welcome flow, all in our own design |
| 5a | Everyday apps (done 2026-12-01) | Toadstool, Settings, nOS Market, terminal, Firefox, photos, video, sound, clock, capture, writer, reader and calculator. No borrowed app looks out of place |
| 5b | Making and keeping apps (done 2026-12-02) | Sketchpad, notebook, Pictonotes, calendar, activity. Tried in the VM; not yet on the real PC |
| 6 | Install and recover (done 2026-12-02) | "Install nOS" from the live desktop, graphical throughout, next to Windows without touching it (own disk or partitions, own EFI partition). NVIDIA driver works. Snapshots before every update, with rollback from the boot menu. Backups. A recovery path that needs no second computer. **6a done 2026-12-01:** installer, Limine boot menu, recovery partition, NVIDIA packages on the image. **6b done 2026-12-01:** snapshots before every update (packages/nos-updates), Snapshots in the boot menu (tried in memory, then kept or left), nOS itself page in the Market (updates, newer image, snapshots). **6c done 2026-12-02:** nOS Backup (daily, plain folders on another disk, NTFS so Windows can read them, unchanged files shared between backups) and nOS Repair in Recovery (go back to a snapshot, fix starting up, copy files off, check the disk, put nOS in again keeping files). **Done on the real PC 2026-12-02:** installed next to Windows, NVIDIA driver working; Settings gained an Everyone page for adding people. |
| 7 | Games and real hardware | Game manager, Windows programs (Wine for apps, Proton for games), nOS logo for fastfetch, controller setup with Bluetooth, Ulings, system monitor, printers, help. Gamepad everywhere, accessibility, sleep and wake, 1440p, performance. All of it ships in the image for everyone; it is also tested on the user's own PC |
| 8 | **Classic themes** | Looks inspired by the Wii U, Wii and GameCube eras, each with its own original icons, sounds and motion |
| 9 | Daily system | Used every day for a month with no trip back to Windows forced by nOS. Updates one click, recovery practiced once for real |
| 10 | Anti-cheat games (was Arena) | Find out whether a kernel and boot chain Epic already trusts can run under nOS. If not, keep Windows for those games and make switching painless |
| 11 | Big apps | nOS Mail, Fae (assistant) |
| 12 | If it is ever released | Trademark search, license audit, public docs, signed public package repo, wider hardware |

Apps, names and their rules are in [APPS.md](APPS.md).

## Theme contract

Milestone 8 depends on this from milestone 3 onward: components never hard-code a color, radius, shadow, duration,
font, sound or wallpaper. They read it from the active theme. A theme may also replace a component's delegate
(for example, the Home tile), because the older eras differ in shape and depth, not just color.

Working names, so that console names never appear as product names inside nOS:

- **Slate**: Wii U era
- **Drift**: Wii era
- **Indigo**: GameCube era

## Anti-cheat games (the old Arena edition)

For one person's distro, getting its own key trusted by Epic is not realistic. What is left is option 2 below: the nOS desktop on a
kernel and boot chain that is already trusted. Everything here is research until something changes.

**What "kernel-level" means here.** Epic announced Easy Anti-Cheat Linux v2 in October 2026. As reported, it loads no
anti-cheat kernel module. It checks that the kernel and boot chain are trusted, using Secure Boot, TPM and BPF.

Reported requirements (secondhand: Epic's own page needs a sign-in, so verify against it first):

- UEFI Secure Boot on, kernel signed with a key Epic trusts
- TPM 2.0 with measured boot
- Kernel lockdown in integrity mode, signed modules only
- IOMMU on with passthrough off (handhelds reportedly exempt from this item)
- BPF LSM active, kexec disabled

Costs to the user: no unsigned or DKMS modules, prebuilt signed NVIDIA drivers only, fewer bootloader options, and
possible BitLocker or TPM-bound LUKS recovery prompts when Secure Boot settings change.

**The hard part is trust, not technology.** A self-signed kernel is not enough. We found no published process for a
new distribution to get its key accepted. Options, in the order to try:

1. Ask Epic what they require from a new distribution.
2. Ship an already trusted distribution's signed kernel and bootloader unmodified, if its terms and Epic allow it.
   This may mean basing Arena on that distribution instead of Arch.
3. Follow CachyOS, the closest Arch-based example. It ships a signed EAC kernel, but we could not confirm that Epic
   accepts its key.

Limits: game developers must also opt in, so passing the checks does not make any one game work. Other anti-cheat
vendors decide separately. Arena meets requirements openly; it never spoofs, hides from or bypasses a check.

Decisions this forces early:

- Keep the shell and apps independent of Arch, so they can run on another base.
- Keep the kernel and bootloader swappable; never commit signing keys.
- Test on real hardware, because a VM proves little about this chain.
