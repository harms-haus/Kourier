#!/bin/bash
# Quits again and again while a pasted picture is being checked, with the real clipboard on the hidden
# KWin. Nothing may crash, take long, or leave a file. Needs GTK 4 for Python and ImageMagick.
#
#   quit.sh [times for the GIF]
set -u
cd "$(dirname "$0")/../.."
if [[ ${1:-} != inside ]]; then
    cargo build --example pasteboard || exit
    LIMIT=400 exec tests/desktop/run.sh 1 bash tests/desktop/quit.sh inside "${1:-40}"
fi
times=$2

dir=$(mktemp -d); trap 'rm -rf "$dir"; kill $(jobs -p) 2> /dev/null' EXIT
private=$XDG_CACHE_HOME/kourier/private/pasted
failed=0

# 64 megapixels each
magick -size 1000x1000 plasma: +noise Gaussian -depth 8 "$dir/tile.ppm"
magick -size 8000x8000 "tile:$dir/tile.ppm" -define webp:lossless=true -define webp:method=0 -quality 0 "$dir/a.webp" &
magick -size 8000x8000 "tile:$dir/tile.ppm" -colorspace Gray -interlace JPEG -quality 70 "$dir/a.jpg" &
magick -size 8000x8000 "tile:$dir/tile.ppm" -colorspace Gray -define png:compression-level=1 "$dir/a.png" &
# Kourier's own check of a GIF takes a moment, so Qt would start on it while it is being taken down.
magick "$dir/tile.ppm" -resize 2900x2900 -colors 200 "$dir/a.gif" &
wait

# quits NAME FORMAT FILE TIMES LAST_MS MOST_MS   Quits between 0 and LAST_MS after the paste.
# With CPU=1 the window has to share one processor with busy programs.
quits() {
    local name=$1 format=$2 file=$3 times=$4 last=$5 most=$6 line crashed=0 left=0 late=0 slowest=0 gave_up=0
    coproc SOURCE { GDK_BACKEND=wayland exec python3 tests/desktop/paste-source.py "$format=$file" 2> /dev/null; }
    local pid=$SOURCE_PID
    read -rt 20 line <&"${SOURCE[0]}" || { echo "FAILED $name: no clipboard"; failed=1; return; }
    for ((i = 0; i < times; i++)); do
        ${CPU:+taskset -c 0} timeout -k 1 60 target/debug/examples/pasteboard quit $((i * last / times)) > "$dir/out" 2>&1 &
        local window=$! start end took
        until grep -q QUITS "$dir/out" || ! kill -0 $window 2> /dev/null; do sleep 0.01; done
        start=$(date +%s%3N); wait $window; local status=$?; end=$(date +%s%3N)
        took=$((end - start)); ((took > slowest)) && slowest=$took
        ((status != 0)) && ((crashed++))
        ((took > most)) && ((late++))
        grep -q QUITS "$dir/out" || { echo "FAILED $name: no paste: $(head -2 "$dir/out")"; failed=1; }
        grep -q "still being checked" "$dir/out" && ((gave_up++))
        [[ -n $(ls -A "$private" 2> /dev/null) ]] && { ((left++)); rm -rf "$private"; }
    done
    kill "$pid"; wait "$pid" 2> /dev/null
    local result=ok
    ((crashed + late + left > 0)) && result=FAILED
    [[ -n ${CPU:-} ]] && ((gave_up == 0)) && result="FAILED (never reached the limit)"
    [[ $result == ok ]] || failed=1
    echo "$result $name: $times times, $crashed crashed, $left left a file, $late late, $gave_up at the limit, slowest $slowest ms"
}

quits "GIF" image/gif "$dir/a.gif" "$times" 60 4000
quits "JPEG" image/jpeg "$dir/a.jpg" 10 200 4000
quits "PNG" image/png "$dir/a.png" 10 200 4000
quits "WebP" image/webp "$dir/a.webp" 10 200 4000
# The decoder gets too little time to end before the limit.
for _ in {1..9}; do timeout 60 taskset -c 0 bash -c 'while :; do :; done' & done
CPU=1 quits "a check that does not end" image/webp "$dir/a.webp" 6 200 15000
exit $failed
