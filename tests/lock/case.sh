#!/bin/bash
# case.sh CASE : everything (lock, desktop, screens) is a stand-in; nothing real is reached
B=$(cd "$(dirname "$0")" && pwd); v=new c=$1; export T=$(mktemp -d /tmp/locktest-run-$v-$c-XXXX); [ -d "$T" ] || exit 1
mkdir -p $T/p/bin $T/home/.config/omarchy $T/home/.config/scenesaver $T/x; RT=$(mktemp -d /tmp/ltXXXX); cp -r $B/shell $T/p/
cp $B/../../bin/{scenesaver,vivariums.py} $T/p/bin/; cp -r $B/../../vivariums $T/p/
case $c in gives|stays) echo '{"lockWaits": false}' > $T/home/.config/scenesaver/config.json;; esac
[ $c = stays ] && touch $T/stubborn
unset QT_QPA_PLATFORMTHEME XDG_CURRENT_DESKTOP QT_STYLE_OVERRIDE WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS
export HOME=$T/home XDG_RUNTIME_DIR=$RT PATH=$B/bin:$PATH QT_QPA_PLATFORM=offscreen
SS=$T/p/bin/scenesaver; R=$RT/scenesaver
sed -i "s#/sys/class/power_supply#/nonexistent#" $SS; python3 $SS idle-start; sleep 2; own=$(cat $R/pid); qs=$(pgrep -P $own); [ -z "$qs" ] && { echo "$v $c: NO SCENE"; cat $R/log; exit; }
[ $c = failtwice ] && echo 2 > $T/fail
[ $c = beforekill ] && { kill -9 $own $qs; sleep 1; }
[ $c = reusedpid ] && { kill -9 $own $qs; sleep 1; sleep 300 & echo $! > $R/pid; }
t0=$(date +%s.%N)
( bash -c "$SS lock-due || omarchy-system-lock"; echo "exit $?" >> $T/svc ) & sleep 4
[ -e $T/locks ] && early=yes || early=no
case $c in
 crash) kill -SEGV $qs;; failtwice) kill -9 $qs;; killscene) kill -9 $qs;; killowner) kill -9 $own;; killboth) kill -9 $own $qs;;
 killall) pkill -9 -f $T/p;; stop) python3 $SS stop;; dark) python3 $SS screen-off;; hangscene) kill -STOP $qs;; hangowner) kill -STOP $own; kill -9 $qs;; hangboth) kill -STOP $own $qs;;
 gives|stays) :;; darkfails) touch $T/nodark; python3 $SS screen-off;;
 leave|quick) [ $c = quick ] && touch $T/quick; touch $T/leave;; calm) :;; gap) rm $R/pid;;
esac
t1=$(date +%s.%N); w=${W:-75}; for i in $(seq $((w*5))); do [ -e $T/locks ] && [ $c != quick ] && [ $c != failtwice ] && [ $c != leave ] && break; [ $c = quick -o $c = leave -o $c = failtwice ] && [ $i -gt 120 ] && break; sleep .2; done
if [ $c = calm ]; then r="locks=$(cat $T/locks 2>/dev/null|wc -l)"; else r="locks=$(cat $T/locks 2>/dev/null|wc -l) first after $(awk -v a=$t1 'NR==1{printf "%.1f",$1-a}' $T/locks 2>/dev/null)s"; fi
sleep 18; [ $c = dark ] && ! grep -q ' off$' $T/screens && r="$r SCREENS-LEFT-ON"; l=no; [ -e $T/locked ] && l=LOCKED
echo "$v $c: before=$early $r end=$l left=$(pgrep -f $T/p | wc -l) dir=$([ -d $R ] && echo kept || echo gone) $(cat $T/svc 2>/dev/null)"
touch $T/leave; pkill -CONT -f $T/p; pkill -9 -f $T/p; [ $c = reusedpid ] && kill %1 2>/dev/null; rm -rf $RT $T
