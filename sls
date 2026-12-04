#!/usr/bin/env bash
# ============================================================================
#  sls — super ls
#  An enhanced, feature-packed directory lister for Linux.
#
#  * ls-compatible core, 100+ extra capabilities
#  * tree view, search filters, disk-usage analysis, git integration,
#    file previews, JSON/CSV/TSV/Markdown output, colors and icons
#  * pure bash (>= 4.4) + standard GNU coreutils/findutils — no compile step
#
#  License: MIT — see LICENSE in the sls package.
# ============================================================================
VERSION="1.0.0"
PROG="sls"

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
  printf '%s: bash >= 4.4 required (found %s)\n' "$PROG" "$BASH_VERSION" >&2
  exit 2
fi

set -u
LC_ALL=C   # deterministic English output; UTF-8 file names pass through as-is

SEP=$'\034'                       # field separator inside entry records
EX_OK=0 EX_MINOR=1 EX_USAGE=2

# ----------------------------------------------------------------------------
# Option state
# ----------------------------------------------------------------------------
OPT_FORMAT=''                     # ''(auto) | grid | single | across | long | comma | tree | json | csv | tsv | md | nul
OPT_ALL=0 OPT_ALMOST=0 OPT_DIR_AS_FILE=0 OPT_CLASSIFY=0 OPT_RECURSIVE=0
OPT_INODE=0 OPT_NUMERIC=0 OPT_HUMAN=0 OPT_SI=0 OPT_BYTES=0 OPT_BLOCKSIZE=1
OPT_SORT='name' OPT_TIME='mtime' OPT_TIME_STYLE='default' OPT_REVERSE=0
OPT_GROUP_DIRS='none'             # none | first | last
OPT_COLOR='auto' OPT_ICONS=0 OPT_OCTAL=0 OPT_MOUNTS=0
OPT_HEADER=0 OPT_FOOTER=1
OPT_FILTERS=() OPT_GREPS=() OPT_EXCLUDES=() OPT_EXREGEX=() OPT_FIND=()
OPT_IGNORECASE=0
OPT_DIRS_ONLY=0 OPT_FILES_ONLY=0 OPT_LINKS_ONLY=0 OPT_EXEC_ONLY=0
OPT_MIN_SIZE=0 OPT_MAX_SIZE=0 OPT_NO_BACKUP=0
OPT_TREE=0 OPT_LEVEL=0 OPT_TREE_SIZE=0 OPT_FOLLOW=0
OPT_ABSOLUTE=0
OPT_DU=0 OPT_TOTALSIZE=0 TOP_N=0 TOP_KEY='size' TOP_ORDER='desc'
OPT_DUPES=0 DUP_MODE='name'
OPT_STATS=0 OPT_COUNT=0 OPT_EMPTY_DIRS=0
OPT_GIT='auto' OPT_GIT_CHANGES=0
OPT_PREVIEW=0 PREVIEW_LINES=5 PREVIEW_LIMIT=50
OPT_JSON=0 OPT_CSV=0 OPT_TSV=0 OPT_MD=0 OPT_NUL=0
OPT_QUOTE=0 OPT_ESCAPE=0 OPT_HIDECTRL=0
OPT_OMIT_GROUP=0 OPT_OMIT_OWNER=0
OPT_ACROSS=0
ARGS=() FAIL=0

# ----------------------------------------------------------------------------
# Presets (--classic/--ll/--la/--lx/--lt) — applied before normal flags
# ----------------------------------------------------------------------------
apply_preset() {
  case $1 in
    classic) OPT_FORMAT='grid'; OPT_COLOR='never'; OPT_ICONS=0; OPT_GIT='off';
             OPT_FOOTER=0; OPT_CLASSIFY=0 ;;
    ll)      OPT_FORMAT='long'; OPT_HUMAN=1; OPT_GIT='on'; OPT_HEADER=1; OPT_FOOTER=1 ;;
    la)      OPT_FORMAT='long'; OPT_HUMAN=1; OPT_GIT='on'; OPT_ALL=1; OPT_HEADER=1; OPT_FOOTER=1 ;;
    lx)      OPT_FORMAT='long'; OPT_HUMAN=1; OPT_ICONS=1; OPT_GIT='on'; OPT_HEADER=1; OPT_FOOTER=1 ;;
    lt)      OPT_TREE=1; OPT_FORMAT='tree'; OPT_ICONS=1; OPT_GIT='on'; OPT_FOOTER=1 ;;
  esac
}

# ----------------------------------------------------------------------------
# Config files: KEY=VALUE lines.  Lookup order:
#   $SLS_CONFIG  →  ${XDG_CONFIG_HOME:-~/.config}/sls/sls.conf  →  ~/.slsrc
# ----------------------------------------------------------------------------
load_config_file() {
  local f=$1 line key val
  [[ -f $f && -r $f ]] || return 0
  while IFS= read -r line; do
    line=${line%%#*}; line=${line// /}; line=${line//$'\t'/}
    [[ $line == *=* ]] || continue
    key=${line%%=*}; val=${line#*=}
    case ${key^^} in
      ICONS)        [[ $val == 1 || $val == true || $val == yes ]] && OPT_ICONS=1 ;;
      GIT)          OPT_GIT=$val ;;
      COLOR)        OPT_COLOR=$val ;;
      SORT)         OPT_SORT=$val ;;
      FORMAT)       OPT_FORMAT=$val ;;
      TIME_STYLE)   OPT_TIME_STYLE=$val ;;
      GROUP_DIRS)   OPT_GROUP_DIRS=$val ;;
      LEVEL)        OPT_LEVEL=$val ;;
      HUMAN)        [[ $val == 1 || $val == true || $val == yes ]] && OPT_HUMAN=1 ;;
      HEADER)       [[ $val == 1 || $val == true || $val == yes ]] && OPT_HEADER=1 ;;
      FOOTER)       [[ $val == 1 || $val == true || $val == yes ]] && OPT_FOOTER=1 || OPT_FOOTER=0 ;;
    esac
  done < "$f"
}

load_all_config() {
  [[ -n ${SLS_CONFIG:-} ]] && load_config_file "$SLS_CONFIG"
  load_config_file "${XDG_CONFIG_HOME:-$HOME/.config}/sls/sls.conf"
  load_config_file "$HOME/.slsrc"
  # SLS_OPTIONS: default arguments, real command-line args win (they come later)
  local -a envopts=()
  read -ra envopts <<< "${SLS_OPTIONS:-}"
  ((${#envopts[@]})) && set -- "${envopts[@]}" "$@"
  ARGS=("$@")
}
# ============================ colors & helpers ==============================
printf -v NOW '%(%s)T' -1

Z=$'\e[0m'
C_DIR=$'\e[1;34m' C_LNK=$'\e[1;36m' C_EXE=$'\e[1;32m' C_FIF=$'\e[33m'
C_SOCK=$'\e[1;35m' C_DEV=$'\e[1;33m' C_BROK=$'\e[1;31m' C_DIM=$'\e[2;37m'
C_HDR=$'\e[1;37m' C_SIZE_H=$'\e[1;31m' C_SIZE_M=$'\e[1;33m'
C_DATE_H=$'\e[1;36m' C_DATE_M=$'\e[36m' C_DATE_O=$'\e[2;37m'
C_GIT_M=$'\e[33m' C_GIT_A=$'\e[32m' C_GIT_D=$'\e[1;31m' C_GIT_R=$'\e[35m'
C_GIT_C=$'\e[36m' C_GIT_U=$'\e[1;41m' C_GIT_I=$'\e[2;37m' C_GIT_N=$'\e[36m'
C_BAR=$'\e[36m' C_BARBG=$'\e[2;37m'

declare -A EXT_COLOR=(
  [zip]='1;31' [tar]='1;31' [gz]='1;31' [bz2]='1;31' [xz]='1;31' [zst]='1;31'
  [7z]='1;31' [rar]='1;31' [tgz]='1;31' [deb]='1;31' [rpm]='1;31' [apk]='1;31'
  [iso]='1;31' [img]='1;31' [bin]='1;31'
  [png]='35' [jpg]='35' [jpeg]='35' [gif]='35' [bmp]='35' [svg]='35'
  [webp]='35' [ico]='35' [tiff]='35'
  [mp3]='36' [flac]='36' [wav]='36' [ogg]='36' [m4a]='36' [aac]='36'
  [mp4]='34' [mkv]='34' [avi]='34' [mov]='34' [webm]='34'
  [py]='36' [sh]='36' [bash]='36' [js]='36' [ts]='36' [c]='36' [cpp]='36'
  [h]='36' [rs]='36' [go]='36' [java]='36' [rb]='36' [php]='36' [lua]='36'
  [pl]='36' [html]='36' [css]='36' [json]='33' [yaml]='33' [yml]='33'
  [toml]='33' [xml]='33' [sql]='33' [md]='32' [csv]='33' [tsv]='33'
)
declare -A ICON_EXT=(
  [py]=🐍 [sh]=📜 [bash]=📜 [js]=📜 [ts]=📜 [c]=📜 [cpp]=📜 [h]=📜 [rs]=⚙
  [go]=⚙ [java]=📜 [rb]=📜 [php]=📜 [pl]=📜 [lua]=📜 [html]=🌐 [css]=🎨
  [json]=🧾 [yaml]=🧾 [yml]=🧾 [toml]=🧾 [xml]=🧾 [sql]=🧾 [md]=📝 [txt]=📄
  [log]=📄 [zip]=📦 [tar]=📦 [gz]=📦 [bz2]=📦 [xz]=📦 [zst]=📦 [7z]=📦
  [rar]=📦 [tgz]=📦 [deb]=📦 [rpm]=📦 [apk]=📦 [iso]=💾 [img]=💾
  [png]=🖼 [jpg]=🖼 [jpeg]=🖼 [gif]=🖼 [bmp]=🖼 [svg]=🖼 [webp]=🖼 [ico]=🖼
  [tiff]=🖼 [mp3]=🎵 [flac]=🎵 [wav]=🎵 [ogg]=🎵 [m4a]=🎵 [aac]=🎵
  [mp4]=🎬 [mkv]=🎬 [avi]=🎬 [mov]=🎬 [webm]=🎬 [pdf]=📕 [doc]=📘 [docx]=📘
  [xls]=📗 [xlsx]=📗 [ppt]=📙 [pptx]=📙 [odt]=📘 [csv]=📊 [tsv]=📊 [lock]=🔒
  [sum]=🔑
)
declare -A ICON_NAME=(
  [makefile]=🛠 [dockerfile]=🐳 [license]=⚖ [readme]=📖 [readme.md]=📖
  [readme.txt]=📖 [.gitignore]=🚫 [.gitattributes]=🚫 [.env]=🔑
)
CTRL_PAT='*['$'\x01''-'$'\x1f'$'\x7f'']*'

ICON_W=2   # display width reserved for one emoji icon

COLOR_ON=0 SINGLE_MODE=0 GIT_ACTIVE=0
# paint DEST CODE TEXT — wrap TEXT in ANSI CODE (no-op when color off)
paint() {
  if (( COLOR_ON )) && [[ -n ${2:-} ]]; then printf -v "$1" '\e[%sm%s\e[0m' "$2" "$3"
  else printf -v "$1" '%s' "$3"; fi
}

# human_size BYTES → REPLY (like ls -h: 4.0K 15M; --si → 1000-based)
human_size() {
  local b=$1 div=1024 names=(B K M G T P) i=0 den=1 q10 int frac
  (( OPT_SI )) && div=1000
  if (( b < div )); then REPLY="${b}B"; return; fi
  while (( b >= den * div && i < 5 )); do den=$(( den * div )); i=$(( i + 1 )); done
  if (( b <= 900719925474099 )); then            # keep b*10 inside 2^63
    q10=$(( (b * 10 + den / 2) / den ))
    while (( q10 >= div * 10 && i < 5 )); do
      i=$(( i + 1 )); den=$(( den * div ))
      q10=$(( (b * 10 + den / 2) / den ))
    done
    int=$(( q10 / 10 )); frac=$(( q10 % 10 ))
    if (( int < 10 )); then REPLY="$int.$frac${names[i]}"; else REPLY="$int${names[i]}"; fi
  else
    REPLY="$(( b / den ))${names[i]}"
  fi
}

# size_str BYTES → REPLY honoring --bytes / -h / --si / --block-size
size_str() {
  local b=$1
  if (( OPT_BYTES )); then REPLY=$b; return; fi
  if (( OPT_HUMAN )); then human_size "$b"; return; fi
  if (( OPT_BLOCKSIZE > 1 )); then b=$(( (b + OPT_BLOCKSIZE - 1) / OPT_BLOCKSIZE )); fi
  REPLY=$b
}

# relative_time EPOCH → REPLY ("2h")
relative_time() {
  local d=$(( NOW - $1 )); (( d < 0 )) && d=$(( -$d ))
  if      (( d < 60 ));      then REPLY="${d}s"
  elif  (( d < 3600 ));      then REPLY="$(( d / 60 ))m"
  elif  (( d < 86400 ));     then REPLY="$(( d / 3600 ))h"
  elif  (( d < 2592000 ));   then REPLY="$(( d / 86400 ))d"
  elif  (( d < 31536000 ));  then REPLY="$(( d / 2592000 ))mo"
  else                            REPLY="$(( d / 31536000 ))y"
  fi
}

# fmt_time EPOCH → REPLY per --time-style
fmt_time() {
  local t=$1
  if (( t <= 0 )); then REPLY='?'; return; fi
  case $OPT_TIME_STYLE in
    relative) relative_time "$t"; REPLY="$REPLY ago" ;;
    long-iso) printf -v REPLY '%(%Y-%m-%d %H:%M)T' "$t" ;;
    full-iso) printf -v REPLY '%(%Y-%m-%d %H:%M:%S)T' "$t" ;;
    iso)      printf -v REPLY '%(%Y-%m-%d)T' "$t" ;;
    *)        local d=$(( NOW - t )); (( d < 0 )) && d=0
              if (( d < 15552000 )); then printf -v REPLY '%(%b %e %H:%M)T' "$t"
              else printf -v REPLY '%(%b %e  %Y)T' "$t"; fi ;;
  esac
}

