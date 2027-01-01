#!/usr/bin/env bash
set -euo pipefail

unset LAZYGIT_NEW_DIR_FILE

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
function_file="$repo_root/lazygit/_shell/lazygit-worktree.zsh"
test_root="$(mktemp -d)"
trap 'rm -rf -- "$test_root"' EXIT

mock_bin="$test_root/bin"
mkdir -p "$mock_bin"
cat > "$mock_bin/lazygit" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$LAZYGIT_NEW_DIR_FILE" >> "$LG_TEST_RECORD_FILE"

case "${LG_TEST_MODE:-write}" in
    write)
        printf '%s\n' "$LG_TEST_DEST" > "$LAZYGIT_NEW_DIR_FILE"
        ;;
    empty)
        : > "$LAZYGIT_NEW_DIR_FILE"
        ;;
    no-write)
        ;;
    invalid)
        printf '%s\n' "$LG_TEST_DEST" > "$LAZYGIT_NEW_DIR_FILE"
        ;;
    *)
        printf 'Unknown test mode: %s\n' "$LG_TEST_MODE" >&2
        exit 90
        ;;
esac

printf '%s\n' "$*" > "$LG_TEST_ARGS_FILE"
exit "${LG_TEST_EXIT_CODE:-0}"
MOCK
chmod +x "$mock_bin/lazygit"

test_parent="$test_root/parent"
normal_dest="$test_root/normal destination"
mkdir -p "$test_parent" "$normal_dest"
record_file="$test_root/recorded-files"
args_file="$test_root/arguments"
export PATH="$mock_bin:$PATH"
export LG_TEST_RECORD_FILE="$record_file"
export LG_TEST_ARGS_FILE="$args_file"
export LG_TEST_MODE=write
export LG_TEST_DEST="$normal_dest"
export LG_TEST_EXIT_CODE=0

cd -- "$test_parent"
shopt -s expand_aliases
alias lg='printf "old alias\n"'
# shellcheck source=lazygit/_shell/lazygit-worktree.zsh
source "$function_file"
if alias lg >/dev/null 2>&1; then
    printf 'The lg alias was not removed when the function was sourced.\n' >&2
    exit 1
fi

lg --log-level debug
if [[ "$PWD" != "$normal_dest" ]]; then
    printf 'Expected lg to change directory to %s, got %s\n' "$normal_dest" "$PWD" >&2
    exit 1
fi
if [[ "$(cat "$args_file")" != '--log-level debug' ]]; then
    printf 'Expected lg to forward its arguments to Lazygit.\n' >&2
    exit 1
fi

last_temp_file="$(tail -n 1 "$record_file")"
if [[ -e "$last_temp_file" ]]; then
    printf 'Expected the Lazygit directory file to be removed: %s\n' "$last_temp_file" >&2
    exit 1
fi
if [[ -n "${LAZYGIT_NEW_DIR_FILE+x}" ]]; then
    printf 'Expected LAZYGIT_NEW_DIR_FILE to remain scoped to the child process.\n' >&2
    exit 1
fi

relative_tmpdir='relative tmp'
mkdir -p "$test_parent/$relative_tmpdir"
cd -- "$test_parent"
export TMPDIR="$relative_tmpdir"
export LG_TEST_MODE=write
LG_TEST_DEST="$normal_dest"
LG_TEST_EXIT_CODE=0
lg
relative_temp_file="$(tail -n 1 "$record_file")"
cd -- "$test_parent"
if [[ -e "$relative_temp_file" ]]; then
    printf 'Expected relative TMPDIR temporary file to be removed after changing CWD: %s\n' "$relative_temp_file" >&2
    exit 1
fi
unset TMPDIR

cd -- "$test_parent"
LG_TEST_MODE=no-write
lg
if [[ "$PWD" != "$test_parent" ]]; then
    printf 'Expected CWD to remain unchanged when Lazygit writes no destination.\n' >&2
    exit 1
fi

LG_TEST_MODE=empty
lg
if [[ "$PWD" != "$test_parent" ]]; then
    printf 'Expected CWD to remain unchanged when Lazygit writes an empty destination.\n' >&2
    exit 1
fi

LG_TEST_MODE=invalid
LG_TEST_DEST="$test_root/missing destination"
lg
if [[ "$PWD" != "$test_parent" ]]; then
    printf 'Expected CWD to remain unchanged when the destination is not a directory.\n' >&2
    exit 1
fi

export LG_TEST_MODE=write
LG_TEST_DEST="$normal_dest"
LG_TEST_EXIT_CODE=17
cd -- "$test_parent"
set +e
lg
command_status=$?
set -e
if [[ "$command_status" -ne 17 || "$PWD" != "$test_parent" ]]; then
    printf 'Expected CWD to remain unchanged and original status 17; got status %s and CWD %s\n' "$command_status" "$PWD" >&2
    exit 1
fi
nonzero_temp_file="$(tail -n 1 "$record_file")"
if [[ -e "$nonzero_temp_file" ]]; then
    printf 'Expected the Lazygit directory file to be removed after nonzero exit: %s\n' "$nonzero_temp_file" >&2
    exit 1
fi

LG_TEST_EXIT_CODE=0
concurrent_one="$test_root/concurrent one"
concurrent_two="$test_root/concurrent two"
mkdir -p "$concurrent_one" "$concurrent_two"
one_result="$test_root/result one"
two_result="$test_root/result two"
(
    LG_TEST_DEST="$concurrent_one" LG_TEST_EXIT_CODE=0 \
        bash -c 'source "$1"; lg; printf "%s\n" "$PWD"' _ "$function_file" > "$one_result"
) &
pid_one=$!
(
    LG_TEST_DEST="$concurrent_two" LG_TEST_EXIT_CODE=0 \
        bash -c 'source "$1"; lg; printf "%s\n" "$PWD"' _ "$function_file" > "$two_result"
) &
pid_two=$!
wait "$pid_one"
wait "$pid_two"
if [[ "$(cat "$one_result")" != "$concurrent_one" || "$(cat "$two_result")" != "$concurrent_two" ]]; then
    printf 'Concurrent lg sessions did not keep their destinations isolated.\n' >&2
    exit 1
fi

printf 'lg function checks passed.\n'
