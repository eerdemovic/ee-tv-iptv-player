#!/bin/bash
# CI: öykünücü açıkken çalışır. Test + ekran görüntüleri + günlükte hesap bilgisi denetimi
set -x
node tests/android/yayin.js > yayin.log 2>&1 & Y=$!
for i in $(seq 90); do grep -q "hazır" yayin.log && break; sleep 1; done
adb shell mkdir -p /sdcard/Download/eetest; adb logcat -c; adb shell dumpsys webviewupdate | grep -i "current webview" || true
gradle connectedDebugAndroidTest --no-daemon --console=plain > gr.log 2>&1; r=$?
adb logcat -d > tam.log; grep "EETEST" tam.log | cut -c1-900
grep -E "TvTest|FAILED|Tests |BUILD|AssertionError|expected" gr.log | head -40
if [ $r != 0 ]; then echo "--- neden ---"; grep -E "TANI|RenderProcessGone|Renderer process|chromium.*(ERROR|FATAL)|Fatal signal|F DEBUG|lowmemorykiller|am_kill|has died|ANR in|MainActivity|Force finishing" tam.log | sed 's/gizli/***/g' | cut -c1-260 | tail -80; fi
mkdir -p ekran && adb pull /sdcard/Download/eetest/. ekran/ || true
if grep -v EETEST tam.log | grep -qi "gizli"; then echo "HATA: günlükte hesap bilgisi var"; grep -v EETEST tam.log | grep -i gizli | sed 's/gizli/***/g' | cut -c1-200 | head -5; r=1; fi
tail -40 yayin.log; kill $Y; exit $r
