# scripts — проверка кода и сборка игры

Эти скрипты нужны всем, кто меняет код: Claude, Gemini, владельцу и другу.

## Что поставить один раз

1. **Git** (на Windows вместе с ним ставится Git Bash, в нём и запускай скрипты): https://git-scm.com
2. **Rojo 7.7 или новее**:
   - скачай с https://github.com/rojo-rbx/rojo/releases файл для своей системы (Windows — `rojo-…-windows-x86_64.zip`);
   - распакуй `rojo.exe` в папку, которая есть в PATH;
   - или поставь через Rokit / Aftman.
   - Проверка: `rojo --version`.
3. **luau-lsp**:
   - скачай с https://github.com/JohnnyMorganz/luau-lsp/releases файл для своей системы (Windows — `luau-lsp-win64.zip`);
   - распакуй в папку `scripts/.tools/` этого репозитория (она в `.gitignore`), или в любую папку из PATH, или укажи путь в переменной `LUAU_LSP`.
   - Проверка: `luau-lsp --version`.
4. **Lune** *(необязательно, для автотестов логики в `tests/`)*:
   - скачай с https://github.com/lune-org/lune/releases файл для своей системы (Windows — `lune-…-windows-x86_64.zip`);
   - распакуй `lune.exe` в `scripts/.tools/` или в папку из PATH (или укажи путь в переменной `LUNE`, либо поставь через Rokit / Aftman).
   - Проверка: `lune --version`.
   - Отдельный запуск тестов: `lune run tests/init.luau`.

Типы Roblox (`globalTypes.d.luau`) уже лежат здесь, скачивать их не нужно.

## Проверка кода — перед каждым push

```sh
sh scripts/check.sh
```

Успех — в конце три строки:

```
museum analyze exit: 0
hub analyze exit: 0
analyze exit: 0
tests exit: 0
```

Если Lune не установлен, вместо последней строки будет `tests skipped (lune not installed)`, и проверка типов всё равно пройдёт.
Если выше есть строки с `TypeError` или `SyntaxError`, сначала исправь их, потом пушь. Временные файлы скрипт кладёт в `scripts/.build/`, их не коммитим.

## Собрать файлы игры для Studio

```sh
rojo build default.project.json -o NightMuseum.rbxl   # место Museum
rojo build hub.project.json -o Hub.rbxl               # место Hub (общее лобби)
```

Файлы `.rbxl` в git не кладём. У владельца они лежат рядом с репозиторием: `D:/Punhan/My files/museun/`. Публикует владелец: открывает файл в Studio → File → Publish to Roblox, а при закрытии нажимает «Не сохранять».

## Рисунки интерфейса и проверка в Studio

Обе сборки используют рисунки из `assets/ui/Tickets.png`. Для обычной сборки хватает Rojo. Три файла `src/client/UI/TicketPixels*.txt` должны оставаться рядом с `TicketArt.luau`. Rojo переносит их в игру как StringValue. Чтобы заново упаковать рисунок после редактирования, нужны ImageMagick 7, zstd и GNU coreutils.

```sh
sh scripts/pack-ui.sh
sh scripts/check.sh
```

Координаты отдельных рисунков в `TicketArt.luau` относятся к исходнику 1254 × 1254. Клиент создаёт одну общую текстуру 460 × 460 через EditableImage. При ограничении доступа к этому API или нехватке памяти используются прежние изображения и пиксельные иконки.

Для проверки открой оба места по отдельности. В Hub выбери PLAY и проверь стрелку до барьера. На пустом фургоне попробуй SOLO и команду, на занятом проверь список мест. Если уже есть сохранение, KEEP SAVE возвращает к CONTINUE. В музее проверь подход к картине, подсказку в магазине и первую ночь. В эмуляторе телефона проверь MENU, SHOP и SKIP. Переход между местами через TeleportService проверяется в клиенте Roblox после публикации.
