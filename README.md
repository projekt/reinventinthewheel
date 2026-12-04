# Reinventing the Wheel (in Dart)

> **"Reinventing the wheel"** means wasting time and effort trying to create or figure out something that already exists and works well. People most often use it as advice — *"no need to reinvent the wheel"* — to point out that an existing solution, template or method can simply be reused. But sometimes rebuilding something yourself is actually helpful for learning or explaining a concept, even if it isn't the fastest route.

That is exactly the idea here: classic command-line tools rebuilt from scratch in Dart — no packages, just `dart:io` —
to understand how they really work. Each tool comes with an article on dev.to.

| # | Tool | What it teaches | Article |
|---|------|-----------------|---------|
| 1 | `ls` | `Directory.list()` streams, `FileStat`, sorting, column layout, exit codes | *coming soon* |
| 2 | `ls -l` | permissions, sizes, dates | planned |
| 3 | `tree` | recursion, drawing `├──` / `└──` | planned |
| 4 | `find` / `grep` | streams, regex | planned |
| 5 | `du` | `Future.wait`, isolates | planned |
| 6 | `wc` / `cat` | reading big files as streams | planned |

## Run

```sh
dart pub get
dart run bin/ls.dart -F            # like ls -F
dart test                          # 15 tests
dart compile exe bin/ls.dart -o build/ls   # one native binary (macOS, Linux, Windows)
```

### `ls` — supported flags

`-a` `-A` `-1` `-C` `-F` `-r`, several paths, combined flags (`-aF`), `--`.
On a terminal it prints columns; in a pipe (`ls | wc -l`) one name per line — just like the real one.
With `-1` the output is byte-for-byte identical to `LC_ALL=C /bin/ls` on macOS (checked on `/usr/bin`, `/etc`, `/dev`, …).

Not supported (on purpose, for now): `-l`, colors, locale-aware sorting, wide characters (emoji/CJK) in column widths.

> Note: on exFAT/FAT drives macOS creates `._*` files that break `dart test`; run `dot_clean -m .` first.

## License

MIT
