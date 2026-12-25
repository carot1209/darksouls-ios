#!/bin/bash
# Dựng và chạy phép thử nút màn hình trong máy giả lập iPhone 11 Pro Max (macOS có Xcode). Hình và kết quả: build/thu_nut/ra
set -euo pipefail
d="$(cd "$(dirname "$0")" && pwd)"; w="$d/../../build/thu_nut"; app="$w/ThuNut.app"; id=local.dsport.thunut
rm -rf "$w"; mkdir -p "$app" "$w/ra"
xcrun --sdk iphonesimulator clang++ -target arm64-apple-ios15.0-simulator -std=c++20 -fobjc-arc -O1 -Wall "$d/main.mm" \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework CoreHaptics -framework GameController -framework QuartzCore -o "$app/ThuNut"
cp "$d/../vo/Info.plist" "$app/"
for k in "CFBundleExecutable ThuNut" "CFBundleIdentifier $id" "CFBundleSupportedPlatforms:0 iPhoneSimulator"; do
  /usr/libexec/PlistBuddy -c "Set :$k" "$app/Info.plist"; done
rt="$(xcrun simctl list runtimes | awk '/^iOS/{r=$NF} END{print r}')"
may="$(xcrun simctl create thu com.apple.CoreSimulator.SimDeviceType.iPhone-11-Pro-Max "$rt")"; echo "$rt"
xcrun simctl boot "$may"; xcrun simctl bootstatus "$may" > /dev/null; xcrun simctl install "$may" "$app"
xcrun simctl launch "$may" "$id"; docs="$(xcrun simctl get_app_container "$may" "$id" data)/Documents"
for _ in $(seq 60); do sleep 1; grep -qE "^(XONG|HONG)" "$docs/ket_qua.txt" 2>/dev/null && break; done
cp "$docs"/* "$w/ra/"; cat "$w/ra/ket_qua.txt"; grep -q ^XONG "$w/ra/ket_qua.txt"
