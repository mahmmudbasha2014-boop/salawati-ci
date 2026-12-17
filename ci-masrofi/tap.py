import os, sys, re, subprocess
xml_path, needle = sys.argv[1], sys.argv[2]
idx = int(sys.argv[3]) if len(sys.argv) > 3 else 0
data = open(xml_path, encoding='utf-8', errors='replace').read()
nodes = re.findall(r'<node[^>]*>', data)
hits = []
for n in nodes:
    m = re.search(r'text="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not m or not b:
        continue
    if needle in m.group(1):
        x1, y1, x2, y2 = map(int, b.groups())
        hits.append((m.group(1), (x1 + x2) // 2, (y1 + y2) // 2, x2 - x1, y2 - y1))
if not hits:
    print("TAP_NOMATCH " + needle)
    sys.exit(2)
text, cx, cy, w, h = hits[min(idx, len(hits) - 1)]
print("TAP %r center=(%d,%d) size=%dx%d hits=%d" % (text, cx, cy, w, h, len(hits)))
if os.environ.get("DRY"):
    sys.exit(0)
if w == 0 or h == 0:
    print("TAP_ZERO_SIZE")
    sys.exit(3)
subprocess.run(["adb", "shell", "input", "tap", str(cx), str(cy)], check=False)
