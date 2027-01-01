#!/bin/bash
# Does the work for MacBook Saturation control; the widget and service call it.
#
#   saturation.sh status          print the current state as JSON
#   saturation.sh set <25-100>    save this saturation boost, switch on, apply
#   saturation.sh on | off | toggle
#   saturation.sh reapply         apply the saved state again (after a reload)
#   saturation.sh brightness <1-100>
#
# Hyprland has one screen shader slot for all screens, so the shader itself
# checks which screen it is drawing. Nothing in the Hyprland config is edited.
set -uo pipefail

here=$(dirname "$(realpath "$0")")
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/macbook-saturation-control"
state_file="$state_dir/state.json"
default_boost=60

fail() { echo "macbook-saturation-control: $*" >&2; exit 1; }

# The session's own private folder. A shared one such as /tmp would let another
# user swap the shader.
[[ -n ${XDG_RUNTIME_DIR:-} && -O $XDG_RUNTIME_DIR ]] || fail "XDG_RUNTIME_DIR is not set"
run_dir="$XDG_RUNTIME_DIR/macbook-saturation-control"
mkdir -p "$state_dir" "$run_dir" || fail "cannot create $state_dir"

# One change at a time: bars on several screens and the service share this.
exec 9>"$run_dir/lock"
flock -w 5 9 || fail "another change is still running"

enabled=false boost=$default_boost previous=""
if saved=$(jq -r '[(.enabled == true), (.boost | numbers | round), (.previous | strings)] | @tsv' "$state_file" 2>/dev/null); then
  IFS=$'\t' read -r enabled boost previous <<<"$saved"
fi
[[ $boost =~ ^[0-9]{1,3}$ ]] && ((boost >= 25 && boost <= 100)) || boost=$default_boost
[[ $enabled == true ]] || enabled=false

save() {
  jq -n --argjson enabled "$enabled" --argjson boost "$boost" --arg previous "$previous" \
    '{enabled: $enabled, boost: $boost, previous: $previous}' >"$state_file.new" &&
    mv "$state_file.new" "$state_file" || fail "cannot save $state_file"
}

# The built-in screen: its id, and its colour preset.
monitor="" preset=""
IFS=$'\t' read -r monitor preset < <(hyprctl monitors -j 2>/dev/null | jq -r '
  [.[] | select(.name | test("^(eDP|LVDS|DSI)-")) | select(.disabled != true)][0]
  | select(.) | [.id, .colorManagementPreset // "srgb"] | @tsv')
reason=""
if [[ ! $monitor =~ ^[0-9]+$ ]]; then reason=noscreen
elif [[ $preset == hdr* ]]; then reason=hdr
fi

current_shader() {
  hyprctl getoption -j decoration:screen_shader 2>/dev/null |
    jq -r '.str // "" | if . == "[[EMPTY]]" then "" else . end'
}

set_shader() {
  # The path goes into a Lua string, so only plain paths are accepted.
  [[ $1 =~ ^[A-Za-z0-9_./~\ +@:-]*$ ]] || fail "unsupported shader path"
  local reply
  reply=$(hyprctl eval "hl.config({ decoration = { screen_shader = \"$1\" } })" 2>&1)
  [[ $reply == ok* ]] || fail "Hyprland said: $reply"
}

apply() {
  local current target luma
  current=$(current_shader)
  # Someone else's shader: remember it, to put back when switched off.
  [[ $current == "$run_dir/"* ]] || { [[ $current == "$previous" ]] || { previous=$current; save; }; }

  if [[ $enabled != true || -n $reason ]]; then
    [[ $current == "$run_dir/"* ]] && set_shader "$previous"
    return 0
  fi

  case $preset in
    dp3 | dcip3) luma="0.229, 0.6917, 0.0793" ;;
    *) luma="0.2126, 0.7152, 0.0722" ;;
  esac
  # The name holds every value, so a changed look is always a new path and
  # Hyprland loads it.
  target="$run_dir/look-$monitor-$preset-$boost.frag"
  # Shadows deepen along the slider and are full from 65 up.
  awk -v monitor="$monitor" -v boost="$boost" -v luma="$luma" '
    BEGIN { shadow = (boost - 25) / 40; if (shadow > 1) shadow = 1 }
    { sub(/@MONITOR@/, monitor); sub(/@BOOST@/, sprintf("%.4f", boost / 100))
      sub(/@SHADOW@/, sprintf("%.4f", shadow)); sub(/@LUMA@/, luma); print }
  ' "$here/look.frag.in" >"$target.new" && mv "$target.new" "$target" || fail "cannot write $target"
  [[ $current == "$target" ]] || set_shader "$target"
}

backlight() { omarchy-hw-display 2>/dev/null; }

status() {
  local device level="" max="" percent=-1
  device=$(backlight) && {
    level=$(<"/sys/class/backlight/$device/brightness")
    max=$(<"/sys/class/backlight/$device/max_brightness")
    [[ $level =~ ^[0-9]+$ && $max =~ ^[1-9][0-9]*$ ]] && percent=$(((100 * level + max / 2) / max))
  }
  jq -cn --argjson enabled "$enabled" --argjson boost "$boost" --arg reason "$reason" \
    --argjson brightness "$percent" '{enabled: $enabled, boost: $boost, reason: $reason, brightness: $brightness}'
}

case ${1:-status} in
  status) status ;;
  reapply) apply ;;
  on) enabled=true; save; apply ;;
  off) enabled=false; save; apply ;;
  toggle) [[ $enabled == true ]] && enabled=false || enabled=true; save; apply ;;
  set)
    [[ ${2:-} =~ ^[0-9]{1,3}$ ]] && ((10#$2 >= 25 && 10#$2 <= 100)) || fail "set takes a number from 25 to 100"
    boost=$((10#$2)) enabled=true; save; apply ;;
  brightness)
    # Never 0: that turns the backlight off on some machines.
    [[ ${2:-} =~ ^[0-9]{1,3}$ ]] && ((10#$2 >= 1 && 10#$2 <= 100)) || fail "brightness takes a number from 1 to 100"
    device=$(backlight) || fail "no screen backlight found"
    brightnessctl -q -d "$device" set "$((10#$2))%" || fail "could not set the brightness" ;;
  *) fail "unknown command: $1" ;;
esac
