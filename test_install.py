"""Exercise the actual bootstrap in a private directory with simulated OS tools."""
import hashlib
import os
import shutil
from pathlib import Path
import subprocess
import tempfile
import unittest


class InstallerTest(unittest.TestCase):
    def rehearse(self, arch, correct=True):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            script = Path(__file__).with_name("install.sh").read_text()
            helper = b"installer\n"
            sha = hashlib.sha256(helper).hexdigest() if correct else "0" * 64
            script = (script.replace("@MANIFEST@", "a" * 64).replace("@PUBLIC_KEY@", "key")
                      .replace("@HELPER_SHA@", sha).replace("/usr/bin/python3", "fakepython")
                      .replace("/boot/", f"{work}/boot/").replace("/etc/apt/apt.conf.d/", f"{work}/"))
            (folder / "boot").mkdir()
            (folder / "boot/config.txt").touch()
            mocks = {
                "id": "echo 0", "dpkg": 'echo "$ARCH"', "curl": 'echo installer > "${!#}"',
                "fakepython": 'test "${INKY_PUBLIC_KEY}" = key && echo verified >> "$LOG"',
            }
            if not shutil.which("sha256sum", path="/usr/bin:/bin"):
                mocks["sha256sum"] = 'exec shasum -a 256 "$@"'
            for name in ("apt-get", "install", "raspi-config", "systemctl", "useradd", *mocks):
                program = folder / name
                program.write_text("#!/bin/bash\n" + mocks.get(name, 'echo "$0 $*" >> "$LOG"') + "\n")
                program.chmod(0o755)
            env = dict(PATH=f"{folder}:/usr/bin:/bin", ARCH=arch, LOG=str(folder / "log"),
                       INKY_HUB_URL="https://hub.local", INKY_DEFER_REBOOT="1")
            def run():
                return subprocess.run(["bash", "-c", script], env=env, text=True, capture_output=True)
            result = run()
            if correct and arch in ("armhf", "arm64"):
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(run().returncode, 0)
                self.assertEqual((folder / "boot/config.txt").read_text().count("spi0-0cs"), 1)
                self.assertEqual((folder / "log").read_text().count("verified"), 2)
                self.assertNotIn("reboot", (folder / "log").read_text())
            else:
                self.assertNotEqual(result.returncode, 0)
                if (folder / "log").exists():
                    self.assertNotIn("verified", (folder / "log").read_text())

    def test_zero_and_zero_two(self):
        for arch in ("armhf", "arm64"):
            self.rehearse(arch)

    def test_rejects_wrong_arch_and_modified_download(self):
        self.rehearse("amd64")
        self.rehearse("armhf", correct=False)
