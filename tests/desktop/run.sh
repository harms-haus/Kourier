#!/bin/bash
# Runs a command on a hidden KWin with real OpenGL. It has its own home, settings and session bus, and
# that bus starts no services: without them, desktop portals and the wallet crash there and leave
# notices on the real desktop.
#
#   run.sh "1 1.25" command...     two screens with these scales, beside each other
set -eu
scales=$1; shift
here=$(cd "$(dirname "$0")" && pwd)
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
mkdir -m 700 "$dir"/{home,run,config,cache,data,state}

cat > "$dir/bus.conf" <<X
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>session</type>
  <listen>unix:dir=$dir/run</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow send_destination="*" eavesdrop="true"/>
    <allow eavesdrop="true"/>
    <allow own="*"/>
  </policy>
</busconfig>
X
{
    echo '#!/bin/bash'
    n=0
    for scale in $scales; do
        echo "KSCREEN_BACKEND=KWayland KSCREEN_BACKEND_INPROCESS=1 kscreen-doctor output.Virtual-$n.scale.$scale >> $dir/screens.log 2>&1"
        n=$((n + 1))
    done
    printf 'QT_QPA_PLATFORM=wayland QT_FORCE_STDERR_LOGGING=1 %q ' "$1"
    printf '%q ' "${@:2}"
    echo "> $dir/log 2>&1; echo \$? > $dir/status"
} > "$dir/session.sh"
chmod +x "$dir/session.sh"

env -u WAYLAND_DISPLAY -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS HOME="$dir/home" XDG_RUNTIME_DIR="$dir/run" \
    XDG_CONFIG_HOME="$dir/config" XDG_CACHE_HOME="$dir/cache" XDG_DATA_HOME="$dir/data" XDG_STATE_HOME="$dir/state" \
    timeout "${LIMIT:-60}" dbus-run-session --config-file="$dir/bus.conf" -- kwin_wayland --virtual \
    --output-count "$(wc -w <<< "$scales")" --width 1600 --height 1200 --no-lockscreen --no-global-shortcuts \
    --socket "wayland-$$" --exit-with-session "$dir/session.sh" > "$dir/kwin.log" 2>&1 || true
cat "$dir/log" 2>/dev/null || cat "$dir/kwin.log"
[[ -n ${VERBOSE:-} ]] && cat "$dir/screens.log" "$dir/kwin.log"
exit "$(cat "$dir/status" 2>/dev/null || echo 1)"
