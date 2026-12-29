<div align="center">

# rePN-ps5

**Psychonauts (2005) как родное приложение для PlayStation 5**

[English](README.md) · [Состояние](#состояние) · [Управление](#управление) · [Сборка](#сборка) · [Благодарности](#благодарности)

![Раз и Олеандр на тренировке](screenshots/basic-braining.jpg)

</div>

rePN-ps5 — неофициальный порт через статическую рекомпиляцию. Linux-версия Psychonauts из Steam переводится в код на C и собирается под PS5 вместе с небольшой прослойкой, которая заменяет игре Linux, OpenGL и SDL. Это не эмулятор и не трансляция с ПК.

Основа — [PsychoSW](https://github.com/i3sey/PsychoSW), порт для Nintendo Switch от i3sey.

> [!WARNING]
> **На настоящей PS5 порт ещё не запускался.** Он собирается и упаковывается для консоли, но всё, что ниже отмечено как проверенное, проверено на ПК с тем же кодом.

> [!IMPORTANT]
> Файлов игры и её переведённого кода здесь нет. Нужна своя копия [Psychonauts в Steam](https://store.steampowered.com/app/3830/Psychonauts/).

## Скриншоты

Сняты в сборке этого порта для ПК, с русским текстом.

| | |
|:---:|:---:|
| ![Главное меню](screenshots/main-menu.jpg) | ![Лагерь](screenshots/camp.jpg) |
| Главное меню | Лагерь |
| ![Подсказка с кнопкой PlayStation](screenshots/button-prompts.jpg) | ![Тренировка у Олеандра](screenshots/basic-braining.jpg) |
| Кнопки PlayStation в подсказках | Тренировка у Олеандра |

## Что умеет

- **DualSense:** значки кнопок PlayStation, вибрация, сопротивление на L2 и R2.
- **Настройки с геймпада:** разделы, которые были только под мышь, работают со стика.
- **Не больше 60 кадров в секунду:** физика игры привязана к кадрам, поэтому быстрее порт не идёт.
- **Картинка 1080p**, до 4K её растягивает консоль.
- **Русский текст «Буки»** по желанию, файлы нужны свои.
- **Исправления относительно исходной рекомпиляции:** ошибка памяти, из-за которой уровень «Ватерлоо» падал при каждой загрузке,, вылет примерно через час игры и земля, пропадавшая после взрывов.

## Состояние

| Что | На ПК | На PS5 |
|---|---|---|
| Сборка | ✅ | ✅ |
| Загружаются все 49 уровней | ✅ | не проверено |
| Автосохранение, ручное сохранение, загрузка | ✅ | не проверено |
| Ролики со звуком | ✅ | не проверено |
| Игра с DualSense Edge | ✅ | не проверено |
| Меню настроек с геймпада | ✅ разделы открываются, ползунки не проверены | не проверено |
| Вибрация и адаптивные триггеры | не подтверждены | не проверено |
| Прохождение целиком | не было | не было |

## Управление

| Кнопка | Действие |
|---|---|
| ✕ | Прыжок, подтвердить |
| □ | Удар |
| ○ | Отмена |
| △ | Взять, использовать |
| L1 | Захват цели |
| R1 / L2 / R2 | Пси-силы 1 / 2 / 3 |
| L3 | Характеристики |
| R3 | Вид от первого лица |
| Тачпад | Выбор пси-сил |
| Options | Журнал и пауза |

Отключить сопротивление триггеров: `adaptive_triggers=0` в `RecompSettings.ini`.

## Сборка

Собирается на x86-64 Linux, разработка идёт в WSL2 с Ubuntu 24.04. Скрипты пока рассчитаны на папки автора, пути, скорее всего, придётся поправить.

Нужна родная Linux-версия игры. SHA-256 файла `Psychonauts` должен быть таким:

```text
ec674eed6dac7045b4877dd22f36aa9088e43e58d81268c3a423273f1502d445
```

### ПК

Удобно для проверки без консоли. Нужные пакеты перечислены в начале скрипта.

```bash
tools/pc/setup-and-build.sh /путь/к/Psychonauts   # перевести игру и собрать
tools/pc/play.sh                                  # играть в окне (игра должна лежать в ~/psy/game)
```

### PS5

Сначала нужна сборка для ПК: она создаёт переведённый код. [PS5_Vulkan](https://github.com/mihawk-99/PS5_Vulkan) и [PS5_VulkanTemplate](https://github.com/mihawk-99/PS5_VulkanTemplate) должны лежать в `~/ps5`, с подготовленными SDK и собранным RADV.

```bash
ps5/tools/build-zink.sh                                 # OpenGL: Mesa Zink поверх RADV
ps5/tools/build-deps.sh                                 # SDL2, OpenAL Soft, FFmpeg
ps5/tools/build.sh                                      # само приложение
ps5/tools/assemble.sh /путь/к/Psychonauts /куда/PPSA98128
```

Получится папка `PPSA98128` с приложением и файлами игры. Её место — `/data/homebrew/` на консоли, которая умеет запускать homebrew. Журнал пишется в `PPSA98128/data/psychonauts.log`.

### Русский текст

Скачай архив «Только текст» из [руководства Trup](https://steamcommunity.com/sharedfiles/filedetails/?id=1563292349) и выполни:

```bash
tools/pc/install-russian.sh /путь/к/text_only.zip /путь/к/Psychonauts
```

Порт включит его сам. Голоса останутся английскими.

## Как устроено

```text
Psychonauts (Linux, x86)
   └─ tools/recomp/lift.py ──► код на C, создаётся на твоём ПК
                                 └─ src/runtime ──► память, скрипты, ввод, звук, OpenGL
                                                      ├─ ПК:  системные OpenGL и SDL2
                                                      └─ PS5: Mesa Zink ► RADV, SDL2, OpenAL Soft, FFmpeg
```

| Папка | Что внутри |
|---|---|
| `src/runtime` | Общая прослойка для всех платформ |
| `ps5` | Запуск на PS5, видеодрайвер, патчи и скрипты сборки |
| `tools/pc` | Сборка, игра и проверки на ПК |
| `tools/recomp` | Перевод исполняемого файла игры в C |

Рабочие заметки — [AGENTS.md](AGENTS.md) и [PS5.md](PS5.md). Скрипты PsychoSW для Switch остались в `tools`; инструкции и релизы для Switch — в [исходном проекте](https://github.com/i3sey/PsychoSW).

## Благодарности

- [PsychoSW](https://github.com/i3sey/PsychoSW), i3sey — рекомпиляция и прослойка, на которых построен порт
- [PS5_Vulkan и PS5_VulkanTemplate](https://github.com/mihawk-99), mihawk-99 — драйвер Vulkan и SDK для PS5
- [xash3d-ps5](https://github.com/GordonProsperoMan/xash3d-ps5) — рецепт и патч для Mesa Zink
- [ps5-payload-dev](https://github.com/ps5-payload-dev) — SDL2 для PS5
- [Mesa](https://www.mesa3d.org), [OpenAL Soft](https://github.com/kcat/openal-soft) и [FFmpeg](https://ffmpeg.org)

## Лицензия

Собственный код репозитория — под [лицензией MIT](LICENSE). У изменённых и подключённых библиотек свои лицензии, см. [THIRD_PARTY.md](THIRD_PARTY.md).

Psychonauts принадлежит Double Fine Productions и правообладателям. Это фанатский проект, он не связан с Double Fine и Sony Interactive Entertainment и не одобрен ими.
