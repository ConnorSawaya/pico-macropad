"""Draws the app's icon, a little 3D macro pad, as a layered .icon bundle (Icon Composer's format).

Every layer has a colour and, for macOS's tinted icon style, a brightness ("tint"): that is what keeps it readable in
one colour. Run:  pip install shapely  then  python3 app/icon.py  then  app/build.sh install"""
import json, pathlib, math, colorsys, shutil
HERE = pathlib.Path(__file__).parent
def rgb(h, s=.82, v=1.0): r,g,b = colorsys.hsv_to_rgb(h % 1, s, v); return f"srgb:{r:.4f},{g:.4f},{b:.4f},1"
def gray(v, a=1): return f"extended-gray:{v:.3f},{a}"
def svg(body, extra=""): return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{extra}{body}</svg>'
def rr(x, y, w, h, r): return f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{r:.1f}" fill="#fff"/>'
def icon(name, bg, bg_t, groups):
    d = HERE / f"{name}.icon"; shutil.rmtree(d, ignore_errors=True); (d / "Assets").mkdir(parents=True); G = []
    for gi, g in enumerate(groups):
        L = []
        for li, l in enumerate(g["layers"]):
            f = f"g{gi}l{li}.svg"; (d / "Assets" / f).write_text(svg(l["svg"], l.get("defs", "")))
            o = {"image-name": f, "name": f[:-4], "glass": l.get("glass", True)}
            fs = [{"value": l["fill"]}] if "fill" in l else []
            if "tint" in l: fs.append({"appearance": "tinted", "value": {"solid": gray(l["tint"])}})
            if fs: o["fill-specializations"] = fs
            if "opacity" in l: o["opacity"] = l["opacity"]
            L.append(o)
        G.append({"layers": L, "shadow": g.get("shadow", {"kind": "neutral", "opacity": .5}), "translucency": g.get("translucency", {"enabled": False, "value": .5}), **({"specular": True} if g.get("specular", True) else {"specular": False})})
    spec = {"fill-specializations": [{"value": bg}, {"appearance": "tinted", "value": bg_t}], "groups": G, "supported-platforms": {"squares": ["macOS"]}}
    (d / "icon.json").write_text(json.dumps(spec, indent=1))
DARK = {"linear-gradient": ["srgb:0.17,0.16,0.24,1", "srgb:0.035,0.03,0.07,1"]}; DARK_T = {"linear-gradient": [gray(.20), gray(.04)]}
def fill(c1, c2=None): return {"linear-gradient": [c1, c2]} if c2 else {"automatic-gradient": c1}
from shapely.geometry import MultiPoint


