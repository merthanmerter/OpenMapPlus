"""Cave entrances, read from the installed WoW Forever client: py tools/caves.py  (writes CavesData.lua)

The caves are OpenMap's (its Data/Forever Caves.lua: Blizzard's cave maps, named; CaveMinimap.lua: every other
underground place the minimap draws). Each one's WMO is the one placed in its continent's ADTs (MODF) that best
covers its box; its entrances are its portals between an outdoor group (MOGI flag 0x8) and an indoor one, their
centres placed in world yards as the client places the WMO."""
import math, os, re, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import casc

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OPENMAP = os.path.join(HERE, "..", "OpenMap", "Data", "Forever")
TILE = 1600 / 3                  # an ADT's side, yards
MID = 32 * TILE                  # the world's centre in placement coordinates
WDT = {0: 775971, 1: 782779}     # Azeroth.wdt, Kalimdor.wdt (FileDataIDs)
MERGE = 30                       # yards: portals nearer than this are one entrance
MOST = 4                         # a place with more ways in is a town or a ruin, not a cave
OUTDOOR = 0x8


def chunks(d):
    p = 0
    while p + 8 <= len(d):
        size = struct.unpack_from("<I", d, p + 4)[0]
        yield d[p:p + 4][::-1].decode("latin1"), d[p + 8:p + 8 + size]
        p += 8 + size


def openmap(name, pattern):
    src = open(os.path.join(OPENMAP, name), encoding="utf-8").read()
    return [m.groups() for m in re.finditer(pattern, src, re.M)]


def places():
    """(name or None, continent, minX, minY, maxX, maxY): named caves first"""
    num = r"([-\d.]+), ([-\d.]+), ([-\d.]+), ([-\d.]+)"
    out = [(n, int(c), *map(float, b)) for _, n, c, *b in
           openmap("Caves.lua", r'^\s*\[(\d+)\] = \{ "([^"]*)", (\d+), ' + num)]
    out += [(None, int(c), *map(float, b)) for c, *b in openmap("CaveMinimap.lua", r"^\s*\{ ([01]), " + num)]
    return out


def placements(c, fd):
    for tag, b in chunks(c.file(fd)):
        if tag == "MODF":
            for k in range(len(b) // 64):
                e = struct.unpack_from("<II3f3f6fHHHH", b, 64 * k)
                if e[14] & 0x8:          # (by FileDataID)
                    yield {"id": e[0], "uid": e[1], "pos": e[2:5], "rot": e[5:8], "ext": e[8:14],
                           "flags": e[14], "scale": e[17]}


def wmo(c, fd):
    w = dict(chunks(c.file(fd)))
    unpack = lambda tag, fmt: list(struct.iter_unpack(fmt, w.get(tag, b"")))
    return {"gflags": [g[0] for g in unpack("MOGI", "<I6fi")], "portals": unpack("MOPT", "<HH4f"),
            "verts": unpack("MOPV", "<3f"), "refs": unpack("MOPR", "<HHhH")}


def placer(m):
    """a WMO's own point (x, y, z up) -> world yards (X north, Y west)"""
    px, _, pz = m["pos"]
    s = m["scale"] / 1024 if m["flags"] & 0x4 and m["scale"] else 1
    r = math.radians(m["rot"][1])
    cr, sr = math.cos(r) * s, math.sin(r) * s
    return lambda x, y: (MID - pz - (x * cr - y * sr), MID - px - (x * sr + y * cr))


def world_box(m):
    e = m["ext"]
    return MID - e[5], MID - e[3], MID - e[2], MID - e[0]


def overlap(a, b):
    w, h = min(a[2], b[2]) - max(a[0], b[0]), min(a[3], b[3]) - max(a[1], b[1])
    return w * h if w > 0 and h > 0 else 0


def entrances(m, w):
    at, sides = placer(m), {}
    for p, g, _, _ in w["refs"]:
        sides.setdefault(p, set()).add(g)
    clusters = []
    for p, gs in sides.items():
        if len(gs) != 2 or sum(1 for g in gs if w["gflags"][g] & OUTDOOR) != 1:
            continue
        start, n = w["portals"][p][:2]
        vs = w["verts"][start:start + n]
        x, y = at(sum(v[0] for v in vs) / n, sum(v[1] for v in vs) / n)
        for cl in clusters:
            if math.hypot(x - cl[0] / cl[2], y - cl[1] / cl[2]) < MERGE:
                cl[0] += x; cl[1] += y; cl[2] += 1
                break
        else:
            clusters.append([x, y, 1])
    return [(sx / n, sy / n) for sx, sy, n in clusters]


def main():
    c = casc.CASC()
    maps = {}
    for cont, fd in WDT.items():
        b = dict(chunks(c.file(fd)))["MAID"]
        maps[cont] = [struct.unpack_from("<8I", b, 32 * i)[1] for i in range(4096)]   # obj0 ADT per tile
    tiles, done, rows = {}, set(), []
    for name, cont, *box in places():
        best, most = None, 0
        for i, fd in enumerate(maps[cont]):
            row, col = divmod(i, 64)
            if not fd or not overlap((MID - (row + 1) * TILE, MID - (col + 1) * TILE, MID - row * TILE, MID - col * TILE), box):
                continue
            if fd not in tiles:
                tiles[fd] = list(placements(c, fd))
            for m in tiles[fd]:
                b = world_box(m)
                o = overlap(b, box) / ((b[2] - b[0]) * (b[3] - b[1]) + (box[2] - box[0]) * (box[3] - box[1]))
                if o > most:
                    best, most = m, o
        if not best or best["uid"] in done:
            continue
        done.add(best["uid"])
        ents = entrances(best, wmo(c, best["id"]))
        if len(ents) <= MOST:
            rows += [(cont, x, y, name) for x, y in ents]
    lines = [
        "-- Cave entrances: { continent, x, y (world yards), name (Blizzard's cave maps') }, read from the installed",
        "-- client by tools/caves.py (each of OpenMap's caves' WMO, its portals from outdoors in). Generated; regenerate",
        "-- rather than edit.",
        "local _, ns = ...",
        "ns.CAVES = {",
    ]
    for cont, x, y, name in rows:
        lines.append("\t{ %d, %.1f, %.1f%s }," % (cont, x, y, ', "%s"' % name.replace('"', '\\"') if name else ""))
    lines.append("}")
    with open(os.path.join(HERE, "CavesData.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print(len(rows), "entrances")


if __name__ == "__main__":
    main()
