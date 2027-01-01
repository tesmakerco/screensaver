#!/bin/bash
# nobody calls lock-due: the scene counts to the lock time by itself. Kill or leave it after that
B=$(cd "$(dirname "$0")" && pwd); v=new c=$1; export T=$(mktemp -d /tmp/locktest-own-$v-$c-XXXX); [ -d "$T" ] || exit 1
mkdir -p $T/p/bin $T/home/.config/omarchy; RT=$(mktemp -d /tmp/ltXXXX); cp -r $B/shell $T/p/
echo '{"idle":{"screensaver":60,"lock":120}}' > $T/home/.config/omarchy/shell.json
cp $B/../../bin/{scenesaver,vivariums.py} $T/p/bin/; cp -r $B/../../vivariums $T/p/; SS=$T/p/bin/scenesaver; sed -i "s#/sys/class/power_supply#/nonexistent#" $SS
unset QT_QPA_PLATFORMTHEME XDG_CURRENT_DESKTOP WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
export HOME=$T/home XDG_RUNTIME_DIR=$RT PATH=$B/bin:$PATH QT_QPA_PLATFORM=offscreen; R=$RT/scenesaver
python3 $SS idle-start; sleep 66; own=$(cat $R/pid); d=$([ -e $R/lock-due ] && echo due); e=$([ -e $T/locks ] && echo early)
case $c in killboth) kill -9 $own $(pgrep -P $own -f 'qs -p');; killall) pkill -9 -f $SS; pkill -9 -f "qs -p $T";; leave) touch $T/leave;; esac
sleep 8; echo "own $v $c: $d $e locks=$(cat $T/locks 2>/dev/null|wc -l) end=$([ -e $T/locked ] && echo LOCKED || echo no)"; touch $T/leave; sleep 3; pkill -9 -f $T/p; rm -rf $RT $T
