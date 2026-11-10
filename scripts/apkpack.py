#!/usr/bin/env python3
"""Собирает неподписанный APK: берёт заготовку от `aapt2 link`, добавляет classes.dex
и перепаковывает архив с выравниванием (аналог zipalign -p 4).

Несжатые записи (resources.arsc, картинки, шрифты) выравниваются по 4 байта —
Android 11+ требует, чтобы resources.arsc лежал без сжатия и был выровнен.
"""
import sys
import zipfile

STORE_EXT = ('.arsc', '.png', '.jpg', '.jpeg', '.webp', '.gif', '.woff', '.woff2', '.ogg', '.mp3', '.mp4')
ALIGN = 4
FIXED_DATE = (1995, 11, 10, 19, 45, 0)  # для воспроизводимой сборки


def add(zout, name, data):
    zi = zipfile.ZipInfo(name, FIXED_DATE)
    zi.external_attr = 0o644 << 16
    zi.create_system = 0
    if name.lower().endswith(STORE_EXT):
        zi.compress_type = zipfile.ZIP_STORED
        offset = zout.fp.tell() + 30 + len(name.encode('utf-8'))
        zi.extra = b'\0' * ((ALIGN - offset % ALIGN) % ALIGN)
    else:
        zi.compress_type = zipfile.ZIP_DEFLATED
    zout.writestr(zi, data, compresslevel=9)


def main(base_apk, dex, out_apk):
    with zipfile.ZipFile(base_apk) as zin, zipfile.ZipFile(out_apk, 'w') as zout:
        names = [n for n in zin.namelist() if not n.endswith('/') and not n.startswith('META-INF/')]
        # привычный порядок: манифест, код, ресурсы, остальное
        order = {'AndroidManifest.xml': 0, 'resources.arsc': 2}
        add(zout, 'AndroidManifest.xml', zin.read('AndroidManifest.xml'))
        with open(dex, 'rb') as f:
            add(zout, 'classes.dex', f.read())
        for n in sorted(names, key=lambda n: (order.get(n, 3), n)):
            if n != 'AndroidManifest.xml':
                add(zout, n, zin.read(n))
    # самопроверка выравнивания
    with zipfile.ZipFile(out_apk) as z, open(out_apk, 'rb') as f:
        for zi in z.infolist():
            if zi.compress_type == zipfile.ZIP_STORED:
                f.seek(zi.header_offset + 26)
                n, e = int.from_bytes(f.read(2), 'little'), int.from_bytes(f.read(2), 'little')
                assert (zi.header_offset + 30 + n + e) % ALIGN == 0, 'не выровнено: ' + zi.filename
        assert z.testzip() is None


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit('usage: apkpack.py <base.apk от aapt2> <classes.dex> <out.apk>')
    main(*sys.argv[1:])
