#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/../../.." && pwd)"
config_file="$repo_root/lazygit/config.yml"
config_snippet_file="$repo_root/lazygit/examples/lazygit-config-snippet.yml"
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
assert_contains "$config_snippet_file" '  defaultPath: ".worktrees"'
assert_contains "$ignore_file" '.worktrees/'
assert_contains "$ignore_file" '.native-worktrees/'
assert_contains "$ignore_file" '*.swp'
assert_contains "$config_file" '    command: "lg-gemini-commit"'
assert_contains "$config_file" '    command: "lg-gemini-pr"'
if ! grep -Fq -- 'v0.65.1' "$repo_root/README.md"; then
    printf 'Expected README to document the v0.65.1 source evidence.\n' >&2
    exit 1
fi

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
    if [[ "$installed_version" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+) ]]; then
        major_version="${BASH_REMATCH[1]}"
        minor_version="${BASH_REMATCH[2]}"
        patch_version="${BASH_REMATCH[3]}"
        if (( major_version > 0 || minor_version > 65 || (minor_version == 65 && patch_version >= 1) )); then
            if command -v script >/dev/null 2>&1 \
                && script --version >/dev/null 2>&1 \
                && command -v timeout >/dev/null 2>&1; then
                mkdir -p "$test_root/home" "$test_root/xdg"
                # shellcheck disable=SC2016 # The child shell expands LG_TEST_REPO.
                startup_command='cd "$LG_TEST_REPO" && lazygit'
                set +e
                HOME="$test_root/home" \
                    XDG_CONFIG_HOME="$test_root/xdg" \
                    LG_CONFIG_FILE="$config_file" \
                    LG_TEST_REPO="$test_repo" \
                    timeout 5s script -q -c "$startup_command" /dev/null > "$test_root/lazygit-startup.log" 2>&1
                startup_status=$?
                set -e
                if [[ "$startup_status" -ne 124 ]]; then
                    cat "$test_root/lazygit-startup.log" >&2
                    printf 'Isolated Lazygit startup probe exited before timeout (status %s); config acceptance is unverified.\n' "$startup_status" >&2
                    exit 1
                fi
                printf 'Lazygit startup stayed active in the synthetic repo; config acceptance is UNVERIFIED (timeout only).\n'
            else
                printf 'NOT_RUN: isolated PTY startup probe requires script and timeout.\n'
            fi
        else
            printf 'NOT_RUN: installed Lazygit %s is below v0.65.1, the oldest version verified here to expose worktree.defaultPath.\n' "$installed_version"
        fi
        else
            printf 'NOT_RUN: could not parse installed Lazygit version; config runtime validation skipped.\n'
        fi
else
    printf 'NOT_RUN: Lazygit is not installed; v0.65.1 is the oldest version verified here to expose worktree.defaultPath.\n'
fi
