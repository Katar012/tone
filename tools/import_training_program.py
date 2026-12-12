"""Convert XERCES planning columns into a reproducible, private-data-free seed."""

import argparse
from collections import Counter, defaultdict
from datetime import date, timedelta
import json
from pathlib import Path
import re
from urllib.parse import urlsplit

from openpyxl import load_workbook


ACTIVITIES = {"Mobility", "Recovery", "Walk", "Rest"}
SHEETS = {"Start", "Calendar", "Routines", "Exercise Guide", "Training Log",
          "Progression", "Safety + Fuel", "Measurements", "Volume", "Sources"}
GUIDANCE = {"Red flags", "Pain rule", "Leg alternatives", "Recovery", "Cardio"}
SETS_COLUMNS = ["1–2 / 5–8", "3–4 / 9–12", "13–28", "29–52"]


def slug(name):
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def span(source, unit):
    match = re.fullmatch(r"(\d+)(?:[–-](\d+))?(?: (s|min))?(?: / (side|hand))?", str(source))
    require(match, f"Unsupported range: {source!r}")
    low, high, suffix, side = match.groups()
    low, high = int(low), int(high or low)
    require(low <= high, f"Inverted range: {source!r}")
    return dict(min=low, max=high, unit={"s": "seconds", "min": "minutes"}.get(suffix, unit),
                scope=side or "whole", source=str(source))


def target(source):
    return [span(option, "reps") for option in re.split(r" / (?=\d)", source)]


def load(source):
    if source == "Fixed gripper":
        options = [{"kind": "gripper"}]
    elif source.startswith("Unloaded"):
        options = [{"kind": "unloaded"}, {"kind": "bottle"}]
    else:
        options = []
        for part in re.split(" → | or ", source):
            if part.startswith(("BW", "Body weight")):
                options.append({"kind": "bodyweight"})
            elif "BB" in part:
                match = re.search(r"(\d+)[–-](\d+) kg", part)
                options.append({"kind": "barbellTotal", **(
                    dict(minKg=int(match[1]), maxKg=int(match[2])) if match else {})})
            else:
                match = re.fullmatch(r"([12]) × (\d+) kg(.*)", part)
                require(match, f"Unsupported load: {source!r}")
                count, kg, suffix = match.groups()
                kind = ("dumbbellShared" if "both hands" in suffix else
                        "dumbbellPerThigh" if "thigh" in suffix else
                        "dumbbellPerHand" if count == "2" else "dumbbellSingle")
                options.append(dict(kind=kind, count=int(count), minKg=int(kg), maxKg=int(kg)))
    return dict(source=source, options=options)


def prescription(quantity, rest, trial):
    return dict(targets=target(quantity), rest=span(rest, "seconds"), load=load(trial))


