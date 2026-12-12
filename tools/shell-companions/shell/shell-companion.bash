# shell-companion.bash - OPTIONAL shell companion (SOS syntax) for interactive bash. PROVISIONAL.
# source /path/to/shell-companions/shell/shell-companion.bash ; sos_register demo
# Enter: when history expansion is on, warn that a trailing '!' on an NS-15 option word is not
# usable here and point at the tool's compatibility page (CH-28). Never rewrite '!' to '~'.
# Then print lint warnings (bash cannot colour part of the line live). Tab: completion from
# `<tool> -help -json`. Alt-h: hint for the option under the cursor. Alt-e: lint the line now.
# '!' levels are offered only when history expansion is off (set +H).
SHELL_COMPANION=${SHELL_COMPANION:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/bin/shell-companion}
declare -gA _sos_tools

_sos_hist_expand() { [[ $- == *H* ]] && printf 1 || printf 0; }

_sos_is_tool_line() { local f=${READLINE_LINE%% *}; [[ -n $f && -n ${_sos_tools[$f]} ]]; }

_sos_lint_print() {
  local s e m
  while read -r s e m; do
    printf '\e[31msos:\e[0m %s: %s\n' "${READLINE_LINE:$s:$((e-s))}" "$m" >&2
  done < <(SOS_LINE=$READLINE_LINE "$SHELL_COMPANION" lint)
}

__sos_enter() {
  if [[ $- == *H* && $READLINE_LINE == *'!'* ]]; then
    SOS_LINE=$READLINE_LINE SOS_HISTEXPAND=1 "$SHELL_COMPANION" warn >&2
  fi
  [[ ${SOS_HIGHLIGHT:-${OSO_HIGHLIGHT:-1}} != 0 ]] && _sos_is_tool_line && _sos_lint_print
}
__sos_hint() {
  _sos_is_tool_line || return
  SOS_LINE=$READLINE_LINE SOS_CURSOR=$READLINE_POINT SOS_HISTEXPAND=$(_sos_hist_expand) "$SHELL_COMPANION" hint >&2; echo >&2
}
__sos_lint_now() { _sos_is_tool_line && _sos_lint_print; }

bind -x '"\C-x\C-o": __sos_enter'
bind '"\C-x\C-a": accept-line'
bind '"\C-m": "\C-x\C-o\C-x\C-a"'
bind '"\C-j": "\C-x\C-o\C-x\C-a"'
bind -x '"\eh": __sos_hint'
bind -x '"\ee": __sos_lint_now'

_sos_complete() {
  local line=${COMP_LINE:0:$COMP_POINT} l w
  COMPREPLY=()
  while IFS= read -r l; do
    [[ -z $l ]] && continue
    w=${l%%$'\t'*}
    if [[ $w == __FILES__ ]]; then compopt -o filenames; COMPREPLY+=($(compgen -f -- "${COMP_WORDS[COMP_CWORD]}")); continue; fi
    COMPREPLY+=("$w")
  done < <(SOS_LINE=$line SOS_HISTEXPAND=$(_sos_hist_expand) "$SHELL_COMPANION" complete)
}
sos_register() { local t; for t; do _sos_tools[$t]=1; complete -o nosort -F _sos_complete "$t" 2>/dev/null || complete -F _sos_complete "$t"; done; }
# Pre-rename name, kept for one release.
oso_register() { sos_register "$@"; }
