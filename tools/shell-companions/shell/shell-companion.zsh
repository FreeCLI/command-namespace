# shell-companion.zsh - OPTIONAL shell companion (SOS syntax) for interactive zsh. PROVISIONAL.
# source /path/to/shell-companions/shell/shell-companion.zsh
# Features: when banghist is on, Enter warns that a trailing '!' on an NS-15 option word is not
# usable here and points at the tool's compatibility page (CH-28). Never rewrites '!' to '~'.
# Tab completion from `<tool> -help -json`; live underline of illegal NS-15 tokens; level hints.
# '!' levels are offered only when banghist is off (unsetopt BANG_HIST).
# Settings: SOS_HIGHLIGHT=0 / SOS_HINTS=0 turn a feature off. The old OSO_* names are still read for one release.
typeset -g SHELL_COMPANION=${SHELL_COMPANION:-${${(%):-%x}:A:h:h}/bin/shell-companion}
typeset -g SOS_HL_STYLE=${SOS_HL_STYLE:-${OSO_HL_STYLE:-fg=red,underline}}
typeset -g _sos_last_buf=
typeset -gA _sos_tools

_sos_hist_expand() { [[ -o banghist ]] && print -r -- 1 || print -r -- 0 }

# --- 1. warn on Enter (no rewrite) -----------------------------------------
_sos_accept_line() {
  if [[ -o banghist && $BUFFER == *'!'* ]]; then
    SOS_LINE=$BUFFER SOS_HISTEXPAND=1 "$SHELL_COMPANION" warn >&2
  fi
  POSTDISPLAY=
  zle .accept-line
}
zle -N accept-line _sos_accept_line

# --- 2. completion ---------------------------------------------------------
_sos_complete() {
  local line=$PREFIX cur=$PREFIX hexp
  line="${(j: :)words[1,CURRENT-1]} $PREFIX"
  hexp=$(_sos_hist_expand)
  local -a lines w d; local l
  lines=("${(@f)$(SOS_LINE=$line SOS_HISTEXPAND=$hexp "$SHELL_COMPANION" complete)}")
  for l in $lines; do
    [[ -z $l ]] && continue
    if [[ $l == __FILES__* ]]; then _files; continue; fi
    w+=("${l%%$'\t'*}"); d+=("${l%%$'\t'*}  -- ${l#*$'\t'}")
  done
  # -U keeps matches that contain '!', which the matcher otherwise drops.
  (( $#w )) && compadd -Q -U -l -d d -a w
}
sos_register() { local t; for t in "$@"; do compdef _sos_complete $t; _sos_tools[$t]=1; done }

# --- 3+4. live highlight and hints -----------------------------------------
_sos_pre_redraw() {
  (( PENDING || KEYS_QUEUED_COUNT )) && return   # typeahead: skip work until input settles
  [[ $BUFFER == $_sos_last_buf"@"$CURSOR ]] && return
  _sos_last_buf=$BUFFER"@"$CURSOR
  region_highlight=(${region_highlight:#*sos})
  local first=${${(z)BUFFER}[1]}
  [[ -z $first || -z ${_sos_tools[$first]} ]] && { POSTDISPLAY=; return }
  if [[ ${SOS_HIGHLIGHT:-${OSO_HIGHLIGHT:-1}} != 0 ]]; then
    local s e m
    SOS_LINE=$BUFFER "$SHELL_COMPANION" lint | while read -r s e m; do
      region_highlight+=("$s $e $SOS_HL_STYLE memo=sos")
    done
  fi
  if [[ ${SOS_HINTS:-${OSO_HINTS:-1}} != 0 ]]; then
    local h; h=$(SOS_LINE=$BUFFER SOS_CURSOR=$CURSOR SOS_HISTEXPAND=$(_sos_hist_expand) "$SHELL_COMPANION" hint)
    POSTDISPLAY=${h:+$'\n'$h}
  fi
}
autoload -Uz add-zle-hook-widget
add-zle-hook-widget line-pre-redraw _sos_pre_redraw

# Explain the lint result for the current line (Alt-e).
_sos_explain() { zle -M "$(SOS_LINE=$BUFFER "$SHELL_COMPANION" lint | cut -d' ' -f3-)" }
zle -N _sos_explain; bindkey '\ee' _sos_explain
# Pre-rename name, kept for one release.
oso_register() { sos_register "$@" }
