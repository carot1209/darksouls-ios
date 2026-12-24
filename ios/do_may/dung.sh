#!/bin/bash
# Dựng app dò máy trên macOS có Xcode.
#   dung.sh may       chạy phần đo nền ngay trên máy Mac (lấy mốc so sánh)
#   dung.sh iphone    build/DSDoMay.ipa, chưa ký (Sideloadly/LiveContainer ký khi cài)
#   dung.sh gia_lap   chạy thử app trong iPhone giả lập và in kết quả
set -euo pipefail
cd "$(dirname "$0")"
goc="$(cd ../.. && pwd)"; ra="$goc/build"; mkdir -p "$ra"

app() {  # <sdk> <đích> <thư mục .app>
  local sdk="$1" dich="$2" goi="$3" kit
  kit="$(xcrun --sdk "$sdk" --show-sdk-path)"
  local fx=(); [ "$sdk" = iphoneos ] && [ -d "$kit/System/Library/Frameworks/MetalFX.framework" ] && fx=(-weak_framework MetalFX)
  rm -rf "$goi"; mkdir -p "$goi"
  local chung=(-target "$dich" -isysroot "$kit" -std=c++20 -O2 -g0 -Wall -Wextra)
  # shellcheck disable=SC2046
  xcrun --sdk "$sdk" clang++ "${chung[@]}" $(cat co_nen.txt) -c do_nen.cpp -o "$ra/do_nen.$sdk.o"
  xcrun --sdk "$sdk" clang++ "${chung[@]}" -fobjc-arc -c main.mm -o "$ra/main.$sdk.o"
  xcrun --sdk "$sdk" clang++ -target "$dich" -isysroot "$kit" "$ra/do_nen.$sdk.o" "$ra/main.$sdk.o" -o "$goi/DSDoMay" \
    -framework UIKit -framework Foundation -framework Metal -framework QuartzCore -framework CoreGraphics -lcompression -lobjc \
    ${fx[@]+"${fx[@]}"}
  cp Info.plist "$goi/"
  if [ "$sdk" = iphonesimulator ]; then plutil -replace CFBundleSupportedPlatforms -json '["iPhoneSimulator"]' "$goi/Info.plist"; fi
  if xcrun otool -L "$goi/DSDoMay" | tail -n +2 | grep -vE "/usr/lib/|/System/Library/"; then
    echo "LỖI: app dùng thư viện ngoài hệ thống" >&2; exit 1
  fi
}

case "${1:-iphone}" in
  may)
    # shellcheck disable=SC2046
    xcrun clang++ -std=c++20 -O2 $(cat co_nen.txt) do_nen.cpp thu_nen.cpp -o "$ra/thu_nen"
    sysctl -n machdep.cpu.brand_string; "$ra/thu_nen";;
  iphone)
    app iphoneos arm64-apple-ios15.0 "$ra/ipa/Payload/DSDoMay.app"
    codesign -s - --force "$ra/ipa/Payload/DSDoMay.app"
    rm -f "$ra/DSDoMay.ipa"; (cd "$ra/ipa" && zip -qry "$ra/DSDoMay.ipa" Payload)
    ls -la "$ra/DSDoMay.ipa";;
  gia_lap)
    app iphonesimulator arm64-apple-ios15.0-simulator "$ra/gia_lap/DSDoMay.app"
    codesign -s - --force "$ra/gia_lap/DSDoMay.app"
    may="$(xcrun simctl list devices available -j | python3 -c "
import json, sys
d = [x['udid'] for r, l in json.load(sys.stdin)['devices'].items() if 'iOS' in r for x in l if 'iPhone' in x['name']]
print(d[-1]) if d else sys.exit('Không có iPhone giả lập')")"
    xcrun simctl boot "$may" || true
    xcrun simctl bootstatus "$may" -b
    xcrun simctl install "$may" "$ra/gia_lap/DSDoMay.app"
    kq="$(xcrun simctl get_app_container "$may" local.dsport.domay data)/Documents/do_may.txt"
    # App sập thì lần mở sau bỏ qua bước gây sập, như trên máy thật. Mở lại vài lần cho tới khi đo hết.
    sap=0
    for lan in 1 2 3 4; do
      echo "=== lần mở $lan"; xcrun simctl launch "$may" local.dsport.domay
      for _ in $(seq 40); do
        sleep 3
        grep -q "== XONG" "$kq" 2>/dev/null && break 2
        pgrep -x DSDoMay > /dev/null || break
      done
      sap=$((sap + 1)); echo "--- app dừng, các dòng cuối:"; tail -4 "$kq" || true
      sleep 5; f="$(ls -t ~/Library/Logs/DiagnosticReports/DSDoMay*.ips 2>/dev/null | head -1 || true)"
      [ -n "$f" ] && python3 - "$f" <<'PY'
import json, sys
d = json.loads(open(sys.argv[1]).read().split("\n", 1)[1])
print("lý do:", json.dumps({k: d.get(k) for k in ("exception", "termination", "asi")}, ensure_ascii=False))
for t in d["threads"]:
    if t.get("triggered"):
        for fr in t["frames"][:14]: print("  ", d["usedImages"][fr["imageIndex"]].get("name"), fr.get("symbol"))
PY
      xcrun simctl terminate "$may" local.dsport.domay 2>/dev/null || true
    done
    xcrun simctl io "$may" screenshot "$ra/gia_lap.png" || true
    cat "$kq"; echo "Số lần app dừng giữa chừng: $sap"
    grep -q "== XONG" "$kq";;
  *) echo "không hiểu: $1" >&2; exit 2;;
esac
