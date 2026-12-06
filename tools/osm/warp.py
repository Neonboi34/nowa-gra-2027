import math

import numpy as np

from geo import to_real

BASE = 1.0 / 25.0

PLAZAS = [
    {"name": "Rynek Kościuszki", "city": "Białystok", "lat": 53.1323229, "lon": 23.1595231, "scale": 0.5, "core": 230.0},
    {"name": "Plac Ratuszowy", "city": "Bielsk Podlaski", "osm": "r7186784", "lat": 52.7708641, "lon": 23.1921948, "scale": 0.5, "core": 100.0},
    {"name": "Rynek 11 Listopada", "city": "Choroszcz", "osm": "r11330719", "lat": 53.1423434, "lon": 22.9881855, "scale": 0.5, "core": 125.0},
]


class Center:
    def __init__(self, name, x, z, scale, core, kind):
        self.name = name
        self.x = x
        self.z = z
        self.s = scale
        self.rc = core
        self.rt = core * 1.8
        self.kind = kind
        t = 1.0
        self.g_rt = self.s * self.rc + (self.rt - self.rc) * (self.s * t + (BASE - self.s) * (t ** 3 - t ** 4 / 2.0))

    def g(self, r):
        out = np.empty_like(r)
        a = r <= self.rc
        out[a] = self.s * r[a]
        b = (r > self.rc) & (r < self.rt)
        t = (r[b] - self.rc) / (self.rt - self.rc)
        out[b] = self.s * self.rc + (self.rt - self.rc) * (self.s * t + (BASE - self.s) * (t ** 3 - t ** 4 / 2.0))
        c = r >= self.rt
        out[c] = self.g_rt + BASE * (r[c] - self.rt)
        return out

    def scale_at(self, r):
        if r <= self.rc:
            return self.s
        if r >= self.rt:
            return BASE
        t = (r - self.rc) / (self.rt - self.rc)
        sm = t * t * (3 - 2 * t)
        return self.s + (BASE - self.s) * sm

    def core_game_radius(self):
        return self.s * self.rc


class Warp:
    def __init__(self, centers):
        self.centers = centers

    def apply(self, xy):
        xy = np.asarray(xy, dtype=float)
        out = xy * BASE
        for c in self.centers:
            dx = xy[:, 0] - c.x
            dz = xy[:, 1] - c.z
            r = np.hypot(dx, dz)
            safe = np.where(r < 1e-9, 1.0, r)
            disp = c.g(r) - BASE * r
            out[:, 0] += dx / safe * disp
            out[:, 1] += dz / safe * disp
        return out

    def point(self, x, z):
        p = self.apply(np.array([[x, z]]))
        return float(p[0, 0]), float(p[0, 1])

    def local_scale(self, x, z):
        best = BASE
        extra = 0.0
        for c in self.centers:
            v = c.scale_at(math.hypot(x - c.x, z - c.z))
            if c.kind == "plaza":
                extra += v - BASE
            else:
                best = max(best, v)
        return best + extra

    def game_center(self, c):
        return self.point(c.x, c.z)


def centers_from_places(places):
    out = []
    for p in places:
        kind = p["type"]
        pop = p.get("population", 0)
        if kind == "city":
            core = max(2500.0, min(9000.0, math.sqrt(max(pop, 50000)) * 9.0))
            out.append(Center(p["name"], p["x"], p["z"], 1.0 / 5.0, core, "city"))
        elif kind == "town":
            core = max(700.0, min(2500.0, math.sqrt(max(pop, 3000)) * 9.0))
            out.append(Center(p["name"], p["x"], p["z"], 1.0 / 10.0, core, "town"))
        elif kind == "village" and pop >= 1500:
            out.append(Center(p["name"], p["x"], p["z"], 1.0 / 16.0, 500.0, "village"))
    hosts = {c.name: c for c in out if c.kind in ("city", "town")}
    for pl in PLAZAS:
        host = hosts.get(pl["city"])
        if host is None:
            continue
        px, pz = to_real(pl["lat"], pl["lon"])
        hs = host.scale_at(math.hypot(px - host.x, pz - host.z))
        out.append(Center(pl["name"], px, pz, pl["scale"] - hs + BASE, pl["core"], "plaza"))
    return out
