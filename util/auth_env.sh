#!/usr/bin/env bash

# bitwarden session (interactive TTY only, skip if already unlocked)
if [[ -t 0 && -t 1 && -z "${BW_SESSION:-}" ]] && command -v bwl &>/dev/null; then
	_bwl_out="$(bwl)" && [[ -n "$_bwl_out" ]] && eval "$_bwl_out" && echo -e "🔓 \e[32mBitwarden Unlocked\e[0m"
	unset _bwl_out
fi
