#!/bin/zsh
set -euo pipefail
cd '/Users/u_mo_c/Documents/taption studio'
set +e
TAPTION_BUILD_LOCK_TIMEOUT=300 TAPTION_DERIVED_DATA_PATH=/tmp/taption-dev010p372-device ios/Scripts/build_xcode27_device.sh 00008112-000964980E45401E > ios/Reports/DEV011P396/device-build314.log 2>&1
build_exit=$?
print "$build_exit" > ios/Reports/DEV011P396/device-build314.exit
exit "$build_exit"
