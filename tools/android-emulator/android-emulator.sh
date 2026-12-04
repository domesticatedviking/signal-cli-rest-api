#!/usr/bin/env bash
#
# android-emulator.sh - Download, install and run an Android phone emulator,
#                       then (optionally) install APKs into it.
#
# Usage:
#   ./android-emulator.sh                    # set everything up and boot the phone
#   ./android-emulator.sh app1.apk app2.apk  # ...and install these apps once booted
#   ./android-emulator.sh install foo.apk    # install apps into an already-running emulator
#   ./android-emulator.sh stop               # shut the emulator down
#
# Settings (environment variables, all optional):
#   ANDROID_HOME   where the SDK goes            (default: ~/android-sdk)
#   ANDROID_API    Android API level             (default: 35 = Android 15)
#   IMAGE_VARIANT  google_apis_playstore | google_apis | default
#                                                (default: google_apis_playstore -> has Play Store)
#   AVD_NAME       name of the virtual phone     (default: phone)
#   DEVICE         hardware profile              (default: pixel_7)
#   RAM_MB         emulator RAM                  (default: 4096)
#   HEADLESS       1 = no window (servers/CI)    (default: auto, 1 if no display)
#
# Supported hosts: Linux (Debian/Ubuntu, Fedora/RHEL, Arch, openSUSE) on x86_64 or arm64.
# Hardware virtualization (KVM) is strongly recommended; without it the emulator is unusably slow.

set -euo pipefail

ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
ANDROID_API="${ANDROID_API:-35}"
IMAGE_VARIANT="${IMAGE_VARIANT:-google_apis_playstore}"
AVD_NAME="${AVD_NAME:-phone}"
DEVICE="${DEVICE:-pixel_7}"
RAM_MB="${RAM_MB:-4096}"
FALLBACK_CMDLINE_TOOLS_BUILD="13114758"   # used if the latest version can't be looked up

export ANDROID_HOME ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-$HOME/.android/avd}"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"

log()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

SUDO=""
if [[ $EUID -ne 0 ]]; then
  command -v sudo >/dev/null && SUDO="sudo" || SUDO=""
fi

# --------------------------------------------------------------------------
# 1. Host checks
# --------------------------------------------------------------------------
detect_arch() {
  case "$(uname -m)" in
    x86_64|amd64)  ABI="x86_64" ;;
    aarch64|arm64) ABI="arm64-v8a" ;;
    *) die "Unsupported CPU architecture: $(uname -m)" ;;
  esac
  [[ "$(uname -s)" == "Linux" ]] || die "This script supports Linux only."
}

# --------------------------------------------------------------------------
# 2. System packages (Java 17+, unzip, curl, emulator runtime libraries)
# --------------------------------------------------------------------------
install_system_packages() {
  log "Installing system packages (Java, unzip, curl, emulator libraries)..."
  if command -v apt-get >/dev/null; then
    $SUDO apt-get update -y
    $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y \
      curl unzip ca-certificates openjdk-17-jdk-headless \
      libpulse0 libnss3 libxcomposite1 libxcursor1 libxi6 libxtst6 \
      libxkbfile1 libxdamage1 libxrandr2 libgl1 libegl1 libasound2t64 2>/dev/null \
    || $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y \
      curl unzip ca-certificates openjdk-17-jdk-headless \
      libpulse0 libnss3 libxcomposite1 libxcursor1 libxi6 libxtst6 \
      libxkbfile1 libxdamage1 libxrandr2 libgl1 libegl1 libasound2
    $SUDO apt-get install -y qemu-kvm cpu-checker 2>/dev/null || true
  elif command -v dnf >/dev/null; then
    $SUDO dnf install -y curl unzip java-17-openjdk-headless \
      pulseaudio-libs nss libXcomposite libXcursor libXi libXtst \
      libxkbfile libXdamage libXrandr mesa-libGL mesa-libEGL alsa-lib qemu-kvm || true
  elif command -v pacman >/dev/null; then
    $SUDO pacman -Sy --noconfirm --needed curl unzip jdk17-openjdk \
      libpulse nss libxcomposite libxcursor libxi libxtst libxkbfile \
      libxdamage libxrandr mesa alsa-lib qemu-base || true
  elif command -v zypper >/dev/null; then
    $SUDO zypper --non-interactive install curl unzip java-17-openjdk-headless \
      libpulse0 mozilla-nss libXcomposite1 libXcursor1 libXi6 libXtst6 \
      libxkbfile1 libXdamage1 libXrandr2 Mesa-libGL1 Mesa-libEGL1 alsa qemu-kvm || true
  else
    warn "Unknown package manager. Make sure Java 17+, curl and unzip are installed."
  fi

  command -v java  >/dev/null || die "Java was not installed. Install a JDK (17 or newer) and re-run."
  command -v unzip >/dev/null || die "unzip is missing."
  command -v curl  >/dev/null || die "curl is missing."
  local jv
  jv="$(java -version 2>&1 | awk -F\" '/version/{print $2}' | cut -d. -f1)"
  [[ "${jv:-0}" -ge 17 ]] || die "Java 17+ is required (found ${jv:-unknown}). Install it and re-run."
}

