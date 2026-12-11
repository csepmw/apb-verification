#!/usr/bin/env bash
# Run the same compiled testbench across many seeds and summarize.
# Usage: scripts/regress.sh <compiled.vvp> <num_seeds> <txns_per_seed>

set -u

SIM=${1:?usage: regress.sh <compiled.vvp> <num_seeds> <txns_per_seed>}
NUM_SEEDS=${2:-20}
TXNS=${3:-500}
LOGDIR=build/regress_logs

mkdir -p "$LOGDIR"
pass=0
fail=0
failed_seeds=()

for seed in $(seq 1 "$NUM_SEEDS"); do
  log="$LOGDIR/seed_${seed}.log"
  vvp -n "$SIM" +seed="$seed" +num_txn="$TXNS" > "$log" 2>&1
  if grep -q "TEST PASSED" "$log"; then
    pass=$((pass + 1))
    printf "  seed %-4s PASS\n" "$seed"
  else
    fail=$((fail + 1))
    failed_seeds+=("$seed")
    printf "  seed %-4s FAIL   (log: %s)\n" "$seed" "$log"
  fi
done

echo "--------------------------------------------"
echo "  Regression: $pass passed, $fail failed  ($NUM_SEEDS seeds x $TXNS txns)"
if [ "$fail" -ne 0 ]; then
  echo "  Replay the first failure with:  vvp -n $SIM +seed=${failed_seeds[0]} +num_txn=$TXNS +waves"
  exit 1
fi
