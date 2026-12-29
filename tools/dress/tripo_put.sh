#!/usr/bin/env bash
# PUT one image to a Tripo upload grant. Usage: tripo_put.sh <file> <grant-uuid> <amz-date> <signature>
# The rest of the grant's URL is the same for every grant of this account and day.
set -euo pipefail
f="$1"; uuid="$2"; date="$3"; sig="$4"
case "$f" in *.png) ct=image/png; ext=png;; *) ct=image/jpeg; ext=jpg;; esac
owner=2816816935558429
day=${date:2:6}
url="https://tripo-data.s3.us-west-2.amazonaws.com/creation/up/img/$owner/$day/$uuid/in.$ext?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIAVPTDAFASOD7P4CHF%2F${date:0:8}%2Fus-west-2%2Fs3%2Faws4_request&X-Amz-Date=$date&X-Amz-Expires=900&X-Amz-SignedHeaders=content-length%3Bcontent-type%3Bhost%3Bif-none-match%3Bx-amz-meta-owner-user-id&x-id=PutObject&X-Amz-Signature=$sig"
code=$(curl --disable -sS -o /dev/null -w '%{http_code}' -X PUT -H "Content-Type: $ct" -H 'If-None-Match: *' -H "X-Amz-Meta-Owner-User-Id: $owner" --data-binary @"$f" "$url")
echo "$(basename "$f") -> $code creation/up/img/$owner/$day/$uuid/in.$ext"
