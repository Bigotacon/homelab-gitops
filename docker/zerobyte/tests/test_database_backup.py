import contextlib
import importlib.util
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch


def load(name):
    path = Path(__file__).resolve().parents[1] / "scripts" / (name + ".py")
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


db = load("database-backup")


class DatabaseTests(unittest.TestCase):
    def test_committed_wal_not_uncommitted_data(self):
        with tempfile.TemporaryDirectory() as folder:
            src = Path(folder) / "source.db"
            out = Path(folder) / "copy.db"
            with contextlib.closing(sqlite3.connect(src)) as conn:
                conn.execute("PRAGMA journal_mode=WAL")
                conn.execute("CREATE TABLE test (value TEXT)")
                conn.execute("INSERT INTO test VALUES ('committed')")
                conn.commit()
                conn.execute("INSERT INTO test VALUES ('uncommitted')")
                db.sqlite_backup(src, out)
                with contextlib.closing(sqlite3.connect(out)) as copy:
                    self.assertEqual(copy.execute("SELECT value FROM test").fetchall(), [("committed",)])
                    self.assertEqual(copy.execute("PRAGMA integrity_check").fetchall(), [("ok",)])
                self.assertFalse(Path(str(out) + "-wal").exists())

    def test_empty_placeholder_only_without_sidecars(self):
        with tempfile.TemporaryDirectory() as folder:
            src = Path(folder) / "empty.sqlite"
            src.touch()
            self.assertTrue(db.empty_placeholder(src))
            wal = Path(str(src) + "-wal")
            wal.touch()
            self.assertFalse(db.empty_placeholder(src))
            wal.unlink()
            src.write_bytes(b"not SQLite")
            self.assertFalse(db.empty_placeholder(src))
            with self.assertRaises(RuntimeError):
                db.sqlite_backup(src, Path(folder) / "copy.db")

    def test_failed_export_keeps_previous_verified_set(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            stage = root / "stage"
            stage.mkdir()
            dest = root / "exports"
            dest.mkdir()
            current = dest / "current"
            current.mkdir()
            (current / "manifest.json").write_text("previous")
            with patch.multiple(db, DATA=root, DEST=dest, REQUIRED=[], OPTIONAL=[]), \
                    patch.object(db, "mariadb", side_effect=RuntimeError("test failure")), \
                    patch.object(db, "postgres", side_effect=RuntimeError("test failure")):
                self.assertEqual(db.backup_set(stage), 1)
            self.assertEqual((current / "manifest.json").read_text(), "previous")

    def test_verified_set_replaces_previous_atomically(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            dest = root / "exports"
            dest.mkdir()
            previous = dest / "current"
            previous.mkdir()
            (previous / "manifest.json").write_text(json.dumps({"format": db.FORMAT}))
            (previous / "old").write_text("previous")
            stage = root / "stage"
            stage.mkdir()

            def mock_dump(target, log):
                target.write_bytes(b"test data")

            with patch.multiple(db, DATA=root, DEST=dest, REQUIRED=[], OPTIONAL=[]), \
                    patch.object(db, "mariadb", side_effect=mock_dump), \
                    patch.object(db, "postgres", side_effect=lambda c, n, t, l: mock_dump(t, l)), \
                    patch.object(db, "root_private_directory"):
                self.assertEqual(db.backup_set(stage), 0)
            self.assertTrue((stage / "payload/old").exists())
            self.assertFalse((previous / "old").exists())
            manifest = json.loads((previous / "manifest.json").read_text())
            self.assertEqual(len(manifest["results"]), 3)
            for row in manifest["results"]:
                self.assertEqual(db.digest(previous / row["file"]), row["sha256"])

    def test_unrecognized_current_is_not_replaced(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            current = root / "current"
            current.mkdir()
            payload = root / "payload"
            payload.mkdir()
            with patch.object(db, "root_private_directory"):
                with self.assertRaises(RuntimeError):
                    db.publish(payload, current)
            self.assertTrue(current.is_dir())
            self.assertTrue(payload.is_dir())


if __name__ == "__main__":
    unittest.main()
