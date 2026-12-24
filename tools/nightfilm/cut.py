#!/usr/bin/env python3
"""Cuts the night film: cut.py <repo> <work dir> <out.mp4> [--small <out2.mp4>] [--picture-only-changed]. The work dir
holds what render.sh made: raw/<part>.avi and logs/<part>/*.film.log, which say at which frame every shot starts. Cuts
fall on the beats of the game's own music: every length below is in beats of the section it stands in. Needs ffmpeg,
numpy and Pillow (cards.py)."""
import argparse
import concurrent.futures
import json
import pathlib
import re
import subprocess
import sys
import wave

import numpy as np

SR, FPS = 48000, 60
ap = argparse.ArgumentParser()
ap.add_argument("repo")
ap.add_argument("work")
ap.add_argument("out")
ap.add_argument("--small")
a = ap.parse_args()
repo, work, out = pathlib.Path(a.repo).resolve(), pathlib.Path(a.work).resolve(), pathlib.Path(a.out).resolve()
raw, logs, cut = work / "raw", work / "logs", work / "cut"
cut.mkdir(parents=True, exist_ok=True)

# Seconds per beat of the game's tracks.
MENU, RUN, SEA, GUARD = 60 / 84, 60 / 120, 60 / 108, 60 / 90

# The film, section by section: (beat length, [(part, mark, seconds after it, beats, card, loudness of its own sounds)]).
FILM = [
    ("menu", MENU, [
        ("menu", "menu", 1.0, 4, None, 0.8),
        ("menu", "pick_spearman", 0.35, 2, None, 0.9),
        ("menu", "pick_walker", 0.35, 2, None, 0.9),
        ("menu", "pick_mage", 0.45, 4, None, 0.9),
        ("lobby", "loading", -5.0, 7, None, 1.0),
        ("lobby", "loading", 0.6, 3, None, 0.6),
    ]),
    ("plains", RUN, [
        ("lobby", "landed", 0.1, 4, None, 1.0),
        ("plains", "sun_walk", 0.3, 8, None, 1.0),
        ("mist", "mist_giant", 0.8, 9, ("sky", 0.5, 3.6), 1.0),
        ("plains", "sun_structs", 1.0, 6, None, 1.0),
        ("fight", "fight", 1.0, 18, None, 1.1),
    ]),
    ("ruda", RUN, [
        ("plains", "ruda_side", 0.2, 7, ("ruda", 0.4, 2.8), 0.9),
        ("plains", "ruda_back", 0.6, 6, None, 0.9),
        ("plains", "ruda_beam", 1.0, 6, None, 1.0),
        ("plains", "ruda_sea", 0.6, 12, None, 1.0),
    ]),
    ("coast", SEA, [
        ("coast", "coast_storm", 0.4, 6, ("coast", 0.4, 2.8), 1.1),
        ("coast", "crab_arrival", 0.6, 13, ("keeper", 4.4, 6.6), 1.2),
        ("coast", "crab_fight", 0.1, 6, None, 1.0),
    ]),
    ("escape", RUN, [
        ("escape", "escape", 2.0, 9, None, 1.0),
        ("escape", "escape", 8.0, 3, None, 1.0),
        ("escape", "escape", 13.8, 6, None, 0.9),
    ]),
    ("city", RUN, [
        ("city", "city_street", 0.2, 9, ("city", 0.6, 3.6), 1.0),
        ("city", "city_market", 0.4, 5, None, 1.0),
        ("city", "city_hump", 0.2, 6, None, 1.0),
    ]),
    ("guardian", GUARD, [
        ("guardian", "city_wake", 1.4, 10, ("guardian", 4.6, 6.5), 1.2),
        ("guardian", "city_fight", 1.0, 8, None, 1.0),
    ]),
    ("home", MENU, [
        ("ending", "ending", 12.2, 24, None, 0.5),
    ]),
]
# The last shot is held on its last frame where its footage ends, and the name comes over it: seconds before the end.
NAME = 3.7
# Cards that would lie over a hero in their usual corner go that many pixels up.
RAISE = {"sky": 690, "guardian": 230}

# By way of RGB: from one YUV to another ffmpeg keeps the old matrix, and the cold blue turns green.
COLOR = ("scale=in_color_matrix=bt601:in_range=full,format=gbrp,scale=out_color_matrix=bt709:out_range=tv,format=yuv444p,"
         "eq=contrast=1.06:saturation=1.08")
CODE = ["-c:v", "libx264", "-preset", "medium", "-crf", "16", "-pix_fmt", "yuv420p", "-r", FPS, "-colorspace", "bt709",
        "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv", "-video_track_timescale", "15360"]


def run(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, args)], check=True)


def marks(part):
    text = "".join(p.read_text(errors="replace") for p in (logs / part).glob("*.film.log"))
    return {m[1]: int(m[2]) / FPS for m in re.finditer(r"\[(?:film|screens)\] (\w+) starts at movie frame (\d+)", text)}


