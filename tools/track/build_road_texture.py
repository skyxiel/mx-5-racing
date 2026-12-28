#!/usr/bin/env python3
"""Draws godot/assets/track/road_detail.png, the one small repeating picture behind every road (world_surface.gdshader).

R, G  slope of the stones, sideways and lengthways (0.5 = level)
B     tone of each stone
A     cloudy patches, spread evenly from 0 to 1, so "above 0.7" always means 30 % of the road

Everything is made up (display only, no real surface was measured). Same seed, same file.
Usage: python tools/track/build_road_texture.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 512
STONES = 72          # across the picture
OUT = Path(__file__).resolve().parents[2] / "godot" / "assets" / "track" / "road_detail.png"


def stones(rng):
    """Height and tone of closely packed, flat-topped stones, repeating at the edges."""
    cell = SIZE / STONES
    px, py = np.meshgrid(np.arange(SIZE) + 0.5, np.arange(SIZE) + 0.5)
    jx, jy, tone = rng.random((3, STONES, STONES))
    cx, cy = (px // cell).astype(int), (py // cell).astype(int)
    first = np.full((SIZE, SIZE), 1e9)
    second = first.copy()
    shade = np.zeros((SIZE, SIZE))
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            gx, gy = cx + ox, cy + oy
            wx, wy = gx % STONES, gy % STONES
            d = np.hypot(px / cell - gx - jx[wy, wx], py / cell - gy - jy[wy, wx])
            closer = d < first
            second = np.where(closer, first, np.minimum(second, d))
            shade = np.where(closer, tone[wy, wx], shade)
            first = np.where(closer, d, first)
    return np.clip((second - first) * 2.5, 0.0, 1.0), shade


def clouds(rng):
    """Smooth noise from 3 to 24 waves across, evened out so that every value is equally common."""
    f = np.fft.fftfreq(SIZE, 1.0 / SIZE)
    k = np.hypot(*np.meshgrid(f, f))
    band = np.where((k >= 3) & (k <= 24), 1.0 / np.maximum(k, 1.0) ** 2.0, 0.0)
    field = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * band).real
    rank = np.empty(field.size)
    rank[np.argsort(field, axis=None, kind="stable")] = np.arange(field.size)
    return (rank / (field.size - 1)).reshape(field.shape)


def main():
    rng = np.random.default_rng(5)
    height, tone = stones(rng)
    slope_x = np.roll(height, -1, 1) - np.roll(height, 1, 1)
    slope_y = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    channels = [0.5 - 0.5 * slope_x, 0.5 - 0.5 * slope_y, tone * (0.4 + 0.6 * height), clouds(rng)]
    data = (np.clip(np.stack(channels, -1), 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    Image.fromarray(data, "RGBA").save(OUT)
    print(f"wrote {OUT} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
