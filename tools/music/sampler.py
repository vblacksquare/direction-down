"""Plays the sampled instruments that come with Logic Pro (EXS files), offline.

Only what the music needs: which zone a note falls into, its tuning and its volume. No envelopes,
filters or modulation of the instrument itself: tools/music/effects.py does the sound shaping.
"""
import os
import struct

import numpy as np
import soundfile
from scipy import ndimage

SR = 44100
LIBRARY = "/Library/Application Support/Logic/Sampler Instruments/"
HEADER = 84


def _parse(path):
    """The zones, groups and samples of an EXS file."""
    data = open(path, "rb").read()
    if data[16:20] != b"TBOS":
        raise ValueError("%s: not an EXS file this reader knows" % path)
    zones, groups, samples = [], [], []
    at = 0
    while at + HEADER <= len(data):
        size = struct.unpack("<I", data[at + 4:at + 8])[0]
        kind = data[at + 3] & 15
        name = data[at + 20:at + HEADER].split(b"\0")[0].decode("latin1")
        body = data[at + HEADER:at + HEADER + size]
        if kind == 1:
            i = lambda o: struct.unpack("<i", body[o:o + 4])[0]
            s = lambda o: struct.unpack("b", body[o:o + 1])[0]
            zones.append({"pitched": not body[0] & 2, "root": body[1], "fine": s(2), "volume": s(4),
                "keys": (body[6], body[7]), "velocities": (body[9], body[10]), "start": i(12), "end": i(16),
                "loop": (i(20), i(24)) if body[33] & 1 else None, "group": i(88), "sample": i(92)})
        elif kind == 2:
            groups.append({"name": name, "volume": struct.unpack("b", body[:1])[0], "velocities": (body[5], body[6])})
        elif kind == 3:
            text = lambda o: body[o:o + 256].split(b"\0")[0].decode("latin1")
            samples.append(os.path.join(text(80), text(336) or name))
        at += HEADER + size
    return zones, groups, samples


class Instrument:
    """One EXS instrument. `groups` keeps the groups whose name contains any of the given strings."""

    def __init__(self, path, groups=None):
        zones, self.groups, self.samples = _parse(LIBRARY + path)
        self.path = path
        self.zones = [z for z in zones if 0 <= z["group"] < len(self.groups) and (groups is None
            or any(g in self.groups[z["group"]]["name"] for g in groups))]
        if not self.zones:
            raise ValueError("%s: no zones in %s" % (path, groups))
        self._cache = {}

    def _zone(self, key, velocity, take):
        def fits(value, span):
            return span[0] <= value <= span[1]
        found = [z for z in self.zones if fits(key, z["keys"]) and fits(velocity, z["velocities"])
            and fits(velocity, self.groups[z["group"]]["velocities"])]
        if not found:
            # No layer for this velocity: the nearest one.
            keyed = [z for z in self.zones if fits(key, z["keys"])]
            if not keyed:
                raise ValueError("%s has no key %d" % (self.path, key))
            middle = lambda z: sum(max(z["velocities"], self.groups[z["group"]]["velocities"], key=lambda v: v[0])) / 2
            nearest = min(abs(middle(z) - velocity) for z in keyed)
            found = [z for z in keyed if abs(middle(z) - velocity) == nearest]
        return found[take % len(found)]

    def _audio(self, zone):
        key = (zone["sample"], zone["start"], zone["end"])
        if key not in self._cache:
            sound, rate = soundfile.read(self.samples[zone["sample"]], start=zone["start"], stop=zone["end"],
                always_2d=True)
            assert rate == SR, "%s is at %d Hz" % (self.samples[zone["sample"]], rate)
            self._cache[key] = sound.T
        return self._cache[key]

    def note(self, key, velocity, seconds, take=0, pitch=None, release=0.03, tune=0.0):
        """The sound of a key, (channels, samples). `pitch` gives the semitones to add over the note, one
        value per sample; `take` picks among equal zones; `tune` adds semitones without changing the zone."""
        zone = self._zone(key, velocity, take)
        sound = self._audio(zone)
        n = int((seconds + release) * SR)
        shift = tune + zone["fine"] / 100.0
        if zone["pitched"]:
            shift += key - zone["root"]
        bend = np.full(n, shift) if pitch is None else shift + np.resize(np.append(pitch, np.full(max(0,
            n - len(pitch)), pitch[-1])), n)
        where = np.concatenate(([0.0], np.cumsum(2.0 ** (bend[:-1] / 12.0))))
        loop = zone["loop"]
        if loop and loop[1] - loop[0] > 2000:
            first, last = loop[0] - zone["start"], loop[1] - zone["start"]
            if 0 <= first < last <= sound.shape[1]:
                where = np.where(where < last, where, first + (where - first) % (last - first))
        where = where[where < sound.shape[1] - 1]
        out = np.stack([ndimage.map_coordinates(c, [where], order=3, mode="nearest") for c in sound])
        fade = min(int(release * SR), out.shape[1])
        out[:, out.shape[1] - fade:] *= np.cos(np.linspace(0.0, np.pi / 2, fade)) ** 2
        return out * 10.0 ** ((zone["volume"] + self.groups[zone["group"]]["volume"]) / 20.0)
