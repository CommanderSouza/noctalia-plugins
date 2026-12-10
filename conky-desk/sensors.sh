#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later

# hwmon reads can block on hardware. Run them off the widget's update thread.
for chip in /sys/class/hwmon/hwmon*; do
    [ -r "$chip/name" ] || continue
    IFS= read -r name < "$chip/name" || continue
    for input in "$chip"/temp[0-9]*_input "$chip"/fan[0-9]*_input; do
        [ -r "$input" ] || continue
        IFS= read -r value < "$input" || continue
        sensor=${input##*/}
        sensor=${sensor%_input}
        label="$name $sensor"
        if [ -r "${input%_input}_label" ]; then
            IFS= read -r custom < "${input%_input}_label" && [ -n "$custom" ] && label=$custom
        fi
        case "$sensor" in
            temp*) printf 'temp\t%s\t%s\n' "$value" "$label" ;;
            fan*) printf 'fan\t%s\t%s\n' "$value" "$label" ;;
        esac
    done
done

for supply in /sys/class/power_supply/*; do
    [ -r "$supply/type" ] && [ -r "$supply/capacity" ] && [ -r "$supply/status" ] || continue
    IFS= read -r type < "$supply/type" && [ "$type" = Battery ] || continue
    IFS= read -r capacity < "$supply/capacity" || continue
    IFS= read -r status < "$supply/status" || continue
    printf 'battery\t%s\t%s\n' "$capacity" "$status"
done
