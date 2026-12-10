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
adb logcat -c
adb shell am start -n app.mahmoud.muezzin/.MainActivity --ez diag true >> result.txt 2>&1
sleep 10
adb exec-out screencap -p > diag.png
echo "== DIAG_SCREENSHOT_SAVED" >> result.txt
echo "== CRASH_CHECK" >> result.txt
adb logcat -d 2>&1 | grep -E 'FATAL|AndroidRuntime' | head -10 >> result.txt
echo "== DIAG_DUMP" >> result.txt
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb shell cat /sdcard/ui.xml 2>&1 | tr '>' '\n' | grep -o 'text="[^"]*"' | head -60 >> result.txt
echo "== PREFS" >> result.txt
adb shell cat $P >> result.txt 2>&1
echo "== JOB" >> result.txt
adb shell dumpsys jobscheduler | grep -E 'JOB #u0a[0-9]+/700[12]' >> result.txt 2>&1
echo "== FIRE_ADHAN_SCREEN_OFF" >> result.txt
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell input keyevent KEYCODE_SLEEP
sleep 2
adb shell am broadcast -n app.mahmoud.muezzin/.AdhanReceiver --es type adhan --ei prayer 3 --el time 0 >> result.txt 2>&1
sleep 20
adb shell cat $P >> result.txt 2>&1
echo "== NOTIF" >> result.txt
adb shell dumpsys notification --noredact | grep -i muezzin | head -4 >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
adb shell cmd statusbar expand-notifications
sleep 3
adb exec-out screencap -p > s_notif.png
echo "== DONE" >> result.txt
