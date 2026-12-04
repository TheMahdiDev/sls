#!/usr/bin/env bash
# ============================================================================
#  sls installer — copies the tool, man page and bash completion into place.
#
#  Usage:
#    ./install.sh              install to ~/.local  (bin, man, completions)
#    SLS_PREFIX=/usr ./install.sh     install under /usr
#    ./install.sh --uninstall  remove installed files
#    ./install.sh --help       show this help
# ============================================================================
set -e

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${SLS_PREFIX:-$HOME/.local}"
BINDIR="$PREFIX/bin"
MANDIR="$PREFIX/share/man/man1"
COMPDIR="${SLS_COMPDIR:-$PREFIX/share/bash-completion/completions}"

do_uninstall() {
  rm -fv "$BINDIR/sls" "$MANDIR/sls.1" "$COMPDIR/sls"
  echo "sls removed."
}

case "${1:-}" in
  --help|-h)
    grep '^#' "$0" | sed 's/^# \{0,2\}//'
    exit 0 ;;
  --uninstall)
    do_uninstall
    exit 0 ;;
esac

[[ -f "$HERE/sls" ]] || { echo "error: sls not found next to install.sh" >&2; exit 1; }

mkdir -p "$BINDIR" "$MANDIR" "$COMPDIR"
install -m 755 "$HERE/sls" "$BINDIR/sls"
[[ -f "$HERE/man/sls.1" ]] && install -m 644 "$HERE/man/sls.1" "$MANDIR/sls.1"
[[ -f "$HERE/completions/sls.bash" ]] && install -m 644 "$HERE/completions/sls.bash" "$COMPDIR/sls"

echo "Installed:"
echo "  $BINDIR/sls"
[[ -f "$MANDIR/sls.1" ]] && echo "  $MANDIR/sls.1"
[[ -f "$COMPDIR/sls" ]] && echo "  $COMPDIR/sls"
case ":$PATH:" in
  *":$BINDIR:"*) ;;
  *) echo
     echo "NOTE: $BINDIR is not in your PATH. Add to ~/.bashrc:"
     echo "  export PATH=\"$BINDIR:\$PATH\"" ;;
esac
echo
echo "Tip: open a new shell or run: hash -r; sls --features"
