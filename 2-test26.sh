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
adb shell settings put global auto_time 0
adb install -r "$APK" >> result.txt 2>&1
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist +$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
log() { echo "== $1" >> result.txt; adb shell cat $P 2>/dev/null | sed 's/&#10;/\n/g' | grep -E 'name="log"|lastSetAt|lastFiredWall|rearmWall|rearmWhy' >> result.txt; }
fired() { adb shell cat $P 2>/dev/null | grep -c 'pd1'; }

# the app has to run once to schedule its alarms (this is the "before" state)
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 12
PRAYER=$(adb shell cat $P | grep -o 'name="lastSetAt" value="[0-9]*"' | grep -o '[0-9]*')
echo "== NEXT_ADHAN_EPOCH_MS $PRAYER" >> result.txt
echo "== SYSTEM_ALARMS_BEFORE" >> result.txt
adb shell dumpsys alarm | grep -E "RTC_WAKEUP.*$PKG" | head -8 >> result.txt
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell input keyevent KEYCODE_SLEEP

echo "== TEST1_START (scheduled alarm 60s out, screen off, app not opened)" >> result.txt
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 100
log TEST1_AFTER
adb shell dumpsys notification --noredact | grep -c "$PKG" >> result.txt 2>&1
adb exec-out screencap -p > t1.png
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1
echo "== TEST1_END" >> result.txt

echo "== TEST2_START (alarm set, then power-save on, process killed, power-save off)" >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 5
PID1=$(adb shell pidof $PKG)
adb shell cmd power set-mode 1 >> result.txt 2>&1
adb shell dumpsys power | grep -m1 -i 'mPowerSaveMode\|Power Save' >> result.txt 2>&1
sleep 15
adb shell su 0 kill -9 $PID1 >> result.txt 2>&1
sleep 5
echo "pid_before=$PID1 pid_after_kill=$(adb shell pidof $PKG)" >> result.txt
adb shell cmd power set-mode 0 >> result.txt 2>&1
adb shell input keyevent KEYCODE_SLEEP
sleep 75
echo "pid_after_alarm=$(adb shell pidof $PKG)" >> result.txt
log TEST2_AFTER
adb exec-out screencap -p > t2.png
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1
echo "== TEST2_END" >> result.txt

echo "== TEST3_START (real adhan scheduled before power-save, fires after exit, app never opened)" >> result.txt
# move the device clock to 3 minutes before the next real prayer so the already-set alarm arrives now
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
echo "power_save_off, app process=$(adb shell pidof $PKG)" >> result.txt
sleep 200
echo "pid_after=$(adb shell pidof $PKG)" >> result.txt
log TEST3_AFTER
adb exec-out screencap -p > t3.png
adb shell dumpsys notification --noredact | grep -i "$PKG" | grep -i -m3 'adhan\|صلاة\|موعد' >> result.txt 2>&1
echo "== TEST3_END" >> result.txt

echo "== TEST4_START (diagnostics reads the alarm from AlarmManager)" >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 10
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
adb shell cat /sdcard/ui.xml | tr '>' '\n' | grep -o 'text="[^"]*"' | head -40 >> result.txt
adb exec-out screencap -p > t4.png
echo "== SYSTEM_ALARMS_AFTER" >> result.txt
adb shell dumpsys alarm | grep -E "RTC_WAKEUP.*$PKG" | head -8 >> result.txt
echo "== CRASH_CHECK" >> result.txt
adb logcat -d 2>&1 | grep -E 'FATAL EXCEPTION' | head -5 >> result.txt
adb shell settings put global auto_time 1
echo "== DONE" >> result.txt
