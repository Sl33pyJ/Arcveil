"""GitHub release client for the portable x86-64 packages."""
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import shutil
import tarfile
import tempfile
from urllib.request import Request, urlopen

VERSION = (0, 11, 0)
REPO = "Sl33pyJ/Arcveil"
API = f"https://api.github.com/repos/{REPO}/releases/latest"


def select(release, name):
    tag = release["tag_name"]
    if release.get("draft") or release.get("prerelease") or not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError("No compatible stable release")
    if tuple(map(int, tag[1:].split("."))) <= VERSION:
        return None
    url = f"https://github.com/{REPO}/releases/download/{tag}/{name}"
    for asset in release["assets"]:
        if asset["name"] == name and asset["browser_download_url"] == url:
            digest = asset.get("digest") or ""
            if re.fullmatch("sha256:[a-f0-9]{64}", digest):
                return tag, url, digest[7:]
    raise ValueError("No verified Linux package for this release")


def install(target, item, image):
    tag, url, digest = item
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        package = Path(tmp) / "download"
        h = hashlib.sha256()
        with urlopen(url, timeout=45) as src, package.open("wb") as out:
            if not src.url.startswith("https://"):
                raise ValueError("Unexpected download location")
            while chunk := src.read(1048576):
                h.update(chunk)
                out.write(chunk)
        if h.hexdigest() != digest:
            raise ValueError("Download verification failed")
        if image:
            package.chmod(0o755)
            os.replace(package, target)
        else:
            if not (target / "bin/arcveil").is_file() or not (target / "Arcveil.desktop").is_file():
                raise ValueError("Use the original portable folder")
            with tarfile.open(package) as archive:
                for entry in archive:
                    relative = Path(entry.name)
                    if relative.parts[:1] != ("Arcveil",) or ".." in relative.parts:
                        raise ValueError("Invalid archive path")
                    dest = Path(tmp) / relative
                    if entry.isdir():
                        dest.mkdir(parents=True, exist_ok=True)
                    elif entry.isfile():
                        dest.parent.mkdir(parents=True, exist_ok=True)
                        with archive.extractfile(entry) as src, dest.open("xb") as out:
                            shutil.copyfileobj(src, out)
                        dest.chmod(0o755 if entry.mode & 0o111 else 0o644)
                    else:
                        raise ValueError("Unexpected archive entry")
            folder = Path(tmp) / "Arcveil"
            if not os.access(folder / "AppRun", os.X_OK) or not (folder / "bin/arcveil").is_file():
                raise ValueError("Incomplete package")
            backup = target.with_name(target.name + ".before-" + tag)
            if backup.exists():
                raise ValueError("Move the previous backup first")
            # Exchange the complete directories in one operation, even if the UI quits.
            swap = ctypes.CDLL(None, use_errno=True).renameat2
            if swap(-100, os.fsencode(target), -100, os.fsencode(folder), 2):
                raise OSError(ctypes.get_errno(), "Cannot exchange package directories")
            folder.rename(backup)


def main():
    image = bool(os.getenv("APPIMAGE"))
    name = "Arcveil-x86_64." + ("AppImage" if image else "tar.gz")
    with urlopen(Request(API, headers={"User-Agent": "Arcveil"}), timeout=15) as response:
        item = select(json.load(response), name)
    if not item:
        print("Up to date")
    elif len(sys.argv) == 1:
        print(item[0])
    elif sys.argv[1] == item[0]:
        target = Path(os.environ["ARCVEIL_EXEC"]).resolve()
        install(target if image else target.parent, item, image)
        print("Installed " + item[0] + ". Quit and reopen Arcveil.")
    else:
        raise ValueError("Release changed. Check again.")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(str(error))
        sys.exit(1)
