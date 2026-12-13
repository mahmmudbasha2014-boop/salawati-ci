#!/bin/bash
# Salawati 2.9: battery saver really ON (verified), process killed, screen off, alarm must fire.
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.9*.apk 2>/dev/null | head -1)
echo "== START battery-saver run" > result.txt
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
logtail() { echo "-- LOG $1" >> result.txt; prefs | sed 's/&#10;/\n/g' | grep -E 'إعادة جدولة|إصلاح|جدولة:|وصل منبه|اختبار:|تشغيل|خدمة الأذان|وضع' | tail -18 >> result.txt; }

echo "== T1_START battery saver ON (verified), process killed, screen off, real alarm 90s out" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 22
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 3
echo "T1 alarm_set_for=$(prefs | grep -o 'name=\"lastSetAt\" value=\"[0-9]*\"' | grep -o '[0-9]*')" >> result.txt
adb shell settings put global low_power 1 >> result.txt 2>&1
sleep 4
echo "T1 low_power_setting=$(adb shell settings get global low_power)" >> result.txt
adb shell dumpsys power | grep -iE 'mPowerSaveMode|mSettingBatterySaverEnabled|mIsPowered' | head -3 >> result.txt
adb shell dumpsys battery | grep -iE 'power save|level' | head -3 >> result.txt
PID=$(adb shell pidof $PKG)
adb shell su 0 kill -9 $PID >> result.txt 2>&1
echo "T1 killed_pid=$PID now=[$(adb shell pidof $PKG)] low_power=$(adb shell settings get global low_power)" >> result.txt
adb shell input keyevent KEYCODE_SLEEP
sleep 150
echo "T1 fired_wall=$(lastfired)" >> result.txt
echo "T1 services=[$(adb shell dumpsys activity services $PKG 2>/dev/null | grep -oE 'KeepAliveService|AdhanService' | sort -u | tr '\n' ',')] process=[$(adb shell pidof $PKG)]" >> result.txt
adb shell dumpsys notification --noredact | grep -E 'android.title=String' | head -4 >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
sleep 3
adb exec-out screencap -p > t1_battery_saver_fired.png
logtail "T1 battery saver"
if [ -n "$(lastfired)" ]; then echo "T1_RESULT FIRED_WITH_BATTERY_SAVER" >> result.txt; else echo "T1_RESULT DID_NOT_FIRE" >> result.txt; fi

echo "== T2_START the app's own view of power save (diagnostics screen)" >> result.txt
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 14
adb shell uiautomator dump --compressed /sdcard/u.xml >/dev/null 2>&1
adb shell cat /sdcard/u.xml 2>/dev/null | tr '>' '\n' | grep -o 'text="[^"]*"' | sed 's/text=//' | tr -d '"' | grep -v '^$' | head -40 >> result.txt
adb exec-out screencap -p > t2_diag_battery_saver.png
echo "== T2_END" >> result.txt
adb shell settings put global low_power 0 >> result.txt 2>&1

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
echo "== DONE" >> result.txt