# --------------------------------------------------------------------------
# 3. KVM hardware acceleration
# --------------------------------------------------------------------------
check_kvm() {
  if [[ ! -e /dev/kvm ]]; then
    $SUDO modprobe kvm_intel 2>/dev/null || $SUDO modprobe kvm_amd 2>/dev/null || true
  fi
  if [[ ! -e /dev/kvm ]]; then
    warn "/dev/kvm not found. Enable virtualization (VT-x / AMD-V) in your BIOS,"
    warn "or enable nested virtualization if this is a VM. The emulator will be VERY slow."
    ACCEL_FLAGS=(-accel off)
    return
  fi
  if [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
    log "Granting $USER access to /dev/kvm..."
    $SUDO groupadd -f kvm || true
    $SUDO usermod -aG kvm "$USER" || true
    $SUDO chmod a+rw /dev/kvm || true   # take effect now, without logging out
  fi
  ACCEL_FLAGS=()
  log "KVM acceleration available."
}

# --------------------------------------------------------------------------
# 4. Android SDK command-line tools
# --------------------------------------------------------------------------
install_cmdline_tools() {
  if [[ -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]]; then
    log "Android command-line tools already installed."
    return
  fi
  log "Finding the latest Android command-line tools..."
  local build
  build="$(curl -fsSL https://dl.google.com/android/repository/repository2-1.xml 2>/dev/null \
            | grep -o 'commandlinetools-linux-[0-9]*_latest\.zip' \
            | grep -o '[0-9]\+' | sort -n | tail -1 || true)"
  build="${build:-$FALLBACK_CMDLINE_TOOLS_BUILD}"

  local url="https://dl.google.com/android/repository/commandlinetools-linux-${build}_latest.zip"
  local tmp; tmp="$(mktemp -d)"
  log "Downloading $url"
  curl -fL --retry 3 -o "$tmp/cmdline-tools.zip" "$url"
  mkdir -p "$ANDROID_HOME/cmdline-tools"
  unzip -q "$tmp/cmdline-tools.zip" -d "$tmp"
  rm -rf "$ANDROID_HOME/cmdline-tools/latest"
  mv "$tmp/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  rm -rf "$tmp"
}

# --------------------------------------------------------------------------
# 5. SDK packages: platform-tools (adb), emulator, system image
# --------------------------------------------------------------------------
install_sdk_packages() {
  SYSTEM_IMAGE="system-images;android-${ANDROID_API};${IMAGE_VARIANT};${ABI}"
  log "Accepting SDK licenses..."
  yes | sdkmanager --sdk_root="$ANDROID_HOME" --licenses >/dev/null || true
  log "Installing platform-tools, emulator and $SYSTEM_IMAGE (several GB, be patient)..."
  sdkmanager --sdk_root="$ANDROID_HOME" "platform-tools" "emulator" "$SYSTEM_IMAGE"
}

# --------------------------------------------------------------------------
# 6. Create the virtual phone (AVD)
# --------------------------------------------------------------------------
create_avd() {
  if avdmanager list avd 2>/dev/null | grep -q "Name: ${AVD_NAME}\$"; then
    log "Virtual device '$AVD_NAME' already exists."
    return
  fi
  log "Creating virtual device '$AVD_NAME' ($DEVICE, Android API $ANDROID_API)..."
  echo "no" | avdmanager create avd --force -n "$AVD_NAME" -k "$SYSTEM_IMAGE" -d "$DEVICE" \
    || echo "no" | avdmanager create avd --force -n "$AVD_NAME" -k "$SYSTEM_IMAGE"

  local cfg="$ANDROID_AVD_HOME/${AVD_NAME}.avd/config.ini"
  if [[ -f "$cfg" ]]; then
    set_cfg() { grep -q "^$1=" "$cfg" && sed -i "s|^$1=.*|$1=$2|" "$cfg" || echo "$1=$2" >> "$cfg"; }
    set_cfg hw.ramSize "$RAM_MB"
    set_cfg hw.keyboard yes          # lets you type with your real keyboard
    set_cfg hw.gpu.enabled yes
    set_cfg disk.dataPartition.size 8G
    set_cfg PlayStore.enabled "$([[ $IMAGE_VARIANT == google_apis_playstore ]] && echo true || echo false)"
  fi
}

# --------------------------------------------------------------------------
# 7. Start the emulator and wait for it to boot
# --------------------------------------------------------------------------
emulator_running() { adb devices 2>/dev/null | grep -q '^emulator-.*device$'; }

start_emulator() {
  if emulator_running; then
    log "An emulator is already running."
    return
  fi
  local headless="${HEADLESS:-}"
  if [[ -z "$headless" ]]; then
    [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && headless=0 || headless=1
  fi
  local flags=(-avd "$AVD_NAME" -netdelay none -netspeed full -no-snapshot-save "${ACCEL_FLAGS[@]}")
  if [[ "$headless" == 1 ]]; then
    flags+=(-no-window -no-audio -gpu swiftshader_indirect)
    log "No display detected: starting headless (control it with adb / scrcpy)."
  else
    flags+=(-gpu auto)
  fi

  local logfile="$HOME/.android/emulator-${AVD_NAME}.log"
  log "Starting emulator (log: $logfile)..."
  nohup emulator "${flags[@]}" >"$logfile" 2>&1 &
  disown || true

  log "Waiting for Android to boot (can take 1-5 minutes on first start)..."
  adb start-server >/dev/null
  timeout 600 adb wait-for-device || die "Emulator never appeared. See $logfile"
  local i
  for i in $(seq 1 300); do
    [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] && break
    sleep 2
  done
  [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]] \
    || die "Android did not finish booting. See $logfile"
  adb shell input keyevent 82 >/dev/null 2>&1 || true   # unlock screen
  log "Android is up! ($(adb shell getprop ro.build.version.release | tr -d '\r'))"
}

# --------------------------------------------------------------------------
# 8. Install apps
# --------------------------------------------------------------------------
install_apks() {
  [[ $# -gt 0 ]] || return 0
  emulator_running || die "No emulator running. Run this script with no arguments first."
  local apk
  for apk in "$@"; do
    [[ -f "$apk" ]] || { warn "File not found: $apk"; continue; }
    log "Installing $apk..."
    case "$apk" in
      *.apks|*.xapk|*.zip)   # split APK bundles: unzip and install all parts together
        local d; d="$(mktemp -d)"
        unzip -q "$apk" '*.apk' -d "$d"
        mapfile -t parts < <(find "$d" -name '*.apk')
        adb install-multiple -r -g "${parts[@]}" && log "Installed $apk" || warn "Failed: $apk"
        rm -rf "$d" ;;
      *)
        adb install -r -g "$apk" && log "Installed $apk" || warn "Failed: $apk" ;;
    esac
  done
}

stop_emulator() {
  if emulator_running; then
    log "Stopping emulator..."
    adb emu kill || true
  else
    log "No emulator running."
  fi
}

print_tips() {
  cat <<EOF

$(log "Done.")
  Install more apps:     $0 install /path/to/app.apk
  Or drag-and-drop an .apk onto the emulator window.
$( [[ $IMAGE_VARIANT == google_apis_playstore ]] && echo "  Play Store:            sign in with a Google account inside the emulator." )
  Stop the emulator:     $0 stop
  Use adb directly:      export PATH="$ANDROID_HOME/platform-tools:\$PATH"; adb shell

EOF
}

# --------------------------------------------------------------------------
main() {
  detect_arch
  case "${1:-}" in
    stop)    stop_emulator; exit 0 ;;
    install) shift; install_apks "$@"; exit 0 ;;
    -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
  esac

  install_system_packages
  check_kvm
  install_cmdline_tools
  install_sdk_packages
  create_avd
  start_emulator
  install_apks "$@"
  print_tips
}

main "$@"