# sanitize_name RAW → REPLY (newline/tab safe, -b escape, -q hide)
sanitize_name() {
  local s=$1 j c out
  s=${s//$'\n'/\\n} s=${s//$'\t'/\\t} s=${s//$'\r'/\\r}
  if (( OPT_ESCAPE )) && [[ $s == $CTRL_PAT ]]; then
    out=''
    for (( j = 0; j < ${#s}; j++ )); do
      c=${s:j:1}
      if [[ $c == $'\x01' || $c == $'\x02' || $c == $'\x03' || $c == $'\x04' || $c == $'\x05' || $c == $'\x06' || $c == $'\x0e' || $c == $'\x0f' || $c == $'\x10' || $c == $'\x11' || $c == $'\x12' || $c == $'\x13' || $c == $'\x14' || $c == $'\x15' || $c == $'\x16' || $c == $'\x17' || $c == $'\x18' || $c == $'\x19' || $c == $'\x1a' || $c == $'\x1b' || $c == $'\x1c' || $c == $'\x1d' || $c == $'\x1e' || $c == $'\x1f' || $c == $'\x7f' ]]; then
        printf -v c '\x%02x' $(( $(printf '%d' "'$c") ))
      fi
      out+=$c
    done
    s=$out
  elif (( OPT_HIDECTRL )) && [[ $s == $CTRL_PAT ]]; then
    out=''
    for (( j = 0; j < ${#s}; j++ )); do
      c=${s:j:1}
      if [[ $c == $'\x01' || $c == $'\x02' || $c == $'\x03' || $c == $'\x04' || $c == $'\x05' || $c == $'\x06' || $c == $'\x0e' || $c == $'\x0f' || $c == $'\x10' || $c == $'\x11' || $c == $'\x12' || $c == $'\x13' || $c == $'\x14' || $c == $'\x15' || $c == $'\x16' || $c == $'\x17' || $c == $'\x18' || $c == $'\x19' || $c == $'\x1a' || $c == $'\x1b' || $c == $'\x1c' || $c == $'\x1d' || $c == $'\x1e' || $c == $'\x1f' || $c == $'\x7f' ]]; then
        c='?'
      fi
      out+=$c
    done
    s=$out
  fi
  REPLY=$s
}

# ext_of NAME → REPLY lowercase extension ('' if none)
ext_of() {
  local n=$1 e=${n##*.}
  [[ $e == "$n" || -z $e ]] && e=''
  REPLY=${e,,}
}

# icon_for TYPE NAME BROKEN → REPLY icon glyph
icon_for() {
  local ty=$1 n=$2 brk=$3 low=${2,,} e
  if (( brk )); then REPLY='🚫'; return; fi
  case $ty in
    d) REPLY='📁'; return ;;
    l) REPLY='🔗'; return ;;
    s) REPLY='🔌'; return ;;
    p) REPLY='🚰'; return ;;
    b|c) REPLY='🗄'; return ;;
  esac
  [[ -n ${ICON_NAME[$low]:-} ]] && { REPLY=${ICON_NAME[$low]}; return; }
  ext_of "$n"; e=$REPLY
  if [[ -n $e && -n ${ICON_EXT[$e]:-} ]]; then REPLY=${ICON_EXT[$e]}; return; fi
  if [[ ${PERM:-} == *x* || ${EXEC:-0} == 1 ]]; then REPLY='⚡'; return; fi
  REPLY='📄'
}

# color_for TYPE NAME SIZE BROKEN → REPLY ANSI code ('' = plain)
color_for() {
  local ty=$1 n=$2 sz=$3 brk=$4 e
  (( brk )) && { REPLY='1;31'; return; }
  case $ty in
    l) REPLY='1;36'; return ;;
    d) REPLY='1;34'; return ;;
    s) REPLY='1;35'; return ;;
    p) REPLY='33';    return ;;
    b|c) REPLY='1;33'; return ;;
  esac
  ext_of "$n"; e=$REPLY
  if [[ -n $e && -n ${EXT_COLOR[$e]:-} ]]; then REPLY=${EXT_COLOR[$e]}; return; fi
  if (( sz >= 1073741824 )); then REPLY='1;31'; return; fi
  if (( sz >= 1048576 ));    then REPLY='1;33'; return; fi
  case $n in *~|*.bak|*.swp|*.swo) REPLY='2;37'; return ;; esac
  REPLY=''
}
# ============================ scanning / parsing ============================
# Record format: 17 fields joined by SEP, records NUL-separated by find:
#   type perm octal size blocks inode links user uid group gid mtime atime
#   ctime birth target name
FIND_HAS_BIRTH=1
if [[ $(find "$PWD" -maxdepth 0 -printf '%W' 2>/dev/null) == '%W' ]]; then
  FIND_HAS_BIRTH=0
fi
BIRTH_D='%W'
(( FIND_HAS_BIRTH )) || BIRTH_D='-'
FMT="%y$SEP%M$SEP%m$SEP%s$SEP%b$SEP%i$SEP%n$SEP%u$SEP%U$SEP%g$SEP%G$SEP%T@$SEP%A@$SEP%C@$SEP$BIRTH_D$SEP%l$SEP%f$SEP%p\\0"

CUR_FP=''        # normalized absolute path of the directory being scanned
CUR_SCAN=''      # find path (may end in /. to force symlink-dir descent)
CUR_REL=''       # path relative to git root ('' for the repo root itself)
SCAN_ERR=0

# norm_path P → REPLY: absolute, ./.. resolved, symlinks NOT resolved
norm_path() {
  local p=$1 part
  [[ $p == /* ]] || p="$PWD/$p"
  local -a parts=() out=()
  IFS=/ read -ra parts <<< "$p"
  for part in "${parts[@]}"; do
    case $part in
      ''|.) ;;
      ..) local n=${#out[@]}; (( n > 0 )) && out=("${out[@]:0:n-1}") ;;
      *) out+=("$part") ;;
    esac
  done
  local oldifs=$IFS
  IFS=/
  REPLY="/${out[*]}"
  IFS=$oldifs
  [[ $REPLY == / ]] && REPLY=/
}

# scan_dir FINDPATH — fill RECORDS (raw, unfiltered)
scan_dir() {
  local -a found=()
  SCAN_ERR=0
  mapfile -t -d '' found < <(find "$1" -maxdepth 1 -mindepth 1 -printf "$FMT" 2>/dev/null)
  if (( ${#found[@]} == 0 )) && [[ ! -r $1 || ! -x $1 ]]; then
    printf "%s: cannot open directory '%s': Permission denied\n" "$PROG" "$1" >&2
    FAIL=1; SCAN_ERR=1
  fi
  RECORDS=("${found[@]}")
}

# single_record PATH — stat one arbitrary path (for -d and plain file args)
single_record() {
  local p=$1
  if [[ ! -e $p && ! -L $p ]]; then
    printf "%s: cannot access '%s': No such file or directory\n" "$PROG" "$p" >&2
    FAIL=1
    return 1
  fi
  local -a one=()
  mapfile -t -d '' one < <(find "$p" -maxdepth 0 -printf "$FMT" 2>/dev/null)
  if (( ${#one[@]} == 0 )); then
    one=( "f${SEP}?${SEP}0${SEP}0${SEP}0${SEP}0${SEP}1${SEP}?${SEP}0${SEP}?${SEP}0${SEP}0${SEP}0${SEP}0${SEP}0${SEP}${SEP}${p##*/}" )
  fi
  RECORDS=("${one[@]}")
}

# ---------------------------------------------------------------------------
# git integration (one status call per run)
# ---------------------------------------------------------------------------
GIT_READY=0 GIT_ROOT='' GIT_BRANCH='' GIT_CHG=0
declare -A GST GDIRST

git_setup() {
  [[ $OPT_GIT == off ]] && return 0
  command -v git >/dev/null 2>&1 || return 0
  local top
  top=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || return 0
  GIT_ROOT=$top
  GIT_BRANCH=$(git -C "$top" branch --show-current 2>/dev/null)
  [[ -z $GIT_BRANCH ]] && GIT_BRANCH=$(git -C "$top" rev-parse --short HEAD 2>/dev/null)
  GIT_READY=1
  local -a raw=()
  mapfile -t -d '' raw < <(git -C "$top" status --porcelain=v1 -z --untracked-files=all --ignored=traditional 2>/dev/null)
  local r xy p cnt=${#raw[@]} j=0
  while (( j < cnt )); do
    r=${raw[j]}; j=$(( j + 1 ))
    ((${#r} > 3)) || continue
    xy=${r:0:2}; p=${r:3}
    if [[ $xy == R* || $xy == C* ]]; then j=$(( j + 1 )); fi   # skip orig path
    if [[ $p == */ ]]; then GDIRST[$p]=$xy; else GST[$p]=$xy; fi
  done
  local k v
  for k in "${!GST[@]}"; do
    v=${GST[$k]}
    [[ $v == '!!' ]] && continue
    [[ ${v:0:1} == '?' && $v != '??' ]] && continue
    GIT_CHG=$(( GIT_CHG + 1 ))
  done
}

# git_letter REL → REPLY single status letter or '' (unchanged / outside repo)
git_letter() {
  REPLY=''
  (( GIT_READY )) || return 0
  local s=${GST[$1]:-} k
  if [[ -z $s ]]; then
    for k in "${!GDIRST[@]}"; do
      [[ $1 == "$k"* ]] && { s=${GDIRST[$k]}; break; }
    done
  fi
  [[ -z $s ]] && return 0
  case $s in
    '!!') REPLY='i' ;;
    *U*|DD|AA) REPLY='!' ;;
    *D*) REPLY='D' ;;
    ?\ *|?T*|*T) REPLY='M' ;;
    *A*) REPLY='A' ;;
    *M*) REPLY='M' ;;
    *R*) REPLY='R' ;;
    *C*) REPLY='C' ;;
    '??') REPLY='?' ;;
    *) REPLY='M' ;;
  esac
}

# git_color LETTER → REPLY code
git_color() {
  case $1 in
    M) REPLY='33' ;; A) REPLY='32' ;; D) REPLY='1;31' ;; R) REPLY='35' ;;
    C) REPLY='36' ;; '?') REPLY='1;33' ;; '!') REPLY='1;41' ;; i) REPLY='2;37' ;;
    *) REPLY='' ;;
  esac
}

# ---------------------------------------------------------------------------
# filters
# ---------------------------------------------------------------------------
# match_entry NAME TYPE SIZE PERM → 0 = keep
match_entry() {
  local n=$1 ty=$2 sz=$3 pm=$4 p
  if [[ $n == .* ]]; then
    if (( OPT_ALMOST )) && [[ $n == . || $n == .. ]]; then return 1; fi
    if (( ! OPT_ALL && ! OPT_ALMOST )); then return 1; fi
  fi
  if (( OPT_NO_BACKUP )); then
    case $n in *~|*.bak|*.swp|*.swo|*.orig|"#"*"#") return 1 ;; esac
  fi
  for p in "${OPT_EXCLUDES[@]}"; do [[ $n == $p ]] && return 1; done
  for p in "${OPT_EXREGEX[@]}";  do [[ $n =~ $p ]] && return 1; done
  local have_f=0 m=0
  (( ${#OPT_FILTERS[@]} || ${#OPT_GREPS[@]} || ${#OPT_FIND[@]} )) && have_f=1
  if (( have_f )); then
    for p in "${OPT_FILTERS[@]}" "${OPT_FIND[@]}"; do
      [[ $n == $p ]] && { m=1; break; }
    done
    if (( ! m )); then
      for p in "${OPT_GREPS[@]}"; do [[ $n =~ $p ]] && { m=1; break; }; done
    fi
    (( m )) || return 1
  fi
  if (( OPT_DIRS_ONLY )); then [[ $ty != d ]] && return 1; fi
  if (( OPT_FILES_ONLY )); then [[ $ty == d ]] && return 1; fi
  if (( OPT_LINKS_ONLY )); then [[ $ty != l ]] && return 1; fi
  if (( OPT_EXEC_ONLY )); then [[ $pm != *x* ]] && return 1; fi
  (( OPT_MIN_SIZE > 0 && sz < OPT_MIN_SIZE )) && return 1
  (( OPT_MAX_SIZE > 0 && sz > OPT_MAX_SIZE )) && return 1
  return 0
}

# parse_records — filter RECORDS into parallel arrays
parse_records() {
  NAME=(); TYPE=(); PERM=(); OCT=(); SIZE=(); BLKS=(); INODE=(); LINKS=()
  USER=(); USRID=(); GROUP=(); GID=(); MTIME=(); ATIME=(); CTIME=(); BIRTH=()
  TARGET=(); BROKEN=(); EXEC=(); GITST=()
  local -a F
  local rec f_type f_perm f_oct f_size f_blk f_ino f_ln f_usr f_uid f_grp
  local f_gid f_mt f_at f_ct f_birth f_tgt f_name f_rel gl brk ex
  for rec in "${RECORDS[@]}"; do
    readarray -t -d "$SEP" F <<< "$rec"
    ((${#F[@]} >= 18)) || continue
    f_name=${F[16]}
    f_path=${F[17]%$'\n'}
    f_type=${F[0]:-?}; f_perm=${F[1]:-}; f_oct=${F[2]:-0}; f_size=${F[3]:-0}
    f_blk=${F[4]:-0}; f_ino=${F[5]:-0}; f_ln=${F[6]:-1}
    f_usr=${F[7]:-?}; f_uid=${F[8]:-0}; f_grp=${F[9]:-?}; f_gid=${F[10]:-0}
    f_mt=${F[11]:-0}; f_mt=${f_mt%%.*}; f_at=${F[12]:-0}; f_at=${f_at%%.*}
    f_ct=${F[13]:-0}; f_ct=${f_ct%%.*}
    f_birth=${F[14]:-0}; [[ $f_birth == -* ]] && f_birth=0
    f_tgt=${F[15]:-}
    match_entry "$f_name" "$f_type" "$f_size" "$f_perm" || continue
    brk=0
    if [[ $f_type == l && -n $f_tgt ]]; then
      local chk=$f_path; [[ -z $chk ]] && chk="$CUR_SCAN/$f_name"
      [[ -e $chk ]] || brk=1
    fi
    gl=''
    if (( GIT_ACTIVE )); then
      if (( SINGLE_MODE )); then
        f_rel=${f_path#"$GIT_ROOT/"}; [[ $f_rel == "$f_path" ]] && f_rel=''
      else
        f_rel=$f_name; [[ -n $CUR_REL ]] && f_rel="$CUR_REL/$f_name"
      fi
      git_letter "$f_rel"; gl=$REPLY
    fi
    if (( OPT_GIT_CHANGES )); then [[ -z $gl || $gl == i ]] && continue; fi
    if [[ $f_perm == *x* && $f_type != d && $f_type != l ]]; then ex=1; else ex=0; fi
    NAME+=("$f_name"); TYPE+=("$f_type"); PERM+=("$f_perm"); OCT+=("$f_oct")
    SIZE+=("$f_size"); BLKS+=("$f_blk"); INODE+=("$f_ino"); LINKS+=("$f_ln")
    USER+=("$f_usr"); USRID+=("$f_uid"); GROUP+=("$f_grp"); GID+=("$f_gid")
    MTIME+=("$f_mt"); ATIME+=("$f_at"); CTIME+=("$f_ct"); BIRTH+=("$f_birth")
    TARGET+=("$f_tgt"); BROKEN+=("$brk"); EXEC+=("$ex"); GITST+=("$gl")
  done
}

# ---------------------------------------------------------------------------
# sorting
# ---------------------------------------------------------------------------
ORDER=()
permute_one() {
  local -n src=$1
  local -a tmp=()
  local i
  for i in "${ORDER[@]}"; do tmp+=("${src[i]:-}"); done
  src=("${tmp[@]}")
}
apply_order() {
  local v
  for v in NAME TYPE PERM OCT SIZE BLKS INODE LINKS USER USRID GROUP GID MTIME \
           ATIME CTIME BIRTH TARGET BROKEN EXEC GITST; do
    permute_one "$v"
  done
}

sort_entries() {
  ORDER=()
  local n=${#NAME[@]} i k e
  (( n == 0 )) && return 0
  if [[ $OPT_SORT == none ]]; then
    for (( i = 0; i < n; i++ )); do ORDER+=("$i"); done
    return 0
  fi
  local -a lines=() out=()
  for (( i = 0; i < n; i++ )); do
    case $OPT_SORT in
      size)   printf -v k '%020d' "${SIZE[i]:-0}" ;;
      inode)  printf -v k '%012d' "${INODE[i]:-0}" ;;
      version) k=${NAME[i]//$'\n'/\\n} ;;
      ext)    ext_of "${NAME[i]:-}"; k="$REPLY$SEP${NAME[i]//$'\n'/\\n}" ;;
      time)   case $OPT_TIME in
                atime) e=${ATIME[i]:-0} ;;
                ctime) e=${CTIME[i]:-0} ;;
                birth) e=${BIRTH[i]:-0}; (( e == 0 )) && e=${MTIME[i]:-0} ;;
                *) e=${MTIME[i]:-0} ;;
              esac
              printf -v k '%013d' "$e" ;;
      *)      k=${NAME[i]//$'\n'/\\n} ;;
    esac
    lines+=("$k$SEP$i")
  done
  local -a flags=(-t "$SEP" -k1,1 -k2,2n)
  [[ $OPT_SORT == version ]] && flags=(-t "$SEP" -k1,1V -k2,2n)
  [[ $OPT_SORT == ext ]] && flags=(-t "$SEP" -k1,1 -k2,2 -k3,3n)
  # ls semantics: -S and -t are descending by default, -r flips them
  if [[ $OPT_SORT == size || $OPT_SORT == time ]]; then
    (( OPT_REVERSE )) || flags+=(-r)
  else
    (( OPT_REVERSE )) && flags+=(-r)
  fi
  mapfile -t out < <(printf '%s\n' "${lines[@]}" | LC_ALL=C sort "${flags[@]}")
  local l
  for l in "${out[@]}"; do ORDER+=("${l##*"$SEP"}"); done
  if [[ $OPT_GROUP_DIRS != none ]]; then
    local -a a=() b=()
    for i in "${ORDER[@]}"; do
      if [[ ${TYPE[i]:-} == d ]]; then a+=("$i"); else b+=("$i"); fi
    done
    if [[ $OPT_GROUP_DIRS == first ]]; then ORDER=("${a[@]}" "${b[@]}")
    else ORDER=("${b[@]}" "${a[@]}"); fi
  fi
}
# ============================ shared display bits ===========================
TERM_W=${COLUMNS:-0}
tty_stdout() { [[ -t 1 ]]; }

