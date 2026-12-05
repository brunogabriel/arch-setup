#!/bin/bash

# extras/omarchy-keyboard-layout.sh
# Set the Omarchy keyboard layout (US International by default)
#
# Omarchy stores the layout picked at install time in
# ~/.config/omarchy/keyboard-layouts as XKBLAYOUT / XKBVARIANT. Hyprland reads
# it through default/hypr/keyboard.lua, so writing this file (and reloading)
# changes the layout without touching the Omarchy defaults, which a package
# update would overwrite.
#
# Usage:
#   install_omarchy_keyboard_layout [layout] [variant]
#   bash extras/omarchy-keyboard-layout.sh [layout] [variant]
#
# Defaults to "us" + "intl" (US International) when no arguments are given.

install_omarchy_keyboard_layout() {
    local layout="${1:-us}"
    local variant="${2:-intl}"

    gum style \
        --border rounded \
        --border-foreground 81 \
        --padding "1 2" \
        --bold \
        "Omarchy Keyboard Layout" \
        "" \
        "$(gum style --foreground 75 "Writes XKBLAYOUT/XKBVARIANT to Omarchy's layout file")" \
        "$(gum style --foreground 75 "and reloads Hyprland — survives package updates")"

    echo ""

    local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"

    # This fix only makes sense on Omarchy (Hyprland config layout).
    if [ ! -d "$config_home/hypr" ]; then
        gum style --foreground 214 "⚠ Omarchy not detected — skipping"
        log_warning "Omarchy not detected, skipping keyboard layout"
        return 0
    fi

    # Reject a layout XKB does not know, so we never leave the user unable to
    # type. Skip the check when localectl cannot list layouts.
    local available_layouts
    available_layouts=$(localectl list-x11-keymap-layouts 2>/dev/null || true)
    if [ -n "$available_layouts" ] && ! grep -qx "$layout" <<< "$available_layouts"; then
        gum style --foreground 196 "✗ Unknown XKB layout: $layout"
        log_error "Unknown XKB layout: $layout"
        return 1
    fi

    log_info "Setting Omarchy keyboard layout (layout=$layout, variant=$variant)"

    echo ""

    local layout_file="$config_home/omarchy/keyboard-layouts"

    # Show the current selection before changing it.
    if [ -f "$layout_file" ]; then
        gum style --foreground 75 "→ Current: $(tr '\n' ' ' < "$layout_file")"
    else
        gum style --foreground 75 "→ Current: (no layout file yet)"
    fi
    gum style --foreground 75 "→ New:     XKBLAYOUT=$layout XKBVARIANT=$variant"
    echo ""

    # 1) Back up the current file, then write the new one atomically.
    gum style --foreground 81 "→ Writing layout file: $layout_file"

    if ! mkdir -p "$config_home/omarchy"; then
        gum style --foreground 196 "✗ Could not create $config_home/omarchy"
        log_error "mkdir failed for $config_home/omarchy"
        return 1
    fi

    if [ -f "$layout_file" ]; then
        cp -p "$layout_file" "$layout_file.bak.$(date +%s)" || true
    fi

    if ! printf 'XKBLAYOUT=%s\nXKBVARIANT=%s\n' "$layout" "$variant" > "$layout_file"; then
        gum style --foreground 196 "✗ Could not write $layout_file"
        log_error "write failed for $layout_file"
        return 1
    fi

    gum style --foreground 48 "✓ Layout file written"
    echo ""

    # 2) Apply to the running session and make sure Hyprland is still healthy.
    if command -v hyprctl &> /dev/null; then
        gum style --foreground 81 "→ Reloading Hyprland"

        hyprctl reload &> /dev/null || true

        local errors
        errors=$(hyprctl configerrors 2>/dev/null)
        if [ -n "$errors" ]; then
            gum style --foreground 196 "✗ Hyprland reported config errors:"
            printf '%s\n' "$errors"
            log_error "hyprctl configerrors: $errors"
            return 1
        fi

        gum style --foreground 48 "✓ Layout applied"
        echo ""
    fi

    gum style \
        --border rounded \
        --border-foreground 48 \
        --padding "1 2" \
        "$(gum style --foreground 48 --bold "✓ Keyboard layout applied!")" \
        "" \
        "$(gum style --foreground 75 "Layout:")" \
        "$(gum style --foreground 81 "  $layout${variant:+ ($variant)}")" \
        "" \
        "$(gum style --foreground 214 "⚠ Takes effect now; back up saved next to the file.")" \
        "$(gum style --foreground 214 "  Change it again with: bash extras/omarchy-keyboard-layout.sh <layout> <variant>")"

    log_success "Omarchy keyboard layout set to $layout/$variant"

    return 0
}

# Allow running this file directly, outside arch-setup's menu:
#   bash extras/omarchy-keyboard-layout.sh [layout] [variant]
# When sourced by run-installers.sh, BASH_SOURCE[0] differs and this is skipped.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    _root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    source "$_root/core/config.sh"
    source "$_root/core/colors.sh"
    source "$_root/core/ui.sh"
    source "$_root/core/logger.sh"
    init_logger
    install_omarchy_keyboard_layout "$@"
    exit $?
fi
