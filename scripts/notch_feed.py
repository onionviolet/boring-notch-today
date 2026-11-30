#!/usr/bin/env python3
"""Publish the Boring Notch Today payload from a plain Markdown feed file.

The feed lives in the planning vault (default ``00_Dashboard/Notch_Feed.md``)
and is edited by hand or by agents. This script runs without any AI: launchd
calls ``publish`` every 30 minutes, and the existing validating publisher in
``today_bridge`` writes the payload the app already watches.

Feed format (one item per line, fields separated by `` | ``)::

    ## Today 2026-12-01
    start: Open Gradescope and run the Lab 12 tests.
    next: Dec 3 EMT class; Dec 4 SMART close.
    protected: Thursday evening fire class.
    anki: new 14 reviewed 0
    - [ ] CSCI · Finish Lab 12 | Last lab before exams | Tests pass, uploaded | https://www.gradescope.com | time 90 min; due 2026-12-03 22:00; required

    ## Upcoming
    - [ ] 2027-01-31 | Jane Street FTTP | Paid-travel week, recruiter access | Submitted or consciously skipped | https://www.janestreet.com/fttp-nyc-email.html | lead 14

``[x]`` items are ignored. A Today section shows only on its own date.
Upcoming items show from ``date - lead`` days (default 14) through their date.
Options (after the link, ``;``-separated): ``lead N``, ``required``, ``pin`` (always shown first),
``time TEXT``, ``due YYYY-MM-DD HH:MM``, ``how TEXT``, ``why TEXT``,
``official`` / ``inference`` (basis; default PLAN).
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from today_bridge import publish_payload, storage_paths, validate_payload  # noqa: E402

DEFAULT_FEED = pathlib.Path.home() / "Documents/Claude/Projects/Weibao's Workspace/plans/00_Dashboard/Notch_Feed.md"
MAX_ROWS, MAX_UPCOMING, MAX_ACTIONS, MAX_DEADLINES, MAX_TEXT = 5, 3, 3, 5, 500
REPUBLISH_AFTER = dt.timedelta(hours=6)
HISTORY_DAYS = 60
ITEM = re.compile(r"^\s*[-*]\s+\[( |x|X)\]\s+(.*)$")
TODAY_HEAD = re.compile(r"^##\s+Today\s+(\d{4}-\d{2}-\d{2})\s*$")
DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def clip(text: str) -> str:
    text = " ".join(text.split())
    return text if len(text) <= MAX_TEXT else text[: MAX_TEXT - 1] + "…"


def slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:60] or "item"


def parse_options(raw: str) -> dict:
    opts: dict = {}
    for part in (p.strip() for p in raw.split(";")):
        if not part:
            continue
        key, _, value = part.partition(" ")
        key = key.lower()
        if key in ("required", "official", "inference", "pin"):
            opts[key] = True
        elif key == "lead" and value.strip().isdigit():
            opts["lead"] = int(value)
        elif key in ("time", "how", "why", "due"):
            opts[key] = value.strip()
    return opts


def parse_feed(text: str) -> dict:
    feed = {"today": {}, "upcoming": []}
    section, section_date, category = None, None, ""
    for line in text.splitlines():
        sub = re.match(r"^###\s+([A-Za-z]+)\s+·", line)
        if sub and section == "upcoming":
            category = sub.group(1)
            continue
        head = TODAY_HEAD.match(line)
        if head:
            section, section_date = "today", head.group(1)
            feed["today"].setdefault(section_date, {"rows": [], "meta": {}})
            continue
        if line.startswith("## "):
            section = "upcoming" if line[3:].strip().lower().startswith("upcoming") else None
            category = ""
            continue
        if section == "today":
            meta = re.match(r"^(start|next|protected|anki):\s*(.+)$", line.strip(), re.I)
            if meta:
                feed["today"][section_date]["meta"][meta.group(1).lower()] = meta.group(2).strip()
                continue
        item = ITEM.match(line)
        if not item or item.group(1).lower() == "x" or section is None:
            continue
        fields = [f.strip() for f in item.group(2).split("|")]
        if section == "upcoming":
            if len(fields) < 4 or not DATE.match(fields[0]):
                continue
            date, work, purpose, done = fields[:4]
            link = fields[4] if len(fields) > 4 else ""
            opts = parse_options(fields[5]) if len(fields) > 5 else {}
            feed["upcoming"].append({"date": date, "work": work, "purpose": purpose, "done": done, "link": link, "opts": opts, "cat": category})
        else:
            if len(fields) < 3:
                continue
            work, purpose, done = fields[:3]
            link = fields[3] if len(fields) > 3 else ""
            opts = parse_options(fields[4]) if len(fields) > 4 else {}
            feed["today"][section_date]["rows"].append({"work": work, "purpose": purpose, "done": done, "link": link, "opts": opts})
    return feed


def local_tz() -> dt.tzinfo:
    return dt.datetime.now().astimezone().tzinfo


def due_at(item_date: str | None, opts: dict) -> dt.datetime | None:
    raw = opts.get("due") or (f"{item_date} 23:59" if item_date else None)
    if not raw:
        return None
    try:
        return dt.datetime.strptime(raw, "%Y-%m-%d %H:%M").replace(tzinfo=local_tz())
    except ValueError:
        try:
            return dt.datetime.strptime(raw, "%Y-%m-%d").replace(hour=23, minute=59, tzinfo=local_tz())
        except ValueError:
            return None


def iso(moment: dt.datetime) -> str:
    return moment.replace(microsecond=0).isoformat()


def build_payload(feed: dict, now: dt.datetime) -> dict:
    today = now.date()
    today_key = today.isoformat()
    section = feed["today"].get(today_key, {"rows": [], "meta": {}})
    rows, actions, deadlines, row_items = [], [], [], []

    def add_row(item: dict, *, upcoming: bool) -> None:
        opts = item["opts"]
        due = due_at(item.get("date"), opts)
        if upcoming:
            days = (dt.date.fromisoformat(item["date"]) - today).days
            when = "today" if days == 0 else ("tomorrow" if days == 1 else f"in {days} days")
            why = opts.get("why") or f"Due {dt.date.fromisoformat(item['date']):%b %-d} ({when})."
        else:
            why = opts.get("why") or "On today's plan."
        row_id = slug(("opp-" if upcoming else "today-") + item["work"])
        base = row_id
        n = 2
        while any(r["id"] == row_id for r in rows):
            row_id, n = f"{base}-{n}", n + 1
        basis = "OFFICIAL" if opts.get("official") else ("INFERENCE" if opts.get("inference") else "PLAN")
        rows.append({
            "id": row_id,
            "work": clip(f"{item['cat']} · {item['work']}" if item.get("cat") else item["work"]),
            "purpose": clip(item["purpose"] or "See source."),
            "studyMethod": clip(opts.get("how") or ("Open the link, use the saved application packet, submit, save the receipt." if upcoming else "Open the source and work to the done-when line.")),
            "doneWhen": clip(item["done"] or "Done."),
            "time": clip(opts.get("time") or ("30-60 min" if upcoming else "unscheduled")),
            "whyNow": clip(why),
            "basis": basis,
        })
        row_items.append((row_id, item, due))

    for item in section["rows"][:MAX_ROWS]:
        add_row(item, upcoming=False)

    window = []
    for item in feed["upcoming"]:
        try:
            date = dt.date.fromisoformat(item["date"])
        except ValueError:
            continue
        lead = item["opts"].get("lead", 14)
        if date - dt.timedelta(days=lead) <= today <= date:
            window.append(item)
    window.sort(key=lambda i: (not i["opts"].get("pin"), not i["opts"].get("required"), i["date"]))
    for item in window[: min(MAX_UPCOMING, MAX_ROWS - len(rows))]:
        add_row(item, upcoming=True)

    # Actions: links for rows with deadlines first, then the rest, max three.
    ordered = sorted(row_items, key=lambda t: (t[2] is None, t[2] or now))
    link_for: dict[str, str] = {}
    for row_id, item, _ in ordered:
        link = item["link"]
        if len(actions) < MAX_ACTIONS and link.startswith("https://"):
            action_id = f"a-{row_id}"[:100]
            actions.append({"id": action_id, "label": clip(item["work"])[:60], "kind": "source", "url": link})
            link_for[row_id] = action_id

    for row_id, item, due in ordered:
        if due is None or due < now or len(deadlines) >= MAX_DEADLINES:
            continue
        reminders = []
        prep = (due - dt.timedelta(days=3)).replace(hour=9, minute=0, second=0, microsecond=0)
        check = (due - dt.timedelta(days=1)).replace(hour=18, minute=0, second=0, microsecond=0)
        if due - now > dt.timedelta(hours=1):
            if prep > now - dt.timedelta(hours=24) and prep < due:
                reminders.append({"id": "prep", "at": iso(prep), "kind": "preparation"})
            if row_id in link_for and check > now - dt.timedelta(hours=24) and check < due:
                reminders.append({"id": "check", "at": iso(check), "kind": "checkpoint"})
        entry = {"id": f"d-{row_id}"[:100], "rowID": row_id, "dueAt": iso(due), "required": bool(item["opts"].get("required")), "reminders": reminders}
        if row_id in link_for:
            entry["actionID"] = link_for[row_id]
        deadlines.append(entry)

    meta = section["meta"]
    upcoming_left = [i for i in feed["upcoming"] if i["date"] >= today_key and i not in window[:MAX_UPCOMING]]
    upcoming_left.sort(key=lambda i: i["date"])
    default_next = "; ".join(f"{dt.date.fromisoformat(i['date']):%b %-d} {i['work']}" for i in upcoming_left[:3]) or "Nothing else in the feed."
    payload = {
        "schemaVersion": 2,
        "generatedAt": now.astimezone(dt.timezone.utc).isoformat().replace("+00:00", "Z"),
        "rows": rows,
        "next": clip(meta.get("next") or f"Next: {default_next}"),
        "protected": clip(meta.get("protected") or "unscheduled"),
        "start": clip(meta.get("start") or (f"Start with: {rows[0]['work']}" if rows else "No feed items today.")),
        "actions": actions,
    }
    anki = meta.get("anki", "")
    nums = re.findall(r"(new|reviewed)\s+(\d+)", anki.lower())
    if nums:
        counts = dict(nums)
        payload["anki"] = {"status": "available", "newCards": int(counts.get("new", 0)), "reviewedToday": int(counts.get("reviewed", 0))}
    elif anki.lower().startswith("unavailable"):
        payload["anki"] = {"status": "unavailable"}
    if deadlines:
        payload["deadlines"] = deadlines
    return payload


def same_content(a: dict, b: dict) -> bool:
    strip = lambda d: {k: v for k, v in d.items() if k != "generatedAt"}  # noqa: E731
    return strip(a) == strip(b)


def current_payload() -> dict | None:
    _, path, _, _ = storage_paths()
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def write_history(payload: dict, now: dt.datetime) -> None:
    root, _, _, _ = storage_paths()
    history = root / "history"
    history.mkdir(mode=0o700, exist_ok=True)
    target = history / f"{now.date().isoformat()}.json"
    target.write_text(json.dumps(payload, indent=1, ensure_ascii=False) + "\n")
    os.chmod(target, 0o600)
    cutoff = now.date() - dt.timedelta(days=HISTORY_DAYS)
    for old in history.glob("*.json"):
        try:
            if dt.date.fromisoformat(old.stem) < cutoff:
                old.unlink()
        except ValueError:
            pass


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("publish", "show"):
        p = sub.add_parser(name)
        p.add_argument("--feed", default=str(DEFAULT_FEED))
        p.add_argument("--date", help="YYYY-MM-DD: preview what that day would show (show only)")
        p.add_argument("--force", action="store_true")
    sub.add_parser("history", help="List saved daily snapshots")
    lst = sub.add_parser("list", help="All open Upcoming items grouped by category")
    lst.add_argument("--feed", default=str(DEFAULT_FEED))
    args = parser.parse_args()

    if args.command == "history":
        root, _, _, _ = storage_paths()
        for path in sorted((root / "history").glob("*.json")):
            data = json.loads(path.read_text())
            print(path.stem, "|", "; ".join(r["work"] for r in data.get("rows", [])) or "(no rows)")
        return 0

    if args.command == "list":
        today = dt.date.today()
        feed = parse_feed(pathlib.Path(args.feed).read_text(encoding="utf-8"))
        groups: dict[str, list] = {}
        for item in feed["upcoming"]:
            if item["date"] >= today.isoformat():
                groups.setdefault(item.get("cat") or "Other", []).append(item)
        for cat, items in groups.items():
            print(f"\n{cat}")
            for item in sorted(items, key=lambda i: i["date"]):
                date = dt.date.fromisoformat(item["date"])
                opens = date - dt.timedelta(days=item["opts"].get("lead", 14))
                state = "showing" if opens <= today else f"shows {opens:%b %-d}"
                flag = " [required]" if item["opts"].get("required") else ""
                print(f"  {date:%b %-d %Y}  {item['work']}{flag}  ({state})")
        return 0

    now = dt.datetime.now().astimezone()
    if args.command == "show" and args.date:
        now = dt.datetime.combine(dt.date.fromisoformat(args.date), dt.time(8, 0), tzinfo=local_tz())
    try:
        feed = parse_feed(pathlib.Path(args.feed).read_text(encoding="utf-8"))
        payload = build_payload(feed, now)
        validate_payload(payload, now=now.astimezone(dt.timezone.utc))
    except (OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2

    if args.command == "show":
        print(json.dumps(payload, indent=1, ensure_ascii=False))
        return 0

    old = current_payload()
    if not args.force and old and same_content(old, payload):
        try:
            age = now - dt.datetime.fromisoformat(old["generatedAt"].replace("Z", "+00:00"))
        except (KeyError, ValueError):
            age = REPUBLISH_AFTER
        if age < REPUBLISH_AFTER:
            print("unchanged; skipped")
            return 0
    try:
        publish_payload(payload)
        write_history(payload, now)
    except (OSError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    print(f"published {len(payload['rows'])} rows at {payload['generatedAt']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
