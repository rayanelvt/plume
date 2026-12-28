#!/usr/bin/env python3
"""Ajoute un LC_LOAD_DYLIB à un exécutable Mach-O 64 bits et lui donne l'allure du macOS récent : ajoute_dylib.py <exécutable> <chemin>"""
import struct, sys
f, nom = sys.argv[1], sys.argv[2].encode() + b"\0"
b = bytearray(open(f, "rb").read())
magie, _, _, _, n, taille, _, _ = struct.unpack_from("<8I", b)
assert magie == 0xFEEDFACF, "exécutable non reconnu"
debut, p = len(b), 32
for _ in range(n):
    cmd, t = struct.unpack_from("<2I", b, p)
    if cmd == 0x19:  # LC_SEGMENT_64
        for i in range(struct.unpack_from("<I", b, p + 64)[0]):
            pos = struct.unpack_from("<I", b, p + 72 + 80 * i + 48)[0]
            if pos: debut = min(debut, pos)
    # Les officiels changent de SDK d'un jour à l'autre ; avant 26, macOS donne à l'app l'ancienne allure.
    if cmd == 0x32: # LC_BUILD_VERSION
        print("sdk %d.%d" % (b[p + 18], b[p + 17])); struct.pack_into("<I", b, p + 16, max(0x1B0200, struct.unpack_from("<I", b, p + 16)[0]))
    p += t
t = (24 + len(nom) + 7) // 8 * 8
assert p == 32 + taille and p + t <= debut, "pas assez de place dans l'en-tête"
b[p:p + t] = struct.pack("<6I", 0xC, t, 24, 2, 0x10000, 0x10000) + nom.ljust(t - 24, b"\0")
struct.pack_into("<2I", b, 16, n + 1, taille + t)
open(f, "wb").write(b)
