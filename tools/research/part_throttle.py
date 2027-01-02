"""Part-throttle torque of a 2.0 NA engine from throttle-blade angle and rpm (estimate for package 2.9).

Compressible flow through a 65 mm butterfly (RR-351) against a speed-density engine, with the EPA
closed-throttle torque of the 2014 SKYACTIV-G 2.0 (RR-349). Prints torque / full-load torque.
Assumed: discharge coefficient 0.8, closed angle 7 deg, 0.6 % leakage, volumetric efficiency 0.95,
indicated torque linear in manifold pressure above 0.12 bar. Late intake valve closing is NOT modelled.
"""
import math

PA, T, R, G = 101325.0, 298.0, 287.0, 1.4
VD, BORE, CD, VE = 1.998e-3, 0.065, 0.8, 0.95
CLOSED, LEAK, RESIDUAL = 7.0, 0.006, 0.12
WOT = {1000: 165, 2000: 172, 3000: 188, 4000: 205, 5000: 204, 6000: 197, 7000: 184}  # car data, N m


def closed_torque(rpm):
    return 14.3 + 0.042 * rpm * math.pi / 30


def psi(r):
    if r < (2 / (G + 1)) ** (G / (G - 1)):
        return math.sqrt(G) * (2 / (G + 1)) ** ((G + 1) / (2 * (G - 1)))
    return math.sqrt(2 * G / (G - 1) * (r ** (2 / G) - r ** ((G + 1) / G)))


def manifold(u, rpm):
    """Manifold / ambient pressure at blade travel u (0 to 1)."""
    a0 = math.pi / 4 * BORE ** 2
    ang = math.radians(CLOSED + u * (90 - CLOSED))
    area = a0 * (1 - math.cos(ang) / math.cos(math.radians(CLOSED)) + LEAK)
    lo, hi = 0.05, 0.99999
    for _ in range(60):
        r = (lo + hi) / 2
        through = CD * area * PA / math.sqrt(R * T) * psi(r)
        eaten = VE * r * PA / (R * T) * VD * rpm / 120
        lo, hi = (r, hi) if through > eaten else (lo, r)
    return r


if __name__ == "__main__":
    print("blade " + " ".join(f"{n:>6}" for n in WOT))
    for u in (0, .1, .2, .3, .4, .5, .6, .8, 1):
        row = []
        for n, tw in WOT.items():
            x = max(0, (manifold(u, n) - RESIDUAL) / (manifold(1, n) - RESIDUAL))
            f = closed_torque(n)
            row.append(((tw + f) * x - f) / tw)
        print(f"{u:5.1f} " + " ".join(f"{v:6.2f}" for v in row))
