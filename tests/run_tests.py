"""Runs the tests in a fake client: python3 tests/run_tests.py <folder with the Goldwright .lua files>
The folder needs Data, Items1, Items2, Hist1, Hours1, Names and Goldwright (saved scan) .lua. Needs: pip install lupa"""
import sys, glob, os
from lupa import lua51
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def src(d, n):
    return open(sorted(glob.glob(f"{d}/{n}.lua") + glob.glob(f"{d}/*-{n}.lua"))[0], encoding="utf8").read()
def client(d):
    L = lua51.LuaRuntime()
    L.execute(open(f"{ROOT}/tests/wow_mock.lua").read())
    for n in ("Data", "Items1", "Items2", "Hist1", "Hours1", "Names", "Goldwright"): L.execute(src(d, n))
    L.execute("CL = {}")
    load = L.eval("function(s, n) local f = assert(loadstring(s, n)); f('Copperline', CL) end")
    for line in open(f"{ROOT}/Copperline/Copperline.toc"):
        line = line.strip()
        if line.endswith(".lua"): load(open(f"{ROOT}/Copperline/{line}").read(), line)
    L.execute("Mock.Fire('ADDON_LOADED', 'Copperline'); Mock.Fire('PLAYER_LOGIN')")
    n = lambda s: [int(x, 36) if x else None for x in s.split(",")]
    g = L.globals()
    h = [x for x in n(g.GoldwrightData.EU_PvP.hist[13468].A) if x]
    k = "EU_PvP:A"
    hp, hu = [n(x) for x in g.GoldwrightData.EU_PvP.hours[13463].A.split("/")]
    q = min(range(24), key=lambda s: sum(hu[(s - 1 + k) % 24] for k in range(4)))  # winter time: UTC + 1
    items = n(g.GoldwrightData.EU_PvP["items"][13463].A)
    P = g.GoldwrightData.EU_PvP
    def dev(k):  # price in the pack against the 7 days before its last day
        s, i = P.hist[k].A, P["items"][k]
        h, i = n(s) if s else [None] * 30, n(i.A) if i and i.A else []
        i += [None] * (9 - len(i))
        w = [x for x in h[22:29] if x]
        return (i, sum(w) / len(w), i[0] / (sum(w) / len(w)) - 1) if len(w) >= 5 and i[0] else None
    hits = [d for d in (dev(k) for k in P.hist.keys() if isinstance(k, int)) if d and (d[0][8] or 0) >= 500 and d[1] >= 100]
    L.globals().PY = L.table(sig_dream=dev(13463)[2], sig_lotus=dev(13468)[2], scan_checked=len(hits),
                             scan_high=sum(d[2] > 0.30 for d in hits), scan_low=sum(d[2] <= -0.15 for d in hits),
                             quiet=q, price_7=hp[6], units_0=hu[23], dream_sold=items[8] / 10, dream_7=items[5],
                             lotus_days=len(h), lotus_first=h[0], lotus_search=n(g.GoldwrightScans.searches[k][13468])[1],
                             arc_scan=n(g.GoldwrightScans.houses[k]["items"][12360])[0])
    return L
if __name__ == "__main__":
    d, bad = sys.argv[1], 0
    t = open(f"{ROOT}/tests/test_copperline.lua").read()
    for name in sorted(client(d).execute(t).keys()):
        L = client(d)
        try: L.execute(t)[name](); print("ok  ", name)
        except Exception as e: bad += 1; print("FAIL", name, str(e)[:400])
    sys.exit(bad > 0)
