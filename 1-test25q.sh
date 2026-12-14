#!/bin/bash
# Salawati 2.9 - the exact complaint: battery saver ON, app killed, then saver OFF, must the adhan ring?
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.9*.apk 2>/dev/null | head -1)
echo "== START saver-on -> saver-off -> adhan" > result.txt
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
logtail() { echo "-- LOG $1" >> result.txt; prefs | sed 's/&#10;/\n/g' | grep -E 'إعادة جدولة|إصلاح|جدولة:|وصل منبه|اختبار:|تشغيل|خدمة الأذان|الموضع' | tail -16 >> result.txt; }

echo "== T0 open once so the app schedules and registers its watcher" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 22
echo "T0 services=[$(adb shell dumpsys activity services $PKG 2>/dev/null | grep -oE 'KeepAliveService|AdhanService' | sort -u | tr '\n' ',')] alarms=$(adb shell dumpsys alarm | grep -c "$PKG")" >> result.txt

echo "== T1 saver ON, real alarm 90s out, then the app is killed and the screen goes off" >> result.txt
adb shell settings put global low_power 1 >> result.txt 2>&1
sleep 3
echo "T1 saver=$(adb shell settings get global low_power) $(adb shell dumpsys power | grep -m1 mSettingBatterySaverEnabled)" >> result.txt
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 3
echo "T1 alarm_for=$(lastset) now_ms=$(adb shell date +%s%3N)" >> result.txt
PID=$(adb shell pidof $PKG)
adb shell su 0 kill -9 $PID >> result.txt 2>&1
echo "T1 killed=$PID alive_now=[$(adb shell pidof $PKG)] saver=$(adb shell settings get global low_power)" >> result.txt
adb shell input keyevent KEYCODE_SLEEP
echo "== T2 saver OFF 40 seconds later, app still dead, screen still off" >> result.txt
sleep 40
adb shell settings put global low_power 0 >> result.txt 2>&1
echo "T2 saver=$(adb shell settings get global low_power) $(adb shell dumpsys power | grep -m1 mSettingBatterySaverEnabled) app_alive=[$(adb shell pidof $PKG)]" >> result.txt
logtail "T2 right after saver off"
echo "== T3 wait for the alarm time and see what happened" >> result.txt
sleep 120
echo "T3 fired_wall=$(lastfired)" >> result.txt
echo "T3 app_alive=[$(adb shell pidof $PKG)] services=[$(adb shell dumpsys activity services $PKG 2>/dev/null | grep -oE 'KeepAliveService|AdhanService' | sort -u | tr '\n' ',')]" >> result.txt
adb shell dumpsys notification --noredact | grep -E 'android.title=String' | head -4 >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
sleep 3
adb exec-out screencap -p > t1_saver_off_adhan.png
logtail "T3 after the alarm time"
if [ -n "$(lastfired)" ]; then echo "RESULT FIRED_AFTER_SAVER_OFF" >> result.txt; else echo "RESULT DID_NOT_FIRE" >> result.txt; fi
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
echo "== DONE" >> result.txt
