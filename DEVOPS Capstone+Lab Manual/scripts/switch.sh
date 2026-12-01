#!/bin/bash
# Blue-green deploy step 2: move live traffic to the other colour.
# The old colour keeps running so we can switch back in seconds.
#
# usage: ./scripts/switch.sh            (switch to the idle colour)
#        ./scripts/switch.sh blue       (switch to a given colour)
set -e
NS=bookshelf

ACTIVE=$(kubectl -n $NS get svc bookshelf -o jsonpath='{.spec.selector.version}')
if [ -n "$1" ]; then
  TARGET=$1
elif [ "$ACTIVE" = "blue" ]; then
  TARGET=green
else
  TARGET=blue
fi

if [ "$TARGET" = "$ACTIVE" ]; then
  echo "traffic is already on $TARGET"
  exit 0
fi

READY=$(kubectl -n $NS get deployment bookshelf-$TARGET -o jsonpath='{.status.readyReplicas}')
if [ -z "$READY" ] || [ "$READY" -lt 1 ]; then
  echo "bookshelf-$TARGET has no ready pods, not switching"
  exit 1
fi

kubectl -n $NS patch svc bookshelf -p "{\"spec\":{\"selector\":{\"app\":\"bookshelf\",\"version\":\"$TARGET\"}}}"
kubectl -n $NS patch svc bookshelf-preview -p "{\"spec\":{\"selector\":{\"app\":\"bookshelf\",\"version\":\"$ACTIVE\"}}}"

# keep a record of switches (used by rollback.sh)
echo "$(date '+%Y-%m-%d %H:%M:%S') $ACTIVE -> $TARGET" >> "$(dirname "$0")/../sample-data/logs/switch-history.log"
echo "live traffic moved: $ACTIVE -> $TARGET"
