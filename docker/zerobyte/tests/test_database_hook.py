import http.client
import importlib.util
from pathlib import Path
import threading
import unittest
from unittest.mock import patch

path = Path(__file__).resolve().parents[1] / "scripts/database-hook.py"
spec = importlib.util.spec_from_file_location("hook", path)
hook = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hook)


class HookTests(unittest.TestCase):
    def setUp(self):
        self.server = hook.HookServer(("127.0.0.1", 0), hook.HookHandler)
        self.server.secret = b"a" * 64
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.thread.join)
        self.addCleanup(self.server.shutdown)

    def post(self, token="a" * 64, body=hook.BODY, path="/database-backup"):
        conn = http.client.HTTPConnection("127.0.0.1", self.server.server_port, timeout=5)
        try:
            conn.request("POST", path, body, {hook.SECRET_HEADER: token})
            response = conn.getresponse()
            response.read()
            return response.status
        finally:
            conn.close()

    def test_wrong_secret_or_client_cannot_trigger(self):
        with patch.object(hook, "allowed_client", return_value=True), patch.object(hook, "run_export") as run:
            self.assertEqual(self.post(token="wrong"), 403)
            self.assertEqual(self.post(body=b"bad"), 400)
            self.assertEqual(self.post(path="/other"), 404)
            run.assert_not_called()
        with patch.object(hook, "allowed_client", return_value=False), patch.object(hook, "run_export") as run:
            self.assertEqual(self.post(), 403)
            run.assert_not_called()

    def test_failure_and_success_are_distinct(self):
        with patch.object(hook, "allowed_client", return_value=True), patch.object(hook, "run_export", return_value=False):
            self.assertEqual(self.post(), 503)
        with patch.object(hook, "allowed_client", return_value=True), patch.object(hook, "run_export", return_value=True):
            self.assertEqual(self.post(), 200)


if __name__ == "__main__":
    unittest.main()
