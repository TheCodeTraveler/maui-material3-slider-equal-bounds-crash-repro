#!/usr/bin/env bash
# Runs every case on the booted emulator and checks the logcat
# With UseMaterial3 the bug cases must crash in Google's slider; everything else must stay up
set -u -o pipefail

material3="${1:?usage: run-android.sh <true|false> [apk]}"
apk="${2:-$(find bin/Release -name '*-Signed.apk' | head -1)}"
package="com.example.material3sliderrepro"
results="results/material3-$material3"
mkdir -p "$results"

[ -n "$apk" ] || { echo "No signed APK found."; exit 1; }
timeout_adb() { if command -v timeout > /dev/null; then timeout 300 adb "$@"; else adb "$@"; fi; }
timeout_adb install -r "$apk" || { sleep 10; timeout_adb install -r "$apk"; } || exit 1

adb logcat -G 16M
{ echo "API $(adb shell getprop ro.build.version.sdk | tr -d '\r')"; adb shell getprop ro.build.fingerprint | tr -d '\r'; } | tee "$results/device.txt"

failed=0
for case in loading-duration equal-bounds minimum-above-maximum loaded-duration valid-bounds; do
    expected="running"
    case "$material3 $case" in
        "true loading-duration" | "true equal-bounds" | "true minimum-above-maximum") expected="crash" ;;
    esac

    log="$results/$case.log"
    adb shell am force-stop "$package"
    adb logcat -c
    # Streamed to the file, because a dump of the whole buffer can be cut off on a busy emulator
    adb logcat -v threadtime > "$log" &
    logcat=$!
    adb shell am start -W -n "$package/.MainActivity" -e case "$case" > /dev/null

    for _ in $(seq 1 60); do
        sleep 2
        grep -aqE "E AndroidRuntime: +Process: $package," "$log" && break
        grep -aq "SLIDERREPRO case=$case ALIVE" "$log" && break
    done
    sleep 3
    adb exec-out screencap -p > "$results/$case.png"
    # A crashed process stays alive for a moment while Android records the crash
    for _ in $(seq 1 15); do
        pid=$(adb shell pidof "$package" | tr -d '\r')
        { [ -z "$pid" ] || grep -aq "SLIDERREPRO case=$case ALIVE" "$log"; } && break
        sleep 2
    done
    kill "$logcat" 2> /dev/null
    wait "$logcat" 2> /dev/null

    echo "--- UseMaterial3=$material3 case=$case (expected: $expected)"
    grep -a "SLIDERREPRO" "$log" | sed 's/.*SLIDERREPRO: //'
    grep -a "E AndroidRuntime" "$log" | head -40

    crash=$(grep -a "E AndroidRuntime" "$log")
    if grep -q "Process: $package," <<< "$crash" &&
        grep -q "java.lang.IllegalStateException: valueFrom" <<< "$crash" &&
        grep -q "com.google.android.material.slider.BaseSlider" <<< "$crash" &&
        ! grep -aq "SLIDERREPRO case=$case ALIVE" "$log" && [ -z "$pid" ]; then
        actual="crash"
    elif grep -aq "SLIDERREPRO case=$case ALIVE" "$log" && [ -z "$crash" ] && [ -n "$pid" ]; then
        actual="running"
    else
        actual="unknown"
    fi

    echo "RESULT UseMaterial3=$material3 case=$case expected=$expected actual=$actual pid=${pid:-none}" | tee -a "$results/results.txt"
    [ "$actual" = "$expected" ] || failed=1
done

adb shell am force-stop "$package"
exit "$failed"
