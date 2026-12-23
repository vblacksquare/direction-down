"""Cuts the trailer: cut.py <repo> <raw dir> <cards dir> <work dir> <out.mp4>. The raw dir holds what play.py recorded:
<queue>.avi and logs-<queue>/*.film.log, which says at which frame every shot starts (queues/*.txt; spearman, fix and fix3
are played by the session "spearman", walker and fix2 by "walker", squad and fix4 by "squad"). Cuts fall on the beats of the game's
own music (120 bpm, the boss 150). Needs ffmpeg and numpy."""
import concurrent.futures
import pathlib
import re
import subprocess
import sys
import wave

import numpy as np

repo, raw, cards, work, out = (pathlib.Path(a) for a in sys.argv[1:6])
work.mkdir(parents=True, exist_ok=True)
SR, FPS, LENGTH = 48000, 60, 120.0
DROP, WALL, FULL, BOSS, TITLE = 18.0, 59.0, 66.0, 84.0, 111.2

# queue, shot, from which second of it, for how long, card, when the card comes and goes, how loud its own sounds are
CUTS = [
    ("fix", "dawn", 0.6, 6.0, ("planet", 1.6, 5.4), 1.0),
    ("spearman", "ash_close", 0.6, 4.0, None, 1.0),
    ("walker", "kora_legs", 0.0, 4.0, None, 1.0),
    ("squad", "ridge", 0.6, 4.0, None, 0.8),
    ("fix3", "ash_run", 0.3, 4.0, ("spearman", 0.15, 3.5), 0.9),
    ("spearman", "ash_bolt", 0.0, 3.0, None, 0.9),
    ("fix", "spear", 0.5, 7.0, None, 1.0),
    ("spearman", "grasp", 0.6, 5.5, None, 0.9),
    ("fix2", "climb", 0.0, 3.0, ("walker", 0.1, 2.8), 1.0),
    ("walker", "walker_guns", 0.3, 2.0, None, 0.8),
    ("walker", "walker_guns", 2.45, 2.5, None, 0.8),
    ("walker", "walker_guns", 5.4, 1.5, None, 0.8),
    ("walker", "walker_guns", 7.0, 3.0, None, 0.8),
    ("walker", "leap", 0.4, 5.0, None, 0.9),
    ("fix2", "chest", 0.5, 4.5, None, 0.9),
    ("fix2", "chest", 5.0, 7.0, "wall", 0.0),
    ("fix", "siege", 0.0, 2.5, ("climb", 0.2, 2.5), 0.8),
    ("walker", "siege", 1.0, 2.5, None, 0.8),
    ("squad", "horde", 0.0, 4.5, None, 0.7),
    ("fix4", "storm", 0.2, 8.5, ("storm", 0.3, 3.6), 0.7),
    ("squad", "treant", 0.2, 5.6, ("boss", 1.6, 4.7), 0.9),
    ("squad", "treant", 6.3, 3.2, None, 0.8),
    ("squad", "treant", 10.0, 3.2, None, 0.8),
    ("squad", "treant", 14.2, 1.6, None, 0.8),
    ("squad", "evac", 0.2, 13.6, ("away", 0.3, 3.0), 0.9),
    ("squad", "evac", 13.8, 8.8, "title", 0.5),
]


def starts(queue):
    """Second of the raw movie at which each shot starts; the last take counts."""
    text = "".join(p.read_text(errors="replace") for p in (raw / f"logs-{queue}").glob("*.film.log"))
    return {m[1]: int(m[2]) / FPS for m in re.finditer(r"\[film\] (\w+) starts at movie frame (\d+)", text)}


def run(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, args)], check=True)


# By way of RGB: from one YUV to another ffmpeg keeps the old matrix, and the cold blue turns green.
COLOR = ("scale=in_color_matrix=bt601:in_range=full,format=gbrp,scale=out_color_matrix=bt709:out_range=tv,format=yuv444p,"
         "eq=contrast=1.07:saturation=1.1")
CODE = ["-c:v", "libx264", "-preset", "fast", "-crf", "17", "-pix_fmt", "yuv420p", "-r", FPS, "-colorspace", "bt709",
        "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv", "-video_track_timescale", "15360"]


