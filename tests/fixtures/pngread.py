# Reads a PNG (8 bits a channel, not interlaced) with the standard library alone and says its size and how many of
# its pixels are near black, near the fixture's blue and near its red: `python pngread.py file.png`.
import struct, sys, zlib

data = open(sys.argv[1], "rb").read()
assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
at, idat, head = 8, b"", None
while at < len(data):
    n, kind = struct.unpack(">I4s", data[at:at + 8])
    if kind == b"IHDR": head = struct.unpack(">IIBBBBB", data[at + 8:at + 21])
    if kind == b"IDAT": idat += data[at + 8:at + 8 + n]
    at += 12 + n
w, h, depth, colour, _, _, interlace = head
assert depth == 8 and interlace == 0 and colour in (2, 6), head
bpp = 3 if colour == 2 else 4
raw, stride, prev = zlib.decompress(idat), w * bpp, bytearray(w * bpp)
black = blue = red = 0
for y in range(h):
    f, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
    for i in range(stride):
        a = line[i - bpp] if i >= bpp else 0
        b, c = prev[i], (prev[i - bpp] if i >= bpp else 0)
        if f == 1: line[i] = (line[i] + a) & 255
        elif f == 2: line[i] = (line[i] + b) & 255
        elif f == 3: line[i] = (line[i] + (a + b) // 2) & 255
        elif f == 4:
            p = a + b - c
            pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
            line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
    for x in range(0, stride, bpp):
        r, g, bl = line[x], line[x + 1], line[x + 2]
        if r < 30 and g < 30 and bl < 30: black += 1
        elif abs(r - 40) < 20 and abs(g - 90) < 20 and abs(bl - 200) < 20: blue += 1
        elif abs(r - 220) < 20 and abs(g - 30) < 20 and abs(bl - 30) < 20: red += 1
    prev = line
print("png", w, h, "black", black, "blue", blue, "red", red)
