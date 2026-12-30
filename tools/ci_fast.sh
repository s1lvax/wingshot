#!/usr/bin/env bash
# Fast parallel headless test runner for WINGSHOT.
# Usage: bash tools/ci_fast.sh [-j JOBS] [suite1.gd suite2.gd ...]
# Each suite runs in its own isolated temp XDG_DATA_HOME so live user data never pollutes assertions.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

JOBS=4
while [[ $# -gt 0 ]]; do
  case "$1" in
    -j)
      JOBS="$2"
      shift 2
      ;;
    -j*)
      JOBS="${1#-j}"
      shift
      ;;
    --)
      shift
      break
      ;;
    *)
      break
      ;;
  esac
done

SEQ_SUITES=()
PAR_SUITES=()

if [[ $# -gt 0 ]]; then
  for s in "$@"; do
    s="${s#tests/}"
    if [[ "$s" == "test_holds.gd" || "$s" == "test_movement_anims.gd" ]]; then
      SEQ_SUITES+=("$s")
    else
      PAR_SUITES+=("$s")
    fi
  done
else
  for f in tests/test_*.gd; do
    s="$(basename "$f")"
    case "$s" in
      test_menu_stages.gd) continue ;;
      test_holds.gd|test_movement_anims.gd) SEQ_SUITES+=("$s") ;;
      *) PAR_SUITES+=("$s") ;;
    esac
  done
fi

OUT_DIR="$(mktemp -d)"
trap 'rm -rf "$OUT_DIR"' EXIT

run_one() {
  local suite="$1"
  local xdg="$OUT_DIR/xdg_${suite%.gd}"
  local log="$OUT_DIR/${suite%.gd}.log"
  local res="$OUT_DIR/${suite%.gd}.res"
  mkdir -p "$xdg"
  local t0 t1 code=0
  t0=$(date +%s%3N)
  XDG_DATA_HOME="$xdg" bash tests/run.sh --only "$suite" >"$log" 2>&1 || code=$?
  t1=$(date +%s%3N)
  local ms=$((t1 - t0))
  local summary
  summary="$(grep -E '^[0-9]+ passed' "$log" | tail -n 1 || true)"
  echo "${code}|${ms}|${summary}" >"$res"
}

export -f run_one
export OUT_DIR

if [[ ${#PAR_SUITES[@]} -gt 0 ]]; then
  running=0
  pids=()
  for suite in "${PAR_SUITES[@]}"; do
    run_one "$suite" &
    pids+=($!)
    running=$((running + 1))
    if [[ $running -ge $JOBS ]]; then
      wait "${pids[0]}" || true
      pids=("${pids[@]:1}")
      running=$((running - 1))
    fi
  done
  for pid in "${pids[@]}"; do
    wait "$pid" || true
  done
fi

for suite in "${SEQ_SUITES[@]}"; do
  run_one "$suite"
done

failed=0
total=0
printf "\n%-26s %-6s %8s  %s\n" "SUITE" "STATUS" "TIME" "SUMMARY"
printf "%-26s %-6s %8s  %s\n" "-----" "------" "----" "-------"
for suite in "${PAR_SUITES[@]}" "${SEQ_SUITES[@]}"; do
  res="$OUT_DIR/${suite%.gd}.res"
  log="$OUT_DIR/${suite%.gd}.log"
  IFS='|' read -r code ms summary <"$res"
  total=$((total + 1))
  if [[ "$code" -eq 0 ]]; then
    printf "%-26s %-6s %7.1fs  %s\n" "$suite" "PASS" "$(awk "BEGIN{print $ms/1000}")" "${summary:-ok}"
  else
    printf "%-26s %-6s %7.1fs  %s\n" "$suite" "FAIL" "$(awk "BEGIN{print $ms/1000}")" "${summary:-exit $code}"
    echo "--- $suite tail ---"
    tail -n 30 "$log"
    failed=$((failed + 1))
  fi
done

printf "\nTotal: %d suites, %d failed\n" "$total" "$failed"
[[ $failed -eq 0 ]]
