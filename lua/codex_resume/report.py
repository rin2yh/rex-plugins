import base64
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time


UUID = r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"


def foreground_codex():
    pid = os.getppid()
    while pid > 1:
        process = subprocess.run(
            ["/bin/ps", "-p", str(pid), "-o", "ppid=,pgid=,tpgid=,tty=,comm="],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            universal_newlines=True,
            check=True,
        )
        parent, group, foreground, tty, command = process.stdout.strip().split(maxsplit=4)
        if Path(command).name == "codex":
            if group == foreground and re.fullmatch(r"ttys[0-9]+|pts/[0-9]+", tty):
                return pid, Path("/dev") / tty
            return None
        pid = int(parent)
    return None


def startup_conversation(pid, tty, token, event_id):
    process = subprocess.check_output(
        ["/bin/ps", "-ww", "-p", str(pid), "-o", "lstart=,args="],
        universal_newlines=True,
    ).strip().split(maxsplit=5)
    identity = hashlib.sha256(
        f"{token}:{pid}:{' '.join(process[:5])}".encode()
    ).hexdigest()
    args = process[5] if len(process) == 6 else ""
    explicit = re.match(rf"(?:/[^\n]*?/)?codex +resume +({UUID})(?: |$)", args)
    home = Path(os.environ.get("CODEX_HOME") or (Path.home() / ".codex"))
    directory = home / "rex-codex-resume"
    directory.mkdir(mode=0o700, exist_ok=True)
    with (directory / ("-".join(tty.parts[2:]) + ".state")).open("a+") as state:
        fcntl.flock(state, fcntl.LOCK_EX)
        state.seek(0)
        saved = state.read().split()
        if len(saved) == 2 and saved[0] == identity:
            return saved[1]
        conversation = explicit.group(1) if explicit else event_id
        state.seek(0)
        state.truncate()
        state.write(f"{identity} {conversation}\n")
        return conversation


def report(terminal, owner, token, session_id):
    body = f"pid={owner}:time={int(time.time())}"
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
    session_id = event.get("session_id")
    if not isinstance(session_id, str) or not re.fullmatch(UUID, session_id):
        return
    owner = foreground_codex()
    if owner is None:
        return
    pid, tty = owner
    if startup_conversation(pid, tty, token, session_id) != session_id:
        return
    transcript = event.get("transcript_path")
    if isinstance(transcript, str) and Path(transcript).is_file():
        with tty.open("wb") as terminal:
            report(terminal, pid, token, session_id)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError):
        pass
