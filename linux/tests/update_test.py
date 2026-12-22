"""Exercise both package layouts without touching an installed copy."""
from pathlib import Path
import hashlib
import io
import sys
import tempfile
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import update

with tempfile.TemporaryDirectory() as work:
    for image in (True, False):
        name = "Arcveil-x86_64." + ("AppImage" if image else "tar.gz")
        data = (Path("dist") / name).read_bytes()
        url = f"https://github.com/{update.REPO}/releases/download/v99.0.0/{name}"
        asset = dict(name=name, browser_download_url=url, digest="sha256:" + hashlib.sha256(data).hexdigest())
        latest = dict(tag_name="v99.0.0", assets=[asset])
        item = update.select(latest, name)
        assert item and update.select(dict(tag_name="v0.1.0"), name) is None
        def fetch(*args, **kwargs):
            result = io.BytesIO(data)
            result.url = url
            return result
        update.urlopen = fetch
        target = Path(work) / ("AppImage" if image else "Arcveil")
        if image:
            target.write_bytes(b"old")
        else:
            (target / "bin").mkdir(parents=True)
            (target / "bin/arcveil").touch()
            (target / "Arcveil.desktop").touch()
        try:
            update.install(target, (item[0], url, "0"*64), image)
            raise AssertionError("Corrupt download accepted")
        except ValueError:
            pass
        update.install(target, item, image)
        assert target.read_bytes() == data if image else (target / "AppRun").is_file()
        print("PASS", name)
