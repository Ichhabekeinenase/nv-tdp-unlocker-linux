#!/usr/bin/env bash
#
# nv-tdp-unlocker-linux — portable installer
#
# Clone the repo anywhere and run ./install.sh. No hardcoded user paths:
# everything is repo-relative or under $PREFIX (default /usr/local).
# Idempotent: re-running skips what is already in place.
#
# Usage:
#   ./install.sh [options]
#
# Options:
#   --skip-slimit   Skip the slimit daemon+GUI build/install
#   --skip-vbios    Skip the VBIOS-override step (prepare/enroll/reconcile/enable)
#   --payload FILE  VBIOS payload for the override (default: first
#                   payloads/*relocated*.rom; prompted on a TTY if none)
#   --help          Show this help
#
# Environment overrides:
#   PREFIX              Install prefix (default /usr/local)
#   TUNER_INSTALL_DIR   Tuner install dir (default $PREFIX/lib/nv-tdp-unlocker/tuner-port)
#   DRIVER_TAG          open-gpu-kernel-modules tag (default 620.85.02)
#   SLIMIT_REPO         slimit repo to clone+build (default
#                       https://github.com/Ichhabekeinenase/slimit.git)
#   USERSPACE           deb | rpm | pacman | manual (auto-detected)
#   VBIOS_PAYLOAD       Same as --payload
#
# Steps:
#   1. Dependency check   python3 >= 3.11, .NET SDK, git, make; pkexec recommended
#   2. nvbios CLI         pipx install ./loader (fallback: pip --user)
#   3. Driver source      clone NVIDIA/open-gpu-kernel-modules @ $DRIVER_TAG if missing
#   4. slimit             clone $SLIMIT_REPO if missing, then dotnet publish
#                         Daemon+GUI (single-file linux-x64) ->
#                         $PREFIX/bin/{slimitd,slimit-gui} + systemd units +
#                         SLIMIT_TUNER_SCRIPT drop-in for the daemon
#   5. Silicon tuner      tuner-port/ga102_tuner_linux.py -> $TUNER_INSTALL_DIR
#   6. VBIOS override     nvbios prepare/install/enroll/reconcile/enable (root).
#                         The override takes effect after a REBOOT — this script
#                         never reboots and never touches the GPU binding.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-/usr/local}"
TUNER_INSTALL_DIR="${TUNER_INSTALL_DIR:-$PREFIX/lib/nv-tdp-unlocker/tuner-port}"
TUNER_SCRIPT="$TUNER_INSTALL_DIR/ga102_tuner_linux.py"
DRIVER_TAG="${DRIVER_TAG:-620.85.02}"
DRIVER_DIR="$REPO_ROOT/src-open-gpu-kernel-modules-$DRIVER_TAG"
DRIVER_REPO="https://github.com/NVIDIA/open-gpu-kernel-modules.git"
SLIMIT_REPO="${SLIMIT_REPO:-https://github.com/Ichhabekeinenase/slimit.git}"
SLIMIT_DIR="$REPO_ROOT/slimit-src"
PROFILE_DIR="$REPO_ROOT/profiles/vbios-override"
VBIOS_PAYLOAD="${VBIOS_PAYLOAD:-}"

SKIP_SLIMIT=0
SKIP_VBIOS=0

log()  { printf '[install] %s\n' "$*"; }
warn() { printf '[install] WARN: %s\n' "$*"; }
die()  { printf '[install] ERROR: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

usage() { sed -n '2,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --skip-slimit) SKIP_SLIMIT=1 ;;
    --skip-vbios)  SKIP_VBIOS=1 ;;
    --payload)     VBIOS_PAYLOAD="${2:?--payload needs a FILE}"; shift ;;
    --help|-h)     usage; exit 0 ;;
    *)             die "unknown option: $1 (try --help)" ;;
  esac
  shift
done

# Elevation: root direct, passwordless sudo, else pkexec (GUI polkit prompt).
elev() {
  if [ "$(id -u)" -eq 0 ]; then "$@"
  elif sudo -n true 2>/dev/null; then sudo "$@"
  elif have pkexec; then pkexec "$@"
  else die "elevation needed (root, passwordless sudo, or pkexec) for: $*"
  fi
}

# ---------------------------------------------------------------- 1. deps
log "Step 1/6: dependency check"
have python3 || die "python3 missing"
pyver="$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' \
  || die "python3 >= 3.11 required (found $pyver)"
log "python3 $pyver ok"
have git    || die "git missing"
have make   || die "make missing"
have dotnet || warn ".NET SDK missing — slimit build will be skipped (or pass --skip-slimit)"
have pkexec || warn "pkexec missing — tuner setters/override need elevation (root or passwordless sudo)"