WHEN = {part: marks(part) for part in {c[0] for _, _, cuts in FILM for c in cuts}}
CUTS, SECTIONS, frame, at = [], {}, 0, 0.0
for name, beat, cuts in FILM:
    start = at
    for part, mark, after, beats, card, loud in cuts:
        begin = WHEN[part][mark] + after
        at += beats * beat
        frames = round(at * FPS) - frame
        CUTS.append((part, mark, begin, frame / FPS, frames, card, loud))
        frame += frames
    SECTIONS[name] = (start, at)
LENGTH = frame / FPS


def seconds(path):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "json", str(path)],
                       capture_output=True, check=True).stdout
    return float(json.loads(r)["format"]["duration"])


def clip(i):
    part, mark, begin, at, frames, card, _ = CUTS[i]
    # The black storm keeps its black, but what stands in it has to be found on a small screen.
    lift = ",eq=gamma=1.12" if part == "coast" else ""
    source = ["-ss", f"{begin:.4f}", "-i", raw / f"{part}.avi"]
    target = cut / f"{i:02d}.mp4"
    tail = ["-frames:v", frames, "-an", *CODE, target]
    length = frames / FPS
    base = f"[0:v]{COLOR}{lift},fps={FPS}"
    if i == 0:
        base += ",fade=in:0:45"
    if i == len(CUTS) - 1:
        # The picture goes dim and soft as the name comes.
        come = length - NAME
        base += ",tpad=stop_mode=clone:stop_duration=8"
        run(*source, "-loop", 1, "-framerate", FPS, "-i", cut / "cards/title.png", "-filter_complex",
            f"{base},split[a][s];[s]gblur=10,eq=brightness=-0.22,format=yuva444p,fade=in:st={come}:d=1.2:alpha=1[d];"
            f"[1:v]fade=in:st={come + 0.7}:d=0.8:alpha=1[c];[a][d]overlay=format=auto[b];"
            f"[b][c]overlay=format=auto,fade=out:st={length - 1.2}:d=1.15[v]", "-map", "[v]", *tail)
    elif card is None:
        run(*source, "-filter_complex", base + "[v]", "-map", "[v]", *tail)
    else:
        picture, come, go = card
        go = min(go, length - 0.1)
        run(*source, "-loop", 1, "-framerate", FPS, "-i", cut / f"cards/{picture}.png", "-filter_complex",
            f"{base}[b];[1:v]fade=in:st={come}:d=0.35:alpha=1,fade=out:st={go - 0.4}:d=0.4:alpha=1[c];"
            f"[b][c]overlay=x='-34*pow(max(0,1-(t-{come})/0.5),3)':y={-RAISE.get(picture, 0)}:format=auto:eval=frame[v]",
            "-map", "[v]", *tail)
    return target


# --- Sound -----------------------------------------------------------------------

def load(path, *seek):
    r = subprocess.run(["ffmpeg", "-v", "error", *map(str, seek), "-i", str(path), "-vn", "-ac", "2", "-ar", str(SR),
                        "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(r, np.float32).reshape(-1, 2).astype(np.float64)


def track(name):
    return load(repo / f"mods/core/sounds/music/{name}.ogg")


def envelope(points, start, n):
    """Loudness over `n` samples from the film's second `start`: points are (film second, gain)."""
    t = start + np.arange(n) / SR
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])[:, None]


