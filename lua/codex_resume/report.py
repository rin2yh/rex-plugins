import base64
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time


def foreground_codex():
    pid = os.getppid()
    while pid > 1:
        process = subprocess.run(
            ["/bin/ps", "-p", str(pid), "-o", "ppid=,pgid=,tpgid=,tty=,comm="],
            capture_output=True,
            text=True,
            check=True,
        )
        parent, group, foreground, tty, command = process.stdout.strip().split(maxsplit=4)
        if (
            Path(command).name == "codex"
            and group == foreground
            and re.fullmatch(r"ttys[0-9]+|pts/[0-9]+", tty)
        ):
            return pid, Path("/dev") / tty
        pid = int(parent)
    return None


def conversation_id(event):
    session_id = event.get("session_id")
    transcript = event.get("transcript_path")
    if (
        isinstance(session_id, str)
        and re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", session_id)
        and isinstance(transcript, str)
        and Path(transcript).is_file()
    ):
        return session_id
    return None


def report(terminal, owner, token, session_id):
    body = f"pid={owner}:time={int(time.time())}"
    if session_id is None:
        body += ":clear=1"
    else:
        argv = ("codex", "resume", session_id)
        encoded = ",".join(base64.b64encode(arg.encode()).decode() for arg in argv)
        body += f":argv={encoded}"
    mac = hashlib.sha256(f"{body}:{token}".encode()).hexdigest()
    terminal.write(f"\x1b]7577;{body}:mac={mac}\x07".encode())


def main():
    token = os.environ.get("OSC7577_TOKEN")
    if not token:
        return
    event = json.load(sys.stdin)
    if not isinstance(event, dict):
        return
    event_name = event.get("hook_event_name")
    if event_name not in (
        "SessionStart",
        "UserPromptSubmit",
        "Stop",
    ):
        return
    session_id = conversation_id(event)
    if session_id is None and event_name != "SessionStart":
        return
    owner = foreground_codex()
    if owner is not None:
        pid, tty = owner
        with tty.open("wb") as terminal:
            report(terminal, pid, token, session_id)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError):
        pass
