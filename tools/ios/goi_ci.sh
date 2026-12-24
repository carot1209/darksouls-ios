#!/bin/bash
# Gọi một workflow trên mọi loại máy Mac miễn phí của GitHub, giữ máy nào chạy trước, huỷ phần còn lại,
# rồi chờ xong và in kết quả. Cần gh đã đăng nhập.
#   goi_ci.sh <workflow.yml> [tham số -f ...]
set -uo pipefail
wf="$1"; shift; R="${KHO:-carot1209/darksouls-ios}"
moc="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
for m in macos-15 macos-26 macos-14 macos-15-intel; do gh workflow run "$wf" -R "$R" -f may="$m" "$@" > /dev/null || echo "không gọi được $m"; done
ds() { gh run list -R "$R" --workflow "$wf" --created ">=$moc" --json databaseId,status,displayTitle --jq '.[]|[.databaseId,.status,.displayTitle]|@tsv' | tr -d '\r'; }
chon=""
for _ in $(seq 240); do
  sleep 15
  # Máy Intel chậm hơn: chỉ lấy khi chưa có máy Apple nào chạy.
  chon="$(ds | awk -F'\t' '$2=="in_progress"||$2=="completed"{print ($3~/intel/?1:0) "\t" $1}' | sort | head -1 | cut -f2)"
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
