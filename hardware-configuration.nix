# ЗАГЛУШКА для тестування в VM.
# На реальному ноутбуці цей файл генерується сам (nixos-generate-config).
# У VM замініть на справжній:
#   doas nixos-generate-config --show-hardware-config > /etc/nixos/hardware-configuration.nix
# Перевірте мітки дисків: ls -l /dev/disk/by-label/
{ config, lib, pkgs, modulesPath, ... }:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  # Драйвери для типового VM (QEMU / Virt-Manager / VirtualBox / VMware)
  boot.initrd.availableKernelModules = [
    "ahci"
    "xhci_pci"
    "nvme"
    "usb_storage"
    "sd_mod"
    "sr_mod"
    "virtio_pci"
    "virtio_blk"
    "virtio_scsi"
    "sdhci"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

  # Мітки за замовчуванням інсталятора NixOS; у VM з EFI розділ /boot — ESP
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
  };

  swapDevices = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
