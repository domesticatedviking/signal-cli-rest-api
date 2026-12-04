#!/usr/bin/env bash
#
# qr-camera.sh - Feed a QR code (or any image) into the Android emulator's camera.
#
# It creates a virtual webcam on your PC (v4l2loopback), streams the image into it
# with ffmpeg, and starts the emulator with that virtual webcam as the phone's back camera.
#
# Usage:
#   ./qr-camera.sh qrcode.png              # show this image to the phone's camera
#   ./qr-camera.sh "https://example.com"   # not a file? -> turned into a QR code for you
#   ./qr-camera.sh other.png               # run again any time to swap the image (no restart)
#   ./qr-camera.sh stop                    # stop the fake camera stream
#
# Settings: ANDROID_HOME (default ~/android-sdk), AVD_NAME (default phone),
#           FAKE_CAM_NR (virtual webcam number, default 42 -> /dev/video42)

set -euo pipefail

ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
AVD_NAME="${AVD_NAME:-phone}"
FAKE_CAM_NR="${FAKE_CAM_NR:-42}"
FAKE_DEV="/dev/video${FAKE_CAM_NR}"
STATE_DIR="$HOME/.android/qr-camera"
PIDFILE="$STATE_DIR/ffmpeg.pid"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

SUDO=""; [[ $EUID -ne 0 ]] && SUDO="sudo"
mkdir -p "$STATE_DIR"

stop_stream() {
  if [[ -f "$PIDFILE" ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    kill "$(cat "$PIDFILE")" || true
    sleep 1
  fi
  rm -f "$PIDFILE"
}

[[ $# -ge 1 ]] || { sed -n '2,17p' "$0"; exit 1; }
if [[ "$1" == "stop" ]]; then stop_stream; log "Fake camera stopped."; exit 0; fi
if [[ "$1" == "-h" || "$1" == "--help" ]]; then sed -n '2,17p' "$0"; exit 0; fi

# ---------------------------------------------------------------- packages
need_pkgs=0
for c in ffmpeg qrencode; do command -v "$c" >/dev/null || need_pkgs=1; done
modinfo v4l2loopback >/dev/null 2>&1 || need_pkgs=1
if [[ $need_pkgs == 1 ]]; then
  log "Installing ffmpeg, qrencode and v4l2loopback (virtual webcam driver)..."
  if command -v apt-get >/dev/null; then
    $SUDO apt-get update -y
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y \
      ffmpeg qrencode v4l-utils v4l2loopback-dkms "linux-headers-$(uname -r)"
  elif command -v dnf >/dev/null; then
    # v4l2loopback comes from RPM Fusion on Fedora
    $SUDO dnf install -y ffmpeg qrencode v4l-utils v4l2loopback \
      || die "Enable RPM Fusion (https://rpmfusion.org) and re-run."
  elif command -v pacman >/dev/null; then
    $SUDO pacman -Sy --noconfirm --needed ffmpeg qrencode v4l-utils v4l2loopback-dkms linux-headers
  elif command -v zypper >/dev/null; then
    $SUDO zypper --non-interactive install ffmpeg qrencode v4l-utils v4l2loopback-kmp-default
  else
    die "Install ffmpeg, qrencode and v4l2loopback manually, then re-run."
  fi
fi

# ---------------------------------------------------------------- image
IMAGE="$STATE_DIR/current.png"
if [[ -f "$1" ]]; then
  cp "$1" "$IMAGE"
  log "Using image: $1"
else
  qrencode -s 12 -m 4 -o "$IMAGE" "$1"
  log "Generated QR code for: $1"
fi

# ---------------------------------------------------------------- virtual webcam
if [[ ! -e "$FAKE_DEV" ]]; then
  log "Creating virtual webcam $FAKE_DEV..."
  $SUDO modprobe v4l2loopback devices=1 video_nr="$FAKE_CAM_NR" \
        card_label="QR-Camera" exclusive_caps=1 \
    || die "Could not load v4l2loopback. If Secure Boot is on, the module must be signed (or Secure Boot disabled)."
  sleep 1
fi
[[ -e "$FAKE_DEV" ]] || die "$FAKE_DEV did not appear."
[[ -r "$FAKE_DEV" && -w "$FAKE_DEV" ]] || $SUDO chmod a+rw "$FAKE_DEV"

# ---------------------------------------------------------------- stream the image
stop_stream
log "Streaming image into $FAKE_DEV..."
# Fit the image onto a white 1280x720 frame so the QR has a quiet zone around it.
nohup ffmpeg -nostdin -loglevel error -re -loop 1 -i "$IMAGE" \
  -vf "scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2:white,format=yuyv422" \
  -r 15 -f v4l2 "$FAKE_DEV" >"$STATE_DIR/ffmpeg.log" 2>&1 &
echo $! > "$PIDFILE"
sleep 2
kill -0 "$(cat "$PIDFILE")" 2>/dev/null || die "ffmpeg failed: $(cat "$STATE_DIR/ffmpeg.log")"

# ---------------------------------------------------------------- emulator
WEBCAM="$(emulator -webcam-list 2>/dev/null | grep -F "'$FAKE_DEV'" | grep -o "webcam[0-9]*" | head -1 || true)"
[[ -n "$WEBCAM" ]] || die "The emulator can't see $FAKE_DEV. Output of 'emulator -webcam-list':
$(emulator -webcam-list 2>&1)"
log "Emulator sees the virtual webcam as '$WEBCAM'."

if pgrep -af 'qemu-system|emulator' 2>/dev/null | grep -q -- "-camera-back $WEBCAM"; then
  log "Emulator is already using the fake camera. New image is live - just point the camera app at it."
  exit 0
fi

if adb devices 2>/dev/null | grep -q '^emulator-.*device$'; then
  log "Restarting the emulator so it picks up the new camera..."
  adb emu kill >/dev/null 2>&1 || true
  for _ in $(seq 1 30); do adb devices | grep -q '^emulator-' || break; sleep 1; done
fi

[[ -x "$SCRIPT_DIR/start-android.sh" ]] || die "start-android.sh must be in the same folder as this script."
# Back camera = the QR code. Front camera = the emulator's built-in fake scene.
CAMERA_BACK="$WEBCAM" CAMERA_FRONT="${CAMERA_FRONT:-emulated}" \
  ANDROID_HOME="$ANDROID_HOME" AVD_NAME="$AVD_NAME" \
  "$SCRIPT_DIR/start-android.sh" --cold

log "Done. Open a camera / QR scanner app in the emulator and use the BACK camera."
log "Swap the image any time with: $0 <new image or text>"
