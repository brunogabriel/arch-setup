#!/bin/bash

# extras/omarchy-gdk-scale.sh
# Fix oversized / clipped GTK and Steam UI on Omarchy at display scale 1
#
# Omarchy ships GDK_SCALE=2 as a session default (default/hypr/monitors.lua).
# GTK and CEF apps draw their own UI at that factor, so on a normal-DPI
# display such as a 1920x1080 monitor at compositor scale 1 the Steam client
# renders at 960x540 @2x and gets clipped. The display panel only corrects
# GDK_SCALE inside the Hyprland session, so apps launched through UWSM/systemd
# (Steam) keep inheriting 2.
#
# This pins GDK_SCALE to the real (lowest) monitor scale in:
#   - ~/.config/uwsm/env.d/20-gdk-scale   (persistent, next login)
#   - ~/.config/hypr/monitors.lua         (Hyprland session env)
#   - the running systemd user manager    (so a Steam restart picks it up)
#
# See: https://github.com/omacom/omarchy/discussions/9012

# Lowest monitor scale, following Omarchy's convention for GDK_SCALE.
# Falls back to 1 when Hyprland (or the scale) cannot be determined.
detect_gdk_scale() {
    local scale=""

    if command -v hyprctl &> /dev/null; then
        if command -v jq &> /dev/null; then
            scale=$(hyprctl monitors -j 2>/dev/null | \
                jq -r '[.[].scale] | if length == 0 then 1 else (min | if . < 1 then 1 else (. + 0.5 | floor) end) end' 2>/dev/null)
        elif command -v python3 &> /dev/null; then
            scale=$(hyprctl monitors -j 2>/dev/null | python3 -c '
import json, sys
try:
    monitors = json.load(sys.stdin)
    lowest = min([float(m.get("scale", 1)) for m in monitors] or [1.0])
    print(max(1, int(lowest + 0.5)))
except Exception:
    pass
' 2>/dev/null)
        fi
    fi

    [ -z "$scale" ] && scale=1
    printf '%s\n' "$scale"
}

install_omarchy_gdk_scale() {
    gum style \
        --border rounded \
        --border-foreground 81 \
        --padding "1 2" \
        --bold \
        "Omarchy GDK Scale Fix" \
        "" \
        "$(gum style --foreground 75 "Pins GDK_SCALE to your real monitor scale so")" \
        "$(gum style --foreground 75 "GTK and Steam stop rendering oversized and clipped")" \
        "$(gum style --foreground 75 "on normal-DPI (1920x1080 @1x) displays")"

    echo ""

    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"

    # This fix only makes sense on Omarchy (UWSM + Hyprland config layout).
    if [ ! -d "$config_home/hypr" ]; then
        gum style --foreground 214 "⚠ Omarchy not detected — skipping"
        log_warning "Omarchy not detected, skipping GDK scale fix"
        return 0
    fi

    local scale
    scale=$(detect_gdk_scale)

    log_info "Starting Omarchy GDK scale fix (GDK_SCALE=$scale)"

    echo ""

    # 1) Persistent session env — UWSM sources this before the desktop starts.
    local env_dir="$config_home/uwsm/env.d"
    local env_file="$env_dir/20-gdk-scale"

    gum style --foreground 81 "→ Writing session env: $env_file"

    if ! mkdir -p "$env_dir"; then
        gum style --foreground 196 "✗ Could not create $env_dir"
        log_error "mkdir failed for $env_dir"
        return 1
    fi

    if ! cat > "$env_file" <<EOF
# GDK_SCALE sizes GTK/CEF apps (Steam). Matched to this machine's monitor
# scale by arch-setup extras/omarchy-gdk-scale.sh.
# See https://github.com/omacom/omarchy/discussions/9012
export GDK_SCALE=$scale
EOF
    then
        gum style --foreground 196 "✗ Could not write $env_file"
        log_error "write failed for $env_file"
        return 1
    fi

    gum style --foreground 48 "✓ Session env written (GDK_SCALE=$scale)"
    echo ""

    # 2) Hyprland session env, when the user config exists.
    local hypr_mon="$config_home/hypr/monitors.lua"

    if [ -f "$hypr_mon" ]; then
        gum style --foreground 81 "→ Syncing Hyprland env in $hypr_mon"

        if grep -qE '^[[:space:]]*(--[[:space:]]*)?hl\.env\("GDK_SCALE"' "$hypr_mon"; then
            sed -i -E "s|^[[:space:]]*(--[[:space:]]*)?hl\.env\(\"GDK_SCALE\".*|hl.env(\"GDK_SCALE\", \"$scale\")|" "$hypr_mon"
        else
            printf '\n-- Added by arch-setup extras/omarchy-gdk-scale.sh\nhl.env("GDK_SCALE", "%s")\n' "$scale" >> "$hypr_mon"
        fi

        gum style --foreground 48 "✓ Hyprland env set to GDK_SCALE=$scale"
        echo ""
    fi

    # 3) Current session, so a Steam restart picks it up without a logout.
    #    Export first: dbus-update-activation-environment would otherwise
    #    re-import a stale GDK_SCALE from the calling shell.
    gum style --foreground 81 "→ Applying to the current session"

    export GDK_SCALE="$scale"
    systemctl --user set-environment GDK_SCALE="$scale" 2>/dev/null || true

    if command -v dbus-update-activation-environment &> /dev/null; then
        dbus-update-activation-environment --systemd GDK_SCALE 2>/dev/null || true
    fi

    if command -v hyprctl &> /dev/null; then
        hyprctl reload &> /dev/null || true
    fi

    gum style --foreground 48 "✓ Current session updated"
    echo ""

    gum style \
        --border rounded \
        --border-foreground 48 \
        --padding "1 2" \
        "$(gum style --foreground 48 --bold "✓ GDK scale fix applied!")" \
        "" \
        "$(gum style --foreground 75 "GDK_SCALE:")" \
        "$(gum style --foreground 81 "  $scale")" \
        "" \
        "$(gum style --foreground 214 "⚠ Restart Steam to see the change.")" \
        "$(gum style --foreground 214 "  A full logout/login makes it stick everywhere.")"

    log_success "Omarchy GDK scale fix installed (GDK_SCALE=$scale)"

    return 0
}

# Allow running this file directly, outside arch-setup's menu:
#   bash extras/omarchy-gdk-scale.sh
# When sourced by run-installers.sh, BASH_SOURCE[0] differs and this is skipped.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    _root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    source "$_root/core/config.sh"
    source "$_root/core/colors.sh"
    source "$_root/core/ui.sh"
    source "$_root/core/logger.sh"
    init_logger
    install_omarchy_gdk_scale
    exit $?
fi
