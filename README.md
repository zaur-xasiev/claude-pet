# ClaudePet

Человечек Claude живёт на экране Mac и показывает, чем занят Claude Code.

> **Неофициальный фанатский проект.** Не связан с Anthropic, не одобрен и не поддерживается ею.
> Подробнее — в разделе [«Отказ от ответственности»](#отказ-от-ответственности).

- **Без дела** — первые 2 минуты стоит и ждёт, потом гуляет туда-сюда, оглядывается, подпрыгивает.
  Через 5 минут без дела надевает колпак и засыпает. Ночью тоже спит в колпаке.
- **Закрыл Claude** — надевает колпак, зевает и уходит за край экрана.
  **Открыл** — выглядывает из-за края, прибегает в колпаке на своё место и снимает колпак.
- **Работает** — останавливается и делает то же, что Claude: команда — печатает на ноутбуке,
  правит код — рисует на доске, ищет — с лупой, интернет — крутит глобус, остальное — молоток и стена.
- **Раздаёт задачи агентам** — маленькие помощники разбегаются: один строит стенку, другой
  печатает, третий читает, потом бегут обратно.
- **Закончил** — празднует.

Перетащи его мышкой куда хочешь. Отпустишь рядом с Доком или низом экрана — встанет ровно на него. Поставишь ногами на верхний край окна — прилипнет к окну,
будет ездить вместе с ним и гулять по всей ширине. Двойной клик открывает работающий чат в Claude,
правый клик — меню.

## Установка

```bash
curl -fsSL https://raw.githubusercontent.com/zaur-xasiev/claude-pet/main/install.sh | bash
```

Запускается сам при входе в систему. Удалить:

```bash
curl -fsSL https://raw.githubusercontent.com/zaur-xasiev/claude-pet/main/uninstall.sh | bash
```

Нужен macOS 11 или новее и Claude Code: приложение Claude (вкладка Code) или `claude` в терминале.
Человечек только читает локальные файлы Claude Code в `~/.claude` (какие сессии запущены и какой
инструмент сейчас используется). В сеть и в аккаунт он не ходит.

## Сборка из исходников

```bash
./build.sh                                           # build/ClaudePet.zip
CLAUDE_PET_ZIP=build/ClaudePet.zip ./install.sh      # поставить свою сборку
```

## Отказ от ответственности

- Это неофициальный проект, сделанный любителем для себя и друзей. Он **не связан с Anthropic, PBC**,
  не одобрен, не спонсируется и не поддерживается ею.
- «Claude», «Claude Code» и «Anthropic» — товарные знаки Anthropic, PBC. Здесь они упоминаются
  только чтобы объяснить, с какой программой работает человечек.
- Рисунок человечка — фанатская интерпретация маскота Claude Code, взятая из открытого проекта
  Claude Buddy (MIT, см. ниже). Это не официальная графика Anthropic. Если правообладатель против —
  напишите в [Issues](../../issues), рисунок уберу или заменю.
- Программа ничего не отправляет в сеть, не трогает аккаунт, пароли и ключи. Она только читает
  локальные служебные файлы Claude Code в `~/.claude` на вашем компьютере.
- Программа предоставляется «как есть», без каких-либо гарантий; ставите на свой риск
  (см. `LICENSE`).

### Disclaimer (English)

Unofficial fan project. Not affiliated with, endorsed, sponsored or supported by Anthropic, PBC.
"Claude", "Claude Code" and "Anthropic" are trademarks of Anthropic, PBC, used here only to describe
compatibility. The mascot art is a fan rendition taken from the MIT-licensed Claude Buddy project and is
not official Anthropic artwork; rights holders can open an issue and it will be removed or replaced.
The app makes no network requests and only reads local Claude Code files in `~/.claude`.
Provided "as is", without warranty of any kind.

## Лицензия

MIT. Рисунок и анимации человечка — из Touchbar Claude / Claude Buddy, MIT,
© 2026 Janelle Tan (см. `LICENSE-mascot.txt`).
