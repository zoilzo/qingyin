"""Package only a validated device app, never the repository or a simulator build."""
import hashlib
import plistlib
import struct
import sys
import zipfile
from pathlib import Path


def validate(app, minimum):
    meta = plistlib.loads((app / "Info.plist").read_bytes())
    for key, value in {
        "CFBundleIdentifier": "io.github.zoilzo.qingyin",
        "CFBundleExecutable": "QingYin",
        "CFBundleShortVersionString": "2.47.4",
        "CFBundleVersion": "73",
        "MinimumOSVersion": minimum,
        "UIBackgroundModes": ["audio"],
    }.items():
        if meta.get(key) != value:
            raise ValueError("Unexpected value: " + key)
    if "iPhoneOS" not in meta.get("CFBundleSupportedPlatforms", []):
        raise ValueError("Not a device build")
    for f in app.rglob("*"):
        if f.is_symlink() or f.name == "_CodeSignature" or f.suffix.lower() in {
            ".mobileprovision", ".p8", ".key", ".p12", ".cer", ".pem", ".env"
        }:
            raise ValueError("Unexpected private, signed or linked file in app")
    for source in ("Icon60@2x.png", "Icon60@3x.png", "Mark.png", "Launch.png"):
        if not (app / source).is_file():
            raise ValueError("Missing " + source)
    data = (app / "QingYin").read_bytes()
    magic, cpu, _, kind, count = struct.unpack_from("<5I", data)
    if (magic, cpu, kind) != (0xFEEDFACF, 0x0100000C, 2):
        raise ValueError("Expected a thin arm64 executable")
    offset = 32
    found = False
    for _ in range(count):
        cmd, size = struct.unpack_from("<II", data, offset)
        if size < 8 or offset + size > len(data) or cmd == 0x1D:
            raise ValueError("Invalid or signed Mach-O")
        if cmd == 0x32:
            platform, deployment = struct.unpack_from("<II", data, offset + 8)
            found = platform == 2 and deployment == int(minimum.split(".")[0]) << 16
        offset += size
    if not found:
        raise ValueError("Wrong device platform or deployment target")


def package(app, out, minimum):
    validate(app, minimum)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(app.rglob("*")):
            if path.is_file():
                archive.write(path, "Payload/QingYin.app/" + path.relative_to(app).as_posix())
    with zipfile.ZipFile(out) as archive:
        info = archive.getinfo("Payload/QingYin.app/QingYin")
        if not (info.external_attr >> 16) & 0o111 or archive.testzip():
            raise ValueError("IPA permissions or CRC check failed")
    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    out.with_suffix(".ipa.sha256").write_text(digest + "  " + out.name + "\n", encoding="ascii")
    print("Verified", out.name, digest)


if __name__ == "__main__":
    package(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
