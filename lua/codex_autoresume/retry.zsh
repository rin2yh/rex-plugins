() {
  emulate -L zsh
  [[ -n $OSC7577_TOKEN && ${(t)rex_argv} == array && $rex_argv[1] == codex ]] || return 0
  local launcher=${${(%):-%x}:A:h}/bin/codex
  [[ -x $launcher ]] || return 0
  if (( $#rex_argv == 1 )) || [[ $#rex_argv == 3 && $rex_argv[2] == resume ]]; then
    rex_argv[1]=$launcher
  fi
}
