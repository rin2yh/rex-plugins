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

    def test_stops_at_nested_codex_without_a_terminal(self):
        processes = [
            subprocess.CompletedProcess([], 0, "42 50 0 ?? codex\n"),
            subprocess.CompletedProcess([], 0, "12 42 42 ttys007 codex\n"),
        ]
        with patch.object(report.os, "getppid", return_value=50):
            with patch.object(report.subprocess, "run", side_effect=processes) as ps:
                self.assertIsNone(report.foreground_codex())
                self.assertEqual(ps.call_count, 1)

    def test_pins_first_conversation_until_owner_changes(self):
        tty = Path("/dev/ttys007")
        command = "Wed Dec 16 23:00:00 2026 codex"
        with tempfile.TemporaryDirectory() as directory:
            with patch.dict(report.os.environ, {"CODEX_HOME": directory}):
                with patch.object(report.subprocess, "check_output", return_value=command):
                    self.assertEqual(report.startup_conversation(42, tty, "token", "first"), "first")
                    self.assertEqual(report.startup_conversation(42, tty, "token", "second"), "first")
                    self.assertEqual(report.startup_conversation(43, tty, "token", "second"), "second")

    def test_prefers_explicit_resume_id_over_first_hook(self):
        session_id = "01234567-89ab-4def-8abc-0123456789ab"
        command = f"Wed Dec 16 23:00:00 2026 /opt/bin/codex resume {session_id}"
        with tempfile.TemporaryDirectory() as directory:
            with patch.dict(report.os.environ, {"CODEX_HOME": directory}):
                with patch.object(report.subprocess, "check_output", return_value=command):
                    self.assertEqual(
                        report.startup_conversation(42, Path("/dev/ttys007"), "token", "other"),
                        session_id,
                    )

    def test_report_is_signed(self):
        terminal = io.BytesIO()
        session_id = "01234567-89ab-4def-8abc-0123456789ab"
        with patch.object(report.time, "time", return_value=123):
            report.report(terminal, 42, "test-token", session_id)
        wire = terminal.getvalue()
        body, mac = wire[len(b"\x1b]7577;"):-1].rsplit(b":mac=", 1)
        self.assertTrue(body.startswith(b"pid=42:time=123:argv="))
        self.assertEqual(mac, hashlib.sha256(body + b":test-token").hexdigest().encode())
