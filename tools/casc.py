"""Read-only reader of the installed WoW client's local CASC storage (nothing downloaded): its files by FileDataID.
.build.info -> build config -> encoding (content key -> encoded key) and root (FileDataID -> content key, enUS)
-> the local .idx (encoded key -> data.### and offset) -> BLTE."""
import glob, os, struct, zlib

WOW = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), *[".."] * 5))
DATA = os.path.join(WOW, "Data")


def blte(raw):
    assert raw[:4] == b"BLTE", "not BLTE"
    head = struct.unpack_from(">I", raw, 4)[0]
    if head:
        count = int.from_bytes(raw[9:12], "big")
        sizes = [struct.unpack_from(">I", raw, 12 + 24 * k)[0] for k in range(count)]
    else:
        sizes, head = [len(raw) - 8], 8
    out, pos = [], head
    for size in sizes:
        chunk, pos = raw[pos:pos + size], pos + size
        if chunk[:1] == b"N":
            out.append(chunk[1:])
        elif chunk[:1] == b"Z":
            out.append(zlib.decompress(chunk[1:]))
        else:
            raise IOError("BLTE chunk %r" % chunk[:1])
    return b"".join(out)


class CASC:
    def __init__(self, product="wowf"):
        rows = open(os.path.join(WOW, ".build.info"), encoding="utf-8").read().splitlines()
        head = [h.split("!")[0] for h in rows[0].split("|")]
        row = next(r for r in (dict(zip(head, line.split("|"))) for line in rows[1:]) if r.get("Product") == product)
        key = row["Build Key"]
        cfg = {}
        for line in open(os.path.join(DATA, "config", key[:2], key[2:4], key), encoding="utf-8"):
            if " = " in line:
                k, v = line.strip().split(" = ", 1)
                cfg[k] = v.split()
        self._index()
        self._encoding(bytes.fromhex(cfg["encoding"][1]))
        self._root(self.read(self.enc[bytes.fromhex(cfg["root"][0])]))

    def _index(self):
        latest = {}                     # bucket -> its newest .idx
        for f in glob.glob(os.path.join(DATA, "data", "*.idx")):
            n = os.path.basename(f)
            if n[:2] not in latest or n > os.path.basename(latest[n[:2]]):
                latest[n[:2]] = f
        self.idx = {}
        for f in latest.values():
            d = open(f, "rb").read()
            pos = (8 + struct.unpack_from("<I", d, 0)[0] + 15) & ~15
            size = struct.unpack_from("<I", d, pos)[0]
            for p in range(pos + 8, pos + 8 + size - 17, 18):
                lo = struct.unpack_from(">I", d, p + 10)[0]
                self.idx.setdefault(d[p:p + 9], ((d[p + 9] << 2) | (lo >> 30), lo & 0x3FFFFFFF,
                                                 struct.unpack_from("<I", d, p + 14)[0]))

    def read(self, ekey):
        arch, off, size = self.idx[ekey[:9]]
        with open(os.path.join(DATA, "data", "data.%03d" % arch), "rb") as f:
            f.seek(off + 30)            # (past the entry's own header)
            return blte(f.read(size - 30))

    def _encoding(self, ekey):
        d = self.read(ekey)
        ck, ek = d[3], d[4]
        page = struct.unpack_from(">H", d, 5)[0] * 1024
        count, espec = struct.unpack_from(">I", d, 9)[0], struct.unpack_from(">I", d, 18)[0]
        start = 22 + espec + count * 32
        self.enc = {}
        for k in range(count):
            p, end = start + k * page, start + (k + 1) * page
            while p < end and d[p]:
                self.enc[d[p + 6:p + 6 + ck]] = d[p + 6 + ck:p + 6 + ck + ek]
                p += 6 + ck + ek * d[p]

    def _root(self, d):
        assert d[:4] == b"TSFM", "root format"
        pos = struct.unpack_from("<I", d, 4)[0]
        self.fdid = {}
        while pos < len(d):
            n, locale, f1, f2 = struct.unpack_from("<IIII", d, pos)
            pos += 17
            ids = struct.unpack_from("<%di" % n, d, pos)
            keys = pos + 4 * n
            pos = keys + 16 * n + (0 if (f1 | f2) & 0x10000000 else 8 * n)   # (name hashes, unless none)
            if locale & 0x2:            # enUS (every-locale files carry it too)
                fd = -1
                for k in range(n):
                    fd += ids[k] + 1
                    self.fdid.setdefault(fd, d[keys + 16 * k:keys + 16 * k + 16])

    def file(self, fdid):
        return self.read(self.enc[self.fdid[fdid]])
