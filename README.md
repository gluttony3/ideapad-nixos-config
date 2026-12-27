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
| 2 | `services.journald.extraConfig = "SystemMaxUse=200M"` | **Видалено в NixOS 26.11** → `The option ... has been removed` | Прибрано з конфігу (див. рекомендацію #10, якщо захочеш ліміт) |
| 3 | `extension-manager` у systemPackages | Такої назви немає в nixpkgs → `attribute 'extension-manager' missing` | `gnome-extension-manager` |
| 4 | `flatpak remote-add ... freesmlauncher https://freesmlauncher.org` | Це **сайт**, а не ostree-репозиторій: `remote-add`/`install` падали (маскувались `\|\| true`), лаунчер не ставився | `https://flatpak.freesmlauncher.org/freesmlauncher.flatpakrepo` (офіційний URL з README FreesmTeam) |
| 5 | `set_color --bold yellow echo -e "\n4. ..."` (один рядок) | `set_color` отримував `echo` як колір → помилка, заголовок розділу 4 не друкувався | Розбито на `set_color --bold yellow` + `echo -e ...` |
| 6 | `--- 14. ВСІ ВАШІ ПРОГРАМИ...` без `#` (у присланому тексті) | Синтаксична помилка Nix | Закоментовано `# --- 14. ...` |
| 7 | `./hardware-configuration.nix` в imports, файлу немає в репозиторії | Eval error у свіжому клоні | Файл генерується локально: інсталятором або `nixos-generate-config` (див. крок 2 нижче) |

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

### Рекомендації (не змінював — вирішуй сам)

1. **`system.stateVersion = "25.11"`** — не міняй на існуючій системі (він «якорить» міграції). Але канал **25.11 уже EOL** — переходь на **nixos-26.11** (нині стабільний: GNOME 51, Nix 2.35, вийшов 03.12.2026). Для *нового* встановлення в VM постав значення з інсталятора (`26.11`). Перехід — одна команда: **`ch`** (fish-функція в конфігу: сама визначить актуальний стабільний канал і зробить `nix-channel --add/--update`) або з явною версією `ch 26.11`, далі `up`. Наступний перехід (26.11 EOL 30.06.2027) = знову просто `ch && up`.
2. **`experimental-features = [ "autostart-xwayland" ]`** — цей фіч видалено з mutter ще у 2021 (on-demand XWayland став дефолтом). Не шкодить, але марний: прибери або заміни на актуальні (`scale-monitor-framebuffer`, `variable-refresh-rate`, `autoclose-xwayland`).
3. **`NIXPKGS_ALLOW_UNFREE = "1"` у sessionVariables** — на `nixos-rebuild` не впливає (є `nixpkgs.config.allowUnfree`); потрібен хіба що для `nix shell --impure`. Можна прибрати.
4. **`fetchTarball` без `sha256`** — impure-оцінка (Nix перевіряє URL під час кожного rebuild). Довгостроково краще перейти на flakes + `flake.lock` (nh це дуже любить), або додати `sha256` до тарболів.
5. **Хуки `i8042` unbind/bind** — ризикований хак: якщо після сну клавіатура «умре», прибери ці два блоки (помилки маскуються `|| true`).
6. **`flatpak-user-setup` запускається при КОЖНОМУ вході** — `flatpak install` ідемпотентний, але витрачає час; можна залишити в сервісі лише `override`+`remote-add`, а `install` зробити один раз вручну.
7. **`users.users.user` без пароля** — autoLogin маскує, але для `doas persist` і GDM-логіну постав пароль: `doas passwd` (або `initialPassword` у конфігу).
8. **Сторонній helium-модуль** (oxcl) збирає `.deb`. Альтернатива — [madebycli/helium-nix](https://github.com/madebycli/helium-nix) (інша опція: `commandLineArgs` замість `flags`).
9. `services.printing.enable = false` — це вже дефолт (зайве, але не шкодить).
10. **Ліміт журналу** — рядок прибрано; за замовчуванням journald сам обмежує журнал (до ~10% диска, максимум 4 ГБ). Якщо захочеш жорсткий ліміт, на 26.11 це робиться через `services.journald.settings.Journal.SystemMaxUse = "200M";`.

---

## Тестування на VM (через gh CLI)

### Вимоги до VM

- **UEFI** — обов'язково, бо використовується systemd-boot:
  - QEMU: `-bios OVMF.fd` / `--machine q35`
  - Virt-Manager: VM → Details → Firmware → **UEFI x86_64: /usr/share/edk2/ovmf/OVMF_CODE.fd**
  - VirtualBox: Settings → System → **Enable EFI**
- Мережа (eval тягне тарболи helium/nix-index та nixpkgs)
- В інсталяторі створи користувача **`user`** (або змініть змінну `user = "..."` у конфігу)

### Кроки

```bash
# 1. Клонувати репозиторій
gh repo clone gluttony3/ideapad-nixos-config
# або без gh: git clone https://github.com/gluttony3/ideapad-nixos-config.git

# 2. У VM з NixOS — покласти конфіг у /etc/nixos
cd ideapad-nixos-config
sudo cp configuration.nix /etc/nixos/
# hardware-configuration.nix згенерувати під цю VM:
sudo nixos-generate-config --show-hardware-config | sudo tee /etc/nixos/hardware-configuration.nix

# 3. Перевірка (ПЕРШИЙ раз — через sudo: після switch sudo вимкнеться, лишиться doas)
sudo nixos-rebuild test --show-trace

# 4. Якщо система піднялась і все працює:
sudo nixos-rebuild switch
# Надалі: doas або алиас up (nh os switch --elevation-strategy doas)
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
