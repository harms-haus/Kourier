#!/bin/bash
# Pastes with the real Wayland clipboard on the hidden KWin: screenshots, browser pictures, copied files,
# text, and broken or huge pictures, with files made here. Needs GTK 4 for
# Python, ImageMagick, FFmpeg and heif-enc of libheif.
#
#   paste.sh
set -u
cd "$(dirname "$0")/../.."
if [[ ${1:-} != inside ]]; then
    cargo build --example pasteboard || exit
    LIMIT=200 exec tests/desktop/run.sh "${SCALE:-1.25}" bash tests/desktop/paste.sh inside
fi

dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
private=$XDG_CACHE_HOME/kourier/private/pasted
failed=0
uri() { printf 'file://%s\r\n' "$@"; }

# A word that is in the name of every private file here
secret=secret-name

# What the window printed, apart from our own lines, must not name a file.
quiet() { ! grep -v '^qml: RESULT' "$dir/out" | grep -q -e "$secret" -e pasted/; }

# check NAME "how the result must look" FORMAT=FILE...   With STOP=1 the other program does not answer.
# MODE is for paste.qml. MOST_MB is how much memory the window may take.
check() {
    local name=$1 wanted=$2; shift 2
    coproc SOURCE { GDK_BACKEND=wayland exec python3 tests/desktop/paste-source.py "$@" 2> /dev/null; }
    local pid=$SOURCE_PID line result problem=
    read -rt 10 line <&"${SOURCE[0]}" || problem="no clipboard"
    [[ -n ${STOP:-} ]] && kill -STOP "$pid"
    : > "$dir/out"
    timeout 30 target/debug/examples/pasteboard ${MODE:-} > "$dir/out" 2>&1 &
    local reader=$!
    for _ in {1..300}; do grep -q TIME "$dir/out" && break; kill -0 $reader 2> /dev/null || break; sleep 0.1; done
    local window; window=$(pgrep -P $reader)
    local took; took=$(awk '/VmHWM/ {print int($2 / 1024)}' "/proc/$window/status" 2> /dev/null)
    (( ${took:-0} > ${MOST_MB:-700} )) && problem+=" took $took MB"
    if [[ ${MODE:-} == cancel ]]; then
        local before; sleep 0.5; before=$(awk '{print $14 + $15}' "/proc/$window/stat"); sleep 0.3
        (( $(awk '{print $14 + $15}' "/proc/$window/stat") - before > 20 )) && problem+=" still works"
    fi
    result=$(grep -oP 'RESULT \K.*' "$dir/out" | sed 's/<FILE>/file:/g')
    [[ $result =~ ^$wanted$ ]] || problem+=" got: ${result:-$(head -3 "$dir/out")}"
    if [[ $wanted == *pasted* ]]; then
        [[ $(stat -c %a "$private" "$private"/* | xargs) =~ ^700(\ 600)+$ ]] || problem+=" not private"
        [[ -n ${SAME:-} ]] && ! cmp -s "$private"/* "$SAME" && problem+=" changed"
    fi
    wait $reader
    quiet || problem+=" printed a name"
    [[ -n $(ls -A "$private" 2> /dev/null) ]] && problem+=" left a file"
    kill -CONT "$pid" 2> /dev/null; kill "$pid" 2> /dev/null; wait "$pid" 2> /dev/null
    echo "$([[ -z $problem ]] && echo ok || echo FAILED) $name$problem ($(grep -oP 'TIME \K.*' "$dir/out"))"
    [[ -z $problem ]] || failed=1
}

# files NAME MODE "how the result must look" FILE...   Without the clipboard.
files() {
    local name=$1 mode=$2 wanted=$3 result problem=; shift 3
    timeout 30 target/debug/examples/pasteboard "$mode" "$@" > "$dir/out" 2>&1
    result=$(grep -oP 'RESULT \K.*' "$dir/out" | sed 's/<FILE>/file:/g')
    [[ $result =~ ^$wanted$ ]] || problem+=" got: $result"
    quiet || problem+=" printed a name"
    [[ -n ${WARNS:-} ]] && ! grep -q "$WARNS" "$dir/out" && problem+=" lost the warning"
    echo "$([[ -z $problem ]] && echo ok || echo FAILED) $name$problem"
    [[ -z $problem ]] || failed=1
}

magick -size 640x480 plasma: "$dir/shot.png"
magick "$dir/shot.png" "$dir/shot.jpg"
magick "$dir/shot.png" "$dir/shot.bmp"
magick "$dir/shot.png" "$dir/a cat #1 100%.webp"
magick -size 40x40 xc:red xc:blue "$dir/moving.gif"
# Noise does not get smaller, so this is the worst a 4K screen can give.
magick -size 3840x2160 xc: +noise Random -depth 8 -define png:compression-level=1 "$dir/large.png"
head -c 20000 "$dir/shot.png" > "$dir/broken.png"
{ head -c 16 "$dir/shot.png"; printf '\0\0\xea\x60\0\0\xea\x60'; tail -c +25 "$dir/shot.png"; } > "$dir/bomb.png"
{ cat "$dir/shot.png"; head -c 110000000 /dev/zero; } > "$dir/heavy.png"
echo notes > "$dir/notes.pdf"
printf 'https://a.example/cat.jpg' > "$dir/address"
printf '<meta charset="utf-8"><img src="https://a.example/cat.jpg" alt="A cat">' > "$dir/img.html"
printf 'Total 12' > "$dir/text"
printf '<table><tr><td>Total 12</td></tr></table>' > "$dir/table.html"
uri "$dir/shot.jpg" > "$dir/one"
printf 'file://localhost%s\r\n' "$dir/shot.jpg" > "$dir/localhost"
# Names with what could end a pattern too early
letter="$dir/$secret: a (1).docx"; echo letter > "$letter"
broken="$dir/$secret: b.png"; cp "$dir/broken.png" "$broken"
unreadable="$dir/$secret c.png"; cp "$dir/shot.png" "$unreadable"; chmod 000 "$unreadable"
video="$dir/$secret d.mp4"; echo video > "$video"
plays="$dir/$secret e.mp4"; ffmpeg -loglevel error -f lavfi -i testsrc=d=1:s=64x64 "$plays"
private_urls=()
for file in "$letter" "$broken" "$unreadable"; do private_urls+=("file://${file// /%20}"); done
printf '%s\r\n' "${private_urls[@]}" > "$dir/private"
# 90 MB of scans that add nothing to the picture. Decoding them takes hours.
magick -size 8000x8000 xc:gray50 -interlace JPEG -quality 50 "$dir/p.jpg"
python3 -I - "$dir/p.jpg" "$dir/scans.jpg" << 'PY'
import sys
data = open(sys.argv[1], "rb").read()
start = data.rindex(b"\xff\xda")
open(sys.argv[2], "wb").write(data[:-2] + data[start:-2] * (90_000_000 // (len(data) - 2 - start)) + data[-2:])
PY
# As many scans as are allowed. This takes a few seconds.
magick -size 8000x8000 plasma: -colorspace Gray -interlace JPEG -quality 70 "$dir/p.jpg"
python3 -I - "$dir/p.jpg" "$dir/busy.jpg" << 'PY'
import sys
data = open(sys.argv[1], "rb").read()
open(sys.argv[2], "wb").write(data[:-2] + data[data.rindex(b"\xff\xda"):-2] * (20 - data.count(b"\xff\xda")) + data[-2:])
PY
uri "$dir/moving.gif" "$dir/a%20cat%20%231%20100%25.webp" "$dir/notes.pdf" > "$dir/several"
# What Kourier makes of them: a pasted picture, and a copied file where it is
bad='The picture is damaged, too large or too slow to open\.'
png='file:.*/pasted/[0-9a-f]{64}\.png'

SAME=$dir/shot.png check "screenshot" "can \| $png" image/png="$dir/shot.png" image/jpeg="$dir/shot.jpg" image/bmp="$dir/shot.bmp"
SAME=$dir/shot.png check "picture from Chromium" "can \| $png" text/html="$dir/img.html" image/png="$dir/shot.png"
SAME=$dir/shot.png check "picture from Firefox" "can \| $png" text/html="$dir/img.html" text/plain="$dir/address" image/png="$dir/shot.png"
check "office cells" "can \| text: Total 12" text/html="$dir/table.html" text/plain=$dir/text image/png="$dir/shot.png"
check "plain text" "cannot \| text: Total 12" text/plain=$dir/text
check "one copied file" "can \| file://$dir/shot.jpg" text/uri-list="$dir/one" text/plain="$dir/text" image/png="$dir/shot.png"
check "several copied files" "can \| file://$dir/moving.gif \| file://$dir/a%20cat%20%231%20100%25.webp \| file://$dir/notes.pdf" \
    text/uri-list="$dir/several" text/plain="$dir/text"
check "broken picture" "can \| note: $bad" image/png="$dir/broken.png"
check "picture with a huge size" "can \| note: $bad" image/png="$dir/bomb.png"
check "picture with too many bytes" "can \| note: The picture is too large to send\." image/png="$dir/heavy.png"
SAME=$dir/large.png check "large screenshot" "can \| $png" image/png="$dir/large.png"
STOP=1 check "a program that does not answer" "can \| note: The other program did not hand over the picture\." image/png="$dir/shot.png"
check "file://localhost" "can \| file://$dir/shot.jpg" text/uri-list="$dir/localhost"
mkdir -p -m 755 "$private"; chmod 755 "$private"
check "a folder others could read" "can \| $png" image/png="$dir/shot.png"
MODE=held check "a held key and a picture" "can" image/png="$dir/shot.png"
MODE=held check "a held key and files" "can" text/uri-list="$dir/one"
MODE=held check "a held key and text" "can \| text: Total 12" text/html="$dir/table.html" text/plain="$dir/text" image/png="$dir/shot.png"
MODE=many check "20 pastes at once" "can( \| note: Wait until the last picture is ready\.){18}( \| $png){2}" image/png="$dir/large.png"
check "a picture that takes hours" "can \| note: $bad" image/jpeg="$dir/scans.jpg"
MODE=cancel check "a stopped check" "can" image/jpeg="$dir/busy.jpg"
cp "$dir/scans.jpg" "$dir/slow.png"
files "a slow picture is sent without being shown" send "cannot \| preview \| no preview \| no preview \| ready shown \| refused \| refused( \| note: Not sent[^|]*)*" \
    "file://$dir/shot.jpg" "file://$dir/scans.jpg" "file://$dir/slow.png"
# Only the type of the picture inside differs.
heif-enc "$dir/shot.png" -o "$dir/photo.heic" > /dev/null; sed 's/hvc1/jpeg/' "$dir/photo.heic" > "$dir/jpeg.heic"
files "a JPEG in a HEIC file is sent without a preview" send "cannot \| preview \| no preview \| ready shown \| ready shown( \| note: Not sent[^|]*)*" \
    "file://$dir/photo.heic" "file://$dir/jpeg.heic"
check "names of pasted files" "can( \| file://[^|]*){3}" text/uri-list="$dir/private"
WARNS="Unable to read image data\|Cannot open" files "names of picked files" pick "cannot" "${private_urls[@]}"
WARNS="Unable to read image data\|Cannot open" files "names in the chat and the viewer" show "cannot" "${private_urls[@]}" "file://${video// /%20}" "file://${plays// /%20}"
WARNS="org/kde/Some.qml:5: TypeError" files "other warnings stay" show "cannot" "${private_urls[0]}"
WARNS="color profile: bad header" files "a word that ends like an address stays" show "cannot" "${private_urls[0]}"
[[ -e $letter && -e $broken && -e $dir/shot.jpg ]] || { echo "FAILED a copied file is gone"; failed=1; }
exit $failed
