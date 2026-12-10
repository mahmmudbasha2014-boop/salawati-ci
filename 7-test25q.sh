#!/bin/bash
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
APK=$(ls *salawati-2.5-ci.apk 2>/dev/null | head -1)
echo "== START apk=$APK" > result.txt
adb wait-for-device
adb root >/dev/null 2>&1
sleep 6
adb wait-for-device
adb shell setprop persist.sys.timezone Africa/Cairo
adb install -r "$APK" >> result.txt 2>&1
adb shell pm grant app.mahmoud.muezzin android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
echo "== EXEMPT_BATTERY" >> result.txt
adb shell dumpsys deviceidle whitelist +app.mahmoud.muezzin >> result.txt 2>&1
adb shell cmd appops set app.mahmoud.muezzin SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
adb shell cmd appops set app.mahmoud.muezzin USE_EXACT_ALARM allow >> result.txt 2>&1
adb logcat -c
adb shell am start -n app.mahmoud.muezzin/.MainActivity --ez diag true >> result.txt 2>&1
sleep 12
adb exec-out screencap -p > diag.png
echo "== SCROLL1" >> result.txt
adb shell input swipe 160 520 160 140 300
sleep 2
adb exec-out screencap -p > diag2.png
echo "== SCROLL2" >> result.txt
adb shell input swipe 160 520 160 140 300
sleep 2
adb exec-out screencap -p > diag3.png
echo "== CRASH_CHECK" >> result.txt
adb logcat -d 2>&1 | grep -E 'FATAL|AndroidRuntime' | head -10 >> result.txt
echo "== DIAG_DUMP" >> result.txt
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb shell cat /sdcard/ui.xml 2>&1 | tr '>' '\n' | grep -o 'text="[^"]*"' | head -80 >> result.txt
echo "== JOB" >> result.txt
adb shell dumpsys jobscheduler | grep -E 'JOB #u0a[0-9]+/700[12]' >> result.txt 2>&1
echo "== ALARM_COUNT" >> result.txt
adb shell dumpsys alarm | grep -c 'app.mahmoud.muezzin' >> result.txt 2>&1
echo "== DONE" >> result.txt
