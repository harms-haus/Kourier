#!/bin/bash
# Pictures with round corners, drawn by OpenGL, at each scale and while the window changes screens.
cd "$(dirname "$0")"
failed=0
for scales in "1 1.25" "1.5 2" "1.75 1.25" "2 1"; do
    ./run.sh "$scales" /usr/lib/qt6/bin/qmltestrunner -input "$PWD/tst_scale.qml" | grep -E '^(PASS|FAIL|Totals|   )|scales|rror' || true
    [[ ${PIPESTATUS[0]} == 0 ]] || failed=1
done
exit $failed
