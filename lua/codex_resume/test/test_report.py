import hashlib
import io
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import report


class ReportTest(unittest.TestCase):
    def test_finds_terminal_through_detached_hook_shell(self):
        processes = [
            subprocess.CompletedProcess([], 0, "42 50 0 ?? sh\n"),
            subprocess.CompletedProcess([], 0, "12 42 42 ttys007 /opt/bin/codex\n"),
        ]
        with patch.object(report.os, "getppid", return_value=50):
            with patch.object(report.subprocess, "run", side_effect=processes):
                self.assertEqual(report.foreground_codex(), (42, Path("/dev/ttys007")))

    def test_skips_detached_codex_server(self):
        process = subprocess.CompletedProcess([], 0, "1 42 0 ?? codex\n")
        with patch.object(report.os, "getppid", return_value=42):
            with patch.object(report.subprocess, "run", return_value=process):
                self.assertIsNone(report.foreground_codex())

    def test_requires_saved_transcript(self):
        session_id = "01234567-89ab-4def-8abc-0123456789ab"
        with tempfile.TemporaryDirectory() as directory:
            transcript = Path(directory) / "rollout.jsonl"
            event = {"session_id": session_id, "transcript_path": str(transcript)}
            self.assertIsNone(report.conversation_id(event))
            transcript.touch()
            self.assertEqual(report.conversation_id(event), session_id)

    def test_clear_report_is_signed(self):
        terminal = io.BytesIO()
        with patch.object(report.time, "time", return_value=123):
            report.report(terminal, 42, "test-token", None)
        body = b"pid=42:time=123:clear=1"
        mac = hashlib.sha256(body + b":test-token").hexdigest().encode()
        self.assertEqual(terminal.getvalue(), b"\x1b]7577;" + body + b":mac=" + mac + b"\x07")
