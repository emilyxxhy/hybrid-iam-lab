#!/usr/bin/env bash
# Proves the app server's firewall works: opens two test ports on the server,
# then checks from the jump VM that only SSH gets in.
# Usage: SSH_KEY=~/.ssh/your_key ./ports.sh <server address>
# Needs a "jump" entry in ~/.ssh/config. The test ports close after 60 seconds.
set -euo pipefail

ip=${1:?Usage: ports.sh <server address>}
jump=${JUMP:-jump}
user=${SSH_USER:-emily}
failed=0

connects() { # connects <port>: can the jump VM reach this port?
  # shellcheck disable=SC2029  # filled in on this side on purpose
  ssh "$jump" "timeout 4 bash -c '</dev/tcp/$ip/$1'" 2>/dev/null
}

# Make sure jump itself answers, or every port would look "blocked"
ssh "$jump" true

# 8080 is a container port, 8081 a normal one. Both are open to everyone.
# The server first checks that they answer locally, so "blocked" below
# means the firewall did it and not that nothing was listening.
ssh -J "$jump" ${SSH_KEY:+-i "$SSH_KEY"} "$user@$ip" "bash -s $ip" <<'REMOTE'
set -euo pipefail
sudo docker rm -f porttest >/dev/null 2>&1 || true
sudo docker run -d --rm --init --quiet --name porttest -p 0.0.0.0:8080:80 busybox timeout 60 httpd -f >/dev/null
cd "$(mktemp -d)"
nohup timeout 60 python3 -m http.server 8081 --bind 0.0.0.0 >/dev/null 2>&1 &
for port in 8080 8081; do
  for _ in $(seq 10); do
    timeout 2 bash -c "</dev/tcp/$1/$port" 2>/dev/null && continue 2
    sleep 1
  done
  echo "Test port $port never opened on the server" >&2
  exit 1
done
REMOTE

if connects 22; then echo "PASS  22 (SSH) reachable"; else echo "FAIL  22 (SSH) blocked"; failed=1; fi
for port in 8080 8081; do
  if connects "$port"; then echo "FAIL  $port reachable"; failed=1; else echo "PASS  $port blocked"; fi
done
exit "$failed"
