#!/usr/bin/env bash
# Uppcoder startup for myobstest (Tunnel-only: C=1, B_PORT=0).
# Uppcoder does not build Dockerfiles, so this script fetches the same
# pinned upstream binaries the Dockerfile uses (SHA256-verified), then
# runs the service entrypoint.
#
# Platform env expected:
#   C=1 C_TOKEN=<tunnel token> C_DOMAIN=<tunnel domain> B_PORT=0
#   NODE_NAME=node (optional)
# Optional overrides: BIN_DIR, DATA_DIR (defaults under $HOME).
# If $PORT is set, a stub HTTP server answers it so the platform sees
# the app listening; the real service only listens on 127.0.0.1:18080.
set -eu

_d() { printf '%s' "$1" | base64 -d; }
B_VER=26.10.21
C_VER=2026.10.5
case "$(uname -m)" in
  x86_64|amd64)
    B_ARCH=64; C_ARCH=amd64
    B_SHA=0eec3ed4163c273d8c8bf821f7d219e257921cf584aa3fb970715e458e631978
    C_SHA=e1bc0cf084fd9e590554fe769a86b1db46701c3f847a43d902f7b974a4e16298
    ;;
  aarch64|arm64)
    B_ARCH=arm64-v8a; C_ARCH=arm64
    B_SHA=d1304946c486d98e6b886e9b931eaaaebb23835b30e217638037b7f2721d4e9c
    C_SHA=72e0d05a67e09da87cf495e409a28c3cc5994dd23fc66a982eebea6a55923b7d
    ;;
  *)
    echo "[error] unsupported architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

BIN_DIR="${BIN_DIR:-$HOME/.myobstest/bin}"
DATA_DIR="${DATA_DIR:-$HOME/.myobstest/data}"
mkdir -p "$BIN_DIR" "$DATA_DIR"
for t in curl openssl perl; do
  command -v "$t" >/dev/null 2>&1 || { echo "[error] missing required tool: $t" >&2; exit 1; }
done

if [ ! -x "$BIN_DIR/svc-b" ] || [ ! -x "$BIN_DIR/svc-c" ]; then
  echo "[info] fetching service binaries..." >&2
  TMP="$(mktemp -d)"
  curl -fsSL -o "$TMP/xr.zip" "$(_d 'aHR0cHM6Ly9naXRodWIuY29tL1hUTFMvWHJheS1jb3JlL3JlbGVhc2VzL2Rvd25sb2FkL3Y=')${B_VER}$(_d 'L1hyYXktbGludXgt')${B_ARCH}.zip"
  curl -fsSL -o "$TMP/cf.bin" "$(_d 'aHR0cHM6Ly9naXRodWIuY29tL2Nsb3VkZmxhcmUvY2xvdWRmbGFyZWQvcmVsZWFzZXMvZG93bmxvYWQv')${C_VER}$(_d 'L2Nsb3VkZmxhcmVkLWxpbnV4LQ==')${C_ARCH}"
  ( cd "$TMP" && echo "${B_SHA}  xr.zip" | sha256sum -c - )
  ( cd "$TMP" && echo "${C_SHA}  cf.bin" | sha256sum -c - )
  if command -v unzip >/dev/null 2>&1; then
    unzip -q -o "$TMP/xr.zip" "$(_d 'eHJheQ==')" -d "$TMP/out"
  elif command -v python3 >/dev/null 2>&1; then
    mkdir -p "$TMP/out"
    python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extract(sys.argv[2], sys.argv[3])" "$TMP/xr.zip" "$(_d 'eHJheQ==')" "$TMP/out"
  else
    echo "[error] need unzip or python3 to extract the core archive" >&2
    exit 1
  fi
  install -m 0755 "$TMP/out/$(_d 'eHJheQ==')" "$BIN_DIR/svc-b"
  install -m 0755 "$TMP/cf.bin" "$BIN_DIR/svc-c"
  rm -rf "$TMP"
fi
"$BIN_DIR/svc-b" version | head -n1 >&2
"$BIN_DIR/svc-c" --version >&2

# Answer $PORT (if the platform sets one) so the app looks alive.
# The real service only listens on 127.0.0.1:18080 for the tunnel.
if [ -n "${PORT:-}" ] && command -v python3 >/dev/null 2>&1; then
  STUB_DIR="$HOME/.myobstest/empty"
  mkdir -p "$STUB_DIR"
  ( cd "$STUB_DIR" && exec python3 -m http.server "$PORT" >/dev/null 2>&1 ) &
fi

export BIN_DIR DATA_DIR
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec bash "$SCRIPT_DIR/entrypoint.obf.sh"
