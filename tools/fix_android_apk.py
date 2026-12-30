#!/usr/bin/env python3
"""
Godot 4.8 簡易書き出し(use_gradle_build=false)で発生する
AndroidManifest.xml の provider authority 重複バグを修正し、
zipalign(16KBページ整列) + apksigner(v1/v2/v3署名) + 検証まで行うツール。

使い方:
  python3 tools/fix_android_apk.py <apk_path> <keystore_path> [store_pass] [key_alias] [key_pass]
"""
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile


def find_build_tool(name: str) -> str:
    sdk_roots = [
        os.environ.get("ANDROID_HOME", ""),
        os.environ.get("ANDROID_SDK_ROOT", ""),
        "/opt/android-sdk",
        "/usr/local/lib/android/sdk",
    ]
    for root in sdk_roots:
        if not root or not os.path.isdir(root):
            continue
        candidates = sorted(glob.glob(os.path.join(root, "build-tools", "*", name)), reverse=True)
        for c in candidates:
            if os.access(c, os.X_OK):
                return c
    found = shutil.which(name)
    if found:
        return found
    raise RuntimeError(f"Android build tool not found: {name}")


def patch_manifest_duplicate_authority(manifest_bytes: bytes, target_occ: int = 0) -> tuple[bytes, bool]:
    """
    UTF-16LE文字列プール内の重複した 'fileprovider' (12文字) のうち
    InitializationProvider 側だけを同じ文字数の 'initprovider' (12文字) へ置換する。
    文字数・バイト長が完全に同一のため、AXMLのオフセット構造を一切壊さない。
    """
    old_u16 = "fileprovider".encode("utf-16le")
    new_u16 = "initprovider".encode("utf-16le")
    assert len(old_u16) == len(new_u16)

    positions = []
    idx = 0
    while True:
        p = manifest_bytes.find(old_u16, idx)
        if p == -1:
            break
        positions.append(p)
        idx = p + len(old_u16)

    if len(positions) < 2:
        return manifest_bytes, False

    buf = bytearray(manifest_bytes)
    p = positions[target_occ]
    buf[p : p + len(new_u16)] = new_u16
    return bytes(buf), True


def repack_apk(src_apk: str, dst_apk: str) -> bool:
    patched = False
    with zipfile.ZipFile(src_apk, "r") as zin, zipfile.ZipFile(dst_apk, "w") as zout:
        for info in zin.infolist():
            name = info.filename
            # 古い署名メタデータは apksigner で再署名するため除外
            if name.startswith("META-INF/") and (
                name.endswith(".SF") or name.endswith(".RSA") or name.endswith(".DSA") or name.endswith(".EC") or name == "META-INF/MANIFEST.MF"
            ):
                continue
            data = zin.read(name)
            if name == "AndroidManifest.xml":
                data, patched = patch_manifest_duplicate_authority(data)

            new_info = zipfile.ZipInfo(filename=name, date_time=info.date_time)
            new_info.compress_type = info.compress_type
            new_info.external_attr = info.external_attr
            new_info.create_system = info.create_system
            zout.writestr(new_info, data, compress_type=info.compress_type)
    return patched


def verify_authorities(aapt2: str, apk_path: str) -> list[str]:
    out = subprocess.check_output(
        [aapt2, "dump", "xmltree", apk_path, "--file", "AndroidManifest.xml"],
        text=True,
        stderr=subprocess.STDOUT,
    )
    auths = re.findall(r'authorities\(0x01010018\)="([^"]+)"', out)
    return auths


def main() -> None:
    if len(sys.argv) < 3:
        print("Usage: fix_android_apk.py <apk_path> <keystore_path> [store_pass] [key_alias] [key_pass]", file=sys.stderr)
        sys.exit(2)

    apk_path = os.path.abspath(sys.argv[1])
    keystore = os.path.abspath(sys.argv[2])
    store_pass = sys.argv[3] if len(sys.argv) > 3 else "android"
    key_alias = sys.argv[4] if len(sys.argv) > 4 else "androiddebugkey"
    key_pass = sys.argv[5] if len(sys.argv) > 5 else "android"

    zipalign = find_build_tool("zipalign")
    apksigner = find_build_tool("apksigner")
    aapt2 = find_build_tool("aapt2")

    before_auths = verify_authorities(aapt2, apk_path)
    print(f"Authorities before fix: {before_auths}")

    with tempfile.TemporaryDirectory() as td:
        repacked = os.path.join(td, "repacked.apk")
        aligned = os.path.join(td, "aligned.apk")

        patched = repack_apk(apk_path, repacked)
        if not patched:
            print("No duplicate 'fileprovider' authority found; re-aligning and signing anyway.")

        subprocess.run([zipalign, "-P", "16", "-f", "4", repacked, aligned], check=True)
        subprocess.run(
            [
                apksigner,
                "sign",
                "--ks", keystore,
                "--ks-pass", f"pass:{store_pass}",
                "--ks-key-alias", key_alias,
                "--key-pass", f"pass:{key_pass}",
                "--v1-signing-enabled", "true",
                "--v2-signing-enabled", "true",
                "--v3-signing-enabled", "true",
                "--out", apk_path,
                aligned,
            ],
            check=True,
        )

    # 検証：重複なし＋16KB整列＋署名正常
    after_auths = verify_authorities(aapt2, apk_path)
    print(f"Authorities after fix:  {after_auths}")
    if len(after_auths) != len(set(after_auths)):
        raise RuntimeError(f"Duplicate authorities still remain: {after_auths}")

    subprocess.run([zipalign, "-c", "-P", "16", "4", apk_path], check=True)
    subprocess.run([apksigner, "verify", "--verbose", apk_path], check=True)
    print("APK fix, 16KB alignment, and v1/v2/v3 signing verified successfully!")


if __name__ == "__main__":
    main()
