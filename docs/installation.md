# Installing

## Play it (Windows)

Version 0.2.0-alpha is the first with a normal download. If the [Releases page](https://github.com/skyxiel/mx-5-racing/releases) does not list it yet, use the source instead (below).

1. Download `MX-5-Racing-Launcher.exe` from the newest release and run it. Windows may warn that the publisher is unknown, because it is not signed.
2. Press **Install**. The game goes into `%LOCALAPPDATA%\MX-5 Racing`, with shortcuts on the desktop and in the Start menu.
3. Press **Play**, or A on an Xbox controller.

![The launcher](screenshots/launcher.jpg)

From then on the launcher gets new versions, of the game and of itself, whenever you open it.

- Untick **Update automatically** to choose when. An update is installed beside the old version, which stays playable until the new one is complete.
- Without internet you can still play what is installed.
- **Repair game** downloads the newest version again.
- To remove the game, delete that folder and the two shortcuts. Your saves are kept elsewhere, see [Troubleshooting](troubleshooting.md).

### Without the launcher

1. Download the file ending in `windows.zip`.
2. Unzip the whole folder. Do not start the game from inside the zip.
3. Run `MX-5 Racing.exe`. Windows may warn that the publisher is unknown, because the game is not signed.

To update, unzip the new version into a new folder. Your saves are kept elsewhere, see [Troubleshooting](troubleshooting.md).

## Run it from the source

You only need this to change the game or to use a version that is not released yet.

### What you need

| Item | Notes |
|---|---|
| Windows | The launcher is made for Windows 11 |
| Godot 4.8 **.NET** | [Download](https://godotengine.org/download/windows/) |
| .NET 10 SDK | [Download](https://dotnet.microsoft.com/download) |
| Git | Needed for the launcher's Update button |

Do not use the Steam version of Godot. It cannot run C#, and Steam can take over the controller or wheel.

### Option 1: the developer launcher

This is not the launcher above: it runs the game from its source code.

The [developer launcher](../launcher/README.md) can install the tools and download the game for you.
You do not need admin rights to run it.

1. Get the `launcher` folder onto your PC. You can download the repository ZIP from GitHub and take the folder out.
2. Double-click `MX-5 Racing.cmd`. If Windows warns about a downloaded file, choose to run it.
3. Press **Set up on this PC**. It lists what is missing, with source and size, and installs only after you press OK.
   - It installs Git, the .NET 10 SDK and Godot 4.8 .NET. Windows asks permission for the SDK.
   - Godot goes into `%USERPROFILE%\Godot`.
   - The game is downloaded, by default to `C:\Godot Game\mx-5-racing`.
4. If Git asks you to sign in to GitHub, do it in the browser window it opens. The launcher never sees your password.
5. Press **Play**. The first start takes longer while the game builds and imports.

#### Launcher buttons

| Button | What it does |
|---|---|
| Play | Builds if the code changed, imports new art, starts the game |
| Update | Gets the newest version with Git |
| Set up on this PC / Install missing parts | Installs what is missing |
| Open editor | Builds if needed, then opens the Godot editor |
| Create desktop shortcut | Adds "MX-5 Racing" to the desktop |
| Release notes | Opens the GitHub releases page |

If you keep Godot somewhere else, pick it with **Choose...**. The choice is remembered on this PC only.

### Option 2: by hand

1. Install Godot 4.8 .NET and the .NET 10 SDK.
2. Clone this repository.
3. Open `project.godot` in the Godot .NET editor.
4. Press Build, then Play.

### Updating

**Update needs a Git copy of the game. It does not work on a copy unpacked from a ZIP.**

- A copy made by **Set up on this PC** or by cloning is a Git copy.
- Update never throws away your files. If you have changed files in the game folder, it stops and lists them.

## After installing

- [Controls](controls.md)
- [Graphics settings](graphics-settings.md)
- [Troubleshooting](troubleshooting.md)

Wheel settings, force-feedback settings and lap times are saved on your PC, not in the game folder.