# ---------------------------------------------------------------- 2. nvbios
log "Step 2/6: nvbios CLI (loader)"
NVBIOS=""
if have nvbios && nvbios --version >/dev/null 2>&1; then
  NVBIOS="$(command -v nvbios)"
  log "nvbios already installed: $NVBIOS ($(nvbios --version 2>/dev/null | head -n1)) — skipped"
elif have pipx; then
  log "pipx install ./loader"
  pipx install "$REPO_ROOT/loader"
  NVBIOS="$HOME/.local/bin/nvbios"
  [ -x "$NVBIOS" ] || NVBIOS="$(command -v nvbios || true)"
elif have pip3; then
  log "pip3 install --user ./loader"
  pip3 install --user "$REPO_ROOT/loader"
  NVBIOS="$HOME/.local/bin/nvbios"
  [ -x "$NVBIOS" ] || NVBIOS="$(command -v nvbios || true)"
  warn "installed to ~/.local/bin — ensure it is on your PATH"
fi
[ -n "$NVBIOS" ] && [ -x "$NVBIOS" ] || die "nvbios CLI not available after install attempt"
log "nvbios: $NVBIOS ($("$NVBIOS" --version 2>/dev/null | head -n1))"

# ------------------------------------------------------- 3. driver source
log "Step 3/6: driver source (open-gpu-kernel-modules @ $DRIVER_TAG)"
if [ -d "$DRIVER_DIR/.git" ] || [ -f "$DRIVER_DIR/Makefile" ]; then
  log "driver source present: $DRIVER_DIR — skipped"
else
  log "git clone --depth 1 --branch $DRIVER_TAG $DRIVER_REPO"
  git clone --depth 1 --branch "$DRIVER_TAG" "$DRIVER_REPO" "$DRIVER_DIR"
fi

# ---------------------------------------------------------------- 4. slimit
log "Step 4/6: slimit daemon + GUI"
if [ "$SKIP_SLIMIT" -eq 1 ]; then
  log "skipped (--skip-slimit)"
elif ! have dotnet; then
  warn "dotnet missing — slimit build skipped (install .NET SDK and re-run)"
else
  if [ ! -d "$SLIMIT_DIR/SLimit.Daemon" ]; then
    log "Step 4a: clone slimit ($SLIMIT_REPO) -> $SLIMIT_DIR"
    git clone --depth 1 "$SLIMIT_REPO" "$SLIMIT_DIR"
  fi
  for proj in SLimit.Daemon SLimit.Gui; do
    log "dotnet publish $proj (single-file linux-x64)"
    ( cd "$SLIMIT_DIR/$proj" \
      && dotnet publish --configuration Release -r linux-x64 \
           -p:PublishSingleFile=true -p:SelfContained=true \
           -p:IncludeAllContentForSelfExtract=true )
  done
  PUB_D="$REPO_ROOT/slimit-src/SLimit.Daemon/bin/Release/net10.0/linux-x64/publish/SLimit.Daemon"
  PUB_G="$REPO_ROOT/slimit-src/SLimit.Gui/bin/Release/net10.0/linux-x64/publish/SLimit.Gui"
  [ -f "$PUB_D" ] || die "daemon publish output missing: $PUB_D"
  [ -f "$PUB_G" ] || die "gui publish output missing: $PUB_G"

  # systemd unit dirs: PREFIX=/usr -> $PREFIX/lib/systemd/... (upstream-style);
  # other PREFIX (e.g. /usr/local) -> distro defaults /lib/systemd/... (usr-merge).
  if [ "$PREFIX" = "/usr" ]; then
    SYSTEMD_SYSTEM_DIR="$PREFIX/lib/systemd/system"
    SYSTEMD_USER_DIR="$PREFIX/lib/systemd/user"
  else
    SYSTEMD_SYSTEM_DIR="${SYSTEMD_SYSTEM_DIR:-/lib/systemd/system}"
    SYSTEMD_USER_DIR="${SYSTEMD_USER_DIR:-/lib/systemd/user}"
  fi
  elev install -d "$PREFIX/bin"
  elev install -m755 "$PUB_D" "$PREFIX/bin/slimitd"
  elev install -m755 "$PUB_G" "$PREFIX/bin/slimit-gui"
  elev install -Dm644 "$REPO_ROOT/slimit-src/SLimit.Daemon/SystemdServices/slimitd.service" \
       "$SYSTEMD_SYSTEM_DIR/slimitd.service"
  elev install -Dm644 "$REPO_ROOT/slimit-src/SLimit.Gui/SystemdServices/snvctl-gui.service" \
       "$SYSTEMD_USER_DIR/snvctl-gui.service" 2>/dev/null || true
  elev install -Dm644 "$REPO_ROOT/slimit-src/SLimit.Gui/Assets/SLimit.desktop" \
       "$PREFIX/share/applications/SLimit.desktop" 2>/dev/null || true
  elev install -Dm644 "$REPO_ROOT/slimit-src/SLimit.Gui/Assets/slimit-small-512.png" \
       "$PREFIX/share/icons/hicolor/256x256/apps/slimit.png" 2>/dev/null || true

  # Daemon finds the tuner script via SLIMIT_TUNER_SCRIPT (portable path wiring).
  elev install -d /etc/systemd/system/slimitd.service.d
  printf '[Service]\nEnvironment=SLIMIT_TUNER_SCRIPT=%s\n' "$TUNER_SCRIPT" \
    | elev tee /etc/systemd/system/slimitd.service.d/tuner-path.conf >/dev/null
  elev systemctl daemon-reload
  if systemctl is-active --quiet slimitd; then
    elev systemctl restart slimitd
  else
    elev systemctl enable --now slimitd
  fi
  log "slimitd installed + enabled; slimit-gui at $PREFIX/bin/slimit-gui"
