#!/usr/bin/env python3
"""Chart a finished audio track, with no score to read.

For songs we did not render ourselves (Creator Store tracks), this listens to
the audio instead: it finds the tempo and the beat grid, scores every grid
position by how hard a sound starts there, keeps the strongest down to each
difficulty's density, and spreads notes across the lanes by pitch, low on the
left and high on the right, phrase by phrase.

It writes the song's folder under Shared/Music/Songs (see music/songfile.py): what it heard
(tempo, first beat, length, and sections whose energy comes from the track's loudness, sixteen
beats at a time) and each difficulty's highway notes. The floor charts are then laid from the
pattern library by music/patterns.py, as scripts/chart-patterns.py does.

    python scripts/chart-audio.py track.ogg --id my-song --title "My Song" --artist "Someone"
    python scripts/chart-audio.py track.ogg --id my-song --title "My Song" --bpm 141 --check
    python scripts/chart-audio.py track.ogg --id my-song --title "My Song" --bpm 130 --offset 0.306 \
        --sections 0:calm,16:build,52:chorus,116:drop --difficulties easy,normal,hard

Needs numpy and soundfile.
"""

import argparse
import os
import shutil
import sys
import tempfile

import numpy as np
import soundfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from music import patterns, songfile  # noqa: E402

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENERGIES = tuple(patterns.ENERGY)
SOURCE = "scripts/chart-audio.py"

HOP = 512
FRAME = 2048
LANES = 4
# Where a note may sit (in beats), the closest two may be, and how many notes a
# second to aim for.
DIFFICULTIES = {
    "easy": {"grid": 1.0, "minGap": 1.0, "density": 1.3},
    "normal": {"grid": 0.5, "minGap": 0.5, "density": 2.3},
    "hard": {"grid": 0.25, "minGap": 0.25, "density": 3.4},
}
DEFAULT_DIFFICULTIES = ("easy", "normal", "hard")
STRENGTH_WINDOW_SECONDS = 0.035
# Quiet passages keep some of their quietness: strength is divided by the
# local loudness raised to this power, so a whispered intro is not charted as
# densely as the chorus.
LOCAL_NORMALISE = 0.6
LOCAL_BEATS = 16
PHRASE_BEATS = 8
MELODY_BAND = (180.0, 1800.0)
HOLD_MIN_BEATS = 1.0
HOLD_SUSTAIN = 0.65
HOLD_GAP_FRACTION = 0.7
HOLD_EVERY = 6
MAX_REPEAT = 3
SECTION_BEATS = 16
# Loudness percentiles that split calm, build and chorus; the loudest
# stretch that jumps up from what came before is the drop.
CALM_BELOW = 0.3
BUILD_BELOW = 0.55
DROP_ABOVE = 0.8
DROP_JUMP = 1.1


def load(path):
    data, rate = soundfile.read(path, always_2d=True)
    return data.mean(axis=1), rate


