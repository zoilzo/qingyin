"""Offline structure, distribution and package-rejection tests. No external modules."""
import importlib.util
import plistlib
import re
import struct
import tempfile
import sys
from pathlib import Path
from urllib.parse import urlparse

root = Path(__file__).resolve().parents[2]
ios = root / "ios"
kit = root / "dist/ios-sideload-kit"
names = {"README-给iOS用户.md", "install-sideStore.md", "install-trollstore.md",
         "install-sideloadly.md", "forward-message.txt", "troubleshooting.md"}
assert {p.name for p in kit.iterdir()} == names
urls = set()
for name in names:
    text = (kit / name).read_text(encoding="utf-8")
    for link in re.findall(r"\]\(([^)]+)\)", text):
        if not link.startswith("https://"):
            assert link in names, link
    for url in re.findall(r'https://[^\s)]+', text):
        host = urlparse(url).hostname
        assert host in {"www.apple.com", "docs.sidestore.io", "sidestore.io",
                        "github.com", "ios.cfw.guide", "sideloadly.io"}, url
        if host == "github.com":
            assert url.startswith(("https://github.com/nab138/iloader/releases", "https://github.com/opa334/TrollStore"))
        urls.add(url)
print("PASS 6 kit files, internal links and", len(urls), "official URL references")
project = (ios / "QingYin.xcodeproj/project.pbxproj").read_text()
objects = re.findall(r"([A-F0-9]{24}) = \{ isa", project)
assert len(set(objects)) == len(objects)
assert set(objects) == set(re.findall(r"\b[A-F0-9]{24}\b", project))
for name in re.findall(r'path = "?([^";]+)"?;', project):
    assert name == "QingYin.app" or (ios / name).is_file(), name
for name, width in [("Mark",512),("Icon60@2x",120),("Icon60@3x",180),("Launch",96)]:
    raw = (ios / (name+".png")).read_bytes()
    assert raw[:8] == b"\x89PNG\r\n\x1a\n" and struct.unpack(">II",raw[16:24]) == (width,width)
meta = plistlib.loads((ios / "Info.plist").read_bytes())
assert meta["UIBackgroundModes"] == ["audio"] and "UILaunchScreen" in meta
assert meta["CFBundleVersion"] == "72"
assert "io.github.zoilzo.qingyin" in project
assert not list(ios.rglob("*.mp3")) and not list(ios.rglob("*.m4a"))
print("PASS Xcode references, property list and image dimensions")
spec = importlib.util.spec_from_file_location("pack", ios / "package.py")
pack = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pack)
# A synthetic header in a temporary directory exercises rejection policy only. Never exported.
with tempfile.TemporaryDirectory() as temp:
    app = Path(temp)
    meta.update(CFBundleExecutable="QingYin", CFBundleIdentifier="io.github.zoilzo.qingyin",
                MinimumOSVersion="15.0", CFBundleSupportedPlatforms=["iPhoneOS"])
    (app / "Info.plist").write_bytes(plistlib.dumps(meta))
    for filename in ("Icon60@2x.png", "Icon60@3x.png", "Launch.png", "Mark.png"):
        (app / filename).touch()
    def header(cpu=0x0100000C, command=0x32, platform=2, version=15):
        return struct.pack("<14I", 0xFEEDFACF, cpu, 0, 2, 1, 24, 0, 0, command, 24, platform, version<<16, 0, 0)
    binary = app / "QingYin"
    binary.write_bytes(header())
    pack.validate(app,"15.0")
    def reject():
        try:
            pack.validate(app,"15.0")
        except ValueError:
            return
        raise AssertionError("Unsafe input accepted")
    for bad in [header(cpu=7), header(command=0x1D), header(platform=7), header(version=16)]:
        binary.write_bytes(bad)
        reject()
    binary.write_bytes(header())
    (app/"embedded.mobileprovision").touch()
    reject()
print("PASS packaging rules: one header fixture and five negative cases")
