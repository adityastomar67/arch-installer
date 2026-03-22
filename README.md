# Arch Linux Automated Installer

A fully automated, modular, and highly polished Arch Linux installation script featuring a beautiful Text User Interface (TUI), advanced filesystem support, and secure encryption.

## ✨ Features

- **Eye-Candy TUI**: Powered by `dialog`, offering completely intuitive scrollable menus, toggles, and distinct, secure password fields.
- **Advanced Filesystems**: Native support for **BTRFS** with automatic optimal subvolume creation (`@`, `@home`, `@log`, `@pkg`) for snapshotting.
- **Full Disk Encryption**: Optional **LUKS2 block encryption** for your root partition to permanently secure your system.
- **Fully Modular Architecture**: Clean, component-based backend structure (`src/ui.sh`, `src/disk.sh`, `src/system.sh`) for unmatched readability and hackability.
- **Zero Disk Leakage**: Passwords and encryption keys are stored purely in RAM (`/run`) during the installation phase and never touch the formatted drive's blocks.
- **Desktop Environments & Gaming**: One-click driver detection, gaming setups, and deployment for over 10 different desktop environments.
- **Robust Logging**: Complete `pacstrap` and `chroot` deployment logs are automatically saved directly to `/var/log/arch-installer.log` on your newly installed system for easy troubleshooting.

## 🚀 Usage

Boot into the Arch Linux Live ISO, ensure you have an active internet connection, and run the main entry point:

```bash
# Fetch and run the installer
bash <(curl -fsSL https://raw.githubusercontent.com/adityastomar67/arch-installer/refs/heads/main/install.sh)
```

### 🛠️ Interactive Setup Flow
The TUI wizard will smoothly guide you through configuring your new system interactively:
1. **Disk Selection:** Select the target disk to completely wipe and format.
2. **Mount Points:** (Optional) Select existing Windows or extra Storage partitions to mount natively.
3. **User Creation:** Set Username, Password, and System Hostname.
4. **Filesystem Choice:** Toggle between **BTRFS** (recommended) or Ext4.
5. **Encryption Setup:** Toggle LUKS Full-Disk Encryption and set a passphrase.
6. **Desktop Environment:** Pick your preferred Desktop Environment out of a comprehensive menu.

Once the setup summary is confirmed, the script takes over—partitioning, mounting, pacstrapping, and seamlessly configuring the internal `chroot` system completely unattended!

## 💻 Development

Because this installer is modular, you can easily tweak features or add functionality by modifying scripts in the `src/` directory:
- **`src/tui.sh`**: Adjust dialog logic wrappers, rendering, and modify the global `$DIALOG_BACKTITLE`.
- **`src/disk.sh`**: Modify formatting commands, partitioning defaults, or adjust BTRFS subvolume mount flags.
- **`src/system.sh`**: Edit timezone configurations, user permissions, `mkinitcpio` hooks, or GRUB defaults.
- **`src/packages.sh`**: Add or remove core libraries from base lists, general application arrays, or gaming stacks!