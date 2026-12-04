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
    # Тёмный затёртый паркет
    plank_h = 32
    plank_idx = y // plank_h
    seam_y = (y % plank_h) < 2
    seam_x = ((x + plank_idx * 97) % 128) < 2
    grain = int(5 * math.sin((x + plank_idx * 31) * 0.021 + math.sin(y * 0.08)))
    noise = (((x * 127 + y * 311) & 7) - 3)
    if seam_y or seam_x:
        return base[0] - 22, base[1] - 19, base[2] - 16
    return base[0] + grain + noise, base[1] + grain + noise - 2, base[2] + grain // 2


def door_wood_fn(x, y, w, h, base):
    # Тяжёлая деревянная дверь: только древесные волокна и царапины (панели — в 3D)
    grain = int(5 * math.sin(x * 0.035 + math.sin(y * 0.012) * 1.4))
    noise = (((x * 977 + y * 353) & 7) - 3)
    scratch = 0
    if (x * 7 + y * 13) % 9701 < 3:
        scratch = -12
    knot = 0
    if ((x % 190) - 95) ** 2 + ((y % 160) - 80) ** 2 < 300:
        knot = -10
    v = grain + noise + scratch + knot
    return base[0] + v, base[1] + v, base[2] + int(v * 0.85)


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
    n = (((x * 733 + y * 281) ^ (x // 5)) & 15) - 7
    stain = int(5 * math.sin(x * 0.0043) * math.sin(y * 0.0039))
    v = n + stain
    return base[0] + v, base[1] + v, base[2] + v


def wallpaper_fn(x, y, w, h, base):
    # Крашеная стена: ровный тон + мелкое зерно + редкие потёртости (без узоров и муара)
    n = (((x * 2654435761) ^ (y * 40503)) & 255) / 255.0
    grain = int((n - 0.5) * 11)
    wear = -8 if ((x * 13 + y * 7) % 991) < 26 else 0
    patch = int(3 * math.sin(x * 0.0051) * math.cos(y * 0.0037))
    v = grain + wear + patch
    return base[0] + v, base[1] + int(v * 0.97), base[2] + int(v * 0.9)


def carpet_fn(x, y, w, h, base):
    # Тёмный ковёр с вытертым орнаментом
    bx, by = min(x, w - x), min(y, h - y)
    border = 22 if min(bx, by) < 46 else 0
    dx = (x % 128) - 64
    dy = (y % 192) - 96
    d = abs(dx) + abs(dy) * 0.8
    med = 20 if 32 < d < 46 else (10 if d < 15 else 0)
    wear = int(12 * math.sin(x * 0.031 + y * 0.017))
    noise = (((x * 211 + y * 977) & 13)) - 6
    v = border + med + wear + noise
    return base[0] + v, base[1] + int(v * 0.45), base[2] + int(v * 0.4)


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
        elif mode == "night2":
            # вторая ночь: ниже, тяжелее, с медленным сердцебиением
            pulse = 0.5 + 0.5 * math.sin(2 * math.pi * 0.85 * t)
            heartbeat = (0.5 + 0.5 * math.sin(2 * math.pi * 0.85 * t)) ** 9
            base_l = (
                0.20 * math.sin(2 * math.pi * 43.65 * t)
                + 0.15 * math.sin(2 * math.pi * 46.25 * t)
                + 0.10 * math.sin(2 * math.pi * 87.3 * t + 0.7 * math.sin(t * 0.31))
                + 0.22 * lp_l * (0.35 + 0.65 * lfo1)
                + 0.16 * heartbeat * math.sin(2 * math.pi * 55.0 * t)
            )
            base_r = (
                0.20 * math.sin(2 * math.pi * 43.75 * t + 0.3)
                + 0.15 * math.sin(2 * math.pi * 46.4 * t)
                + 0.10 * math.sin(2 * math.pi * 89.1 * t + 0.9 * math.sin(t * 0.27))
                + 0.22 * lp_r * (0.35 + 0.65 * lfo2)
                + 0.16 * heartbeat * math.sin(2 * math.pi * 55.2 * t)
            )
        elif mode == "night3":
            # третья ночь: диссонирующий высокий кластер и шёпот
            whisper = lp_l * (0.5 + 0.5 * math.sin(2 * math.pi * 3.1 * t)) * (0.5 + 0.5 * lfo1)
            base_l = (
                0.14 * math.sin(2 * math.pi * 41.2 * t)
                + 0.09 * math.sin(2 * math.pi * 329.6 * t + 0.5 * math.sin(t * 0.4))
                + 0.075 * math.sin(2 * math.pi * 349.2 * t)
                + 0.5 * lp_l * (0.4 + 0.6 * lfo2)
                + 0.30 * whisper
            )
            base_r = (
                0.14 * math.sin(2 * math.pi * 41.3 * t + 0.2)
                + 0.09 * math.sin(2 * math.pi * 466.2 * t + 0.6 * math.sin(t * 0.36))
                + 0.075 * math.sin(2 * math.pi * 493.9 * t)
                + 0.5 * lp_r * (0.4 + 0.6 * lfo1)
                + 0.30 * whisper
            )
        elif mode == "ending":
            # финал: медленно поднимающаяся квинта, надежда и холод
            rise = min(1.0, t / max(1.0, dur * 0.6))
            base_l = (
                0.22 * (1.0 - rise * 0.5) * math.sin(2 * math.pi * 49.0 * t)
                + 0.16 * math.sin(2 * math.pi * (73.4 + 6.0 * rise) * t)
                + 0.12 * math.sin(2 * math.pi * (98.0 + 12.0 * rise) * t + 0.4)
                + 0.18 * lp_l * (0.4 + 0.6 * lfo1)
            )
            base_r = (
                0.22 * (1.0 - rise * 0.5) * math.sin(2 * math.pi * 49.1 * t + 0.3)
                + 0.16 * math.sin(2 * math.pi * (73.6 + 6.0 * rise) * t + 0.5)
                + 0.12 * math.sin(2 * math.pi * (98.3 + 12.0 * rise) * t)
                + 0.18 * lp_r * (0.4 + 0.6 * lfo2)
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
    # Мелкая зернистость поверхности (без крупных волн и муара)
    h1 = ((x * 73856093) ^ (y * 19349663)) & 255
    h2 = ((x * 83492791) ^ (y * 26703413)) & 255
    dx = int((h1 - 128) / 255.0 * 16)
    dy = int((h2 - 128) / 255.0 * 16)
    return 128 + dx, 128 + dy, 250


def roughness_map_fn(x, y, w, h, base):
    v = int(base[0] + 30 * math.sin(x * 0.05) * math.cos(y * 0.05))
    return v, v, v


# ---------------------------------------------------------------------------
#  АУДИО: фильтры, реверберация и естественные звуки квартиры
# ---------------------------------------------------------------------------

SR = 22050


def _normalize(samples, peak=0.92):
    m = 1e-9
    for v in samples:
        if abs(v) > m:
            m = abs(v)
    k = peak / m
    return [v * k for v in samples]


def _one_pole_lp(samples, cutoff, sr=SR):
    a = math.exp(-2.0 * math.pi * cutoff / sr)
    out = []
    y = 0.0
    for x in samples:
        y = (1.0 - a) * x + a * y
        out.append(y)
    return out


def _one_pole_hp(samples, cutoff, sr=SR):
    lp = _one_pole_lp(samples, cutoff, sr)
    return [x - l for x, l in zip(samples, lp)]


def _bandpass(samples, lo, hi, sr=SR):
    return _one_pole_hp(_one_pole_lp(samples, hi, sr), lo, sr)


def _comb(samples, delay, fb, damp=0.25):
    buf = [0.0] * delay
    idx = 0
    out = []
    lp = 0.0
    for x in samples:
        y = buf[idx]
        lp = y * (1.0 - damp) + lp * damp
        buf[idx] = x + lp * fb
        idx = (idx + 1) % delay
        out.append(y)
    return out


def _allpass(samples, delay, g=0.5):
    buf = [0.0] * delay
    idx = 0
    out = []
    for x in samples:
        bufout = buf[idx]
        y = -x * g + bufout
        buf[idx] = x + bufout * g
        idx = (idx + 1) % delay
        out.append(y)
    return out


def _reverb(samples, mix=0.3, size=1.0, sr=SR):
    """Дешёвый, но убедительный комнатный ревер (Schroeder)."""
    base = [int(d * size) for d in (1557, 1617, 1491, 1422)]
    wet = [0.0] * len(samples)
    for i, d in enumerate(base):
        c = _comb(samples, max(64, d), 0.78 - i * 0.03)
        for j, v in enumerate(c):
            wet[j] += v * 0.25
    for d in (225, 556):
        wet = _allpass(wet, d, 0.5)
    out = []
    for i in range(len(samples)):
        out.append(samples[i] * (1.0 - mix) + wet[i] * mix)
    return out


def gen_lobby_music(path: str) -> None:
    sr = SR
    dur = 16.0
    n = int(sr * dur)
    samples = []
    lp = 0.0
    for i in range(n):
        t = i / sr
        lfo = 0.5 + 0.5 * math.sin(2 * math.pi * 0.083 * t)
        rnd = random.random() * 2 - 1
        lp = lp * 0.995 + rnd * 0.005
        # низкий гудящий дрон + диссонирующая малая секунда + далёкий "вдох"
        s = (
            0.30 * math.sin(2 * math.pi * 46.25 * t)
            + 0.22 * math.sin(2 * math.pi * 49.0 * t)
            + 0.10 * lfo * math.sin(2 * math.pi * 110.0 * t + 0.6 * math.sin(t * 0.7))
            + 0.07 * math.sin(2 * math.pi * 164.8 * t) * (0.4 + 0.6 * lfo)
            + 0.5 * lp
        )
        fade = min(1.0, t * 0.6, (dur - t) * 0.6)
        samples.append(s * fade * 0.55)
    samples = _reverb(samples, 0.35, 1.4, sr)
    write_wav(path, _normalize(samples, 0.85), sr)


def gen_house_ambient(path: str) -> None:
    sr = SR
    dur = 14.0
    n = int(sr * dur)
    samples = []
    brown1 = 0.0
    brown2 = 0.0
    for i in range(n):
        t = i / sr
        brown1 = brown1 * 0.995 + (random.random() * 2 - 1) * 0.012
        brown2 = brown2 * 0.9995 + (random.random() * 2 - 1) * 0.004
        hum = 0.035 * math.sin(2 * math.pi * 50.0 * t) + 0.02 * math.sin(2 * math.pi * 100.0 * t)
        wind = brown2 * (0.6 + 0.4 * math.sin(2 * math.pi * 0.043 * t))
        # редкие далёкие скрипы половиц внутри самого амбиента
        creak = 0.0
        ph = (t * 0.31) % 1.0
        if 0.0 < ph < 0.012:
            k = ph / 0.012
            creak = 0.05 * math.sin(2 * math.pi * (240 + 90 * k) * t) * math.sin(k * math.pi)
        fade = min(1.0, t * 0.7, (dur - t) * 0.7)
        samples.append((hum + wind + brown1 * 0.5 + creak) * fade)
    samples = _reverb(samples, 0.22, 1.8, sr)
    write_wav(path, _normalize(samples, 0.72), sr)


def gen_door_knock(path: str) -> None:
    """Деревянная дверь: модальные резонансы + глухой удар + короткий хвост подъезда."""
    sr = SR
    dur = 2.6
    n = int(sr * dur)
    out = [0.0] * n
    # модальные частоты старой деревянной двери
    modes = [(86.0, 0.9, 0.22), (143.0, 0.6, 0.13), (228.0, 0.45, 0.09),
             (337.0, 0.3, 0.06), (512.0, 0.2, 0.04)]
    knocks = [(0.12, 1.0), (0.62, 0.86), (1.13, 0.95)]
    for kt, gain in knocks:
        start = int(kt * sr)
        length = int(0.5 * sr)
        for j in range(length):
            if start + j >= n:
                break
            t = j / sr
            env = math.exp(-t * 13.0) * (1.0 - math.exp(-t * 900.0))
            body = 0.0
            for f, a, d in modes:
                body += a * math.sin(2 * math.pi * f * t * (1.0 + 0.004 * math.sin(t * 60))) * math.exp(-t / d)
            knock = body * env * gain
            # сухой щелчок костяшки
            if j < int(0.02 * sr):
                knock += (random.random() * 2 - 1) * 0.5 * (1.0 - j / (0.02 * sr))
            out[start + j] += knock * 0.9
    out = _one_pole_lp(out, 5200, sr)  # слышно "через дверь"
    out = _reverb(out, 0.32, 1.1, sr)
    write_wav(path, _normalize(out, 0.95), sr)


def gen_door_slam(path: str) -> None:
    sr = SR
    dur = 2.2
    n = int(sr * dur)
    out = []
    lpstate = 0.0
    for i in range(n):
        t = i / sr
        env = math.exp(-t * 7.0)
        thump = math.sin(2 * math.pi * (58.0 - 14.0 * min(t, 1.0)) * t) * math.exp(-t * 5.0)
        rnd = random.random() * 2 - 1
        lpstate = lpstate * 0.90 + rnd * 0.10
        crack = lpstate * math.exp(-t * 55.0) * 1.6
        latch = 0.3 * math.sin(2 * math.pi * 1850 * t) * math.exp(-t * 90.0)
        out.append((thump * 1.1 + crack + latch) * env)
    out = _reverb(out, 0.4, 1.0, sr)
    write_wav(path, _normalize(out, 0.98), sr)


def gen_door_open(path: str) -> None:
    sr = SR
    dur = 1.7
    n = int(sr * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / sr
        # язык замка
        click = 0.0
        if t < 0.05:
            click = (random.random() * 2 - 1) * math.exp(-t * 90.0) * 0.9
        # скрип петли: медленно ползущая частота
        if 0.10 < t < 1.35:
            k = (t - 0.10) / 1.25
            f = 180 + 120 * k + 30 * math.sin(k * 22.0)
            phase += 2 * math.pi * f / sr
            env = math.sin(k * math.pi) ** 0.6
            creak = math.sin(phase) * 0.5 + math.sin(phase * 2.01) * 0.25
            out.append(click + creak * env * 0.45)
        else:
            out.append(click)
    out = _reverb(out, 0.25, 1.2, sr)
    write_wav(path, _normalize(out, 0.85), sr)


def gen_footstep(path: str) -> None:
    sr = SR
    dur = 0.42
    n = int(sr * dur)
    out = []
    lpstate = 0.0
    for i in range(n):
        t = i / sr
        # пятка: низкий удар по дереву
        heel = math.sin(2 * math.pi * 92 * t) * math.exp(-t * 26.0) * 0.7
        heel += math.sin(2 * math.pi * 168 * t) * math.exp(-t * 34.0) * 0.28
        rnd = random.random() * 2 - 1
        lpstate = lpstate * 0.72 + rnd * 0.28
        # носок/шорох подошвы
        scuff = lpstate * math.exp(-t * 45.0) * 0.5
        out.append(heel + scuff)
    out = _reverb(out, 0.18, 0.9, sr)
    write_wav(path, _normalize(out, 0.8), sr)


def gen_ui_click(path: str) -> None:
    sr = SR
    dur = 0.16
    n = int(sr * dur)
    out = []
    for i in range(n):
        t = i / sr
        # мягкий "бумажный" щелчок, без синтетического писка
        s = (random.random() * 2 - 1) * math.exp(-t * 120.0) * 0.6
        s += math.sin(2 * math.pi * 260 * t) * math.exp(-t * 70.0) * 0.18
        out.append(s)
    out = _one_pole_lp(out, 4200, sr)
    write_wav(path, _normalize(out, 0.55), sr)


def gen_tv_static(path: str) -> None:
    sr = SR
    dur = 4.0
    n = int(sr * dur)
    noise = [random.random() * 2 - 1 for _ in range(n)]
    noise = _bandpass(noise, 900, 7000, sr)
    out = []
    for i in range(n):
        t = i / sr
        hum = 0.05 * math.sin(2 * math.pi * 50 * t) + 0.03 * math.sin(2 * math.pi * 150 * t)
        # редкие щелчки строчной развёртки
        tick = 0.0
        if random.random() < 0.0009:
            tick = (random.random() * 2 - 1) * 0.5
        out.append(noise[i] * 0.55 + hum + tick)
    write_wav(path, _normalize(out, 0.62), sr)


def gen_horror_sting(path: str) -> None:
    sr = SR
    dur = 3.2
    n = int(sr * dur)
    out = []
    for i in range(n):
        t = i / sr
        env = min(1.0, t * 22.0) * math.exp(-t * 1.05)
        swell = min(1.0, t * 1.7)
        s = (
            0.30 * math.sin(2 * math.pi * 61.7 * t)
            + 0.26 * math.sin(2 * math.pi * 65.4 * t)
            + 0.18 * math.sin(2 * math.pi * 233.0 * t * (1 + 0.0006 * math.sin(t * 3)))
            + 0.12 * math.sin(2 * math.pi * 466.1 * t)
            + 0.10 * (random.random() * 2 - 1) * swell
        )
        out.append(s * env)
    out = _reverb(out, 0.42, 1.6, sr)
    write_wav(path, _normalize(out, 0.95), sr)


def gen_heartbeat(path: str) -> None:
    sr = SR
    dur = 1.1
    n = int(sr * dur)
    out = [0.0] * n
    for bt, gain in ((0.05, 1.0), (0.33, 0.72)):
        start = int(bt * sr)
        for j in range(int(0.3 * sr)):
            if start + j >= n:
                break
            t = j / sr
            env = math.exp(-t * 22.0)
            out[start + j] += (math.sin(2 * math.pi * 48 * t) + 0.3 * math.sin(2 * math.pi * 96 * t)) * env * gain
    write_wav(path, _normalize(out, 0.85), sr)


def gen_breath(path: str) -> None:
    sr = SR
    dur = 1.8
    n = int(sr * dur)
    noise = [random.random() * 2 - 1 for _ in range(n)]
    noise = _bandpass(noise, 300, 3800, sr)
    out = []
    for i in range(n):
        t = i / sr
        # вдох 0..0.7, выдох 0.75..1.7
        if t < 0.7:
            k = t / 0.7
            env = math.sin(k * math.pi) ** 1.4 * 0.5
        else:
            k = (t - 0.75) / 0.95
            env = math.sin(clamp01(k) * math.pi) ** 1.2 * 0.32
        out.append(noise[i] * env)
    write_wav(path, _normalize(out, 0.5), sr)


def clamp01(v):
    return max(0.0, min(1.0, v))


def gen_creak(path: str) -> None:
    sr = SR
    dur = 1.5
    n = int(sr * dur)
    out = []
    phase = 0.0
    rate = 0.0
    for i in range(n):
        t = i / sr
        k = t / dur
        # трение дерева: две резкие частоты + дрожание
        rate += (random.random() * 2 - 1) * 0.02
        f = 150 + 260 * k + 40 * rate
        phase += 2 * math.pi * f / sr
        env = math.sin(k * math.pi) ** 0.8
        s = math.sin(phase) * 0.5 + math.sin(phase * 1.51) * 0.3
        out.append(s * env * 0.45)
    out = _reverb(out, 0.3, 1.4, sr)
    write_wav(path, _normalize(out, 0.75), sr)


def gen_whisper(path: str) -> None:
    sr = SR
    dur = 2.4
    n = int(sr * dur)
    noise = [random.random() * 2 - 1 for _ in range(n)]
    noise = _bandpass(noise, 700, 5200, sr)
    out = []
    for i in range(n):
        t = i / sr
        # "слоги" шёпота
        syl = max(0.0, math.sin(2 * math.pi * 3.1 * t)) ** 2
        env = syl * min(1.0, t * 3.0, (dur - t) * 3.0)
        out.append(noise[i] * env * 0.5)
    out = _reverb(out, 0.45, 1.5, sr)
    write_wav(path, _normalize(out, 0.7), sr)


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
    print("Generating wallpaper & carpet...")
    write_png(
        "assets/textures/wallpaper.png",
        res,
        res,
        make_tiled_texture(res, res, (96, 86, 70), wallpaper_fn),
    )
    write_png(
        "assets/textures/carpet.png",
        res // 2,
        res // 2,
        make_tiled_texture(res // 2, res // 2, (74, 30, 26), carpet_fn),
    )

    if hd4k:
        print("Generating 4K PBR Normal & Roughness maps...")
        for name in ("wall_plaster", "floor_wood", "door_wood", "kitchen_tile", "wallpaper", "carpet"):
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
        gen_stereo_horror_track("assets/audio/music/house_night2.wav", 150.0, "night2")
        gen_stereo_horror_track("assets/audio/music/house_night3.wav", 150.0, "night3")
        gen_stereo_horror_track("assets/audio/music/ending_theme.wav", 120.0, "ending")
    else:
        print("Generating horror music & SFX...")
        gen_lobby_music("assets/audio/music/lobby_theme.wav")
        gen_house_ambient("assets/audio/music/house_ambient.wav")
        gen_stereo_horror_track("assets/audio/music/house_night2.wav", 18.0, "night2")
        gen_stereo_horror_track("assets/audio/music/house_night3.wav", 18.0, "night3")
        gen_stereo_horror_track("assets/audio/music/ending_theme.wav", 18.0, "ending")

    print("Generating natural SFX...")
    gen_door_knock("assets/audio/sfx/door_knock.wav")
    gen_door_open("assets/audio/sfx/door_open.wav")
    gen_door_slam("assets/audio/sfx/door_slam.wav")
    gen_tv_static("assets/audio/sfx/tv_static.wav")
    gen_footstep("assets/audio/sfx/footstep.wav")
    gen_ui_click("assets/audio/sfx/ui_click.wav")
    gen_horror_sting("assets/audio/sfx/horror_sting.wav")
    gen_heartbeat("assets/audio/sfx/heartbeat.wav")
    gen_breath("assets/audio/sfx/breath.wav")
    gen_creak("assets/audio/sfx/creak.wav")
    gen_whisper("assets/audio/sfx/whisper.wav")
    print("Done!")


if __name__ == "__main__":
    main()
