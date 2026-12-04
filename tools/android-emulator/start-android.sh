#!/usr/bin/env bash
#
# start-android.sh - Relaunch the Android emulator set up by android-emulator.sh.
#
# Usage:
#   ./start-android.sh              # start the phone (resumes where you left off)
#   ./start-android.sh --cold       # full reboot instead of resuming from snapshot
#   ./start-android.sh --wipe       # factory reset (erases apps and data)
#   ./start-android.sh app.apk ...  # start, then install these apps
#
# Uses the same settings as android-emulator.sh: ANDROID_HOME, AVD_NAME, HEADLESS.
# Cameras: your webcam is used automatically. Override with CAMERA_BACK / CAMERA_FRONT
#   (webcam0, webcam1, emulated, virtualscene, none), e.g. CAMERA_FRONT=webcam1 ./start-android.sh

set -euo pipefail

ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
AVD_NAME="${AVD_NAME:-phone}"
export ANDROID_HOME ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

log() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

command -v emulator >/dev/null || die "Emulator not found in $ANDROID_HOME. Run android-emulator.sh first."
emulator -list-avds | grep -qx "$AVD_NAME" \
  || die "No virtual device named '$AVD_NAME'. Available: $(emulator -list-avds | tr '\n' ' ')"

flags=(-avd "$AVD_NAME" -netdelay none -netspeed full)
apks=()
for arg in "$@"; do
  case "$arg" in
    --cold) flags+=(-no-snapshot-load) ;;
    --wipe) flags+=(-wipe-data) ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) apks+=("$arg") ;;
  esac
done

[[ -e /dev/kvm ]] || flags+=(-accel off)

# Webcam passthrough. CAMERA_BACK / CAMERA_FRONT can be: webcam0, webcam1, ...,
# emulated (fake 3D room), virtualscene, or none. Default: use your webcam if one exists.
# List webcams the emulator can see with:  emulator -webcam-list
if compgen -G "/dev/video*" >/dev/null; then
  if [[ ! -r /dev/video0 ]]; then
    echo "WARN: no permission to read /dev/video0. Run: sudo usermod -aG video \$USER  (then log out/in)" >&2
  fi
  default_cam=webcam0
else
  default_cam=emulated
fi
flags+=(-camera-back "${CAMERA_BACK:-$default_cam}" -camera-front "${CAMERA_FRONT:-$default_cam}")
log "Cameras: back=${CAMERA_BACK:-$default_cam} front=${CAMERA_FRONT:-$default_cam}"

headless="${HEADLESS:-}"
if [[ -z "$headless" ]]; then
  [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && headless=0 || headless=1
fi
if [[ "$headless" == 1 ]]; then
  flags+=(-no-window -no-audio -gpu swiftshader_indirect)
else
  flags+=(-gpu auto)
fi

adb start-server >/dev/null
if adb devices | grep -q '^emulator-.*device$'; then
  log "Emulator is already running."
else
  logfile="$HOME/.android/emulator-${AVD_NAME}.log"
  mkdir -p "$(dirname "$logfile")"
  log "Starting '$AVD_NAME' (log: $logfile)..."
  nohup emulator "${flags[@]}" >"$logfile" 2>&1 &
  disown || true

  log "Waiting for Android to boot..."
  timeout 600 adb wait-for-device || die "Emulator never appeared. See $logfile"
  for _ in $(seq 1 300); do
    [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break
    sleep 2
  done
  [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] \
    || die "Android did not finish booting. See $logfile"
  adb shell input keyevent 82 >/dev/null 2>&1 || true   # unlock screen
  log "Android is up."
fi

for apk in "${apks[@]}"; do
  [[ -f "$apk" ]] || { echo "Not found: $apk" >&2; continue; }
  log "Installing $apk..."
  adb install -r -g "$apk" || echo "Failed: $apk" >&2
done