# entry_color IDX → REPLY
entry_color() {
  color_for "${TYPE[$1]:-}" "${NAME[$1]:-}" "${SIZE[$1]:-0}" "${BROKEN[$1]:-0}"
}

# display_name IDX → REPLY sanitized (+ -Q quotes)
display_name() {
  local s
  sanitize_name "${NAME[$1]:-}"
  s=$REPLY
  (( OPT_QUOTE )) && s="\"$s\""
  REPLY=$s
}

# name_suffix IDX → REPLY ("classify char" + " [git letter]")
name_suffix() {
  local s='' ty=${TYPE[$1]:-}
  if (( OPT_CLASSIFY )); then
    case $ty in
      d) s='/' ;; l) s='@' ;; p) s='|' ;; s) s='=' ;; b|c) s='>' ;;
      *) (( ${EXEC[$1]:-0} == 1 )) && s='*' ;;
    esac
  fi
  [[ -n ${GITST[$1]:-} ]] && s="$s [${GITST[$1]}]"
  REPLY=$s
}

# icon_part IDX → REPLY ("icon " or '')
icon_part() {
  if (( OPT_ICONS )); then
    icon_for "${TYPE[$1]:-}" "${NAME[$1]:-}" "${BROKEN[$1]:-0}"
    REPLY="$REPLY "
  else
    REPLY=''
  fi
}

# name_cluster IDX TOTW → REPLY colored icon+name+sfx cluster
# TOTW > 0: pad the name so the whole cluster is exactly TOTW columns wide
# TOTW <= 0: no padding
name_cluster() {
  local i=$1 totw=$2 ic nm npad cc rest col out pad
  icon_part "$i"; ic=$REPLY
  entry_color "$i"; col=$REPLY
  display_name "$i"; nm=$REPLY
  name_suffix "$i"
  cc=${REPLY:0:1}; rest=${REPLY:1}
  if (( totw > 0 )); then
    pad=$(( totw - ${#nm} - ${#cc} - ${#rest} ))
    (( pad < 0 )) && pad=0
    printf -v npad '%-*s' "$pad" "$nm"
  else
    npad=$nm
  fi
  paint nm "$col" "$npad"
  out=$ic$nm$cc
  if [[ -n $rest ]]; then
    gl=${rest:2:1}
    git_color "$gl"
    paint rest "${REPLY}" "$rest"
    out+=$rest
  fi
  REPLY=$out
}

# is_mountpoint DIRPATH → 0/1 (parent device compared against DIRPATH)
is_mountpoint() {
  local d=$1 pd
  pd=$(dirname -- "$1") || return 1
  [[ $(stat -c '%D' -- "$pd" 2>/dev/null) != $(stat -c '%D' -- "$d" 2>/dev/null) ]]
}

# perms_color OCTAL PERM → REPLY
perms_color() {
  local o=$1
  case $o in
    ?77|*77) REPLY='33' ;;           # world-writable
    [47]??|[26]??|*t|*T) REPLY='35' ;; # suid/sgid/sticky
    *) REPLY='37' ;;
  esac
}

# date_color EPOCH → REPLY
date_color() {
  local d=$(( NOW - $1 )); (( d < 0 )) && d=0
  if (( d < 3600 )); then REPLY='1;36'
  elif (( d < 86400 )); then REPLY='36'
  elif (( d > 31536000 )); then REPLY='2;37'
  else REPLY=''; fi
}

# size_color BYTES → REPLY
size_color() {
  if (( $1 >= 1073741824 )); then REPLY='1;31'
  elif (( $1 >= 1048576 )); then REPLY='1;33'
  else REPLY=''; fi
}

