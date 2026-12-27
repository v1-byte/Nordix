#!/usr/bin/env python3
"""Kemas ulang debian-rootfs.bin agar bisa diekstrak di Android.

Aplikasi Android tidak boleh membuat hard link atau device node. Skrip ini
mengganti hard link dengan salinan berkas, membuang device node (/dev sudah
di-bind proot), lalu memperbarui SHA-256 di LinuxEnv.kt.
"""
import copy, gzip, hashlib, pathlib, tarfile

APP = pathlib.Path(__file__).resolve().parent.parent / "android/app/src/main"
ASSET = APP / "assets/debian-rootfs.bin"
KOTLIN = APP / "kotlin/tech/frostbyte/frosttheme/LinuxEnv.kt"


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    with tarfile.open(ASSET) as src:
        members = src.getmembers()
        if not any(m.islnk() or m.isdev() for m in members):
            print("Sudah bersih, tidak ada yang diubah.")
            return
        old = sha256(ASSET)
        code = KOTLIN.read_text()
        if old not in code:
            raise SystemExit("SHA rootfs lama tidak ada di LinuxEnv.kt; dibatalkan.")
        tmp = ASSET.with_suffix(".tmp")
        with open(tmp, "wb") as raw, gzip.GzipFile(fileobj=raw, mode="wb", filename="", mtime=0) as gz:
            with tarfile.open(fileobj=gz, mode="w", format=tarfile.GNU_FORMAT) as dst:
                for m in members:
                    if m.isdev():
                        continue
                    if m.islnk():
                        target = src.getmember(m.linkname)
                        out = copy.copy(target)
                        out.name = m.name
                        dst.addfile(out, src.extractfile(target))
                    else:
                        dst.addfile(m, src.extractfile(m) if m.isreg() else None)
    tmp.replace(ASSET)
    new = sha256(ASSET)
    KOTLIN.write_text(code.replace(old, new))
    print(f"Selesai. SHA-256 baru: {new}")


if __name__ == "__main__":
    main()
