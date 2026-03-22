#!/usr/bin/env bash
## --- color and output helpers ----------------------------------------------

# Prefer tput when available for portability; otherwise fall back to ANSI escapes.
# Colors can be disabled by setting NO_COLOR=1 or when stdout is not a tty.
_colors_init() {
    # detect whether we should use colors
    if [[ -n "${NO_COLOR:-}" || ! -t 1 ]]; then
        USE_COLORS=0
    else
        USE_COLORS=1
    fi

    # helper to get SGR sequence (tput if possible)
    _tput() {
        local cap="$1"
        if command -v tput >/dev/null 2>&1; then
            tput "$cap" 2>/dev/null || true
        else
            # fallback mapping for common capabilities when tput missing
            case "$cap" in
                bold) printf '\033[1m' ;;
                smul) printf '\033[4m' ;;   # underline
                rev)  printf '\033[7m' ;;
                setaf) ;; # handled below with color number
            esac
        fi
    }

    # use tput setaf/setab if available, otherwise default ANSI codes
    if command -v tput >/dev/null 2>&1; then
        CLR_RESET="$(_tput sgr0)"
        CLR_BOLD="$(_tput bold)"
        CLR_UNDER="$(_tput smul)"
        CLR_RED="$(_tput setaf 1)"
        CLR_GREEN="$(_tput setaf 2)"
        CLR_YELLOW="$(_tput setaf 3)"
        CLR_BLUE="$(_tput setaf 4)"
        CLR_PURPLE="$(_tput setaf 5)"
        CLR_WHITE="$(_tput setaf 7)"
        CLR_TAN="$CLR_YELLOW"   # tput doesn't give tan; reuse yellow
        CLR_BRIGHT_GREEN="$(printf '%b' "${CLR_BOLD}${CLR_GREEN}")"
    else
        # ANSI fallback
        CLR_RESET='\033[0m'
        CLR_BOLD='\033[1m'
        CLR_UNDER='\033[4m'
        CLR_RED='\033[0;31m'
        CLR_GREEN='\033[1;32m'
        CLR_YELLOW='\033[0;33m'
        CLR_BLUE='\033[0;34m'
        CLR_PURPLE='\033[0;35m'
        CLR_WHITE='\033[0;37m'
        CLR_TAN="$CLR_YELLOW"
        CLR_BRIGHT_GREEN="${CLR_BOLD}${CLR_GREEN}"
    fi

    # If colors are disabled, make all sequences empty
    if (( USE_COLORS == 0 )); then
        CLR_RESET=''
        CLR_BOLD=''
        CLR_UNDER=''
        CLR_RED=''
        CLR_GREEN=''
        CLR_YELLOW=''
        CLR_BLUE=''
        CLR_PURPLE=''
        CLR_WHITE=''
        CLR_TAN=''
        CLR_BRIGHT_GREEN=''
    fi

    # Export short, friendly names to match your prior variables (but corrected)
    WHITE="${CLR_WHITE}"
    PURPLE="${CLR_PURPLE}"
    RED="${CLR_RED}"
    GREEN="${CLR_GREEN}"
    BRIGHT_GREEN="${CLR_BRIGHT_GREEN}"
    TAN="${CLR_TAN}"
    YELLOW="${CLR_YELLOW}"
    BLUE="${CLR_BLUE}"
    BOLD="${CLR_BOLD}"
    UNDERLINE="${CLR_UNDER}"
    RESET="${CLR_RESET}"

    # associative map for programmatic access (Bash 4+)
    if declare -p COLORS >/dev/null 2>&1; then :; fi
    declare -gA COLORS=(
        [white]="$WHITE" [purple]="$PURPLE" [red]="$RED" [green]="$GREEN"
        [bright_green]="$BRIGHT_GREEN" [tan]="$TAN" [yellow]="$YELLOW"
        [blue]="$BLUE" [bold]="$BOLD" [underline]="$UNDERLINE" [reset]="$RESET"
    )
}

# Call init early so variables exist
_colors_init

# Print a colored message: colorize "green" "text"
colorize() {
    local color="$1"; shift
    local text="$*"
    local seq="${COLORS[$color]:-}"
    printf "%b%s%b\n" "${seq}" "${text}" "${RESET}"
}

# Common helpers
_info()    { colorize purple "$@"; }   # neutral info
_success() { colorize green "$@"; }
_warn()    { colorize yellow "Warning: $*"; }
_error()   { colorize red "Error: $*"; >&2; }

# Examples:
# _info "This is an info line"
# _warn "This partition will be erased"
# _error "Bad selection" && exit 1


# Example: define ENVIRONMENTS before calling setup_variables
# ENVIRONMENTS=( "i3" "gnome" "plasma" "xfce" )
# setup_variables

