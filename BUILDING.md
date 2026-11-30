# Сборка и выпуск

Для тех, кто хочет менять код. Чтобы просто поставить программы, хватит кнопки «Скачать» в [README](README.md).

## Сборка из исходников

Нужны Command Line Tools (`xcode-select --install`), для WifiMom ещё Node.js.

Откройте **`Установить.command`** двойным щелчком в Finder и выберите язык: установщик проверит инструменты,
соберёт все приложения и положит их в «Программы». Или из Терминала:

```sh
./install.sh                    # всё разом в /Applications: все инструменты и Mom's Tool Toys
./install.sh --language en      # выбрать английский для установщика и лаунчера
```

Язык меняется в меню «Язык» окна лаунчера; доступны русский, английский, упрощённый китайский, немецкий,
французский и арабский. «Как в macOS» (`--language auto`) возвращает автоматический выбор.

Каждый инструмент собирается и отдельно:

```sh
wifimom/app/install.sh          # WifiMom.app → /Applications; CLI: wifimom (ссылка в ~/.local/bin)
perfmom/Scripts/build_app.sh    # perfmom/build/PerfMom.app
<tool>/Scripts/build_app.sh     # cleanermom, diskmom, privacymom, batterymom, clipmom, helpmom,
                                # safetymom, keymom, desktopmom, timemom → <tool>/build/<App>.app
launcher/install.sh             # Mom's Tool Toys.app → /Applications
```

Сборка для разработки `wifimom/app/install.sh` запускает `wifimom.mjs` прямо из папки проекта — после её
переноса запустите скрипт снова.

## Выпуск релиза

Релиз собирает GitHub Actions ([.github/workflows/release.yml](.github/workflows/release.yml)): все приложения
общим бинарником arm64 + x86_64; инструменты кладутся внутрь лаунчера (`Mom's Tool Toys.app/Contents/Helpers`),
и в Releases выкладывается `MomsToolToys.zip` с одним лаунчером — на него ведут кнопки «Скачать» в README и на
сайте, его же ставит [get.sh](get.sh). Лаунчер запускает встроенные программы прямо оттуда, по переключателю
кладёт копию в «Программы» (и убирает её в Корзину), сохраняет отдельные копии и обновляет устаревшие.

Запуск: тегом (`git tag v0.2.0 && git push origin v0.2.0`) или кнопкой Actions → Release → Run workflow с версией.
Локально то же делает `scripts/release.sh` (результат в `dist/`; `--native` — быстрее, только под этот Mac).

### Подпись Developer ID и нотаризация

Включаются сами, когда в Settings → Secrets and variables → Actions заданы секреты. Проще всего загрузить их
скриптом `scripts/set-signing-secrets.sh <файл.p12>` — он проверит сертификат и пароли и сам вызовет `gh secret set`:

| Секрет | Что это |
|---|---|
| `DEVELOPER_ID_P12` | сертификат «Developer ID Application» с ключом, `.p12` в base64: `base64 -i id.p12 \| pbcopy` |
| `DEVELOPER_ID_P12_PASSWORD` | пароль от `.p12` |
| `NOTARY_APPLE_ID` | Apple ID аккаунта разработчика |
| `NOTARY_TEAM_ID` | Team ID (developer.apple.com → Membership) |
| `NOTARY_PASSWORD` | пароль приложения с account.apple.com |

Локально `scripts/release.sh` сам находит сертификат в связке ключей (или `MOM_SIGN_ID`) и нотаризует с
`MOM_NOTARY_PROFILE` — профилем из `xcrun notarytool store-credentials`. Подпись идёт изнутри наружу (сначала
программы, потом лаунчер), нотаризация — одна на весь лаунчер.

Без сертификата сборка подписывается ad-hoc: `get.sh` её ставит как обычно, а скачанный браузером лаунчер
macOS откроет только через «Системные настройки → Конфиденциальность и безопасность → Всё равно открыть».
