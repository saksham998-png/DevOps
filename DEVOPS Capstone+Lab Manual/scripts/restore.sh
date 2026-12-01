#!/bin/bash
# restore the database from a backup file
# usage: ./scripts/restore.sh backups/bookshelf-20261201-101500.sql
set -e
NS=bookshelf
FILE=$1

if [ ! -f "$FILE" ]; then
  echo "usage: $0 <backup.sql>"
  exit 1
fi

POD=$(kubectl -n $NS get pod -l app=postgres -o jsonpath='{.items[0].metadata.name}')

echo "restoring $FILE into $POD ..."
kubectl -n $NS exec -i $POD -- sh -c 'psql -U $POSTGRES_USER -d $POSTGRES_DB -c "DROP SCHEMA public CASCADE; CREATE SCHEMA public;"'
kubectl -n $NS exec -i $POD -- sh -c 'psql -U $POSTGRES_USER -d $POSTGRES_DB' < "$FILE"

# restart app pods so they reconnect cleanly
kubectl -n $NS rollout restart deployment/bookshelf-blue deployment/bookshelf-green
echo "restore done"