fi

# ---------------------------------------------------------------- 5. tuner
log "Step 5/6: GA102 silicon tuner"
elev install -d "$TUNER_INSTALL_DIR"
elev install -m755 "$REPO_ROOT/tuner-port/ga102_tuner_linux.py" "$TUNER_SCRIPT"
log "tuner installed: $TUNER_SCRIPT"
log "  status:  python3 $TUNER_SCRIPT --status"
log "  apply:   pkexec python3 $TUNER_SCRIPT --profile daily --no-watchdog"

# ------------------------------------------------------------ 6. VBIOS override
log "Step 6/6: VBIOS override (optional; root; reboot required afterwards)"
if [ "$SKIP_VBIOS" -eq 1 ]; then
  log "skipped (--skip-vbios)"
else
  # GPU detect (read-only). nvidia-smi prints an 8-digit domain; normalize to 4.
  BDF=""
  if have nvidia-smi; then
    BDF="$(nvidia-smi --query-gpu=pci.bus_id --format=csv,noheader 2>/dev/null | head -n1 | tr -d ' ')"
    if [[ "$BDF" =~ ^00000000:(.*)$ ]]; then BDF="0000:${BASH_REMATCH[1]}"; fi
  fi
  if [ -z "$BDF" ]; then
    warn "no NVIDIA GPU detected (nvidia-smi) — VBIOS override skipped"
  else
    # Payload selection.
    if [ -z "$VBIOS_PAYLOAD" ]; then
      shopt -s nullglob
      cands=("$REPO_ROOT"/payloads/*relocated*.rom)
      shopt -u nullglob
      if [ "${#cands[@]}" -gt 0 ]; then
        VBIOS_PAYLOAD="${cands[0]}"
        log "payload (default, first relocated payload): $VBIOS_PAYLOAD"
      elif [ -t 0 ]; then
        log "available payloads:"; ls -1 "$REPO_ROOT"/payloads/*.rom 2>/dev/null || true
        printf 'payload path: '; read -r VBIOS_PAYLOAD
      fi
    fi
    if [ -z "$VBIOS_PAYLOAD" ] || [ ! -f "$VBIOS_PAYLOAD" ]; then
      warn "no payload selected/found — VBIOS override skipped (use --payload FILE)"
    else
      USERSPACE="${USERSPACE:-}"
      if [ -z "$USERSPACE" ]; then
        if have dpkg; then USERSPACE=deb; elif have rpm; then USERSPACE=rpm
        elif have pacman; then USERSPACE=pacman; else USERSPACE=manual; fi
      fi
      log "nvbios system prepare --device $BDF $VBIOS_PAYLOAD --driver-source $DRIVER_DIR --userspace $USERSPACE --output $PROFILE_DIR"
      elev "$NVBIOS" system prepare --device "$BDF" "$VBIOS_PAYLOAD" \
        --driver-source "$DRIVER_DIR" --userspace "$USERSPACE" --output "$PROFILE_DIR" \
        || warn "prepare failed — override step aborted (status: nvbios system status)"
      if [ -f "$PROFILE_DIR/profile.json" ]; then
        elev "$NVBIOS" system install --repository "$REPO_ROOT"
        elev "$NVBIOS" system enroll --profile "$PROFILE_DIR/profile.json"
        KVER="$(uname -r)"
        elev "$NVBIOS" system reconcile --kernel "$KVER"
        elev "$NVBIOS" system enable --kernel "$KVER"
        log "override enrolled + boot entry enabled — REBOOT required for the new VBIOS to load"
      fi
    fi
  fi
fi

# ---------------------------------------------------------------- status
log "Status:"
"$NVBIOS" system status 2>/dev/null || true
nvidia-smi --query-gpu=name,power.limit,clocks.mem --format=csv 2>/dev/null || true
log "Done. Tuner: $TUNER_SCRIPT · GUI: $PREFIX/bin/slimit-gui · daemon: slimitd"
