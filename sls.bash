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
