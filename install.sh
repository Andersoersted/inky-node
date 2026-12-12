#!/usr/bin/env bash
# InkyDocker also embeds this installer and a Git bundle in its Pi download.
set -euo pipefail

RPIINKY_REVISION=70d508e3df5c29d61139044e422a68a71a032f4d
INKY_VERSION=2.7.1
origin=https://github.com/Andersoersted/rpiinky.git
app=/opt/rpiinky
if [ "$(id -u)" != 0 ] || ! command -v raspi-config >/dev/null; then
    echo "Run as root on Raspberry Pi OS Lite (64-bit)." >&2
    exit 1
fi
managed=0
setup_key=${INKY_PAIRING_TOKEN:-}
setup_url=${INKY_HUB_URL:-}
if [[ "$setup_key" == pair_* ]]; then
    managed=1
fi
progress() {
    if [ "$managed" = 1 ]; then
        printf 'X-Inky-Key: %s\n' "$setup_key" | curl -fsS --max-time 10 --retry 1 \
            --header @- --header 'Content-Type: application/json' \
            --data "{\"phase\":\"$1\"}" "$setup_url/api/v1/pi/check-in" >/dev/null || \
            echo "Could not report setup progress. Check the hub URL and network." >&2
    fi
}
trap 'progress install_error' ERR
progress installing
if ! command -v git >/dev/null; then
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates git
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
source_repo=${INKY_SOURCE_BUNDLE:-$origin}
echo "Preparing rpiinky ${RPIINKY_REVISION:0:12} with Pimoroni Inky $INKY_VERSION"
if [ -e "$app" ]; then
    # Allow a retry or clean fast-forward, never downgrade or discard local edits.
    if [ ! -d "$app/.git" ] || [ "$(git -C "$app" branch --show-current)" != main ] ||
       [ -n "$(git -C "$app" status --porcelain --untracked-files=no)" ]; then
        echo "Existing $app is not a clean main checkout. Leaving it unchanged." >&2
        exit 1
    fi
    git -C "$app" fetch "$source_repo" main
    git -C "$app" merge-base --is-ancestor HEAD "$RPIINKY_REVISION" || {
        echo "Refusing to replace a newer or unrelated Pi installation." >&2
        exit 1
    }
    git -C "$app" merge --ff-only "$RPIINKY_REVISION"
else
    git clone --branch main --no-checkout "$source_repo" "$work/node"
    git -C "$work/node" merge-base --is-ancestor "$RPIINKY_REVISION" origin/main
    git -C "$work/node" checkout -B main "$RPIINKY_REVISION"
    git -C "$work/node" remote set-url origin "$origin"
    git -C "$work/node" branch --set-upstream-to=origin/main main
    mv "$work/node" "$app"
fi
test "$(git -C "$app" rev-parse HEAD)" = "$RPIINKY_REVISION"
grep -Fxq "inky==$INKY_VERSION" "$app/requirements.txt"

if [ -n "${INKY_HUB_URL:-}" ] && [ -n "${INKY_PAIRING_TOKEN:-}" ]; then
    for value in "$INKY_HUB_URL" "$INKY_PAIRING_TOKEN" "${INKY_FRIENDLY_NAME:-}" "${INKY_AUTO_ADOPT:-}"; do
        if [[ $value == *$'\n'* || $value == *$'\r'* ]]; then
            echo "Invalid multiline pairing setting" >&2
            exit 1
        fi
    done
    (
        umask 077
        printf '%s\n' "INKY_HUB_URL=$INKY_HUB_URL" "INKY_PAIRING_TOKEN=$INKY_PAIRING_TOKEN" \
            "INKY_AUTO_ADOPT=${INKY_AUTO_ADOPT:-true}" "INKY_FRIENDLY_NAME=${INKY_FRIENDLY_NAME:-}" > "$work/config.env"
    )
    unset INKY_PAIRING_TOKEN INKY_HUB_URL INKY_FRIENDLY_NAME INKY_AUTO_ADOPT
fi

INKY_MANAGED=$managed INKY_PROVISION=1 bash "$app/install.sh"
test "$("$app/venv/bin/python" -c 'from importlib.metadata import version; print(version("inky"))')" = "$INKY_VERSION"
if [ -f "$work/config.env" ]; then
    install -d -m 700 /etc/inky-node
    install -m 600 "$work/config.env" /etc/inky-node/config.env
fi
echo "Verified Pimoroni Inky $INKY_VERSION."
progress rebooting
if [ "${INKY_DEFER_REBOOT:-0}" != 1 ]; then
    reboot
fi
