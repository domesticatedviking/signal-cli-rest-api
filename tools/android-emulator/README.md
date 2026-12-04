# Android emulator scripts

Shell scripts for running Signal Android in an emulator on a Linux PC, so you can create a
Signal account without a phone and then move it to the add-on. See
[Creating an account without a phone number](../../signal-messenger-recovery/DOCS.md#creating-an-account-without-a-phone-number)
for the whole process.

They run on your Linux PC (x86_64 or arm64), not on Home Assistant. They need `sudo` for
system packages, and hardware virtualization (KVM) to run at a usable speed.

| Script | What it does |
| --- | --- |
| `android-emulator.sh` | Installs Java, the Android SDK, the emulator and an Android 15 image with Google Play; creates a virtual Pixel 7 and starts it. Pass `.apk` files to install them. First run downloads 3–5 GB. |
| `start-android.sh` | Starts the virtual phone again later. `--cold` reboots it fully, `--wipe` factory-resets it. Uses your webcam as the camera if you have one. |
| `qr-camera.sh` | Shows an image (or a QR code made from text) to the virtual phone's back camera, through a virtual webcam. Useful for scanning QR codes shown on the same PC. |

```bash
chmod +x *.sh
./android-emulator.sh          # first time: install everything and start the phone
./start-android.sh             # later: start it again
./qr-camera.sh qrcode.png      # feed an image to the phone's camera
./android-emulator.sh stop     # shut it down
```

Settings are environment variables; see the comments at the top of each script
(for example `ANDROID_API`, `RAM_MB`, `HEADLESS`, `CAMERA_BACK`).

Notes:

- The default image includes the Google Play Store, which Signal's beta and Google Pay need.
  Sign in with a Google account inside the emulator.
- Inside a virtual machine, nested virtualization must be enabled.
- `qr-camera.sh` loads the `v4l2loopback` kernel module. With Secure Boot on, the module must
  be signed (Ubuntu asks you to enroll a key during installation) or Secure Boot turned off.
