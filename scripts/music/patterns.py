"""Floor charts from the pattern library, as the Dance Pad Pattern Spec lays them.

The intro set opens every chart on the start tile. After it the chart is laid bar by bar: a
pattern is picked by seeded, weighted choice among those the tier and the section's energy
allow, turned by a transform its `sym` permits, and kept only when every step can be reached
from every tile the player might be standing on. A repeated chorus or drop replays the first
one's patterns, mirrored. After 20 refused picks the bar is a rest. Rare sets roll at the
places they name, and a set whose payoff emerges a pattern gets its slot reserved after it.

The library, the sets and the tier dials are the game's own Luau modules under Shared/Rhythm.
"""

import math
import os
import random
import re
import statistics
import zlib

from . import chart as chart_rules, luaudata, songfile

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RHYTHM = os.path.join(REPO_ROOT, "src", "ReplicatedStorage", "Shared", "Rhythm")

TIERS = ("easy", "normal", "hard")
ENERGY = {"calm": "low", "build": "mid", "chorus": "high", "drop": "high"}
REPEATED = ("chorus", "drop")
BOARD = 5
CENTRE = (3, 3)
TRIES = 20
BAR = 4
REST_BEATS = 4
FIRST_STEP_BEATS = 4
FIRST_STEP_SECONDS = 2.0
TAIL_BEATS = 2
EMERGE_AFTER = 4
EPSILON = 1e-6
SEED_ATTEMPTS = 40

_TRANSFORMS = {
    "r0": lambda x, y: (x, y),
    "r90": lambda x, y: (-y, x),
    "r180": lambda x, y: (-x, -y),
    "r270": lambda x, y: (y, -x),
    "m0": lambda x, y: (-x, y),
    "m90": lambda x, y: (-y, -x),
    "m180": lambda x, y: (x, -y),
    "m270": lambda x, y: (y, x),
}
SYMS = {"D4": tuple(_TRANSFORMS), "mirror": ("r0", "m0"), "none": ("r0",)}


def _name_of(transform):
    probe = (transform(1, 0), transform(0, 1))

    for name, other in _TRANSFORMS.items():
        if (other(1, 0), other(0, 1)) == probe:
            return name

    raise ValueError("not a transform of the square")


def mirrored(tf):
    turn = _TRANSFORMS[tf]
    return _name_of(lambda x, y: _TRANSFORMS["m0"](*turn(x, y)))


def _version(path, name):
    with open(path, encoding="utf-8") as handle:
        match = re.search(r"^%s\.Version = (\d+)" % name, handle.read(), re.MULTILINE)

    return int(match.group(1)) if match else 0


class Library:
    def __init__(self, root=RHYTHM):
        found = luaudata.load_children(os.path.join(root, "Patterns"), recursive=True)
        self.patterns = {pattern["id"]: pattern for pattern in found.values()}
        self.sets = {item["id"]: item for item in luaudata.load_children(os.path.join(root, "PatternSets")).values()}
        tiers = luaudata.load_children(os.path.join(root, "Difficulty", "Tiers")).values()
        self.tiers = {tier["id"]: tier for tier in tiers}
        self.version = _version(os.path.join(root, "Patterns", "init.luau"), "Patterns")
        self.sets_version = _version(os.path.join(root, "PatternSets", "init.luau"), "PatternSets")

    def intro(self):
        return next(item for item in self.sets.values() if item["place"] == "start")


def distance(a, b):
    return abs(a[0] - b[0]) + abs(a[1] - b[1])


def connected(tiles):
    wanted = set(tiles)
    seen = {tiles[0]}
    stack = [tiles[0]]

    while stack:
        x, y = stack.pop()

        for nxt in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if nxt in wanted and nxt not in seen:
                seen.add(nxt)
                stack.append(nxt)

    return len(seen) == len(wanted)


def kind_of(rule, tiles):
    if rule in ("one", "hold", "all"):
        return rule

    return "zone" if connected(tiles) else "either"


def shape_of(tiles):
    if len(tiles) == 1:
        return "one"

    return "zone" if connected(tiles) else "either"


def bucket_of(tier, rule, tiles):
    for kind in (kind_of(rule, tiles), shape_of(tiles)):
        for index, bucket in enumerate(tier["share"]):
            if kind in bucket["kinds"]:
                return index

    return None


