"""NumPy reference of the MX5-T1 steady-state tyre force model (docs/research/tyres.md §4).

Mirrors sim/Tyres/Mx5T1.cs (read 2027-01-02): load-dependent targets (§4.3), MF sine-arctan pure-slip
curves built from physical targets (§4.4), normalised-slip combination (§4.5), brush-trail Mz (§4.6),
camber (PHYSICS_MODEL §7.20.4) and the scale-back to the friction limit. It leaves out what only matters in the time domain: relaxation
states (the caller passes the lagged slips), the numerical low-speed damping (|v| < 3 m/s) and rolling
resistance. It is a test oracle and a plotting/fitting tool, not a second physics implementation:
if the C# model changes, this file must change with it (check with `python -I tools/tyre_fit/selfcheck.py`).

Units: SI. Slip: kappa (-), q = tan(alpha) (-), lean = sin(gamma) (-), + = top to the right. Sign conventions as tyres.md §4.2.
Parameters are read from a vehicle parameter DB (config/vehicle/*.json, key group "tyre"), never typed here.
"""
from __future__ import annotations

import json
import math
from dataclasses import dataclass

import numpy as np

# DB key -> field (same mapping as sim/Parameters/CarSpecAssembler.cs, tyre section)
_KEYS = {
    "load_nominal": "fz0",
    "load_clamp_model": "fz_clamp",
    "width": "width",
    "contact_pressure": "p_contact",
    "mu_x_peak_nominal": "mu_x0",
    "mu_y_peak_nominal": "mu_y0",
    "mu_load_sensitivity_x": "p_mux",
    "mu_load_sensitivity_y": "p_muy",
    "slip_stiffness_x_normalised": "kx_norm",
    "cornering_stiffness_y_normalised": "ky_norm",
    "load_at_max_cornering_stiffness_factor": "p_ky",
    "slip_stiffness_x_load_factor": "p_kx",
    "slip_ratio_at_peak": "kappa_m",
    "slip_angle_at_peak": "alpha_m",
    "sliding_ratio_x": "r_x",
    "sliding_ratio_y": "r_y",
    "camber_mu_loss": "p_gamma",
    "camber_stiffness": "c_gamma",
    "camber_thrust_at_peak": "at_peak",
}


@dataclass(frozen=True)
class TyreParams:
    fz0: float
    fz_clamp: float
    width: float
    p_contact: float
    mu_x0: float
    mu_y0: float
    p_mux: float
    p_muy: float
    kx_norm: float
    ky_norm: float
    p_ky: float
    p_kx: float
    kappa_m: float
    alpha_m: float  # rad
    r_x: float
    r_y: float
    p_gamma: float
    c_gamma: float
    at_peak: float = 0.0
    name: str = ""
    status: dict | None = None  # DB key -> ADR-018 tag, for labelling plots honestly

    def with_(self, **kw) -> "TyreParams":
        d = self.__dict__.copy()
        d.update(kw)
        return TyreParams(**d)


def load_db(path: str, name: str | None = None) -> TyreParams:
    """Read the MX5-T1 targets from a parameter DB file. Units in the DB for these keys are SI or 'none'."""
    with open(path, encoding="utf-8") as f:
        db = json.load(f)
    t = db["parameters"]["tyre"]
    vals, tags = {}, {}
    for key, field in _KEYS.items():
        if key == "camber_thrust_at_peak" and key not in t:
            continue  # a car whose tyres have no camber force
        e = t[key]
        if e["value"] is None:
            raise ValueError(f"{path}: tyre.{key} is {e['status']} (null); cannot evaluate MX5-T1")
        unit = e.get("unit")
        if unit not in ("N", "m", "Pa", "none", "1/rad", "rad", "1/rad^2"):
            raise ValueError(f"tyre.{key}: unit '{unit}' not handled; convert at the boundary")
        vals[field] = float(e["value"])
        tags[key] = e["status"]
    return TyreParams(name=name or db.get("vehicle", {}).get("name", path), status=tags, **vals)


def _shape_c(r: float) -> float:
    return 2.0 - (2.0 / math.pi) * math.asin(r)


def _curvature_e(b, c, sm):
    bs = b * sm
    return (bs - math.tan(math.pi / (2.0 * c))) / (bs - math.atan(bs))


def pure_curve(s, b, c, d, e):
    s = np.asarray(s, dtype=float)
    bs = b * s
    phi = bs - e * (bs - np.arctan(bs))
    return d * np.sin(c * np.arctan(phi))


