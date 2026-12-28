# Psychonauts для PS5 — вход для агента

Свой порт Psychonauts (2005) на взломанную PS5. Основа — [PsychoSW](https://github.com/i3sey/PsychoSW): Linux-версия из Steam переводится в C и собирается
с небольшой прослойкой. Подробности по геймпаду — `PS5.md`. Общий каталог PS5 и статусы — в базе владельца, `mynotes/games/ps5/jailbreak-setup.md`.

## Сейчас (на 28.12.2026)

- **Собрана под PS5** (`PPSA98128`), папка с файлами игры — `D:\ps5dev\console\PPSA98128`. **На консоли ни разу не запускалась:** PS5 ещё не взломана.
- **В Linux на ПК** проходит ролики, меню, создание профиля и доходит до речи тренера в домике. Дальше не проверяли. Звук и видеокарту не проверяли: запускали без звука, рисовал процессор.
- **Значки и раскладка PlayStation** есть; значок креста проверен на экране, ввод — виртуальным падом. Настоящий DualSense, вибрация, триггеры — не проверены.
- **Русский текст «Буки»** стоит (голоса английские), проверен в Linux: меню, профиль, диалоги в домике. Ставит `tools/pc/install-russian.sh` из `D:\ps5dev\psychonauts-ru\text_only.zip`,
  порт включает его сам, если есть папка `Localization/Russian_Buka`. После установки — `assemble.sh`.

## Как устроена версия для PS5

- **Картинка:** OpenGL → Mesa Zink → RADV. Патч Mesa — `ps5/patches/ps5-mesa-zink.patch` (из xash3d-ps5). SDL2 — ps5-payload-dev/SDL с моим видеодрайвером `ps5/sdl2/SDL_ps5video.c`
  поверх EGL. Рисует в 1080p, на экран растягивается до 4K; выше — `SDL_PS5_RESOLUTION` в `ps5_startup.c` и `recomp_resolve_target_resolution`. 120 Гц выключены нарочно: физика привязана к кадрам.
- **Память:** 1 ГБ прямой памяти одним куском (`memory.c`). **Контексты:** `fiber_x86_64.S`, один и тот же код в Linux и на PS5.
- **Триггеры:** `ps5/patches/sdl2.patch` переводит отчёт DualSense в `scePadSetTriggerEffect`. Раскладка структуры — по памяти, не проверена.
- **Запуск:** `ps5/src/ps5_startup.c` — журнал, перехват вылетов, пути. Лаунчер пропускается. Клавиатуры нет: имя профиля «Raz» подставляется само, подтверждает крест (на экране при этом нарисован Enter).

## Что дальше, по порядку

1. **Первый запуск:** папку `PPSA98128` целиком — в `/data/homebrew/`. Журнал — `/data/homebrew/PPSA98128/data/psychonauts.log` (прошлый — `psychonauts-prev.log`).
2. **Вылет:** в журнале строки `[crash]`: адреса и `_start`. Сдвиг загрузки = `_start` из журнала минус `_start` из `llvm-nm`; вычесть его и разобрать `llvm-symbolizer`
   по `~/ps5/build/psychonauts/build/link/llvm-pie.elf` той же сборки.
3. Первым делом проверить: картинку, запись в `/app0/data` и сохранения, звук, геймпад, скорость. Потом — 4K.
4. Триггеры разные для сил: L2 и R2 — силы 2 и 3; какая сила на кнопке, искать по именам функций (`nm -C`, символы в файле игры есть).

## Собрать под PS5

```powershell
wsl -d Ubuntu-24.04 -u dev -- bash /mnt/d/ps5dev/repos/psychonauts-ps5/ps5/tools/build.sh
wsl -d Ubuntu-24.04 -u dev -- bash /mnt/d/ps5dev/repos/psychonauts-ps5/ps5/tools/assemble.sh
```

`build.sh` — игра (полминуты с нуля), `assemble.sh` — папка для консоли. Библиотеки собираются отдельно и нужны заново, только если менялись патчи:
`ps5/tools/build-zink.sh` (Mesa, около 3 минут) и `ps5/tools/build-deps.sh` (SDL2, OpenAL, FFmpeg, около 3 минут). Результаты — `~/ps5/build/{zink,deps,psychonauts}`.

## Где что на ПК

Windows, WSL2 Ubuntu 24.04 (`D:\ps5dev\ubuntu`), пользователь `dev`. Инструменты уже стоят.

| Что | Где |
|---|---|
| Этот репозиторий | `D:\ps5dev\repos\psychonauts-ps5` |
| Рабочая папка сборки (не git, переписывается) | `~/ps5/PsychoSW` |
| Игра, Linux-версия (рабочая копия) | `~/psy/game` |
| Игра, нетронутая, из SteamCMD | `D:\ps5dev\psychonauts-linux` |
| Журналы и снятые кадры | `~/psy` |

Собрать (из PowerShell):

```powershell
wsl -d Ubuntu-24.04 -u dev -- bash /mnt/d/ps5dev/repos/psychonauts-ps5/tools/pc/setup-and-build.sh
```

Проверить без экрана, кадры лягут в `D:\ps5dev\shots`:

```powershell
wsl -d Ubuntu-24.04 -u dev -- bash /mnt/d/ps5dev/repos/psychonauts-ps5/tools/pc/run-headless.sh
```

Если игру придётся качать заново — `D:\ps5dev\steamcmd`, платформа `linux`, app 3830; вход в Steam делает владелец сам. SHA-256 файла `Psychonauts`:
`ec674eed6dac7045b4877dd22f36aa9088e43e58d81268c3a423273f1502d445`, с другим перевод не подойдёт.

## Грабли

- Репозиторий клонируется по SSH с `core.autocrlf=false`: с CRLF патчи не ложатся.
- `ps5-opengl`, откуда xash3d-ps5 берёт SDL2, на GitHub больше нет — поэтому видеодрайвер свой.
- Игру линковать с SDK из `PS5_VulkanTemplate`: в SDK из `PS5_Vulkan` нет `ps5_localeconv` и `strcasestr`. Скрипт линковки такое не пропускает.
- Любое имя, которое есть и в библиотеках консоли, надо прятать в `link-title.sh`, иначе упаковщик отказывает: «does not yet publish application exports».
- `src/gen` — переведённый код игры, 83 МБ. **Не коммитить:** это код игры. Создаётся заново за минуту.
- В `.gitignore` автора всё закрыто, кроме списка: новые файлы добавлять через `git add -f`.
- capstone 4.0.2 требует `setuptools<80`.
- Правки в переведённом коде не делать, они пропадут. Функцию подменять через `-Wl,--wrap=fn_АДРЕС` (пример — `fn_082dfca9`).
- В сценарии ввода (`RECOMP_INPUT_SCRIPT`) имена кнопок — как на Switch: `b` — крест, `a` — круг, `plus` — Options. Ролик пропускать `a`; `plus` сразу начинает новую игру.
- Если в `~/psy/game/.local` есть профиль от прошлого прогона, меню другое, и сценарий ввода по умолчанию не доходит до новой игры: запускать на папке без `.local`.
- `rc=124` у проверки — вышло время, а не вылет: рисует процессор.

## Правила владельца

- Общаться по-русски, просто. Не выдумывать: что не проверено, так и писать.
- Игры должны идти на самой PS5; стриминг с ПК не предлагать.
- `git push`, `checkout`, `reset`, `merge`, `rebase` — не выполнять, пушит владелец. Коммитить на `main`, почта `dev@bystritskii.com`, без Co-Authored-By.
- `upstream` — чужой репозиторий, туда ничего не отправлять. В `AGENTS.md` проектов Mihawk есть разрешение слать правки авторам — это не разрешение владельца.
- Файлы игр брать из его купленных копий и его дампов.
