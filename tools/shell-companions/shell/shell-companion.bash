# shell-companion.bash - OPTIONAL shell companion (OSO syntax) for interactive bash. PROVISIONAL.
# source /path/to/shell-companions/shell/shell-companion.bash ; oso_register demo
# Enter: when history expansion is on, warn that a trailing '!' on an NS-15 option word is not
# usable here and point at the tool's compatibility page (CH-28). Never rewrite '!' to '~'.
# Then print lint warnings (bash cannot colour part of the line live). Tab: completion from
# `<tool> -help -json`. Alt-h: hint for the option under the cursor. Alt-e: lint the line now.
# '!' levels are offered only when history expansion is off (set +H).
SHELL_COMPANION=${SHELL_COMPANION:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/bin/shell-companion}
declare -gA _oso_tools

_oso_hist_expand() { [[ $- == *H* ]] && printf 1 || printf 0; }

_oso_is_tool_line() { local f=${READLINE_LINE%% *}; [[ -n $f && -n ${_oso_tools[$f]} ]]; }

_oso_lint_print() {
  local s e m
  while read -r s e m; do
    printf '\e[31moso:\e[0m %s: %s\n' "${READLINE_LINE:$s:$((e-s))}" "$m" >&2
  done < <(OSO_LINE=$READLINE_LINE "$SHELL_COMPANION" lint)
}

__oso_enter() {
  if [[ $- == *H* && $READLINE_LINE == *'!'* ]]; then
    OSO_LINE=$READLINE_LINE OSO_HISTEXPAND=1 "$SHELL_COMPANION" warn >&2
  fi
  [[ ${OSO_HIGHLIGHT:-1} != 0 ]] && _oso_is_tool_line && _oso_lint_print
}
__oso_hint() {
  _oso_is_tool_line || return
  OSO_LINE=$READLINE_LINE OSO_CURSOR=$READLINE_POINT OSO_HISTEXPAND=$(_oso_hist_expand) "$SHELL_COMPANION" hint >&2; echo >&2
}
__oso_lint_now() { _oso_is_tool_line && _oso_lint_print; }

bind -x '"\C-x\C-o": __oso_enter'
bind '"\C-x\C-a": accept-line'
bind '"\C-m": "\C-x\C-o\C-x\C-a"'
bind '"\C-j": "\C-x\C-o\C-x\C-a"'
bind -x '"\eh": __oso_hint'
bind -x '"\ee": __oso_lint_now'

_oso_complete() {
  local line=${COMP_LINE:0:$COMP_POINT} l w
  COMPREPLY=()
  while IFS= read -r l; do
    [[ -z $l ]] && continue
    w=${l%%$'\t'*}
    if [[ $w == __FILES__ ]]; then compopt -o filenames; COMPREPLY+=($(compgen -f -- "${COMP_WORDS[COMP_CWORD]}")); continue; fi
    COMPREPLY+=("$w")
  done < <(OSO_LINE=$line OSO_HISTEXPAND=$(_oso_hist_expand) "$SHELL_COMPANION" complete)
}
oso_register() { local t; for t; do _oso_tools[$t]=1; complete -o nosort -F _oso_complete "$t" 2>/dev/null || complete -F _oso_complete "$t"; done; }
