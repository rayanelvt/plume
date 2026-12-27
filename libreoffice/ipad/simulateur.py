"""Rend les bibliothèques de l'iPad utilisables dans le simulateur (même processeur) : seule l'étiquette de plateforme change."""
import glob, struct, sys, mmap
n = 0
for f in glob.glob(sys.argv[1] + "/*"):
    with open(f, "r+b") as h:
        m = mmap.mmap(h.fileno(), 0); p = 0
        while (p := m.find(b"\xcf\xfa\xed\xfe", p)) >= 0:
            cpu, _, genre, nb = struct.unpack_from("<4I", m, p + 4); q = p + 32
            if cpu == 0x100000C and genre == 1 and nb < 100:
                for _ in range(nb):
                    c, l = struct.unpack_from("<2I", m, q)
                    if c == 0x32 and struct.unpack_from("<I", m, q + 8)[0] == 2: struct.pack_into("<I", m, q + 8, 7); n += 1
                    elif c == 0x25: print("ancienne étiquette :", f); break
                    if l < 8: break
                    q += l
            p += 4
        m.close()
print("objets préparés pour le simulateur :", n)
