#!/bin/bash
# generates load inside the cluster so the HPA scales up.
# watch it with:  kubectl -n bookshelf get hpa -w
kubectl -n bookshelf run load-gen --rm -it --image=busybox:1.36 --restart=Never \
  --overrides='{"spec":{"containers":[{"name":"load-gen","image":"busybox:1.36","stdin":true,"tty":true,"command":["sh","-c","while true; do wget -q -O- http://bookshelf/api/books > /dev/null; done"],"resources":{"requests":{"cpu":"50m","memory":"32Mi"},"limits":{"cpu":"200m","memory":"64Mi"}}}]}}'
