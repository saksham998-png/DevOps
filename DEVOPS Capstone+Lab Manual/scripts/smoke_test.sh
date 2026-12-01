#!/bin/bash
# quick checks after a deploy. exits with 1 if anything fails.
# usage: ./scripts/smoke_test.sh http://<minikube-ip>:30081
URL=${1:-http://localhost:5000}
FAIL=0

check() {
  CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "$URL$1")
  if [ "$CODE" = "$2" ]; then
    echo "PASS  $1  ($CODE)"
  else
    echo "FAIL  $1  expected $2 got $CODE"
    FAIL=1
  fi
}

echo "smoke testing $URL"
check /health 200
check /ready 200
check /version 200
check /api/books 200
check /api/books/999999 404
check /metrics 200

if [ $FAIL -ne 0 ]; then
  echo "smoke test FAILED"
  exit 1
fi
echo "smoke test passed"
