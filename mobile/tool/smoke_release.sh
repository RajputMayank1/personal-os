#!/usr/bin/env bash
# Installs the release APK on the running emulator, opens it, and fails if it crashes.
# The emulator's log is kept in build/logcat.txt (uploaded by the workflow).
set -u
APK=build/app/outputs/flutter-apk/app-release.apk
PKG=com.selfstacker.app
if [ -n "${BUNDLE:-}" ]; then
  # Installs the app bundle the way Play does: split APKs picked for this device.
  [ -f build/test.jks ] || keytool -genkeypair -keystore build/test.jks -storepass testtest -keypass testtest \
    -alias test -keyalg RSA -keysize 2048 -validity 1000 -dname CN=test
  java -jar build/bundletool.jar build-apks --bundle=build/app/outputs/bundle/release/app-release.aab \
    --output=build/app.apks --connected-device --overwrite \
    --ks=build/test.jks --ks-pass=pass:testtest --ks-key-alias=test --key-pass=pass:testtest
  java -jar build/bundletool.jar install-apks --apks=build/app.apks
else
  adb install -r "$APK"
fi
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
sleep 30
# Leave and come back: saving widgets and reminders runs on pause.
adb shell input keyevent KEYCODE_HOME
sleep 5
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
sleep 15
adb logcat -d > build/logcat.txt
echo "---- crash lines ----"
grep -nE "FATAL EXCEPTION|AndroidRuntime|F libc|F DEBUG|Abort message|$PKG.*(died|crash)|E flutter" build/logcat.txt | head -150
if adb shell pidof "$PKG" > /dev/null; then
  echo "App is still running after 30s."
else
  echo "App is not running: it crashed or closed on launch."
  sed -n '/FATAL EXCEPTION/,+60p' build/logcat.txt | head -200
  exit 1
fi
