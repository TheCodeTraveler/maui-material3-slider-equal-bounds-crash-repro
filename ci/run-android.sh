#!/usr/bin/env bash
# Runs every case on the booted emulator and checks the logcat
# bug: UseMaterial3 is on, so the cases without a valid range must crash in Google's slider
# control: UseMaterial3 is off; fix: UseMaterial3 is on, with the suggested fix. Every case must stay up.
set -u -o pipefail

leg="${1:?usage: run-android.sh <bug|control|fix> [apk]}"
apk="${2:-$(find bin/Release -name '*-Signed.apk' | head -1)}"
package="com.example.material3sliderrepro"
results="results/$leg"
mkdir -p "$results"
rm -f "$results"/*

case "$leg" in
    bug) slider="Google.Android.Material.Slider.Slider"; fix="false" ;;
    control) slider="Android.Widget.SeekBar"; fix="false" ;;
    fix) slider="Google.Android.Material.Slider.Slider"; fix="true" ;;
    *) echo "Unknown leg: $leg"; exit 1 ;;
esac

[ -n "$apk" ] || { echo "No signed APK found."; exit 1; }
timeout_adb() { if command -v timeout > /dev/null; then timeout 300 adb "$@"; else adb "$@"; fi; }
timeout_adb install -r "$apk" || { sleep 10; timeout_adb install -r "$apk"; } || exit 1

adb logcat -G 16M
{ echo "API $(adb shell getprop ro.build.version.sdk | tr -d '\r')"; adb shell getprop ro.build.fingerprint | tr -d '\r'; } | tee "$results/device.txt"

failed=0
for case in loading-duration equal-bounds minimum-above-maximum loaded-duration valid-bounds; do
    expected="running"
    case "$leg $case" in
        "bug loading-duration" | "bug equal-bounds" | "bug minimum-above-maximum") expected="crash" ;;
    esac

    log="$results/$case.log"
    adb shell am force-stop "$package"
    adb logcat -c
    # Streamed to the file, because a dump of the whole buffer can be cut off on a busy emulator
    adb logcat -v threadtime > "$log" &
    logcat=$!
    adb shell am start -W -n "$package/.MainActivity" -e case "$case" --ez fix "$fix" > /dev/null

    for _ in $(seq 1 60); do
        sleep 2
        grep -aqE "E AndroidRuntime: +Process: $package," "$log" && break
        grep -aq "SLIDERREPRO case=$case ALIVE" "$log" && break
    done
    sleep 3
    adb exec-out screencap -p > "$results/$case.png"
    pid=$(adb shell pidof "$package" | tr -d '\r')
    kill "$logcat" 2> /dev/null
    wait "$logcat" 2> /dev/null

    # Another app on the emulator can crash too
    crashed_pid=$(grep -aoE "E AndroidRuntime: +Process: $package, PID: [0-9]+" "$log" | head -1 | grep -oE '[0-9]+$')
    crash=""
    [ -z "$crashed_pid" ] || crash=$(grep -aE " $crashed_pid +[0-9]+ E AndroidRuntime" "$log")

    echo "--- $leg, case=$case (expected: $expected)"
    grep -a "SLIDERREPRO" "$log" | sed 's/.*SLIDERREPRO: //'
    [ -z "$crash" ] || head -12 <<< "$crash"

    # A crashed process can stay until its crash dialog is closed, so its pid proves nothing
    if grep -q "java.lang.IllegalStateException: valueFrom" <<< "$crash" &&
        grep -q "com.google.android.material.slider.BaseSlider.validateValues" <<< "$crash" &&
        ! grep -aq "SLIDERREPRO case=$case ALIVE" "$log"; then
        actual="crash"
    elif grep -aq "SLIDERREPRO case=$case ALIVE" "$log" && [ -z "$crash" ] && [ -n "$pid" ]; then
        actual="running"
    else
        actual="unknown"
    fi
    grep -aq "SLIDERREPRO case=$case nativeView=$slider" "$log" || actual="wrong slider"

    echo "RESULT leg=$leg case=$case expected=$expected actual=$actual" | tee -a "$results/results.txt"
    [ "$actual" = "$expected" ] || failed=1
done

adb shell am force-stop "$package"
exit "$failed"
