#!/bin/bash

# extras/appimage-double-click.sh
# Run any AppImage by double-clicking it in the file manager
#
# File managers such as Omarchy's Folio open files through MIME associations
# and nothing is associated with AppImages by default. This installs a tiny
# runner and a hidden .desktop handler, once, for every AppImage:
#   - ~/.local/bin/abrir-appimage
#   - ~/.local/share/applications/abrir-appimage.desktop
#
# Note: double-clicking marks the AppImage as executable and runs it without
# asking, so only download AppImages from sources you trust.

install_appimage_double_click() {
    log_info "Installing AppImage double-click support..."

    local runner="$HOME/.local/bin/abrir-appimage"
    local apps_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    local handler="$apps_dir/abrir-appimage.desktop"

    if ! command -v xdg-mime &> /dev/null || ! command -v update-desktop-database &> /dev/null; then
        pacman_install "xdg-utils" "desktop-file-utils" || return 1
    fi

    if ! mkdir -p "$HOME/.local/bin" "$apps_dir"; then
        gum style --foreground 196 "✗ Could not create the target directories"
        log_error "mkdir failed for AppImage handler"
        return 1
    fi

    if ! cat > "$runner" <<'EOF' || ! chmod +x "$runner"
#!/bin/bash
chmod +x "$1"
cd "$(dirname "$1")" && exec "$1"
EOF
    then
        gum style --foreground 196 "✗ Could not write $runner"
        log_error "write failed for $runner"
        return 1
    fi

    if ! cat > "$handler" <<EOF
[Desktop Entry]
Type=Application
Name=Executar AppImage
Exec="$runner" %f
MimeType=application/vnd.appimage;application/x-iso9660-appimage;
NoDisplay=true
Terminal=false
EOF
    then
        gum style --foreground 196 "✗ Could not write $handler"
        log_error "write failed for $handler"
        return 1
    fi

    update-desktop-database "$apps_dir"

    if ! xdg-mime default abrir-appimage.desktop \
        application/vnd.appimage application/x-iso9660-appimage; then
        gum style --foreground 196 "✗ Could not associate AppImages with the runner"
        log_error "xdg-mime default failed for AppImages"
        return 1
    fi

    gum style --foreground 48 "✓ Double-click now runs any AppImage"
    gum style --foreground 214 "⚠ It runs without asking — only use AppImages you trust"
    log_success "AppImage double-click support installed"

    return 0
}

# Allow running this file directly, outside arch-setup's menu:
#   bash extras/appimage-double-click.sh
# When sourced by run-installers.sh, BASH_SOURCE[0] differs and this is skipped.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    _root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    source "$_root/core/config.sh"
    source "$_root/core/colors.sh"
    source "$_root/core/ui.sh"
    source "$_root/core/logger.sh"
    source "$_root/core/install-utils.sh"
    init_logger
    install_appimage_double_click
    exit $?
fi
