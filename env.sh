# Shared POSIX shell environment
# Sourced by ~/.zshenv (all zsh shells), ~/.profile (login sh/bash), and ~/.bashrc

_dotfiles_path_prepend() {
	[ -d "$1" ] || return 0
	case ":$PATH:" in
		*":$1:"*) ;;
		*) PATH="$1:$PATH" ;;
	esac
}

_dotfiles_path_append() {
	[ -d "$1" ] || return 0
	case ":$PATH:" in
		*":$1:"*) ;;
		*) PATH="$PATH:$1" ;;
	esac
}

export LANG="${LANG:-en_US.UTF-8}"

# asdf
if [ -d "$HOME/.asdf" ]; then
	export ASDF_DATA_DIR="$HOME/.asdf"
	_dotfiles_path_prepend "$ASDF_DATA_DIR/shims"
fi

# Atuin
_dotfiles_path_prepend "$HOME/.atuin/bin"

# User binaries
_dotfiles_path_prepend "$HOME/bin"
_dotfiles_path_prepend "$HOME/.local/bin"

# Kubernetes krew & extra tools
_dotfiles_path_append "$HOME/.krew/bin"
_dotfiles_path_append "$HOME/terravision"

export PATH

# Go module defaults
export GOPROXY="https://proxy.golang.org,direct"
export GOSUMDB="sum.golang.org"
export GIT_TERMINAL_PROMPT=1

# Optional private submodule environments
[ -f "$HOME/.dotfiles/personal/env.sh" ] && . "$HOME/.dotfiles/personal/env.sh"
[ -f "$HOME/.dotfiles/wrk/env.sh" ] && . "$HOME/.dotfiles/wrk/env.sh"

unset -f _dotfiles_path_prepend _dotfiles_path_append
