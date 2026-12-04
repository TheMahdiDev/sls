[README.md](https://github.com/user-attachments/files/35876393/README.md)
<div align="center">

```
 ____  _     ____
/ ___|| |   / ___|
\___ \| |   \___ \
 ___) | |___ ___) |
|____/|_____|____/
```

# sls — super ls

**One file. One shell. 105 features.**

An `ls` replacement for Linux that adds a tree view, name search, disk-usage bars,
git status, file previews and JSON/CSV/TSV/Markdown output — in pure bash, no compilation.

![bash](https://img.shields.io/badge/bash-4.4%2B-4EAA25?logo=gnubash&logoColor=white)
![license](https://img.shields.io/badge/license-MIT-blue)
![tests](https://img.shields.io/badge/tests-137%2F137%20passing-brightgreen)
![deps](https://img.shields.io/badge/dependencies-zero-orange)
![size](https://img.shields.io/badge/size-%7E90KB-lightgrey)

**English** · [فارسی](#فارسی)

</div>

---

## Table of contents

- [Why sls?](#why-sls)
- [Install](#install)
- [Quick start](#quick-start)
- [Feature tour](#feature-tour)
- [The full feature list — all 105](#the-full-feature-list)
- [Options reference](#options-reference)
- [Presets](#presets)
- [Configuration](#configuration)
- [Structured output](#structured-output)
- [Git status letters](#git-status-letters)
- [Comparison](#comparison)
- [Limitations](#limitations)
- [License](#license)

## Why sls?

`ls` is great — after 50 years it is still the first command you learn. But it has no
tree view, does not understand git, cannot tell you what eats your disk, does not search,
and gives no machine-readable output. Modern tools like `eza` fix this, but they need to be
installed and compiled first. `sls` is a **single bash script**: copy it and it runs —
on any Linux with bash ≥ 4.4 and the standard GNU toolset.

Key properties:

- **`ls`-compatible** — `-l -a -A -d -F -R -i -n -h -S -t -u -c -U -v -X -r -m -1 -x -Q -b -q -I -o -g -G` all mean exactly what they mean in `ls`.
- **Zero dependencies** — bash + GNU `find`/`coreutils`; `git`, `du`, `md5sum`, `file` are optional enhancements.
- **Trustworthy output** — automatically plain and deterministic in pipes; valid JSON on demand.
- **Fast** — one `find` call per directory and fork-free formatting loops (2,000 files ≈ 1 second).
- **Self-documenting** — `sls --help`, `sls --features` (prints the numbered list below) and a man page.

## Install

No install step is required — run it straight away:

```bash
chmod +x sls
./sls -T
```

For a permanent install (binary, man page and bash completion into `~/.local`):

```bash
./install.sh                       # install to ~/.local
sudo SLS_PREFIX=/usr ./install.sh  # system-wide
./install.sh --uninstall           # remove again
```

If `~/.local/bin` is not on your `PATH`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Enable tab completion for bash:

```bash
sls --completions > ~/.local/share/bash-completion/completions/sls
```

**Requirements:** `bash >= 4.4` (Ubuntu 18.04+, Debian 10+, Fedora 28+, Arch, CentOS 8+…). Check with `bash --version`.

## Quick start

| What you want | Command |
|---|---|
| Colorful column view (like `ls`, plus a summary footer) | `sls` |
| Long listing with permissions, owner, sizes, git status | `sls -l` |
| Tree of the whole directory | `sls -T` |
| Tree with sizes and a depth limit | `sls -T --tree-size -L 2` |
| What eats your space here | `sls --du` |
| Top 10 largest files | `sls --largest=10` |
| 5 newest files | `sls --newest=5` |
| Duplicate files (content-based) | `sls --duplicates=hash` |
| Find all log files in the tree | `sls --find='*.log'` |
| Git status next to every file | `sls --git -l` |
| Preview first lines of every text file | `sls -P 10` |
| Machine-readable tree | `sls --json --tree` |
| Statistical summary | `sls --stats` |
| Only modified git files | `sls --git-changes` |
| Emoji icons | `sls --icons` |

Useful one-liners:

```bash
sls -T --git --icons -L 3       # colorful tree, icons, git status
sls --filter='*.py' src         # only Python files in src/
sls --grep='readme' -i          # regex search on names, case-insensitive
sls -l --time-style=relative    # "2h ago" instead of dates
sls --dirs-only -l              # directories only
sls -0 | xargs -0 grep pattern  # NUL-safe piping
find . -name '*.py' | sls -     # read paths from stdin
```

## Feature tour

### The default view

`sls` in a terminal shows a fitted column grid, colors per file type, and a
summary footer with the git branch (plain and deterministic when piped):

```console
$ sls
app.log  broken   hello.txt  link.txt  untracked.txt
big.bin  docs       huge.dat  src       
2 directories, 7 files · 32M · branch main (2 changed)
```

### Tree with sizes

```console
$ sls -T --tree-size
├── 0 app.log [i]
├── 5000000 big.bin
├── 5 broken
├── 4096 docs
│   ├── 6 a.txt
│   └── 29 notes.md
├── 12 hello.txt
├── 29000000 huge.dat
├── 9 link.txt
├── 4096 src
│   ├── 46 main.py [M]
│   └── 26 util.py
└── 4 untracked.txt [?]
```

### Space analysis with bars

```console
$ sls --du
.
29000000 ████████████████████████  85%  huge.dat
5000000 ████░░░░░░░░░░░░░░░░░░░░  14%  big.bin
72 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  src
35 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  docs
12 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  hello.txt
9 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  link.txt
5 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  broken
4 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  untracked.txt
0 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  app.log
 total 32M across 9 entries
```

### Git integration

Every file gets a status letter; ignored files are dimmed. In long mode:

```console
$ sls -l --git
total 34021376 (9 entries)
-rw-r--r-- 1 z z 0 Dec  4 14:45  app.log [i]
-rw-r--r-- 1 z z 5000000 Dec  4 14:45  big.bin
lrwxrwxrwx 1 z z 5 Dec  4 14:45  broken -> /nope
```

### Top-N, search and preview

```console
$ sls --largest=3
total 34009088 (3 entries)
-rw-r--r-- 1 z ? 29000000 Dec  4 14:45  huge.dat
-rw-r--r-- 1 z ? 5000000 Dec  4 14:45  big.bin
-rw-r--r-- 1 z M 46 Dec  4 14:45  src/main.py [M]
$ sls --find='*.py'
src/main.py 46 [M]
src/util.py 26
$ sls -P 3
app.log  broken   hello.txt  link.txt  untracked.txt
big.bin  docs       huge.dat  src       
==> app.log <==
  (empty file)
==> big.bin <==
  xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
  …
==> hello.txt <==
  hello world
==> huge.dat <==
  yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy
  …
```

### Structured output

```console
$ sls --csv
path,name,type,size,blocks,hardlinks,inode,mode,perms,owner,group,mtime,atime,ctime,target,git,executable,hidden,broken
app.log,app.log,file,0,0,1,524712,644,-rw-r--r--,z,z,2026-12-04T14:45:08,2026-12-04T14:45:08,2026-12-04T14:45:08,,,0,false,0
big.bin,big.bin,file,5000000,9768,1,524707,644,-rw-r--r--,z,z,2026-12-04T14:45:08,2026-12-04T14:45:08,2026-12-04T14:45:08,,,0,false,0
broken,broken,symlink,5,0,1,524710,777,lrwxrwxrwx,z,z,2026-12-04T14:45:08,2026-12-04T14:45:08,2026-12-04T14:45:08,/nope,,0,false,1
```

## The full feature list

`sls --features` prints exactly this list:

Core listing:
  1. List files and directories (multiple paths in one call)
  2. Grid/column layout like ls (auto-fits terminal width)
  3. -1 one entry per line
  4. -x fill rows across instead of down
  5. -l long format with full metadata
  6. -a show hidden files including . and ..
  7. -A almost all (hidden without . and ..)
  8. -d list directories themselves, not their contents
  9. -R recursive listing with per-directory headers (ls -R style)
 10. -T tree view with box-drawing connectors
 11. -L/--level depth limit for tree and recursion
 12. -i inode column
 13. -n numeric UID/GID columns
 14. -o long format without group column
 15. -g long format without owner column
 16. -G omit group column (ls alias)
 17. -F/--classify type suffixes (/ @ * = | >)
 18. -m comma-separated output
 19. -0/--nul NUL-terminated names (xargs -0 safe)
 20. --count prints the number of matched entries
Sizes and time:
 21. -h human-readable sizes (4.0K, 1.5M)
 22. --si decimal (1000-based) sizes
 23. --bytes raw byte counts
 24. --block-size=N size scaling
 25. totals: "total" header in long mode + footer size summary
 26. -t sort by modification time
 27. -u sort by access time
 28. -c sort by change time
 29. --time=birth creation-time sort (when the filesystem reports it)
 30. --sort=NAME|SIZE|TIME|ATIME|CTIME|BIRTH|VERSION|EXTENSION|INODE|NONE
 31. -v natural (version) sort
 32. -X sort by extension
 33. -r reverse order
 34. --group-directories-first / --group-directories-last
 35. --time-style=default|relative|long-iso|iso|full-iso
 36. --full-time ISO timestamps
 37. relative dates ("2h ago")
 38. age-colored timestamps (fresh files highlighted)
Colors and icons:
 39. --color=always|auto|never with NO_COLOR / CLICOLOR_FORCE support
 40. file-type colors: dirs, executables, archives, images, video, audio,
     code, docs, symlinks, broken links, sockets, fifos, devices,
     setuid/setgid/sticky bits, world-writable warning
 41. --icons emoji icons by extension and file type
 42. recency highlighting (<1h / <24h / <7d)
 43. big-file highlighting (>1M / >1G)
 44. git-ignored files dimmed
 45. automatic plain output when piped
Filters:
 46. --filter GLOB keep matching names
 47. --grep REGEX keep regex matches
 48. -I/--exclude GLOB (repeatable)
 49. --exclude-regexp REGEX
 50. --ignore-case for all filters
 51. --dirs-only / --files-only / --links-only / --exec-only
 52. --min-size / --max-size with K/M/G/T suffixes
 53. --no-backup hides *~ *.bak *.swp #...# 
 54. --find GLOB searches a whole tree by name
 55. --git-changes shows only entries with git status
Git:
 56. --git per-file status letters in listings
 57. branch + change-count banner with --header
 58. untracked and ignored detection (ignored dirs dimmed via prefix)
 59. status colors per letter
 60. --no-git to disable git integration
Space analysis:
 61. --du per-child sizes with percentage bars
 62. --total-size per-path summary (du -sh style)
 63. --largest=N top N files by size
 64. --newest=N / --oldest=N top N by mtime
 65. --duplicates duplicate detection by name+size
 66. --duplicates=hash content-based detection (md5)
 67. --stats full tree summary report
 68. --empty-dirs lists directories with no children
Structured output:
 69. --json structured output (nested in tree mode)
 70. --csv spreadsheet-friendly export
 71. --tsv tab-separated export
 72. --markdown ready-to-paste table
Preview:
 73. -P/--preview[=N] show first N lines of text files
 74. binary detection with file(1) info (type, dimensions)
 75. --preview-limit caps the number of previews
Names and paths:
 76. -Q quote all names
 77. -b backslash-escape control characters
 78. -q show non-printables as ?
 79. safe handling of spaces, quotes, UTF-8 and newlines in names
 80. --absolute absolute path output
 81. read paths from stdin (- / --stdin)
 82. --from-file=FILE read paths from a file
 83. symlink targets in long mode with broken-link detection
 84. mountpoint markers with --mounts
Configuration:
 85. config file ~/.config/sls/sls.conf
 86. ~/.slsrc fallback config
 87. SLS_OPTIONS environment default arguments
 88. presets --classic --ll --la --lx --lt
 89. bash completion generator (--completions)
Meta:
 90. --help / -? detailed usage
 91. --version version information
 92. --features this self-describing list
 93. man page shipped in the package
 94. ls-compatible exit codes (0 / 1 / 2)
Extra long-mode details:
 95. hard-link count column
 96. --octal-permissions numeric mode display
 97. executable and empty-file marks
 98. "total" header shows blocks + bytes + entry count
 99. footer summary: directories, files, bytes, git branch
Robustness:
100. deterministic output in pipes and scripts
101. terminal-width awareness (COLUMNS / tput)
102. multiple paths with per-path headers
103. symlinked directory arguments handled correctly
104. --follow-symlinks tree traversal with loop protection
105. pure bash 4.4+ — no compilation, only standard GNU tools

## Options reference

| Group | Options |
|---|---|
| View | `-1` `-x` `-l` `-T` `-R` `-d` `-a` `-A` `-F` `-i` `-n` `-o` `-g` `-G` `-m` `-Q` `-b` `-q` `-0` |
| Tree | `-T` `-L N` `--tree-size` `--follow-symlinks` `--find` |
| Size/time | `-h` `--si` `--bytes` `--block-size` `--time` `--time-style` `--full-time` |
| Sorting | `-S` `-t` `-u` `-c` `-v` `-X` `-U` `-r` `--sort` `--group-directories-first` `--group-directories-last` |
| Filters | `--filter` `--grep` `-I` `--exclude-regexp` `--ignore-case` `--dirs-only` `--files-only` `--links-only` `--exec-only` `--min-size` `--max-size` `--no-backup` `--git-changes` |
| Git | `--git` `--no-git` `--git-changes` |
| Analysis | `--du` `--total-size` `--largest` `--newest` `--oldest` `--duplicates` `--stats` `--empty-dirs` |
| Output | `--json` `--csv` `--tsv` `--markdown` `--color` `--icons` `--header` `--footer` `--absolute` `--octal-permissions` `--mounts` |
| Preview | `-P N` `--preview-limit` |
| Input | `-` `--stdin` `--from-file` |
| Presets | `--classic` `--ll` `--la` `--lx` `--lt` |
| Meta | `--help` `--version` `--features` `--completions` |

## Presets

| Preset | Equivalent to |
|---|---|
| `--classic` | plain `ls` behavior (no color, no footer) |
| `--ll` | `-l -h --git --header --footer` |
| `--la` | `--ll -a` |
| `--lx` | `--ll --icons` |
| `--lt` | `-T --icons --git --footer` |

## Configuration

User defaults are read from `~/.config/sls/sls.conf`, falling back to `~/.slsrc`,
in `KEY=VALUE` form:

```ini
ICONS=1          # emoji icons on
GIT=on           # always | auto | off
COLOR=auto       # always | auto | never
SORT=name
FORMAT=          # long | tree | single | comma ...
TIME_STYLE=default
GROUP_DIRS=none  # first | last | none
LEVEL=0          # 0 = unlimited
HUMAN=1
HEADER=1
FOOTER=1
```

Environment variables: `SLS_OPTIONS="-T --icons"` adds default arguments (real command-line
arguments win), and `NO_COLOR=1` forces plain output like in any modern tool.
`CLICOLOR_FORCE=1` forces colors even in pipes.

## Structured output

`sls --json` emits one object per root path; in `--tree` mode the `children` field nests:

```json
{
  "path": ".",
  "children": [
    {
      "name": "app.log",
      "path": "app.log",
      "type": "file",
      "size": 0,
      "blocks": 0,
      "inode": 524712,
      "hardlinks": 1,
      "mode": "644",
      "perms": "-rw-r--r--",
      "owner": {
        "name": "z",
        "uid": 1001
      },
      "group": {
        "name": "z",
        "gid": 1001
      },
      "mtime": 1796395508,
      "mtime_iso": "2026-12-04T14:45:08",
      "atime": 1796395508,
      "atime_iso": "2026-12-04T14:45:08",
      "ctime": 1796395508,
      "ctime_iso": "2026-12-04T14:45:08",
      "birth": 0,
      "target": "",
      "git": "",
      "executable": false,
      "hidden": false,
      "broken": false
    }
  ]
}
```

`--csv` and `--tsv` produce the same information as a flat table (with a `path` column)
ready for Excel or pandas; `--markdown` produces a ready-to-paste table. Weird file names
are handled safely: JSON escapes names containing newlines, and CSV fields are quoted
per standard.

## Git status letters

| Letter | Meaning |
|:-:|---|
| `M` | modified |
| `A` | added (staged) |
| `D` | deleted |
| `R` | renamed |
| `C` | copied |
| `T` | type changed |
| `?` | untracked |
| `!` | merge conflict |
| `i` | ignored (dimmed) |

Git integration is automatic inside repositories (long/tree/recursive views); control it
with `--git` / `--no-git`.

## Comparison

| Feature | ls | tree | du | eza | sls |
|---|:-:|:-:|:-:|:-:|:-:|
| ls flag compatibility | ✔ | ✖ | ✖ | ✔ | ✔ |
| Tree view | ✖ | ✔ | ✖ | ✔ | ✔ |
| Per-file git status | ✖ | ✖ | ✖ | ✔ | ✔ |
| Space bars | ✖ | ✖ | ✔ | ✖ | ✔ |
| Duplicate finder | ✖ | ✖ | ✖ | ✖ | ✔ |
| File preview | ✖ | ✖ | ✖ | ✖ | ✔ |
| JSON/CSV/MD output | ✖ | ✖ | ✖ | ✔ | ✔ |
| In-tree name search | ✖ | ✖ | ✖ | ✖ | ✔ |
| Install without compiling | ✔ | ✔ | ✔ | ✖ | ✔ |

## Limitations

- Column alignment drifts a little with wide (CJK) characters, because bash does not know real glyph widths.
- File names containing the internal field-separator byte (`0x1F`) are not supported — practically never happens.
- In `--duplicates` name mode, names containing newlines are skipped; the `hash` mode is exact.
- Birth time is only shown when the filesystem reports it; otherwise it falls back to mtime.
- `--du` runs a full `du` pass; huge trees take a moment.

## License

MIT — see [LICENSE](LICENSE).

---

<div dir="rtl">

<a id="فارسی"></a>

<div align="center">

# sls — سوپر `ls` 🚀

**یک فایل. یک بش. ۱۰۵ قابلیت.**

جایگزین کامل `ls` برای لینوکس: نمای درختی، جست‌وجو، تحلیل فضا با نوارهای درصدی،
وضعیت Git، پیش‌نمایش فایل و خروجی JSON/CSV/TSV/Markdown — بش خالص، بدون کامپایل.

![bash](https://img.shields.io/badge/bash-4.4%2B-4EAA25?logo=gnubash&logoColor=white)
![license](https://img.shields.io/badge/license-MIT-blue)
![tests](https://img.shields.io/badge/tests-137%2F137%20passing-brightgreen)
![deps](https://img.shields.io/badge/dependencies-zero-orange)

[English](#sls--super-ls) · **فارسی**

</div>

---

## فهرست مطالب

- [چرا sls؟](#چرا-sls)
- [نصب](#نصب)
- [شروع سریع](#شروع-سریع)
- [گشت‌وگذار در قابلیت‌ها](#گشتوگذار-در-قابلیتها)
- [فهرست کامل قابلیت‌ها — هر ۱۰۵ مورد](#فهرست-کامل-قابلیتها)
- [مرجع گزینه‌ها](#مرجع-گزینهها)
- [پیش‌تنظیم‌ها](#پیشتنظیمها)
- [پیکربندی](#پیکربندی)
- [خروجی ساخت‌یافته](#خروجی-ساخت‌یافته)
- [حروف وضعیت Git](#حروف-وضعیت-git)
- [مقایسه](#مقایسه)
- [محدودیت‌ها](#محدودیتها)
- [مجوز](#مجوز)

## چرا sls؟

`ls` عالی است — بعد از ۵۰ سال همچنان اولین دستوری است که یاد می‌گیریم. اما نمای درختی ندارد،
گیت را نمی‌فهمد، نمی‌گوید چه چیزی فضا را پر کرده، جست‌وجو نمی‌کند و خروجی ساخت‌یافته نمی‌دهد.
ابزارهای مدرن مثل `eza` این‌ها را دارند ولی باید جدا نصب و کامپایل شوند. `sls` یک
**اسکریپت تک‌فایلی بش** است: کپی کنید و اجرا — روی هر لینوکس با bash ≥ ۴٫۴ و ابزارهای استاندارد GNU.

نکات کلیدی:

- **سازگار با `ls`** — همه فلگ‌های آشنا همان معنای همیشگی را دارند.
- **بدون وابستگی** — فقط bash و GNU `find`/`coreutils`؛ ابزارهای `git`، `du`، `md5sum` و `file` اختیاری‌اند.
- **خروجی قابل اعتماد** — در پایپ به‌صورت خودکار بی‌رنگ و قطعی می‌شود؛ در صورت نیاز JSON معتبر می‌دهد.
- **سریع** — برای هر شاخه یک فراخوانی `find` و قالب‌بندی بدون fork اضافه (۲۰۰۰ فایل ≈ ۱ ثانیه).
- **خودمستند** — `sls --help` و `sls --features` و صفحه man.

## نصب

نیازی به نصب نیست؛ مستقیم اجرا کنید:

```bash
chmod +x sls
./sls -T
```

نصب دائمی (برنامه، man page و تکمیل‌کار bash در `~/.local`):

```bash
./install.sh                       # نصب در ~/.local
sudo SLS_PREFIX=/usr ./install.sh  # نصب سیستمی
./install.sh --uninstall           # حذف
```

اگر `~/.local/bin` در `PATH` نیست:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

فعال‌سازی تکمیل‌کار (Tab) در bash:

```bash
sls --completions > ~/.local/share/bash-completion/completions/sls
```

**پیش‌نیاز:** `bash >= 4.4` (اوبونتو ۱۸٫۰۴+، دبیان ۱۰+، فدورا ۲۸+، آرچ، سنت‌اواس ۸+…).

## شروع سریع

| چه می‌خواهید؟ | دستور |
|---|---|
| نمایش ستونی رنگی مثل `ls` + فوتر خلاصه | `sls` |
| حالت بلند با مجوز، مالک، اندازه و وضعیت Git | `sls -l` |
| درخت کل شاخه | `sls -T` |
| درخت با اندازه و عمق محدود | `sls -T --tree-size -L 2` |
| چه چیزی فضا را پر کرده؟ | `sls --du` |
| ۱۰ فایل بزرگ‌تر | `sls --largest=10` |
| ۵ فایل تازه‌تر | `sls --newest=5` |
| فایل‌های تکراری (بر اساس محتوا) | `sls --duplicates=hash` |
| همه فایل‌های لاگ در درخت | `sls --find='*.log'` |
| وضعیت Git کنار هر فایل | `sls --git -l` |
| پیش‌نمایش خطوط اول فایل‌ها | `sls -P 10` |
| درخت قابل پردازش ماشین | `sls --json --tree` |
| گزارش آماری | `sls --stats` |
| فقط فایل‌های تغییریافته گیت | `sls --git-changes` |
| آیکون | `sls --icons` |

چند ترکیب کاربردی:

```bash
sls -T --git --icons -L 3       # درخت رنگی با آیکون و وضعیت گیت
sls --filter='*.py' src         # فقط فایل‌های پایتون در شاخه src
sls --grep='readme' -i          # جست‌وجوی نام با عبارت باقاعده، بی‌توجه به بزرگی حروف
sls -l --time-style=relative    # «2h ago» به‌جای تاریخ
sls --dirs-only -l              # فقط شاخه‌ها
sls -0 | xargs -0 grep pattern  # پایپ امن با NUL
find . -name '*.py' | sls -     # خواندن مسیرها از stdin
```

## گشت‌وگذار در قابلیت‌ها

### نمایش پیش‌فرض

در ترمینال، `sls` چیدمان ستونی متناسب با عرض، رنگ‌بندی نوع فایل و فوتر خلاصه با شاخه گیت نشان می‌دهد
(در پایپ به‌صورت خودکار ساده و قطعی می‌شود):

```console
$ sls
app.log  broken   hello.txt  link.txt  untracked.txt
big.bin  docs       huge.dat  src       
2 directories, 7 files · 32M · branch main (2 changed)
```

### درخت با اندازه

```console
$ sls -T --tree-size
├── 0 app.log [i]
├── 5000000 big.bin
├── 5 broken
├── 4096 docs
│   ├── 6 a.txt
│   └── 29 notes.md
├── 12 hello.txt
├── 29000000 huge.dat
├── 9 link.txt
├── 4096 src
│   ├── 46 main.py [M]
│   └── 26 util.py
└── 4 untracked.txt [?]
```

### تحلیل فضا با نوار درصدی

```console
$ sls --du
.
29000000 ████████████████████████  85%  huge.dat
5000000 ████░░░░░░░░░░░░░░░░░░░░  14%  big.bin
72 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  src
35 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  docs
12 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  hello.txt
9 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  link.txt
5 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  broken
4 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  untracked.txt
0 ░░░░░░░░░░░░░░░░░░░░░░░░   0%  app.log
 total 32M across 9 entries
```

### یکپارچگی با گیت

هر فایل یک حرف وضعیت می‌گیرد و فایل‌های نادیده‌گرفته خاکستری می‌شوند:

```console
$ sls -l --git
total 34021376 (9 entries)
-rw-r--r-- 1 z z 0 Dec  4 14:45  app.log [i]
-rw-r--r-- 1 z z 5000000 Dec  4 14:45  big.bin
lrwxrwxrwx 1 z z 5 Dec  4 14:45  broken -> /nope
```

### برترین‌ها، جست‌وجو و پیش‌نمایش

```console
$ sls --largest=3
total 34009088 (3 entries)
-rw-r--r-- 1 z ? 29000000 Dec  4 14:45  huge.dat
-rw-r--r-- 1 z ? 5000000 Dec  4 14:45  big.bin
-rw-r--r-- 1 z M 46 Dec  4 14:45  src/main.py [M]
$ sls --find='*.py'
src/main.py 46 [M]
src/util.py 26
$ sls -P 3
app.log  broken   hello.txt  link.txt  untracked.txt
big.bin  docs       huge.dat  src       
==> app.log <==
  (empty file)
==> big.bin <==
  xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
  …
==> hello.txt <==
  hello world
==> huge.dat <==
  yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy
  …
```

### خروجی ساخت‌یافته

```console
$ sls --csv
path,name,type,size,blocks,hardlinks,inode,mode,perms,owner,group,mtime,atime,ctime,target,git,executable,hidden,broken
app.log,app.log,file,0,0,1,524712,644,-rw-r--r--,z,z,2026-12-04T14:45:08,2026-12-04T14:45:08,2026-12-04T14:45:08,,,0,false,0
big.bin,big.bin,file,5000000,9768,1,524707,644,-rw-r--r--,z,z,2026-12-04T14:45:08,2026-12-04T14:45:08,2026-12-04T14:45:08,,,0,false,0
broken,broken,symlink,5,0,1,524710,777,lrwxrwxrwx,z,z,2026-12-04T14:45:08,2026-12-04T14:45:08,2026-12-04T14:45:08,/nope,,0,false,1
```

## فهرست کامل قابلیت‌ها

`sls --features` دقیقا همین فهرست را چاپ می‌کند:

### نمایش اصلی (۱–۲۰)

1. نمایش فایل‌ها و شاخه‌ها — چند مسیر در یک فراخوان
2. چیدمان ستونی مثل `ls` که با عرض ترمینال تنظیم می‌شود
3. `-1` هر ورودی در یک خط
4. `-x` پر کردن ردیف‌ها افقی به‌جای عمودی
5. `-l` حالت بلند با متادیتای کامل
6. `-a` نمایش مخفی‌ها به‌همراه `.` و `..`
7. `-A` مخفی‌ها بدون `.` و `..`
8. `-d` نمایش خودِ شاخه‌ها به‌جای محتوایشان
9. `-R` نمایش بازگشتی با سربرگ برای هر شاخه (مثل `ls -R`)
10. `-T` نمای درخت با خطوط اتصال
11. `-L/--level` محدود کردن عمق درخت و بازگشت
12. `-i` ستون شماره inode
13. `-n` نمایش عددی UID/GID
14. `-o` حالت بلند بدون ستون گروه
15. `-g` حالت بلند بدون ستون مالک
16. `-G` حذف ستون گروه (هم‌معنای `ls`)
17. `-F/--classify` پسوند نوع فایل (`/ @ * = | >`)
18. `-m` خروجی جدا شده با کاما
19. `-0/--nul` نام‌ها با جداکننده NUL (امن برای `xargs -0`)
20. `--count` فقط شمارش ورودی‌های منطبق

### اندازه و زمان (۲۱–۳۸)

21. `-h` اندازه‌های خوانا مثل `4.0K` و `1.5M`
22. `--si` اندازه دهدهی (پایه ۱۰۰۰)
23. `--bytes` بایت خام
24. `--block-size=N` مقیاس‌بندی اندازه
25. سرجمع: خط `total` در حالت بلند + خلاصه فوتر
26. `-t` مرتب‌سازی بر اساس زمان تغییر
27. `-u` مرتب‌سازی بر اساس زمان دسترسی
28. `-c` مرتب‌سازی بر اساس زمان تغییر وضعیت
29. `--time=birth` زمان ساخت فایل (اگر فایل‌سیستم گزارش کند)
30. `--sort=NAME|SIZE|TIME|ATIME|CTIME|BIRTH|VERSION|EXTENSION|INODE|NONE`
31. `-v` مرتب‌سازی طبیعی نسخه‌ای (`a2` قبل از `a10`)
32. `-X` مرتب‌سازی بر اساس پسوند
33. `-r` معکوس‌کردن ترتیب
34. `--group-directories-first` / `--group-directories-last`
35. `--time-style=default|relative|long-iso|iso|full-iso`
36. `--full-time` زمان ISO کامل
37. تاریخ نسبی مثل «2h ago»
38. رنگ‌بندی زمان بر اساس تازگی

### رنگ و آیکون (۳۹–۴۵)

39. `--color=always|auto|never` با پشتیبانی از `NO_COLOR` و `CLICOLOR_FORCE`
40. بیش از ۲۵ رنگ نوع فایل: شاخه، اجرایی، آرشیو، تصویر، ویدیو، صوت، کد، سند، پیوند نمادین، پیوند شکسته، سوکت، لوله، دستگاه، بیت‌های setuid/setgid/sticky و هشدار قابل‌نوشتن عمومی
41. `--icons` آیکون بر اساس نوع و پسوند فایل
42. هایلایت فایل‌های تازه (کمتر از ۱ ساعت / ۲۴ ساعت / ۷ روز)
43. هایلایت فایل‌های بزرگ (بیشتر از ۱M / 1G)
44. خاکستری‌نمایی فایل‌های نادیده‌گرفته Git
45. خروجی بدون رنگ به‌صورت خودکار در پایپ

### پالوها (۴۶–۵۵)

46. `--filter` نگه‌داشتن نام‌های مطابق با الگوی Glob
47. `--grep` نگه‌داشتن مطابق‌های عبارت باقاعده
48. `-I/--exclude` پنهان‌کردن نام‌های مطابق (قابل تکرار)
49. `--exclude-regexp` پنهان‌سازی با عبارت باقاعده
50. `--ignore-case` برای همه پالوها
51. `--dirs-only` / `--files-only` / `--links-only` / `--exec-only`
52. `--min-size` / `--max-size` با پسوندهای K/M/G/T
53. `--no-backup` پنهان‌کردن فایل‌های پشتیبان مثل `*~` و `*.bak` و `*.swp`
54. `--find` جست‌وجوی یک نام در کل درخت
55. `--git-changes` نمایش فقط ورودی‌های دارای وضعیت Git

### گیت (۵۶–۶۰)

56. `--git` حروف وضعیت برای هر فایل در نمایش
57. بنر شاخه و تعداد تغییرها با `--header`
58. تشخیص untracked و ignored (شاخه‌های ignored با پیشوند رنگ می‌شوند)
59. رنگ اختصاصی برای هر حرف وضعیت
60. `--no-git` برای خاموش‌کردن کامل یکپارچگی با Git

### تحلیل فضا (۶۱–۶۸)

61. `--du` اندازه هر فرزند با نوار درصدی
62. `--total-size` خلاصه هر مسیر (سبک `du -sh`)
63. `--largest=N` فایل‌های بزرگ به‌ترتیب
64. `--newest=N` / `--oldest=N` بر اساس زمان
65. `--duplicates` یافتن فایل‌های تکراری بر اساس نام+اندازه
66. `--duplicates=hash` تشخیص بر اساس محتوا (md5)
67. `--stats` گزارش آماری کامل درخت
68. `--empty-dirs` فهرست شاخه‌های خالی

### خروجی ساخت‌یافته (۶۹–۷۲)

69. `--json` خروجی JSON (در حالت درخت به‌صورت تودرتو)
70. `--csv` خروجی سازگار با صفحه‌گسترده
71. `--tsv` خروجی جدا شده با Tab
72. `--markdown` جدول آماده برای چسباندن در مستندات

### پیش‌نمایش (۷۳–۷۵)

73. `-P/--preview[=N]` نمایش N خط اول هر فایل متنی
74. تشخیص فایل باینری با اطلاعاتی از `file` (نوع، ابعاد تصویر)
75. `--preview-limit` سقف تعداد پیش‌نمایش‌ها

### نام و مسیر (۷۶–۸۴)

76. `-Q` داخل گیومه گذاشتن همه نام‌ها
77. `-b` گریز بک‌اسلشی نویسه‌های کنترلی
78. `-q` نمایش نویسه‌های غیرقابل‌چاپ به‌صورت `?`
79. مدیریت امن نام‌های دارای فاصله، گیومه، UTF-8 و خط جدید
80. `--absolute` نمایش مسیرهای مطلق
81. خواندن مسیرها از ورودی استاندارد (`-` یا `--stdin`)
82. `--from-file` خواندن مسیرها از یک فایل
83. نمایش مقصد پیوند نمادین در حالت بلند + تشخیص پیوند شکسته
84. نشان‌گذاری نقاط اتصال (`mountpoint`) با `--mounts`

### پیکربندی (۸۵–۸۹)

85. فایل پیکربندی `~/.config/sls/sls.conf`
86. پیکربندی جایگزین `~/.slsrc`
87. آرگومان‌های پیش‌فرض از متغیر محیطی `SLS_OPTIONS`
88. پیش‌تنظیم‌های آماده `--classic` و `--ll` و `--la` و `--lx` و `--lt`
89. سازنده تکمیل‌کار bash (`--completions`)

### فراداده (۹۰–۹۴)

90. `--help` / `-?` راهنمای کامل
91. `--version` اطلاعات نسخه
92. `--features` همین فهرست خودتوصیف
93. صفحه man همراه بسته
94. کدهای خروج سازگار با `ls` (0 / 1 / 2)

### جزئیات حالت بلند (۹۵–۹۹)

95. ستون شمارش پیوند سخت (hard link)
96. `--octal-permissions` نمایش عددی مجوزها
97. نشانِ اجرایی و فایل خالی
98. سربرگ `total` شامل بلوک‌ها + بایت + تعداد ورودی
99. فوتر خلاصه: تعداد شاخه، فایل، بایت و شاخه Git

### استحکام (۱۰۰–۱۰۵)

100. خروجی قطعی در پایپ و اسکریپت
101. آگاهی از عرض ترمینال (`COLUMNS` / `tput`)
102. چند مسیر با سربرگ جداگانه برای هر مسیر
103. مدیریت درست آرگومان‌های شاخه که پیوند نمادین هستند
104. پیمایش درخت با `--follow-symlinks` همراه با محافظ حلقه
105. بش خالص نسخه ۴٫۴ به بالا — بدون کامپایل، فقط ابزارهای استاندارد GNU

## مرجع گزینه‌ها

| دسته | گزینه‌ها |
|---|---|
| نمایش | `-1` `-x` `-l` `-T` `-R` `-d` `-a` `-A` `-F` `-i` `-n` `-o` `-g` `-G` `-m` `-Q` `-b` `-q` `-0` |
| درخت | `-T` `-L N` `--tree-size` `--follow-symlinks` `--find` |
| اندازه/زمان | `-h` `--si` `--bytes` `--block-size` `--time` `--time-style` `--full-time` |
| مرتب‌سازی | `-S` `-t` `-u` `-c` `-v` `-X` `-U` `-r` `--sort` `--group-directories-first` `--group-directories-last` |
| پالو | `--filter` `--grep` `-I` `--exclude-regexp` `--ignore-case` `--dirs-only` `--files-only` `--links-only` `--exec-only` `--min-size` `--max-size` `--no-backup` `--git-changes` |
| گیت | `--git` `--no-git` `--git-changes` |
| تحلیل | `--du` `--total-size` `--largest` `--newest` `--oldest` `--duplicates` `--stats` `--empty-dirs` |
| خروجی | `--json` `--csv` `--tsv` `--markdown` `--color` `--icons` `--header` `--footer` `--absolute` `--octal-permissions` `--mounts` |
| پیش‌نمایش | `-P N` `--preview-limit` |
| ورودی | `-` `--stdin` `--from-file` |
| پیش‌تنظیم | `--classic` `--ll` `--la` `--lx` `--lt` |
| فراداده | `--help` `--version` `--features` `--completions` |

## پیش‌تنظیم‌ها

| پیش‌تنظیم | معادل |
|---|---|
| `--classic` | رفتار خالص `ls` (بدون رنگ، بدون فوتر) |
| `--ll` | `-l -h --git --header --footer` |
| `--la` | `--ll -a` |
| `--lx` | `--ll --icons` |
| `--lt` | `-T --icons --git --footer` |

## پیکربندی

پیش‌فرض‌های کاربر از `~/.config/sls/sls.conf` یا `~/.slsrc` خوانده می‌شوند:

```ini
ICONS=1          # آیکون روشن
GIT=on           # always | auto | off
COLOR=auto       # always | auto | never
SORT=name
FORMAT=          # long | tree | single | comma ...
TIME_STYLE=default
GROUP_DIRS=none  # first | last | none
LEVEL=0          # 0 = بی‌نهایت
HUMAN=1
HEADER=1
FOOTER=1
```

متغیرهای محیطی: `SLS_OPTIONS="-T --icons"` آرگومان‌های پیش‌فرض می‌دهد (آرگومان‌های واقعی خط فرمان برنده‌اند)؛
`NO_COLOR=1` خروجی را مثل هر ابزار مدرنی بی‌رنگ می‌کند و `CLICOLOR_FORCE=1` حتی در پایپ رنگی می‌کند.

## خروجی ساخت‌یافته

`sls --json` برای هر مسیر ریشه یک شیء می‌دهد؛ در حالت `--tree` فیلد `children` تودرتو است:

```json
{
  "path": ".",
  "children": [
    {
      "name": "app.log",
      "path": "app.log",
      "type": "file",
      "size": 0,
      "blocks": 0,
      "inode": 524712,
      "hardlinks": 1,
      "mode": "644",
      "perms": "-rw-r--r--",
      "owner": {
        "name": "z",
        "uid": 1001
      },
      "group": {
        "name": "z",
        "gid": 1001
      },
      "mtime": 1796395508,
      "mtime_iso": "2026-12-04T14:45:08",
      "atime": 1796395508,
      "atime_iso": "2026-12-04T14:45:08",
      "ctime": 1796395508,
      "ctime_iso": "2026-12-04T14:45:08",
      "birth": 0,
      "target": "",
      "git": "",
      "executable": false,
      "hidden": false,
      "broken": false
    }
  ]
}
```

`--csv` و `--tsv` همان اطلاعات را به‌صورت جدول تخت (با ستون `path`) برای Excel یا pandas می‌دهند؛
`--markdown` جدول آماده مستندات می‌سازد. نام‌های عجیب هم امن‌اند: JSON نام‌های دارای خط جدید را درست می‌پوشاند
و فیلدهای CSV طبق استاندارد quote می‌شوند.

## حروف وضعیت Git

| حرف | معنی |
|:-:|---|
| `M` | تغییر‌یافته |
| `A` | اضافه‌شده (مرحله‌شده) |
| `D` | حذف‌شده |
| `R` | تغییرنام |
| `C` | کپی |
| `T` | تغییر نوع |
| `?` | بدون ردگیری |
| `!` | تعارض ادغام |
| `i` | نادیده‌گرفته (خاکستری) |

یکپارچگی با گیت داخل مخزن‌ها خودکار است (نمایش‌های long/tree/recursive)؛ با `--git` / `--no-git` کنترلش کنید.

## مقایسه

| قابلیت | ls | tree | du | eza | sls |
|---|:-:|:-:|:-:|:-:|:-:|
| سازگاری فلگ‌های ls | ✔ | ✖ | ✖ | ✔ | ✔ |
| نمای درخت | ✖ | ✔ | ✖ | ✔ | ✔ |
| وضعیت گیت هر فایل | ✖ | ✖ | ✖ | ✔ | ✔ |
| نوار تحلیل فضا | ✖ | ✖ | ✔ | ✖ | ✔ |
| یافتن تکراری‌ها | ✖ | ✖ | ✖ | ✖ | ✔ |
| پیش‌نمایش فایل | ✖ | ✖ | ✖ | ✖ | ✔ |
| خروجی JSON/CSV/MD | ✖ | ✖ | ✖ | ✔ | ✔ |
| جست‌وجوی نام در درخت | ✖ | ✖ | ✖ | ✖ | ✔ |
| نصب بدون کامپایل | ✔ | ✔ | ✔ | ✖ | ✔ |

## محدودیت‌ها

- تراز ستون‌ها با نویسه‌های پهن (CJK) کمی جابه‌جا می‌شود، چون بش عرض واقعی نویسه‌ها را نمی‌داند.
- نام فایل حاوی نویسه جداکننده داخلی `0x1F` پشتیبانی نمی‌شود (در عمل تقریبا پیش نمی‌آید).
- در `--duplicates` نام‌محور، نام‌های دارای خط جدید صرف‌نظر می‌شوند؛ حالت `hash` دقیق است.
- زمان ساخت فقط وقتی فایل‌سیستم گزارشش کند معتبر است؛ وگرنه به زمان تغییر برمی‌گردد.
- `--du` یک پاس کامل `du` اجرا می‌کند؛ درخت‌های خیلی بزرگ کمی طول می‌کشند.

## مجوز

MIT — متن کامل در [LICENSE](LICENSE).

</div>