def sound():
    total = int(LENGTH * SR)
    music, effects = np.zeros((total + SR * 8, 2)), np.zeros((total + SR * 8, 2))

    def play(name, start, end, points, offset=0.0, into=0.4, away=0.7):
        """The track from its second `offset` between two seconds of the film, shaped by `points` within."""
        x = track(name)
        first, i = int(offset * SR), int(round(start * SR))
        n = min(int((end - start + away) * SR), len(x) - first, len(music) - i)
        shape = envelope([(start, 0.0), (start + into, 1.0), (end, 1.0), (end + away, 0.0)], start, n)
        music[i:i + n] += x[first:first + n] * shape * envelope(points, start, n)

    s = SECTIONS
    menu_end = s["menu"][1]
    play("menu", 0.0, menu_end, [(0.0, 1.25)], into=1.2, away=0.25)
    # The run's four layers from the landing to the end of Ruda's part, one after another.
    start, ruda, end = s["plains"][0], s["ruda"][0], s["ruda"][1]
    walk = CUTS[[c[1] for c in CUTS].index("fight")][3]
    sea = CUTS[[c[1] for c in CUTS].index("ruda_sea")][3]
    play("run_atmo", start, end, [(start, 1.4)], into=0.1, away=0.5)
    play("run_guitar", start, end, [(start, 0.0), (start + 1.9, 0.0), (start + 2.1, 1.0), (ruda, 1.0), (ruda + 0.3, 0.6)],
         into=0.05)
    for layer, level in (("run_rhythm", 1.0), ("run_perc", 0.9)):
        play(layer, start, end, [(start, 0.0), (walk - 2.0, 0.0), (walk, level), (ruda - 0.05, level), (ruda + 0.4, 0.0),
             (sea - 0.05, 0.0), (sea, level)], into=0.05, away=0.3)
    play("boss_sea", *s["coast"], [(0.0, 1.05)], into=0.5)
    start, end = s["escape"]
    for layer, level in (("run_atmo", 1.3), ("run_guitar", 0.9)):
        play(layer, start, end, [(start, level)], offset=32.0, into=0.2)
    start, end = s["city"]
    play("run_atmo", start, end, [(start, 1.25), (end - 1.5, 1.1), (end, 0.5)], offset=64.0, into=0.8, away=0.3)
    play("boss_guardian", *s["guardian"], [(0.0, 1.0)], into=0.6, away=1.2)
    start, end = s["home"]
    play("menu", start, end, [(start, 1.2), (end - 2.0, 1.2), (end, 0.0)], into=2.0, away=0.0)

    for part, mark, begin, at, frames, _, loud in CUTS:
        length = frames / FPS
        x = load(raw / f"{part}.avi", "-ss", f"{begin:.4f}", "-t", f"{length + 0.2:.4f}")
        shape = envelope([(at, 0.0), (at + 0.03, 1.0), (at + length, 1.0), (at + length + 0.18, 0.0)], at, len(x))
        i = int(round(at * SR))
        effects[i:i + len(x)] += x * shape * loud
    level = [20 * np.log10(np.sqrt((b ** 2).mean()) + 1e-9) for b in (music, effects)]
    print("rms, dB: music %.1f, effects %.1f" % tuple(level))
    mix = (music + effects)[:total]
    # The game's sounds stay under the music.
    mix = np.tanh(mix * 0.9)
    mix *= 0.89 / max(np.abs(mix).max(), 1e-9)
    with wave.open(str(cut / "sound.wav"), "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((mix * 32767).astype("<i2").tobytes())


def loudness():
    """The second pass of loudnorm, told what the first one measured: the level moves as a whole, nothing pumps."""
    aim = "loudnorm=I=-15:TP=-1.5:LRA=14"
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(cut / "sound.wav"), "-af", aim + ":print_format=json", "-f",
                        "null", "-"], capture_output=True, check=True, text=True).stderr
    m = json.loads(r[r.rindex("{"):r.rindex("}") + 1])
    return (f"{aim}:measured_I={m['input_i']}:measured_TP={m['input_tp']}:measured_LRA={m['input_lra']}"
            f":measured_thresh={m['input_thresh']}:offset={m['target_offset']}:linear=true")


subprocess.run([sys.executable, str(pathlib.Path(__file__).parent / "cards.py"), str(repo), str(cut / "cards")], check=True)
for c in CUTS:
    print(f"{c[3]:6.1f}  {c[4] / FPS:5.2f}  {c[1]:14s} {c[0]} from {c[2]:.2f}")
    over = c[2] + c[4] / FPS - seconds(raw / f"{c[0]}.avi")
    assert c[2] >= 0 and (over <= 0.05 or c is CUTS[-1]), f"{c[1]} runs past its footage"
print(f"{LENGTH:.1f} s")
with concurrent.futures.ThreadPoolExecutor(2) as pool:
    voice = pool.submit(sound)
    list(pool.map(clip, range(len(CUTS))))
    voice.result()
(cut / "list.txt").write_text("".join(f"file '{cut / f'{i:02d}.mp4'}'\n" for i in range(len(CUTS))))
(cut / "cuts.json").write_text(json.dumps([[c[3], c[4] / FPS, c[1], c[0], c[2]] for c in CUTS]))
run("-f", "concat", "-safe", 0, "-i", cut / "list.txt", "-i", cut / "sound.wav", "-c:v", "copy", "-af", loudness(),
    "-ar", SR, "-c:a", "aac", "-b:a", "256k", "-t", LENGTH, "-movflags", "+faststart", out)
print(out, f"{out.stat().st_size / 1e6:.0f} MB")
if a.small:
    # Two passes to a size: 60 MB is the ceiling.
    rate = int(56e6 * 8 / LENGTH / 1000 - 160)
    two = ["-i", out, "-c:v", "libx264", "-preset", "slow", "-b:v", f"{rate}k", "-maxrate", f"{rate * 2}k", "-bufsize",
           f"{rate * 4}k", "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
           "-passlogfile", cut / "pass"]
    run(*two, "-pass", 1, "-an", "-f", "null", "/dev/null")
    run(*two, "-pass", 2, "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", a.small)
    print(a.small, f"{pathlib.Path(a.small).stat().st_size / 1e6:.0f} MB")
