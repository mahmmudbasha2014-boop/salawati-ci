#!/bin/bash
# Salawati 2.9 emulator test: keep-alive revival, self-repair, real background adhan,
# and the diagnostics screen in both states (all good / broken).
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.9*.apk 2>/dev/null | head -1)
echo "== START" > result.txt
if [ -z "$APK" ]; then
  APK=salawati-2.9.apk
  echo "downloading the build under test from Drive" >> result.txt
  curl -sSL -o "$APK" "https://drive.usercontent.google.com/download?id=1c9PHqu2l0HgUs0LriVAt1ldWZZIw0kjS&export=download&confirm=t"
fi
echo "apk=$APK size=$(stat -c%s "$APK" 2>/dev/null)" >> result.txt
sha256sum "$APK" >> result.txt 2>&1
adb wait-for-device
adb root >/dev/null 2>&1
sleep 8
adb wait-for-device
adb shell setprop persist.sys.timezone Africa/Cairo
adb shell settings put global auto_time 1
adb install -r "$APK" >> result.txt 2>&1
adb shell dumpsys package $PKG | grep -m1 -E 'versionCode' >> result.txt 2>&1

svcnames() { adb shell dumpsys activity services $PKG 2>/dev/null | grep -o 'ServiceRecord{[^}]*}' | grep -oE 'KeepAliveService|AdhanService' | sort -u | tr '\n' ',' ; }
alarms() { adb shell dumpsys alarm 2>/dev/null | grep -c "$PKG" ; }
prefs() { adb shell cat $P 2>/dev/null; }
lastfired() { prefs | grep -o 'name="lastFiredWall" value="[0-9]*"' | grep -o '[0-9]*' ; }
lastset() { prefs | grep -o 'name="lastSetAt" value="[0-9]*"' | grep -o '[0-9]*' ; }
logtail() {
  echo "-- LOG $1" >> result.txt
  prefs | sed 's/&#10;/\n/g' | grep -E 'إعادة جدولة|إصلاح|جدولة:|شبكة الأمان|وصل منبه|اختبار:|نبضة|فشل|خطأ' | tail -30 >> result.txt
}
dumpui() {
  adb shell uiautomator dump --compressed /sdcard/u.xml >/dev/null 2>&1
  adb shell cat /sdcard/u.xml 2>/dev/null | tr '>' '\n' | grep -o 'text="[^"]*"' | sed 's/text=//' | tr -d '"' | grep -v '^$' | head -60
}
tap_text() {
  want="$1"
  for i in 1 2 3 4 5; do
    adb shell uiautomator dump --compressed /sdcard/t.xml >/dev/null 2>&1
    line=$(adb shell cat /sdcard/t.xml 2>/dev/null | tr '<' '\n' | grep -F "$want" | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1)
    if [ -n "$line" ]; then
      set -- $(echo "$line" | sed 's/[^0-9]/ /g')
      X=$(( ($1 + $3) / 2 )); Y=$(( ($2 + $4) / 2 ))
      echo "tap '$want' at $X,$Y" >> result.txt
      adb shell input tap $X $Y
      return 0
    fi
    sleep 3
  done
  echo "TAP_NOT_FOUND '$want'" >> result.txt
  return 1
}

echo "== T0_SETUP grant everything, open once, record the baseline" >> result.txt
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION allow >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist +$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
adb shell cmd appops set $PKG RUN_ANY_IN_BACKGROUND allow >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 3
echo "T0 alarms_after_force_stop=$(alarms)" >> result.txt
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 25
echo "T0 services=[$(svcnames)] alarms=$(alarms) lastSet=$(lastset)" >> result.txt
adb shell dumpsys alarm | grep -E 'AlarmClock|RTC_WAKEUP' | grep "$PKG" | head -6 >> result.txt
adb shell dumpsys jobscheduler | grep -A2 "$PKG" | grep -E 'JOB #|persisted|period' | head -6 >> result.txt
logtail "T0 after open"

echo "== T1_START keep-alive: stop the service on purpose, does it come back by itself?" >> result.txt
adb shell am stopservice -n $PKG/.KeepAliveService >> result.txt 2>&1
sleep 6
echo "T1 services_right_after_stop=[$(svcnames)]" >> result.txt
REVIVED=""
for i in $(seq 1 12); do
  sleep 10
  s=$(svcnames)
  echo "T1 t+$((i*10))s services=[$s]" >> result.txt
  case "$s" in *KeepAliveService*) REVIVED="spontaneous at $((i*10))s"; break;; esac
