#!/bin/bash
# Blue-green deploy step 1:
# put the new image on the IDLE colour and wait till its pods are ready.
# Live traffic is not touched here. Use switch.sh to move traffic.
#
# usage: ./scripts/deploy.sh yourdockerhubuser/bookshelf:v2
set -e

IMAGE=$1
NS=bookshelf

if [ -z "$IMAGE" ]; then
  echo "usage: $0 <image:tag>"
  exit 1
fi

ACTIVE=$(kubectl -n $NS get svc bookshelf -o jsonpath='{.spec.selector.version}')
if [ "$ACTIVE" = "blue" ]; then IDLE=green; else IDLE=blue; fi

echo "live colour : $ACTIVE"
echo "deploying   : $IMAGE  ->  $IDLE"

kubectl -n $NS set image deployment/bookshelf-$IDLE bookshelf=$IMAGE
kubectl -n $NS set env deployment/bookshelf-$IDLE APP_VERSION=${IMAGE##*:}
kubectl -n $NS annotate deployment/bookshelf-$IDLE kubernetes.io/change-cause="deploy $IMAGE" --overwrite

if ! kubectl -n $NS rollout status deployment/bookshelf-$IDLE --timeout=180s; then
  echo "rollout of $IDLE failed, undoing it. live traffic still on $ACTIVE"
  kubectl -n $NS rollout undo deployment/bookshelf-$IDLE
  exit 1
fi

# make sure the preview service points at the colour we just deployed
kubectl -n $NS patch svc bookshelf-preview -p "{\"spec\":{\"selector\":{\"app\":\"bookshelf\",\"version\":\"$IDLE\"}}}"

echo "$IDLE is ready. test it on the preview service (nodePort 30081) before switching."
