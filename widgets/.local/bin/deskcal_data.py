#!/usr/bin/env python3
"""Print the current month (grid + agenda) as Pango markup for the deskcal widget."""
import calendar
import datetime
import html
import sys
import time

import gi

gi.require_version("ECal", "2.0")
from gi.repository import ECal, EDataServer, ICalGLib

TODAY = datetime.date.today()
NBSP = "\u00a0"
PURPLE = "#a979ec"
DIM = "#bac2de"
FG = "#cdd6f4"
MAX_EVENTS = 10  # cap the upcoming-events list; the rest is summarized as "+N more"


def epoch(tt, tzid):
    if getattr(tt, "is_date", lambda: False)():
        return tt.as_timet()
    zone = ICalGLib.Timezone.get_builtin_timezone_from_tzid(tzid) if tzid else None
    if zone is None and tt.is_utc():
        zone = ICalGLib.Timezone.get_utc_timezone()
    return tt.as_timet_with_zone(zone) if zone else tt.as_timet()


def month_events(view):
    reg = EDataServer.SourceRegistry.new_sync(None)
    start = datetime.datetime(view.year, view.month, 1)
    end = datetime.datetime(view.year + (view.month == 12), view.month % 12 + 1, 1)
    sexp = (
        f'(occur-in-time-range? (make-time "{start:%Y%m%dT%H%M%S}")'
        f' (make-time "{end:%Y%m%dT%H%M%S}"))'
    )
    out = {}
    for src in reg.list_sources(EDataServer.SOURCE_EXTENSION_CALENDAR):
        if "Birthdays" in src.get_display_name():
            continue
        try:
            client = ECal.Client.connect_sync(src, ECal.ClientSourceType.EVENTS, 10, None)
            ok, objs = client.get_object_list_sync(sexp, None)
        except Exception:
            continue
        for comp in objs:
            st = comp.get_dtstart()
            start_e = epoch(st, st.get_tzid())
            d = datetime.datetime.fromtimestamp(start_e).date()
            out.setdefault(d, []).append(start_e)
    return out


def render_with_summaries():
    """Like render() but includes summaries (kept separate for clarity)."""
    import re

    reg = EDataServer.SourceRegistry.new_sync(None)
    start = datetime.datetime(TODAY.year, TODAY.month, 1)
    # query through the end of next month so the agenda has upcoming events
    end_month = TODAY.month + 2
    end_year = TODAY.year + (end_month - 1) // 12
    end = datetime.datetime(end_year, (end_month - 1) % 12 + 1, 1)
    sexp = (
        f'(occur-in-time-range? (make-time "{start:%Y%m%dT%H%M%S}")'
        f' (make-time "{end:%Y%m%dT%H%M%S}"))'
    )
    evs = {}
    for src in reg.list_sources(EDataServer.SOURCE_EXTENSION_CALENDAR):
        if "Birthdays" in src.get_display_name():
            continue
        try:
            client = ECal.Client.connect_sync(src, ECal.ClientSourceType.EVENTS, 10, None)
            ok, objs = client.get_object_list_sync(sexp, None)
        except Exception:
            continue
        for comp in objs:
            st = comp.get_dtstart()
            start_e = epoch(st, st.get_tzid())
            d = datetime.datetime.fromtimestamp(start_e).date()
            evs.setdefault(d, []).append((start_e, html.escape(comp.get_summary() or "(untitled)")))
    for v in evs.values():
        v.sort()

    def day(d):
        if not d:
            return NBSP * 2
        date = datetime.date(TODAY.year, TODAY.month, d)
        s = f"{d:2d}"
        if date == TODAY:
            return f'<span weight="bold" foreground="{PURPLE}">{s}</span>'
        if date in evs:
            return f'<span foreground="{FG}" underline="low">{s}</span>'
        return f'<span foreground="{FG}">{s}</span>'

    lines = [f'<span foreground="{FG}" weight="bold">{TODAY:%B %Y}</span>']
    lines.append(f'<span foreground="{DIM}">' + NBSP.join(f"{n:>2}" for n in ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]) + "</span>")
    for week in calendar.Calendar(firstweekday=0).monthdayscalendar(TODAY.year, TODAY.month):
        lines.append(NBSP.join(day(d) for d in week))

    # upcoming events only: future days, plus today's events that haven't started yet
    now = time.time()
    upcoming = {}
    for d, lst in evs.items():
        if d > TODAY:
            upcoming[d] = lst
        elif d == TODAY:
            upcoming[d] = [(e, s) for e, s in lst if e >= now]

    agenda = [f'<span foreground="{DIM}">upcoming</span>']
    total = sum(len(v) for v in upcoming.values())
    shown = 0
    for date in sorted(upcoming):
        if shown >= MAX_EVENTS:
            break
        when = "Today" if date == TODAY else date.strftime("%a %d")
        if date != TODAY and date.month != TODAY.month:
            when = date.strftime("%a %b %d")  # disambiguate next-month dates
        agenda.append(f'<span foreground="{PURPLE}" weight="bold">{when}</span>')
        for start_e, summary in upcoming[date]:
            if shown >= MAX_EVENTS:
                break
            t = datetime.datetime.fromtimestamp(start_e).strftime("%H:%M")
            agenda.append(f"{NBSP * 2}{t}{NBSP}{NBSP}{summary}")
            shown += 1
    if total > shown:
        agenda.append(f'<span foreground="{DIM}">+{total - shown} more…</span>')
    elif total == 0:
        agenda.append(f'<span foreground="{DIM}">no upcoming events</span>')

    def vis(s):
        return len(re.sub(r"<[^>]*>", "", s))

    # pad both blocks to a common width so the grid and agenda share a right edge
    width = max(vis(l) for l in lines + agenda)

    def pad(ls):
        return [(NBSP * (width - vis(l))) + l for l in ls]

    return pad(lines), pad(agenda)


if __name__ == "__main__":
    sys.stdout.write("\n".join(render_with_summaries()) + "\n")