def coefficients(p: TyreParams, fn: float, lean: float = 0.0) -> dict:
    """Load-dependent targets and MF factors at load fn (already clamped by the caller)."""
    dfz = (fn - p.fz0) / p.fz0
    mu_x = p.mu_x0 * (1.0 + p.p_mux * dfz)
    mu_y = p.mu_y0 * (1.0 + p.p_muy * dfz) / (1.0 + p.p_gamma * lean * lean)
    kx = fn * p.kx_norm * (1.0 + p.p_kx * dfz)
    ky = p.ky_norm * p.fz0 * math.sin(2.0 * math.atan(fn / (p.p_ky * p.fz0)))
    cx, cy = _shape_c(p.r_x), _shape_c(p.r_y)
    bx = kx / (cx * mu_x * fn)
    by = ky / (cy * mu_y * fn)
    ex = _curvature_e(bx, cx, p.kappa_m)
    ey = _curvature_e(by, cy, math.tan(p.alpha_m))
    return dict(mu_x=mu_x, mu_y=mu_y, kx=kx, ky=ky, bx=bx, cx=cx, ex=ex, by=by, cy=cy, ey=ey)


def clamp_load(p: TyreParams, fn: float) -> float:
    return min(fn, p.fz_clamp)


def camber(p: TyreParams, fn: float, ky: float, lean: float) -> tuple[float, float]:
    """(force left at the limit of grip [N], shift of the lateral slip [-])"""
    pull = p.c_gamma * lean * fn
    return p.at_peak * pull, (1.0 - p.at_peak) * pull / ky


def pure_fy(p: TyreParams, fn: float, alpha_rad, lean: float = 0.0):
    """Steady-state pure lateral force F_y(alpha) [N] (s = tan alpha)."""
    fn = clamp_load(p, fn)
    k = coefficients(p, fn, lean)
    stays, shift = camber(p, fn, k["ky"], lean)
    q = np.tan(np.asarray(alpha_rad, dtype=float)) - shift
    return pure_curve(q, k["by"], k["cy"], k["mu_y"] * fn, k["ey"]) - stays


def pure_fx(p: TyreParams, fn: float, kappa):
    fn = clamp_load(p, fn)
    k = coefficients(p, fn)
    return pure_curve(kappa, k["bx"], k["cx"], k["mu_x"] * fn, k["ex"])


def peak_mu(p: TyreParams, fn: float, lean: float = 0.0) -> tuple[float, float]:
    """Of the curves alone, without the camber force that stays at the limit."""
    k = coefficients(p, clamp_load(p, fn), lean)
    return k["mu_x"], k["mu_y"]


def combined(p: TyreParams, fn: float, kappa: float, q: float, lean: float = 0.0) -> tuple[float, float, float]:
    """Steady-state combined slip (tyres.md §4.5) + brush trail Mz + scale-back. Returns (Fx, Fy, Mz)."""
    if fn <= 0:
        return 0.0, 0.0, 0.0
    fn = clamp_load(p, fn)
    k = coefficients(p, fn, lean)
    dx, dy = k["mu_x"] * fn, k["mu_y"] * fn
    stays, shift = camber(p, fn, k["ky"], lean)
    km, tam = p.kappa_m, math.tan(p.alpha_m)
    sx, sy = kappa / km, (q - shift) / tam
    sn = math.hypot(sx, sy)
    if sn < 1e-9:
        fx, fy, from_slip = k["kx"] * kappa, k["ky"] * (q - shift) - stays, k["ky"] * q
    else:
        f0x = float(pure_curve(sn * km, k["bx"], k["cx"], dx, k["ex"]))
        f0y = float(pure_curve(sn * tam, k["by"], k["cy"], dy, k["ey"]))
        fx = f0x * sx / sn
        fy = f0y * sy / sn - stays / (1.0 + sx * sx)
        from_slip = f0y * (q / tam) / sn
    a = fn / (2.0 * p.p_contact * p.width)
    tan_sl = 3.0 * k["mu_y"] * fn / k["ky"]
    mz = -(a / 3.0) * max(0.0, 1.0 - abs(q) / tan_sl) * from_slip
    fmax = max(max(k["mu_x"], k["mu_y"]) * fn, k["mu_y"] * fn + abs(stays))
    mag = math.hypot(fx, fy)
    if mag > fmax:
        s = fmax / mag
        fx, fy, mz = fx * s, fy * s, mz * s
    return fx, fy, mz