# ============================ renderers =====================================
# render_simple — one entry per line (single), grid (down-fill), across
render_simple() {
  local n=${#NAME[@]}
  (( n == 0 )) && return 0
  local -a cells=()
  local i maxw=0 w ncols nrows r cc idx out
  for (( i = 0; i < n; i++ )); do
    display_name "$i"; w=${#REPLY}
    name_suffix "$i"; w=$(( w + ${#REPLY} + OPT_ICONS * ICON_W ))
    cells+=("$i")
    (( w > maxw )) && maxw=$w
  done
  if [[ $OPT_FORMAT == single ]]; then
    for i in "${cells[@]}"; do
      name_cluster "$i" 0
      printf '%s\n' "$REPLY"
    done
    return 0
  fi
  local tw=$TERM_W
  (( tw <= 0 )) && tw=80
  ncols=$(( (tw + 2) / (maxw + 2) ))
  (( ncols < 1 )) && ncols=1
  (( ncols > n )) && ncols=$n
  nrows=$(( (n + ncols - 1) / ncols ))
  if [[ $OPT_FORMAT == across ]]; then
    # fill across: consecutive entries share a row
    for (( r = 0; r < n; r += ncols )); do
      out=''
      for (( i = r; i < r + ncols && i < n; i++ )); do
        name_cluster "$i" "$maxw"
        out+="$REPLY"$'  '
      done
      printf '%s\n' "${out%$'  '}"
    done
    return 0
  fi
  # grid: fill down like ls
  for (( r = 0; r < nrows; r++ )); do
    out=''
    for (( cc = 0; cc < ncols; cc++ )); do
      idx=$(( cc * nrows + r ))
      (( idx >= n )) && continue
      name_cluster "$idx" "$maxw"
      out+="$REPLY"$'  '
    done
    printf '%s\n' "${out%$'  '}"
  done
}

# render_comma — -m comma separated
render_comma() {
  local n=${#NAME[@]} i out=''
  (( n == 0 )) && return 0
  for (( i = 0; i < n; i++ )); do
    (( i > 0 )) && out+=', '
    name_cluster "$i" 0
    out+=$REPLY
  done
  printf '%s\n' "$out"
}

# render_long — -l table with totals header
render_long() {
  local n=${#NAME[@]}
  if (( n == 0 )); then
    [[ $OPT_RECURSIVE == 1 ]] || printf 'total 0 (0 entries)\n'
    return 0
  fi
  local -a szs=() dates=()
  local i t tkey maxlnk=1 maxusr=0 maxgrp=0 maxsz=1 maxino=1 maxdate=0
  local totblk=0 lensz
  for (( i = 0; i < n; i++ )); do
    size_str "${SIZE[i]:-0}"; szs+=("$REPLY")
    (( ${#REPLY} > maxsz )) && maxsz=${#REPLY}
    case $OPT_TIME in
      atime) t=${ATIME[i]:-0} ;; ctime) t=${CTIME[i]:-0} ;;
      birth) t=${BIRTH[i]:-0}; (( t == 0 )) && t=${MTIME[i]:-0} ;;
      *) t=${MTIME[i]:-0} ;;
    esac
    fmt_time "$t"; dates+=("$REPLY")
    (( ${#REPLY} > maxdate )) && maxdate=${#REPLY}
    (( ${LINKS[i]:-1} > maxlnk )) && maxlnk=${LINKS[i]}
    (( ${#USER[i]} > maxusr )) && maxusr=${#USER[i]}
    (( ${#GROUP[i]} > maxgrp )) && maxgrp=${#GROUP[i]}
    (( ${INODE[i]:-0} > maxino )) && maxino=${INODE[i]}
    totblk=$(( totblk + ${BLKS[i]:-0} ))
  done
  size_str "$(( totblk * 512 ))"
  printf 'total %s (%d entries)\n' "$REPLY" "$n"
  local ic pc lc uc gc sc dc nm npad tgt tgtc gl rest sfx
  for (( i = 0; i < n; i++ )); do
    (( OPT_INODE )) && printf '%*d ' "${#maxino}" "${INODE[i]:-0}"
    perms_color "${OCT[i]:-0}" "${PERM[i]:-}"
    paint pc "$REPLY" "${PERM[i]:-}"
    printf -v lc '%*s' "${#maxlnk}" "${LINKS[i]:-1}"
    printf -v uc '%-*s' "$maxusr" "${USER[i]:-?}"
    printf -v gc '%-*s' "$maxgrp" "${GROUP[i]:-?}"
    if (( OPT_NUMERIC )); then
      printf -v uc '%*s' "$maxusr" "${USRID[i]:-0}"
      printf -v gc '%*s' "$maxgrp" "${GID[i]:-0}"
    fi
    size_color "${SIZE[i]:-0}"; paint sc "$REPLY" "${szs[i]}"
    date_color "${MTIME[i]:-0}"; paint dc "$REPLY" "${dates[i]}"
    icon_part "$i"; ic=$REPLY
    entry_color "$i"; gl=$REPLY   # name color (reuse var)
    display_name "$i"; nm=$REPLY
    if (( OPT_OCTAL )); then pc="$pc"' ('"${OCT[i]:-0}"')'; fi
    printf '%s %s %s %s %s %s %s ' "$pc" "$lc" "$uc" "$gc" "$sc" "$dc"
    local line=$ic; paint nm2 "$gl" "$nm"; line+=$nm2
    name_suffix "$i"
    cc=${REPLY:0:1}; rest=${REPLY:1}
    line+=$cc
    if [[ -n $rest ]]; then
      gl2=${rest:2:1}; git_color "$gl2"; paint restc "$REPLY" "$rest"; line+=$restc
    fi
    if [[ ${TYPE[i]:-} == l && -n ${TARGET[i]:-} ]]; then
      sanitize_name "${TARGET[i]:-}"; tgt=$REPLY
      if (( ${BROKEN[i]:-0} == 1 )); then paint tgtc '1;31' "$tgt"
      else color_for l "$tgt" 0 0; paint tgtc "$REPLY" "$tgt"; fi
      line+=" $C_DIM-> $tgtc"
    fi
    if (( OPT_MOUNTS )) && [[ ${TYPE[i]:-} == d ]] && is_mountpoint "$CUR_SCAN/${NAME[i]}"; then
      line+=" $C_DIM[mountpoint]"
    fi
    printf '%s\n' "$line"
  done
}
# ============================ tree / recursive ==============================
TREE_DIRS=0 TREE_FILES=0 TREE_BYTES=0
SEEN_INO=''

# is_dir_descendable SCANPATH NAME TYPE BROKEN DEPTH → sets DESC_OK, DESC_HINT
desc_check() {
  local ty=$4 brk=$5 dep=$3
  DESC_OK=1 DESC_HINT=''
  if [[ $4 == d ]]; then :;
  elif [[ $4 == l && $OPT_FOLLOW == 1 ]]; then
    if (( brk )); then DESC_OK=0; DESC_HINT=" (broken link)"; return; fi
    [[ -d $1/$2 ]] || { DESC_OK=0; return 0; }
    (( brk )) && { DESC_OK=0; DESC_HINT=' (broken link)'; return; }
  else
    DESC_OK=0
    if (( OPT_LEVEL > 0 && dep >= OPT_LEVEL )); then DESC_HINT=' (max depth)'; fi
    return 0
  fi
  (( OPT_LEVEL > 0 && dep >= OPT_LEVEL )) && { DESC_OK=0; DESC_HINT=' (max depth)'; return 0; }
  if (( OPT_FOLLOW )); then
    local di
    di=$(stat -c '%d:%i' -- "$1/$2" 2>/dev/null) || { DESC_OK=0; DESC_HINT=' (inaccessible)'; return 0; }
    if [[ -n ${SEEN_INO[*]:-} ]] && [[ " ${SEEN_INO[*]} " == *" $di "* ]]; then
      DESC_OK=0; DESC_HINT=' (already visited)'
    else
      SEEN_INO+=("$di")
    fi
  fi
}

# render_tree ROOTDISPLAY SCANPATH GITREL DEPTH — walk and print (two-pass:
# all display lines of one directory are precomputed before recursing, so the
# child scans cannot clobber the parent's parsed arrays)
render_tree() {
  local disp=$1 sp=$2 rel=$3 dep=$4 is_root=$5
  scan_dir "$sp"
  CUR_FP=$sp; CUR_SCAN=$sp; CUR_REL=$rel
  parse_records
  sort_entries
  apply_order
  local n=${#NAME[@]} i
  if (( is_root == 0 && n == 0 )); then
    printf '%s%s\n' "$TREE_PREFIX" "$C_DIM(empty)$Z"
    return 0
  fi
  local -a lines=() types=() names=() descs=() rels=() conns=()
  local connch conn hint meta szv tmv szc dc pc
  for (( i = 0; i < n; i++ )); do
    if (( i == n - 1 )); then connch='└── '; conn='    '
    else connch='├── '; conn='│   '; fi
    meta=''
    if [[ $OPT_TREE_META == size || $OPT_TREE_META == long ]]; then
      size_str "${SIZE[i]:-0}"; szv=$REPLY
      size_color "${SIZE[i]:-0}"; paint szc "$REPLY" "$szv"
      meta+="$szc "
    fi
    if [[ $OPT_TREE_META == long ]]; then
      perms_color "${OCT[i]:-0}" "${PERM[i]:-}"; paint pc "$REPLY" "${PERM[i]:-}"
      fmt_time "${MTIME[i]:-0}"; tmv=$REPLY
      date_color "${MTIME[i]:-0}"; paint dc "$REPLY" "$tmv"
      meta="$pc $szv $dc "
    fi
    desc_check "$sp" "${NAME[i]:-}" "$dep" "${TYPE[i]:-}" "${BROKEN[i]:-0}"
    name_cluster "$i" 0
    lines+=("$TREE_PREFIX$connch$meta$REPLY${DESC_HINT:+$C_DIM${DESC_HINT}${Z}}")
    types+=("${TYPE[i]:-}"); names+=("${NAME[i]:-}")
    descs+=("$DESC_OK"); rels+=("${rel:+$rel/}${NAME[i]:-}"); conns+=("$conn")
    if [[ ${TYPE[i]:-} == d ]]; then
      TREE_DIRS=$(( TREE_DIRS + 1 ))
    elif [[ ${TYPE[i]:-} != l || ${BROKEN[i]:-0} == 0 ]]; then
      TREE_FILES=$(( TREE_FILES + 1 ))
      TREE_BYTES=$(( TREE_BYTES + ${SIZE[i]:-0} ))
    fi
  done
  local cscan
  for (( i = 0; i < n; i++ )); do
    printf '%s\n' "${lines[i]}"
    if [[ ${types[i]} == d || ( ${types[i]} == l && ${descs[i]} == 1 ) ]]; then
      if (( ${descs[i]} )); then
        local saved_prefix=$TREE_PREFIX
        cscan="$sp/${names[i]}"
        [[ ${types[i]} == l ]] && cscan="$sp/${names[i]}/."
        TREE_PREFIX="$TREE_PREFIX${conns[i]}"
        render_tree "${names[i]}" "$cscan" "${rels[i]}" $(( dep + 1 )) 0
        TREE_PREFIX=$saved_prefix
      fi
    fi
  done
}

# render_recursive ROOTDISPLAY SCANPATH GITREL — ls -R style with headers
IN_RECURSIVE=0
render_recursive() {
  local disp=$1 sp=$2 rel=$3 depth=${4:-0} i
  IN_RECURSIVE=1
  paint hdr '1;37' "$disp:"
  printf '%s\n' "$hdr"
  entry_scan "$sp" "$rel"
  case $OPT_SUB_FORMAT in
    long) render_long ;;
    comma) render_comma ;;
    *) render_simple ;;
  esac
  printf '\n'
  local n=${#NAME[@]} i
  local -a sub=()
  for (( i = 0; i < n; i++ )); do
    [[ ${TYPE[i]:-} == d ]] || continue
    (( OPT_LEVEL > 0 && depth + 1 >= OPT_LEVEL )) && continue
    sub+=("${NAME[i]:-}")
  done
  local d
  for d in "${sub[@]}"; do
    render_recursive "${rel:+$rel/}$d" "$sp/$d" "${rel:+$rel/}$d" $(( depth + 1 ))
  done
  IN_RECURSIVE=0
}

# entry_scan SCANPATH GITREL — scan + parse + sort + apply (common helper)
entry_scan() {
  scan_dir "$1"
  CUR_FP=$1; CUR_SCAN=$1; CUR_REL=$2
  parse_records
  sort_entries
  apply_order
}

# header / footer
print_header() {
  (( OPT_HEADER )) || return 0
  local h
  paint h '1;37' "$1"
  if (( GIT_READY )) && [[ $OPT_GIT != off && -n $GIT_BRANCH ]]; then
    printf '%s %s· %s%s\n' "$h" "$C_DIM" "$GIT_BRANCH" "$Z"
  else
    printf '%s\n' "$h"
  fi
}

print_footer() {
  (( OPT_FOOTER )) || return 0
  local out="$N_FILES files"
  (( N_DIRS > 0 )) && out="$N_DIRS directories, $N_FILES files"
  if (( TOT_BYTES > 0 )); then
    local saved_bytes=$OPT_BYTES
    human_size "$TOT_BYTES"
    out="$out · $REPLY"
  fi
  if (( GIT_READY )) && [[ $OPT_GIT != off && -n $GIT_BRANCH ]]; then
    out="$out · branch $GIT_BRANCH ($GIT_CHG changed)"
  fi
  printf '%s\n' "$C_DIM$out$Z"
}

# ============================ structured outputs ============================
# json_escape RAW → REPLY
json_escape() {
  local s=$1 j c out
  s=${s//\\/\\\\} s=${s//\"/\\\"} s=${s//$'\n'/\\n} s=${s//$'\t'/\\t}
  s=${s//$'\r'/\\r} s=${s//$'\b'/\\b} s=${s//$'\f'/\\f}
  if [[ $s == $CTRL_PAT ]]; then
    out=''
    for (( j = 0; j < ${#s}; j++ )); do
      c=${s:j:1}
      if [[ "$c" < $'\x20' || $c == $'\x7f' ]]; then
        printf -v c '\\u%04x' "'$c"
      fi
      out+=$c
    done
    s=$out
  fi
  REPLY=$s
}
json_q() { json_escape "$1"; REPLY="\"$REPLY\""; }

# type_name FTYPELETTER → REPLY
type_name() {
  case $1 in
    d) REPLY='dir' ;; l) REPLY='symlink' ;; f) REPLY='file' ;;
    b) REPLY='block' ;; c) REPLY='char' ;; p) REPLY='fifo' ;; s) REPLY='socket' ;;
    *) REPLY='unknown' ;;
  esac
}

iso_of() { printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T' "$(( $1 > 0 ? $1 : 0 ))"; }

# F_* flat arrays (filled by collect_flat)
F_PATH=(); F_T=(); F_P=(); F_O=(); F_S=(); F_B=(); F_I=(); F_L=()
F_U=(); F_UID=(); F_G=(); F_GID=(); F_MT=(); F_AT=(); F_CT=(); F_BI=()
F_TG=(); F_NM=(); F_BRK=(); F_EX=(); F_GR=(); F_G=()

# collect_flat SCANPATH GITREL BASEPATH — fill F_* arrays for one directory
collect_flat() {
  local sp=$1 rel=$2 base=$3 i reln
  entry_scan "$sp" "$rel"
  local n=${#NAME[@]}
  for (( i = 0; i < n; i++ )); do
    reln="${base:+$base/}${NAME[i]:-}"
    F_PATH+=("$reln"); F_T+=("${TYPE[i]:-}"); F_P+=("${PERM[i]:-}")
    F_O+=("${OCT[i]:-}"); F_S+=("${SIZE[i]:-0}"); F_B+=("${BLKS[i]:-0}")
    F_I+=("${INODE[i]:-0}"); F_L+=("${LINKS[i]:-1}"); F_U+=("${USER[i]:-?}")
    F_UID+=("${USRID[i]:-0}"); F_GR+=("${GROUP[i]:-?}"); F_GID+=("${GID[i]:-0}")
    F_MT+=("${MTIME[i]:-0}"); F_AT+=("${ATIME[i]:-0}"); F_CT+=("${CTIME[i]:-0}")
    F_BI+=("${BIRTH[i]:-0}"); F_TG+=("${TARGET[i]:-}"); F_NM+=("${NAME[i]:-}")
    F_BRK+=("${BROKEN[i]:-0}"); F_EX+=("${EXEC[i]:-0}"); F_G+=("${GITST[i]:-}")
    if [[ ${TYPE[i]:-} == d && ( OPT_RECURSIVE == 1 || OPT_TREE == 1 ) ]]; then
      (( OPT_LEVEL > 0 && ${CUR_DEPTH:-0} + 1 >= OPT_LEVEL )) && continue
      (( CUR_DEPTH++ ))
      collect_flat "$sp/${NAME[i]:-}" "$reln" "$reln"
      (( CUR_DEPTH-- ))
    fi
  done
}

# csv_field RAW → REPLY
csv_field() {
  local s=$1
  case $s in
    *,*|*\"*|*$'\n'*|*$'\t'*) s="\"${s//\"/\"\"}\"" ;;
  esac
  REPLY=$s
}
# tsv_field RAW → REPLY (tab/newline escaped)
tsv_field() { local s=$1; s=${s//$'\t'/\\t}; s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}; REPLY=$s; }
# md_field RAW → REPLY
md_field() { local s=$1; s=${s//|/\\|}; s=${s//$'\n'/ }; REPLY=$s; }

render_csv() {
  local i n=${#F_PATH[@]}
  printf 'path,name,type,size,blocks,hardlinks,inode,mode,perms,owner,group,mtime,atime,ctime,target,git,executable,hidden,broken\n'
  for (( i = 0; i < n; i++ )); do
    csv_field "${F_PATH[i]}"; local a=$REPLY
    csv_field "${F_NM[i]}"; local b=$REPLY
    type_name "${F_T[i]}"; local t=$REPLY
    csv_field "${F_U[i]}"; local u=$REPLY
    csv_field "${F_GR[i]:-}"; local g=$REPLY
    iso_of "${F_MT[i]}"; local mt=$REPLY
    iso_of "${F_AT[i]}"; local at=$REPLY
    iso_of "${F_CT[i]}"; local ct=$REPLY
    csv_field "${F_TG[i]}"; local tg=$REPLY
    csv_field "${F_G[i]}"; local gg=$REPLY
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
      "$a" "$b" "$t" "${F_S[i]}" "${F_B[i]}" "${F_L[i]}" "${F_I[i]}" \
      "${F_O[i]}" "${F_P[i]}" "$u" "$g" "$mt" "$at" "$ct" "$tg" "$gg" \
      "${F_EX[i]}" "$([[ ${F_NM[i]} == .* ]] && echo true || echo false)" \
      "${F_BRK[i]}"
  done
}

render_tsv() {
  local i n=${#F_PATH[@]}
  printf 'path\tname\ttype\tsize\tblocks\thardlinks\tinode\tmode\tperms\towner\tgroup\tmtime\tatime\tctime\ttarget\tgit\texecutable\thidden\tbroken\n'
  for (( i = 0; i < n; i++ )); do
    tsv_field "${F_PATH[i]}"; local a=$REPLY
    tsv_field "${F_NM[i]}"; local b=$REPLY
    type_name "${F_T[i]}"; local t=$REPLY
    tsv_field "${F_U[i]}"; local u=$REPLY
    tsv_field "${F_GR[i]:-}"; local g=$REPLY
    iso_of "${F_MT[i]}"; local mt=$REPLY
    iso_of "${F_AT[i]}"; local at=$REPLY
    iso_of "${F_CT[i]}"; local ct=$REPLY
    tsv_field "${F_TG[i]}"; local tg=$REPLY
    tsv_field "${F_G[i]}"; local gg=$REPLY
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$a" "$b" "$t" "${F_S[i]}" "${F_B[i]}" "${F_L[i]}" "${F_I[i]}" \
      "${F_O[i]}" "${F_P[i]}" "$u" "$g" "$mt" "$at" "$ct" "$tg" "$gg" \
      "${F_EX[i]}" "$([[ ${F_NM[i]} == .* ]] && echo true || echo false)" \
      "${F_BRK[i]}"
  done
}

render_md() {
  local i n=${#F_PATH[@]}
  printf '| path | name | type | size | mode | owner | group | mtime | git |\n'
  printf '|------|------|------|------|------|-------|-------|-------|-----|\n'
  for (( i = 0; i < n; i++ )); do
    md_field "${F_PATH[i]}"; local a=$REPLY
    md_field "${F_NM[i]}"; local b=$REPLY
    type_name "${F_T[i]}"; local t=$REPLY
    md_field "${F_U[i]}"; local u=$REPLY
    md_field "${F_GR[i]:-}"; local g=$REPLY
    iso_of "${F_MT[i]}"; local mt=$REPLY
    md_field "${F_G[i]}"; local gg=$REPLY
    printf '| %s | %s | %s | %s | %s | %s | %s | %s | %s |\n' \
      "$a" "$b" "$t" "${F_S[i]}" "${F_O[i]}" "$u" "$g" "$mt" "$gg"
  done
}


# ---------------- JSON (nested for --tree, flat otherwise) ------------------
JSON_MODE='tree'   # tree | flat

# flat_push IDX BASEPATH — append scanned entry idx to F_* arrays
flat_push() {
  local i=$1 base=$2
  F_PATH+=("${base:+$base/}${NAME[i]:-}"); F_T+=("${TYPE[i]:-}"); F_P+=("${PERM[i]:-}")
  F_O+=("${OCT[i]:-}"); F_S+=("${SIZE[i]:-0}"); F_B+=("${BLKS[i]:-0}")
  F_I+=("${INODE[i]:-0}"); F_L+=("${LINKS[i]:-1}"); F_U+=("${USER[i]:-?}")
  F_UID+=("${USRID[i]:-0}"); F_GR+=("${GROUP[i]:-?}"); F_GID+=("${GID[i]:-0}")
  F_MT+=("${MTIME[i]:-0}"); F_AT+=("${ATIME[i]:-0}"); F_CT+=("${CTIME[i]:-0}")
  F_BI+=("${BIRTH[i]:-0}"); F_TG+=("${TARGET[i]:-}"); F_NM+=("${NAME[i]:-}")
  F_BRK+=("${BROKEN[i]:-0}"); F_EX+=("${EXEC[i]:-0}"); F_G+=("${GITST[i]:-}")
}

# json_emit IDX IND — stream one entry as JSON (children inline when descending)
json_emit() {
  local i=$1 ind=$2 pad="$ind  " ty=${F_T[i]} a b at ct desc_ok=0
  printf '%s{\n' "$ind"
  json_q "${F_NM[i]}";       printf '%s"name": %s,\n' "$pad" "$REPLY"
  json_q "${F_PATH[i]}";     printf '%s"path": %s,\n' "$pad" "$REPLY"
  type_name "$ty"
  printf '%s"type": "%s",\n' "$pad" "$REPLY"
  printf '%s"size": %s,\n' "$pad" "${F_S[i]}"
  printf '%s"blocks": %s,\n' "$pad" "${F_B[i]}"
  printf '%s"inode": %s,\n' "$pad" "${F_I[i]}"
  printf '%s"hardlinks": %s,\n' "$pad" "${F_L[i]}"
  printf '%s"mode": "%s",\n' "$pad" "${F_O[i]}"
  printf '%s"perms": "%s",\n' "$pad" "${F_P[i]}"
  json_q "${F_U[i]}"; a=$REPLY
  json_q "${F_GR[i]:-}"; b=$REPLY
  printf '%s"owner": {"name": %s, "uid": %s},\n' "$pad" "$a" "${F_UID[i]}"
  printf '%s"group": {"name": %s, "gid": %s},\n' "$pad" "$b" "${F_GID[i]}"
  iso_of "${F_MT[i]}"
  printf '%s"mtime": %s,\n' "$pad" "${F_MT[i]}"
  printf '%s"mtime_iso": "%s",\n' "$pad" "$REPLY"
  iso_of "${F_AT[i]}"; at=$REPLY
  iso_of "${F_CT[i]}"; ct=$REPLY
  printf '%s"atime": %s,\n' "$pad" "${F_AT[i]}"
  printf '%s"atime_iso": "%s",\n' "$pad" "$at"
  printf '%s"ctime": %s,\n' "$pad" "${F_CT[i]}"
  printf '%s"ctime_iso": "%s",\n' "$pad" "$ct"
  printf '%s"birth": %s,\n' "$pad" "${F_BI[i]}"
  json_q "${F_TG[i]}";       printf '%s"target": %s,\n' "$pad" "$REPLY"
  json_q "${F_G[i]:-}";      printf '%s"git": %s,\n' "$pad" "$REPLY"
  local ex=false hd=false brk=false
  [[ ${F_EX[i]} == 1 ]] && ex=true
  [[ ${F_NM[i]} == .* ]] && hd=true
  [[ ${F_BRK[i]} == 1 ]] && brk=true
  printf '%s"executable": %s,\n' "$pad" "$ex"
  printf '%s"hidden": %s,\n' "$pad" "$hd"
  if [[ $JSON_MODE == tree ]]; then
    if [[ $ty == d ]]; then
      (( OPT_LEVEL == 0 || J_DEP + 1 < OPT_LEVEL )) && desc_ok=1
    elif [[ $ty == l && $OPT_FOLLOW == 1 && ${F_BRK[i]} == 0 && -d "$J_SP/${F_NM[i]}" ]]; then
      desc_ok=1
    fi
  fi
  if (( desc_ok )); then
    printf '%s"broken": %s,\n' "$pad" "$brk"
    printf '%s"children": [\n' "$pad"
    local save_sp=$J_SP save_rel=$J_REL save_base=$J_BASE
    J_SP="$save_sp/${F_NM[i]}"; J_REL="${save_rel:+$save_rel/}${F_NM[i]}"
    J_BASE="${save_base:+$save_base/}${F_NM[i]}"; (( J_DEP++ ))
    json_stream_dir "$ind  "
    J_SP=$save_sp; J_REL=$save_rel; J_BASE=$save_base; (( J_DEP-- ))
    printf '%s]\n' "$pad"
    printf '%s}\n' "$ind"
  else
    printf '%s"broken": %s\n' "$pad" "$brk"
    printf '%s}\n' "$ind"
  fi
}

# json_stream_dir IND — stream comma-separated entry objects for directory J_SP
json_stream_dir() {
  local ind=$1
  entry_scan "$J_SP" "$J_REL"
  local n=${#NAME[@]} i off=${#F_PATH[@]}
  for (( i = 0; i < n; i++ )); do flat_push "$i" "$J_BASE"; done
  for (( i = 0; i < n; i++ )); do
    (( i > 0 )) && printf ',\n'
    json_emit "$(( off + i ))" "$ind"
  done
}

# ============================ tree-level analysis ===========================
# scan_tree SCANPATH → TREE_RECORDS (whole tree, hidden pruned like tree view)
scan_tree() {
  local sp=$1
  local -a fa=("$sp")
  (( OPT_LEVEL > 0 )) && fa+=(-maxdepth "$OPT_LEVEL")
  local -a cmd=(find)
  (( OPT_FOLLOW )) && cmd+=(-L)
  cmd+=("${fa[@]}")
  if (( ! OPT_ALL && ! OPT_ALMOST )); then
    cmd+=( \( -type d -name '.*' \) -prune -o \( ! -name '.*' \) -printf "$FMT" )
  else
    cmd+=( -printf "$FMT" )
  fi
  local -a recs=()
  mapfile -t -d '' recs < <("${cmd[@]}" 2>/dev/null)
  TREE_RECORDS=("${recs[@]}")
}

# parse_tree_records SP RELBASE — TREE_RECORDS → F_* arrays (filtered)
parse_tree_records() {
  local sp=$1 relbase=$2 rec
  local -a F
  local f_name f_path f_type f_perm f_oct f_size f_blk f_ino f_ln f_usr f_uid
  local f_grp f_gid f_mt f_at f_ct f_birth f_tgt rel relroot gl brk ex i
  for rec in "${TREE_RECORDS[@]}"; do
    readarray -t -d "$SEP" F <<< "$rec"
    ((${#F[@]} >= 18)) || continue
    f_name=${F[16]}; f_path=${F[17]%$'\n'}
    f_type=${F[0]:-?}; f_perm=${F[1]:-}; f_oct=${F[2]:-0}; f_size=${F[3]:-0}
    f_blk=${F[4]:-0}; f_ino=${F[5]:-0}; f_ln=${F[6]:-1}
    f_usr=${F[7]:-?}; f_uid=${F[8]:-0}; f_grp=${F[9]:-?}; f_gid=${F[10]:-0}
    f_mt=${F[11]:-0}; f_mt=${f_mt%%.*}; f_at=${F[12]:-0}; f_at=${f_at%%.*}
    f_ct=${F[13]:-0}; f_ct=${f_ct%%.*}
    f_birth=${F[14]:-0}; [[ $f_birth == -* || $f_birth == %* ]] && f_birth=0
    f_tgt=${F[15]:-}
    match_entry "$f_name" "$f_type" "$f_size" "$f_perm" || continue
    rel=${f_path#"$sp/"}; [[ $rel == "$f_path" ]] && rel=$f_path
    relroot=$rel; [[ -n $relbase ]] && relroot="$relbase/$rel"
    brk=0
    [[ $f_type == l && -n $f_tgt ]] && { [[ -e $f_path ]] || brk=1; }
    gl=''
    (( GIT_READY )) && { git_letter "$relroot"; gl=$REPLY; }
    (( OPT_GIT_CHANGES )) && { [[ -z $gl || $gl == i ]] && continue; }
    if [[ $f_perm == *x* && $f_type != d && $f_type != l ]]; then ex=1; else ex=0; fi
    NAME+=("$rel")  # display path (rel to scanned root)
    TYPE+=("$f_type"); PERM+=("$f_perm"); OCT+=("$f_oct"); SIZE+=("$f_size")
    BLKS+=("$f_blk"); INODE+=("$f_ino"); LINKS+=("$f_ln"); USER+=("$f_usr")
    USRID+=("$f_uid"); GROUP+=("$f_grp"); GID+=("$f_gid"); MTIME+=("$f_mt")
    ATIME+=("$f_at"); CTIME+=("$f_ct"); BIRTH+=("$f_birth"); TARGET+=("$f_tgt")
    BROKEN+=("$brk"); EXEC+=("$ex"); GITST+=("$gl")
    TREE_DIRS_N=0
  done
}

# reset_entry_arrays — clear the parallel arrays
reset_entry_arrays() {
  NAME=(); TYPE=(); PERM=(); OCT=(); SIZE=(); BLKS=(); INODE=(); LINKS=()
  USER=(); USRID=(); GROUP=(); GID=(); MTIME=(); ATIME=(); CTIME=(); BIRTH=()
  TARGET=(); BROKEN=(); EXEC=(); GITST=()
}

# ------------------------------- --count -----------------------------------
render_count() {
  local n=0
  if (( OPT_TREE || OPT_RECURSIVE )); then
    collect_tree_flat '' '' >/dev/null 2>&1 || true
    n=${#F_PATH[@]}
  else
    n=${#NAME[@]}
  fi
  printf '%d\n' "$n"
}

# helper: collect_tree_flat RELBASE DISPLAYBASE — scan_tree + parse → F_*
collect_tree_flat() {
  local relbase=$1 dispbase=$2 i
  reset_entry_arrays
  F_PATH=(); F_T=(); F_P=(); F_O=(); F_S=(); F_B=(); F_I=(); F_L=()
  F_U=(); F_UID=(); F_G=(); F_GID=(); F_MT=(); F_AT=(); F_CT=(); F_BI=()
  F_TG=(); F_NM=(); F_BRK=(); F_EX=(); F_GR=(); F_G=()
  scan_tree "$CUR_SCAN"
  parse_tree_records "$CUR_SCAN" "$relbase"
  local n=${#NAME[@]}
  for (( i = 0; i < n; i++ )); do
    F_PATH+=("${NAME[i]:-}"); F_T+=("${TYPE[i]:-}"); F_P+=("${PERM[i]:-}")
    F_O+=("${OCT[i]:-}"); F_S+=("${SIZE[i]:-0}"); F_B+=("${BLKS[i]:-0}")
    F_I+=("${INODE[i]:-0}"); F_L+=("${LINKS[i]:-1}"); F_U+=("${USER[i]:-?}")
    F_UID+=("${USRID[i]:-0}"); F_GR+=("${GROUP[i]:-?}"); F_GID+=("${GID[i]:-0}")
    F_MT+=("${MTIME[i]:-0}"); F_AT+=("${ATIME[i]:-0}"); F_CT+=("${CTIME[i]:-0}")
    F_BI+=("${BIRTH[i]:-0}"); F_TG+=("${TARGET[i]:-}"); F_NM+=("${NAME[i]:-}")
    F_BRK+=("${BROKEN[i]:-0}"); F_EX+=("${EXEC[i]:-0}"); F_G+=("${GITST[i]:-}")
  done
}

# ------------------------------- --du ---------------------------------------
render_du() {
  local sp=$1 disp=$2
  declare -A DUSZ=()
  local -a dulines=()
  mapfile -t dulines < <(du -ab -- "$sp" 2>/dev/null)
  local l sz p
  for l in "${dulines[@]}"; do
    sz=${l%%$'\t'*}; p=${l#*$'\t'}
    DUSZ[$p]=$sz
  done
  entry_scan "$sp" ''
  local n=${#NAME[@]} i total=0 max=0
  local -a kids=()
  for (( i = 0; i < n; i++ )); do
    kids+=("$i")
    local ksz=${DUSZ["$sp/${NAME[i]:-}"]:-${SIZE[i]:-0}}
    KIDSZ+=("$ksz")
    total=$(( total + ksz ))
    (( ksz > max )) && max=$ksz
  done
  (( max == 0 )) && max=1
  paint hdrl '1;37' "$disp"
  printf '%s\n' "$hdrl"
  local -a order=()
  # sort kids by KIDSZ desc (simple insertion into sorted order via sort)
  local -a srt=()
  for i in "${kids[@]}"; do printf -v s '%020d' "${KIDSZ[i]:-0}"; srt+=("$s$SEP$i"); done
  local -a out=()
  (( ${#srt[@]} > 0 )) && mapfile -t out < <(printf '%s\n' "${srt[@]}" | LC_ALL=C sort -r -t "$SEP" -k1,1)
  local fl rem pct j bw=24 bar
  for l in "${out[@]}"; do
    i=${l##*"$SEP"}
    size_str "${KIDSZ[i]}"; local hs=$REPLY
    fl=$(( ${KIDSZ[i]} * bw / max )); rem=$(( bw - fl ))
    bar=''
    for (( j = 0; j < fl; j++ )); do bar+='█'; done
    for (( j = 0; j < rem; j++ )); do bar+='░'; done
    pct=$(( ${KIDSZ[i]} * 100 / total )); (( total == 0 )) && pct=0
    entry_color "$i"; paint nm "$REPLY" "${NAME[i]:-}"
    printf '%s %s%s%s %3d%%  %s\n' "$hs" "$C_BAR" "$bar" "$Z" "$pct" "$nm"
  done
  human_size "$total"
  printf '%s total %s across %d entries%s\n' "$C_DIM" "$REPLY" "$n" "$Z"
}

# --------------------------- --largest/newest/oldest ------------------------
SUPPRESS_TOTAL=0
render_topn() {
  SUPPRESS_TOTAL=1
  collect_tree_flat '' ''
  # keep regular files only
  local n=${#F_PATH[@]} i
  reset_entry_arrays
  for (( i = 0; i < n; i++ )); do
    [[ ${F_T[i]} == f ]] || continue
    NAME+=("${F_PATH[i]}"); TYPE+=('f'); PERM+=("${F_P[i]}"); OCT+=("${F_O[i]}")
    SIZE+=("${F_S[i]}"); BLKS+=("${F_B[i]}"); INODE+=("${F_I[i]}"); LINKS+=("${F_L[i]}")
    USER+=("${F_U[i]}"); USRID+=("${F_UID[i]}"); GROUP+=("${F_G[i]}"); GID+=("${F_GID[i]}")
    MTIME+=("${F_MT[i]}"); ATIME+=("${F_AT[i]}"); CTIME+=("${F_CT[i]}"); BIRTH+=("${F_BI[i]}")
    TARGET+=(''); BROKEN+=('0'); EXEC+=("${F_EX[i]}"); GITST+=("${F_G[i]}")
  done
  OPT_SORT=$TOP_KEY
  [[ $TOP_KEY == time ]] && OPT_TIME='mtime'
  # size/time sort descending by default; -r flips
  [[ $TOP_ORDER == desc ]] && OPT_REVERSE=0 || OPT_REVERSE=1
  sort_entries; apply_order
  local cnt=${#NAME[@]}
  (( cnt > TOP_N )) && cnt=$TOP_N
  # truncate arrays to cnt
  NAME=("${NAME[@]:0:cnt}") TYPE=("${TYPE[@]:0:cnt}") PERM=("${PERM[@]:0:cnt}")
  OCT=("${OCT[@]:0:cnt}") SIZE=("${SIZE[@]:0:cnt}") BLKS=("${BLKS[@]:0:cnt}")
  INODE=("${INODE[@]:0:cnt}") LINKS=("${LINKS[@]:0:cnt}") USER=("${USER[@]:0:cnt}")
  USRID=("${USRID[@]:0:cnt}") GROUP=("${GROUP[@]:0:cnt}") GID=("${GID[@]:0:cnt}")
  MTIME=("${MTIME[@]:0:cnt}") ATIME=("${ATIME[@]:0:cnt}") CTIME=("${CTIME[@]:0:cnt}")
  BIRTH=("${BIRTH[@]:0:cnt}") TARGET=("${TARGET[@]:0:cnt}") BROKEN=("${BROKEN[@]:0:cnt}")
  EXEC=("${EXEC[@]:0:cnt}") GITST=("${GITST[@]:0:cnt}")
  render_long
}

# ------------------------------ --duplicates --------------------------------
# print_dupe_group SIZE COUNT PATH...
print_dupe_group() {
  local sz=$1 cnt=$2; shift 2
  local hsz
  size_str "$sz"
  hsz=$REPLY
  printf '%s%d files, %s each%s\n' "$C_HDR" "$cnt" "$hsz" "$Z"
  local p
  for p in "$@"; do
    sanitize_name "$p"
    printf '  %s\n' "$REPLY"
  done
}

render_dupes() {
  collect_tree_flat '' ''
  local n=${#F_PATH[@]} i
  local -a files=()
  for (( i = 0; i < n; i++ )); do
    [[ ${F_T[i]} == f ]] || continue
    (( ${F_S[i]} == 0 )) && continue
    [[ ${F_NM[i]} == *$'\n'* ]] && continue
    files+=("$i")
  done
  if [[ $DUP_MODE == hash ]]; then
    local -a cand=()
    for i in "${files[@]}"; do cand+=("${F_S[i]}$SEP${F_PATH[i]}"); done
    local -a groups=()
    mapfile -t groups < <(printf '%s\n' "${cand[@]}" | LC_ALL=C sort -t "$SEP" -k1,1n \
      | awk -F "$SEP" '{ if ($1 == psz) { buf=buf FS $2; cnt++ } else { if (cnt > 1) print psz FS cnt FS buf; psz=$1; cnt=1; buf=$2 } } END { if (cnt > 1) print psz FS cnt FS buf }')
    local l sz cnt
    for l in "${groups[@]}"; do
      [[ -z $l ]] && continue
      sz=${l%%$SEP*}; rest=${l#*$SEP}
      cnt=${rest%%$SEP*}; buf=${rest#*$SEP}
      local -a members=()
      IFS=$SEP read -ra members <<< "$buf"
      local -a hashes=()
      mapfile -t hashes < <(printf '%s\n' "${members[@]}" | xargs -r -d '\n' md5sum 2>/dev/null | awk '{ printf "%s%c%s\n", $1, 28, substr($0, length($1)+3) }')
      declare -A HB=()
      local h p
      for h in "${hashes[@]}"; do
        hh=${h%%$SEP*}; pp=${h#*$SEP}
        HB[$hh]+="$pp$SEP"
      done
      local k
      for k in "${!HB[@]}"; do
        local -a mem2=()
        IFS=$SEP read -ra mem2 <<< "${HB[$k]%$SEP}"
        (( ${#mem2[@]} < 2 )) && continue
        print_dupe_group "$sz" "${#mem2[@]}" "${mem2[@]}"
      done
    done
  else
    local -a lines=()
    for i in "${files[@]}"; do
      lines+=("${F_NM[i]##*/}$SEP${F_S[i]}$SEP${F_PATH[i]}")
    done
    local -a grouped=()
    mapfile -t grouped < <(printf '%s\n' "${lines[@]}" | LC_ALL=C sort -t "$SEP" -k1,1 -k2,2n \
      | awk -F "$SEP" '{ k=$1 FS $2; if (k == prev) { cnt++; buf=buf FS $3 } else { if (cnt > 1) print psz FS cnt FS buf; prev=k; psz=$2; cnt=1; buf=$3 } } END { if (cnt > 1) print psz FS cnt FS buf }')
    local l psz cnt buf
    for l in "${grouped[@]}"; do
      [[ -z $l ]] && continue
      psz=${l%%$SEP*}; rest=${l#*$SEP}
      cnt=${rest%%$SEP*}; buf=${rest#*$SEP}
      local -a members=()
      IFS=$SEP read -ra members <<< "$buf"
      print_dupe_group "$psz" "${cnt}" "${members[@]}"
    done
  fi
}

# -------------------------------- --stats -----------------------------------
render_stats() {
  collect_tree_flat '' ''
  local n=${#F_PATH[@]} i
  local nf=0 nd=0 nl=0 nx=0 nh=0 nbrk=0 noth=0 tot=0 tf=0 emptyd=0
  local maxs=0 maxi='' minm= maxm= m
  declare -A PARENTS=()
  for (( i = 0; i < n; i++ )); do
    case ${F_T[i]} in
      f) nf=$(( nf + 1 )); tot=$(( tot + ${F_S[i]} )); tf=$(( tf + 1 ))
         (( ${F_S[i]} > maxs )) && { maxs=${F_S[i]}; maxi=${F_PATH[i]}; }
         m=${F_MT[i]}
         [[ -z $minm || $m -lt $minm ]] && minm=$m
         [[ -z $maxm || $m -gt $maxm ]] && maxm=$m ;;
      d) nd=$(( nd + 1 )) ;;
      l) nl=$(( nl + 1 )); [[ ${F_BRK[i]} == 1 ]] && nbrk=$(( nbrk + 1 )) ;;
      *) noth=$(( noth + 1 )) ;;
    esac
    [[ ${F_NM[i]} == .* ]] && nh=$(( nh + 1 ))
    [[ ${F_EX[i]} == 1 ]] && nx=$(( nx + 1 ))
    local par=${F_PATH[i]%/*}
    [[ $par == "${F_PATH[i]}" ]] && par='.'
    PARENTS[$par]=1
  done
  for (( i = 0; i < n; i++ )); do
    [[ ${F_T[i]} == d ]] || continue
    [[ -z ${PARENTS[${F_PATH[i]}]:-} ]] && emptyd=$(( emptyd + 1 ))
  done
  local avg=0
  (( tf > 0 )) && avg=$(( tot / tf ))
  local p=$'    '
  printf '%s%s: %d%s\n' "$C_HDR" "entries" "$n" "$Z"
  printf '%s%s: %d%s\n' "$p" "files" "$nf" ""
  printf '%s%s: %d%s\n' "$p" "directories" "$nd" ""
  printf '%s%s: %d%s\n' "$p" "symlinks" "$nl" ""
  printf '%s%s: %d%s\n' "$p" "broken symlinks" "$nbrk" ""
  printf '%s%s: %d%s\n' "$p" "special files" "$noth" ""
  printf '%s%s: %d%s\n' "$p" "hidden entries" "$nh" ""
  printf '%s%s: %d%s\n' "$p" "executables" "$nx" ""
  printf '%s%s: %d%s\n' "$p" "empty directories" "$emptyd" ""
  size_str "$tot"; printf '%s%s: %s%s\n' "$p" "total size" "$REPLY" ""
  size_str "$avg"; printf '%s%s: %s%s\n' "$p" "average file size" "$REPLY" ""
  if [[ -n $maxi ]]; then
    size_str "$maxs"; local ms=$REPLY
    fmt_time "$minm"; local mn=$REPLY
    fmt_time "$maxm"; local mx=$REPLY
    sanitize_name "$maxi"; local mp=$REPLY
    printf '%s%s: %s (%s)%s\n' "$p" "largest file" "$ms" "$mp" ""
    printf '%s%s: %s%s\n' "$p" "oldest mtime" "$mn" ""
    printf '%s%s: %s%s\n' "$p" "newest mtime" "$mx" ""
  fi
}

# ------------------------------ --empty-dirs --------------------------------
render_empty_dirs() {
  collect_tree_flat '' ''
  local n=${#F_PATH[@]} i
  declare -A PARENTS=()
  for (( i = 0; i < n; i++ )); do
    local par=${F_PATH[i]%/*}
    [[ $par == "${F_PATH[i]}" ]] && par='.'
    PARENTS[$par]=1
  done
  local found=0
  for (( i = 0; i < n; i++ )); do
    [[ ${F_T[i]} == d ]] || continue
    [[ -n ${PARENTS[${F_PATH[i]}]:-} ]] && continue
    found=1
    paint nm '1;34' "${F_PATH[i]:-}"
    printf '%s\n' "$nm"
  done
  (( found )) || printf '%s(no empty directories)%s\n' "$C_DIM" "$Z"
}

# -------------------------------- --preview ---------------------------------
render_preview() {
  local n=${#NAME[@]} i shown=0 f txt info
  for (( i = 0; i < n; i++ )); do
    (( shown >= PREVIEW_LIMIT )) && break
    [[ ${TYPE[i]:-} == f ]] || continue
    f="$CUR_SCAN/${NAME[i]:-}"
    shown=$(( shown + 1 ))
    paint hdr '1;37' "==> ${NAME[i]:-} <=="
    printf '%s\n' "$hdr"
    if (( ${SIZE[i]:-0} == 0 )); then
      printf '  %s(empty file)%s\n' "$C_DIM" "$Z"
      continue
    fi
    if LC_ALL=C grep -Iq . -- "$f" 2>/dev/null; then
      mapfile -t txt < <(head -n "$PREVIEW_LINES" -- "$f" 2>/dev/null)
      local ln
      for ln in "${txt[@]}"; do
        sanitize_name "$ln"
        printf '  %s\n' "$REPLY"
      done
      (( ${SIZE[i]:-0} > PREVIEW_LINES * 8 )) && printf '  %s…%s\n' "$C_DIM" "$Z"
    else
      info=$(file -b -- "$f" 2>/dev/null) || info='binary data'
      printf '  %s[%s]%s\n' "$C_DIM" "$info" "$Z"
    fi
  done
  (( shown > 0 )) && printf '\n'
}

# ------------------------------ --find --------------------------------------
render_find_results() {
  collect_tree_flat '' ''
  local n=${#F_PATH[@]} i
  local -a srt=() out=()
  for (( i = 0; i < n; i++ )); do
    srt+=("${F_PATH[i]}$SEP$i")
  done
  (( ${#srt[@]} == 0 )) && { printf '%s(no matches)%s\n' "$C_DIM" "$Z"; return 0; }
  mapfile -t out < <(printf '%s\n' "${srt[@]}" | LC_ALL=C sort -t "$SEP" -k1,1)
  local l dpart bn gl gc
  for l in "${out[@]}"; do
    i=${l##*"$SEP"}
    dpart=${F_PATH[i]%/*}
    [[ $dpart == "${F_PATH[i]}" ]] && dpart=''
    paint dp '2;37' "${dpart:+$dpart/}"
    local bn=${F_PATH[i]##*/}
    size_str "${F_S[i]}"; local sz=$REPLY
    color_for "${F_T[i]}" "$bn" "${F_S[i]}" "${F_BRK[i]}"
    paint nm "$REPLY" "$bn"
    local suffix=''
    gl=${F_G[i]}
    if [[ -n $gl ]]; then
      git_color "$gl"; paint gl "$REPLY" " [${gl}]"
      suffix=$gl
    fi
    printf '%s%s %s%s\n' "$dp" "$nm" "$sz" "$suffix"
  done
}
# ============================ option parsing ================================
PATHS=() FOOTER_SET=0 STDIN_MODE=0 FROM_FILE=''

usage_error() {
  printf "%s: %s\n" "$PROG" "$1" >&2
  printf "Try '%s --help' for more information.\n" "$PROG" >&2
  exit $EX_USAGE
}

need_value() {  # $1=option-name $2=inline-value $3=args-array-name $4=index-name
  if [[ -n $2 ]]; then REPLY=$2; return 0; fi
  local -n arr=$3
  local -n idx=$4
  if (( idx < ${#arr[@]} )); then REPLY=${arr[idx]}; idx=$(( idx + 1 )); return 0; fi
  usage_error "option '$1' requires an argument"
}

parse_size_val() {  # 10K → bytes → REPLY ('' on error)
  local s=${1,,} mult=1
  case $s in
    *kib) mult=1024; s=${s%kib} ;;
    *mib) mult=1048576; s=${s%mib} ;;
    *gib) mult=1073741824; s=${s%gib} ;;
    *kb) mult=1024; s=${s%kb} ;;
    *mb) mult=1048576; s=${s%mb} ;;
    *gb) mult=1073741824; s=${s%gb} ;;
    *tb) mult=1099511627776; s=${s%tb} ;;
    *k) mult=1024; s=${s%k} ;;
    *m) mult=1048576; s=${s%m} ;;
    *g) mult=1073741824; s=${s%g} ;;
    *t) mult=1099511627776; s=${s%t} ;;
    *b) s=${s%b} ;;
  esac
  if [[ ! $s =~ ^[0-9]+$ ]]; then REPLY=''; return 1; fi
  REPLY=$(( s * mult ))
}

map_sort_key() {
  local k=${1,,}
  case $k in
    name) OPT_SORT='name' ;;
    none|unordered) OPT_SORT='none' ;;
    size) OPT_SORT='size' ;;
    time|mtime|modification) OPT_SORT='time'; OPT_TIME='mtime' ;;
    atime|access|use) OPT_SORT='time'; OPT_TIME='atime' ;;
    ctime|status|change) OPT_SORT='time'; OPT_TIME='ctime' ;;
    birth|btime|creation) OPT_SORT='time'; OPT_TIME='birth' ;;
    version|natural) OPT_SORT='version' ;;
    extension|ext) OPT_SORT='ext' ;;
    inode) OPT_SORT='inode' ;;
    *) usage_error "invalid sort key '$1'" ;;
  esac
}

map_time_key() {
  local k=${1,,}
  case $k in
    mtime|modification) OPT_TIME='mtime' ;;
    atime|access|use) OPT_TIME='atime' ;;
    ctime|status|change) OPT_TIME='ctime' ;;
    birth|btime|creation) OPT_TIME='birth' ;;
    *) usage_error "invalid time key '$1'" ;;
  esac
}

map_time_style() {
  local k=${1,,}
  case $k in
    default|locale) OPT_TIME_STYLE='default' ;;
    relative|human) OPT_TIME_STYLE='relative' ;;
    long-iso) OPT_TIME_STYLE='long-iso' ;;
    iso) OPT_TIME_STYLE='iso' ;;
    full-iso) OPT_TIME_STYLE='full-iso' ;;
    +%*) OPT_TIME_STYLE='long-iso' ;;
    *) usage_error "invalid time style '$1'" ;;
  esac
}

map_color() {
  local k=${1,,}
  case $k in
    never|no|none|false) OPT_COLOR='never' ;;
    always|force|yes|true) OPT_COLOR='always' ;;
    auto|tty|if-tty|'') OPT_COLOR='auto' ;;
    *) usage_error "invalid color mode '$1'" ;;
  esac
}

# parse_topn_value ARG ARGSNAME IDXNAME → REPLY numeric (default 10)
parse_topn_value() {
  local a=$1
  local v=''
  [[ $a == *=* ]] && v=${a#*=}
  if [[ -z $v ]]; then
    local -n arr=$2
    local -n idx=$3
    if (( idx < ${#arr[@]} )) && [[ ${arr[idx]} =~ ^[0-9]+$ ]]; then
      v=${arr[idx]}; idx=$(( idx + 1 ))
    fi
  fi
  [[ $v =~ ^[0-9]+$ ]] || v=10
  REPLY=$v
}

parse_args() {
  local -a args=("${ARGS[@]}") pos=()
  local a v rest c i=0 n=${#args[@]}
  while (( i < n )); do
    a=${args[i]}; i=$(( i + 1 ))
    if [[ $a == -- ]]; then
      while (( i < n )); do pos+=("${args[i]}"); i=$(( i + 1 )); done
      break
    elif [[ $a == --* ]]; then
      case $a in
        --all) OPT_ALL=1 ;;
        --almost-all) OPT_ALMOST=1 ;;
        --directory) OPT_DIR_AS_FILE=1 ;;
        --classify) OPT_CLASSIFY=1 ;;
        --recursive) OPT_RECURSIVE=1 ;;
        --inode) OPT_INODE=1 ;;
        --numeric-uid-gid|--numeric) OPT_NUMERIC=1 ;;
        --human-readable|--human) OPT_HUMAN=1 ;;
        --si) OPT_SI=1; OPT_HUMAN=1 ;;
        --bytes) OPT_BYTES=1 ;;
        --block-size|--block-size=*) need_value '--block-size' "${a#*=}" args i
          parse_size_val "$REPLY" || usage_error "invalid block size '$REPLY'"
          OPT_BLOCKSIZE=${REPLY:-0} ;;
        --one-line|--one) OPT_FORMAT='single' ;;
        --across) OPT_FORMAT='across' ;;
        --long) OPT_FORMAT='long' ;;
        --comma) OPT_FORMAT='comma' ;;
        --tree) OPT_TREE=1; OPT_FORMAT='tree' ;;
        --level|--level=*) need_value '--level' "${a#*=}" args i
          [[ $REPLY =~ ^[0-9]+$ ]] || usage_error "invalid level '$REPLY'"
          OPT_LEVEL=$REPLY ;;
        --tree-size) OPT_TREE_SIZE=1 ;;
        --follow-symlinks) OPT_FOLLOW=1 ;;
        --reverse) OPT_REVERSE=1 ;;
        --sort|--sort=*) need_value '--sort' "${a#*=}" args i; map_sort_key "$REPLY" ;;
        --time|--time=*) need_value '--time' "${a#*=}" args i; map_time_key "$REPLY" ;;
        --time-style|--time-style=*) need_value '--time-style' "${a#*=}" args i; map_time_style "$REPLY" ;;
        --full-time) OPT_TIME_STYLE='full-iso' ;;
        --group-directories-first|--dirs-first) OPT_GROUP_DIRS='first' ;;
        --group-directories-last|--dirs-last) OPT_GROUP_DIRS='last' ;;
        --color|--colour|--color=*) [[ $a == *=* ]] && v=${a#*=} || { need_value '--color' '' args i; v=$REPLY; }; map_color "$v" ;;
        --no-color) OPT_COLOR='never' ;;
        --icons) OPT_ICONS=1 ;;
        --no-icons) OPT_ICONS=0 ;;
        --header) OPT_HEADER=1 ;;
        --no-header) OPT_HEADER=0 ;;
        --footer) OPT_FOOTER=1; FOOTER_SET=1 ;;
        --no-footer) OPT_FOOTER=0; FOOTER_SET=1 ;;
        --filter|--filter=*) need_value '--filter' "${a#*=}" args i; OPT_FILTERS+=("$REPLY") ;;
        --grep|--grep=*) need_value '--grep' "${a#*=}" args i; OPT_GREPS+=("$REPLY") ;;
        --exclude|--exclude=*) need_value '--exclude' "${a#*=}" args i; OPT_EXCLUDES+=("$REPLY") ;;
        --exclude-regexp|--exclude-regexp=*) need_value '--exclude-regexp' "${a#*=}" args i; OPT_EXREGEX+=("$REPLY") ;;
        --find|--find=*) need_value '--find' "${a#*=}" args i; OPT_FIND+=("$REPLY"); OPT_TREE=1; OPT_FORMAT='tree' ;;
        --ignore-case) OPT_IGNORECASE=1 ;;
        --dirs-only) OPT_DIRS_ONLY=1 ;;
        --files-only) OPT_FILES_ONLY=1 ;;
        --links-only) OPT_LINKS_ONLY=1 ;;
        --exec-only) OPT_EXEC_ONLY=1 ;;
        --min-size|--min-size=*) need_value '--min-size' "${a#*=}" args i
          parse_size_val "$REPLY" || usage_error "invalid size '$REPLY'"; OPT_MIN_SIZE=$REPLY ;;
        --max-size|--max-size=*) need_value '--max-size' "${a#*=}" args i
          parse_size_val "$REPLY" || usage_error "invalid size '$REPLY'"; OPT_MAX_SIZE=$REPLY ;;
        --no-backup) OPT_NO_BACKUP=1 ;;
        --absolute) OPT_ABSOLUTE=1 ;;
        --git) OPT_GIT='on' ;;
        --no-git) OPT_GIT='off' ;;
        --git-changes) OPT_GIT='on'; OPT_GIT_CHANGES=1 ;;
        --du|--disk-usage) OPT_DU=1 ;;
        --total-size|--summarize) OPT_TOTALSIZE=1 ;;
        --largest|--largest=*) parse_topn_value "$a" args i
          TOP_N=$REPLY; TOP_KEY='size'; TOP_ORDER='desc' ;;
        --newest|--newest=*) parse_topn_value "$a" args i
          TOP_N=$REPLY; TOP_KEY='time'; TOP_ORDER='desc' ;;
        --oldest|--oldest=*) parse_topn_value "$a" args i
          TOP_N=$REPLY; TOP_KEY='time'; TOP_ORDER='asc' ;;
        --duplicates|--duplicates=*) v=${a#*=}
          [[ $v == "$a" ]] && v='name'
          case ${v,,} in name) OPT_DUPES=1; DUP_MODE='name' ;;
            hash|content|md5) OPT_DUPES=1; DUP_MODE='hash' ;;
            *) usage_error "invalid duplicates mode '$v'" ;; esac ;;
        --stats|--summary) OPT_STATS=1 ;;
        --empty-dirs) OPT_EMPTY_DIRS=1 ;;
        --count) OPT_COUNT=1 ;;
        --preview|--preview=*) v=${a#*=}
          if [[ $v == "$a" ]]; then OPT_PREVIEW=1
          else [[ $v =~ ^[0-9]+$ ]] || usage_error "invalid preview lines '$v'"
               OPT_PREVIEW=1; PREVIEW_LINES=$v; fi ;;
        --preview-limit|--preview-limit=*) need_value '--preview-limit' "${a#*=}" args i
          [[ $REPLY =~ ^[0-9]+$ ]] || usage_error "invalid count '$REPLY'"
          PREVIEW_LIMIT=$REPLY ;;
        --json) OPT_JSON=1 ;;
        --csv) OPT_CSV=1 ;;
        --tsv) OPT_TSV=1 ;;
        --markdown) OPT_MD=1 ;;
        --nul|--zero) OPT_NUL=1 ;;
        --octal-permissions) OPT_OCTAL=1 ;;
        --mounts) OPT_MOUNTS=1 ;;
        --quote-names|--quote) OPT_QUOTE=1 ;;
        --escape) OPT_ESCAPE=1 ;;
        --hide-control-chars|--hide-control) OPT_HIDECTRL=1 ;;
        --stdin) STDIN_MODE=1 ;;
        --from-file|--from-file=*) need_value '--from-file' "${a#*=}" args i; FROM_FILE=$REPLY ;;
        --classic) apply_preset classic ;;
        --ll) apply_preset ll ;;
        --la) apply_preset la ;;
        --lx) apply_preset lx ;;
        --lt) apply_preset lt ;;
        --help) print_help; exit $EX_OK ;;
        --version) print_version; exit $EX_OK ;;
        --features) print_features; exit $EX_OK ;;
        --completions) print_completions; exit $EX_OK ;;
        *) usage_error "unrecognized option '$a'" ;;
      esac
    elif [[ $a == '-' ]]; then
      STDIN_MODE=1
    elif [[ $a == -* ]]; then
      rest=${a:1}
      while [[ -n $rest ]]; do
        c=${rest:0:1}; rest=${rest:1}
        case $c in
          a) OPT_ALL=1 ;; A) OPT_ALMOST=1 ;; d) OPT_DIR_AS_FILE=1 ;;
          F) OPT_CLASSIFY=1 ;; l) OPT_FORMAT='long' ;;
          1) OPT_FORMAT='single' ;; x) OPT_FORMAT='across' ;; m) OPT_FORMAT='comma' ;;
          R) OPT_RECURSIVE=1 ;; i) OPT_INODE=1 ;; n) OPT_NUMERIC=1 ;;
          h) OPT_HUMAN=1 ;; S) OPT_SORT='size' ;; t) OPT_SORT='time' ;;
          u) OPT_TIME='atime' ;; c) OPT_TIME='ctime' ;; U) OPT_SORT='none' ;;
          v) OPT_SORT='version' ;; X) OPT_SORT='ext' ;; r) OPT_REVERSE=1 ;;
          o) OPT_OMIT_GROUP=1 ;; g) OPT_OMIT_OWNER=1 ;; G) OPT_OMIT_GROUP=1 ;;
          Q) OPT_QUOTE=1 ;; b) OPT_ESCAPE=1 ;; q) OPT_HIDECTRL=1 ;;
          0) OPT_NUL=1 ;;
          T) OPT_TREE=1; OPT_FORMAT='tree' ;;
          L) if [[ $rest =~ ^[0-9]+$ ]]; then OPT_LEVEL=$rest; rest=''
             elif (( i < n )); then OPT_LEVEL=${args[i]}; i=$(( i + 1 ))
                  [[ $OPT_LEVEL =~ ^[0-9]+$ ]] || usage_error "invalid level '${OPT_LEVEL}'"
             else usage_error "option '-L' requires an argument"; fi ;;
          P) OPT_PREVIEW=1
             if [[ $rest =~ ^[0-9]+$ ]]; then PREVIEW_LINES=$rest; rest=''
             elif (( i < n )) && [[ ${args[i]} =~ ^[0-9]+$ ]]; then PREVIEW_LINES=${args[i]}; i=$(( i + 1 )); fi ;;
          I) if [[ -n $rest ]]; then OPT_EXCLUDES+=("$rest"); rest=''
             elif (( i < n )); then OPT_EXCLUDES+=("${args[i]}"); i=$(( i + 1 ))
             else usage_error "option '-I' requires an argument"; fi ;;
          '?') print_help; exit $EX_OK ;;
          *) usage_error "invalid option -- '$c'" ;;
        esac
      done
    else
      pos+=("$a")
    fi
  done
  PATHS=("${pos[@]}")
}
# ============================ helpers for structured roots ===================
CUR_DEPTH=0 CUR_REL_BASE='' JSON_MODE='flat'
JSON_ROOTS=()

