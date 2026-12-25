# MX-5 Racing launcher

Double-click **MX-5 Racing.cmd**. Windows 11, no admin rights needed to run it.

| Button | What it does |
|---|---|
| Play | Builds if the C# code changed, imports new art, starts the game |
| Update | `git pull --ff-only`. Refuses if this PC has uncommitted changes; never discards anything |
| Install missing parts | Lists what is missing with source and size, installs only after you press OK |
| Open editor | Builds if needed, opens the Godot editor |
| Create desktop shortcut | Adds "MX-5 Racing" to the desktop |
| Release notes | Opens the GitHub releases page (sign in to GitHub in the browser) |

## A new PC

1. The repository is private, so get this `launcher` folder onto the PC first: copy it on a USB stick, or
   download the repository from github.com while signed in and take the folder out of the zip.
2. Double-click `MX-5 Racing.cmd`. If Windows warns about a downloaded file, choose to run it.
3. Press **Set up on this PC**. It installs Git, the .NET SDK 10 (Windows asks permission for this one) and
   Godot 4.8 .NET into `%USERPROFILE%\Godot`, then downloads the game (default `C:\Godot Game\mx-5-racing`).
4. When Git asks for GitHub, sign in in the browser window it opens. The launcher never sees your password.
5. Press **Play**. The first start takes longer while it builds and imports.

The Steam version of Godot cannot run C# and is never used. A Godot kept elsewhere can be picked with
**Choose...**; the choice is remembered in `launcher.local.json` (this PC only, not for Git).

## Check the launcher itself

    powershell -NoProfile -ExecutionPolicy Bypass -File launcher\MX5-Launcher.ps1 -SelfTest
