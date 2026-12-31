#!/usr/bin/env python3
"""
逆さ葬のアリス OTA自動更新用パック生成スクリプト。
- scripts/**/*.gd, scenes/**/*.tscn|.tres を Godot 4 PCK v2 形式の code_patch.pck にまとめる
- assets/placeholder の絵を、10個のまとめ art/art_NNof10.zip にする(1枚ずつ送ると、更新が途中で切れやすいため。広げるのは scripts/systems/art_pack.gd)
- code_patch.pck, art/*.zip, data/**/*.json, assets/(sounds|music|title) の SHA-256 を data_manifest.json に記録する
"""
import datetime
import hashlib
import json
import os
import struct
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_MANIFEST = os.path.join(ROOT, "data_manifest.json")
OUT_PCK = os.path.join(ROOT, "code_patch.pck")
OUT_ART = os.path.join(ROOT, "art")
ART_PACKS = 10


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def align_up(n: int, align: int) -> int:
    rem = n % align
    return n if rem == 0 else n + (align - rem)


def _find_godot_bin() -> str:
    env_bin = os.environ.get("GODOT_BIN", "").strip()
    if env_bin and os.path.isfile(env_bin):
        return env_bin
    for cand in (
        "/home/antigravity/.local/bin/godot",
        "/usr/local/bin/godot",
        "/usr/bin/godot",
    ):
        if os.path.isfile(cand):
            return cand
    return ""


