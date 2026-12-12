#!/usr/bin/env bash
# InkyDocker also embeds this installer and a Git bundle in its Pi download.
set -euo pipefail

RPIINKY_REVISION=0a81d8be86c6b1150471dc51074e2f08d0780bfe
INKY_VERSION=2.7.1
origin=https://github.com/Andersoersted/rpiinky.git
app=/opt/rpiinky
if [ "$(id -u)" != 0 ] || ! command -v raspi-config >/dev/null; then
    echo "Run as root on Raspberry Pi OS Lite (64-bit)." >&2
    exit 1
fi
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

INKY_PROVISION=1 bash "$app/install.sh"
test "$("$app/venv/bin/python" -c 'from importlib.metadata import version; print(version("inky"))')" = "$INKY_VERSION"
if [ -f "$work/config.env" ]; then
    install -d -m 700 /etc/inky-node
    install -m 600 "$work/config.env" /etc/inky-node/config.env
fi
echo "Verified Pimoroni Inky $INKY_VERSION."
if [ "${INKY_DEFER_REBOOT:-0}" != 1 ]; then
    reboot
fi