def reaches(tier, tiles, gap_beats, bpm):
    reach = tier["reach"]
    return tiles * reach["msPerTile"] <= gap_beats * 60000.0 / bpm - reach["slackMs"] + EPSILON


def peak_per_4(tier, bpm):
    if tier.get("fastBpm") is not None and bpm > tier["fastBpm"]:
        return tier.get("peakPer4Fast", tier["peakPer4"])

    return tier["peakPer4"]


def _tour(start, tiles):
    left = list(tiles)
    here = min(left, key=lambda tile: (distance(start, tile), tile))
    left.remove(here)
    walked = 0

    while left:
        nxt = min(left, key=lambda tile: (distance(here, tile), tile))
        walked += distance(here, nxt)
        left.remove(nxt)
        here = nxt

    return walked


class Floor:
    """Where the player might be standing, and from when they are free to move."""

    def __init__(self, start):
        self.stand = frozenset([start])
        self.free_at = -math.inf
        self.beats = []

    def copy(self):
        other = Floor.__new__(Floor)
        other.stand = self.stand
        other.free_at = self.free_at
        other.beats = list(self.beats)
        return other

    def anchor(self):
        return min(self.stand, key=lambda tile: (distance(tile, CENTRE), tile))

    def merge(self, other):
        self.stand = self.stand | other.stand
        self.free_at = max(self.free_at, other.free_at)
        self.beats = sorted(set(self.beats) | set(other.beats))


def admit(floor, step, tier, bpm):
    """Why the step cannot follow from this floor, or None when it can."""
    tiles = step["tiles"]

    if any(not (1 <= x <= BOARD and 1 <= y <= BOARD) for x, y in tiles):
        return "off the board"

    if len(set(tiles)) != len(tiles):
        return "a tile twice"

    if step["rule"] != "hold" and floor.stand & set(tiles):
        return "on a tile the player may stand on"

    if floor.beats and step["beat"] - floor.beats[-1] < tier["minGap"] - EPSILON:
        return "closer than the shortest gap"

    window = sum(1 for beat in floor.beats if beat > step["beat"] - 4 + EPSILON) + 1

    if window > peak_per_4(tier, bpm):
        return "too many steps in 4 beats"

    gap = step["beat"] - floor.free_at

    if not math.isinf(gap):
        nearest = max(min(distance(stand, tile) for tile in tiles) for stand in floor.stand)

        if not reaches(tier, nearest, gap, bpm):
            return "out of reach"

    if step["rule"] == "all":
        walk = max(_tour(stand, tiles) for stand in floor.stand)

        if not reaches(tier, walk, step["len"], bpm):
            return "a shape too wide to clear"

    return None


def commit(floor, step):
    tiles = step["tiles"]

    if step["rule"] in ("any", "hold"):
        landed = set()

        for stand in floor.stand:
            nearest = min(distance(stand, tile) for tile in tiles)
            landed.update(tile for tile in tiles if distance(stand, tile) == nearest)

        floor.stand = frozenset(landed)
    else:
        floor.stand = frozenset(tiles)

    floor.free_at = step["beat"] + (step.get("len") or 0)
    floor.beats.append(step["beat"])


def resolve(pattern, tf, stretch, beat, anchor):
    turn = _TRANSFORMS[tf]
    steps = []

    for step in pattern["steps"]:
        tiles = []

        for x, y in step["tiles"]:
            if pattern["frame"] == "board":
                dx, dy = turn(x - CENTRE[0], y - CENTRE[1])
                tiles.append((CENTRE[0] + dx, CENTRE[1] + dy))
            else:
                dx, dy = turn(x, y)
                tiles.append((anchor[0] + dx, anchor[1] + dy))

        length = step.get("len")
        steps.append(
            {
                "beat": beat + step["beat"] * stretch,
                "rule": step["rule"],
                "tiles": tiles,
                "len": length * stretch if length else None,
                "pid": pattern["id"],
                "tf": tf,
            }
        )

    return steps


def try_pattern(floor, pattern, tf, stretch, beat, tier, bpm):
    trial = floor.copy()
    steps = resolve(pattern, tf, stretch, beat, trial.anchor())

    for step in steps:
        if admit(trial, step, tier, bpm) is not None:
            return None

        commit(trial, step)

    return trial, steps


