#!/bin/sh
# =============================================================================
# Installs `torfax` on Linux or macOS:
#
#   curl -fsSL https://raw.githubusercontent.com/Torfax/txnodoc/main/install.sh | sh
#
# Downloads the executable of this machine from the Releases of this repository, checks it
# against the SHA256SUMS of its version, and leaves it in /usr/local/bin (or ~/.local/bin
# when that cannot be written). Then it runs `torfax setup --installer`: it starts at login
# and says how to join the machine to an account of torfax.app. For a machine with no screen,
# with a code from Torfax (Dispositivos):
#
#   curl -fsSL https://raw.githubusercontent.com/Torfax/txnodoc/main/install.sh | sh -s -- --enroll <code>
#
# TORFAX_NO_SETUP=1        only the executable, and nothing about an account
# TORFAX_VERSION=X.Y.Z     that version and not the latest
# TORFAX_PREFIX=<folder>   where to leave it
# TORFAX_DOWNLOAD_BASE=…   another place with the same files, SHA256SUMS included
# =============================================================================
set -eu

# `sh -s -- --enroll <code>`: a machine with no screen.
ENROLL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --enroll) ENROLL="${2:-}"; shift 2 ;;
    *) echo "Torfax Client: no conozco «$1»." >&2; exit 1 ;;
  esac
done

RELEASES="https://github.com/Torfax/txnodoc/releases"
VERSION="${TORFAX_VERSION:-}"
if [ -n "${TORFAX_DOWNLOAD_BASE:-}" ]; then from="${TORFAX_DOWNLOAD_BASE%/}"
elif [ -n "$VERSION" ]; then from="$RELEASES/download/v$VERSION"
else from="$RELEASES/latest/download"
fi

os="$(uname -s)"
case "$os" in
  Linux) os=linux ;;
  Darwin) os=macos ;;
  *) echo "Torfax Client: este script es para Linux y macOS. En Windows, install.ps1." >&2; exit 1 ;;
esac
arch="$(uname -m)"
case "$arch" in
  x86_64|amd64) arch=x64 ;;
  arm64|aarch64) arch=arm64 ;;
  *) echo "Torfax Client: no hay un ejecutable para $arch todavía." >&2; exit 1 ;;
esac

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# SHA256SUMS says which file is the one of this machine, its version and its digest.
curl -fsSL "$from/SHA256SUMS" -o "$tmp/SHA256SUMS"
line="$(grep -E "^[0-9a-f]{64}  torfax-${VERSION:-[0-9][0-9.]*}-${os}-${arch}\$" "$tmp/SHA256SUMS" | tail -n 1)" || true
if [ -z "$line" ]; then
  echo "Torfax Client: no hay un ejecutable para ${os} ${arch} en $from." >&2
  exit 1
fi
expected="${line%% *}"
file="${line##* }"
VERSION="${file#torfax-}"
VERSION="${VERSION%-"$os"-"$arch"}"
# With the version in the address: if another one comes out right now, this is still the file of that digest.
[ -n "${TORFAX_DOWNLOAD_BASE:-}" ] || from="$RELEASES/download/v$VERSION"

echo "Bajando Torfax Client ${VERSION} (${os}, ${arch})…"
curl -fsSL "$from/${file}" -o "$tmp/torfax"
if command -v sha256sum >/dev/null 2>&1; then got="$(sha256sum "$tmp/torfax" | cut -d' ' -f1)"; else got="$(shasum -a 256 "$tmp/torfax" | cut -d' ' -f1)"; fi
if [ "$expected" != "$got" ]; then
  echo "La suma SHA-256 no coincide: no lo instalo." >&2
  exit 1
fi
chmod +x "$tmp/torfax"

prefix="${TORFAX_PREFIX:-/usr/local/bin}"
if [ ! -w "$prefix" ] 2>/dev/null; then
  if command -v sudo >/dev/null 2>&1 && [ -z "${TORFAX_PREFIX:-}" ]; then
    sudo install -m 0755 "$tmp/torfax" "$prefix/torfax"
  else
    prefix="$HOME/.local/bin"
    mkdir -p "$prefix"
    install -m 0755 "$tmp/torfax" "$prefix/torfax"
  fi
else
  install -m 0755 "$tmp/torfax" "$prefix/torfax"
fi

echo "Listo: $prefix/torfax"
case ":$PATH:" in *":$prefix:"*) ;; *) echo "Agregá $prefix a tu PATH." ;; esac

# The last step. With --enroll, the machine joins as a device of the space that made the code and stays as a system
# service. Otherwise it is somebody's computer: it runs at login and shows how to join it to an account.
if [ -n "$ENROLL" ]; then
  if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then as_root="sudo"; else as_root=""; fi
  $as_root env TORFAX_NODE_DIR=/var/lib/torfax/node TORFAX_CONFIG_DIR=/var/lib/torfax ${TORFAX_BASE_URL:+TORFAX_BASE_URL="$TORFAX_BASE_URL"} "$prefix/torfax" node enroll --code "$ENROLL"
  $as_root "$prefix/torfax" node install-service --system --yes
  echo "Esta máquina quedó como dispositivo del espacio, y corre como servicio del sistema."
elif [ -z "${TORFAX_NO_SETUP:-}" ]; then
  "$prefix/torfax" setup --installer
else
  echo "Ahora: torfax setup   (entrás con tu cuenta y la computadora queda conectada a Torfax)"
fi
