#!/bin/bash
# Rollback: send traffic back to the previous colour.
# Because the old version is still running this takes a few seconds.
set -e
NS=bookshelf

ACTIVE=$(kubectl -n $NS get svc bookshelf -o jsonpath='{.spec.selector.version}')
if [ "$ACTIVE" = "blue" ]; then PREV=green; else PREV=blue; fi

echo "rolling back: $ACTIVE -> $PREV"
"$(dirname "$0")/switch.sh" $PREV

kubectl -n $NS get deployment bookshelf-$PREV -o jsonpath='{.spec.template.spec.containers[0].image}'
echo
echo "rollback done"
