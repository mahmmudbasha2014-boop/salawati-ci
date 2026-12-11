#!/bin/bash
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=/tmp/salawati-2.7.apk
curl -sL -o $APK 'https://drive.usercontent.google.com/download?id=1ydxom0pu5cI_cI3aeuPIFIa6o5kcV6gC&export=download&confirm=t'
echo "== START apk=$APK size=$(stat -c %s $APK) sha=$(sha256sum $APK | cut -c1-16)" > result.txt
adb wait-for-device
adb root >/dev/null 2>&1
sleep 6
adb wait-for-device
adb shell setprop persist.sys.timezone Africa/Cairo
adb shell settings put global auto_time 0
adb install -r "$APK" >> result.txt 2>&1
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist +$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
echo "== VERSION" >> result.txt
adb shell dumpsys package $PKG | grep -E 'versionName|versionCode' | head -2 >> result.txt
echo "== FIRST_LAUNCH (protection screen must open by itself)" >> result.txt
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 12
adb shell uiautomator dump /sdcard/g0.xml >/dev/null 2>&1
adb shell cat /sdcard/g0.xml | tr '>' '\n' | grep -o 'text="[^"]*"' | head -30 >> result.txt
adb exec-out screencap -p > t0_first.png
adb shell input keyevent KEYCODE_HOME
sleep 2

echo "== T1_START (alarm-clock alarm 60s out, screen off, app not opened)" >> result.txt
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 8
echo "-- system alarm entries for the app:" >> result.txt
adb shell dumpsys alarm | grep -i 'app.mahmoud.muezzin' | head -10 >> result.txt
echo "-- alarmClock flags:" >> result.txt
adb shell dumpsys alarm | grep -c 'alarmClock=true' >> result.txt
adb shell input keyevent KEYCODE_SLEEP
sleep 105
echo "-- prefs after alarm:" >> result.txt
adb shell cat $P | sed 's/&#10;/\n/g' | grep -E 'name="log"|lastFiredWall' >> result.txt
echo "pid_after_t1=$(adb shell pidof $PKG)" >> result.txt
adb exec-out screencap -p > t1.png
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1
echo "== T1_END" >> result.txt

echo "== T2_START (alarm set, power save on, kill -9, power save off)" >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 5
PID1=$(adb shell pidof $PKG)
adb shell cmd power set-mode 1 >> result.txt 2>&1
sleep 15
adb shell su 0 kill -9 $PID1 >> result.txt 2>&1
sleep 5
echo "pid_before=$PID1 pid_after_kill=$(adb shell pidof $PKG)" >> result.txt
adb shell cmd power set-mode 0 >> result.txt 2>&1
adb shell input keyevent KEYCODE_SLEEP
sleep 80
echo "pid_after_alarm=$(adb shell pidof $PKG)" >> result.txt
adb shell cat $P | sed 's/&#10;/\n/g' | grep -E 'name="log"|lastFiredWall' >> result.txt
adb exec-out screencap -p > t2.png
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1
echo "== T2_END" >> result.txt

echo "== T3_START (real prayer alarm scheduled, ultra saver, kill -9, exit, app never opened)" >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
adb shell am start -n $PKG/.MainActivity >> /dev/null 2>&1
sleep 10
adb shell input keyevent KEYCODE_HOME
PRAYER=$(adb shell cat $P | grep -o 'name="lastSetAt" value="[0-9]*"' | grep -o '[0-9]*')
echo "== NEXT_ADHAN_EPOCH_MS $PRAYER" >> result.txt
TARGET=$(( PRAYER / 1000 - 180 ))
UTCSET=$(date -u -d @$TARGET +%m%d%H%M%Y.%S)
echo "clock_set_to_utc=$UTCSET target_epoch=$TARGET" >> result.txt
adb shell su 0 date -u $UTCSET >> result.txt 2>&1
sleep 3
adb shell date >> result.txt
adb shell cmd power set-mode 1 >> result.txt 2>&1
sleep 10
PID2=$(adb shell pidof $PKG)
adb shell su 0 kill -9 $PID2 >> result.txt 2>&1
echo "pid_before=$PID2 pid_after_kill=$(adb shell pidof $PKG)" >> result.txt
adb shell input keyevent KEYCODE_SLEEP
sleep 20
adb shell cmd power set-mode 0 >> result.txt 2>&1
echo "power_save_off process=$(adb shell pidof $PKG)" >> result.txt
sleep 200
adb shell cat $P | sed 's/&#10;/\n/g' | grep -E 'name="log"|lastFiredWall' >> result.txt
echo "== T3_END" >> result.txt

echo "== T4_START (reboot: alarms must re-arm by themselves)" >> result.txt
adb shell settings put global auto_time 1 >> result.txt 2>&1
adb reboot
sleep 15
adb wait-for-device
for i in $(seq 1 20); do B=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r'); [ "$B" = "1" ] && break; sleep 8; done
echo "boot_completed=$B" >> result.txt
adb root >/dev/null 2>&1
sleep 5
adb wait-for-device
sleep 45
adb shell cat $P | sed 's/&#10;/\n/g' | grep -E 'rearmWhy|rearmWall|lastSetWall' >> result.txt
echo "-- app alarm entries after boot:" >> result.txt
adb shell dumpsys alarm | grep -c 'app.mahmoud.muezzin' >> result.txt
adb shell am start -n $PKG/.MainActivity --ez diag true >> /dev/null 2>&1
sleep 8
adb shell uiautomator dump /sdcard/d4.xml >/dev/null 2>&1
adb shell cat /sdcard/d4.xml | tr '>' '\n' | grep -o 'text="[^"]*"' | head -40 >> result.txt
adb exec-out screencap -p > t4.png
echo "== T4_END" >> result.txt

echo "== T5_START (clock jump: TIME_SET must re-arm)" >> result.txt
adb shell settings put global auto_time 0 >> result.txt 2>&1
adb shell su 0 date -u $(date -u -d '+90 minutes' +%m%d%H%M%Y.%S) >> result.txt 2>&1
sleep 30
adb shell cat $P | sed 's/&#10;/\n/g' | grep -E 'rearmWhy' | tail -2 >> result.txt
echo "-- app alarm entries after time change:" >> result.txt
adb shell dumpsys alarm | grep -c 'app.mahmoud.muezzin' >> result.txt
adb shell settings put global auto_time 1 >> result.txt 2>&1
echo "== T5_END" >> result.txt

echo "== T6_START (protection screen + diagnostics text)" >> result.txt
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 7
adb shell uiautomator dump /sdcard/g6.xml >/dev/null 2>&1
adb shell cat /sdcard/g6.xml | tr '>' '\n' | grep -o 'text="[^"]*"' | head -40 >> result.txt
adb exec-out screencap -p > t6_guard.png
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 7
adb shell uiautomator dump /sdcard/d6.xml >/dev/null 2>&1
adb shell cat /sdcard/d6.xml | tr '>' '\n' | grep -o 'text="[^"]*"' | head -60 >> result.txt
adb exec-out screencap -p > t6_diag.png
echo "== T6_END" >> result.txt

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
adb shell settings put global auto_time 1
echo "== DONE" >> result.txt
