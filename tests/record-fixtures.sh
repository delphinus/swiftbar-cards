#!/bin/bash
# tests/smoke.sh が使う、weather の取りに行くデータ (tests/fixtures/http) を録り直す。
#
#   tests/record-fixtures.sh
#
# smoke.sh を実際に取りに行く形で流し、取れたものを tests/fixtures/http に書き出す
# (Sources/weather/JMAClient.swift の HTTPFixtures)。録った時刻を tests/fixtures/now に
# 書き、試験ではそれを「今」にする。地点や試験を足して、録ったものに無いデータを
# 取るようになったら流し直す。

set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
fixtures=$repo/tests/fixtures
rm -rf "$fixtures/http"
mkdir -p "$fixtures/http"
date +%s >"$fixtures/now"
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
SWIFTBAR_CARDS_HTTP_RECORD=$fixtures/http "$repo/tests/smoke.sh" "$out"
du -sh "$fixtures/http"
