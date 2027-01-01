#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/../../.." && pwd)"
config_file="$repo_root/lazygit/config.yml"
ignore_file="$repo_root/ignore"
test_root="$(mktemp -d)"
trap 'rm -rf -- "$test_root"' EXIT

assert_contains() {
    local file="$1"
    local expected="$2"

    if ! grep -Fqx -- "$expected" "$file"; then
        printf 'Expected line not found in %s: %s\n' "$file" "$expected" >&2
        return 1
    fi
}

assert_contains "$config_file" '  defaultPath: ".worktrees"'
assert_contains "$ignore_file" '.worktrees/'
assert_contains "$ignore_file" '.native-worktrees/'
assert_contains "$ignore_file" '*.swp'
assert_contains "$config_file" '    command: "lg-gemini-commit"'
assert_contains "$config_file" '    command: "lg-gemini-pr"'

git -C "$test_root" init -q test-repo
test_repo="$test_root/test-repo"

for ignored_path in \
    '.worktrees/topic/file.txt' \
    '.native-worktrees/task/file.txt' \
    'scratch.swp'; do
    if ! git -C "$test_repo" -c "core.excludesFile=$ignore_file" check-ignore -q -- "$ignored_path"; then
        printf 'Expected path to be globally ignored: %s\n' "$ignored_path" >&2
        exit 1
    fi
done

if git -C "$test_repo" -c "core.excludesFile=$ignore_file" check-ignore -q -- 'src/keep.txt'; then
    printf 'Unexpectedly ignored ordinary source path\n' >&2
    exit 1
fi

printf 'Configuration and global ignore checks passed.\n'

if command -v lazygit >/dev/null 2>&1; then
    version_output="$(lazygit --version)"
    printf '%s\n' "$version_output"
    installed_version="$(sed -n 's/.*build source=[^,]*, version=\([^,]*\),.*/\1/p' <<< "$version_output")"
    if [[ "$installed_version" =~ ^([0-9]+)\.([0-9]+)\. ]]; then
        major_version="${BASH_REMATCH[1]}"
        minor_version="${BASH_REMATCH[2]}"
        if (( major_version > 0 || minor_version >= 69 )); then
            if command -v script >/dev/null 2>&1 \
                && script --version >/dev/null 2>&1 \
                && command -v timeout >/dev/null 2>&1; then
                mkdir -p "$test_root/home" "$test_root/xdg"
                set +e
                HOME="$test_root/home" \
                    XDG_CONFIG_HOME="$test_root/xdg" \
                    LG_CONFIG_FILE="$config_file" \
                    timeout 5s script -q -c lazygit /dev/null > "$test_root/lazygit-startup.log" 2>&1
                startup_status=$?
                set -e
                if [[ "$startup_status" -ne 124 ]]; then
                    cat "$test_root/lazygit-startup.log" >&2
                    printf 'Lazygit config did not remain open in the isolated TTY (status %s).\n' "$startup_status" >&2
                    exit 1
                fi
                printf 'Lazygit v0.69.0+ loaded config.yml in an isolated TTY.\n'
            else
                printf 'PTY validation skipped: script and timeout are required.\n'
            fi
        else
            printf 'Installed Lazygit %s is below v0.69.0; update Lazygit before relying on worktree.defaultPath.\n' "$installed_version"
        fi
    else
        printf 'Could not parse installed Lazygit version; config runtime validation skipped.\n'
    fi
else
    printf 'Lazygit is not installed; install v0.69.0+ before relying on worktree.defaultPath.\n'
fi