class Generator:
    def __init__(self, library, meta, difficulty, seed, overrides=()):
        self.lib = library
        self.tier = library.tiers[difficulty]
        self.difficulty = difficulty
        self.bpm = float(meta["bpm"])
        self.beat_seconds = 60.0 / self.bpm
        self.offset_seconds = meta["offsetMs"] / 1000.0
        self.end = (meta["durationSeconds"] - self.offset_seconds) / self.beat_seconds - TAIL_BEATS
        self.sections = sorted(meta.get("sections") or [{"beat": 0, "energy": "build"}], key=lambda s: s["beat"])
        self.rng = random.Random(seed)
        self.seed = seed
        self.overrides = {item["bar"] * BAR: item for item in overrides}
        self.steps = []
        self.placed = []
        self.sets = []
        self.counts = [0] * len(self.tier["share"])
        self.rest_beats = 0
        self.fallbacks = 0
        self.first_beat = None
        self.records = {}
        self.replay = []
        self.section_index = -1
        self.section_counts = {}
        self.problems = []

    def _section_at(self, beat):
        index = 0

        for position, section in enumerate(self.sections):
            if section["beat"] <= beat + EPSILON:
                index = position

        return index

    def _next_section_beat(self, beat):
        for section in self.sections:
            if section["beat"] > beat + EPSILON:
                return section["beat"]

        return self.end

    def _energy(self, beat):
        return ENERGY.get(self.sections[self._section_at(beat)]["energy"], "mid")

    def _accept(self, floor, steps, pattern_index, extra=None):
        self.floor = floor

        for step in steps:
            step["pattern"] = pattern_index

            if extra:
                step.update(extra)

            self.steps.append(step)
            bucket = bucket_of(self.tier, step["rule"], step["tiles"])

            if bucket is not None:
                self.counts[bucket] += 1

        if self.first_beat is None and steps:
            self.first_beat = steps[0]["beat"]

    def _first_step_ok(self, rule, step, start):
        if start in step["tiles"]:
            return False

        if rule == "zone":
            return kind_of(step["rule"], step["tiles"]) == "zone" and min(distance(start, t) for t in step["tiles"]) <= 1

        return all(distance(start, tile) <= 1 for tile in step["tiles"])

    def _intro(self):
        intro = self.lib.intro()
        start = tuple(intro.get("startTile") or CENTRE)
        self.start_tile = start
        self.count_in = intro.get("countIn", 4)
        self.floor = Floor(start)
        earliest = max(FIRST_STEP_BEATS, (FIRST_STEP_SECONDS - self.offset_seconds) / self.beat_seconds)
        beat = math.ceil(earliest / BAR - EPSILON) * BAR
        rule = (intro.get("firstStep") or {}).get(self.difficulty)
        end = self._place_set(intro, beat, first_rule=rule, start=start)

        if end is None:
            raise ValueError("%s: the intro set does not fit" % self.difficulty)

        return end

    def _place_set(self, item, beat, first_rule=None, start=None):
        floor = self.floor.copy()
        placed = []
        set_index = len(self.sets) + 1
        cursor = beat

        for slot_index, slot in enumerate(item["slots"], start=1):
            options = list(slot["pick"])
            self.rng.shuffle(options)
            found = None

            for pid in options:
                pattern = self.lib.patterns[pid]
                stretch = slot.get("stretch", 1)
                transforms = list(SYMS[slot.get("sym") or pattern["sym"]])
                self.rng.shuffle(transforms)

                for tf in transforms:
                    result = try_pattern(floor, pattern, tf, stretch, cursor, self.tier, self.bpm)

                    if result is None:
                        continue

                    if slot_index == 1 and first_rule and not self._first_step_ok(first_rule, result[1][0], start):
                        continue

                    found = (result, pid, stretch, tf)
                    break

                if found:
                    break

            if found is None:
                return None

            (floor, steps), pid, stretch, tf = found
            placed.append((steps, slot_index, pid, stretch, tf))
            cursor += self.lib.patterns[pid]["beats"] * stretch

        record = {"id": item["id"], "beat": beat, "endBeat": cursor}

        for steps, slot_index, pid, stretch, tf in placed:
            self.placed.append((steps[0]["beat"], pid, stretch, tf))
            self._accept(floor, steps, len(self.placed), {"set": set_index, "slot": slot_index})

        self.sets.append(record)
        emerge = (item.get("payoff") or {}).get("emerge")

        if emerge:
            cursor = self._emerge(emerge, cursor, set_index, record)

        return cursor

    def _emerge(self, emerge, cursor, set_index, record):
        pattern = self.lib.patterns[emerge["pid"]]
        stretch = emerge.get("stretch", 1)
        at = cursor + max(emerge.get("after", EMERGE_AFTER), EMERGE_AFTER)
        transforms = list(SYMS[pattern["sym"]])
        self.rng.shuffle(transforms)

        for tf in transforms:
            result = try_pattern(self.floor, pattern, tf, stretch, at, self.tier, self.bpm)

            if result is None:
                continue

            skipped = self.floor.copy()
            played, steps = result
            self.placed.append((at, pattern["id"], stretch, tf))
            self._accept(played, steps, len(self.placed), {"emerge": set_index})
            self.floor.merge(skipped)
            record["emergeBeat"] = at
            return at + pattern["beats"] * stretch

        self.problems.append("set %d: its emerged pattern %s has no room" % (set_index, pattern["id"]))
        return cursor

    def _weight(self, pattern, stretch, beat, energy, section):
        weight = pattern.get("weight", 1.0)
        length = pattern["beats"] * stretch
        total = sum(self.counts) or 1
        adjust = 0.0

        for step in pattern["steps"]:
            bucket = bucket_of(self.tier, step["rule"], [tuple(tile) for tile in step["tiles"]])

            if bucket is None:
                adjust -= 0.5
            else:
                adjust += self.tier["share"][bucket]["share"] - self.counts[bucket] / total

        weight *= math.exp(10.0 * adjust / len(pattern["steps"]))
        low, high = self.tier["stepsPerBeat"]
        middle = (low + high) / 2
        charted = beat - (self.first_beat if self.first_beat is not None else beat) - self.rest_beats
        current = len(self.steps) / charted if charted > 0 else middle
        wanted = min(max(middle + (middle - current), low - 0.2), high + 0.2)
        weight *= math.exp(-5.0 * abs(len(pattern["steps"]) / length - wanted))

        if self.placed and self.placed[-1][1] == pattern["id"]:
            weight *= 0.25

        if pattern.get("role") == "ending":
            weight *= 4.0 if abs(beat + length - self._next_section_beat(beat)) < EPSILON else 0.25

        limit = pattern.get("perSection")

        if limit is not None and self.section_counts.get((section, pattern["id"]), 0) >= limit:
            return 0.0

        return weight

    def _options(self, beat):
        energy = self._energy(beat)
        section = self._section_at(beat)
        options = []

        for pid in sorted(self.lib.patterns):
            pattern = self.lib.patterns[pid]

            if self.difficulty not in pattern["diff"] or energy not in pattern["energy"]:
                continue

            for stretch in pattern["stretch"]:
                if beat + pattern["beats"] * stretch > self.end + EPSILON:
                    continue

                weight = self._weight(pattern, stretch, beat, energy, section)

                if weight > 0:
                    options.append((weight, pid, stretch))

        return options

    def _take(self, beat, pid, stretch, transforms):
        pattern = self.lib.patterns[pid]

        for tf in (tf for tf in transforms if tf in SYMS[pattern["sym"]]):
            result = try_pattern(self.floor, pattern, tf, stretch, beat, self.tier, self.bpm)

            if result is None:
                continue

            floor, steps = result
            self.placed.append((beat, pid, stretch, tf))
            self._accept(floor, steps, len(self.placed))
            section = self._section_at(beat)
            self.section_counts[(section, pid)] = self.section_counts.get((section, pid), 0) + 1
            records = self.records.get(section)

            if records is not None:
                records.append((beat - self._bar_start(section), pid, stretch, tf))

            return beat + pattern["beats"] * stretch

        return None

    def _pick(self, beat):
        options = self._options(beat)

        for _ in range(TRIES):
            if not options:
                return None

            total = sum(weight for weight, _, _ in options)
            roll = self.rng.random() * total
            chosen = options[-1]

            for option in options:
                roll -= option[0]

                if roll <= 0:
                    chosen = option
                    break

            _, pid, stretch = chosen
            transforms = list(SYMS[self.lib.patterns[pid]["sym"]])
            self.rng.shuffle(transforms)
            end = self._take(beat, pid, stretch, transforms[:3])

            if end is not None:
                return end

            options.remove(chosen)

        return None

    def _rest_due(self, beat):
        if self.first_beat is None:
            return False

        rests = self.tier["rests"]
        charted = beat - self.first_beat
        return self.rest_beats + REST_BEATS / 2 <= charted * rests["count"] / rests["per"]

    def _enter_section(self, beat):
        index = self._section_at(beat)

        if index == self.section_index:
            return

        self.section_index = index
        energy = self.sections[index]["energy"]
        self.replay = []

        if energy not in REPEATED:
            return

        earlier = next(
            (
                position
                for position in range(index)
                if self.sections[position]["energy"] == energy and position in self.records
            ),
            None,
        )

        if earlier is None:
            self.records[index] = []
        else:
            self.replay = list(self.records[earlier])

    def _bar_start(self, section):
        return math.ceil(self.sections[section]["beat"] / BAR - EPSILON) * BAR

    def _replay_target(self, beat):
        base = self._bar_start(self.section_index)

        while self.replay and base + self.replay[0][0] < beat - EPSILON:
            self.replay.pop(0)

        return base + self.replay[0][0] if self.replay else None

    def _replay(self, beat):
        if self._replay_target(beat) is not None:
            _, pid, stretch, tf = self.replay.pop(0)
            end = self._take(beat, pid, stretch, [mirrored(tf), tf])

            if end is None:
                self.replay = []

            return end

        return None

    def _rare_set(self, beat):
        energy = self.sections[self._section_at(beat)]["energy"]
        starts_section = any(abs(section["beat"] - beat) < BAR - EPSILON and section["beat"] <= beat + EPSILON
                             for section in self.sections)

        for set_id in sorted(self.lib.sets):
            item = self.lib.sets[set_id]

            if item["place"] == "start" or self.difficulty not in item["diff"]:
                continue

            if item["place"] == "chorus" and not (starts_section and energy in REPEATED):
                continue

            if self.rng.random() >= item.get("chance", 0):
                continue

            end = self._place_set(item, beat)

            if end is not None:
                return end

        return None

    def build(self):
        beat = self._intro()

        while beat + BAR <= self.end + EPSILON:
            self._enter_section(beat)
            override = self.overrides.get(beat)

            if override is not None:
                pattern = self.lib.patterns[override["pid"]]
                end = self._take(beat, override["pid"], override.get("stretch", pattern["stretch"][0]), [override["tf"]])

                if end is None:
                    self.problems.append("bar %d: override %s does not fit" % (beat // BAR, override["pid"]))
                    end = beat + REST_BEATS

                beat = end
                continue

            if self._rest_due(beat):
                self.rest_beats += REST_BEATS
                beat += REST_BEATS
                continue

            target = self._replay_target(beat) if self.replay else None

            if target is not None and target > beat + EPSILON:
                self.rest_beats += target - beat
                beat = target
                continue

            end = self._replay(beat) if target is not None else None
            end = end or self._rare_set(beat) or self._pick(beat)

            if end is None:
                self.fallbacks += 1
                self.rest_beats += REST_BEATS
                end = beat + REST_BEATS

            beat = end

        self.steps.sort(key=lambda step: step["beat"])
        return self


def stats(steps, tier, bpm, rest_beats=0):
    """The spec's numbers. Steps per beat counts the beats patterns fill, not the rests."""
    beats = [step["beat"] for step in steps]
    span = beats[-1] - beats[0] + 1 if beats else 1
    charted = max(span - rest_beats, 1)
    counts = [0] * len(tier["share"])

    for step in steps:
        bucket = bucket_of(tier, step["rule"], step["tiles"])

        if bucket is not None:
            counts[bucket] += 1

    peak = max((sum(1 for other in beats if beat <= other < beat + 4) for beat in beats), default=0)
    gaps = [b - a for a, b in zip(beats, beats[1:])]

    return {
        "steps": len(steps),
        "perBeat": round(len(steps) / charted, 3),
        "peak4": peak,
        "minGap": round(min(gaps), 3) if gaps else 0,
        "medianTiles": statistics.median(len(step["tiles"]) for step in steps) if steps else 0,
        "share": {"+".join(bucket["kinds"]): round(count / max(len(steps), 1), 3) for bucket, count in zip(tier["share"], counts)},
        "restShare": round(rest_beats / span, 3),
    }


def mix_warnings(numbers, tier, bpm):
    warnings = []
    low, high = tier["stepsPerBeat"]

    if not low - 0.05 <= numbers["perBeat"] <= high + 0.05:
        warnings.append("density %.2f outside %.2f-%.2f" % (numbers["perBeat"], low, high))

    if numbers["peak4"] > peak_per_4(tier, bpm):
        warnings.append("peak %d over %d" % (numbers["peak4"], peak_per_4(tier, bpm)))

    for bucket in tier["share"]:
        name = "+".join(bucket["kinds"])
        share = numbers["share"].get(name, 0)

        if abs(share - bucket["share"]) > 0.1:
            warnings.append("%s %.0f%% against %.0f%%" % (name, share * 100, bucket["share"] * 100))

    return warnings


def check(steps, tier, bpm, start):
    """Replays a chart's steps against the reach and readability rules; the emerged ones as played."""
    floor = Floor(tuple(start))
    problems = []

    for index, step in enumerate(steps, start=1):
        reason = admit(floor, step, tier, bpm)

        if reason is not None:
            problems.append("step %d at beat %g (%s): %s" % (index, step["beat"], step.get("pid"), reason))

        commit(floor, step)

    return problems


def generate(library, meta, difficulty, seed, overrides=()):
    generator = Generator(library, meta, difficulty, seed, overrides).build()
    tier = library.tiers[difficulty]
    numbers = stats(generator.steps, tier, generator.bpm, generator.rest_beats)
    numbers["fallbacks"] = generator.fallbacks
    problems = generator.problems + check(
        [step for step in generator.steps], tier, generator.bpm, generator.start_tile
    )

    return {
        "song": meta["id"],
        "difficulty": difficulty,
        "bpm": meta["bpm"],
        "offsetMs": meta["offsetMs"],
        "startTile": list(generator.start_tile),
        "countIn": generator.count_in,
        "seed": seed,
        "libVersion": library.version,
        "setsVersion": library.sets_version,
        "steps": generator.steps,
        "sets": generator.sets,
        "overrides": list(overrides),
        "stats": numbers,
    }, problems, mix_warnings(numbers, tier, generator.bpm)



def default_seed(song_id, difficulty):
    return zlib.crc32(("%s:%s" % (song_id, difficulty)).encode()) % 100000


def chart_song(library, folder, difficulties, seed=None, reseed=False, highway=None, check_only=False):
    meta = songfile.read_meta(folder)
    failures = 0
    print("%s: %.2f bpm, first beat at %.1f ms, %.1f s" % (meta["id"], meta["bpm"], meta["offsetMs"], meta["durationSeconds"]))

    for difficulty in difficulties:
        existing = songfile.read_chart(folder, difficulty) or {}
        first = seed if seed is not None else (None if reseed else existing.get("seed"))
        first = first if first is not None else default_seed(meta["id"], difficulty) + (1 if reseed else 0)
        overrides = existing.get("overrides") or []
        tries = 1 if seed is not None else SEED_ATTEMPTS

        for attempt in range(tries):
            chart, problems, warnings = generate(library, meta, difficulty, first + attempt, overrides)

            if not problems:
                break

        playable = [step for step in chart["steps"] if step.get("emerge") is None]
        chart["performanceGoal"] = {"label": "%s GOAL" % difficulty.upper(), "targetScore": chart_rules.target_score(playable)}
        chart["highwaySteps"] = (highway or {}).get(difficulty) or existing.get("highwaySteps") or []
        numbers = chart["stats"]
        print(
            "  %-6s seed %-6d %3d steps  %.2f/beat  peak %d  gap %g  tiles %g  rests %.0f%%  fallbacks %d  %s"
            % (
                difficulty, chart["seed"], numbers["steps"], numbers["perBeat"], numbers["peak4"], numbers["minGap"],
                numbers["medianTiles"], numbers["restShare"] * 100, numbers["fallbacks"],
                " ".join("%s %.0f%%" % (name, share * 100) for name, share in numbers["share"].items()),
            )
        )

        for warning in warnings:
            print("         mix: %s" % warning)

        for problem in problems:
            print("         UNFAIR %s" % problem)

        failures += len(problems)

        if not check_only and not problems:
            songfile.write_chart(folder, chart)

    return failures
