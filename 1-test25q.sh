#!/bin/bash
# Salawati 2.9: the two cases the user complains about most -
# power-save mode with the process killed, and a device reboot.
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.9*.apk 2>/dev/null | head -1)
echo "== START power-save and reboot run" > result.txt
if [ -z "$APK" ]; then
  APK=salawati-2.9.apk
  curl -sSL -o "$APK" "https://drive.usercontent.google.com/download?id=1c9PHqu2l0HgUs0LriVAt1ldWZZIw0kjS&export=download&confirm=t"
fi
sha256sum "$APK" >> result.txt 2>&1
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
lastfired() { prefs | grep -o 'name="lastFiredWall" value="[0-9]*"' | grep -o '[0-9]*'; }
lastset() { prefs | grep -o 'name="lastSetAt" value="[0-9]*"' | grep -o '[0-9]*'; }
logtail() { echo "-- LOG $1" >> result.txt; prefs | sed 's/&#10;/\n/g' | grep -E 'إعادة جدولة|إصلاح|جدولة:|وصل منبه|اختبار:|تشغيل|خدمة الأذان|المراقب|شبكة الأمان' | tail -22 >> result.txt; }
alarms() { adb shell dumpsys alarm 2>/dev/null | grep -c "$PKG"; }
svcnames() { adb shell dumpsys activity services $PKG 2>/dev/null | grep -oE 'KeepAliveService|AdhanService' | sort -u | tr '\n' ','; }

echo "== T1_START power-save mode ON, process killed, screen off, real alarm 90s out" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 22
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 3
echo "T1 alarm_set_for=$(lastset)" >> result.txt
adb shell cmd power set-mode 1 >> result.txt 2>&1
adb shell dumpsys power | grep -m1 -i 'mPowerSaveMode\|Power Save' >> result.txt
PID=$(adb shell pidof $PKG)
adb shell su 0 kill -9 $PID >> result.txt 2>&1
echo "T1 killed pid=$PID now=$(adb shell pidof $PKG) power_save=$(adb shell settings get global low_power)" >> result.txt
adb shell input keyevent KEYCODE_SLEEP
sleep 150
echo "T1 fired_wall=$(lastfired)" >> result.txt
echo "T1 services=[$(svcnames)] process=$(adb shell pidof $PKG)" >> result.txt
adb shell dumpsys notification --noredact | grep -E 'android.title=String' | head -5 >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
sleep 3
adb exec-out screencap -p > t1_powersave_fired.png
logtail "T1 power save"
if [ -n "$(lastfired)" ]; then echo "T1_RESULT FIRED_IN_POWER_SAVE" >> result.txt; else echo "T1_RESULT DID_NOT_FIRE" >> result.txt; fi
adb shell cmd power set-mode 0 >> result.txt 2>&1
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1
echo "== T1_END" >> result.txt

echo "== T2_START reboot: after a restart the app must re-arm by itself" >> result.txt
echo "T2 before_reboot alarms=$(alarms) lastSet=$(lastset)" >> result.txt
adb reboot >> result.txt 2>&1
sleep 60
adb wait-for-device
adb root >/dev/null 2>&1
sleep 10
adb wait-for-device
sleep 45
echo "T2 after_reboot alarms=$(alarms) services=[$(svcnames)] lastSet=$(lastset)" >> result.txt
adb shell dumpsys alarm | grep -E 'AlarmClock|RTC_WAKEUP' | grep "$PKG" | head -4 >> result.txt
logtail "T2 after reboot"
if [ "$(alarms)" -gt 0 ]; then echo "T2_RESULT REARMED_AFTER_REBOOT alarms=$(alarms)" >> result.txt; else echo "T2_RESULT NO_ALARMS" >> result.txt; fi
echo "== T2_END" >> result.txt

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
echo "== DONE" >> result.txt
