#!/bin/bash
# Gọi một workflow nhiều lượt trên máy Mac miễn phí (chip Apple) của GitHub, giữ lượt nào chạy trước, huỷ phần còn lại,
# rồi chờ xong và in kết quả. Cần gh đã đăng nhập. Máy Intel kẹt ở brew hơn 10 phút, macos-14 bị huỷ ngay: không gọi.
#   goi_ci.sh <workflow.yml> [tham số -f ...]
# MAY: các lượt cần gọi (gói miễn phí chạy cùng lúc 5 máy Mac). MOC: tính cả lượt đã gọi từ giờ này (UTC, dạng 2026-12-24T17:55:00Z).
set -uo pipefail
wf="$1"; shift; R="${KHO:-carot1209/darksouls-ios}"
moc="${MOC:-$(date -u -d '-20 seconds' +%Y-%m-%dT%H:%M:%SZ)}"  # lùi 20 giây: đồng hồ máy này có thể nhanh hơn GitHub
for m in ${MAY-macos-15 macos-26 macos-15 macos-26 macos-15}; do gh workflow run "$wf" -R "$R" -f may="$m" "$@" > /dev/null || echo "không gọi được $m"; done
ds() { gh run list -R "$R" --workflow "$wf" --created ">=$moc" --json databaseId,status,conclusion,displayTitle --jq '.[]|select(.conclusion!="cancelled")|[.databaseId,.status,.displayTitle]|@tsv' | tr -d '\r'; }
chon=""
for _ in $(seq 240); do
  sleep 15
  chon="$(ds | awk -F'\t' '($2=="in_progress"||$2=="completed") && $3!~/intel/{print $1}' | sort | head -1)"
  [ -n "$chon" ] && [ "$(gh api "repos/$R/actions/runs/$chon/jobs" --jq '.jobs[0].runner_name // ""' | tr -d '\r')" != "" ] && break
  chon=""
done
[ -n "$chon" ] || { echo "Không máy nào nhận việc"; ds; exit 1; }
ds | awk -F'\t' -v c="$chon" '{print ($1==c?"giữ  ":"huỷ  ") $3}'
for r in $(ds | cut -f1); do [ "$r" = "$chon" ] || gh run cancel "$r" -R "$R" > /dev/null 2>&1; done
gh run watch "$chon" -R "$R" --exit-status --interval 20 > /dev/null 2>&1; ma=$?
echo "run $chon, mã $ma"
gh run view "$chon" -R "$R" --log 2>/dev/null | cut -f2- | sed -E 's/[0-9]{4}-[0-9T:.\-]+Z //' | grep -vE "^(Set up job|Post|Complete)" | tail -"${DONG:-90}" | cut -c1-260
exit $ma
