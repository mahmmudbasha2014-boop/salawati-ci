#!/bin/bash
# Salawati 2.9: the diagnostics/protection screens in the BROKEN state.
# Everything switched off on purpose -> every row must go red, and tapping a red row
# must open the right system settings screen.
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=$(ls *salawati-2.9*.apk 2>/dev/null | head -1)
echo "== START broken-state run" > result.txt
if [ -z "$APK" ]; then
  APK=salawati-2.9.apk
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

dumpui() {
  adb shell uiautomator dump --compressed /sdcard/u.xml >/dev/null 2>&1
  adb shell cat /sdcard/u.xml 2>/dev/null | tr '>' '\n' | grep -o 'text="[^"]*"' | sed 's/text=//' | tr -d '"' | grep -v '^$' | head -70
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
report() {
  echo "-- REPORT_$1:" >> result.txt
  adb shell cat $P 2>/dev/null | sed 's/&#10;/\n/g' | sed -n '/lastReport/,/<\/map>/p' | head -45 >> result.txt
}

echo "== T0 grant everything, open once so the app has state to break" >> result.txt
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION allow >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist +$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity >> result.txt 2>&1
sleep 20
echo "T0 alarms=$(adb shell dumpsys alarm | grep -c "$PKG")" >> result.txt

echo "== T1 break it: notification permission off, exact alarms off, battery exemption removed" >> result.txt
adb shell pm revoke $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION ignore >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM ignore >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist -$PKG >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 12
dismiss() {
  for k in 1 2 3; do
    adb shell uiautomator dump --compressed /sdcard/d.xml >/dev/null 2>&1
    line=$(adb shell cat /sdcard/d.xml 2>/dev/null | tr '<' '\n' | grep -E 'text="(Deny|Don.t allow)"' | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1)
    if [ -z "$line" ]; then return 0; fi
    set -- $(echo "$line" | sed 's/[^0-9]/ /g')
    X=$(( ($1 + $3) / 2 )); Y=$(( ($2 + $4) / 2 ))
    echo "dismiss dialog at $X,$Y" >> result.txt
    adb shell input tap $X $Y
    sleep 3
  done
}
dismiss
sleep 6
dumpui >> result.txt
adb exec-out screencap -p > t1_diag_broken.png
tap_text "انسخ التقرير"
sleep 4
report BROKEN
echo "== T1_END" >> result.txt

echo "== T2 tapping a red row must open the right settings screen" >> result.txt
tap_text "المنبهات الدقيقة"
sleep 6
dumpui >> result.txt
adb exec-out screencap -p > t2_exact_settings.png
adb shell input keyevent KEYCODE_BACK
sleep 3
tap_text "استثناء من توفير البطارية"
sleep 6
dumpui >> result.txt
adb exec-out screencap -p > t3_battery_settings.png
adb shell input keyevent KEYCODE_BACK
sleep 3
echo "== T2_END" >> result.txt

echo "== T3 protection screen in the broken state" >> result.txt
adb shell am force-stop $PKG
sleep 3
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 10
dismiss
sleep 6
dumpui >> result.txt
adb exec-out screencap -p > t4_guard_broken.png
echo "== T3_END" >> result.txt

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION' -A6 | head -20 >> result.txt
echo "== DONE" >> result.txt
