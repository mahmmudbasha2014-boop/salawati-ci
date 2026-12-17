#!/bin/bash
set +e
PKG=com.dailyaccount.app
APK=/tmp/masrofi-1.7.apk
OUT=ci-masrofi/out
mkdir -p $OUT
LOG=$OUT/result.txt
: > $LOG
say() { echo "$@" >> $LOG; }
dismiss() { # close any "isn't responding" system dialog
  for i in 1 2 3; do
    adb shell uiautomator dump /sdcard/a.xml >/dev/null 2>&1
    if adb exec-out cat /sdcard/a.xml 2>/dev/null | grep -q "isn't responding"; then
      say "dismiss: ANR dialog found, pressing BACK"
      adb shell input keyevent KEYCODE_BACK; sleep 3
      adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1
    else
      return 0
    fi
  done
}
dump() { # dump <name>
  dismiss
  for i in 1 2 3; do
    adb shell uiautomator dump /sdcard/d.xml >/dev/null 2>&1
    adb exec-out cat /sdcard/d.xml > "$OUT/$1.xml" 2>/dev/null
    if [ -s "$OUT/$1.xml" ]; then return 0; fi
    sleep 2
  done
}
pngdims() { python3 -c "import struct,sys;d=open(sys.argv[1],'rb').read(33);print(struct.unpack('>II',d[16:24]))" "$1"; }
texts() { grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -v '^$' | tr '\n' '|'; }

say "== START $(date -u)"
adb wait-for-device
say "wm_size_before: $(adb shell wm size | tr -d '\r')"
adb shell wm density 420 >> $LOG 2>&1
sleep 2
say "wm_size: $(adb shell wm size | tr -d '\r') density: $(adb shell wm density | tr -d '\r')"
say "sdk: $(adb shell getprop ro.build.version.sdk | tr -d '\r') model: $(adb shell getprop ro.product.model | tr -d '\r')"
say "apk_sha: $(sha256sum $APK | cut -c1-64)"
say "apk_size: $(stat -c %s $APK)"
say "install: $(adb install -r $APK 2>&1 | tr -d '\r')"
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
say "version: $(adb shell dumpsys package $PKG | grep -E 'versionName|versionCode' | head -2 | tr -d '\r' | tr '\n' ' ')"

run_mode() { # run_mode <tag> <night yes|no>
  TAG=$1; NIGHT=$2
  say "---- MODE $TAG (night=$NIGHT)"
  adb shell cmd uimode night $NIGHT >> $LOG 2>&1
  adb shell am force-stop $PKG
  sleep 1
  adb shell am start -W -n $PKG/.MainActivity >> $LOG 2>&1
  sleep 12
  dismiss
  adb exec-out screencap -p > $OUT/${TAG}_1_main.png
  say "screen_${TAG}: $(adb shell wm size | tr -d '\r' | tr '\n' ' ') png=$(pngdims $OUT/${TAG}_1_main.png)"
  dump ${TAG}_1_main
  say "main_texts: $(texts ${TAG}_1_main)"
  dismiss
  say "$(python3 ci-masrofi/tap.py $OUT/${TAG}_1_main.xml 'حاسبة')"
  sleep 4
  adb exec-out screencap -p > $OUT/${TAG}_2_calc.png
  dump ${TAG}_2_calc
  say "calc_texts: $(texts ${TAG}_2_calc)"
  say "order_check(dry, no tap):"
  for k in '٧' '٨' '٩' '×' 'C'; do DRY=1 python3 ci-masrofi/tap.py $OUT/${TAG}_2_calc.xml "$k"; done
  for k in '٧' '×' '٨'; do say "$(python3 ci-masrofi/tap.py $OUT/${TAG}_2_calc.xml "$k")"; sleep 1; done
  adb exec-out screencap -p > $OUT/${TAG}_3_expr.png
  dump ${TAG}_3_expr
  say "expr_texts: $(texts ${TAG}_3_expr)"
  say "$(python3 ci-masrofi/tap.py $OUT/${TAG}_3_expr.xml '=')"
  sleep 2
  adb exec-out screencap -p > $OUT/${TAG}_4_result.png
  dump ${TAG}_4_result
  say "result_texts: $(texts ${TAG}_4_result)"
  say "result_has_56: $(grep -c '٥٦' $OUT/${TAG}_4_result.xml)"
}

run_mode dark yes
run_mode light no

say "== DONE $(date -u)"
cat $LOG
