#!/usr/bin/env python3
"""deskcal daemon: renders the system-calendar month view to a cache file.
One long-lived process amortizes the slow EDS connect; the widget just reads the file."""
import fcntl
import os
import sys
import time

sys.path.insert(0, "/home/kjaymiller/.local/bin")
import deskcal_data  # noqa: E402

CACHE = os.path.expanduser("~/.cache/deskcal.markup")
AGENDA_CACHE = os.path.expanduser("~/.cache/deskcal-agenda.markup")
LOCK = os.path.expanduser("~/.cache/deskcal.lock")


def write_atomic(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def main():
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        print("another deskcal daemon is running", file=sys.stderr)
        return 0

    last = None
    last_agenda = None
    while True:
        try:
            grid, agenda = deskcal_data.render_with_summaries()
            grid_text = "\n".join(grid) + "\n"
            agenda_text = "\n".join(agenda) + "\n"
            if grid_text != last:
                write_atomic(CACHE, grid_text)
                last = grid_text
            if agenda_text != last_agenda:
                write_atomic(AGENDA_CACHE, agenda_text)
                last_agenda = agenda_text
        except Exception as e:
            err = f'<span foreground="#f53c3c">calendar error: {e}</span>'
            write_atomic(CACHE, err + "\n")
            write_atomic(AGENDA_CACHE, err + "\n")
        time.sleep(60)


if __name__ == "__main__":
    main()