print_summary() {
    # show header if available
    header 2>/dev/null || true
    echo

    # Title
    printf "%b" "${COLORS[underline]:-}"
    _info "Summary:-"
    printf "%b" "${COLORS[reset]:-}"
    echo

    # Strong warning about root device
    printf "%b" "${COLORS[bold]:-}${COLORS[red]:-}"
    printf "The installer will erase all data on the "
    printf "%b%s%b\n" "${COLORS[yellow]:-}" "${ROOT_DEVICE:-<not selected>}" "${COLORS[reset]:-}"

    # Optional storage partition
    if [[ -n "${STRG_DEVICE:-}" ]]; then
        printf "It will use %b%s%b as a storage medium and mount it on %b%s%b\n" \
            "${COLORS[yellow]:-}" "${STRG_DEVICE}" "${COLORS[reset]:-}" \
            "${COLORS[yellow]:-}" "/mnt/Storage" "${COLORS[reset]:-}"
    else
        _info "No extra storage partition selected."
    fi

    # Optional Windows partition
    if [[ -n "${WIN_DEVICE:-}" ]]; then
        printf "It will use %b%s%b as a Windows partition and mount it on %b%s%b\n" \
            "${COLORS[yellow]:-}" "${WIN_DEVICE}" "${COLORS[reset]:-}" \
            "${COLORS[yellow]:-}" "/mnt/Windows" "${COLORS[reset]:-}"
    else
        _info "No Windows partition selected."
    fi

    # Basic info lines
    printf "Your username will be %b%s%b\n" "${COLORS[yellow]:-}" "${USR:-<not set>}" "${COLORS[reset]:-}"
    printf "The machine's hostname will be %b%s%b\n" "${COLORS[yellow]:-}" "${HOSTNAME:-<not set>}" "${COLORS[reset]:-}"
    printf "Your Desktop Environment will be %b%s%b\n" "${COLORS[yellow]:-}" "${DE:-<not set>}" "${COLORS[reset]:-}"

    # Toggles
    if [[ "${DOTFILES:-No}" == "Yes" ]]; then
        _warn "Installer will configure dotfiles."
    else
        _info "Dotfiles will not be configured."
    fi
    printf "Filesystem: %b%s%b\n" "${COLORS[yellow]:-}" "${ROOT_FS:-ext4}" "${COLORS[reset]:-}"
    printf "LUKS Encryption: %b%s%b\n" "${COLORS[yellow]:-}" "${ENCRYPT_LUKS:-no}" "${COLORS[reset]:-}"
    echo

    # preview plan to user
    print_package_plan FINAL_PKGS

    # Confirmation (default No)
    printf "%b" "${COLORS[purple]:-}Proceed with installation? [y/N]: ${COLORS[reset]:-}"
    read -r ANS
    if [[ "${ANS,,}" != "y" ]]; then   # case-insensitive check
        _error "Installation aborted by user."
        exit 1
    fi

    _success "Proceeding with installation..."
}


# ------------------------------------------------------------
# header
# Purpose : Clear the screen and print the Arch install banner
# Notes   : Uses terminal width dynamically (COLUMNS) for centering
# ------------------------------------------------------------
header() {
    clear

    # Safely handle COLUMNS (default to 80 if undefined)
    local width="${COLUMNS:-80}"

    printf "%${width}s\n" "█████╗ ██████╗  █████╗ ██╗  ██╗      ██╗    ██████╗██╗  ██╗"
    printf "%${width}s\n" "██╔══██╗██╔══██╗██╔══██╗██║  ██║      ██║   ██╔════╝██║  ██║"
    printf "%${width}s\n" "███████║██████╔╝██║  ╚═╝███████║█████╗██║   ╚█████╗ ███████║"
    printf "%${width}s\n" "██╔══██║██╔══██╗██║  ██╗██╔══██║╚════╝██║    ╚═══██╗██╔══██║"
    printf "%${width}s\n" "██║  ██║██║  ██║╚█████╔╝██║  ██║      ██║██╗██████╔╝██║  ██║"
    printf "%${width}s\n" "╚═╝  ╚═╝╚═╝  ╚═╝ ╚════╝ ╚═╝  ╚═╝      ╚═╝╚═╝╚═════╝ ╚═╝  ╚═╝"
    printf "%${width}s\n" "█▄▄ █▄█   ▄▄   ▄▀█ █▀▄ █ ▀█▀ █▄█ ▄▀█ █▀ ▀█▀ █▀█ █▀▄▀█ ▄▀█ █▀█ █▄▄ ▀▀█"
    printf "%${width}s\n" "█▄█  █         █▀█ █▄▀ █  █   █  █▀█ ▄█  █  █▄█ █ ▀ █ █▀█ █▀▄ █▄█   █"
    echo
}


