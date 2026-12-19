autoload -U compinit
compinit

autoload -U colors
colors

autoload -U select-word-style
select-word-style bash

autoload -U edit-command-line
zle -N edit-command-line
bindkey -v
KEYTIMEOUT=1                              # switch to vi command mode without a delay after Esc
bindkey -M vicmd v edit-command-line      # press v in command mode to edit the line in $EDITOR
bindkey "^R" history-incremental-search-backward

# functions

# One git call per prompt: " user@branch ↑ahead↓behind S:staged M:modified ?:untracked "
git_prompt_info() {
  local out line head oid user ahead=0 behind=0 staged=0 modified=0 untracked=0
  out=$(command git --no-optional-locks status --porcelain=v2 --branch 2>/dev/null) || return

  for line in ${(f)out}; do
    case $line in
      '# branch.oid '*)  oid=${line##* } ;;
      '# branch.head '*) head=${line##* } ;;
      '# branch.ab '*)   ahead=${${(s: :)line}[3]#+}; behind=${${(s: :)line}[4]#-} ;;
      '? '*)             (( ++untracked )) ;;
      'u '*)             (( ++modified )) ;;
      [12]' '*)
        [[ ${line[3]} != . ]] && (( ++staged ))
        [[ ${line[4]} != . ]] && (( ++modified ))
        ;;
    esac
  done

  user=$(command git config user.name 2>/dev/null)
  local info=" "
  if [[ -z $user ]]; then
    info+="%{$fg_bold[red]%}no user%{$fg[black]%}@%{$reset_color%}"
  else
    info+="$user%{$fg[black]%}@%{$reset_color%}"
  fi

  if [[ $head == '(detached)' ]]; then
    info+="%{$fg[yellow]%}${oid[1,7]}%{$reset_color%}"
  else
    info+="%{$fg[green]%}$head%{$reset_color%}"
  fi

  (( ahead > 0 ))     && info+="%{$fg_bold[white]%}↑%{$reset_color%}$ahead"
  (( behind > 0 ))    && info+="%{$fg_bold[white]%}↓%{$reset_color%}$behind"
  (( staged > 0 ))    && info+=" %{$fg_bold[green]%}S%{$fg_no_bold[black]%}:%{$reset_color$fg[green]%}$staged%{$reset_color%}"
  (( modified > 0 ))  && info+=" %{$fg_bold[red]%}M%{$fg_no_bold[black]%}:%{$reset_color$fg[red]%}$modified%{$reset_color%}"
  (( untracked > 0 )) && info+=" %{$fg_bold[yellow]%}?%{$fg_no_bold[black]%}:%{$reset_color$fg[yellow]%}$untracked%{$reset_color%}"

  print -r -- "$info "
}

search() {
  if (( $+commands[rg] )); then
    rg -n -- "$@"
  else
    grep --exclude-dir=.git -Rn -e "$1" .
  fi
}

tmux-start() {
  tmux -S /tmp/$1 new-session -s $1 -d
  chmod 777 /tmp/$1
  tmux -S /tmp/$1 attach -t $1
}

tmux-join() {
  tmux -S /tmp/$1 new-session -t $1
}

tmux-list() {
  ps -eo ruser,command | grep '[n]ew-session -s' | ruby -ne '$_ =~ /^(\w+).*-s (\w+)/; puts "#{$1} started #{$2}"'
}

tmux-watch() {
  tmux -S /tmp/$1 attach -t $1 -r
}

setopt prompt_subst

HISTFILE=$HOME/.zsh_history # location of history file
SAVEHIST=100000             # large history
HISTSIZE=100000             # large history
setopt extended_history     # save a timestamp and duration with each command
setopt share_history        # share history between sessions, written as commands run
setopt hist_ignore_all_dups # drop older copies of a repeated command
setopt hist_ignore_space    # do not save commands that start with a space
setopt hist_reduce_blanks   # trim blanks
setopt hist_verify          # show before executing history commands
setopt complete_aliases     # don't expand aliases _before_ completion has finished like: git comm-[tab]
unsetopt nomatch            # Allow [ or ] where ever you want

export LANG="en_US.UTF-8"

eval "$(dircolors -b)"
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
export PROMPT='%{$fg_bold[green]%}%m:%{$fg_bold[blue]%}%~%{$fg_bold[green]%}$(git_prompt_info)%{$reset_color%}%# '

export EDITOR=vim
export LESS='XFR'

if [[ -t 0 ]]; then        # free Ctrl-S and Ctrl-Q, only when there is a terminal
  stty stop undef
  stty start undef
fi

# aliases
alias ls='ls --color=auto'
alias grep='grep --color=auto'
alias ll='ls -lh'
alias la='ls -lha'
alias size-of='du -sh'
alias update='sudo apt update && sudo apt full-upgrade && sudo apt autoremove'
alias attach='tmux-start lkorth'
alias format-json='jq .'
alias format-xml="python3 -c 'import sys;import xml.dom.minidom;s=sys.stdin.read();print(xml.dom.minidom.parseString(s).toprettyxml())'"
alias bi='bundle install'
alias lintjson="jq type 1>/dev/null"

typeset -U path
path+=($HOME/.bin)

[[ -s ~/.zshrc_custom ]] && source ~/.zshrc_custom

if ! [ -n "$TMUX" ] && ( [ -n "$SSH_CLIENT" ] || [ -n "$SSH_TTY" ] ); then
  attach
fi

# zsh-syntax-highlighting must be sourced last
[[ -s $HOME/.bin/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] && \
  source $HOME/.bin/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
