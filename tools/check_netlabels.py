"""Compare one public Netlabels FLAC with its own WAVE parent.

Requires soundfile (libsndfile). No credentials, account, or Soryn proxy.
This optional network probe transfers about 92 MB. Files are discarded.
"""
import hashlib
import json
from pathlib import Path
import tempfile
import urllib.parse
import urllib.request

import soundfile


BASE = "https://archive.org"
ITEM = "DWK217"
NAME = "Boogie_Belgique_-_01_-_Forever_and_Ever"


def fetch_audio(directory, record):
    size = int(record["size"])
    if not 0 < size < 100_000_000 or record.get("private"):
        raise ValueError("File unavailable or over the probe's transfer limit")
    path = directory / record["name"]
    url = f"{BASE}/download/{ITEM}/{urllib.parse.quote(path.name)}"
    checksum = hashlib.sha1(usedforsecurity=False)
    with urllib.request.urlopen(url, timeout=60) as response, path.open("wb") as target:
        if response.status != 200:
            raise ValueError("Expected the whole file")
        while chunk := response.read(256 * 1024):
            if target.tell() + len(chunk) > size:
                raise ValueError("Too many bytes")
            target.write(chunk)
            checksum.update(chunk)
    if path.stat().st_size != size or checksum.hexdigest() != record["sha1"]:
        raise ValueError("Download differs from published file")
    return path


def compare(wave, flac):
    with soundfile.SoundFile(wave) as a, soundfile.SoundFile(flac) as b:
        if a.format not in ("WAV", "WAVEX") or b.format != "FLAC":
            raise ValueError("Incorrect file types")
        if a.subtype != "PCM_16" or b.subtype != a.subtype:
            raise ValueError("Probe expects 16-bit audio; never truncate for comparison")
        if (a.channels, a.samplerate, len(a)) != (b.channels, b.samplerate, len(b)) or len(a) < 1:
            raise ValueError("Audio formats or lengths differ")
        digest = hashlib.sha256()
        frames = 0
        while frames < len(a):
            left = bytes(a.buffer_read(65536, dtype="int16"))
            right = bytes(b.buffer_read(65536, dtype="int16"))
            if not left or left != right:
                raise ValueError(f"PCM mismatch or early EOF near frame {frames}")
            digest.update(left)
            frames += len(left) // (a.channels * 2)
        if frames != len(a):
            raise ValueError("Unexpected decoded frame count")
        return dict(frames=frames, channels=a.channels, sample_rate=a.samplerate,
                    subtype=a.subtype, pcm_sha256=digest.hexdigest())


def main():
    with urllib.request.urlopen(f"{BASE}/metadata/{ITEM}", timeout=20) as response:
        data = json.load(response)
    meta = data["metadata"]
    if (meta["identifier"] != ITEM or "netlabels" not in meta["collection"]
            or "access-restricted-item" in meta or data.get("is_dark")
            or meta["licenseurl"].replace("http://", "https://") != "https://creativecommons.org/licenses/by-nc-nd/3.0/"):
        raise ValueError("The reference release or its permissions changed")
    files = {f["name"]: f for f in data["files"]}
    wav, flac = files[NAME + ".wav"], files[NAME + ".flac"]
    if wav["source"] != "original" or flac["original"] != wav["name"]:
        raise ValueError("Wrong provenance")
    with tempfile.TemporaryDirectory() as temp:
        paths = [fetch_audio(Path(temp), f) for f in (wav, flac)]
        print(json.dumps(dict(item=ITEM, license=meta["licenseurl"], **compare(*paths)), indent=2))


if __name__ == "__main__":
    main()
