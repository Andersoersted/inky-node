# Inky node installer

`install.sh` is a template for an InkyDocker release. Use **Displays → Add Display** in the hub to run the rendered, pinned installer. It chooses the correct agent by Pi OS userspace, enables I²C and SPI, installs OS packages and configures the systemd units. The same template works for guided SSH and the manual command.

The sibling InkyDocker project's `build_pi_setup.py` embeds the signed manifest digest, release public key and manager digest. The installer checks the manager before execution. The manager verifies the manifest and armhf or arm64 archive and installs the pinned Python wheels offline. Use the same private signing key for future updates and keep it outside all three checkouts.

Run `bash -n install.sh` and `python3 -m unittest -v` here. Test both Pi packages (`armhf` and `arm64`) against the same x86-64 Docker hub (`linux/amd64`). Only the display app needs ARM builds.
