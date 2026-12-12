# Inky node installer

The [InkyDocker hub](https://github.com/Andersoersted/inkydocker) uses this installer for 64-bit Raspberry Pi OS Lite (Bookworm or newer). The display app, driver requirements and hardware tests live in [rpiinky](https://github.com/Andersoersted/rpiinky).

Open **Displays → New Pi Setup** in the hub for a configured download or copy the SSH command. Keep those downloads private. For a standalone Pi you can also download this repository and run `sudo bash install.sh`. The installer enables SPI and I²C, installs the service, checks the installed driver version and reboots. Keep the Pi on a trusted network.

The hub bundles a Git snapshot of the tested app. The standalone command fetches the same revision from GitHub. Both leave a normal checkout tracking `origin/main` in `/opt/rpiinky` so **Update App & Reboot** continues to work. A repeat install can fast-forward a clean checkout. It refuses to overwrite a modified or newer checkout.

## Releasing a driver update

1. Test and push rpiinky first. Set `RPIINKY_REVISION` to its full commit and `INKY_VERSION` to its exact driver pin in [install.sh](install.sh).
2. Run `bash -n install.sh`, `shellcheck install.sh` and the installer tests, then push this repository.
3. Update the installer lock in InkyDocker and deploy the hub. Its build verifies the pinned installer, app and driver before packaging the download.
