import math

SCALE = 25.0
ORIGIN_E = 500000.0
ORIGIN_N = 500000.0

_A = 6378137.0
_F = 1.0 / 298.257222101
_E2 = _F * (2.0 - _F)
_EP2 = _E2 / (1.0 - _E2)
_K0 = 0.9993
_LON0 = math.radians(19.0)
_FE = 500000.0
_FN = -5300000.0

_E4 = _E2 * _E2
_E6 = _E4 * _E2
_M1 = 1.0 - _E2 / 4.0 - 3.0 * _E4 / 64.0 - 5.0 * _E6 / 256.0
_M2 = 3.0 * _E2 / 8.0 + 3.0 * _E4 / 32.0 + 45.0 * _E6 / 1024.0
_M3 = 15.0 * _E4 / 256.0 + 45.0 * _E6 / 1024.0
_M4 = 35.0 * _E6 / 3072.0


def puwg92(lat, lon):
    p = math.radians(lat)
    l = math.radians(lon)
    sp = math.sin(p)
    cp = math.cos(p)
    tp = math.tan(p)
    n = _A / math.sqrt(1.0 - _E2 * sp * sp)
    t = tp * tp
    c = _EP2 * cp * cp
    a = (l - _LON0) * cp
    m = _A * (_M1 * p - _M2 * math.sin(2 * p) + _M3 * math.sin(4 * p) - _M4 * math.sin(6 * p))
    x = _K0 * n * (a + (1 - t + c) * a ** 3 / 6.0 + (5 - 18 * t + t * t + 72 * c - 58 * _EP2) * a ** 5 / 120.0)
    y = _K0 * (m + n * tp * (a * a / 2.0 + (5 - t + 9 * c + 4 * c * c) * a ** 4 / 24.0
                             + (61 - 58 * t + t * t + 600 * c - 330 * _EP2) * a ** 6 / 720.0))
    return _FE + x, _FN + y


def to_game(lat, lon):
    e, n = puwg92(lat, lon)
    return (e - ORIGIN_E) / SCALE, -(n - ORIGIN_N) / SCALE


def to_real(lat, lon):
    e, n = puwg92(lat, lon)
    return e - ORIGIN_E, -(n - ORIGIN_N)
