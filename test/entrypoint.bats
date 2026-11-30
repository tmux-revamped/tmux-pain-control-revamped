#!/usr/bin/env bats

# shellcheck source=test/tmux_helpers.bash
source "${BATS_TEST_DIRNAME:-.}/tmux_helpers.bash"

setup() {
  ROOT="$(cd "${BATS_TEST_DIRNAME}/.." && pwd)"
  setup_tmux_server
}

teardown() {
  teardown_tmux_server
}

load_plugin() {
  local quoted
  quoted=$(printf '%s' "$1" | sed "s/'/'\\\\''/g")
  tmux run-shell "'${quoted}/pain-control-revamped.tmux'"
}

key_binding() {
  local table
  table=$(tmux list-keys -T "$1")
  awk -v key="$2" '{ for (i = 1; i < NF; i++) { if ($i == "-T") { if ($(i + 2) == key) { print } break } } }' <<<"${table}"
}

@test "entrypoint - loading binds the pane keys with their notes" {
  # Arrange
  local key='|'

  # Act
  load_plugin "${ROOT}"

  # Assert
  run key_binding prefix "${key}"
  [[ "${output}" == *'split-window -h -c "#{pane_current_path}"'* ]]
  run tmux list-keys -N -T prefix
  [[ "${output}" == *"Split right"* ]]
}

@test "entrypoint - a disabled key keeps the binding tmux had" {
  # Arrange
  set_option @pain_control_revamped_disabled_keys '%'

  # Act
  load_plugin "${ROOT}"

  # Assert
  run key_binding prefix '\\%'
  [[ "${output}" == *"split-window -h"* ]]
  [[ "${output}" != *"pane_current_path"* ]]
}

@test "entrypoint - vim navigation binds the root chords" {
  # Arrange
  set_option @pain_control_revamped_vim_navigation on

  # Act
  load_plugin "${ROOT}"

  # Assert
  run key_binding root C-h
  [[ "${output}" == *"if-shell"*"send-keys C-h"*"select-pane -L"* ]]
}

@test "entrypoint - a checkout path with a space, a hash and a quote still loads" {
  # Arrange
  local copy="${BATS_TEST_TMPDIR:?}/it's #1 dir"
  mkdir -p "${copy}"
  cp -Rf "${ROOT}/bin" "${ROOT}/lib" "${ROOT}/pain-control-revamped.tmux" "${copy}/"

  # Act
  load_plugin "${copy}"

  # Assert
  run key_binding prefix '|'
  [[ "${output}" == *"pane_current_path"* ]]
}

@test "entrypoint - git tracks the entry point and the tool as executable" {
  # Arrange
  local entry=pain-control-revamped.tmux tool=bin/pain-control-revamped

  # Act
  run git -C "${ROOT}" ls-files --stage -- "${entry}" "${tool}"

  # Assert
  [[ "${lines[0]}" == 100755\ * ]]
  [[ "${lines[1]}" == 100755\ * ]]
}

@test "entrypoint - a value of several lines in every option the loader reads keeps apply working" {
  # Arrange
  local loaded loaded_names several=$'/ 8%\n/System/Volumes/VM 3%\n/x 1%'
  loaded_names=$(sh -c '. "$1/lib/state.sh" && printf "%s\n" "${PAIN_CONTROL_REVAMPED_SETTINGS}" | cut -f 1' sh "${ROOT}")
  while IFS= read -r loaded; do
    case "${loaded}" in
    '' | *key* | render | focus_size | resize) continue ;;
    *) tmux set-option -g "@pain_control_revamped_${loaded}" "${several}" ;;
    esac
  done <<<"${loaded_names}"

  # Act
  tmux run-shell "'${ROOT}/pain-control-revamped.tmux' >'${BATS_TEST_TMPDIR:?}/apply.out' 2>&1; echo \$? >'${BATS_TEST_TMPDIR}/apply.code'"

  # Assert
  run cat "${BATS_TEST_TMPDIR}/apply.code" "${BATS_TEST_TMPDIR}/apply.out"
  [[ "${output}" == "0" ]]
}

@test "entrypoint - a plan argument of several lines prints on one line and reaches tmux whole" {
  # Arrange
  local -a shell
  read -r -a shell <<<"${REVAMPED_TEST_SHELL:-sh}"
  local value=$'one\n"two" \\n' script="REVAMPED_LIB=\$1/lib; . \"\${REVAMPED_LIB}/pain.sh\"; PAIN_CONTROL_REVAMPED_PLAN=; pain_control_revamped_emit set-option -g @several \"\$2\"; pain_control_revamped_lines; pain_control_revamped_json; pain_control_revamped_apply_each"

  # Act
  TMUX="${TMUX_SOCKET},1,0" run "${shell[@]}" -c "${script}" sh "${ROOT}" "${value}"

  # Assert
  [[ "${lines[0]}" == 'set-option -g @several one\n"two" \\n' ]]
  [[ "${lines[1]}" == '{"bindings":[["set-option","-g","@several","one\n\"two\" \\n"]]}' ]]
  run tmux -u show-option -gqv @several
  [[ "${output}" == "${value}" ]]
}
