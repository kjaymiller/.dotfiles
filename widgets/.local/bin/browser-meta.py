#!/home/kjaymiller/.cache/cdp-venv/bin/python
"""browser-meta: get URL/title/og:meta (and optionally HTML) of the active tab
in the currently focused Zen or Chrome window on niri.

Usage:
  browser-meta.py            # prints url=, title=, og:*=, twitter:*= lines
  browser-meta.py --html     # additionally prints html=<entire page HTML>

Requires the browser to run with a debug port:
  Chrome: --remote-debugging-port=9222 (+ --user-data-dir != default, Chrome 136+)
  Zen:    --remote-debugging-port=9223 + devtools.debugger.remote-enabled=true
"""
import argparse
import asyncio
import json
import re
import subprocess
import sys
import urllib.request
from html.parser import HTMLParser

import websockets

CHROME_PORT = 9222
ZEN_PORT = 9223


def focused_window():
    try:
        out = subprocess.run(["niri", "msg", "--json", "focused-window"],
                             capture_output=True, text=True, timeout=3).stdout
        win = json.loads(out)
        return win.get("app_id", ""), win.get("title", "")
    except Exception:
        return "", ""


class MetaParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.meta = {}

    def handle_starttag(self, tag, attrs):
        if tag != "meta":
            return
        d = dict(attrs)
        key = d.get("property") or d.get("name") or ""
        if key.startswith(("og:", "twitter:")) and d.get("content"):
            # first definition wins (like most scrapers)
            self.meta.setdefault(key, d["content"])


def parse_meta(html):
    p = MetaParser()
    try:
        p.feed(html[:2_000_000])  # og tags live in <head>; no need to parse it all
    except Exception:
        pass
    return p.meta


# ---------------------------------------------------------------- Chrome (CDP)
def chrome_pages(port):
    with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=3) as r:
        return [p for p in json.load(r) if p.get("type") == "page"]


def match_page(pages, title):
    if title:
        for p in pages:
            t = p.get("title", "")
            if t and (title == t or title.startswith(t + " - ") or title.endswith(" - " + t)):
                return p
    return pages[0] if pages else None


async def get_chrome(title, want_html):
    pages = chrome_pages(CHROME_PORT)
    page = match_page(pages, title)
    if not page:
        return None
    info = {"url": page.get("url", ""), "title": page.get("title", "")}
    ws_url = page.get("webSocketDebuggerUrl")
    if ws_url and want_html:
        async with websockets.connect(ws_url, max_size=100 * 1024 * 1024) as ws:
            await ws.send(json.dumps({"id": 1, "method": "Runtime.evaluate", "params": {
                "expression": "document.documentElement.outerHTML", "returnByValue": True}}))
            while True:
                msg = json.loads(await asyncio.wait_for(ws.recv(), timeout=10))
                if msg.get("id") == 1:
                    info["html"] = msg["result"]["result"]["value"]
                    break
    return info


# ------------------------------------------------------------- Zen (BiDi/CDP)
async def get_zen(title, want_html):
    async with websockets.connect(f"ws://127.0.0.1:{ZEN_PORT}/session",
                                  max_size=100 * 1024 * 1024) as ws:
        mid = 0
        session_id = None

        async def call(method, params=None):
            nonlocal mid
            mid += 1
            await ws.send(json.dumps({"id": mid, "method": method, "params": params or {}}))
            while True:
                msg = json.loads(await asyncio.wait_for(ws.recv(), timeout=15))
                if msg.get("id") == mid:
                    if "error" in msg:
                        raise RuntimeError(msg["error"])
                    return msg.get("result", {})

        try:
            for attempt in range(5):
                try:
                    res = await call("session.new", {"capabilities": {}})
                    session_id = res.get("sessionId")
                    break
                except RuntimeError as e:
                    if "session" not in str(e).lower() or attempt == 4:
                        raise
                    await asyncio.sleep(1)
            tree = await call("browsingContext.getTree", {"maxDepth": 0})
            contexts = tree.get("contexts", [])

            expr = "JSON.stringify({t: document.title, u: location.href" + \
                   (", h: document.documentElement.outerHTML" if want_html else "") + "})"
            best, fallback = None, None
            for ctx in contexts:
                try:
                    res = await call("script.evaluate", {"expression": expr,
                                                         "target": {"context": ctx["context"]}, "awaitPromise": False})
                    data = json.loads(res["result"]["value"])
                except Exception:
                    data = {"t": "", "u": ctx.get("url", "")}
                entry = {"url": data.get("u", ""), "title": data.get("t", "")}
                if want_html:
                    entry["html"] = data.get("h", "")
                if fallback is None:
                    fallback = entry
                if title and entry["title"] and (title == entry["title"] or
                                                 entry["title"] in title):
                    best = entry
                    break
            return best or fallback
        finally:
            if session_id:
                try:
                    await call("session.end", {"sessionId": session_id})
                except Exception:
                    pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--html", action="store_true", help="also dump page HTML")
    ap.add_argument("--app", help="app_id (default: read focused window from niri)")
    ap.add_argument("--title", help="window title (default: read focused window from niri)")
    args = ap.parse_args()

    app_id, win_title = (args.app, args.title) if args.app else focused_window()

    info = None
    if "zen" in (app_id or ""):
        info = asyncio.run(get_zen(win_title, True))
    elif "chrome" in (app_id or "").lower():
        info = asyncio.run(get_chrome(win_title, True))

    if not info or not info.get("url"):
        sys.exit(1)

    meta = parse_meta(info.get("html", ""))
    lines = [f"url={info['url']}", f"title={info.get('title', '')}"]
    for k, v in meta.items():
        lines.append(f"{k}={v}")
    if args.html:
        lines.append(f"html={info.get('html', '')}")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
