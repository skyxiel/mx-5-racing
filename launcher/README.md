# MX-5 Racing launchers

| | For | What it does |
|---|---|---|
| `app/` | Players | One program, `MX-5-Racing-Launcher.exe`: installs the game, keeps it and itself up to date, starts it. No Git, Godot or .NET needed |
| `MX-5 Racing.cmd` | Working on the game | Runs the game from the source code (below) |

## The players' launcher (`app/`)

It offers the newest **published** release on GitHub that has a Windows zip. Drafts are not seen. So a new version reaches players like this:

1. Raise `VERSION` and add its section to `CHANGELOG.md` (that text is what the launcher shows as news).
2. Merge to `main`. GitHub builds the game and the launcher and makes a draft release.
3. Publish the draft. Every launcher finds it the next time it is opened, and the game's main menu offers it from 0.3.1 on.

Build it with `dotnet build launcher/app -c Release`. The tests, `dotnet test launcher/tests`, open the real window against a test server and need Windows; the Checks workflow runs them and keeps pictures of the window (`launcher-screenshots`).

# The developer launcher

Double-click **MX-5 Racing.cmd**. Windows 11, no admin rights needed to run it.

| Button | What it does |
|---|---|
| Play | Builds if the C# code changed, imports new art, starts the game |
| Update | `git pull --ff-only`. Refuses if this PC has uncommitted changes; never discards anything |
| Install missing parts | Lists what is missing with source and size, installs only after you press OK |
| Open editor | Builds if needed, opens the Godot editor |
| Create desktop shortcut | Adds "MX-5 Racing" to the desktop |
| Release notes | Opens the GitHub releases page |

## A new PC

1. Get this `launcher` folder onto the PC first: copy it on a USB stick, or
   download the repository's zip from github.com and take the folder out.
2. Double-click `MX-5 Racing.cmd`. If Windows warns about a downloaded file, choose to run it.
3. Press **Set up on this PC**. It installs Git, the .NET SDK 10 (Windows asks permission for this one) and
   Godot 4.8 .NET into `%USERPROFILE%\Godot`, then downloads the game (default `C:\Godot Game\mx-5-racing`).
4. If Git asks for GitHub, sign in in the browser window it opens. The launcher never sees your password.
5. Press **Play**. The first start takes longer while it builds and imports.

The Steam version of Godot cannot run C# and is never used. A Godot kept elsewhere can be picked with
**Choose...**; the choice is remembered in `launcher.local.json` (this PC only, not for Git).

## Check the launcher itself

    powershell -NoProfile -ExecutionPolicy Bypass -File launcher\MX5-Launcher.ps1 -SelfTest
