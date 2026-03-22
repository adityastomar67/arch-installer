#!/usr/bin/env bash
# ---------------- helpers for device selection ------------------------------
# list devices via lsblk in a nice, parseable way (name + rest)
_list_devices() {
    local  ="$1"
    if [[ "$type" == "disk" ]]; then
        lsblk -dn -o NAME,SIZE,MODEL 2>/dev/null | sed 's/  */ /g'
    else
        lsblk -dn -o NAME,SIZE,MOUNTPOINT 2>/dev/null | sed 's/  */ /g'
    fi
}

# choose_partition "prompt" type(disk|part) allow_none(yes|no)
choose_partition() {
    local prompt="$1"
    local type="$2"
    local allow_none="${3:-no}"
    local -a raw
    mapfile -t raw < <(_list_devices "$type")
    
    if ((${#raw[@]} == 0)); then
        _warn "No devices found for type: $type"
        return 1
    fi

    local -a menu_opts=()
    if [[ "$allow_none" == "yes" ]]; then
        menu_opts+=("None" "Skip this partition")
    fi
    for line in "${raw[@]}"; do
        local name="${line%% *}"
        local rest="${line#${name}}"
        rest="${rest#" "}"
        menu_opts+=("$name" "$rest")
    done

    # show menu
    local choice
    choice=$(tui_menu "Partition Selection" "$prompt" "${menu_opts[@]}")

    if [[ $? -ne 0 ]]; then
        return 1
    fi

    if [[ "$choice" == "None" ]]; then
        echo "None"
        return 0
    fi
    echo "/dev/${choice}"
    return 0
}


# ------------------------------------------------------------
# partition_and_mount, partition_and_mount_uefi, partition_and_mount_bios
# Purpose: Partition the selected ROOT_DEVICE and mount filesystems at /mnt
# Notes :
#  - Requires root
#  - Uses sgdisk for GPT/UEFI partitioning and sfdisk for a minimal BIOS layout
#  - Automatically finds created partitions via lsblk (works for nvme/pci names)
#  - Creates mountpoints: /mnt, /mnt/boot (UEFI), /mnt/Storage, /mnt/Windows (optional)
#  - Optionally refreshes mirrorlist using reflector if available
# ------------------------------------------------------------

partition_and_mount() {
    # Ensure running as root
    if [[ $EUID -ne 0 ]]; then
        _error "partition_and_mount must be run as root."
        return 1
    fi

    # Validate ROOT_DEVICE
    if [[ -z "${ROOT_DEVICE:-}" ]]; then
        _error "ROOT_DEVICE not set. Aborting partition step."
        return 1
    fi
    if [[ ! -b "$ROOT_DEVICE" ]]; then
        _error "Root device '$ROOT_DEVICE' is not a block device."
        return 1
    fi

     # check for required tools
    for cmd in sgdisk mkfs.fat mkfs.ext4 wipefs partprobe lsblk mount mkdir; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            _error "Required command '$cmd' not found. Install it and retry."
            return 1
        fi
    done

    _info "Detected firmware: checking for UEFI..."
    if [[ -d /sys/firmware/efi/efivars ]]; then
        UEFI=y
        _info "System appears to be UEFI. Running UEFI partitioning."
        partition_and_mount_uefi || return 1
    else
        UEFI=n
        _info "System appears to be BIOS. Running legacy partitioning."
        partition_and_mount_bios || return 1
    fi

     # optional: refresh mirrorlist if reflector is available
    if command -v reflector >/dev/null 2>&1; then
        _info "Refreshing mirrorlist with reflector..."
        reflector --latest 20 --sort rate --save /etc/pacman.d/mirrorlist 2>/dev/null && _success "Mirrorlist updated."
    else
        _info "reflector not installed; skipping mirrorlist refresh."
    fi

    # Record firmware type for later steps
    # ensure vars.sh exists and contains UEFI value (overwrite or append)
    if [[ -w /run/vars.sh ]]; then
        # Remove existing UEFI line if present then append
        sed -i '/^UEFI=/d' /run/vars.sh 2>/dev/null || true
        echo "UEFI=$UEFI" >> /run/vars.sh
    fi

    _success "Partitioning and mount step finished."
}

# # ---------------- UEFI partitioner: create GPT with EFI + ROOT ------------

# ---------------- Shared helpers ----------------

# Wipe any existing signatures (non-fatal if wipefs complains)
_wipe_device() {
    local dev="$1"
    _info "Wiping filesystem signatures on ${dev} (this will destroy data!)"
    wipefs --all --force "$dev" || _warn "wipefs returned non-zero; continuing with caution..."
}

# Ensure kernel sees new partitions
_rescan_parts() {
    local dev="$1"
    partprobe "$dev" >/dev/null 2>&1 || true
    udevadm settle
}

# Populate global array DETECTED_PARTS with children of a device (handles nvme 'p')
_detect_parts() {
    local dev="$1"
    mapfile -t DETECTED_PARTS < <(lsblk -ln -o NAME -r "$dev" | tail -n +2)
}

# Mount helper with mkdir -p + error handling
_mount_to() {
    local src="$1" dst="$2"
    _info "Mounting ${src} to ${dst}"
    mkdir -p "$dst"
    mount "$src" "$dst" || { _warn "Failed to mount ${src} to ${dst}"; return 1; }
}

# Format filesystems with consistent messages
_mkfs_fat32() { local p="$1"; _info "Formatting ${p} (FAT32)"; mkfs.fat -F32 "$p" >/dev/null || { _error "mkfs.fat failed on ${p}"; return 1; }; }
_mkfs_ext4()  { local p="$1" label="$2"; _info "Formatting ${p} (ext4, label=${label})"; mkfs.ext4 -F -L "$label" "$p" >/dev/null || { _error "mkfs.ext4 failed on ${p}"; return 1; }; }

# Optional mounts block (Storage/Windows)
_mount_optional_devices() {
    if [[ -n "${STRG_DEVICE:-}" ]]; then
        if [[ -b "$STRG_DEVICE" ]]; then
            _info "Mounting storage device ${STRG_DEVICE} to /mnt/Storage"
            _mount_to "$STRG_DEVICE" /mnt/Storage || _warn "Failed to mount ${STRG_DEVICE} to /mnt/Storage"
        else
            _warn "STRG_DEVICE '${STRG_DEVICE}' is not a block device; skipping Storage mount"
        fi
    fi

    if [[ -n "${WIN_DEVICE:-}" ]]; then
        if [[ -b "$WIN_DEVICE" ]]; then
            _info "Mounting Windows partition ${WIN_DEVICE} to /mnt/Windows"
            _mount_to "$WIN_DEVICE" /mnt/Windows || _warn "Failed to mount ${WIN_DEVICE} to /mnt/Windows"
        else
            _warn "WIN_DEVICE '${WIN_DEVICE}' is not a block device; skipping Windows mount"
        fi
    fi
}


# ---------------- UEFI partitioner: create GPT with EFI + ROOT ------------
partition_and_mount_uefi() {
    local dev="$ROOT_DEVICE"
    local efi_size="512M"   # EFI partition size
    local efi_type="ef00"   # GPT type code for EFI System
    local label_root="ROOT"

    _wipe_device "$dev"

    _info "Creating GPT layout on ${dev}: EFI ${efi_size} + root (remaining)"
    sgdisk --clear --mbrtogpt --zap-all "$dev" >/dev/null 2>&1 || true
    sgdisk -o "$dev" >/dev/null 2>&1
    sgdisk -n 1:0:+${efi_size} -t 1:${efi_type} -c 1:"EFI" "$dev" >/dev/null 2>&1
    sgdisk -n 2:0:0            -t 2:8300       -c 2:"${label_root}" "$dev" >/dev/null 2>&1

    _rescan_parts "$dev"
    _detect_parts "$dev"
    if ((${#DETECTED_PARTS[@]} < 2)); then
        _error "Failed to detect new partitions on ${dev}."
        return 1
    fi

    local efi_part="/dev/${DETECTED_PARTS[0]}"
    local root_part="/dev/${DETECTED_PARTS[1]}"

    if [[ "${ENCRYPT_LUKS:-no}" == "yes" ]]; then
        _info "Encrypting root partition $root_part with LUKS..."
        printf '%s' "$LUKS_PASS" | cryptsetup luksFormat --type luks2 "$root_part" - || return 1
        printf '%s' "$LUKS_PASS" | cryptsetup open "$root_part" cryptroot - || return 1
        local luks_uuid
        luks_uuid="$(blkid -s UUID -o value "$root_part")"
        echo "export LUKS_UUID=\"$luks_uuid\"" >> /run/vars.sh
        root_part="/dev/mapper/cryptroot"
    fi

    _mkfs_fat32 "$efi_part" || return 1

    if [[ "${ROOT_FS:-ext4}" == "btrfs" ]]; then
        _info "Formatting ${root_part} (btrfs, label=${label_root})"
        mkfs.btrfs -f -L "${label_root}" "$root_part" >/dev/null || return 1
    
        _mount_to "$root_part" /mnt || return 1
        _info "Creating BTRFS subvolumes..."
        btrfs subvolume create /mnt/@ >/dev/null 2>&1
        btrfs subvolume create /mnt/@home >/dev/null 2>&1
        btrfs subvolume create /mnt/@log >/dev/null 2>&1
        btrfs subvolume create /mnt/@pkg >/dev/null 2>&1
        umount /mnt
    
        _info "Mounting BTRFS subvolumes..."
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@ "$root_part" /mnt || return 1
        mkdir -p /mnt/{home,var/log,var/cache/pacman/pkg,boot}
        _mount_to "$efi_part"  /mnt/boot || return 1
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@home "$root_part" /mnt/home || return 1
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@log "$root_part" /mnt/var/log || return 1
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@pkg "$root_part" /mnt/var/cache/pacman/pkg || return 1
    else
        _mkfs_ext4  "$root_part" "${label_root}" || return 1
        _mount_to "$root_part" /mnt || { _error "Failed to mount ${root_part} to /mnt"; return 1; }
        _mount_to "$efi_part"  /mnt/boot || { _error "Failed to mount ${efi_part} to /mnt/boot"; return 1; }
    fi

    _mount_optional_devices
    _success "UEFI partitioning and mounting done."
}

# ---------------- BIOS partitioner: single partition for root -------------
partition_and_mount_bios() {
    local dev="$ROOT_DEVICE"
    local label_root="ROOT"

    _wipe_device "$dev"

    _info "Creating single partition on ${dev} that spans the whole disk (BIOS/legacy)"
    printf 'label: dos\nlabel-id: 0x%08x\n, , L\n' "$RANDOM" | sfdisk --wipe always --wipe-partitions always "$dev" >/dev/null 2>&1

    _rescan_parts "$dev"
    _detect_parts "$dev"
    if ((${#DETECTED_PARTS[@]} < 1)); then
        _error "Failed to detect new partition on ${dev}."
        return 1
    fi

    local root_part="/dev/${DETECTED_PARTS[0]}"

    if [[ "${ENCRYPT_LUKS:-no}" == "yes" ]]; then
        _info "Encrypting root partition $root_part with LUKS..."
        printf '%s' "$LUKS_PASS" | cryptsetup luksFormat --type luks2 "$root_part" - || return 1
        printf '%s' "$LUKS_PASS" | cryptsetup open "$root_part" cryptroot - || return 1
        local luks_uuid
        luks_uuid="$(blkid -s UUID -o value "$root_part")"
        echo "export LUKS_UUID=\"$luks_uuid\"" >> /run/vars.sh
        root_part="/dev/mapper/cryptroot"
    fi

    if [[ "${ROOT_FS:-ext4}" == "btrfs" ]]; then
        _info "Formatting ${root_part} (btrfs, label=${label_root})"
        mkfs.btrfs -f -L "${label_root}" "$root_part" >/dev/null || return 1
    
        _mount_to "$root_part" /mnt || return 1
        _info "Creating BTRFS subvolumes..."
        btrfs subvolume create /mnt/@ >/dev/null 2>&1
        btrfs subvolume create /mnt/@home >/dev/null 2>&1
        btrfs subvolume create /mnt/@log >/dev/null 2>&1
        btrfs subvolume create /mnt/@pkg >/dev/null 2>&1
        umount /mnt
    
        _info "Mounting BTRFS subvolumes..."
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@ "$root_part" /mnt || return 1
        mkdir -p /mnt/{home,var/log,var/cache/pacman/pkg}
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@home "$root_part" /mnt/home || return 1
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@log "$root_part" /mnt/var/log || return 1
        mount -o noatime,compress=zstd,space_cache=v2,subvol=@pkg "$root_part" /mnt/var/cache/pacman/pkg || return 1
    else
        _mkfs_ext4 "$root_part" "${label_root}" || return 1
        _mount_to "$root_part" /mnt || { _error "Failed to mount ${root_part} to /mnt"; return 1; }
    fi

    _mount_optional_devices
    _success "BIOS partitioning and mounting done."
}


