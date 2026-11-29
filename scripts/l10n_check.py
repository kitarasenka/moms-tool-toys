#!/usr/bin/env python3
"""Проверка локализации Swift-инструмента: каждая русская строка из исходников есть в переводах всех языков.

    python3 scripts/l10n_check.py <папка инструмента> [--lproj <папка с *.lproj>] [--verbose]

Ищет строковые литералы с кириллицей в *.swift (кроме SelfTest.swift), строк с пометкой `// l10n:skip`
и файлов с `// l10n:skip-file`. Интерполяция `\\(…)` превращается в шаблон и сверяется с ключами вида
`%@`, `%lld`, `%lf`. Ключи берутся из <язык>.lproj/Localizable.strings и Localizable.stringsdict.
Проверяет ещё: одинаковые %-подстановки в ключе и переводе, переводы не пустые и не равны русскому ключу.
Выход 0 — всё на месте.
"""
import json, pathlib, re, subprocess, sys

LANGS = ["en", "zh-Hans", "de", "fr", "ar"]
CYR = re.compile(r"[А-Яа-яЁё]")
PH = re.compile(r"%(?:\d+\$)?(?:@|lld|ld|d|lu|llu|u|lf|f|\.\d+f|\.\d+lf|s)")
PH_ANY = r"%(?:\d+\$)?(?:@|lld|ld|d|lu|llu|u|lf|f|\.\d+f|\.\d+lf)"


def load(path):
    if not path.exists():
        return {}
    out = subprocess.run(["plutil", "-convert", "json", "-o", "-", str(path)], capture_output=True, text=True)
    if out.returncode:
        sys.exit(f"✗ не читается {path}: {out.stderr.strip()}")
    return json.loads(out.stdout or "{}")


def literals(src):
    """(номер строки, текст литерала с интерполяцией как есть) — простой разбор "…" с экранированием и \\( )."""
    for no, line in enumerate(src.splitlines(), 1):
        s = line.lstrip()
        if s.startswith("//") or "l10n:skip" in line:
            continue
        i = 0
        while i < len(line):
            c = line[i]
            if c == "/" and line[i:i + 2] == "//":
                break
            if c != '"':
                i += 1
                continue
            if line[i:i + 3] == '"""':
                break  # многострочные литералы не проверяем
            j, buf = i + 1, []
            while j < len(line):
                ch = line[j]
                if ch == "\\" and j + 1 < len(line):
                    if line[j + 1] == "(":  # интерполяция: ищем парную скобку
                        depth, k = 1, j + 2
                        while k < len(line) and depth:
                            depth += {"(": 1, ")": -1}.get(line[k], 0)
                            k += 1
                        buf.append("\x00")
                        j = k
                        continue
                    buf.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\"}.get(line[j + 1], line[j + 1]))
                    j += 2
                    continue
                if ch == '"':
                    break
                buf.append(ch)
                j += 1
            text = "".join(buf)
            if CYR.search(text):
                yield no, text
            i = j + 1


def key_regex(text):
    parts = text.split("\x00")
    return re.compile("^" + PH_ANY.join(re.escape(p.replace("%", "%%")) for p in parts) + "$")


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)
    tool = pathlib.Path(args[0])
    lroot = pathlib.Path(args[args.index("--lproj") + 1]) if "--lproj" in args else tool / "Resources"
    verbose = "--verbose" in args

    tables = {}
    for lang in LANGS + ["ru"]:
        d = lroot / f"{lang}.lproj"
        if not d.is_dir():
            if lang != "ru":
                sys.exit(f"✗ нет {d}")
            continue
        strings = load(d / "Localizable.strings")
        plurals = load(d / "Localizable.stringsdict")
        tables[lang] = (strings, plurals)

    problems = []
    # 1. Все языки — одинаковые ключи
    base = set(tables["en"][0])
    for lang in LANGS[1:]:
        ks = set(tables[lang][0])
        for k in sorted(base - ks):
            problems.append(f"[{lang}] нет ключа (есть в en): {k!r}")
        for k in sorted(ks - base):
            problems.append(f"[{lang}] лишний ключ (нет в en): {k!r}")
    pbase = set(tables["en"][1])
    for lang in LANGS[1:] + (["ru"] if "ru" in tables else []):
        for k in sorted(pbase - set(tables[lang][1])):
            problems.append(f"[{lang}] нет множественного ключа: {k!r}")

    # 2. Подстановки совпадают, перевод не пустой и не русский
    for lang in LANGS:
        for k, v in tables[lang][0].items():
            if sorted(PH.findall(k)) != sorted(PH.findall(v)):
                problems.append(f"[{lang}] подстановки не совпадают: {k!r} → {v!r}")
            if not v.strip():
                problems.append(f"[{lang}] пустой перевод: {k!r}")
            # кириллица допустима только в кавычках («ghbdtn» → «привет» и т. п.)
            elif CYR.search(re.sub(r"«[^»]*»|“[^”]*”|\"[^\"]*\"", "", v)):
                problems.append(f"[{lang}] в переводе кириллица: {k!r} → {v!r}")

    # 3. Каждый русский литерал из исходников найден в каждом языке
    exact = {lang: set(t[0]) | set(t[1]) for lang, t in tables.items() if lang != "ru"}
    regex_keys = {lang: [k for k in ks if "%" in k] for lang, ks in exact.items()}
    files = sorted(p for p in (tool / "Sources").rglob("*.swift") if p.name != "SelfTest.swift") \
        if (tool / "Sources").is_dir() else sorted(tool.glob("*.swift"))
    seen = 0
    for f in files:
        src = f.read_text()
        if "l10n:skip-file" in src:
            continue
        for no, text in literals(src):
            seen += 1
            for lang in LANGS:
                if "\x00" not in text and text in exact[lang]:
                    continue
                rx = key_regex(text)
                if any(rx.match(k) for k in regex_keys[lang]) or ("\x00" not in text and text.replace("%", "%%") in exact[lang]):
                    continue
                problems.append(f"{f.relative_to(tool)}:{no} [{lang}] нет перевода: {text.replace(chr(0), '\\(…)')!r}")
                if not verbose:
                    break

    if problems:
        print("\n".join(problems[:300]))
        if len(problems) > 300:
            print(f"… и ещё {len(problems) - 300}")
        print(f"✗ {len(problems)} проблем (литералов с кириллицей: {seen}, ключей en: {len(base)})")
        sys.exit(1)
    print(f"✓ локализация: {seen} русских литералов, {len(base)} ключей × {len(LANGS)} языков")


main()
