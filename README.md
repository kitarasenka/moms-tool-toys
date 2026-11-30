# Mom's Tool Toys

<p align="center"><img src="assets/moms-tool-toys.png" width="360" alt="Mom's Tool Toys"></p>

Маленькие инструменты для домашнего Mac. Каждый живёт в своей папке и собирается отдельно.

**[Посмотреть, что умеет каждое приложение →](https://kitarasenka.github.io/moms-tool-toys/)** — лендинг с интерактивными окнами: можно пощёлкать разделы и кнопки прямо в браузере (исходник — [docs/](docs/)).

| Папка | Приложение | Что делает |
|---|---|---|
| [wifimom/](wifimom/) | WifiMom | Мониторинг домашнего Wi-Fi: отличает сбои Wi-Fi от сбоев провайдера, карта покрытия, устройства в сети, замер скорости. Node без зависимостей + окно на WKWebView. |
| [perfmom/](perfmom/) | PerfMom | Монитор производительности (SwiftUI): процессы, дерево, автозагрузка, эвристическая проверка безопасности. Подробности — [perfmom/README.md](perfmom/README.md). |
| [cleanermom/](cleanermom/) | CleanerMom | Уборка Mac: кэши, журналы, временные файлы и Корзина одной кнопкой, крупные файлы, удаление приложений со следами, обслуживание. Подробности — [cleanermom/README.md](cleanermom/README.md). |
| [diskmom/](diskmom/) | DiskMom | Диски: карта того, что занимает место (кольцевая диаграмма с переходом внутрь), поиск дубликатов, состояние и извлечение дисков. Подробности — [diskmom/README.md](diskmom/README.md). |
| [privacymom/](privacymom/) | PrivacyMom | Приватность: кто имеет доступ к камере, микрофону, экрану и файлам (со сбросом разрешений), включены ли сейчас камера и микрофон, очистка истории и cookies браузеров, сохранённые сети Wi-Fi. Подробности — [privacymom/README.md](privacymom/README.md). |
| [batterymom/](batterymom/) | BatteryMom | Батарея: здоровье, циклы, ёмкость, история заряда, расход энергии по приложениям, заряд мыши, клавиатуры и AirPods; значок в строке меню. Подробности — [batterymom/README.md](batterymom/README.md). |
| [clipmom/](clipmom/) | ClipMom | История буфера обмена: текст, ссылки, картинки и файлы, поиск, закрепление, быстрая панель ⇧⌘V, пароли из менеджеров паролей не записываются. Подробности — [clipmom/README.md](clipmom/README.md). |
| [helpmom/](helpmom/) | HelpMom | Позвать на помощь: отчёт «что у меня за Mac и что с ним» со светофором (скопировать, сохранить, отправить), помощники с FaceTime, Сообщениями и Telegram одной кнопкой, как показать экран, шпаргалки на частые проблемы. Подробности — [helpmom/README.md](helpmom/README.md). |
| [safetymom/](safetymom/) | SafetyMom | Проверка Mac светофором: обновления, FileVault, файрвол, Gatekeeper, Time Machine, пароль после сна, удалённый доступ; сайты с разрешёнными уведомлениями (откуда «Ваш Mac заражён!») с запретом в один клик, подозрительные расширения браузеров, прокси, DNS, hosts и профили. Подробности — [safetymom/README.md](safetymom/README.md). |
| [keymom/](keymom/) | KeyMom | Раскладка: «ghbdtn» → «привет» по ⇧⌘ Пробел в любом приложении (выделение или последнее слово, раскладка переключается сама), окно для длинных текстов, RU/EN в строке меню и у курсора, предупреждение о Caps Lock в поле пароля. Подробности — [keymom/README.md](keymom/README.md). |
| [desktopmom/](desktopmom/) | DesktopMom | Порядок на Рабочем столе и в Загрузках: раскладывает снимки экрана по папкам месяцев, убирает остальное по типам, находит установщики уже установленных приложений и давно забытые файлы; журнал с «Вернуть». Подробности — [desktopmom/README.md](desktopmom/README.md). |
| [timemom/](timemom/) | TimeMom | Время работы: плашка-счётчик поверх окон, полоска до цели дня (от бордового к тёмно-зелёному, сверх цели — фиолетовый), пока идёт счёт — Mac не засыпает; пауза при блокировке и бездействии, история по дням, автозапуск. Подробности — [timemom/README.md](timemom/README.md). |
| [launcher/](launcher/) | Mom's Tool Toys | Общий запуск: окно с карточками инструментов (Wifi, Perf, Cleaner…), видно, что запущено; ⌘1…⌘9 и ⌘0 — открыть инструмент; в шапке — GitHub и Telegram разработчика [@marstut](https://t.me/marstut). |

## Установка

Одной командой в Терминале — готовые приложения из последнего релиза, без Xcode и без сборки
(нужна macOS 14 Sonoma или новее; Mac на Apple Silicon или Intel):

```sh
curl -fsSL https://raw.githubusercontent.com/kitarasenka/moms-tool-toys/main/get.sh | bash
```

Команда ставит все инструменты в /Applications и открывает Mom's Tool Toys. Повторный запуск
обновляет до последней версии, настройки сохраняются. Для WifiMom нужен Node.js (nodejs.org, LTS) —
без него WifiMom скажет об этом при запуске, остальные инструменты работают.

### Сборка из исходников

Откройте **`Установить.command`** двойным щелчком в Finder и выберите язык. Установщик проверит
инструменты разработчика Apple и Node.js, соберёт приложения и откроет Mom's Tool Toys.
Если macOS скажет, что файл от неустановленного разработчика, — щелчок правой кнопкой → «Открыть».

Или из Терминала:

```sh
./install.sh                    # всё разом в /Applications: все инструменты и Mom's Tool Toys
./install.sh --language en      # выбрать английский для установщика и лаунчера
```

Дальше запускать через **Mom's Tool Toys** (Spotlight, Launchpad или `open -a "Mom's Tool Toys"`).
Язык можно изменить в меню «Язык» в окне лаунчера. Выбор сохраняется для следующего запуска лаунчера
и установщика. Доступны русский, английский, упрощённый китайский, немецкий, французский и арабский.
Пункт «Как в macOS» (`--language auto`) возвращает автоматический выбор.

Каждый инструмент собирается и отдельно:

```sh
wifimom/app/install.sh          # WifiMom.app → /Applications; CLI: wifimom (ссылка в ~/.local/bin)
perfmom/Scripts/build_app.sh    # perfmom/build/PerfMom.app (в /Applications кладёт ./install.sh)
<tool>/Scripts/build_app.sh     # cleanermom, diskmom, privacymom, batterymom, clipmom, helpmom,
                                # safetymom, keymom, desktopmom, timemom → <tool>/build/<App>.app
                                # (в /Applications их кладёт ./install.sh)
launcher/install.sh             # Mom's Tool Toys.app → /Applications
```

`wifimom/app/install.sh` вшивает путь к проекту в приложение — после переноса папки запустите его снова.

## Выпуск релиза

Релиз собирает GitHub Actions ([.github/workflows/release.yml](.github/workflows/release.yml)) на своём Mac:
все приложения общим бинарником arm64 + x86_64, архив `MomsToolToys.zip` — в Releases, оттуда его берёт `get.sh`.

- **Тегом:** `git tag v0.2.0 && git push origin v0.2.0`
- **Кнопкой:** Actions → Release → Run workflow, указать версию.

Локально то же делает `scripts/release.sh` (результат в `dist/`; `--native` — быстрее, только под этот Mac).

**Подпись Developer ID и нотаризация** включаются сами, когда в Settings → Secrets and variables → Actions
заданы секреты: `DEVELOPER_ID_P12` (сертификат «Developer ID Application» с ключом: `base64 -i id.p12 | pbcopy`),
`DEVELOPER_ID_P12_PASSWORD`, `NOTARY_APPLE_ID`, `NOTARY_TEAM_ID`, `NOTARY_PASSWORD` (пароль приложения с
account.apple.com). Локально `scripts/release.sh` сам находит сертификат Developer ID в связке ключей
(или `MOM_SIGN_ID`), нотаризует с `MOM_NOTARY_PROFILE` — профилем из `xcrun notarytool store-credentials`.
Без сертификата сборка подписывается ad-hoc: `get.sh` её ставит, но скачанную браузером macOS не откроет.

## Лицензия

[MIT](LICENSE) — можно свободно использовать, менять и распространять с сохранением копирайта.
