# nOS

A playful desktop operating system built on Arch Linux. Big rounded buttons, bright colors and friendly sounds, with snapshots before every change so nothing is ever lost for good.

This is a personal project. It is not affiliated with or endorsed by any game company.

## What is here

- `packages/`: nOS's own programs (the shell, Settings, Market, Smart Update, Backup, the installer and Repair, and the apps), each with its PKGBUILD
- `profile/` and `editions/`: the archiso profile the image is built from
- `build/`: scripts that build the packages and the ISO, sign them, and test them in a virtual machine
- `ROADMAP.md`, `APPS.md`, `GITHUB.md`: the plan, the app list, and how releases work

## Updates

Each [release](https://github.com/allidisk/nos/releases) holds the signed nOS packages of one build. Installed nOS finds them through nOS Smart Update. Everything underneath (the kernel, Mesa, Firefox and so on) comes from Arch Linux as usual.

The images are too big for GitHub and are not published here.