def spectrogram(signal):
    # Frame n is read as the moment n * HOP, so it has to be centred there: an
    # uncentred frame hears a hit half a frame early and charts every step early.
    signal = np.pad(signal, (FRAME // 2, FRAME // 2))
    frames = 1 + (len(signal) - FRAME) // HOP
    index = np.arange(FRAME)[None, :] + HOP * np.arange(frames)[:, None]
    return np.abs(np.fft.rfft(signal[index] * np.hanning(FRAME), axis=1))


def onset_envelope(spec):
    logspec = np.log1p(spec * 10)
    flux = np.concatenate([[0.0], np.maximum(logspec[1:] - logspec[:-1], 0).sum(axis=1)])
    flux -= np.convolve(flux, np.ones(16) / 16, mode="same")
    return np.maximum(flux, 0)


def _comb(env, fps, bpm):
    period = 60 * fps / bpm
    best, best_offset = -1.0, 0.0

    for offset in np.arange(0, period, 0.5):
        positions = np.arange(offset, len(env) - 1, period)
        score = np.interp(positions, np.arange(len(env)), env).mean()

        if score > best:
            best, best_offset = score, offset

    return best, best_offset / fps


def find_tempo(env, fps, bpm=None):
    """The tempo and the time of a beat, preferring the 80-180 range."""
    if bpm is not None:
        return bpm, _comb(env, fps, bpm)[1]

    candidates = []

    for coarse in np.arange(80, 181, 0.5):
        score, _ = _comb(env, fps, coarse)
        candidates.append((score * np.exp(-0.5 * ((coarse - 125) / 45) ** 2), coarse))

    coarse = max(candidates)[1]
    fine = max((_comb(env, fps, value)[0], value) for value in np.arange(coarse - 1, coarse + 1, 0.02))[1]
    rounded = round(fine)

    if _comb(env, fps, rounded)[0] >= 0.95 * _comb(env, fps, fine)[0]:
        fine = float(rounded)

    return fine, _comb(env, fps, fine)[1]


def grid_strengths(env, fps, times):
    window = int(STRENGTH_WINDOW_SECONDS * fps)
    frames = np.clip((times * fps).astype(int), 0, len(env) - 1)
    raw = np.array([env[max(f - window, 0) : f + window + 1].max() for f in frames])
    return raw


def melody_pitch(spec, rate, frame):
    """The pitch of whatever just started: the band's biggest rise, not its loudest bin."""
    frequencies = np.fft.rfftfreq(FRAME, 1.0 / rate)
    band = (frequencies >= MELODY_BAND[0]) & (frequencies <= MELODY_BAND[1])
    after = spec[min(frame + 2, len(spec) - 1), band]
    before = spec[max(frame - 2, 0), band]
    rise = np.log1p(after) - np.log1p(before)
    peak = frequencies[band][np.argmax(rise)]
    return int(round(12 * np.log2(peak / 440.0) + 69))


def band_energy(spec, rate):
    frequencies = np.fft.rfftfreq(FRAME, 1.0 / rate)
    band = (frequencies >= MELODY_BAND[0]) & (frequencies <= MELODY_BAND[1])
    return spec[:, band].sum(axis=1)


def assign_lanes(notes, beat_seconds):
    """Spread each phrase's pitches across the lanes, then break long runs."""
    phrases = {}

    for note in notes:
        phrases.setdefault(int(note["time"] / (PHRASE_BEATS * beat_seconds)), []).append(note)

    for phrase in phrases.values():
        distinct = sorted({note["pitch"] for note in phrase})

        for note in phrase:
            if len(distinct) == 1:
                note["lane"] = 2
            else:
                rank = distinct.index(note["pitch"])
                note["lane"] = 1 + int(round(rank * (LANES - 1) / (len(distinct) - 1)))

    run = 1

    for index in range(1, len(notes)):
        if notes[index]["lane"] == notes[index - 1]["lane"]:
            run += 1

            if run > MAX_REPEAT:
                lane = notes[index]["lane"]
                notes[index]["lane"] = lane + 1 if lane < LANES else lane - 1
                run = 1
        else:
            run = 1


def build(signal, rate, bpm, offset, difficulty):
    profile = DIFFICULTIES[difficulty]
    spec = spectrogram(signal)
    env = onset_envelope(spec)
    fps = rate / HOP
    beat_seconds = 60.0 / bpm
    duration = len(signal) / rate
    step = profile["grid"] * beat_seconds
    times = np.arange(offset % step, duration - 0.5, step)
    raw = grid_strengths(env, fps, times)

    local_span = max(int(LOCAL_BEATS / profile["grid"]), 1)
    loudness = np.array([
        np.percentile(raw[max(i - local_span, 0) : i + local_span + 1], 75) for i in range(len(raw))
    ])
    strength = raw / np.maximum(loudness, 1e-6) ** LOCAL_NORMALISE

    target = int(profile["density"] * duration)
    min_gap = profile["minGap"] * beat_seconds - 1e-6
    chosen = []

    for index in np.argsort(-strength):
        if len(chosen) >= target or strength[index] <= 0:
            break

        t = times[index]

        if all(abs(t - other) >= min_gap for other in chosen):
            chosen.append(t)

    chosen.sort()
    notes = [{"time": t, "pitch": melody_pitch(spec, rate, int(t * fps))} for t in chosen]
    assign_lanes(notes, beat_seconds)

    energy = band_energy(spec, rate)
    steps = []
    since_hold = HOLD_EVERY

    for index, note in enumerate(notes):
        beat = round(1.0 + note["time"] / beat_seconds, 4)
        entry = {"beat": beat, "x": note["lane"], "y": 1}
        gap = (notes[index + 1]["time"] - note["time"]) if index + 1 < len(notes) else 0.0
        since_hold += 1

        if gap >= HOLD_MIN_BEATS * beat_seconds and since_hold >= HOLD_EVERY:
            start = int(note["time"] * fps)
            span = energy[start : start + int(gap * fps)]
            onset_level = energy[start : start + 3].max() if start + 3 <= len(energy) else 0.0
            held = np.argmax(span < onset_level * HOLD_SUSTAIN) if np.any(span < onset_level * HOLD_SUSTAIN) else len(span)
            seconds = min(held / fps, gap * HOLD_GAP_FRACTION)

            if seconds >= HOLD_MIN_BEATS * beat_seconds * HOLD_GAP_FRACTION:
                entry["type"] = "hold"
                entry["holdSeconds"] = round(seconds, 3)
                since_hold = 0

        steps.append(entry)

    return steps


def sections_from_loudness(signal, rate, env, bpm, offset):
    """Energy per stretch: loudness times how busy the onsets are, ranked."""
    fps = rate / HOP
    beat_seconds = 60.0 / bpm
    span = SECTION_BEATS * beat_seconds
    first = offset % beat_seconds
    starts = np.arange(first, len(signal) / rate - span / 2, span)

    if len(starts) == 0:
        return [(1.0, "calm")]

    levels = np.array([
        np.sqrt(np.mean(signal[int(t * rate) : int((t + span) * rate)] ** 2) + 1e-12)
        * env[int(t * fps) : int((t + span) * fps)].mean()
        for t in starts
    ])
    ranks = levels.argsort().argsort() / max(len(levels) - 1, 1)
    energies = ["calm" if r < CALM_BELOW else "build" if r < BUILD_BELOW else "chorus" for r in ranks]

    for index in range(1, len(energies)):
        jumped = levels[index] >= DROP_JUMP * levels[index - 1] and energies[index - 1] in ("calm", "build")
        carried = energies[index - 1] == "drop" and ranks[index] >= BUILD_BELOW

        if carried or (jumped and ranks[index] >= DROP_ABOVE):
            energies[index] = "drop"

    return [(round(1.0 + t / beat_seconds, 4), energy) for t, energy in zip(starts, energies)]


def given_sections(text, bpm, offset, parser):
    """--sections as (chart beat, energy), the beats counted from the first beat."""
    first = 1.0 + (offset % (60.0 / bpm)) * bpm / 60.0
    sections = []

    for pair in text.split(","):
        beat, _, energy = pair.strip().partition(":")

        if energy not in ENERGIES:
            parser.error("--sections: %r needs an energy of %s" % (pair, ", ".join(ENERGIES)))

        sections.append((round(first + float(beat), 4), energy))

    return sorted(sections)


def song_beats(sections, phase_beats):
    """Chart beats (beat 1 is the audio's start) to song beats, which count from the first beat."""
    merged = []

    for beat, energy in sorted(sections):
        song_beat = max(int(round(beat - 1.0 - phase_beats)), 0)

        if merged and (merged[-1]["energy"] == energy or merged[-1]["beat"] == song_beat):
            continue

        merged.append({"beat": song_beat, "energy": energy})

    return merged


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("audio")
    parser.add_argument("--id", required=True)
    parser.add_argument("--title", required=True)
    parser.add_argument("--artist", default="Unknown")
    parser.add_argument("--bpm", type=float, help="skip tempo detection")
    parser.add_argument("--offset", type=float, help="seconds to the first beat, skipping phase detection")
    parser.add_argument(
        "--sections",
        help="the song's sections instead of reading them from its loudness, as BEAT:ENERGY pairs "
        "counted in beats from the first beat, e.g. 0:calm,16:build,52:chorus,116:drop",
    )
    parser.add_argument("--difficulties", default=",".join(DEFAULT_DIFFICULTIES), help="comma-separated")
    parser.add_argument("--chart-dir", default=songfile.SONGS)
    parser.add_argument("--check", action="store_true", help="report, write nothing")
    args = parser.parse_args()
    difficulties = [name.strip() for name in args.difficulties.split(",") if name.strip()]

    for name in difficulties:
        if name not in DIFFICULTIES:
            parser.error("unknown difficulty %r" % name)

    signal, rate = load(args.audio)
    env = onset_envelope(spectrogram(signal))
    bpm, offset = find_tempo(env, rate / HOP, args.bpm)

    if args.offset is not None:
        offset = args.offset

    beat_seconds = 60.0 / bpm
    phase_seconds = offset % beat_seconds
    phase_beats = phase_seconds / beat_seconds
    duration = len(signal) / rate
    print("%s: %.1fs, %.2f bpm, a beat at %.3fs" % (args.id, duration, bpm, offset))

    sections = (
        given_sections(args.sections, bpm, offset, parser)
        if args.sections
        else sections_from_loudness(signal, rate, env, bpm, offset)
    )
    meta = {
        "id": args.id,
        "title": args.title,
        "artist": args.artist,
        "bpm": round(bpm, 2),
        "offsetMs": round(phase_seconds * 1000, 1),
        "durationSeconds": round(duration, 2),
        "previewBeats": 1,
        "sections": song_beats(sections, phase_beats),
    }
    print("  sections %s" % " ".join("%g:%s" % (s["beat"], s["energy"]) for s in meta["sections"]))
    highway = {}

    for difficulty in difficulties:
        steps = build(signal, rate, bpm, offset, difficulty)
        lanes = [sum(1 for s in steps if s["x"] == lane) for lane in range(1, LANES + 1)]
        holds = sum(1 for s in steps if s.get("type") == "hold")
        print("  %-7s %3d notes (%.2f/s)  lanes %s  holds %d" % (difficulty, len(steps), len(steps) / duration, lanes, holds))

        for step in steps:
            step["beat"] = round(step["beat"] - 1.0 - phase_beats, 3)

        highway[difficulty] = steps

    folder = os.path.join(args.chart_dir, songfile.folder_name(args.id))
    staging = tempfile.mkdtemp() if args.check else folder
    songfile.write_meta(staging, meta, "%s from %s" % (SOURCE, os.path.basename(args.audio)))
    failures = patterns.chart_song(patterns.Library(), staging, difficulties, highway=highway, check_only=args.check)

    if args.check:
        shutil.rmtree(staging, ignore_errors=True)

    if failures:
        raise SystemExit("\n%d unfair floor step(s)." % failures)

    if not args.check:
        print("  song -> %s" % os.path.relpath(folder, REPO_ROOT).replace(os.sep, "/"))


if __name__ == "__main__":
    sys.exit(main())
