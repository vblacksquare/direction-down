#!/usr/bin/env python3
"""Downloads the recordings the sounds are cut from: those listed in recordings.tsv, about 220 MB.

    python3 tools/sounds/fetch.py            # what is missing, into the library
    python3 tools/sounds/fetch.py --check    # downloads nothing, checks what is there

The library is DD_SOUND_LIBRARY or ~/Downloads/direction-down-cc0. Every recording is CC0: the optical effects library of
the USC School of Cinematic Arts on archive.org and rubberduck's packs on OpenGameArt (see mods/core/sounds/LICENSES.md).
Each file must have the SHA-256 of the list, or it is thrown away. Needs nothing but Python.
"""
import concurrent.futures
import hashlib
import io
import os
import sys
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
HOSTS = ("https://archive.org/", "https://opengameart.org/")
LIMIT = 200 * 1000 * 1000


def library():
    return os.path.expanduser(os.environ.get("DD_SOUND_LIBRARY", "~/Downloads/direction-down-cc0"))


def listed():
    """[(path in the library, address, SHA-256)]"""
    with open(os.path.join(HERE, "recordings.tsv"), encoding="utf-8") as f:
        rows = [line.rstrip("\n").split("\t") for line in f if line.strip() and not line.startswith("#")]
    return sorted({(row[1], row[2], row[3]) for row in rows if row[0] != "name"})


def good(path, wanted):
    if not os.path.isfile(path):
        return False
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest() == wanted


def get(url):
    if not url.startswith(HOSTS):
        raise ValueError("not a known source: " + url)
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(request, timeout=60) as answer:
        data = answer.read(LIMIT + 1)
    if len(data) > LIMIT:
        raise ValueError("too big: " + url)
    return data


def keep(path, data, wanted):
    if hashlib.sha256(data).hexdigest() != wanted:
        raise ValueError("not the file of the list: " + path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".part", "wb") as f:
        f.write(data)
    os.replace(path + ".part", path)


def fetch(url, files):
    """One address: a recording, or an archive with several. files: [(path in the library, SHA-256)]"""
    data = get(url)
    if not url.endswith(".zip"):
        for path, wanted in files:
            keep(os.path.join(library(), path), data, wanted)
        return
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        # By its hash alone: the names inside the archives have changed before, and are not to be trusted as paths.
        inside = {hashlib.sha256(content).hexdigest(): content for content in
            (archive.read(i) for i in archive.infolist() if not i.is_dir() and i.file_size < LIMIT)}
    for path, wanted in files:
        if wanted not in inside:
            raise ValueError("%s is not in %s" % (path, url))
        keep(os.path.join(library(), path), inside[wanted], wanted)


def main():
    missing = {}
    files = listed()
    for path, url, wanted in files:
        if not good(os.path.join(library(), path), wanted):
            missing.setdefault(url, []).append((path, wanted))
    count = sum(map(len, missing.values()))
    print("%d recordings in the list, %d missing or damaged under %s" % (len(files), count, library()))
    if "--check" in sys.argv or not missing:
        return 1 if missing else 0
    failed = 0
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        jobs = {pool.submit(fetch, url, wanted): url for url, wanted in missing.items()}
        for job in concurrent.futures.as_completed(jobs):
            if job.exception():
                failed += 1
                print("FAILED %s: %s" % (jobs[job], job.exception()))
    print("done" if not failed else "%d addresses failed: run it again" % failed)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
