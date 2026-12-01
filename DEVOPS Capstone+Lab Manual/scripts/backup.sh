#!/bin/bash
# manual database backup (the CronJob does the same every night)
# usage: ./scripts/backup.sh  -> creates backups/bookshelf-<date>.sql on your machine
set -e
NS=bookshelf
mkdir -p backups
FILE=backups/bookshelf-$(date +%Y%m%d-%H%M%S).sql

POD=$(kubectl -n $NS get pod -l app=postgres -o jsonpath='{.items[0].metadata.name}')
kubectl -n $NS exec $POD -- sh -c 'pg_dump -U $POSTGRES_USER $POSTGRES_DB' > $FILE

echo "backup written to $FILE ($(wc -c < $FILE) bytes)"
