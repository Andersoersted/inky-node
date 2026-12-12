"""Rehearse Git checkout and retries without running any system provisioning."""

from pathlib import Path
import os
import subprocess
import tempfile
import unittest


def run(*args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, check=True, **kwargs).stdout.strip()


class InstallerTest(unittest.TestCase):
    def test_bundle_and_retries(self):
        with tempfile.TemporaryDirectory() as tmp:
            work = Path(tmp)
            app = work / "app"
            src = work / "source"
            src.mkdir()
            run("git", "init", "-b", "main", str(src))
            (src / "requirements.txt").write_text("inky==2.7.1\n")
            (src / "install.sh").write_text(
                'set -eu\ncd "$(dirname "$0")"\ntest "$INKY_PROVISION" = 1\n'
                'mkdir -p venv/bin\nprintf "#!/bin/sh\\necho 2.7.1\\n" >venv/bin/python\n'
                'chmod +x venv/bin/python\n'
            )
            run("git", "add", ".", cwd=src)
            run("git", "-c", "user.name=Test", "-c", "user.email=test@example.com",
                "commit", "-m", "fixture", cwd=src)
            revision = run("git", "rev-parse", "HEAD", cwd=src)
            run("git", "bundle", "create", str(work / "sample.bundle"), "main", cwd=src)

            script = Path(__file__).with_name("install.sh").read_text()
            pin = next(line for line in script.splitlines() if line.startswith("RPIINKY_REVISION="))
            script = (script.replace(pin, f"RPIINKY_REVISION={revision}")
                      .replace("/opt/rpiinky", str(app)).replace("/etc/inky-node", str(work / "config"))
                      .replace('$(id -u)', '0').replace('command -v raspi-config', 'true'))
            env = dict(os.environ, INKY_DEFER_REBOOT="1", INKY_SOURCE_BUNDLE=str(work / "sample.bundle"),
                       INKY_PAIRING_TOKEN="dummy", INKY_HUB_URL="http://hub.local")
            for _ in range(2):
                run("bash", "-c", script, env=env)
                self.assertEqual(run("git", "rev-parse", "HEAD", cwd=app), revision)
                self.assertEqual(run("git", "rev-parse", "--abbrev-ref", "@{u}", cwd=app), "origin/main")
                self.assertEqual(run("git", "remote", "get-url", "origin", cwd=app),
                                 "https://github.com/Andersoersted/rpiinky.git")
                self.assertEqual((work / "config/config.env").stat().st_mode & 0o777, 0o600)
            with self.assertRaises(subprocess.CalledProcessError):
                run("bash", "-c", script.replace("INKY_VERSION=2.7.1", "INKY_VERSION=0"), env=env)
            (app / "requirements.txt").write_text("local edits")
            with self.assertRaises(subprocess.CalledProcessError):
                run("bash", "-c", script, env=env)
            self.assertEqual((app / "requirements.txt").read_text(), "local edits")
