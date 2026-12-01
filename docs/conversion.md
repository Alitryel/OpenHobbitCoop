# Импорт моделей и уровней PC

**Русский** · [English](conversion.en.md)

## Балин, Кили и Фили

Команда ниже восстанавливает три текстурированные модели со скелетами и анимациями в формате GLB. Для неё нужны Windows, Python 3.10+, Pillow, собственные распакованные каталоги оригинальной игры `Common` и `Levels`, а также два внешних инструмента.

Проверенные ревизии — [HMCT, 239b336](https://github.com/09beckerboy/HMCT/tree/239b3361cb6b1251f554e40e04c0ef9f1aa0a26d) и [hobbit_animations, 0e36e29](https://github.com/bt2901/hobbit_animations/tree/0e36e293d3bc29fce5b9efbbb8fd5e7b6db033a5). HMCT предоставляет утилиты преобразования сетки и текстуры. Декодер hobbit_animations читает анимационные блоки. Зависимости устанавливаются отдельно. Если игра хранится в DFS, сначала распакуйте принадлежащую вам копию в отдельный рабочий каталог с помощью HMCT.

```powershell
python -m pip install Pillow
git clone https://github.com/09beckerboy/HMCT external/HMCT
git -C external/HMCT checkout 239b3361cb6b1251f554e40e04c0ef9f1aa0a26d
git clone https://github.com/bt2901/hobbit_animations external/hobbit_animations
git -C external/hobbit_animations checkout 0e36e293d3bc29fce5b9efbbb8fd5e7b6db033a5

python tools/import_dwarves.py --game "D:/Games/Hobbit-unpacked" --hmct-tools external/HMCT/tools --decoder external/hobbit_animations --output GodotPrototype
```

У каждого гнома 35 костей. У восстановленной модели Балина 27 дорожек, в том числе `SwingAxe`. Для Кили и Фили базовые модели содержат разговор, стойку, ходьбу и бег. Персонажи в игре получают дополнительные движения из игровых контроллеров. При проверке первого публичного дерева все три выходных GLB побайтно совпали с локальными моделями порта.

### Посмотреть Балина, Кили и Фили после импорта

Отдельный проект открывает три родные модели и воспроизводит анимации из их GLB. Ему достаточно файлов трёх гномов и Godot 4.7.2. Из корня клона выполните:

```powershell
python tools/import_dwarves.py --game "D:/Games/Hobbit-unpacked" --hmct-tools external/HMCT/tools --decoder external/hobbit_animations --output tools/dwarf_viewer/models
godot --headless --path tools/dwarf_viewer --import
godot --path tools/dwarf_viewer
```

Список под каждым персонажем переключает его анимацию. Для сравнения выберите у всех `Walk`, а у Балина попробуйте `SwingAxe`. Чтобы повернуть модель, тяните мышью с зажатой левой кнопкой. Сгенерированные модели остаются локально в `tools/dwarf_viewer/models/`.

### Игровые атаки и скрытность Балина

После импорта активов Балина и боевого гнома из пролога подготовьте локальную библиотеку пяти движений. Этот шаг использует исходные GLB в `ch01_actors/party_balin.glb` и `campaign/ch00/actors/wardwarf_bind.glb`. В PowerShell путь к скрипту передаётся абсолютным.

```powershell
$moveBaker = (Resolve-Path work/reverse/bake_balin_moves.gd).Path
godot --headless --path GodotPrototype --import
godot --headless --path GodotPrototype --script $moveBaker
python work/reverse/brother_outfits.py GodotPrototype
```

Первая утилита сохраняет библиотеку движений в `party_arms/balin_moves.res`, вторая рассчитывает варианты цветов на исходных UV-развёртках Кили и Фили.

## Конвертеры глав

В `work/reverse/` находятся использованные при разработке конвертеры геометрии, материалов, PC-анимаций и размещения объектов первых глав. Входные каталоги старых конвертеров отсчитываются от корня проекта. Для работы в их исходной компоновке подготовьте в локальном checkout **копии или ссылки** `Common/` и `Levels/`, каталог HMCT в `work/HMCT/` и декодер в `work/reverse/hobbit_animations/`. Команды работают с местными данными и записывают результаты в локальные `GodotPrototype/` и `work/`.

| Участок | Отправная точка |
| --- | --- |
| Пролог | `work/reverse/ch00_export.py`, `ch00_melee.py` |
| Хоббитон | `work/reverse/ch01_world_export.py`, `ch01_actors_export.py` |
| Жареный барашек | `work/reverse/ch02_export.py`, `ch02_terrain_export.py` |
| Логово троллей | `work/reverse/ch02a_export.py` |
| В гору и под гору | `work/reverse/ch04_export.py` |

При разработке эти скрипты запускались по стадиям. Одна команда для восстановления всей кампании из чистой розничной установки пока не готова. Актуальные способы запуска редактора и сборки со своим локальным пакетом описаны в [BUILDING.md](../BUILDING.md).
