#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# Ensure we run under bash and as root
# if [[ "$(id -u)" -ne 0 ]]; then
#     echo "This installer must be run as root." >&2
#     exit 1
# fi

# Use working directory where definitions/packages live, or adjust as needed
WORKDIR="${WORKDIR:-$(pwd)}"
cd "$WORKDIR"

# Fetch helper files (fail fast on network error)
_fetch() {
    local url="$1" out="$2"
    if ! curl -fsSL "$url" -o "$out"; then
        echo "Failed to download $url" >&2
        exit 1
    fi
}

# Download modules and packages if missing
for mod in ui.sh disk.sh system.sh packages.sh tui.sh; do
    [[ -f $mod ]] || _fetch "https://raw.githubusercontent.com/adityastomar67/arch-installer/refs/heads/main/src/$mod" "$mod"
done

# Load functions/variables into current shell for interactive steps
source ./ui.sh
source ./disk.sh
source ./system.sh
source ./packages.sh
source ./tui.sh

# Interactive/host-side steps
header
setup_variables    # collects ROOT_DEVICE, DE, USR, PASSWD, etc.

_info "Starting automated installation... output will be logged to /var/log/arch-installer.log"
{
configure_pacman   # optional pre-chroot tweaks if you want on live system
update_keyring
partition_and_mount
install_base       # pacstrap -> populates /mnt

# ---- Prepare files that must exist inside chroot
# Write the correct files into /mnt so inside-chroot sourcing works.
# Order matters
install -m 644 ui.sh /mnt/ui.sh
install -m 644 disk.sh /mnt/disk.sh
install -m 644 system.sh /mnt/system.sh
install -m 644 packages.sh /mnt/packages.sh

# ---- Enter the chroot and run the rest inside the target system
# Use absolute paths inside chroot to avoid ambiguity
arch-chroot /mnt /bin/bash -e <<'CHROOT_EOF'
set -euo pipefail
# Source helper files in the order we expect
source /ui.sh
source /disk.sh
source /system.sh
source /packages.sh
source /run/vars.sh

# Now run the in-chroot steps
configure_pacman      # re-run inside installed system
setup_network
prepare_system
setup_users
prepare_gui
install_applications
enable_services
install_dotfiles

# leave chroot
CHROOT_EOF

# Copy log to new system before unmounting
mkdir -p /mnt/var/log
cp /var/log/arch-installer.log /mnt/var/log/arch-installer.log || true

} 2>&1 | tee /var/log/arch-installer.log

# ---- cleanup & reboot
rm -fv /mnt/ui.sh /mnt/disk.sh /mnt/system.sh /mnt/packages.sh || true

# Unmount politely
umount -R /mnt || {
    echo "Unmount failed — you may need to unmount manually." >&2
}

echo "Installation finished. Reboot now? (y/N)"
read -r REBOOT
if [[ "${REBOOT,,}" == "y" ]]; then
    reboot
else
    echo "Reboot skipped. You can reboot manually when ready."
fi
