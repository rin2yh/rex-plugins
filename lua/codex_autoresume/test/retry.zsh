set -eu
original_path=$PATH
OSC7577_TOKEN=test
unset rex_argv
source ../retry.zsh
(( ! ${+rex_argv} ))
launcher=${PWD:h}/bin/codex
rex_argv=(codex)
source ../retry.zsh
[[ $rex_argv[1] == $launcher ]]
rex_argv=(codex resume 01234567-89ab-4def-8abc-0123456789ab)
source ../retry.zsh
[[ $rex_argv == "$launcher resume 01234567-89ab-4def-8abc-0123456789ab" ]]
rex_argv=(codex exec prompt)
source ../retry.zsh
[[ $rex_argv == "codex exec prompt" ]]
rex_argv=(other)
source ../retry.zsh
[[ $rex_argv == other ]]
unset OSC7577_TOKEN
rex_argv=(codex)
source ../retry.zsh
[[ $rex_argv == codex && $PATH == $original_path ]]
