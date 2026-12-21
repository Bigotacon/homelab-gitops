import contextlib
import io
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import configure as setup


class ConfigurationTests(unittest.TestCase):
    @patch.dict(os.environ, GG_ROMM_TOKEN="test-token")
    def test_repeat_and_rotation(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / ".env"
            romm = dict(IGDB_CLIENT_ID="test-id", IGDB_CLIENT_SECRET="test-secret")
            first = setup.prepare(path, romm, "original")
            before = path.read_bytes()
            self.assertEqual(first, setup.prepare(path, {}, "original"))
            self.assertGreaterEqual(len(first["GG_SESSION"]), 64)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            with self.assertRaises(ValueError):
                setup.prepare(path, romm, "rotated")
            self.assertEqual(before, path.read_bytes())

    def test_mount_and_vpn_drift(self):
        def container(*pairs):
            return dict(NetworkSettings={"Networks": {"proxynet": {}}},
                        Mounts=[dict(Type="bind", RW=True, Source=s, Destination=d)
                                for s, d in pairs])

        deps = dict(romarr=container(("games", "/roms"), ("dl", "/downloads")),
                    romm=container(("games", "/romm/library/roms")),
                    gluetun=dict(container(), Id="vpn"),
                    qbittorrent=dict(container(("dl", "/data/downloads")),
                                     HostConfig={"NetworkMode": "container:vpn"},
                                     Config={"Env": ["WEBUI_PORT=8081"]}))
        setup.mounts(deps)
        deps["qbittorrent"]["HostConfig"]["NetworkMode"] = "bridge"
        with self.assertRaises(ValueError):
            setup.mounts(deps)
        deps["qbittorrent"]["HostConfig"]["NetworkMode"] = "container:vpn"
        deps["romm"]["Mounts"][0]["Source"] = "other"
        with self.assertRaises(ValueError):
            setup.mounts(deps)

    @patch("sys.argv", ["configure.py", "--verify"])
    @patch("configure.run", side_effect=RuntimeError("private-token"))
    def test_sanitized_failure(self, _run):
        with contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(setup.main(), 1)
        self.assertNotIn("private-token", output.getvalue())
        self.assertIn("FAIL", output.getvalue())


if __name__ == "__main__":
    unittest.main()
