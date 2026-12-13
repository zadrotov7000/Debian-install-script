#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
bash "$ROOT/install.sh" --check
source "$ROOT/lib/common.sh"
source "$ROOT/lib/system.sh"
choose 13 0 Test 'menu' < <(printf '1 5 10 5\n')
[[ "${pick[*]}" == '1 5 10' ]]
choose 13 0 Test 'menu' < <(printf 'bad\n0 3\n13 2\n')
[[ "${pick[*]}" == '2 13' ]]
choose 5 1 Test 'menu' < <(printf '1 2\n4\n')
[[ "${pick[*]}" == '4' ]]
for record in '2 1024 4' '4 2048 4' '8 4096 4' '16 4096 4' '32 8192 2'; do
 read -r RAM expected_z expected_s <<< "$record"
 swap_sizes
 [[ "$Z" == "$expected_z" && "$S" == "$expected_s" ]]
done
echo 'Menu and swap smoke tests passed.'
