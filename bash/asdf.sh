#!/usr/bin/env bash

#################################################################
#
# asdf Aliases
#
#################################################################

function asdf_upgrade {
    local update_plugin_repos=true
    local all_plugins=false
    local plugins=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -s | --skip-repos)
                update_plugin_repos=false
                shift
                ;;
            -h | --help)
                cat <<EOF

Usage: asdf_upgrade [options] <packages>

Update the asdf repositories and plugins to latest.

    -s --skip-repos: Don't update the plugin repositories.
    -h --help: Show this help message.

EOF
                return 0
                ;;
            *)
                plugins+=("$1")
                shift
                ;;
        esac
    done

    # Fallback to all installed plugins if none were provided
    if [[ ${#plugins[@]} -eq 0 ]]; then
        echo "Fetching all installed plugins..."
        plugins=($(asdf plugin list))
        all_plugins=true
    fi

    # Bail out early if no plugins exist locally
    if [[ ${#plugins[@]} -eq 0 ]]; then
        echo "No plugins found to upgrade."
        return 0
    fi

    if [[ "$update_plugin_repos" == true ]]; then
        echo -e "\nUpdating plugin repositories..."
        if [[ "$all_plugins" == true ]]; then
            # The $plugin variable was undefined in the original script's warning log here
            asdf plugin update --all || log warn "Failed to upgrade all plugin repos"
        else
            for plugin in "${plugins[@]}"; do
                asdf plugin update "$plugin" || log warn "Failed to upgrade $plugin plugin repo"
            done
        fi
    fi

    echo -e "\nUpgrading packages..."
    local install_out=""
    for plugin in "${plugins[@]}"; do
        # Skip plugins that are added but have no installed versions yet.
        local current_versions=""
        if ! current_versions="$(asdf list "$plugin" 2>&1)"; then
            log warn "Skipping $plugin: unable to determine installed versions (plugin may be missing or have no versions installed)"
            continue
        fi

        if echo "$current_versions" | grep -qi "No versions installed"; then
            log warn "Skipping $plugin: plugin exists but has no installed versions"
            continue
        fi

        if [[ -z "$(echo "$current_versions" | sed 's/^[ *]*//;s/[ *]*$//' | sed '/^$/d')" ]]; then
            log warn "Skipping $plugin: no installed versions found"
            continue
        fi

        # Capture stderr as well to ensure errors are caught in install_out
        install_out="$(asdf install "$plugin" latest 2>&1)" || {
            log warn "Failed to upgrade $plugin: \n$install_out"
            continue
        }
        
        echo "$install_out"
        
        # Set to latest only if it actually installed a new version
        if ! echo "$install_out" | grep -qi "is already installed"; then
            echo -e "\nUpdating global $plugin to latest..."
            # Note: standard asdf commands are `asdf global` or `asdf set --home` depending on your version.
            # Kept `set -u` assuming it is a specific alias you use.
            asdf set -u "$plugin" latest || log warn "Failed to set -u $plugin to latest"
        fi
    done

    echo -e "\nDone.\n"
}

function asdf_add_plugins {
    local tool_versions="$1"

    local -r log_ctx="asdf_add_plugins"
    if [[ -z "$tool_versions" ]]; then
        tool_versions="$(file_find_in_parent_folders ".tool-versions")" || {
            log error "$log_ctx: .tool-versions not found"
            return 1
        }
        log info "$log_ctx: using $tool_versions"
    fi

    if ! file_exists "$tool_versions"; then
        log error "$log_ctx: $tool_versions does not exist"
        return 1
    fi

    for plugin in $(grep -v "#" "$tool_versions" | awk '{print $1}'); do
        log info "$log_ctx: adding $plugin"
        asdf plugin add "$plugin"
    done
}

function asdf_update_tool {
    local plugin="$1"
    local version="${2:-latest}"

    local -r log_ctx="asdf_update_tool"
    if [[ -z "$plugin" ]]; then
        log error "$log_ctx: plugin name is required"
        return 1
    fi

    log info "$log_ctx: updating $plugin to $version"
    local install_out
    if ! install_out="$(asdf install "$plugin" "$version" 2>&1)"; then
        log error "$log_ctx: failed to install $plugin $version: $install_out"
        return 1
    fi
    
    log info "$log_ctx: setting global $plugin to $version"
    if ! asdf set -u "$plugin" "$version"; then
        log error "$log_ctx: failed to set global $plugin to $version"
        return 1
    fi
    log info "$log_ctx: $plugin updated to $version and set globally"
}

function asdf_purge {
  local plugin=$1

  # Ensure a plugin name was provided
  if [ -z "$plugin" ]; then
    echo "Usage: asdf_purge <plugin-name>"
    return 1
  fi

  # Verify the plugin is actually installed
  if ! asdf plugin list | grep -q "^${plugin}$"; then
    echo "Error: Plugin '$plugin' is not installed."
    return 1
  fi

  echo "Finding installed versions for '$plugin'..."
  
  # Get versions, stripping the ' * ' indicator for the active version
  local versions
  versions=$(asdf list "$plugin" 2>/dev/null | sed 's/^[ *]*//;s/[ *]*$//')

  # Uninstall each version if any exist
  if [[ "$versions" != *"No versions installed"* ]] && [ -n "$versions" ]; then
    while IFS= read -r version; do
      if [ -n "$version" ]; then
        echo "Uninstalling $plugin $version..."
        asdf uninstall "$plugin" "$version"
      fi
    done <<< "$versions"
  else
    echo "No installed versions found to remove."
  fi

  echo "Removing plugin wrapper for '$plugin'..."
  asdf plugin remove "$plugin"
  
  echo "✅ Done! '$plugin' has been completely purged."
}

# List (and optionally uninstall) installed asdf versions that no .tool-versions pins.
# Pins are read from ~/.tool-versions, ~/.dotfiles and $ASDF_PRUNE_ROOTS (colon-separated, default: ~/dev).
# Dry-run unless --apply. Note: uninstalling golang also removes that version's GOPATH packages.
function asdf_prune {
    local apply=false
    local keep="${ASDF_PRUNE_KEEP:-2}"
    local plugins=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --apply)
                apply=true
                shift
                ;;
            --keep)
                keep="$2"
                shift 2
                ;;
            -h | --help)
                cat <<USAGE

Usage: asdf_prune [--keep N] [--apply] [plugin...]

List installed versions not pinned by any .tool-versions file, largest first.
Never pruned: any version pinned in a .tool-versions file, plus the newest N versions
of each tool (default: 2, or \$ASDF_PRUNE_KEEP).
Roots searched recursively: ~/.tool-versions, ~/.dotfiles, \$ASDF_PRUNE_ROOTS (colon-separated, default: ~/dev).
Plugins pinned to "latest" are skipped. Dry-run unless --apply.

USAGE
                return 0
                ;;
            *)
                plugins+=("$1")
                shift
                ;;
        esac
    done

    local data="${ASDF_DATA_DIR:-$HOME/.asdf}"
    # Portable across bash and zsh: no mapfile, read -a, 0-indexed arrays or implicit word splitting
    local roots=("$HOME/.dotfiles")
    local root
    while IFS= read -r root; do
        [[ -n "$root" ]] && roots+=("$root")
    done < <(printf '%s\n' "${ASDF_PRUNE_ROOTS:-$HOME/dev}" | tr ':' '\n')

    local -A pinned
    local file tool vers v key nfiles=0
    while IFS= read -r file; do
        nfiles=$((nfiles + 1))
        while read -r tool vers; do
            [[ -z "$tool" ]] && continue
            while read -r v; do
                [[ -n "$v" ]] && { key="$tool $v"; pinned[$key]=1; }
            done < <(printf '%s\n' "$vers" | tr -s ' \t' '\n\n')
        done < <(sed 's/#.*//' "$file")
    done < <(
        [[ -f "$HOME/.tool-versions" ]] && echo "$HOME/.tool-versions"
        find "${roots[@]}" \( -name .git -o -name node_modules -o -name .terraform -o -name .terragrunt-cache \) -prune \
            -o -name .tool-versions -type f -print 2>/dev/null
    )

    echo "Scanned ${nfiles} .tool-versions files (${#pinned[@]} distinct pins). Protected from pruning: every pinned version, plus the newest ${keep} per tool."

    local rows=()
    local tooldir size
    for tooldir in "$data"/installs/*/; do
        tooldir="${tooldir%/}"
        tool="${tooldir##*/}"
        if [[ ${#plugins[@]} -gt 0 && ! " ${plugins[*]} " == *" $tool "* ]]; then continue; fi
        key="$tool latest"
        [[ -n "${pinned[$key]:-}" ]] && continue
        # Oldest-first, dropping the newest $keep versions from the candidates
        while read -r v; do
            [[ -z "$v" ]] && continue
            key="$tool $v"
            [[ -n "${pinned[$key]:-}" ]] && continue
            size="$(du -sm "$tooldir/$v" | cut -f1)"
            rows+=("$size $tool $v")
        done < <(find "$tooldir" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort -V | head -n -"$keep")
    done

    if [[ ${#rows[@]} -eq 0 ]]; then
        echo "No unpinned versions found."
        return 0
    fi

    local sorted total=0
	echo "Unpinned versions to be pruned:"
    sorted="$(printf '%s\n' "${rows[@]}" | sort -rn)"
    while read -r size tool v; do
        printf '%8s MB  %s %s\n' "$size" "$tool" "$v"
        total=$((total + size))
    done <<<"$sorted"
    printf '%8s MB  reclaimable (%d versions)\n' "$total" "${#rows[@]}"

    if [[ "$apply" != true ]]; then
        echo "Dry run. Re-run with --apply to uninstall."
        return 0
    fi

    while read -r size tool v; do
        asdf uninstall "$tool" "$v" || log warn "Failed to uninstall $tool $v"
    done <<<"$sorted"
}
