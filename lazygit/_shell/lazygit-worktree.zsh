# shellcheck shell=bash
# Source this file to make `lg` return to Lazygit's selected directory.
unalias lg 2>/dev/null || true

lg() {
    local LAZYGIT_NEW_DIR_FILE
    local lg_tmp_dir
    local lg_status
    local lg_destination

    lg_tmp_dir="${TMPDIR:-/tmp}"
    case "$lg_tmp_dir" in
        /*) ;;
        *) lg_tmp_dir="$PWD/$lg_tmp_dir" ;;
    esac

    LAZYGIT_NEW_DIR_FILE="$(command mktemp "$lg_tmp_dir/lazygit-new-dir.XXXXXX")" || return $?
    export LAZYGIT_NEW_DIR_FILE

    if command lazygit "$@"; then
        lg_status=0
    else
        lg_status=$?
    fi

    if [[ "$lg_status" -eq 0 && -s "$LAZYGIT_NEW_DIR_FILE" ]]; then
        if IFS= read -r lg_destination < "$LAZYGIT_NEW_DIR_FILE" || [[ -n "$lg_destination" ]]; then
            if [[ -n "$lg_destination" && -d "$lg_destination" ]]; then
                cd -- "$lg_destination" || true
            fi
        fi
    fi

    command rm -f -- "$LAZYGIT_NEW_DIR_FILE" || true
    return "$lg_status"
}
