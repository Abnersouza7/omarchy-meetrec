#!/usr/bin/env python3
"""JSON for the bar widget: service state, live recording, past meetings (newest first)."""
import glob, json, os, re, subprocess, time

OUT = os.path.expanduser(os.environ.get("MEETREC_DIR", "~/meetings"))
STALE = 120  # s with no new transcript line while ffmpeg runs = transcriber likely stuck
TS = re.compile(r"^\[(\d\d):(\d\d):(\d\d)\] (.*)")


def run(*c):
    return subprocess.run(c, capture_output=True, text=True).stdout.strip()


def summary_title(first):
    """'# Chamada 2026-11-23 15:32 — One-to-one (pt-BR)' -> 'One-to-one'; heading formats vary per call."""
    t = re.sub(r"\([^)]*\)|\d{4}-\d\d-\d\d|\d\d:\d\d(\s*[–-]\s*\d\d:\d\d)?", "", first.lstrip("# "))
    t = re.sub(r"(?i)\b(chamada|summary|call|resumo|ended)\b:?", "", t)
    return re.sub(r"\s+", " ", t).strip(" ,—:-")


def meeting(d):
    tx, sm = os.path.join(d, "transcript.md"), os.path.join(d, "summary.md")
    lines = open(tx, errors="replace").read().splitlines() if os.path.exists(tx) else []
    head = lines[0] if lines else ""
    apps = (re.search(r"\(([^)]*)\)\s*$", head) or [None, ""])[1]
    title = ""
    if os.path.exists(sm):
        title = summary_title(open(sm, errors="replace").readline())
    said = [m for m in map(TS.match, lines) if m]
    secs = [int(h) * 3600 + int(mi) * 60 + int(s) for h, mi, s, _ in (m.groups() for m in said)]
    name = os.path.basename(d.rstrip("/"))
    return {
        "dir": d, "name": name,
        "date": name[:10], "time": name[11:13] + ":" + name[13:15],
        "title": title[:120], "apps": apps[:60], "manual": "manual" in apps,
        "minutes": round((secs[-1] - secs[0]) / 60) if len(secs) > 1 and secs[-1] >= secs[0] else 0,
        "lines": len(said), "summary": os.path.exists(sm),
        "audio": os.path.exists(os.path.join(d, "mic.opus")),
        "tail": [m.group(4)[:160] for m in said[-3:]],
        "mtime": os.path.getmtime(tx) if os.path.exists(tx) else 0,
    }


def status():
    dirs = sorted(glob.glob(os.path.join(OUT, "????-??-??_????/")), reverse=True)
    meetings = [meeting(d) for d in dirs[:30]]  # ponytail: 30 newest; paginate if the list ever matters
    state, current = "down", None
    if run("systemctl", "--user", "show", "meetrec", "-p", "LoadState", "--value") != "loaded":
        state = "missing"  # no meetrec.service: widget installed without the recorder
    elif run("systemctl", "--user", "is-active", "meetrec") == "active":
        pid = run("systemctl", "--user", "show", "meetrec", "-p", "MainPID", "--value")
        state = "idle"
        if pid and run("pgrep", "-P", pid, "-x", "ffmpeg") and meetings:
            current = meetings.pop(0)
            # Whisper output lags one 30 s chunk; a fresh meeting has no text yet
            age = time.time() - max(current["mtime"], os.path.getctime(current["dir"]))
            state = "stale" if age > STALE else "rec"
    return {"state": state, "current": current, "meetings": meetings}


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["test"]:
        for h, want in [("# Product Sync — 2026-11-18 (16:53–18:08)", "Product Sync"),
                        ("# Chamada Standards Working Group, 2026-11-19 14:00 (resumo)", "Standards Working Group"),
                        ("# Summary: call 2026-11-23 14:44 (ended 15:31)", ""),
                        ("# Chamada 2026-11-23 15:32 — One-to-one Alice × Bob (pt-BR)", "One-to-one Alice × Bob")]:
            assert summary_title(h) == want, (h, summary_title(h))
        sys.exit(print("ok"))
    print(json.dumps(status(), ensure_ascii=False))