done
if [ -z "$REVIVED" ]; then
  echo "T1 not back after 120s -> sending the watchdog tick (the same code path the 15-min job and the watchdog alarm run)" >> result.txt
  adb shell am broadcast -n $PKG/.WatchdogReceiver >> result.txt 2>&1
  for i in $(seq 1 9); do
    sleep 10
    s=$(svcnames)
    echo "T1 after_watchdog t+$((i*10))s services=[$s]" >> result.txt
    case "$s" in *KeepAliveService*) REVIVED="by watchdog tick at $((i*10))s"; break;; esac
  done
fi
echo "T1_RESULT ${REVIVED:-NOT_REVIVED}" >> result.txt
logtail "T1"
echo "== T1_END" >> result.txt

echo "== T2_START force-stop (Android cancels alarms and blocks the app), then the user opens it again" >> result.txt
adb shell am force-stop $PKG
sleep 4
echo "T2 services=[$(svcnames)] alarms=$(alarms)" >> result.txt
adb shell am broadcast -n $PKG/.WatchdogReceiver >> result.txt 2>&1
sleep 60
echo "T2 t+60 after_watchdog services=[$(svcnames)] alarms=$(alarms)" >> result.txt
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 25
echo "T2 after_open services=[$(svcnames)] alarms=$(alarms) lastSet=$(lastset)" >> result.txt
if [ "$(alarms)" -gt 0 ]; then echo "T2_RESULT REPAIRED_ON_OPEN alarms=$(alarms)" >> result.txt; else echo "T2_RESULT STILL_EMPTY" >> result.txt; fi
logtail "T2"
echo "== T2_END" >> result.txt

echo "== T3_START real adhan path: exact alarm 60s out, app in background, screen off" >> result.txt
adb shell am broadcast -n $PKG/.AdhanReceiver --es type selftest >> result.txt 2>&1
sleep 3
echo "T3 test_alarm_set=$(lastset)" >> result.txt
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell input keyevent KEYCODE_SLEEP
sleep 100
echo "T3 fired_wall=$(lastfired)" >> result.txt
echo "T3 services=[$(svcnames)] notifications=$(adb shell dumpsys notification --noredact | grep -c "$PKG")" >> result.txt
adb shell input keyevent KEYCODE_WAKEUP
sleep 3
adb exec-out screencap -p > t3_lockscreen_fired.png
adb shell dumpsys notification --noredact | grep -E 'android.title=|android.text=|channel=' | head -12 >> result.txt
logtail "T3"
if [ -n "$(lastfired)" ]; then echo "T3_RESULT FIRED" >> result.txt; else echo "T3_RESULT DID_NOT_FIRE" >> result.txt; fi
adb shell am startservice -a stop -n $PKG/.AdhanService >/dev/null 2>&1
adb shell input keyevent KEYCODE_WAKEUP
echo "== T3_END" >> result.txt

echo "== T4_START diagnostics screen, everything granted" >> result.txt
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 18
dumpui >> result.txt
adb exec-out screencap -p > t4_diag_ok.png
tap_text "انسخ التقرير"
sleep 4
echo "-- REPORT_OK:" >> result.txt
prefs | sed 's/&#10;/\n/g' | sed -n '/lastReport/,/<\/map>/p' | head -60 >> result.txt
adb exec-out screencap -p > t4_diag_ok_after_copy.png
echo "== T4_END" >> result.txt

echo "== T5_START same screen with things switched off: every row must go red and name the right setting" >> result.txt
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM ignore >> result.txt 2>&1
adb shell cmd appops set $PKG RUN_ANY_IN_BACKGROUND ignore >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist -$PKG >> result.txt 2>&1
adb shell pm revoke $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 18
dumpui >> result.txt
adb exec-out screencap -p > t5_diag_broken.png
tap_text "انسخ التقرير"
sleep 4
echo "-- REPORT_BROKEN:" >> result.txt
prefs | sed 's/&#10;/\n/g' | sed -n '/lastReport/,/<\/map>/p' | head -60 >> result.txt
echo "== T5_END" >> result.txt

echo "== T6_START protection screen in the broken state (each card must open its own setting)" >> result.txt
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 15
dumpui >> result.txt
adb exec-out screencap -p > t6_guard_broken.png
echo "== T6_END" >> result.txt

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
echo "== DONE" >> result.txt
