#!/bin/bash
set +e
P=/data/data/app.mahmoud.muezzin/shared_prefs/muezzin.xml
PKG=app.mahmoud.muezzin
APK=salawati-2.8.apk
echo "== START" > result.txt
curl -sSL -o "$APK" "https://drive.usercontent.google.com/download?id=1UoSZ7hgLG3qyXeLSjuT_KBEchT1X0Pj_&export=download&confirm=t"
ls -l "$APK" >> result.txt 2>&1
sha256sum "$APK" >> result.txt 2>&1
adb wait-for-device
adb root >/dev/null 2>&1
sleep 6
adb wait-for-device
adb shell setprop persist.sys.timezone Africa/Cairo
adb install -r "$APK" >> result.txt 2>&1
adb shell dumpsys package $PKG | grep -m1 -E 'versionName|versionCode' >> result.txt 2>&1

dumpui() {
  adb shell uiautomator dump --compressed /sdcard/u.xml >/dev/null 2>&1
  adb shell cat /sdcard/u.xml 2>/dev/null | tr '>' '\n' | grep -o 'text="[^"]*"'
}
tap_text() {
  want="$1"
  for i in 1 2 3 4; do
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

echo "== T1_START guard screen, everything granted" >> result.txt
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION allow >> result.txt 2>&1
adb shell dumpsys deviceidle whitelist +$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM allow >> result.txt 2>&1
adb shell cmd appops set $PKG RUN_ANY_IN_BACKGROUND allow >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 15
dumpui >> result.txt
adb exec-out screencap -p > t1_guard_ok.png
echo "== T1_END" >> result.txt

echo "== T2_START broken state (no battery whitelist, no exact alarms, background restricted)" >> result.txt
adb shell am force-stop $PKG
sleep 2
adb shell dumpsys deviceidle whitelist -$PKG >> result.txt 2>&1
adb shell cmd appops set $PKG SCHEDULE_EXACT_ALARM ignore >> result.txt 2>&1
adb shell cmd appops set $PKG RUN_ANY_IN_BACKGROUND ignore >> result.txt 2>&1
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 15
dumpui >> result.txt
adb exec-out screencap -p > t2_guard_broken.png
echo "== T2_END" >> result.txt

echo "== T3_START notification permission revoked" >> result.txt
adb shell am force-stop $PKG
sleep 2
adb shell pm revoke $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell cmd appops set $PKG POST_NOTIFICATION ignore >> result.txt 2>&1
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 6
adb shell input keyevent KEYCODE_BACK
sleep 10
dumpui >> result.txt
adb exec-out screencap -p > t3_guard_nonotif.png
echo "== T3_END" >> result.txt

echo "== T4_START copy report button" >> result.txt
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >> result.txt 2>&1
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --es screen guard >> result.txt 2>&1
sleep 14
adb shell input swipe 540 1700 540 500 300
sleep 1
adb shell input swipe 540 1700 540 500 300
sleep 2
dumpui | tail -8 >> result.txt
tap_text "انسخ التقرير"
sleep 4
echo "-- lastReport stored by the app:" >> result.txt
adb shell cat $P 2>/dev/null | sed 's/&#10;/\n/g' | sed -n '/lastReport/,/<\/map>/p' | head -60 >> result.txt
adb exec-out screencap -p > t4_copy.png
echo "== T4_END" >> result.txt

echo "== T5_START diagnostics screen" >> result.txt
adb shell am force-stop $PKG
sleep 2
adb shell am start -n $PKG/.MainActivity --ez diag true >> result.txt 2>&1
sleep 12
dumpui >> result.txt
adb exec-out screencap -p > t5_diag.png
echo "== T5_END" >> result.txt

echo "== CRASH_CHECK" >> result.txt
adb logcat -d | grep -E 'FATAL EXCEPTION|AndroidRuntime' -A6 | head -30 >> result.txt
echo "== DONE" >> result.txt
