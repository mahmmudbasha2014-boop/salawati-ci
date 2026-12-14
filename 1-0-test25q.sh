#!/bin/bash
# Salawati 2.10 v4: the repair bar. uiautomator can't dump a screen that ticks every second,
# so the app's own flag (repairPending) plus screenshots are the evidence.
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.10*.apk 2>/dev/null | head -1)
echo "== START 2.10 v4 bar" > result.txt
if [ -z "$APK" ]; then
  APK=salawati-2.10.apk
  curl -sSL -o "$APK" "https://drive.usercontent.google.com/download?id=1fsKZUbbor8L1oo8Z2w-2-EQMI0r--eqM&export=download&confirm=t"
fi
echo "apk=$APK size=$(stat -c%s "$APK" 2>/dev/null)" >> result.txt
sha256sum "$APK" >> result.txt 2>&1
if ! sha256sum "$APK" | grep -q d4e80d0794a228c823eb1db9df6987da0bbba8285b801db8fbf57ca9461190eb; then
  echo "BAD_APK the build under test did not download correctly - nothing was tested" >> result.txt
  echo "== DONE" >> result.txt
  exit 0
fi
adb wait-for-device
adb root >/dev/null 2>&1
sleep 8
adb wait-for-device
adb shell setprop persist.sys.timezone Africa/Cairo
adb shell settings put global auto_time 1
adb install -r "$APK" >> result.txt 2>&1
adb shell dumpsys package $PKG | grep -m1 -E 'versionCode' >> result.txt 2>&1
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION allow >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist +$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
prefs() { adb shell cat $P 2>/dev/null; }
pending() { prefs | grep -o 'name="repairPending" value="[0-9]*"' | head -1 | grep -o '[0-9]*'; }

echo "== T1 first open: no gap yet, so nothing pending and no bar" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 24
echo "T1 pending=[$(pending)]" >> result.txt
adb exec-out screencap -p > t1_home_no_bar.png

echo "== T2 create a real gap, then open the app fresh" >> result.txt
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 75
echo "-- repair log" >> result.txt
prefs | sed 's/&#10;/\n/g' | grep -E 'إصلاح تلقائي' | tail -2 >> result.txt
echo "T2 pending_before_open=[$(pending)]" >> result.txt
adb shell am force-stop $PKG
sleep 4
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 22
echo "T2 pending_after_open=[$(pending)]" >> result.txt
adb exec-out screencap -p > t2_home_bar.png

echo "== T3 open again: the same gap must not show the bar twice" >> result.txt
adb shell am force-stop $PKG
sleep 4
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 20
echo "T3 pending_after_open=[$(pending)]" >> result.txt
adb exec-out screencap -p > t3_home_again.png

echo "== T4 diagnostics, everything granted" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 16
adb exec-out screencap -p > t4_diag_ok.png

echo "== T5 diagnostics with notifications revoked: the single card must say «اسمح بالإشعارات»" >> result.txt
adb shell pm revoke $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION ignore >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 16
adb exec-out screencap -p > t5_diag_next_step.png

echo "== T6 the protection screen with the three drawn steps" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 16
adb exec-out screencap -p > t6_guard_steps.png

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
echo "== DONE" >> result.txt
