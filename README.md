# ideapad-nixos-config

NixOS-конфіг для **Lenovo IdeaPad Slim 3 15ABR8** (AMD Ryzen 7030U, Realtek Wi-Fi, GNOME Wayland, doas замість sudo).

Конфіг **не flake** (класичний `/etc/nixos/configuration.nix`). `nh` (алиас `up`) сам знаходить його через fallback `<nixpkgs/nixos>`.

| Файл | Призначення |
|---|---|
| `configuration.nix` | Основний конфіг (перевірений + виправлений, див. нижче) |

> `hardware-configuration.nix` у репозиторій **не входить** — він завжди генерується під конкретну машину
> (GUI-інсталятор робить це сам, або `nixos-generate-config --show-hardware-config`).

---

## Результати перевірки (27.12.2026, nixpkgs master + release-26.11)

### Виправлені помилки (валали збірку або роботу)

| # | Що було | Наслідок | Що стало |
|---|---|---|---|
| 1 | `fetchTarball "https://github.com"` (двічі, заглушки) | Помилка отримання на eval → збірка падала | Реальні репозиторії + імпорт підфайлів модулів |
| 2 | `services.journald.extraConfig = "SystemMaxUse=200M"` | **Видалено в NixOS 26.11** → `The option ... has been removed` | Прибрано з конфігу (див. «Лишено на твоє рішення» #5, якщо захочеш ліміт) |
| 3 | `extension-manager` у systemPackages | Такої назви немає в nixpkgs → `attribute 'extension-manager' missing` | `gnome-extension-manager` |
| 4 | `flatpak remote-add ... freesmlauncher https://freesmlauncher.org` | Це **сайт**, а не ostree-репозиторій: `remote-add`/`install` падали (маскувались `\|\| true`), лаунчер не ставився | `https://flatpak.freesmlauncher.org/freesmlauncher.flatpakrepo` (офіційний URL з README FreesmTeam) |
| 5 | `set_color --bold yellow echo -e "\n4. ..."` (один рядок) | `set_color` отримував `echo` як колір → помилка, заголовок розділу 4 не друкувався | Розбито на `set_color --bold yellow` + `echo -e ...` |
| 6 | `--- 14. ВСІ ВАШІ ПРОГРАМИ...` без `#` (у присланому тексті) | Синтаксична помилка Nix | Закоментовано `# --- 14. ...` |
| 7 | `./hardware-configuration.nix` в imports, файлу немає в репозиторії | Eval error у свіжому клоні | Файл генерується локально: інсталятором або `nixos-generate-config` (див. крок 2 нижче) |
| 8 | `programs.nh.clean.interval = "weekly"` | У NixOS 26.11 такої опції немає → `The option 'programs.nh.clean.interval' does not exist` (знайдено під час реального VM-тесту 28.12.2026) | `programs.nh.clean.dates = "weekly"` |

**Чому саме так імпортуються модулі** (пункт 1):
- `nix-community/nix-index-database` — `import <repo>` повертає функцію пакетів `{ pkgs }: ...` (це їх `default.nix`), а не outputs flakes → `.nixosModules` не існує. Правильно: `import "<tarball>/nixos-module.nix"` (самодостатній модуль).
- `oxcl/nix-flake-helium-browser` — `default.nix` у репозиторії взагалі немає → `import <repo>` падає. Правильно: `import "<tarball>/modules/nixos"`. Саме цей репозиторій відповідає твоїм опціям: `nixosModules.default` + `programs.helium.flags`.

### Перевірено й актуально (жодних змін не потребує)

- **nh**: `--elevation-strategy doas` валідний (nh ≥ 4.3; doas входить у список авто-детекту). Локально працює; [discussion #925](https://github.com/nix-community/nh/discussions/925) стосується лише SSH-деплою. `programs.nh.clean.extraArgs` — існує (діє лише на автосервіс, не на твій алиас `clean` — це очікувано).
- **GNOME**: `services.displayManager.{gdm,defaultSession,autoLogin}`, `services.desktopManager.gnome`, `programs.dconf.profiles.user.databases`, `lib.gvariant.mkTuple` — усі опції на місці.
- **Steam**: `programs.steam.gamescopeSession.enable` — існує (додає сесію `steam`).
- **nix-index/comma**: опція `programs.nix-index-database.comma.enable` — існує; `nix-index` у `systemPackages` немає (як і вимагає README — інакше конфлікт із врапером).
- **Пакети**: усі назви з `systemPackages` знайдені в nixpkgs (`uv`, `nodejs`, `pnpm`, `bun`, `ayugram-desktop`, `vscodium`, `heroic`, `onlyoffice-desktopeditors`, `opencode`, `proton-vpn`, `celluloid`, `ffmpeg`, `loupe`, `gthumb`, `papers`, `file-roller`, `fragments`, `resources`, `ffmpegthumbnailer`, `gnome-tweaks`, `gnome-extension-manager`, `distrobox`, `nvd`, `p7zip` тощо), а також `nerd-fonts.jetbrains-mono`, `noto-fonts-cjk-sans`.
- **Інше**: `nvd --nix-bin-dir=...` (валідний прапорець), `fish echo -e` (підтримується), `zramSwap` + `vm.swappiness=180` (сумісна пара), `virtualisation.podman.defaultNetwork.settings.dns_enabled` (актуально; Podman 6 у 26.11 додав `virtualisation.podman.dns` для кастомних мереж).
- **Freesm Launcher** — легітимний open-source форк Prism ([FreesmTeam/FreesmLauncher](https://github.com/FreesmTeam/FreesmLauncher), ~1k stars, GPLv3).

### Застосовано після обговорення (27.12.2026)

1. **Mutter**: `autostart-xwayland` (видалено з mutter ще у 2021) замінено на актуальні `scale-monitor-framebuffer` (дробовий масштаб Wayland) + `autoclose-xwayland` — перевірено по `org.gnome.mutter.gschema.xml.in` (main): валідні ніки зараз — лише вони два + `xwayland-native-scaling`.
2. **Прибрано `i8042.reset`, `i8042.nomux=1` і хуки `powerManagement.*Commands` (unbind/bind)** — див. дослідження нижче: ядро вже містить фікс, а хак був ризикований.
3. **Wi-Fi**: додано `options rtw89_core disable_ps_mode=y` (від випадкових зникнень RTL8852BE; мінус — трохи більше споживання Wi-Fi, прибери, якщо помітиш).
4. **`services.printing.enable = true`** (було `false`).
5. **`flatpak-user-setup`**: зі сервісу прибрано `flatpak install` (він виконувався при кожному вході) — лишились `override` + `remote-add`. Лаунчер ставиться один раз вручну: `fadd org.freesmlauncher.FreesmLauncher`.
6. **Helium**: `madebycli/helium-nix` **не існує** (404 на 27.12.2026 — моя попередня рекомендація була помилковою) → лишено `oxcl/nix-flake-helium-browser` (128★, активний, дає твою опцію `flags`). Альтернативи, якщо захочеш: [greyxp1/helium-flake](https://github.com/greyxp1/helium-flake) (`flags` + `preferences` + `extensions`, молодий) або [penal-colony/helium-nix](https://github.com/penal-colony/helium-nix) (збірка з джерел на інфраструктурі chromium nixpkgs — але це години збірки Chromium на ноутбуці).
7. **Вбудована клавіатура вимкнена** (ти використовуєш лише зовнішню): udev-правило ставить `LIBINPUT_IGNORE_DEVICE=1` на `AT Translated Set 2 keyboard` — GNOME/GDM/будь-яка Wayland-сесія її ігнорують, зовнішні USB/Bluetooth-клавіатури працюють як раніше. Це офіційний механізм [libinput](https://wayland.freedesktop.org/libinput/doc/latest/ignoring-devices.html). Обмеження: на рівні ядра (меню завантажувача, TTY, пробудження сну) натискання досі реєструються — якщо захочеш «мертво» навіть там, скажи (варіант: unbind драйвера `atkbd`, але це вже більш крихітний хак). Повернення — видалити рядок із `services.udev.extraRules`.
8. **SSH додано у конфіг**: `services.openssh.enable = true` (порт 22 сам відкривається в брандмауері, `PermitRootLogin = "no"`, парольний вхід). Він постійний — на відміну від тимчасового dropbear з one-liner'а (порт 2222, фаза до `switch`), як описано в розділі про SSH нижче.

### Лишено на твоє рішення

1. **`system.stateVersion = "25.11"`** — не міняй на існуючій системі (він «якорить» міграції). Але канал **25.11 уже EOL** — переходь на **nixos-26.11** (нині стабільний: GNOME 51, Nix 2.35, вийшов 03.12.2026). Для *нового* встановлення в VM постав значення з інсталятора (`26.11`). Перехід — одна команда: **`ch`** (fish-функція в конфігу: сама визначить актуальний стабільний канал і зробить `nix-channel --add/--update`) або з явною версією `ch 26.11`, далі `up`. Наступний перехід (26.11 EOL 30.06.2027) = знову просто `ch && up`.
2. **`NIXPKGS_ALLOW_UNFREE = "1"` у sessionVariables** — на `nixos-rebuild` не впливає (є `nixpkgs.config.allowUnfree`); потрібен хіба що для `nix shell --impure`. Можна прибрати.
3. **`fetchTarball` без `sha256`** — impure-оцінка (Nix перевіряє URL під час кожного rebuild). Вирішено лишити non-flake; якщо захочеш reproducibility — flakes + `flake.lock` або `sha256` до тарболів.
4. **`users.users.user` без пароля** — вирішено НЕ класти пароль у публічний репозиторій. Постав його в системі: `doas passwd` (потрібен для `doas persist` і входу в GDM по паролю).
5. **Ліміт журналу** — рядок прибрано; за замовчуванням journald сам обмежує журнал (до ~10% диска, максимум 4 ГБ). Якщо захочеш жорсткий ліміт, на 26.11 це робиться через `services.journald.settings.Journal.SystemMaxUse = "200M";`.
6. **BIOS** — у темах про 15ABR8 радять оновитись до **KYCN41WW** (баги сну/клавіатури частково лагодяться прошивкою).

### Дослідження: проблеми 15ABR8 (82XM) та що з ними (27.12.2026)

- **Клавіатура і lid switch «умирають» після сну** — відомий баг прошивки EC на Zen3-IdeaPad (15ABR8/16ABR8/14ABR8). Корінь — `amd_pmc` не дає EC часу перед s2idle. **Фікс влито в ядро**: 2.5-секундна затримка в `amd_pmc` у **Linux 7.2+** та LTS **6.6.145+, 6.12.97+, 6.18.40+** ([ArchWiki 16ABR8](https://wiki.archlinux.org/title/Lenovo_IdeaPad_Slim_3_16ABR8), [blog DanielGibson](https://blog.gibson.sh/2026/06/03/ideapad-linux/)). У конфігу `linuxPackages_latest` = **7.4** (станом на 27.12.2026) → фікс уже в системі, хаки `i8042` більше не потрібні.
  - *Якщо* коли-небудь поставиш старе ядро і проблема повернеться: `i8042.nopnp` рятує базову клавіатуру після **таймерного** пробудження (rtcwake), але **ламає Fn-клавіші**; або `options amd_pmc enable_stb=1`. Після звичайного сну (кришка/меню) з фіксом усе працює.
- **Wi-Fi RTL8852BE** (`10ec:b852`): `rtw89_pci disable_aspm_l1/l1ss=y` — **обов'язково** за ArchWiki для цієї моделі (у конфігу вже було ✓); для Bluetooth — `iommu=pt` ✓. Випадкові зникнення інтерфейсу (відомі випадки) лікуються `rtw89_core disable_ps_mode=y` (додано).
- **ACPI-помилка `AE_NOT_FOUND [_SB.PC00.LPCB.EC0.SNTM]`** під час сну — косметична, не пов'язана з клавіатурою; виправляється патчем ACPI-таблиці, але не обов'язково.

---

## Тестування на VM (через gh CLI)

### Вимоги до VM

- **UEFI** — обов'язково, бо використовується systemd-boot:
  - QEMU: `-bios OVMF.fd` / `--machine q35`
  - Virt-Manager: VM → Details → Firmware → **UEFI x86_64: /usr/share/edk2/ovmf/OVMF_CODE.fd**
  - VirtualBox: Settings → System → **Enable EFI**
- Мережа (eval тягне тарболи helium/nix-index та nixpkgs)
- В інсталяторі створи користувача **`user`** (або змініть змінну `user = "..."` у конфігу)

### Швидкий старт: одна команда (виконати у VM)

Скопіюй і встав у термінал **один** блок. Він:

1. тимчасово ставить `git` **і `dropbear`** через `nix-shell -p git dropbear` (нічого в системі назавжди не додає);
2. робить **бекап** твоєї `configuration.nix` → `configuration.nix.bak` (лише першого разу, повторні запуски бекап не чіпають);
3. клонує репозиторій у `/tmp/nixcfg` — якщо клонування спіткнеться (немає мережі), ланцюжок зупиняється і **старий конфіг лишається на місці**;
4. підміняє `/etc/nixos/configuration.nix` на конфіг з репо;
5. прибирає `/tmp/nixcfg` за собою;
6. **тимчасово піднімає SSH** (dropbear, **порт 2222** — щоб не конфліктувати з постійним openssh із конфігу після `switch`) і друкує адресу для підключення з твого хоста.

`hardware-configuration.nix` **не чіпається** (він вже правильний після інсталятора).

```bash
sudo nix-shell -p git dropbear --run '
test -f /etc/nixos/configuration.nix.bak || cp /etc/nixos/configuration.nix /etc/nixos/configuration.nix.bak &&
rm -rf /tmp/nixcfg &&
git clone --depth 1 https://github.com/gluttony3/ideapad-nixos-config /tmp/nixcfg &&
cp /tmp/nixcfg/configuration.nix /etc/nixos/configuration.nix &&
rm -rf /tmp/nixcfg &&
echo "OK: configuration.nix замінено (бекап: configuration.nix.bak)"
mkdir -p /tmp/vmssh
test -f /tmp/vmssh/hostkey || dropbearkey -t ed25519 -f /tmp/vmssh/hostkey >/dev/null
systemctl stop firewall || true
dropbear -r /tmp/vmssh/hostkey -w -p 2222 && echo "SSH готовий: ssh -p 2222 user@$(ip -4 -o addr show scope global | awk "{print \$4}" | cut -d/ -f1) (порт 2222, діє до перезавантаження)"
'
```

> ⚠️ Повторний запуск цієї команди **перезапише локальні правки** `configuration.nix` (бекап `.bak` при цьому лишається першим, оригінальним).

### SSH: тимчасовий (dropbear) і постійний (openssh)

**Фаза 1 — bootstrap (одна команда вище, до застосування конфігу):** `dropbear` на **порті 2222**, запущений прямо з `nix-shell`. Він не потребує системного користувача `sshd` і PAM (чого немає до `switch`), зупиняє брандмауер (`systemctl stop firewall`) і **живе до перезавантаження** — у цей момент конфіг ще не застосований.

**Фаза 2 — після `nixos-rebuild switch`:** у `configuration.nix` додано `services.openssh.enable = true` → постійний sshd (systemd), **порт 22**, брандмауер відкриває його сам (`openFirewall`), `PermitRootLogin = "no"`, парольний вхід. Dropbear більше не потрібен (він на іншому порту — конфлікту немає): прибери його `doas pkill -x dropbear`.

**Підключення** (з твого хоста, PowerShell/термінал):

```bash
ssh -p 2222 user@<IP-з-повідомлення>   # фаза 1: тимчасовий dropbear
ssh user@<IP>                          # фаза 2: постійний openssh (порт 22)
```

- **Virt-Manager / bridge** — IP з повідомлення працює одразу.
- **QEMU (user-net) / VirtualBox (NAT)** — хост не бачить гостя напряму: або **bridged**-мережа, або port forwarding у QEMU (`hostfwd=tcp::2222-:2222`) → `ssh -p 2222 user@127.0.0.1`.
- Пароль користувача **обов'язковий** — якщо створив юзера без пароля, спочатку `passwd` у VM-консолі.
- **Зупинити тимчасовий SSH і повернути брандмауер** (постійний openssh не чіпається):
  ```bash
  doas pkill -x dropbear; doas systemctl start firewall
  ```
- Надалі (рекомендація з безпеки): перейди на SSH-ключі — `PasswordAuthentication = false` + `AuthorizedKeysFile`; парольний вхід лишається ввімкненим свідомо, бо ти підключаєшся з локальної мережі.

Лише якщо `hardware-configuration.nix` ще немає (мінімальний ISO без GUI-інсталятора):

```bash
test -f /etc/nixos/hardware-configuration.nix || doas nixos-generate-config --show-hardware-config | doas tee /etc/nixos/hardware-configuration.nix > /dev/null
```

Далі — перевірка і застосування:

```bash
# 1. Перевірка (ПЕРШИЙ раз — через sudo: після switch sudo вимкнеться, лишиться doas)
sudo nixos-rebuild test --show-trace

# 2. Якщо система піднялась і все працює:
sudo nixos-rebuild switch
# Надалі: doas або алиас up (nh os switch --elevation-strategy doas)
```

**Відкат** (якщо після `test` щось не так — просто перезавантажся; після `switch`):

```bash
doas cp /etc/nixos/configuration.nix.bak /etc/nixos/configuration.nix
doas nixos-rebuild switch
```

### Альтернатива — вручну (клон окремо)

```bash
gh repo clone gluttony3/ideapad-nixos-config   # або: git clone https://github.com/gluttony3/ideapad-nixos-config.git
cd ideapad-nixos-config
sudo cp configuration.nix /etc/nixos/
```

Після застосування: набери `help` — шпаргалка по командах; `xlsclients` — перевірка чистого Wayland.

### Діагностика

```bash
sudo nixos-rebuild test --show-trace   # повний трейс помилки eval
nix-instantiate --parse /etc/nixos/configuration.nix   # лише перевірка синтаксису
```

---

## Джерела перевірки

- [nix-index-database](https://github.com/nix-community/nix-index-database) — README (nixosModules, `comma.enable`), `default.nix` = функція пакетів
- [oxcl/nix-flake-helium-browser](https://github.com/oxcl/nix-flake-helium-browser) — `flake.nix` (`nixosModules.default`), `modules/nixos` (`programs.helium.flags`)
- [nh](https://github.com/nix-community/nh) — документація `--elevation-strategy`, fallback для non-flake, discussion #925 (doas)
- NixOS 26.11 release notes + `nixos/modules/system/boot/systemd/journald.nix` (`mkRemovedOptionModule extraConfig`)
- nixpkgs `pkgs/by-name` + `pkgs/top-level/aliases.nix` — актуальність назв пакетів
- [FreesmTeam/flatpak](https://github.com/FreesmTeam/flatpak) — офіційний URL remote'а
- [fish docs: echo](https://fishshell.com/docs/current/cmds/echo.html) — `-e`
- [ArchWiki: IdeaPad Slim 3 16ABR8](https://wiki.archlinux.org/title/Lenovo_IdeaPad_Slim_3_16ABR8) + [14ABR8](https://wiki.archlinux.org/title/Lenovo_IdeaPad_Slim_3_14ABR8) — фікс клавіатури в ядрі, параметри `rtw89_pci`/`iommu=pt`
- [blog.gibson.sh: IdeaPad Linux](https://blog.gibson.sh/2026/06/03/ideapad-linux/) — дослідження багу EC, патч `amd_pmc` (2.5 с перед сном)
- mutter `org.gnome.mutter.gschema.xml.in` (main) — валідні `experimental-features`
- nixpkgs `pkgs/os-specific/linux/kernel/kernels-org.json` — версії ядер (latest = 7.4)
