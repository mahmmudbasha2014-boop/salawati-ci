#!/bin/bash
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.6.apk 2>/dev/null | head -1)
echo "== START apk=$APK" > result.txt
adb wait-for-device
adb root >/dev/null 2>&1
sleep 6
adb wait-for-device
adb shell setprop persist.sys.timezone Africa/Cairo
adb install -r "$APK" >> result.txt 2>&1
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist +$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 3
echo "== DIAG_OPEN" >> result.txt
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 18
adb exec-out screencap -p > t4c.png
echo "== DIAG_TEXT" >> result.txt
for i in 1 2 3 4; do
  adb shell uiautomator dump --compressed /sdcard/ui.xml >/dev/null 2>&1
  N=$(adb shell cat /sdcard/ui.xml 2>/dev/null | grep -c 'text="')
  echo "dump_try=$i lines=$N" >> result.txt
  if [ "$N" -gt 3 ]; then break; fi
  sleep 4
done
adb shell cat /sdcard/ui.xml 2>/dev/null | tr '>' '\n' | grep -o 'text="[^"]*"' | head -40 >> result.txt
echo "== ALARM_DUMP" >> result.txt
adb shell dumpsys alarm | grep -E "RTC_WAKEUP.*$PKG" | head -4 >> result.txt
echo "== CRASH_CHECK" >> result.txt
adb logcat -d 2>&1 | grep -E 'FATAL EXCEPTION' | head -5 >> result.txt
echo "== DONE" >> result.txt
