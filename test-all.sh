#!/bin/bash
BASE_URL="$1"
if [ -z "$BASE_URL" ]; then
  echo "Usage: ./test-all.sh http://<EC2-PUBLIC-IP>"
  exit 1
fi
PATHS=(patients doctors appointments billing pharmacy labs rooms staff inventory ambulances)
for p in "${PATHS[@]}"; do
  echo "=== GET $BASE_URL/$p ==="
  curl -s "$BASE_URL/$p"
  echo ""
done
