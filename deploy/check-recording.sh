#!/bin/bash
# Read-only: look for recorded video within 30 seconds either side of a UTC time.
set -euo pipefail
point=${1:-$(date -u -d '2 minutes ago' +%FT%TZ)}
sudo docker exec -i unifi-protect bash -euo pipefail -s -- "$point" <<'CHECK'
point=$1
cams=$(runuser -u postgres -- psql -XAt -v ON_ERROR_STOP=1 -p 5433 -d unifi-protect \
  -c 'SELECT host, mac FROM cameras WHERE "isAdopted" ORDER BY host')
[[ -n $cams ]] || { echo 'No adopted cameras.' >&2; exit 1; }
status=0
while IFS='|' read -r host mac; do
  printf '%s at %s (UTC, +/- 30 seconds):\n' "$host" "$point"
  if ! report=$(runuser -u ms -- env LD_LIBRARY_PATH=/usr/local/lib/msr \
      /usr/bin/msr_probe --config /usr/share/msr/msr.json --utc --mac="$mac" --time="$point" 2>&1 </dev/null); then
    echo '  msr_probe failed; check the timestamp and recorder logs.' >&2
    status=1
  elif ! grep -F 'found recording:' <<<"$report"; then
    echo '  No recorded interval found. Check recording mode and try another time.'
    status=1
  fi
done <<<"$cams"
exit "$status"
CHECK
