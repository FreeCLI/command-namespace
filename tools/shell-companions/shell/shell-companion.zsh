# shell-companion.zsh - OPTIONAL shell companion (OSO syntax) for interactive zsh. PROVISIONAL.
# source /path/to/shell-companions/shell/shell-companion.zsh
# Features: when banghist is on, Enter warns that a trailing '!' on an NS-15 option word is not
# usable here and points at the tool's compatibility page (CH-28). Never rewrites '!' to '~'.
# Tab completion from `<tool> -help -json`; live underline of illegal NS-15 tokens; level hints.
# '!' levels are offered only when banghist is off (unsetopt BANG_HIST).
# Settings: OSO_HIGHLIGHT=0 / OSO_HINTS=0 turn a feature off.
typeset -g SHELL_COMPANION=${SHELL_COMPANION:-${${(%):-%x}:A:h:h}/bin/shell-companion}
typeset -g OSO_HL_STYLE=${OSO_HL_STYLE:-fg=red,underline}
typeset -g _oso_last_buf=
typeset -gA _oso_tools

_oso_hist_expand() { [[ -o banghist ]] && print -r -- 1 || print -r -- 0 }

# --- 1. warn on Enter (no rewrite) -----------------------------------------
_oso_accept_line() {
  if [[ -o banghist && $BUFFER == *'!'* ]]; then
    OSO_LINE=$BUFFER OSO_HISTEXPAND=1 "$SHELL_COMPANION" warn >&2
  fi
  POSTDISPLAY=
  zle .accept-line
}
zle -N accept-line _oso_accept_line

# --- 2. completion ---------------------------------------------------------
_oso_complete() {
  local line=$PREFIX cur=$PREFIX hexp
  line="${(j: :)words[1,CURRENT-1]} $PREFIX"
  hexp=$(_oso_hist_expand)
  local -a lines w d; local l
  lines=("${(@f)$(OSO_LINE=$line OSO_HISTEXPAND=$hexp "$SHELL_COMPANION" complete)}")
  for l in $lines; do
    [[ -z $l ]] && continue
    if [[ $l == __FILES__* ]]; then _files; continue; fi
    w+=("${l%%$'\t'*}"); d+=("${l%%$'\t'*}  -- ${l#*$'\t'}")
  done
  # -U keeps matches that contain '!', which the matcher otherwise drops.
  (( $#w )) && compadd -Q -U -l -d d -a w
}
oso_register() { local t; for t in "$@"; do compdef _oso_complete $t; _oso_tools[$t]=1; done }

# --- 3+4. live highlight and hints -----------------------------------------
_oso_pre_redraw() {
  (( PENDING || KEYS_QUEUED_COUNT )) && return   # typeahead: skip work until input settles
  [[ $BUFFER == $_oso_last_buf"@"$CURSOR ]] && return
  _oso_last_buf=$BUFFER"@"$CURSOR
  region_highlight=(${region_highlight:#*oso})
  local first=${${(z)BUFFER}[1]}
  [[ -z $first || -z ${_oso_tools[$first]} ]] && { POSTDISPLAY=; return }
  if [[ ${OSO_HIGHLIGHT:-1} != 0 ]]; then
    local s e m
    OSO_LINE=$BUFFER "$SHELL_COMPANION" lint | while read -r s e m; do
      region_highlight+=("$s $e $OSO_HL_STYLE memo=oso")
    done
  fi
  if [[ ${OSO_HINTS:-1} != 0 ]]; then
    local h; h=$(OSO_LINE=$BUFFER OSO_CURSOR=$CURSOR OSO_HISTEXPAND=$(_oso_hist_expand) "$SHELL_COMPANION" hint)
    POSTDISPLAY=${h:+$'\n'$h}
  fi
}
autoload -Uz add-zle-hook-widget
add-zle-hook-widget line-pre-redraw _oso_pre_redraw

# Explain the lint result for the current line (Alt-e).
_oso_explain() { zle -M "$(OSO_LINE=$BUFFER "$SHELL_COMPANION" lint | cut -d' ' -f3-)" }
zle -N _oso_explain; bindkey '\ee' _oso_explain
