#!/usr/bin/env bash

#################################################################
#
# Terraform Aliases
#
#################################################################

function printenv_tf_var {
	printenv | grep 'TF_VAR_' | while read -r line; do if [[ -z "$(echo "$line" | cut -d= -f2)" ]]; then echo "$line"; else echo "$line" | sed 's/=.*/=<sensitive>/'; fi; done
}

alias t="terraform"
alias tf-debug="export TF_LOG=DEBUG; export TF_LOG_PATH=\"/tmp/terraform.log\""
alias tf-trace="export TF_LOG=TRACE; export TF_LOG_PATH=\"/tmp/terraform.log\""

# Prune stale providers from the plugin cache (dry-run unless --apply).
# Terraform scans every version dir on init, so dir atime is always fresh;
# the provider binary's atime reflects when it was last actually used.
function tf_cache_prune {
	local apply=false
	local days="${TF_CACHE_PRUNE_DAYS:-180}"
	local cache="${TF_PLUGIN_CACHE_DIR:-$HOME/.terraform.d/plugin-cache}"

	while [[ $# -gt 0 ]]; do
		case "$1" in
			--apply) apply=true; shift ;;
			--days) days="$2"; shift 2 ;;
			-h | --help)
				cat <<USAGE

Usage: tf_cache_prune [--days N] [--apply]

Remove provider versions in the plugin cache whose binary has not been
accessed in N days (default: 180, or \$TF_CACHE_PRUNE_DAYS). Dry-run unless --apply.
Projects pointing at a removed version need a 'terraform init' to re-download it.

USAGE
				return 0
				;;
			*) echo "tf_cache_prune: unknown option $1" >&2; return 1 ;;
		esac
	done

	[[ -d "$cache" ]] || { echo "tf_cache_prune: $cache not found" >&2; return 1; }

	# Portable across bash and zsh (no mapfile); NUL-delimited to survive odd paths
	local stale
	stale="$(find "$cache" -type f -name 'terraform-provider-*' -atime +"$days" -printf '%h\n' | sort -u)"
	if [[ -z "$stale" ]]; then
		echo "Nothing older than ${days}d in $cache"
		return 0
	fi

	printf '%s\n' "$stale" | tr '\n' '\0' | xargs -0 du -sh | sed "s|$cache/||"
	printf '%s\n' "$stale" | tr '\n' '\0' | xargs -0 du -shc | tail -1 | sed 's/total/reclaimable/'

	if [[ "$apply" == true ]]; then
		printf '%s\n' "$stale" | tr '\n' '\0' | xargs -0 rm -rf
		echo "Removed $(printf '%s\n' "$stale" | wc -l) provider version(s)."
	else
		echo "Dry run. Re-run with --apply to delete."
	fi
}
