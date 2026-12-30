# Herdr runs agents as zsh -lic with the program in $1.
if [[ -n ${HC_TERMINAL_ID:-} && -t 1 && -o interactive ]]; then
  case ${1:-} in
    # Inline Codex starts at the cursor. Anchor it to the last terminal row.
    codex) [[ ${2:-} != --no-alt-screen ]] || printf '\033[999;1H' ;;
    # Show the draft where Claude will take it over while completions load.
    claude) printf '\033[999;1H\033[3A❯ ' ;;
  esac
fi

autoload -U colors && colors
[[ -o interactive ]] && bindkey -e
PS1="%{$fg[magenta]%}%~%{$fg[red]%} %{$reset_color%}$%b "
if [[ -o interactive ]] && command -v fzf >/dev/null 2>&1; then
  source <(fzf --zsh) 2>/dev/null
fi
finder() {
    open .
}
mkcd() {
  mkdir -p "$1" && cd "$1"
}

zle -N finder
bindkey '^f' finder
normalize() {
  ffmpeg -i "$1" -af loudnorm=I=-14:TP=-1.0:LRA=11 -c:v copy -c:a aac -b:a 192k output.mp4
}
_comp_options+=(globdots)

export PATH="/Users/$USER/Library/Python/3.9/bin/:$PATH"
export PATH="/Users/$USER/.local/bin:$PATH"
export RIPGREP_CONFIG_PATH="/Users/$USER/.config/ripgrep/rgrc"
export EDITOR="nvim"
export MANPAGER="nvim +Man!"
export HISTIGNORE='exit:cd:ls:bg:fg:history:f:fd:vim'
export NODE_ENV=development 
path=("${(@)path:#$HOME/.local/share/bob/nvim-bin}")
path=("${(@)path:#$HOME/.local/share/bob/nvim-bin/}")
path=("${(@)path:#/opt/homebrew/bin}")
path=("${(@)path:#/opt/homebrew/sbin}")
path=(/opt/homebrew/bin /opt/homebrew/sbin $path)

if [[ -o interactive ]]; then
  autoload -U compinit && compinit -C -d "${ZDOTDIR:-$HOME}/.zcompdump"
  autoload edit-command-line
  zmodload zsh/complist
  zle -N edit-command-line
  bindkey '^Xe' edit-command-line
fi

if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
fi

lazy_load_nvm() {
  unset -f node nvm
  export NVM_DIR=~/.nvm
  [[ -s "$NVM_DIR/nvm.sh" ]] && source "$NVM_DIR/nvm.sh"
}

node() {
  lazy_load_nvm
  node $@
}

nvm() {
  lazy_load_nvm
  nvm "$@"
}


alias love="/Applications/love.app/Contents/MacOS/love"
alias cmake="cmake -DCMAKE_EXPORT_COMPILE_COMMANDS=ON"
alias codex="codex --no-alt-screen"
alias venv="source .venv/bin/activate"
alias vim="nvim"
alias vi="nvim"
alias im="nvim"
alias p="poetry"
alias mb="~/Documents/projects/microbrew/target/debug/microbrew" 
alias yt="lux" 
alias dl="lux" 
alias dl-audio="yt-dlp -x --audio-format=\"mp3\"" 
alias ls="ls -C -t -U -A -p --color=auto" 
alias src="source ~/.config/zsh/.zshrc"

k9slogs() {
  local namespace="${1:-discord-bots}"
  local selector="${2:-app.kubernetes.io/part-of=${namespace}}"

  k9s --context ovh-k3s -n "$namespace" --command "pods ${selector}"
}

[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

export PYENV_ROOT="$HOME/.pyenv"
export PATH="$PYENV_ROOT/bin:$PATH"
if [[ -o interactive ]] && command -v pyenv >/dev/null 2>&1; then
  eval "$(pyenv init - zsh --no-rehash)"
fi
#

if [[ -o interactive ]] && [ -f /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]; then
  source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi


# BEGIN opam configuration
# This is useful if you're using opam as it adds:
#   - the correct directories to the PATH
#   - auto-completion for the opam binary
# This section can be safely removed at any time if needed.
[[ ! -r '/Users/sylvanfranklin/.opam/opam-init/init.zsh' ]] || source '/Users/sylvanfranklin/.opam/opam-init/init.zsh' > /dev/null 2> /dev/null; true
# END opam configuration
export PATH="/Users/sylvanfranklin/.bun/bin:$PATH"

# Inline Codex starts at the cursor. Move it to the bottom after Herdr has
# had time to size the grid slot during shell startup.
if [[ -n ${HC_TERMINAL_ID:-} && ${1:-} == codex && ${2:-} == --no-alt-screen && -t 1 && -o interactive ]]; then
  printf '\033[999;1H'
fi
