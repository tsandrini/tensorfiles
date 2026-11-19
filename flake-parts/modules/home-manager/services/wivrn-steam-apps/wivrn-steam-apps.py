"""Publish installed Steam VR games as WiVRn launcher entries.

WiVRn's headset launcher lists Steam games from Steam's
``config/steamapps.vrmanifest``, which Steam no longer keeps up to date
(https://github.com/WiVRn/WiVRn/issues/633). This reads the installed apps
from every Steam library and their VR support flags from Steam's local
``appcache/appinfo.vdf``, then writes one desktop entry per VR game, tagged
``X-WiVRn-VR``, into the applications directory. Entries it wrote earlier
for games that are gone are removed; apps already in the VR manifest are
skipped so the launcher doesn't list them twice.

Usage: wivrn-steam-apps [--steam-root DIR] [--out DIR] [--dry-run]

Exit status: 0 on success (also when Steam isn't installed), 1 when
``appinfo.vdf`` can't be parsed.
"""

import argparse
import json
import os
import re
import struct
import sys
from pathlib import Path

PREFIX = "wivrn-steam-"
VR_KEYS = ("openvrsupport", "onlyvrsupport", "openxrsupport")
# magic low byte = format version; 0x29 added the key string table
MAGIC_BASE = 0x07564400
SUPPORTED = (0x27, 0x28, 0x29)


class ParseError(Exception):
    """appinfo.vdf doesn't have the expected layout."""


class Reader:
    """Cursor over the bytes of appinfo.vdf."""

    def __init__(self, data, pos=0):
        self.data = data
        self.pos = pos

    def unpack(self, fmt):
        size = struct.calcsize(fmt)
        if self.pos + size > len(self.data):
            raise ParseError("truncated file")
        values = struct.unpack_from(fmt, self.data, self.pos)
        self.pos += size
        return values if len(values) > 1 else values[0]

    def cstring(self):
        end = self.data.find(b"\0", self.pos)
        if end < 0:
            raise ParseError("unterminated string")
        raw = self.data[self.pos : end]
        self.pos = end + 1
        return raw.decode("utf-8", "replace")


def read_kv(reader, strings):
    """Decode one binary-VDF map, down to its end marker.

    Args:
        reader: Reader positioned after the map's opening.
        strings: key string table (format 0x29), or None for inline keys.

    Returns:
        dict of lower-cased keys to nested dicts, strings or numbers.

    Raises:
        ParseError: on an unknown value type or a bad key index.
    """
    out = {}
    while True:
        kind = reader.unpack("<B")
        if kind in (0x08, 0x0B):
            return out
        if strings is None:
            key = reader.cstring()
        else:
            index = reader.unpack("<I")
            if index >= len(strings):
                raise ParseError(f"key index {index} out of range")
            key = strings[index]
        key = key.lower()
        if kind == 0x00:
            out[key] = read_kv(reader, strings)
        elif kind == 0x01:
            out[key] = reader.cstring()
        elif kind == 0x02:
            out[key] = reader.unpack("<i")
        elif kind == 0x03:
            out[key] = reader.unpack("<f")
        elif kind in (0x07, 0x0A):
            out[key] = reader.unpack("<q")
        else:
            raise ParseError(f"unknown value type 0x{kind:02x}")


def read_appinfo(path, wanted):
    """Read the ``common`` section of the wanted apps from appinfo.vdf.

    Args:
        path: Path of ``appcache/appinfo.vdf``.
        wanted: set of app ids to decode; the others are skipped.

    Returns:
        dict of app id to its ``common`` map (name, type, VR flags, icons).

    Raises:
        ParseError: on an unsupported format version or a broken layout.
        OSError: when the file can't be read.
    """
    data = path.read_bytes()
    reader = Reader(data)
    magic = reader.unpack("<I")
    version = magic & 0xFF
    if magic & 0xFFFFFF00 != MAGIC_BASE or version not in SUPPORTED:
        raise ParseError(f"unsupported appinfo.vdf magic 0x{magic:08x}")
    reader.unpack("<I")  # universe
    strings = None
    if version >= 0x29:
        table = Reader(data, reader.unpack("<q"))
        strings = [table.cstring() for _ in range(table.unpack("<I"))]
    # after the size field: state, updated, token, sha1, change number, and
    # (0x28+) the sha1 of the binary data
    header = 4 + 4 + 8 + 20 + 4 + (20 if version >= 0x28 else 0)
    apps = {}
    while True:
        appid = reader.unpack("<I")
        if appid == 0:
            return apps
        size = reader.unpack("<I")
        end = reader.pos + size
        if end > len(data):
            raise ParseError(f"app {appid} runs past the end of the file")
        if appid in wanted:
            body = Reader(data, reader.pos + header)
            info = read_kv(body, strings).get("appinfo", {})
            common = info.get("common", {})
            if isinstance(common, dict):
                apps[appid] = common
        reader.pos = end