def clip(i):
    queue, shot, at, length, card, _ = CUTS[i]
    source = ["-ss", f"{WHEN[queue][shot] + at:.4f}", "-i", raw / f"{queue}.avi"]
    target = work / f"{i:02d}.mp4"
    frames = ["-frames:v", round(length * FPS), "-an", *CODE, target]
    base = f"[0:v]{COLOR}"
    if i == 0:
        base += ",fade=in:0:60"
    if card is None:
        run(*source, "-filter_complex", base + "[v]", "-map", "[v]", *frames)
    elif card == "wall":
        # The last picture of the chests goes out of focus behind the items.
        run("-ss", f"{WHEN[queue][shot] + at - 0.1:.4f}", "-i", raw / f"{queue}.avi", "-framerate", FPS, "-i", cards / "wall/%04d.png",
            "-filter_complex",
            f"[0:v]{COLOR},trim=end_frame=1,loop=-1:1,setpts=N/{FPS}/TB,gblur=26,eq=brightness=-0.08[b];"
            f"[1:v]tpad=stop=-1:stop_mode=clone[w];[b][w]overlay=format=auto[v]", "-map", "[v]", *frames)
    elif card == "title":
        run(*source, "-loop", 1, "-framerate", FPS, "-i", cards / "title.png", "-filter_complex",
            f"{base},gblur=6,eq=brightness=-0.17[b];[1:v]fade=in:st=0.1:d=0.5:alpha=1[c];"
            f"[b][c]overlay=format=auto,fade=out:st={length - 1.6}:d=1.5[v]", "-map", "[v]", *frames)
    else:
        name, come, go = card
        run(*source, "-loop", 1, "-framerate", FPS, "-i", cards / f"{name}.png", "-filter_complex",
            f"{base}[b];[1:v]fade=in:st={come}:d=0.2:alpha=1,fade=out:st={go - 0.35}:d=0.35:alpha=1[c];"
            f"[b][c]overlay=x='-46*pow(max(0,1-(t-{come})/0.35),3)':format=auto:eval=frame[v]", "-map", "[v]", *frames)
    return target


# --- Sound -----------------------------------------------------------------------

def load(path, *seek):
    r = subprocess.run(["ffmpeg", "-v", "error", *map(str, seek), "-i", str(path), "-vn", "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"],
                       capture_output=True, check=True).stdout
    return np.frombuffer(r, np.float32).reshape(-1, 2).astype(np.float64)


def curve(points, n):
    return np.interp(np.arange(n) / SR, [p[0] for p in points], [10 ** (p[1] / 20) if p[1] > -80 else 0.0 for p in points])[:, None]


def lowpass(x, cutoff):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / np.sqrt(1 + (f / cutoff) ** 6), len(x))


rng = np.random.default_rng(15)


def boom():
    t = np.arange(int(4.0 * SR)) / SR
    low = np.sin(2 * np.pi * (31 * t + 60 * 0.12 * (1 - np.exp(-t / 0.12)))) * np.exp(-t / 1.1)
    return low + lowpass(rng.normal(size=len(t)), 500) * np.exp(-t / 0.5) * 0.9


def riser(length):
    t = np.arange(int(length * SR)) / SR
    u = t / length
    noise = rng.normal(size=len(t))
    return (lowpass(noise, 900) * (1 - u) + (noise - lowpass(noise, 1500)) * u * 0.35) * u ** 2.5


def tick(pitch):
    t = np.arange(int(0.25 * SR)) / SR
    return (np.sin(2 * np.pi * pitch * t) + 0.4 * np.sin(2 * np.pi * pitch * 2.76 * t)) * np.exp(-t / 0.05)