def build_code_patch_pck() -> int:
    godot_bin = _find_godot_bin()
    if godot_bin:
        import subprocess
        import tempfile
        tmp_pck = os.path.join(tempfile.gettempdir(), "sakasasou_ota_patch.pck")
        if os.path.exists(tmp_pck):
            os.remove(tmp_pck)
        res = subprocess.run(
            [godot_bin, "--headless", "--path", ROOT, "--export-pack", "OTA", tmp_pck],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
        if res.returncode == 0 and os.path.isfile(tmp_pck) and os.path.getsize(tmp_pck) > 1024:
            with open(tmp_pck, "rb") as f:
                new_bytes = f.read()
            os.remove(tmp_pck)
            if os.path.isfile(OUT_PCK):
                with open(OUT_PCK, "rb") as f:
                    if f.read() == new_bytes:
                        return 1
            with open(OUT_PCK, "wb") as f:
                f.write(new_bytes)
            return 1
        print("Warning: Godot --export-pack OTA failed, falling back to Python PCK builder:", res.stdout[-300:])

    entries = []
    for top in ("scripts", "scenes"):
        base = os.path.join(ROOT, top)
        if not os.path.isdir(base):
            continue
        for dp, dns, fns in os.walk(base):
            dns.sort()
            for fn in sorted(fns):
                low = fn.lower()
                if low.endswith((".gd", ".tscn", ".tres")):
                    full = os.path.join(dp, fn)
                    rel = os.path.relpath(full, ROOT).replace("\\", "/")
                    with open(full, "rb") as f:
                        data = f.read()
                    entries.append((rel, data))

    dir_size = 0
    prepared = []
    for rel, data in entries:
        raw_path = rel.encode("utf-8")
        padded_len = align_up(len(raw_path), 4)
        padded_path = raw_path + b"\x00" * (padded_len - len(raw_path))
        md5 = hashlib.md5(data).digest()
        dir_size += 4 + padded_len + 8 + 8 + 16 + 4
        prepared.append((padded_path, data, md5))

    header_plus_dir = 100 + dir_size
    file_base = align_up(header_plus_dir, 16)

    buf = bytearray()
    buf.extend(b"GDPC")
    # Format v2, Engine 4.8.0, flags=0, file_base, 16 reserved uint32s, file_count
    buf.extend(struct.pack("<IIIIIQ", 2, 4, 8, 0, 0, file_base))
    buf.extend(b"\x00" * 64)
    buf.extend(struct.pack("<I", len(prepared)))

    rel_offset = 0
    blobs = bytearray()
    for padded_path, data, md5 in prepared:
        buf.extend(struct.pack("<I", len(padded_path)))
        buf.extend(padded_path)
        buf.extend(struct.pack("<QQ", rel_offset, len(data)))
        buf.extend(md5)
        buf.extend(struct.pack("<I", 0))
        blobs.extend(data)
        pad = align_up(len(data), 16) - len(data)
        if pad:
            blobs.extend(b"\x00" * pad)
        rel_offset += len(data) + pad

    if len(buf) < file_base:
        buf.extend(b"\x00" * (file_base - len(buf)))
    buf.extend(blobs)

    new_bytes = bytes(buf)
    if os.path.isfile(OUT_PCK):
        with open(OUT_PCK, "rb") as f:
            if f.read() == new_bytes:
                return len(prepared)
    with open(OUT_PCK, "wb") as f:
        f.write(new_bytes)
    return len(prepared)


def build_art_packs() -> None:
    """絵を名前で10組に分けて固める。中身が同じなら、いつ作っても同じファイルになる。"""
    src = os.path.join(ROOT, "assets/placeholder")
    groups = {i: [] for i in range(ART_PACKS)}
    for fn in sorted(os.listdir(src)):
        if fn.endswith(".png"):
            groups[int(hashlib.md5(fn.encode()).hexdigest()[:6], 16) % ART_PACKS].append(fn)
    os.makedirs(OUT_ART, exist_ok=True)
    for old in os.listdir(OUT_ART):
        if old.startswith("art_") and old.endswith(".zip"):
            os.remove(os.path.join(OUT_ART, old))
    for i, names in groups.items():
        with zipfile.ZipFile(os.path.join(OUT_ART, f"art_{i:02d}of{ART_PACKS}.zip"), "w", zipfile.ZIP_STORED) as z:
            for fn in names:
                info = zipfile.ZipInfo(fn, (2026, 1, 1, 0, 0, 0))
                with open(os.path.join(src, fn), "rb") as f:
                    z.writestr(info, f.read())


def collect_files() -> dict:
    files = {}
    if os.path.isfile(OUT_PCK):
        files["code_patch.pck"] = {
            "sha256": sha256_file(OUT_PCK),
            "size": os.path.getsize(OUT_PCK),
        }

    for fn in sorted(os.listdir(OUT_ART)):
        if fn.endswith(".zip"):
            full = os.path.join(OUT_ART, fn)
            files["art/" + fn] = {"sha256": sha256_file(full), "size": os.path.getsize(full)}

    # data/**/*.json
    data_dir = os.path.join(ROOT, "data")
    if os.path.isdir(data_dir):
        for dp, dns, fns in os.walk(data_dir):
            dns.sort()
            for fn in sorted(fns):
                if fn.lower().endswith(".json"):
                    full = os.path.join(dp, fn)
                    rel = os.path.relpath(full, ROOT).replace("\\", "/")
                    files[rel] = {
                        "sha256": sha256_file(full),
                        "size": os.path.getsize(full),
                    }

    # assets/(sounds|music|title) の実ファイル（.import や svg は除く）
    for sub, exts in (
        ("assets/sounds", (".wav", ".ogg")),
        ("assets/music", (".ogg", ".wav")),
        ("assets/title", (".png",)),
    ):
        base = os.path.join(ROOT, sub)
        if not os.path.isdir(base):
            continue
        for fn in sorted(os.listdir(base)):
            full = os.path.join(base, fn)
            if os.path.isfile(full) and fn.lower().endswith(exts):
                rel = os.path.relpath(full, ROOT).replace("\\", "/")
                files[rel] = {
                    "sha256": sha256_file(full),
                    "size": os.path.getsize(full),
                }
    return files


def main() -> None:
    count = build_code_patch_pck()
    build_art_packs()
    files = collect_files()

    # 既存マニフェストとファイル内容が完全に同じならタイムスタンプを変えない
    if os.path.isfile(OUT_MANIFEST):
        try:
            with open(OUT_MANIFEST, "r", encoding="utf-8") as f:
                old = json.load(f)
            if old.get("files") == files:
                print(f"OTA manifest up to date ({len(files)} entries, {count} code/scene files in PCK).")
                return
        except Exception:
            pass

    now = datetime.datetime.now(datetime.timezone.utc)
    manifest = {
        "schema_version": 1,
        "version": now.strftime("stage9-%Y%m%d-%H%M%S"),
        "updated_at": now.isoformat(),
        "files": files,
    }
    with open(OUT_MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"Generated data_manifest.json ({len(files)} entries) and code_patch.pck ({count} files).")


if __name__ == "__main__":
    main()