def installed_apps(root):
    """App ids with an ``appmanifest_*.acf`` in any Steam library of root."""
    libraries = {root}
    try:
        text = (root / "steamapps/libraryfolders.vdf").read_text(errors="replace")
        libraries |= {Path(p) for p in re.findall(r'"path"\s+"([^"]+)"', text)}
    except OSError:
        pass
    ids = set()
    for library in libraries:
        for manifest in (library / "steamapps").glob("appmanifest_*.acf"):
            match = re.fullmatch(r"appmanifest_(\d+)\.acf", manifest.name)
            if match:
                ids.add(int(match.group(1)))
    return ids


def manifest_apps(root):
    """App ids WiVRn already lists from Steam's VR manifest."""
    try:
        data = json.loads((root / "config/steamapps.vrmanifest").read_text())
    except (OSError, ValueError):
        return set()
    ids = set()
    for app in data.get("applications", []):
        key = str(app.get("app_key", ""))
        if app.get("launch_type") == "url" and key.startswith("steam.app."):
            try:
                ids.add(int(key[len("steam.app.") :]))
            except ValueError:
                pass
    return ids


def truthy(value):
    return str(value).strip() not in ("", "0")


def desktop_entry(root, appid, common):
    """Desktop entry text for one VR game."""
    name = str(common.get("name") or f"Steam app {appid}")
    name = name.replace("\\", "\\\\").replace("\n", " ")
    lines = [
        "[Desktop Entry]",
        "Type=Application",
        f"Name={name}",
        f"Exec=steam steam://rungameid/{appid}",
        "Categories=Game;X-WiVRn-VR;",
        # WiVRn's launcher ignores NoDisplay; keeps it out of desktop menus
        "NoDisplay=true",
    ]
    icon = root / "steam/games" / f"{common.get('clienticon', '')}.ico"
    if common.get("clienticon") and icon.is_file():
        lines.insert(4, f"Icon={icon}")
    return "\n".join(lines) + "\n"


def main():
    data_home = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--steam-root", type=Path, default=data_home / "Steam")
    parser.add_argument("--out", type=Path, default=data_home / "applications")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    root = args.steam_root

    appinfo = root / "appcache/appinfo.vdf"
    if not appinfo.is_file():
        print(f"no Steam app cache at {appinfo}, nothing to do", file=sys.stderr)
        return 0

    installed = installed_apps(root) - manifest_apps(root)
    try:
        commons = read_appinfo(appinfo, installed)
    except (ParseError, OSError) as error:
        # keep the existing entries: a half-written cache must not wipe them
        print(f"cannot read {appinfo}: {error}", file=sys.stderr)
        return 1

    entries = {}
    for appid, common in sorted(commons.items()):
        if str(common.get("type", "")).lower() not in ("game", "application"):
            continue
        if any(truthy(common.get(key, "")) for key in VR_KEYS):
            entries[f"{PREFIX}{appid}.desktop"] = desktop_entry(root, appid, common)
            print(f"{appid}\t{common.get('name')}")

    if args.dry_run:
        return 0
    args.out.mkdir(parents=True, exist_ok=True)
    for stale in args.out.glob(f"{PREFIX}*.desktop"):
        if stale.name not in entries:
            stale.unlink()
    for name, text in entries.items():
        target = args.out / name
        if not target.is_file() or target.read_text() != text:
            tmp = target.with_suffix(".tmp")
            tmp.write_text(text)
            tmp.replace(target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
