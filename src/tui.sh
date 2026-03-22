#!/usr/bin/env bash

# Global TUI variables
export DIALOG_BACKTITLE="Arch Linux Automated Installer"

tui_init() {
    # Check if dialog is installed
    if ! command -v dialog >/dev/null 2>&1; then
        _info "Installing 'dialog' for the TUI setup..."
        pacman -Sy --noconfirm dialog >/dev/null 2>&1 || {
            _error "Failed to install dialog. Cannot proceed with TUI."
            return 1
        }
    fi
}

tui_msgbox() {
    local title="$1"
    local text="$2"
    dialog --backtitle "$DIALOG_BACKTITLE" --title "$title" --msgbox "$text" 10 60
}

tui_yesno() {
    local title="$1"
    local text="$2"
    # returns 0 for Yes, 1 for No
    dialog --backtitle "$DIALOG_BACKTITLE" --title "$title" --yesno "$text" 10 60
}

tui_input() {
    local title="$1"
    local text="$2"
    local default="${3:-}"
    # prints to stderr, we capture it via file descriptor swapping
    dialog --backtitle "$DIALOG_BACKTITLE" --title "$title" --inputbox "$text" 10 60 "$default" 3>&1 1>&2 2>&3
}

tui_password() {
    local title="$1"
    local text="$2"
    dialog --backtitle "$DIALOG_BACKTITLE" --title "$title" --insecure --passwordbox "$text" 10 60 3>&1 1>&2 2>&3
}

tui_menu() {
    local title="$1"
    local text="$2"
    shift 2
    # Arguments left are pairs: [tag] [item]
    dialog --backtitle "$DIALOG_BACKTITLE" --title "$title" --menu "$text" 15 65 7 "$@" 3>&1 1>&2 2>&3
}
