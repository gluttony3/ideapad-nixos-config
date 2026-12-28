{ config, pkgs, lib, ... }:

let
  user = "user";

  # --- Зовнішні модулі (не з nixpkgs) ---
  # Було (заглушки "https://github.com" — збірка падала):
  #   helium-module    = (import (fetchTarball "https://github.com")).nixosModules.default;
  #   nix-index-module = (import (fetchTarball "https://github.com")).nixosModules.nix-index;
  helium-tarball = fetchTarball "https://github.com/oxcl/nix-flake-helium-browser/archive/main.tar.gz";
  nix-index-tarball = fetchTarball "https://github.com/nix-community/nix-index-database/archive/main.tar.gz";

  # У цих репозиторіях немає default.nix з outputs, тому імпортуємо самі файли модулів:
  #   oxcl/nix-flake-helium-browser -> modules/nixos/default.nix (опції programs.helium.{enable,flags,...})
  #   nix-community/nix-index-database -> nixos-module.nix (опції programs.nix-index-database.*)
  helium-module = import "${helium-tarball}/modules/nixos";
  nix-index-module = import "${nix-index-tarball}/nixos-module.nix";
in
{
  imports = [
    ./hardware-configuration.nix
    helium-module
    nix-index-module
  ];

  # --- 1. ЗАГРУЗЧИК (systemd-boot без GRUB) ---
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 5;
  };
  boot.loader.efi.canTouchEfiVariables = true;

  # --- 2. ЖЕЛЕЗО: Lenovo IdeaPad Slim 3 15ABR8 (AMD Ryzen 7030U) ---
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.kernelParams = [
    "amd_pstate=active" # Плавне керування частотами Ryzen (тиша та автономність)
    "iommu=pt"          # Оптимізація периферії (Bluetooth/Wi-Fi на RTL8852BE)
    # Прибрано i8042.reset / i8042.nomux=1 та unbind/bind-хуки powerManagement:
    # баг "мертвої клавіатури після сну" на 15ABR8 вилікувано самим ядром
    # (фікс amd_pmc, Linux 7.2+ та LTS 6.18.40+/6.12.97+ — у тебе linuxPackages_latest = 7.4)
  ];

  # Стабільність Wi-Fi на чипах Realtek RTL8852BE (ArchWiki для 15ABR8/16ABR8)
  boot.extraModprobeConfig = ''
    options rtw89_pci disable_aspm_l1=y disable_aspm_l1ss=y
    options rtw89_core disable_ps_mode=y
  '';

  hardware.cpu.amd.updateMicrocode = true;
  hardware.enableRedistributableFirmware = true;
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # --- 3. МАКСИМАЛЬНА ШВИДКІСТЬ ТА МІНІМАЛЬНИЙ ЗНОС NVMe SSD (ext4 + zram) ---
  fileSystems."/".options = [ "noatime" "commit=60" ];

  # Прямий доступ до черги NVMe без зайвого програмного планувальника
  # + вимкнення вбудованої клавіатури (користувач використовує лише зовнішню)
  services.udev.extraRules = ''
    ACTION=="add|change", KERNEL=="nvme[0-9]*n[0-9]*", ATTR{queue/scheduler}="none"

    # Вбудована клавіатура AT Translated Set 2 (i8042/atkbd) ігнорується libinput:
    # GNOME/GDM/будь-яка Wayland-сесія не бачать її натискань.
    # Зовнішні USB/Bluetooth-клавіатури не зачіпаються (інше ім'я пристрою).
    # Повернення: видали цей рядок, nixos-rebuild switch + reboot.
    ACTION=="add|change", KERNEL=="event*", ATTRS{name}=="AT Translated Set 2 keyboard", ENV{LIBINPUT_IGNORE_DEVICE}="1"
  '';

  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  # Оптимізація кешу запису на SSD та роботи zram у RAM
  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.page-cluster" = 0;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
    "vm.dirty_background_bytes" = 67108864;  # 64 МБ: плавний фоновий запис на SSD
    "vm.dirty_bytes" = 268435456;            # 256 МБ: без фризів при скиданні кешу
  };

  services.fstrim.enable = true;

  nix.settings = {
    auto-optimise-store = true;
    experimental-features = [ "nix-command" "flakes" ];
    max-jobs = "auto";
    trusted-users = [ "root" user ];
  };

  programs.nh = {
    enable = true;
    clean = {
      enable = true;
      dates = "weekly"; # у 26.11 так називається опція (раніше — interval)
      extraArgs = "--keep-since 4d --keep 3";
    };
  };

  # Автоматичний звіт nvd diff при кожному оновленні (up)
  system.activationScripts.diff = {
    supportsDryActivation = true;
    text = ''
      if [ -e /run/current-system ]; then
        ${pkgs.nvd}/bin/nvd --nix-bin-dir=${pkgs.nix}/bin diff /run/current-system "$systemConfig"
      fi
    '';
  };

  # Запуск будь-яких програм без встановлення через кому (, назва_програми)
  programs.nix-index-database.comma.enable = true;

  nixpkgs.config.allowUnfree = true;

  # --- 4. СУМІСНІСТЬ ДЛЯ UV / PYTHON ТА ЗВИЧАЙНИХ БІНАРНИКІВ ---
  environment.localBinInPath = true;
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      stdenv.cc.cc.lib
      zlib
      openssl
      libffi
      glib
    ];
  };

  # --- 5. МЕРЕЖА, TAILSCALE, ЧАС ТА ЛОКАЛЬ ---
  networking.hostName = "ideapad";
  networking.networkmanager.enable = true;
  services.tailscale.enable = true;

  # SSH-сервер (постійний): порт 22 відкривається у брандмауері сам (openFirewall).
  # Парольний вхід для LAN/VM. Надалі для безпеки можна перейти на ключі:
  #   PasswordAuthentication = false + services.openssh.settings.AuthorizedKeysFile
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = true;
    };
  };

  time.timeZone = "Europe/Kyiv";
  i18n.defaultLocale = "uk_UA.UTF-8";

  services.xserver.xkb = {
    layout = "us,ua";
    variant = "";
  };

  # --- 6. DOAS ЗАМІСТЬ SUDO ---
  security.sudo.enable = false;
  security.doas = {
    enable = true;
    extraRules = [{
      groups = [ "wheel" ];
      keepEnv = true;
      persist = true;
    }];
  };

  # --- 7. ЧИСТИЙ WAYLAND ТА НАЛАШТУВАННЯ GNOME (РОЗКЛАДКИ US/UA + ALT+SHIFT) ---
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    QT_QPA_PLATFORM = "wayland;xcb";
    GDK_BACKEND = "wayland,x11,*";
    SDL_VIDEODRIVER = "wayland,x11";
    CLUTTER_BACKEND = "wayland";
    MOZ_ENABLE_WAYLAND = "1";
    NIXPKGS_ALLOW_UNFREE = "1";
  };

  programs.dconf.profiles.user.databases = [{
    settings = {
      "org/gnome/mutter" = {
        # autostart-xwayland прибрано (видалено з mutter ще у 2021, on-demand XWayland тепер дефолт)
        experimental-features = [
          "scale-monitor-framebuffer" # дробовий масштаб на Wayland
          "autoclose-xwayland"        # закривати Xwayland, коли немає клієнтів
        ];
      };
      "org/gnome/desktop/input-sources" = {
        sources = [
          (lib.gvariant.mkTuple [ "xkb" "us" ])
          (lib.gvariant.mkTuple [ "xkb" "ua" ])
        ];
      };
      "org/gnome/desktop/wm/keybindings" = {
        switch-input-source = [ "<Alt>Shift_L" "<Shift>Alt_L" ];
        switch-input-source-backward = [ "<Alt>Shift_R" "<Shift>Alt_R" ];
      };
    };
  }];

  # --- 8. GNOME, АВТОЛОГІН ТА ЖИВЛЕННЯ НОУТБУКА ---
  services.displayManager = {
    gdm.enable = true;
    defaultSession = "gnome";
    autoLogin = {
      enable = true;
      user = user;
    };
  };
  services.desktopManager.gnome.enable = true;
  services.power-profiles-daemon.enable = true;
  services.printing.enable = true;

  environment.gnome.excludePackages = with pkgs; [
    gnome-tour
    epiphany
    geary
    totem
    yelp
    gnome-music
    gnome-contacts
    gnome-weather
    gnome-maps
    simple-scan
  ];

  # --- 9. ШРИФТИ ---
  fonts = {
    enableDefaultPackages = true;
    packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
      liberation_ttf
      nerd-fonts.jetbrains-mono
    ];
    fontconfig.defaultFonts = {
      sansSerif = [ "Noto Sans" ];
      serif = [ "Noto Serif" ];
      monospace = [ "JetBrainsMono Nerd Font" ];
      emoji = [ "Noto Color Emoji" ];
    };
  };

  # --- 10. ЗВУК (PipeWire) ТА BLUETOOTH ---
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
  hardware.bluetooth.enable = true;

  # --- 11. ІГРИ (Steam + Heroic) ТА БРАУЗЕР HELIUM ---
  programs.steam = {
    enable = true;
    gamescopeSession.enable = true;
  };
  programs.gamemode.enable = true;

  programs.helium = {
    enable = true;
    flags = [ "--ozone-platform-hint=auto" ];
  };

  # --- 12. FLATPAK ВІД ІМЕНІ USER (БЕЗ ROOT) ТА DISTROBOX ---
  services.flatpak.enable = true;

  systemd.user.services.flatpak-user-setup = {
    description = "Setup user Flatpak remotes and Wayland overrides";
    wantedBy = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [ pkgs.flatpak ];
    script = ''
      flatpak override --user --socket=wayland --socket=fallback-x11 \
        --env=ELECTRON_OZONE_PLATFORM_HINT=auto \
        --env=QT_QPA_PLATFORM="wayland;xcb" \
        --env=MOZ_ENABLE_WAYLAND=1 || true
      flatpak remote-add --user --if-not-exists flathub https://flathub.org || true
      # Було: https://freesmlauncher.org (сайт, не ostree-репозиторій — remote-add падав)
      flatpak remote-add --user --if-not-exists freesmlauncher https://flatpak.freesmlauncher.org/freesmlauncher.flatpakrepo || true
      # Встановлення лаунчера — ОДИН раз вручну (ідемпотентне, але при кожному вході гальмує):
      #   fadd org.freesmlauncher.FreesmLauncher
    '';
  };

  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    defaultNetwork.settings.dns_enabled = true;
  };

  # --- 13. КОРИСТУВАЧ, FISH ТА ВБУДОВАНА ШПАРГАЛКА (help) ---
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set fish_greeting

      function nix-add --description "Встановити пакет Nix для користувача (без root)"
        if test (count $argv) -eq 0
          echo "Використання: nix-add <назва_пакета>"
          return 1
        end
        for pkg in $argv
          nix profile install --impure "nixpkgs#$pkg"
        end
      end

      function nix-del --description "Видалити пакет Nix користувача"
        if test (count $argv) -eq 0
          echo "Використання: nix-del <назва_пакета>"
          return 1
        end
        nix profile remove $argv
      end

      function ch --description "Перейти на актуальний канал NixOS (або вкажи версію: ch 27.05)"
        set -l ver $argv[1]
        if test -z "$ver"
          # Без аргументу — визначаємо останній випущений стабільний реліз за датою
          set -l y (math (date +%Y) - 2000)
          set -l m (date +%-m)
          if test $m -ge 11
            set ver "$y.11"
          else if test $m -ge 5
            set ver "$y.05"
          else
            set ver (math $y - 1)".11"
          end
        end
        echo "Канал: nixos-$ver"
        doas nix-channel --add https://nixos.org/channels/nixos-$ver nixos && doas nix-channel --update
      end

      function help --description "Показати шпаргалку по командах системи"
        set_color --bold cyan
        echo "=== ШПАРГАЛКА ПО ТВОЇЙ NIXOS (Lenovo IdeaPad Slim 3) ==="
        set_color normal

        set_color --bold yellow
        echo -e "\n1. Керування системою (configuration.nix):"
        set_color normal
        echo "  up                  - Застосувати зміни конфігу + показати звіт оновлень (nvd diff)"
        echo "  clean               - Очистити старі пакети (завжди залишає 3 останні збірки)"
        echo "  ch                  - Перейти на актуальний канал NixOS (сам визначить, або вкажи: ch 27.05)"
        echo "  doas micro /etc/nixos/configuration.nix - Редагувати системний конфіг"

        set_color --bold yellow
        echo -e "\n2. Програми Nix від імені USER (без root):"
        set_color normal
        echo "  , <програма>        - Запустити будь-яку програму ОДИН РАЗ без встановлення (напр.: , yt-dlp)"
        echo "  nix-add <пакет>     - Встановити пакет собі в профіль (коротко: nadd <пакет>)"
        echo "  nix-del <пакет>     - Видалити свій пакет (коротко: ndel <пакет>)"
        echo "  nix-list            - Список встановлених тобою пакетів"
        echo "  nix-up              - Оновити всі твої пакети користувача"

        set_color --bold yellow
        echo -e "\n3. Flatpak (ставляться в домашню папку без root):"
        set_color normal
        echo "  fadd <id_додатка>   - Встановити програму з Flathub від user"
        echo "  fdel <id_додатка>   - Видалити Flatpak-програму"
        echo "  fup                 - Оновити всі Flatpak-програми"

        # Було (один рядок — set_color отримував "echo" як колір і падав):
        #   set_color --bold yellow echo -e "\n4. Контейнери ..."
        set_color --bold yellow
        echo -e "\n4. Контейнери Distrobox (Ubuntu / Fedora / Arch без root):"
        set_color normal
        echo "  distrobox create -n ubuntu -i ubuntu:24.04  - Створити контейнер Ubuntu"
        echo "  distrobox enter ubuntu                      - Зайти в контейнер"
        echo "  distrobox-export --app <назва>              - Додати програму з контейнера в меню GNOME"

        set_color --bold yellow
        echo -e "\n5. Розробка та мережа:"
        set_color normal
        echo "  uv run script.py / uv add   - Python через uv"
        echo "  bun / pnpm / node           - JavaScript рантайми та менеджери"
        echo "  doas tailscale up           - Підключити ноутбук до твоєї мережі Tailscale"
        echo "  xlsclients                  - Перевірити, які вікна працюють через XWayland (порожньо = чистий Wayland)"
        echo ""
      end
    '';

    shellAliases = {
      up = "nh os switch --elevation-strategy doas";
      clean = "nh clean all --keep 3";
      nadd = "nix-add";
      ndel = "nix-del";
      nix-list = "nix profile list";
      nix-up = "nix profile upgrade '.*'";
      fadd = "flatpak install --user flathub";
      fdel = "flatpak uninstall --user";
      fup = "flatpak update --user";
      cheatsheet = "help";
    };
  };

  users.users.${user} = {
    isNormalUser = true;
    shell = pkgs.fish;
    extraGroups = [ "networkmanager" "wheel" ];
  };

  # --- 14. ВСІ ВАШІ ПРОГРАМИ, РОЗРОБКА ТА УТИЛІТИ ---

  environment.systemPackages = with pkgs; [
    # Розробка: Python (uv) та JavaScript
    uv
    nodejs
    pnpm
    bun
    # Ваш список програм
    ayugram-desktop
    vscodium
    heroic
    onlyoffice-desktopeditors
    opencode
    proton-vpn
    # Відео, фото, PDF та повсякденні файли
    celluloid
    ffmpeg
    loupe
    gthumb
    papers
    file-roller
    fragments
    resources
    ffmpegthumbnailer
    # Зручність GNOME та контейнери
    gnome-tweaks
    gnome-extension-manager # Було: extension-manager (такої назви немає в nixpkgs)
    distrobox
    nvd
    # Базові консольні інструменти
    git
    curl
    micro
    btop
    fastfetch
    unzip
    p7zip
    wl-clipboard
  ];

  system.stateVersion = "25.11";
}