# json_root_stream SCAN DISP REL — stream one root object (no trailing comma)
json_root_stream() {
  local scan=$1 disp=$2 rel=$3
  json_q "$disp"
  printf '\n  {\n    "path": %s,\n    "children": [' "$REPLY"
  if [[ -d $scan ]]; then
    printf '\n'
    J_SP=$scan; J_REL=$rel; J_BASE=''; J_DEP=0
    json_stream_dir "    "
    printf '\n    ]\n  }'
  else
    SINGLE_MODE=1
    CUR_FP=$(dirname -- "$scan"); CUR_SCAN="$CUR_FP"; CUR_REL=$rel
    single_record "$disp" || { SINGLE_MODE=0; printf ']\n  }'; return; }
    parse_records
    SINGLE_MODE=0
    F_PATH=(); F_T=(); F_P=(); F_O=(); F_S=(); F_B=(); F_I=(); F_L=()
    F_U=(); F_UID=(); F_GR=(); F_GID=(); F_MT=(); F_AT=(); F_CT=(); F_BI=()
    F_TG=(); F_NM=(); F_BRK=(); F_EX=(); F_GR2=(); F_G=()
    local i nn=${#NAME[@]}
    for (( i = 0; i < nn; i++ )); do flat_push "$i" ''; done
    printf '\n'
    for (( i = 0; i < nn; i++ )); do
      (( i > 0 )) && printf ',\n'
      json_emit "$i" "    "
    done
    printf '\n    ]\n  }'
  fi
}

# fill_flat SCAN REL DISP — fill F_* for csv/tsv/md from one root
fill_flat() {
  local scan=$1 rel=$2 disp=$3
  if [[ -d $scan ]]; then
    CUR_SCAN=$scan; CUR_REL_BASE=$rel; CUR_DEPTH=0
    collect_flat "$scan" "$rel" ''
  else
    SINGLE_MODE=1
    CUR_FP=$(dirname -- "$scan"); CUR_SCAN="$CUR_FP"; CUR_REL=$rel
    single_record "$disp" || { SINGLE_MODE=0; return; }
    parse_records
    SINGLE_MODE=0
    local i nn=${#NAME[@]}
    for (( i = 0; i < nn; i++ )); do flat_push "$i" ''; done
  fi
}

# ============================ main dispatch =================================
dispatch() {
  local nj=${#SPS[@]} j
  if (( OPT_DU )); then
    for (( j = 0; j < nj; j++ )); do
      (( j > 0 )) && printf '\n'
      render_du "${SCANS[j]}" "${DISPS[j]}"
    done
    return 0
  fi
  if (( OPT_TOTALSIZE )); then
    local b out
    for (( j = 0; j < nj; j++ )); do
      b=$(du -sb -- "${SCANS[j]}" 2>/dev/null | awk '{print $1}')
      [[ $b =~ ^[0-9]+$ ]] || b=0
      size_str "$b"; out=$REPLY
      if [[ -d ${SCANS[j]} ]]; then paint dp '1;34' "${DISPS[j]}"; else paint dp '' "${DISPS[j]}"; fi
      printf '%s  %s\n' "$out" "$dp"
    done
    return 0
  fi
  if (( TOP_N > 0 )); then
    for (( j = 0; j < nj; j++ )); do
      (( nj > 1 || OPT_HEADER )) && { paint hd '1;37' "${DISPS[j]}"; printf '%s\n' "$hd"; }
      CUR_SCAN="${SCANS[j]}"; CUR_REL_BASE="${RELS[j]}"
      render_topn
    done
    return 0
  fi
  if (( OPT_DUPES )); then
    for (( j = 0; j < nj; j++ )); do
      (( nj > 1 )) && { paint hd '1;37' "${DISPS[j]}"; printf '%s\n' "$hd"; }
      CUR_SCAN="${SCANS[j]}"; CUR_REL_BASE="${RELS[j]}"
      render_dupes
    done
    return 0
  fi
  if (( OPT_STATS )); then
    for (( j = 0; j < nj; j++ )); do
      (( nj > 1 )) && { paint hd '1;37' "${DISPS[j]}"; printf '%s\n' "$hd"; }
      CUR_SCAN="${SCANS[j]}"; CUR_REL_BASE="${RELS[j]}"
      render_stats
    done
    return 0
  fi
  if (( OPT_EMPTY_DIRS )); then
    for (( j = 0; j < nj; j++ )); do
      (( nj > 1 )) && { paint hd '1;37' "${DISPS[j]}"; printf '%s\n' "$hd"; }
      CUR_SCAN="${SCANS[j]}"; CUR_REL_BASE="${RELS[j]}"
      render_empty_dirs
    done
    return 0
  fi
  if (( OPT_COUNT )); then
    local total=0 cn
    for (( j = 0; j < nj; j++ )); do
      CUR_SCAN="${SCANS[j]}"; CUR_REL_BASE="${RELS[j]}"
      if [[ -d ${SCANS[j]} ]]; then
        if (( OPT_TREE || OPT_RECURSIVE )); then
          collect_tree_flat '' ''; cn=${#F_PATH[@]}
        else
          entry_scan "${SCANS[j]}" "${RELS[j]}"; cn=${#NAME[@]}
        fi
      else
        single_record "${PATHS[j]}" || { SINGLE_MODE=0; cn=0; }
        if [[ ${cn:-} != 0 ]]; then
          SINGLE_MODE=1; CUR_FP=${SPS[j]}; CUR_SCAN=${SCANS[j]}; CUR_REL=${RELS[j]}
          parse_records; SINGLE_MODE=0; cn=${#NAME[@]}
        fi
      fi
      total=$(( total + cn ))
    done
    printf '%d\n' "$total"
    return 0
  fi
  if (( OPT_JSON )); then
    if (( OPT_TREE || OPT_RECURSIVE )); then JSON_MODE='tree'; else JSON_MODE='flat'; fi
    printf '['
    local first=1
    for (( j = 0; j < nj; j++ )); do
      (( first )) || printf ','
      first=0
      json_root_stream "${SCANS[j]}" "${DISPS[j]}" "${RELS[j]}"
    done
    printf '\n]\n'
    return 0
  fi
  if (( OPT_CSV || OPT_TSV || OPT_MD )); then
    for (( j = 0; j < nj; j++ )); do fill_flat "${SCANS[j]}" "${RELS[j]}" "${DISPS[j]}"; done
    (( OPT_CSV )) && render_csv
    (( OPT_TSV )) && render_tsv
    (( OPT_MD )) && render_md
    return 0
  fi
  if (( OPT_NUL )); then
    for (( j = 0; j < nj; j++ )); do
      if [[ -d ${SCANS[j]} ]] && (( ! OPT_DIR_AS_FILE )); then
        entry_scan "${SCANS[j]}" "${RELS[j]}"
      else
        single_record "${PATHS[j]}" || { SINGLE_MODE=0; continue; }
        SINGLE_MODE=1; CUR_FP=${SPS[j]}; CUR_SCAN=${SCANS[j]}; CUR_REL=${RELS[j]}
        parse_records; SINGLE_MODE=0
      fi
      local ni
      for ni in "${NAME[@]:-}"; do [[ -n $ni ]] && printf '%s\0' "$ni"; done
    done
    return 0
  fi
  if (( ${#OPT_FIND[@]} > 0 )); then
    for (( j = 0; j < nj; j++ )); do
      (( nj > 1 || OPT_HEADER )) && { paint hd '1;37' "${DISPS[j]}"; printf '%s\n' "$hd"; }
      CUR_SCAN="${SCANS[j]}"; CUR_REL_BASE="${RELS[j]}"
      render_find_results
      (( j < nj - 1 )) && printf '\n'
    done
    return 0
  fi
  # ------------------------- normal listings -------------------------------
  local ci
  for (( j = 0; j < nj; j++ )); do
    (( j > 0 )) && printf '\n'
    if (( nj > 1 )); then
      paint hd '1;37' "${DISPS[j]}:"; printf '%s\n' "$hd"
    elif (( OPT_HEADER )); then
      print_header "${DISPS[j]}"
    fi
    if (( OPT_TREE )) && [[ -d ${SCANS[j]} ]] && ! (( OPT_DIR_AS_FILE )); then
      TREE_PREFIX=''; TREE_DIRS=0; TREE_FILES=0; TREE_BYTES=0; SEEN_INO=()
      render_tree "${DISPS[j]}" "${SCANS[j]}" "${RELS[j]}" 0 1
      N_FILES=$TREE_FILES; N_DIRS=$TREE_DIRS; TOT_BYTES=$TREE_BYTES
      print_footer
    elif (( OPT_RECURSIVE )) && [[ -d ${SCANS[j]} ]] && ! (( OPT_DIR_AS_FILE )); then
      render_recursive "${DISPS[j]}" "${SCANS[j]}" "${RELS[j]}" 0
    elif (( OPT_DIR_AS_FILE )) || ! [[ -d ${SCANS[j]} ]]; then
      single_record "${PATHS[j]}" || continue
      SINGLE_MODE=1; CUR_FP=${SPS[j]}; CUR_SCAN=${SCANS[j]}; CUR_REL=${RELS[j]}
      parse_records; SINGLE_MODE=0
      sort_entries; apply_order
      NAME[0]=${DISPS[j]}
      case $EFF_FORMAT in
        long) render_long ;; comma) render_comma ;;
        *) render_simple ;;
      esac
      (( OPT_PREVIEW )) && render_preview
    else
      N_FILES=0; N_DIRS=0; TOT_BYTES=0
      entry_scan "${SCANS[j]}" "${RELS[j]}"
      case $EFF_FORMAT in
        long) render_long ;; comma) render_comma ;;
        *) render_simple ;;
      esac
      for ci in "${!NAME[@]}"; do
        if [[ ${TYPE[ci]:-} == d ]]; then N_DIRS=$(( N_DIRS + 1 ))
        else N_FILES=$(( N_FILES + 1 )); TOT_BYTES=$(( TOT_BYTES + ${SIZE[ci]:-0} ))
        fi
      done
      (( OPT_PREVIEW )) && render_preview
      print_footer
    fi
  done
  return 0
}

# ============================ entry point ===================================
main() {
  load_all_config "$@"
  parse_args
  (( OPT_IGNORECASE )) && shopt -s nocasematch
  local -a more=()
  if [[ -n $FROM_FILE ]]; then
    mapfile -t more < "$FROM_FILE"
    local x
    for x in "${more[@]}"; do [[ -n $x ]] && PATHS+=("$x"); done
  fi
  if (( STDIN_MODE )); then
    mapfile -t more
    local y
    for y in "${more[@]}"; do [[ -n $y ]] && PATHS+=("$y"); done
  fi
  ((${#PATHS[@]})) || PATHS=('.')
  local color_on=0
  COLOR_ON=0
  case $OPT_COLOR in
    never) color_on=0 ;;
    always) color_on=1 ;;
    *) [[ -t 1 && -z ${NO_COLOR:-} ]] && color_on=1 ;;
  esac
  if [[ -n ${CLICOLOR_FORCE:-} && ${CLICOLOR_FORCE} != 0 ]]; then color_on=1; fi
  COLOR_ON=$color_on
  if (( ! color_on )); then
    local cv
    for cv in Z C_DIR C_LNK C_EXE C_FIF C_SOCK C_DEV C_BROK C_DIM C_HDR \
              C_SIZE_H C_SIZE_M C_DATE_H C_DATE_M C_DATE_O \
              C_GIT_M C_GIT_A C_GIT_D C_GIT_R C_GIT_C C_GIT_U C_GIT_I C_GIT_N \
              C_BAR C_BARBG; do
      printf -v "$cv" '%s' ''
    done
  fi
  if (( TERM_W <= 0 )) && [[ -t 1 ]]; then
    if command -v tput >/dev/null 2>&1; then
      TERM_W=$(tput cols 2>/dev/null) || TERM_W=80
    fi
  fi
  (( TERM_W <= 0 )) && TERM_W=80
  if (( ! FOOTER_SET )); then
    if [[ -t 1 ]]; then OPT_FOOTER=1; else OPT_FOOTER=0; fi
  fi
  local eff
  if (( OPT_JSON )); then eff='json'
  elif (( OPT_CSV )); then eff='csv'
  elif (( OPT_TSV )); then eff='tsv'
  elif (( OPT_MD )); then eff='md'
  elif (( OPT_NUL )); then eff='nul'
  elif (( OPT_TREE )); then eff='tree'
  elif (( OPT_RECURSIVE )); then eff='recursive'
  elif [[ -n $OPT_FORMAT ]]; then eff=$OPT_FORMAT
  elif [[ -t 1 ]]; then eff='grid'
  else eff='single'
  fi
  EFF_FORMAT=$eff
  OPT_TREE_META=''
  (( OPT_TREE_SIZE )) && OPT_TREE_META='size'
  [[ $eff == tree && $OPT_FORMAT == long ]] && OPT_TREE_META='long'
  OPT_SUB_FORMAT='single'
  if [[ $eff == recursive ]]; then
    if [[ $OPT_FORMAT == long ]]; then OPT_SUB_FORMAT='long'
    elif [[ $OPT_FORMAT == comma ]]; then OPT_SUB_FORMAT='comma'
    elif [[ -t 1 ]]; then OPT_SUB_FORMAT='grid'
    else OPT_SUB_FORMAT='single'; fi
  fi
  local -a SPS=() SCANS=() DISPS=() RELS=()
  local p sp scanp rel0
  for p in "${PATHS[@]}"; do
    norm_path "$p"; sp=$REPLY
    scanp=$sp
    [[ -L $p && -d $p ]] && scanp="$sp/."
    SPS+=("$sp"); SCANS+=("$scanp")
    if (( OPT_ABSOLUTE )); then DISPS+=("$sp"); else DISPS+=("$p"); fi
  done
  local base=${SPS[0]%/*}
  [[ $base == "${SPS[0]}" ]] && base='/'
  [[ -d ${SPS[0]} ]] && base=${SPS[0]}
  git_setup "$base"
  GIT_ACTIVE=0
  if (( GIT_READY )); then
    case $OPT_GIT in
      on) GIT_ACTIVE=1 ;;
      auto) case $eff in long|tree|recursive) GIT_ACTIVE=1 ;; esac ;;
    esac
  fi
  local j
  for j in "${!SPS[@]}"; do
    rel0=''
    if (( GIT_ACTIVE )); then
      [[ ${SPS[j]} == "$GIT_ROOT"/ ]] && rel0=${SPS[j]#"$GIT_ROOT"/}
    fi
    RELS+=("$rel0")
  done
  dispatch
  if (( FAIL )); then exit $EX_MINOR; fi
  exit $EX_OK
}
# ============================ texts =========================================
print_version() {
  printf '%s %s\n' "$PROG" "$VERSION"
  printf 'bash %s, GNU find+coreutils, MIT licensed\n' "$BASH_VERSION"
}

print_help() {
  cat <<'HELPEOF'
sls — super ls: an enhanced directory lister (ls-compatible, 100+ features)

USAGE:
  sls [OPTIONS] [PATH...]

LISTING
  -1, --one               one entry per line            -l, --long      long format
  -x, --across            fill rows across              -R, --recursive recurse (ls -R style)
  -m, --comma             comma separated               -T, --tree      tree view
  -d, --directory         list dirs themselves          -L, --level=N   depth limit
  -a, --all               show hidden + . ..            --tree-size     sizes in tree
  -A, --almost-all        hidden without . ..           --follow-symlinks  recurse into links
  -F, --classify          / @ * = | > suffixes          --find=GLOB     search tree by name
  -i, --inode             inode column                  -P, --preview[=N]  head N lines per file
  -n, --numeric           numeric UID/GID               --preview-limit=N  cap previews
  -o/-g/-G                omit group / owner / group    -Q, --quote-names  quote all names
  -b, --escape            backslash escapes             -q, --hide-control  show ? for controls
  -0, --nul               NUL-terminated names          --octal-permissions  755 style perms
  --count                 print number of entries       --mounts        mark mountpoints

SIZES & TIME
  -h, --human             human sizes (4.0K)            --si            1000-based sizes
  --bytes                 raw bytes                     --block-size=N  scale sizes
  -t, --time              sort by mtime                 -u / -c         access / change time
  --time=KEY              mtime|atime|ctime|birth       --full-time     full ISO timestamps
  --time-style=S          default|relative|long-iso|iso|full-iso

SORTING
  -S                      by size                       -v              natural version sort
  -X                      by extension                  -U              directory order
  -r, --reverse           reverse                       --sort=KEY      name|size|time|atime|
                                                                        ctime|birth|version|
                                                                        extension|inode|none
  --group-directories-first / --group-directories-last

FILTERS
  --filter=GLOB           keep matching names           --grep=REGEX    keep matching regex
  -I, --exclude=GLOB      hide matches (repeatable)     --exclude-regexp=REGEX
  --ignore-case           case-insensitive filters      --find=GLOB     tree-wide search
  --dirs-only --files-only --links-only --exec-only    --no-backup     hide *~ *.bak #..#
  --min-size=S --max-size=S (10K, 2M, 1G ...)           --git-changes   only changed files

GIT (automatic inside repos)
  --git                   force status letters          --no-git        disable
  per-file letters: M modified, A added, D deleted, R renamed, C copied,
  T typechange, ? untracked, ! conflict, i ignored (dimmed)

SPACE ANALYSIS
  --du                    per-child sizes with bars     --total-size    du -sh per path
  --largest=N             top N files by size           --newest=N / --oldest=N
  --duplicates[=name|hash]  find duplicate files        --stats         tree summary
  --empty-dirs            list empty directories

OUTPUT FORMATS
  --json                  structured JSON (nested in --tree)   --csv / --tsv / --markdown
  --color=WHEN            always|auto|never             --icons         emoji icons
  --header / --footer     section banner / summary      --absolute      absolute paths
  --stdin / -             read paths from stdin         --from-file=F   read paths from file

PRESETS & META
  --classic               plain ls behavior             --ll --la --lx --lt  handy combos
  --help, --version       this text / version           --features      full feature list
  --completions           print bash completion script

Config: ~/.config/sls/sls.conf or ~/.slsrc (ICONS GIT COLOR SORT FORMAT TIME_STYLE
GROUP_DIRS LEVEL HUMAN HEADER FOOTER = value).  Env: SLS_OPTIONS, NO_COLOR.
Exit codes: 0 ok, 1 minor errors, 2 usage.
HELPEOF
}

print_features() {
  cat <<'FEATEOF'
sls — 105 features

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
FEATEOF
}

print_completions() {
  cat <<'COMPEOF'
# bash completion for sls — source this file or run: sls --completions > /etc/bash_completion.d/sls
_sls_completions() {
  local cur prev opts
  cur="${COMP_WORDS[COMP_CWORD]}"
  prev="${COMP_WORDS[COMP_CWORD-1]}"
  opts="--all --almost-all --directory --classify --recursive --inode --numeric-uid-gid
--human-readable --si --bytes --block-size --one-line --across --long --comma --tree
--level --tree-size --follow-symlinks --reverse --sort --time --time-style --full-time
--group-directories-first --group-directories-last --color --icons --no-icons --header
--no-header --footer --no-footer --filter --grep --exclude --exclude-regexp --find
--ignore-case --dirs-only --files-only --links-only --exec-only --min-size --max-size
--no-backup --absolute --git --no-git --git-changes --du --disk-usage --total-size
--largest --newest --oldest --duplicates --stats --empty-dirs --count --preview
--preview-limit --json --csv --tsv --markdown --nul --octal-permissions --mounts
--quote-names --escape --hide-control-chars --stdin --from-file --classic --ll --la
--lx --lt --help --version --features --completions -a -A -d -F -l -1 -x -m -R -i -n
-h -S -t -u -c -U -v -X -r -o -g -G -Q -b -q -T -L -P -I -0"
  case "$prev" in
    --sort) COMPREPLY=( $(compgen -W "name size time atime ctime birth version extension inode none" -- "$cur") ); return 0 ;;
    --time) COMPREPLY=( $(compgen -W "mtime atime ctime birth" -- "$cur") ); return 0 ;;
    --time-style) COMPREPLY=( $(compgen -W "default relative long-iso iso full-iso" -- "$cur") ); return 0 ;;
    --color) COMPREPLY=( $(compgen -W "always auto never" -- "$cur") ); return 0 ;;
    --duplicates) COMPREPLY=( $(compgen -W "name hash" -- "$cur") ); return 0 ;;
    -L|--level|--largest|--newest|--oldest|--preview|--preview-limit|--block-size|--min-size|--max-size)
      return 0 ;;
    --from-file) COMPREPLY=( $(compgen -f -- "$cur") ); return 0 ;;
  esac
  if [[ "$cur" == -* ]]; then
    COMPREPLY=( $(compgen -W "$opts" -- "$cur") )
  else
    COMPREPLY=( $(compgen -d -f -- "$cur") )
  fi
  return 0
}
complete -o default -F _sls_completions sls
COMPEOF
}
main "$@"
