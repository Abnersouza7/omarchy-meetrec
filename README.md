<h1 align="center">🎙️ meetrec for Omarchy</h1>

<p align="center">
  An <a href="https://omarchy.org">Omarchy</a> bar widget for <a href="https://github.com/Abnersouza7/meetrec"><b>meetrec</b></a>,<br>
  a local call recorder with live GPU transcription and a Claude Code copilot.
</p>

<p align="center"><img src="preview.png" width="402" alt="meetrec panel: recording for 12 min, live transcript tail, past calls"></p>

> [!IMPORTANT]
> **This widget needs the meetrec recorder.** The widget only shows and controls it; the recording and the transcription happen in a separate user service (Python, ffmpeg, faster-whisper; an NVIDIA GPU is recommended). Install meetrec first: **[setup guide](https://github.com/Abnersouza7/meetrec#-install)**. Without it, the widget shows a "not installed" panel with a link to that guide.

> [!WARNING]
> meetrec records the audio of your calls, **other people's voices included**. Recording-consent laws vary by country and state: tell people they are being recorded. Everything stays on your disk. If you use the optional Claude Code terminal, the transcript text goes to Anthropic.

## ✨ What you get

| Bar icon | Meaning |
|---|---|
| 󰍬 dimmed | meetrec is running and waiting for a call |
| 󰑊 pulsing + `12m` | recording, with elapsed minutes |
| 󰀦 red | service stopped, or recording with no new transcript for 2+ min (the transcriber is likely stuck) |
| 󰍭 dimmed | meetrec is not installed |

**The panel** (click the icon):
- **Record now / Stop**: start a recording by hand, or end one early (also ends an automatic recording)
- **Follow**: opens a terminal with `tail -F` of the live transcript
- **Restart / Start service** when the recorder is down
- The last 3 lines being transcribed, live
- **Past recordings**, grouped by day, with title (from `summary.md`), duration and line count. Click a row to open the summary or transcript; ▶ plays your track and the others' track mixed in `mpv`; 󰉋 opens the folder.

**Shortcuts:** middle-click the icon = record/stop · in the panel, **R** = record/stop, **O** = open `~/meetings`, **Esc** = close.

Translations: English and Brazilian Portuguese (`i18n/`). The widget follows the language picked in **Setup > Language**.

## 📦 Install

1. Install and start [meetrec](https://github.com/Abnersouza7/meetrec#-install).
2. Add the widget:

```bash
omarchy plugin add https://github.com/Abnersouza7/omarchy-meetrec --enable
```

Or put it on the bar yourself:

```bash
omarchy bar put abner.meetrec --section right
```

Update with `omarchy plugin update abner.meetrec`, remove with `omarchy plugin remove abner.meetrec`.

## 🔧 What it runs

So you know what an unsandboxed plugin does on your machine:

| When | Command |
|---|---|
| every 5 s (2 s while recording or open) | `python3 status.py`: reads `systemctl --user` state, `pgrep` for the recorder's ffmpeg, and lists `~/meetings` (newest 30) |
| Record / Stop | `systemctl --user kill -s USR1` / `USR2 --kill-whom=main meetrec` |
| Restart | `systemctl --user restart meetrec` |
| Follow | `xdg-terminal-exec tail -F <meeting>/transcript.md` |
| ▶ | `mpv <meeting>/mic.opus --external-file=<meeting>/sys.opus` |
| open | `xdg-open` on the summary, transcript or folder |

No network access, no root, no second Quickshell process. `MEETREC_DIR` is honored if you changed where meetrec saves calls (set it in the shell's environment).

## 🧪 Test

```bash
python3 status.py test   # title parser self-check
python3 status.py        # the JSON the widget reads
omarchy plugin validate .
```

## License

MIT