def extract(workbook):
    require(SHEETS <= set(workbook.sheetnames), "Missing expected XERCES worksheets")

    def rows(sheet, columns):
        # Never read private baseline, performance or measurement columns.
        return (row for row in workbook[sheet].iter_rows(min_row=5, max_col=columns,
                                                        values_only=True) if any(x is not None for x in row))

    exercises = {}
    for name, emphasis, trial, quantity, rest, technique, alternative, url in rows("Exercise Guide", 8):
        key = slug(name)
        require(key not in exercises and urlsplit(url).scheme == "https", f"Bad exercise: {name}")
        exercises[key] = dict(id=key, name=name, emphasis=emphasis, technique=technique,
                              alternative=alternative, reference=url,
                              **prescription(quantity, rest, trial))

    routines = defaultdict(list)
    for code, order, name, emphasis, trial, *values in rows("Routines", 11):
        key = slug(name)
        require(key in exercises and order == len(routines[code]) + 1, f"Bad routine row: {code} {name}")
        routines[code].append(dict(exercise=key, order=order, emphasis=emphasis,
                                   sets=dict(zip(SETS_COLUMNS, [v if isinstance(v, int) else None
                                                                for v in values[:4]], strict=True)),
                                   **prescription(values[4], values[5], trial)))

    weeks, days = [], {}
    for week, start, end, phase, *values in rows("Calendar", 14):
        start, end = date.fromisoformat(start), date.fromisoformat(end)
        require(week == len(weeks) + 1 and start.weekday() == 0
                and end == start + timedelta(days=6), f"Invalid calendar week {week}")
        require(not weeks or start == date.fromisoformat(weeks[-1]["end"]) + timedelta(days=1),
                f"Calendar gap at week {week}")
        rir, cardio, lift_days = values[7:]
        weeks.append(dict(number=week, start=start.isoformat(), end=end.isoformat(),
                          phase=phase, deload="• LIGHT" in phase, rir=span(rir, "rir")))
        require(sum(code in routines for code in values[:7]) == lift_days, f"Lift count for week {week}")
        for offset, code in enumerate(values[:7]):
            require(code in routines or code in ACTIVITIES, f"Unknown calendar activity: {code}")
            day = (start + timedelta(days=offset)).isoformat()
            days[day] = dict(date=day, week=week, activity=code, exercises=[],
                             duration=span(cardio, "minutes") if code == "Walk" else None)

    for week, day, code, order, name, sets, quantity, rest, rir, trial in rows("Training Log", 10):
        planned = days.get(day)
        require(planned is not None and (week, code) == (planned["week"], planned["activity"]),
                f"Training Log disagrees with Calendar: {day}")
        key = slug(name)
        require(code in routines and order == len(planned["exercises"]) + 1
                and 1 <= order <= len(routines[code]) and routines[code][order - 1]["exercise"] == key,
                f"Exercise or order mismatch: {day} {name}")
        require(isinstance(sets, int) and sets > 0, f"Invalid sets: {day} {name}")
        require(span(rir, "rir") == weeks[week - 1]["rir"], f"RIR mismatch on {day}")
        planned["exercises"].append(dict(exercise=key, order=order, sets=sets,
                                         rir=span(rir, "rir"), **prescription(quantity, rest, trial)))
    for day, scheduled in days.items():
        require(len(scheduled["exercises"]) == len(routines.get(scheduled["activity"], ())),
                f"Missing or extra prescriptions on {day}")

    weekly_totals = Counter()
    for day in days.values():
        weekly_totals[day["week"]] += sum(p["sets"] for p in day["exercises"])
    volume = list(rows("Volume", 12))
    require([row[0] for row in volume] == [w["number"] for w in weeks],
            "Volume weeks do not match Calendar")
    for week, total, *_ in volume:
        require(weekly_totals[week] == total, f"Volume total disagrees with Training Log in week {week}")

    progression = [dict(title=title, text=text) for title, text in rows("Progression", 2)]
    guidance = [dict(title=title, text=text, reference=url)
                for title, text, url in rows("Safety + Fuel", 3) if title in GUIDANCE]
    sources = [dict(url=url, use=use) for url, use in rows("Sources", 2)
               if urlsplit(url).scheme == "https"]
    return dict(formatVersion=1, program=dict(id="xerces", name="52-week training plan", start=weeks[0]["start"],
                                             end=weeks[-1]["end"]),
                weeks=weeks, days=list(days.values()), exercises=list(exercises.values()),
                routines=dict(routines), progression=progression, guidance=guidance, sources=sources)


def report(seed):
    days = seed["days"]
    counts = dict(weeks=len(seed["weeks"]), days=len(days),
                  strengthDays=sum(bool(day["exercises"]) for day in days),
                  prescriptions=sum(len(day["exercises"]) for day in days),
                  exerciseReferences=len(seed["exercises"]),
                  deloadWeeks=[week["number"] for week in seed["weeks"] if week["deload"]],
                  start=seed["program"]["start"], end=seed["program"]["end"])
    expected = dict(weeks=52, days=364, strengthDays=204, prescriptions=1715,
                    exerciseReferences=31, start="2026-12-14", end="2027-12-12")
    return dict(actual=counts, differences={key: dict(expected=value, actual=counts[key])
                                          for key, value in expected.items() if counts[key] != value},
                media=dict(animations=0, staticReferences=0,
                           externalReferences=sum(bool(e["reference"]) for e in seed["exercises"]),
                           missingReferences=sum(not e["reference"] for e in seed["exercises"])))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("--seed", type=Path, default=Path("assets/seed/training-plan.v1.json"))
    parser.add_argument("--report", type=Path, default=Path("docs/xerces-import-report.json"))
    args = parser.parse_args()
    workbook = load_workbook(args.workbook, read_only=True, data_only=True)
    try:
        seed = extract(workbook)
    finally:
        workbook.close()
    for path, data in ((args.seed, seed), (args.report, report(seed))):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2 if path == args.report else None,
                                   separators=None if path == args.report else (",", ":")) + "\n",
                        encoding="utf-8")


if __name__ == "__main__":
    main()
