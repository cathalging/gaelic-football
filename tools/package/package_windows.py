"""Packages the game for Windows as one zip that runs without Godot.

    python tools/package/package_windows.py [folder to put the zip in]

It packages the last commit, not files changed since. It needs Godot (`godot`, or its path in the
GODOT environment variable) and the export templates of the same version, which are installed from
Godot's Editor > Manage Export Templates. Raise config/version in project.godot before giving out
a new package: computers with different numbers won't play together.
"""

import os
import re
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = os.environ.get("GODOT", "godot")
NAME = "Gaelic Football"


def godot(project: Path, *args: str, may_complain: bool = False) -> None:
    done = subprocess.run([GODOT, "--headless", "--path", str(project), *args],
                          capture_output=True, text=True, encoding="utf-8", errors="replace")
    said = done.stdout + done.stderr
    if done.returncode != 0 or ("ERROR: " in said and not may_complain):
        sys.exit(f"Godot failed at {' '.join(args)}:\n{said}")


def main() -> None:
    out = Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "build").resolve()
    out.mkdir(parents=True, exist_ok=True)
    build = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()[:7]

    with tempfile.TemporaryDirectory() as folder:
        project, made = Path(folder, "project"), Path(folder, "made")
        project.mkdir()
        made.mkdir()
        copy = Path(folder, "copy.tar")
        subprocess.run(["git", "archive", "-o", str(copy), "HEAD"], cwd=ROOT, check=True)
        with tarfile.open(copy) as files:
            files.extractall(project)
        version = re.search(r'^config/version="(.+)"', (project / "project.godot").read_text("utf-8"), re.M)[1]
        (project / "build.txt").write_text(build)
        presets = project / "tools/package/windows_preset.cfg"
        (project / "export_presets.cfg").write_text(presets.read_text("utf-8"), "utf-8")

        # The first import looks for the menu theme before it has made its pictures, and says so.
        godot(project, "--import", may_complain=True)
        godot(project, "--export-release", "Windows", str(made / f"{NAME}.exe"))
        godot(project, "-s", "tools/package/licences.gd", "--", str(made / "Licences.txt"))
        words = (project / "tools/package/READ-ME.txt").read_text("utf-8")
        words = words.replace("{version}", f"{version} ({build})")
        (made / "READ ME.txt").write_text(words, "utf-8", newline="\r\n")

        target = out / f"gaelic-football-{version}-{build}-windows.zip"
        with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as package:
            for file in sorted(made.iterdir()):
                package.write(file, f"{NAME}/{file.name}")
    print(f"{target}  ({target.stat().st_size / 1e6:.0f} MB)")


if __name__ == "__main__":
    main()
