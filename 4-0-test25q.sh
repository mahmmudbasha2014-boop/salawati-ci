#!/bin/bash
# Salawati 2.10: the once-per-gap repair banner, the single next-step card, the drawn steps strip.
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.10*.apk 2>/dev/null | head -1)
echo "== START 2.10 banner + next-step" > result.txt
if [ -z "$APK" ]; then
  APK=salawati-2.10.apk
  curl -sSL -o "$APK" "https://drive.usercontent.google.com/download?id=17JzB6zRL20YpniR_OBOmAL3qBkvw3-CO&export=download&confirm=t"
fi
echo "apk=$APK size=$(stat -c%s "$APK" 2>/dev/null)" >> result.txt
sha256sum "$APK" >> result.txt 2>&1
if ! sha256sum "$APK" | grep -q 2f6e73fdb5fb29ad6b6e181a0b15190b5298e1079b818613eb3cd1dd57c51ca9; then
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
dumpui() {
  adb shell uiautomator dump --compressed /sdcard/u.xml >/dev/null 2>&1
  adb shell cat /sdcard/u.xml 2>/dev/null | tr '>' '\n' | grep -o 'text="[^"]*"' | sed 's/text=//' | tr -d '"' | grep -v '^$' | head -45
}

echo "== T1 open once: no gap yet, so NO banner" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 22
dumpui >> result.txt
echo "T1 banner_present=$(dumpui | grep -c 'الأذان كان ممكن يفوتك')" >> result.txt
adb exec-out screencap -p > t1_home_no_banner.png

echo "== T2 create a gap: a test alarm becomes the next alarm, so the prayer alarm is 'missing' and gets repaired" >> result.txt
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 3
adb shell input keyevent KEYCODE_BACK
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 18
echo "-- LOG repair" >> result.txt
prefs | sed 's/&#10;/\n/g' | grep -E 'إصلاح تلقائي|جدولة:' | tail -6 >> result.txt
echo "T2 repair_pending=$(prefs | grep -o 'name="repairPending" value="[0-9]*"' | head -1)" >> result.txt
dumpui >> result.txt
echo "T2 banner_present=$(dumpui | grep -c 'الأذان كان ممكن يفوتك')" >> result.txt
adb exec-out screencap -p > t2_home_banner.png

echo "== T3 open again: the same gap must NOT show the banner twice" >> result.txt
adb shell input keyevent KEYCODE_BACK
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 15
echo "T3 banner_present=$(dumpui | grep -c 'الأذان كان ممكن يفوتك')" >> result.txt
adb exec-out screencap -p > t3_home_again.png

echo "== T4 diagnostics: everything granted -> one card saying it is all good" >> result.txt
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 14
dumpui >> result.txt
adb exec-out screencap -p > t4_diag_ok.png
echo "== T5 diagnostics with notifications revoked -> the one card must say: allow notifications" >> result.txt
adb shell pm revoke $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION ignore >> result.txt 2>&1
adb shell input keyevent KEYCODE_BACK
sleep 3
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 14
dumpui >> result.txt
adb exec-out screencap -p > t5_diag_next_step.png

echo "== T6 the protection screen shows the three steps as pictures" >> result.txt
adb shell input keyevent KEYCODE_BACK
sleep 3
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 14
dumpui >> result.txt
adb exec-out screencap -p > t6_guard_steps.png

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
echo "== DONE" >> result.txt
