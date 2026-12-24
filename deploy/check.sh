#!/bin/bash
# No camera or console account needed; run on the Docker host.
set -euo pipefail
cd "$(dirname "$0")/.."
sudo docker compose ps
expected=$(sudo docker compose config --images)
[[ $(sudo docker inspect -f '{{.Image}}' unifi-protect) = "$(sudo docker image inspect -f '{{.Id}}' "$expected")" ]] || {
  echo "Running container is not using the configured image: $expected" >&2
  exit 1
}
sudo systemctl is-active --quiet unvr.slice
[[ $(sudo docker inspect --format '{{.HostConfig.CgroupParent}}' unifi-protect) = unvr.slice ]]
sudo systemctl is-active --quiet unvr-ingress.service
sudo nft list table inet unvr_ingress | grep -q 'socket cgroupv2.*unvr.slice'
sudo systemctl show unvr.slice -p IPAddressDeny --value | grep -Eq '(^| )(any|0[.]0[.]0[.]0/0)( |$)'
sudo test -s /etc/systemd/system/unvr.slice.d/lan.conf
sudo docker exec -e EXPECTED_IMAGE="$expected" unifi-protect bash -ec '
  head -1 /usr/lib/version
  dpkg-query -W unifi-core unifi-protect unifi-user-assets ds msr postgresql-14
  if [[ $EXPECTED_IMAGE == local/unifi-protect:6.1.7-7.4.119 ]]; then
    grep -q "^UNVR4[.]al324[.]v6[.]1[.]7[.]2e6c319[.]" /usr/lib/version
    test "$(dpkg-query -W -f="\${Version}" unifi-core)" = 6.1.36
    /usr/local/sbin/require-console-data /bin/true
    test ! -e /etc/nginx/conf.d/default.conf
    for svc in uos-agent uos-discovery-client unifi-directory ulp-go; do
      systemctl is-active --quiet "$svc"
    done
  fi
  version=$(dpkg-query -W -f="\${Version}" unifi-protect)
  test "$version" = 7.4.119
  test -z "$(dpkg --audit)"
  getent ahostsv4 UNVR | grep -q "^127\\."
  for svc in unifi-core unifi-protect unifi-user-assets nginx msr ms msp mst ds; do
    printf "%s: " "$svc"
    systemctl is-active "$svc"
  done
  [[ -L /data/postgresql && /data/postgresql -ef /data/local-db ]]
  for port in 5432 5433; do
    dir=$(runuser -u postgres -- psql -p "$port" -Atc "SHOW data_directory")
    echo "PostgreSQL $port: $dir"
    [[ $dir = /data/* ]]
  done
  db_version=$(runuser -u postgres -- psql -X -p 5433 -d unifi-protect -Atc "SELECT version FROM nvrs")
  [[ $db_version = "$version" ]]
  echo "Protect database version: $db_version"
  runuser -u postgres -- psql -X -p 5432 -d unifi-user-assets -Atc "SELECT 1" | grep -qx 1
  mountpoint -q /srv
  test ! -d /srv/postgresql
  video=/srv/unifi-protect/video
  df -hT /srv "$video"
  if [[ ${UNVR_VIDEO_NFS:-0} = 1 ]]; then
    for path in /srv "$video"; do
      findmnt -n -M "$path" -t nfs4 -o OPTIONS | grep -Eq "(^|,)vers=4[.]1(,|$)"
    done
    [[ $(stat -c %d /srv) = "$(stat -c %d "$video")" ]]
    services=(msp msr)
    if [[ $EXPECTED_IMAGE == local/unifi-protect:6.1.7-7.4.119 ]]; then
      services+=(unifi-protect)
    fi
    for svc in "${services[@]}"; do
      pid=$(systemctl show -p MainPID --value "$svc")
      account=$(systemctl show -p User --value "$svc")
      runuser -u "$account" -- grep -qF /usr/local/lib/ubv-nfs.so "/proc/$pid/maps" || {
        echo "$svc: NFS recording compatibility library is missing" >&2
        exit 1
      }
      echo "$svc: NFS recording compatibility library loaded"
    done
    for path in /data/local-db /srv/{ai-feature-console,ds,ms,ulp-go,unifi-core,unifi-protect}; do
      [[ $(findmnt -n -o FSTYPE -T "$path") = ext4 ]]
    done
  fi
  [[ $(df -k --output=size "$video" | tail -1) -gt 104857600 ]]
  if systemctl show-environment | grep -qx "UFP_RECORDING_DISABLED=true"; then
    echo "Recording disabled by Protect" >&2
    exit 1
  fi
  for user in ms unifi-protect; do
    runuser -u "$user" -- bash -ec '\''
      file=$(mktemp /srv/unifi-protect/video/.write-test.XXXXXXXX)
      trap "rm -f $file" EXIT
      echo test > "$file"
      test "$(<"$file")" = test
    '\''
    echo "$user: video write OK"
  done
'
url=${UNVR_URL:-https://127.0.0.1}
page=$(curl -kfSs --max-time 8 "$url/")
# Both initial setup and the configured console may use portal-root.
if [[ $page == *'id="portal-root"'* || $page == *'<title>UniFi OS</title>'* ]]; then
  echo 'HTTPS: UniFi OS portal'
  printf 'RJ45 end0: %s, %s Mb/s\n' "$(</sys/class/net/end0/operstate)" "$(</sys/class/net/end0/speed)"
  # Report the console's own verdict. Deliberately offline consoles still work.
  curl -kfSs --max-time 8 "$url/api/system" | python3 -c 'import json, sys
print("UniFi OS hasInternet:", json.load(sys.stdin).get("hasInternet", "unknown"))' || echo 'Internet status unavailable'
else
  echo 'Unexpected console response' >&2
  exit 1
fi
