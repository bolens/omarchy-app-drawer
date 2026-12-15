#!/usr/bin/env bash
set -euo pipefail

plugin_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$plugin_dir"
portable=false
if [[ ${1:-} == --portable ]]; then portable=true; shift; fi
[[ $# -eq 0 ]] || { printf 'Usage: tests/run_all.sh [--portable]\n' >&2; exit 2; }
quickshell_bin=${QUICKSHELL_BIN:-$(command -v quickshell || command -v qs || true)}

# The full gate lints and runs against the pinned, prepared Omarchy imports
# (OMARCHY_SHELL_ROOT, set by woodpecker-plugin.sh and with-qml-imports.sh).
# Omarchy exports OMARCHY_PATH in every desktop session, so it never selects
# the host shell here. Without prepared imports, run the identical CI gate in
# its isolated container: an owned headless compositor, never the host desktop.
shell_root=${OMARCHY_SHELL_ROOT:-}
if [[ $portable == false && -z $shell_root && ( ${OMABAR_QML_TESTS:-never} == always || ${OMABAR_LIVE_TESTS:-never} == always ) ]]; then
  # The container never sees the host display, so session and live runs cannot
  # be delegated; refuse instead of silently dropping the explicit request.
  # shellcheck disable=SC2016 # the command is printed literally for the user
  printf 'Session/live App Drawer tests need prepared imports: %s\n' \
    'bash scripts/with-qml-imports.sh "$OMARCHY_PATH/shell" npm test' >&2
  exit 2
fi
if [[ $portable == false && -z $shell_root ]]; then
  printf 'No prepared Omarchy imports; running the full gate headless (scripts/test-headless).\n'
  exec bash "$plugin_dir/scripts/test-headless" plugin
fi

persistent_shell_inventory() {
  [[ -n $quickshell_bin ]] || return 0
  "$quickshell_bin" list --all 2>/dev/null | awk '
    /^Process ID:/ { pid=$3 }
    /^Config path:/ {
      sub(/^[[:space:]]+/, "")
      path=$0
      sub(/^Config path: /, "", path)
      if (index(path, "/tmp/") != 1) {
        print "Process ID: " pid
        print "Config path: " path
      }
    }
  ' | sort
}

for test_file in tests/*.test.js; do
  node "$test_file"
done
python3 -m unittest discover -s tests -p 'test_*.py'
if [[ $portable == true ]]; then
  printf 'Portable validation passed; Qt, plugin archive, QML runtime, live IPC, and stress checks require the full host gate.\n'
  exit 0
fi
qmllint_bin=${QMLLINT:-/usr/lib/qt6/bin/qmllint}
qml_import_args=(-I "$shell_root")
if [[ -n ${QML_TOOLING_IMPORT_ROOT:-} ]]; then
  qml_import_args=(--bare -I "$QML_TOOLING_IMPORT_ROOT" -I "$shell_root" -I . -I /usr/lib/qt6/qml)
fi
[[ -x "$qmllint_bin" ]] || { printf 'Qt 6 qmllint not found: %s\n' "$qmllint_bin" >&2; exit 1; }
"$qmllint_bin" "${qml_import_args[@]}" -i "$plugin_dir/qmldir" \
  -i "$shell_root/Commons/qmldir" -i "$shell_root/Ui/qmldir" \
  Button.qml WidgetButton.qml PlainTextToggle.qml BarWidget.qml DrawerSettings.qml DrawerAppearanceSettings.qml Service.qml Bar.qml tests/qml/RuntimePaletteContractTest.qml
python3 "$plugin_dir/scripts/check-qml-lint-controls.py" --qmllint "$qmllint_bin" \
  --shell-root "$shell_root" --policy "$plugin_dir/.qmllint.ini"
if [[ ${OMARCHY_SKIP_VALIDATE:-0} != 1 ]]; then
  validation_dir=$(mktemp -d)
  trap 'rm -rf -- "$validation_dir"' EXIT
  git archive HEAD | tar -x -C "$validation_dir"
  # Compatibility runs use the selected Omarchy revision's own validator.
  if [[ -n ${OMARCHY_PLUGIN_VALIDATE:-} ]]; then "$OMARCHY_PLUGIN_VALIDATE" "$validation_dir"
  else omarchy plugin validate "$validation_dir"
  fi
  rm -rf -- "$validation_dir"
  trap - EXIT
fi

# Session harnesses are opt-in only: they attach to the current Wayland session
# and are visible there. The owned headless runtime suite is the default gate.
qml_mode=${OMABAR_QML_TESTS:-never}
live_mode=${OMABAR_LIVE_TESTS:-never}
for mode in "$qml_mode" "$live_mode"; do
  case "$mode" in always|never|auto) ;; *) printf 'OMABAR_QML_TESTS and OMABAR_LIVE_TESTS must be always or never.\n' >&2; exit 2 ;; esac
done
if [[ $qml_mode == always ]]; then
  printf 'Running session QML harnesses on the current Wayland display (OMABAR_QML_TESTS=always).\n'
  [[ -w "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/quickshell" ]] || {
    printf 'Quickshell runtime directory is not writable.\n' >&2; exit 2;
  }
  shell_inventory_before=$(persistent_shell_inventory)
  tests/run_qml_runtime.sh
  shell_inventory_after=$(persistent_shell_inventory)
  if [[ $shell_inventory_after != "$shell_inventory_before" ]]; then
    printf 'Persistent Quickshell inventory changed across isolated QML tests.\nBefore:\n%s\nAfter:\n%s\n' \
      "$shell_inventory_before" "$shell_inventory_after" >&2
    exit 1
  fi
else
  printf 'Session QML harnesses skipped; the owned headless runtime runs in scripts/test-headless.\n'
fi

if [[ $live_mode == always ]]; then
  scripts/verify-live
else
  printf 'Live App Drawer tests skipped (set OMABAR_LIVE_TESTS=always to drive the running shell).\n'
fi

if [[ ${OMABAR_STRESS_TESTS:-never} == always ]]; then tests/verify-stress; fi
