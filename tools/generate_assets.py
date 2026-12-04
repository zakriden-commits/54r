#!/usr/bin/env python3
"""
Procedural PBR texture & horror audio generator for 'ВПУСТИТЬ ИЛИ НЕТ' (Godot 4).
Uses only Python standard library so it runs anywhere with zero dependencies.
"""
import math
import os
import random
import struct
import wave
import zlib


def write_png(path: str, width: int, height: int, rgb_bytes: bytes) -> None:
    """Write an RGB PNG file from raw row-major RGB bytes."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = bytearray()
    stride = width * 3
    for y in range(height):
        raw.append(0)  # filter type 0 (None)
        start = y * stride
        raw.extend(rgb_bytes[start : start + stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", idat)
        + chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png)


def make_tiled_texture(width: int, height: int, base_rgb, pattern_fn) -> bytes:
    """Generate a fast high-res texture by computing a 256x256 tile and scaling/dithering."""
    tw, th = 256, 256
    tile = bytearray(tw * th * 3)
    for y in range(th):
        for x in range(tw):
            r, g, b = pattern_fn(x, y, tw, th, base_rgb)
            idx = (y * tw + x) * 3
            tile[idx] = max(0, min(255, int(r)))
            tile[idx + 1] = max(0, min(255, int(g)))
            tile[idx + 2] = max(0, min(255, int(b)))

    # Tile up to target resolution (fast, crisp, great PNG compression)
    out = bytearray(width * height * 3)
    row_tile_bytes = tw * 3
    for y in range(height):
        ty = y % th
        src_row = tile[ty * row_tile_bytes : (ty + 1) * row_tile_bytes]
        dst_y = y * width * 3
        reps = width // tw
        for rep in range(reps):
            out[dst_y + rep * row_tile_bytes : dst_y + (rep + 1) * row_tile_bytes] = src_row
    return bytes(out)


def wall_plaster_fn(x, y, w, h, base):
    # Aged Soviet apartment striped wallpaper with grime and cracks
    stripe = 8 if (x // 16) % 2 == 0 else -6
    grime = int(14 * math.sin(x * 0.049) * math.cos(y * 0.049))
    noise = ((x * 374761393 + y * 668265263) ^ (x * y)) & 15
    v = stripe + grime + (noise - 8)
    return base[0] + v, base[1] + v, base[2] + v - 3


def floor_wood_fn(x, y, w, h, base):
    # Dark worn wooden floorboards
    plank_h = 32
    plank_idx = y // plank_h
    seam_y = (y % plank_h) < 2
    seam_x = ((x + plank_idx * 97) % 128) < 2
    grain = int(10 * math.sin((x + plank_idx * 31) * 0.08 + math.sin(y * 0.25)))
    noise = ((x * 127 + y * 311) & 7) - 3
    if seam_y or seam_x:
        return base[0] - 28, base[1] - 24, base[2] - 20
    return base[0] + grain + noise, base[1] + grain + noise - 2, base[2] + grain // 2


def door_wood_fn(x, y, w, h, base):
    # Heavy scratched dark wooden front door with panel grooves
    grain = int(12 * math.sin(x * 0.18 + math.sin(y * 0.05) * 2.0))
    border = x < 16 or x > w - 16 or y < 16 or y > h - 16
    panel = (36 < x < w - 36) and (36 < y < h - 36)
    d = -18 if border else (8 if panel else 0)
    noise = ((x * 911 + y * 353) & 7) - 3
    return base[0] + grain + d + noise, base[1] + grain + d + noise, base[2] + grain // 2 + d


def kitchen_tile_fn(x, y, w, h, base):
    # Grimy checkered kitchen tiles
    tx, ty = x // 32, y // 32
    grout = (x % 32) < 2 or (y % 32) < 2
    dark = (tx + ty) % 2 == 0
    noise = ((x * 193 + y * 617) & 15) - 7
    if grout:
        return 30, 30, 28
    c = (72, 74, 68) if dark else (128, 125, 114)
    return c[0] + noise, c[1] + noise, c[2] + noise


def ceiling_fn(x, y, w, h, base):
    stain = int(16 * math.sin(x * 0.025) * math.sin(y * 0.025))
    noise = ((x * 733 + y * 281) & 15) - 7
    v = stain + noise
    return base[0] + v, base[1] + v, base[2] + v


def write_wav(path: str, samples, sample_rate: int = 22050, stereo: bool = False) -> None:
    with wave.open(path, "w") as wf:
        wf.setnchannels(2 if stereo else 1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        data = bytearray()
        if stereo:
            for l_s, r_s in samples:
                lv = max(-1.0, min(1.0, l_s))
                rv = max(-1.0, min(1.0, r_s))
                data.extend(struct.pack("<hh", int(lv * 32767), int(rv * 32767)))
        else:
            for s in samples:
                val = max(-1.0, min(1.0, s))
                data.extend(struct.pack("<h", int(val * 32767)))
        wf.writeframes(bytes(data))


def gen_stereo_horror_track(path: str, dur: float, mode: str = "lobby") -> None:
    sr = 44100
    n = int(sr * dur)
    data = bytearray(n * 4)
    lp_l, lp_r = 0.0, 0.0
    for i in range(n):
        t = i / sr
        lfo1 = 0.5 + 0.5 * math.sin(2 * math.pi * 0.07 * t)
        lfo2 = 0.5 + 0.5 * math.sin(2 * math.pi * 0.11 * t + 1.2)
        rnd = random.random() * 2 - 1
        lp_l = lp_l * 0.97 + rnd * 0.03
        lp_r = lp_r * 0.965 + (random.random() * 2 - 1) * 0.035
        fade = min(1.0, t * 0.5, (dur - t) * 0.5)
        if mode == "lobby":
            base_l = (
                0.32 * math.sin(2 * math.pi * 46.25 * t)
                + 0.20 * math.sin(2 * math.pi * 49.0 * t)
                + 0.14 * lfo1 * math.sin(2 * math.pi * 110.0 * t + math.sin(t * 1.4))
                + 0.25 * lp_l * lfo2
            )
            base_r = (
                0.32 * math.sin(2 * math.pi * 46.35 * t + 0.4)
                + 0.20 * math.sin(2 * math.pi * 48.9 * t)
                + 0.14 * lfo2 * math.sin(2 * math.pi * 103.8 * t + math.cos(t * 1.1))
                + 0.25 * lp_r * lfo1
            )
        else:
            base_l = 0.14 * math.sin(2 * math.pi * 50.0 * t) + 0.45 * lp_l * (0.4 + 0.6 * lfo1)
            base_r = 0.14 * math.sin(2 * math.pi * 50.2 * t) + 0.45 * lp_r * (0.4 + 0.6 * lfo2)
        lv = max(-1.0, min(1.0, base_l * fade * 0.7))
        rv = max(-1.0, min(1.0, base_r * fade * 0.7))
        struct.pack_into("<hh", data, i * 4, int(lv * 32767), int(rv * 32767))
    with wave.open(path, "w") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(bytes(data))


def normal_map_fn(x, y, w, h, base):
    # Subtle PBR normal map perturbation
    dx = int(28 * math.sin(x * 0.12 + math.cos(y * 0.08)))
    dy = int(28 * math.cos(y * 0.12 + math.sin(x * 0.08)))
    return 128 + dx, 128 + dy, 245


def roughness_map_fn(x, y, w, h, base):
    v = int(base[0] + 30 * math.sin(x * 0.05) * math.cos(y * 0.05))
    return v, v, v


def gen_lobby_music(path: str) -> None:
    sr = 22050
    dur = 12.0
    n = int(sr * dur)
    samples = []
    for i in range(n):
        t = i / sr
        # Dark horror sub-drone + dissonant minor second + slow LFO
        lfo = 0.5 + 0.5 * math.sin(2 * math.pi * 0.166 * t)
        s = (
            0.35 * math.sin(2 * math.pi * 46.25 * t)
            + 0.22 * math.sin(2 * math.pi * 49.0 * t)
            + 0.14 * lfo * math.sin(2 * math.pi * 110.0 * t + math.sin(t * 2.0))
            + 0.04 * (random.random() * 2 - 1) * (0.3 + 0.7 * lfo)
        )
        # Smooth loop fade
        fade = min(1.0, t * 2.0, (dur - t) * 2.0)
        samples.append(s * fade * 0.7)
    write_wav(path, samples, sr)


def gen_house_ambient(path: str) -> None:
    sr = 22050
    dur = 10.0
    n = int(sr * dur)
    samples = []
    lp = 0.0
    for i in range(n):
        t = i / sr
        rnd = random.random() * 2 - 1
        lp = lp * 0.96 + rnd * 0.04
        hum = 0.12 * math.sin(2 * math.pi * 50.0 * t) + 0.08 * math.sin(2 * math.pi * 62.0 * t)
        wind = lp * (0.4 + 0.3 * math.sin(2 * math.pi * 0.2 * t))
        fade = min(1.0, t * 2.0, (dur - t) * 2.0)
        samples.append((hum + wind) * fade * 0.6)
    write_wav(path, samples, sr)


def gen_door_knock(path: str) -> None:
    sr = 22050
    dur = 1.6
    n = int(sr * dur)
    samples = [0.0] * n
    for knock_t in (0.1, 0.55, 1.0):
        start = int(knock_t * sr)
        for j in range(int(0.28 * sr)):
            if start + j >= n:
                break
            t = j / sr
            env = math.exp(-t * 24.0)
            thud = math.sin(2 * math.pi * (95.0 - 40.0 * t) * t) + 0.35 * (random.random() * 2 - 1)
            samples[start + j] += thud * env * 0.85
    write_wav(path, samples, sr)


def gen_tv_static(path: str) -> None:
    sr = 22050
    dur = 3.0
    n = int(sr * dur)
    samples = []
    for i in range(n):
        t = i / sr
        noise = (random.random() * 2 - 1) * 0.25
        hum = 0.15 * math.sin(2 * math.pi * 50.0 * t)
        samples.append(noise + hum)
    write_wav(path, samples, sr)


def gen_footstep(path: str) -> None:
    sr = 22050
    dur = 0.22
    n = int(sr * dur)
    samples = []
    for i in range(n):
        t = i / sr
        env = math.exp(-t * 32.0)
        s = (math.sin(2 * math.pi * 75.0 * t) + 0.4 * (random.random() * 2 - 1)) * env * 0.6
        samples.append(s)
    write_wav(path, samples, sr)


def gen_ui_click(path: str) -> None:
    sr = 22050
    dur = 0.08
    n = int(sr * dur)
    samples = []
    for i in range(n):
        t = i / sr
        env = math.exp(-t * 60.0)
        s = math.sin(2 * math.pi * 420.0 * t) * env * 0.5
        samples.append(s)
    write_wav(path, samples, sr)


def gen_horror_sting(path: str) -> None:
    sr = 22050
    dur = 2.2
    n = int(sr * dur)
    samples = []
    for i in range(n):
        t = i / sr
        env = min(1.0, t * 40.0) * math.exp(-t * 1.6)
        s = (
            0.4 * math.sin(2 * math.pi * 82.4 * t)
            + 0.35 * math.sin(2 * math.pi * 87.3 * t)
            + 0.3 * math.sin(2 * math.pi * 311.1 * t)
            + 0.2 * (random.random() * 2 - 1)
        ) * env
        samples.append(s * 0.85)
    write_wav(path, samples, sr)


def main():
    import sys
    hd4k = "--hd4k" in sys.argv
    os.makedirs("assets/textures", exist_ok=True)
    os.makedirs("assets/audio/music", exist_ok=True)
    os.makedirs("assets/audio/sfx", exist_ok=True)

    res = 4096 if hd4k else 2048
    print(f"Generating {'4K' if hd4k else '2K'} PBR textures...")
    write_png(
        "assets/textures/wall_plaster.png",
        res,
        res,
        make_tiled_texture(res, res, (88, 86, 74), wall_plaster_fn),
    )
    write_png(
        "assets/textures/floor_wood.png",
        res,
        res,
        make_tiled_texture(res, res, (64, 46, 34), floor_wood_fn),
    )
    write_png(
        "assets/textures/door_wood.png",
        res // 2,
        res,
        make_tiled_texture(res // 2, res, (54, 34, 24), door_wood_fn),
    )
    write_png(
        "assets/textures/kitchen_tile.png",
        res if hd4k else 1024,
        res if hd4k else 1024,
        make_tiled_texture(res if hd4k else 1024, res if hd4k else 1024, (90, 90, 85), kitchen_tile_fn),
    )
    write_png(
        "assets/textures/ceiling_plaster.png",
        res if hd4k else 1024,
        res if hd4k else 1024,
        make_tiled_texture(res if hd4k else 1024, res if hd4k else 1024, (70, 70, 66), ceiling_fn),
    )

    if hd4k:
        print("Generating 4K PBR Normal & Roughness maps...")
        for name in ("wall_plaster", "floor_wood", "door_wood", "kitchen_tile"):
            write_png(
                f"assets/textures/{name}_normal.png",
                4096,
                4096,
                make_tiled_texture(4096, 4096, (128, 128, 255), normal_map_fn),
            )
            write_png(
                f"assets/textures/{name}_roughness.png",
                4096,
                4096,
                make_tiled_texture(4096, 4096, (200, 200, 200), roughness_map_fn),
            )

        print("Generating 44.1kHz Stereo Horror Soundtrack...")
        gen_stereo_horror_track("assets/audio/music/lobby_theme.wav", 180.0, "lobby")
        gen_stereo_horror_track("assets/audio/music/house_ambient.wav", 180.0, "house")
    else:
        print("Generating horror music & SFX...")
        gen_lobby_music("assets/audio/music/lobby_theme.wav")
        gen_house_ambient("assets/audio/music/house_ambient.wav")

    gen_door_knock("assets/audio/sfx/door_knock.wav")
    gen_tv_static("assets/audio/sfx/tv_static.wav")
    gen_footstep("assets/audio/sfx/footstep.wav")
    gen_ui_click("assets/audio/sfx/ui_click.wav")
    gen_horror_sting("assets/audio/sfx/horror_sting.wav")
    print("Done!")


if __name__ == "__main__":
    main()
