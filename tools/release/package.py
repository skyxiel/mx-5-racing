#!/usr/bin/env python3
"""Export the game and zip it with its data folder.

Usage: python tools/release/package.py --platform windows|linux --godot <godot .NET editor> [--out dist]

Writes only under --out. Godot and dotnet also write their usual caches in the project (.godot, bin, obj).
"""
import argparse
import hashlib
import re
import shutil
import subprocess
import sys
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA_LIST = ROOT / "tools" / "release" / "data_files.txt"
PLATFORMS = {
    "windows": ("Windows", "MX-5 Racing.exe", r"%APPDATA%\Godot\app_userdata\MX-5 Racing"),
    "linux": ("Linux", "MX-5 Racing.x86_64", "~/.local/share/godot/app_userdata/MX-5 Racing"),
}
# Export "ERROR" lines known to be harmless (regular expressions). Add one only with a reason.
HARMLESS = []
ERROR_LINE = re.compile(r"^\s*((SCRIPT |USER |USER SCRIPT )?ERROR\b)|: error [A-Z]+\d+")
ANSI = re.compile(r"\x1b\[[0-9;]*m")


def fail(msg):
    sys.exit(f"package.py: {msg}")


def data_files():
    if not DATA_LIST.is_file():
        fail(f"missing {DATA_LIST.relative_to(ROOT)} (the list of data files to ship)")
    found = {}
    for line in DATA_LIST.read_text(encoding="utf-8-sig").splitlines():
        pattern = line.split("#", 1)[0].strip().replace("\\", "/")
        if not pattern:
            continue
        if pattern.startswith("/") or ":" in pattern or ".." in pattern.split("/"):
            fail(f"data pattern must stay inside the repository: {pattern}")
        glob = pattern + "/*" if pattern == "**" or pattern.endswith("/**") else pattern
        matches = [p for p in ROOT.glob(glob) if p.is_file()]
        if not matches:
            fail(f"data pattern matches no file: {pattern}")
        for p in matches:
            found[p.relative_to(ROOT).as_posix()] = p
    if not found:
        fail(f"{DATA_LIST.name} lists nothing")
    return found


def run_godot(godot, args):
    cmd = [godot, "--headless", "--path", str(ROOT), *args]
    print("+", " ".join(cmd), flush=True)
    try:
        r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=1800)
    except (OSError, subprocess.TimeoutExpired) as e:
        fail(f"Godot did not run: {e}")
    text = ANSI.sub("", r.stdout.decode("utf-8", "replace"))
    print(text, flush=True)
    return r.returncode, text


def check_export(stage, exe, start):
    if not exe.is_file():
        fail(f"export made no executable: {exe.name}")
    pck = exe.with_suffix(".pck")
    built = [exe]
    if pck.is_file():
        built.append(pck)
    else:
        with exe.open("rb") as f:
            f.seek(-4, 2)
            if f.read(4) != b"GDPC":
                fail(f"no {pck.name} and no pack embedded in the executable")
    for p in built:
        # 2 s of slack for coarse file times; the stage folder was also emptied first.
        if p.stat().st_mtime < start - 2 or p.stat().st_size == 0:
            fail(f"stale or empty export output: {p.name}")
    if not any(stage.glob("data_*/Mx5Racing.dll")):
        fail("export made no data_* .NET folder containing Mx5Racing.dll")


def readme(platform, version, exe, saves):
    text = [f"MX-5 Racing {version} (alpha)", "",
            "This is an early alpha. Expect bugs and unfinished parts.", "",
            "1. Unzip the whole folder. Keep the files together.",
            f'2. Run "{exe}".']
    if platform == "windows":
        text += ["", "Windows may warn that the publisher is unknown, because the game is not signed."]
    text += ["", "Your saves and settings are in:", f"  {saves}",
             "They are outside this folder, so replacing the game does not remove them.", "",
             "Licences of the software inside this download are in the licenses folder.", ""]
    return "\n".join(text)


def make_zip(stage, zip_path, executable):
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        for p in sorted(stage.rglob("*")):
            if not p.is_file():
                continue
            info = zipfile.ZipInfo.from_file(p, f"{stage.name}/{p.relative_to(stage).as_posix()}")
            info.compress_type = zipfile.ZIP_DEFLATED
            if executable and (p.name == executable or p.name == "createdump"):
                info.create_system = 3  # Unix, so the mode below is honoured
                info.external_attr = 0o100755 << 16
            with p.open("rb") as src, z.open(info, "w") as dst:
                shutil.copyfileobj(src, dst)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--platform", required=True, choices=PLATFORMS)
    ap.add_argument("--godot", required=True)
    ap.add_argument("--out", default="dist")
    sys.stdout.reconfigure(errors="replace")  # Godot logs can hold characters a Windows console lacks
    a = ap.parse_args()

    preset, exe_name, saves = PLATFORMS[a.platform]
    version = (ROOT / "VERSION").read_text(encoding="utf-8-sig").strip()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?", version):
        fail(f"VERSION is not a version number: {version!r}")
    files = data_files()
    godot = shutil.which(a.godot) or str(Path(a.godot).resolve())

    out = (ROOT / a.out).resolve()
    if out == ROOT or out in ROOT.parents:
        fail("--out must not be the repository or a folder containing it")
    name = f"MX-5-Racing-{version}-{a.platform}"
    stage = out / "stage" / name
    if stage.exists():
        shutil.rmtree(stage)
    stage.mkdir(parents=True)
    (out / ".gdignore").touch()  # keep Godot from scanning or exporting old builds

    run_godot(godot, ["--import"])  # a fresh checkout has no import cache; the export is what is judged
    exe = stage / exe_name
    start = time.time()
    code, log = run_godot(godot, ["--export-release", preset, str(exe)])
    errors = [l for l in log.splitlines()
              if ERROR_LINE.search(l) and not any(re.search(h, l) for h in HARMLESS)]
    if errors:
        print("Export errors:", *errors, sep="\n  ")
    if code != 0 or errors:
        fail(f"export failed (exit {code}, {len(errors)} error lines)")
    check_export(stage, exe, start)

    for rel, src in files.items():
        dst = stage / "data" / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
    notices = sorted((ROOT / "licenses").glob("*.txt"))
    if not notices:
        fail("no licence texts in licenses/")
    (stage / "licenses").mkdir()
    for p in notices:
        shutil.copyfile(p, stage / "licenses" / p.name)
    (stage / "README.txt").write_text(readme(a.platform, version, exe_name, saves), encoding="utf-8",
                                      newline="\r\n" if a.platform == "windows" else "\n")
    if a.platform == "linux":
        exe.chmod(0o755)

    zip_path = out / f"{name}.zip"
    zip_path.unlink(missing_ok=True)
    make_zip(stage, zip_path, exe_name if a.platform == "linux" else None)
    digest = hashlib.sha256()
    with zip_path.open("rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            digest.update(block)
    Path(f"{zip_path}.sha256").write_text(f"{digest.hexdigest()}  {zip_path.name}\n", encoding="ascii", newline="\n")

    unpacked = sum(p.stat().st_size for p in stage.rglob("*") if p.is_file())
    data = sum(p.stat().st_size for p in files.values())
    print(f"data files: {len(files)}, {data / 1e6:.1f} MB")
    print(f"unpacked:   {unpacked / 1e6:.1f} MB")
    print(f"zip:        {zip_path.stat().st_size / 1e6:.1f} MB  {zip_path}")


if __name__ == "__main__":
    main()