def build(name, n, K, gap, scale, lit=None, cy=520, keyh=70, slabh=52, pal=(.56, .30), pressed=30, ratio=.60, edge=.13, halo=True):
    def iso(u, v, z): return (512 + (u - v) * scale, cy + (u + v) * scale * ratio - z)
    def quad(u0, u1, v0, v1, z, rad):
        o = []
        for cu, cv, a0 in ((u1 - rad, v0 + rad, -90), (u1 - rad, v1 - rad, 0), (u0 + rad, v1 - rad, 90), (u0 + rad, v0 + rad, 180)):
            for k in range(11):
                a = math.radians(a0 + k * 9); o.append(iso(cu + rad * math.cos(a), cv + rad * math.sin(a), z))
        return o
    path = lambda p, f="#fff": '<path d="M' + " L".join(f"{x:.1f} {y:.1f}" for x, y in p) + f' Z" fill="{f}"/>'
    hull = lambda a, b: list(MultiPoint(a + b).convex_hull.exterior.coords)[:-1]
    def box(u0, u1, v0, v1, z0, z1, rad): return hull(quad(u0, u1, v0, v1, z0, rad), quad(u0, u1, v0, v1, z1, rad))
    def right(u0, u1, v0, v1, z0, z1, rad):        # the side that faces away from the light
        m = [iso(u1 - rad + rad * math.cos(math.radians(a)), v1 - rad + rad * math.sin(math.radians(a)), z) for z in (z0, z1) for a in range(0, 46, 5)]
        m += [iso(u1 - rad + rad * math.cos(math.radians(a)), v0 + rad + rad * math.sin(math.radians(a)), z) for z in (z0, z1) for a in range(-45, 1, 5)]
        return list(MultiPoint(m).convex_hull.exterior.coords)[:-1]
    half = (n * K + (n - 1) * gap) / 2; H = half + edge; top = slabh; hexof = lambda h, s, v: "#%02x%02x%02x" % tuple(round(255 * c) for c in colorsys.hsv_to_rgb(h % 1, s, v))
    order = sorted(((i, j) for i in range(n) for j in range(n)), key=lambda q: q[0] + q[1]); tops, sides, darks = [], [], []
    for i, j in order:
        u0, v0 = -half + i * (K + gap), -half + j * (K + gap); d = (i + j) / (2 * n - 2); h = pal[0] + pal[1] * d; on = (i, j) == lit; kh = keyh - (pressed if on else 0); r = K * .2
        tops.append({"svg": path(quad(u0, u0 + K, v0, v0 + K, top + kh, r)), "fill": {"solid": "srgb:1,1,1,1"} if on else fill(rgb(h, .42), rgb(h, .72)), "tint": 1.0 if on or lit is None and d == 0 else .98 - .30 * d if lit is None else .74 - .22 * d})
        sides.append({"svg": path(box(u0, u0 + K, v0, v0 + K, top, top + kh, r)), "fill": {"solid": rgb(h, .88, .74)}, "tint": .37 - .07 * d, "glass": False})
        darks.append({"svg": path(right(u0, u0 + K, v0, v0 + K, top, top + kh, r)), "fill": {"solid": rgb(h, .95, .50)}, "tint": .19 - .03 * d, "glass": False})
    grad = f'<defs><linearGradient id="g" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="{hexof(pal[0]-.04,.65,1)}"/><stop offset=".5" stop-color="{hexof(pal[0]+pal[1]*.55,.6,1)}"/><stop offset="1" stop-color="{hexof(pal[0]+pal[1]*1.05,.6,1)}"/></linearGradient><radialGradient id="r" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#fff" stop-opacity=".9"/><stop offset=".55" stop-color="#fff" stop-opacity=".28"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient></defs>'
    B = .20
    # Keys nearer the viewer cover the ones behind, so they come first. All in one group: an icon may have four at most.
    G = [{"layers": [x[k] for s in range(2 * n - 2, -1, -1) for x in (tops, darks, sides) for k, q in enumerate(order) if q[0] + q[1] == s], "shadow": {"kind": "none", "opacity": 0}}]
    G.append({"layers": [{"svg": path(quad(-H, H, -H, H, top, B)), "fill": fill("srgb:0.23,0.22,0.31,1", "srgb:0.13,0.12,0.19,1"), "tint": .17},
        {"svg": path(box(-H, H, -H, H, 0, top, B)), "fill": {"solid": "srgb:0.085,0.08,0.13,1"}, "tint": .09, "glass": False},
        {"svg": path(box(-H, H, -H, H, -30, 0, B), "url(#g)"), "defs": grad, "tint": .95, "glass": False},
        {"svg": path(box(-H, H, -H, H, -30 - slabh, -30, B)), "fill": {"solid": "srgb:0.07,0.065,0.11,1"}, "tint": .075, "glass": False}], "shadow": {"kind": "neutral", "opacity": .9}})
    if halo:                                      # a soft pool of light: stacked faint ellipses, since the icon format flattens blurs
        E_ = lambda cx, cy_, rx, ry, col, n, o: "".join(f'<ellipse cx="{cx}" cy="{cy_}" rx="{rx * (1 - k / n) ** .8:.0f}" ry="{ry * (1 - k / n) ** .8:.0f}" fill="{col}" fill-opacity="{o}"/>' for k in range(n))
        G.append({"layers": [{"svg": E_(512, cy + 150, 640, 420, hexof(pal[0] + pal[1] * .55, .72, .95), 34, .020), "glass": False}], "shadow": {"kind": "none", "opacity": 0}, "specular": False})
    icon(name, {"linear-gradient": ["srgb:0.13,0.11,0.24,1", "srgb:0.03,0.02,0.07,1"]}, {"linear-gradient": [gray(.15), gray(.03)]}, G)


if __name__ == "__main__":
    build("MacroPad", 3, .60, .11, 211, cy=520, keyh=74, edge=.12, slabh=50)
