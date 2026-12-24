#!/usr/bin/env bash
# Runs the installed app on the attached device and saves screenshots plus the log to ./device
set -u
adb() { timeout 60 adb "$@"; } # a frozen emulator must not hang the run
P=in.co.thevibecoder.crumblecup; mkdir -p device
timeout 300 adb install -r app/build/app/outputs/flutter-apk/app-release.apk || exit 1
adb shell wm size 540x1200; adb shell wm density 210 # the emulator draws in software and froze at full size
read -r W H < <(adb shell wm size | tail -1 | sed 's/.*: //; s/x/ /')
shot() { adb exec-out screencap -p > "device/$1.png"; }
tap() { adb shell input tap $((W * $1 / 1000)) $((H * $2 / 1000)); sleep "${3:-2}"; }
adb shell am start -W -a android.settings.SETTINGS; sleep 12; shot 0-settings; free -m # the control: is the emulator well without the game?
adb logcat -c
timeout 600 adb logcat > device/log.txt & LOG=$!
adb shell am start -W -n $P/.MainActivity; for t in 3 6 12; do sleep $t; free -m | sed -n 2p; adb shell cat /proc/meminfo | head -3; adb shell uptime; done; shot 1-home
tap 500 470 3; shot 2-play
for i in $(seq 8); do adb shell input swipe $((W / 5)) $((H * 9 / 10)) $((W * 4 / 5)) $((H * 9 / 10)) 500; adb shell input swipe $((W * 4 / 5)) $((H * 9 / 10)) $((W / 5)) $((H * 9 / 10)) 500; done; shot 3-play
adb shell input keyevent 4; sleep 2; shot 4-back
adb shell input keyevent 3; sleep 2; adb shell am start -W -n $P/.MainActivity; sleep 3; shot 5-return
sleep 1; adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity; sleep 15; shot 6-restart
tap 500 470 14; shot 7-over
adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > device/ui.xml
adb shell dumpsys gfxinfo $P | grep -E 'Total frames|Janky|percentile' > device/frames.txt
kill $LOG
grep -E 'FATAL EXCEPTION|E/flutter|E flutter' device/log.txt && exit 1
adb shell pidof $P