def sound():
    n = int(LENGTH * SR)
    music, effects = np.zeros((n + SR * 6, 2)), np.zeros((n + SR * 6, 2))

    def put(bus, x, at, gain):
        x = x if x.ndim == 2 else np.repeat(x[:, None], 2, 1)
        i = int(round(at * SR))
        x = x[: len(bus) - i]
        bus[i:i + len(x)] += x * gain

    # The run's four layers come in one after the other; the boss has a theme of its own.
    layers = {
        "run_atmo": [(0, -80), (1.5, -4), (DROP, 0), (WALL, 0), (BOSS - 0.05, 0), (BOSS + 0.05, -80)],
        "run_rhythm": [(9.95, -80), (10.05, -9), (DROP - 1, -4), (DROP - 0.55, -80), (DROP - 0.01, -80), (DROP, 0),
                       (WALL - 0.02, 0), (WALL, -80), (FULL - 0.01, -80), (FULL, 0), (BOSS - 0.5, 0), (BOSS - 0.45, -80)],
        "run_perc": [(DROP - 0.01, -80), (DROP, 0), (BOSS - 0.5, 0), (BOSS - 0.45, -80)],
        "run_guitar": [(DROP - 0.01, -80), (DROP, 1), (WALL - 0.02, 1), (WALL, -80), (FULL - 0.01, -80), (FULL, 2), (BOSS - 0.5, 2), (BOSS - 0.45, -80)],
    }
    for name, points in layers.items():
        x = load(repo / f"mods/core/sounds/music/{name}.ogg")[:n]
        music[: len(x)] += x * curve(points, len(x)) * 1.5
    x = load(repo / "mods/core/sounds/music/boss.ogg")[: int((TITLE - BOSS) * SR) + SR // 4]
    put(music, x * curve([(0, 0), (TITLE - BOSS, 0), (TITLE - BOSS + 0.2, -80)], len(x)), BOSS, 0.95)
    x = load(repo / "mods/core/sounds/music/run_atmo.ogg")[: int((LENGTH - TITLE) * SR)]
    put(music, x * curve([(0, -80), (0.6, 3), (6.4, 0), (8.6, -80)], len(x)), TITLE, 1.5)
    at = 0.0
    for i, (queue, shot, begin, length, _, loud) in enumerate(CUTS):
        if loud > 0.0:
            x = load(raw / f"{queue}.avi", "-ss", f"{WHEN[queue][shot] + begin:.4f}", "-t", f"{length + 0.25:.4f}")
            put(effects, x * curve([(0, -80), (0.02, 0), (length, 0), (length + 0.24, -80)], len(x)), at, loud * 1.7)
        at += length
    for i in range(23):
        put(effects, tick(520 * 2 ** ([0, 3, 5, 7, 10, 12][i % 6] / 12)), WALL + i * 0.25, 0.10)
    for when, gain in ((0.05, 0.35), (DROP, 0.8), (FULL, 0.7), (BOSS, 0.8), (TITLE, 1.0)):
        put(effects, boom(), when, gain * 0.55)
    for when, length in ((DROP, 3.0), (FULL, 1.5), (BOSS, 2.0), (TITLE, 2.4)):
        put(effects, riser(length), when - length, 0.5)
    print("rms, dB: music %.1f, effects %.1f" % tuple(20 * np.log10(np.sqrt((b ** 2).mean())) for b in (music, effects)))
    mix = (music + effects)[:n]
    mix = np.tanh(mix * 0.95)
    mix *= 0.92 / np.abs(mix).max()
    with wave.open(str(work / "sound.wav"), "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((mix * 32767).astype("<i2").tobytes())


WHEN = {q: starts(q) for q in {c[0] for c in CUTS}}
total = sum(c[3] for c in CUTS)
assert abs(total - LENGTH) < 0.01, f"the cuts last {total} s"
at = 0.0
for c in CUTS:
    print(f"{at:6.1f}  {c[1]}")
    at += c[3]
only = [int(a) for a in sys.argv[6:]]
with concurrent.futures.ThreadPoolExecutor(5) as pool:
    voice = pool.submit(sound)
    list(pool.map(clip, only or range(len(CUTS))))
    voice.result()
(work / "list.txt").write_text("".join(f"file '{work / f'{i:02d}.mp4'}'\n" for i in range(len(CUTS))))
run("-f", "concat", "-safe", 0, "-i", work / "list.txt", "-i", work / "sound.wav", "-c:v", "copy", "-af", "loudnorm=I=-14:TP=-1.2:LRA=11",
    "-ar", SR, "-c:a", "aac", "-b:a", "256k", "-t", LENGTH, "-movflags", "+faststart", out)
