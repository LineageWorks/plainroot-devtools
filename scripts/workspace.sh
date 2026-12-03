#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
API_ROOT="${PLAINROOT_DEVTOOLS_API_ROOT:-$ROOT_DIR/../plainroot-api}"
CONSUMERS_ROOT="${PLAINROOT_DEVTOOLS_CONSUMERS_ROOT:-$ROOT_DIR/../plainroot-desktop-consumers}"
DESKTOP_ROOT="${PLAINROOT_DEVTOOLS_DESKTOP_ROOT:-$ROOT_DIR/../plainroot-desktop}"
API_BUILD_ROOT="${PLAINROOT_DEVTOOLS_API_BUILD_ROOT:-$API_ROOT/build}"
CONSUMERS_BUILD_ROOT="${PLAINROOT_DEVTOOLS_CONSUMERS_BUILD_ROOT:-$CONSUMERS_ROOT/build}"
DESKTOP_BUILD_ROOT="${PLAINROOT_DEVTOOLS_DESKTOP_BUILD_ROOT:-$DESKTOP_ROOT/build}"
BUILD_ROOT="${PLAINROOT_DEVTOOLS_BUILD_ROOT:-$ROOT_DIR/build}"
STAGE_ROOT="${PLAINROOT_DEVTOOLS_STAGE_ROOT:-$ROOT_DIR/.stage}"
PREFIX="${PLAINROOT_PREFIX:-/usr}"
BUILD_TYPE="${PLAINROOT_BUILD_TYPE:-debugoptimized}"
JOBS="${PLAINROOT_BUILD_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || printf '2')}"
PROJECTS=(plainroot-ide plainroot-modeler plainroot-designer)

usage() {
  printf 'Usage: %s {configure|build|build-if-needed|build-project PROJECT|test|test-project PROJECT|check-auth-migration|stage|run PROJECT CALLER_DIR [ARG...] }\n' "${0##*/}"
}

if (($# < 1)); then usage >&2; exit 2; fi
ACTION=$1
shift
case "$ACTION" in
  configure|build|build-if-needed|test|check-auth-migration|stage) (($# == 0)) || { usage >&2; exit 2; } ;;
  build-project|test-project) (($# >= 1)) || { usage >&2; exit 2; } ;;
  run) (($# >= 2)) || { usage >&2; exit 2; } ;;
  *) usage >&2; exit 2 ;;
esac

source "$ROOT_DIR/scripts/shared-scripts.sh"
meson_lib="$(plainroot_shared_script "$ROOT_DIR" lib/meson.sh)"
locale_runner="$(plainroot_shared_script "$ROOT_DIR" bin/run-localized)"
source "$meson_lib"

for variable in API_ROOT CONSUMERS_ROOT DESKTOP_ROOT API_BUILD_ROOT CONSUMERS_BUILD_ROOT DESKTOP_BUILD_ROOT BUILD_ROOT STAGE_ROOT; do
  if [[ "${!variable}" != /* ]]; then printf -v "$variable" '%s/%s' "$ROOT_DIR" "${!variable}"; fi
  printf -v "$variable" '%s' "$(realpath -m -- "${!variable}")"
done
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { printf 'error: PLAINROOT_BUILD_JOBS must be a positive integer\n' >&2; exit 2; }
[[ "${PLAINROOT_REBUILD:-1}" == 0 || "${PLAINROOT_REBUILD:-1}" == 1 ]] || { printf 'error: PLAINROOT_REBUILD must be 0 or 1\n' >&2; exit 2; }
[[ -f "$API_ROOT/plainroot-core/meson.build" ]] || { printf 'error: plainroot-api checkout missing: %s\n' "$API_ROOT" >&2; exit 1; }
[[ -f "$CONSUMERS_ROOT/plainroot-editor/meson.build" ]] || { printf 'error: plainroot-desktop-consumers checkout missing: %s\n' "$CONSUMERS_ROOT" >&2; exit 1; }

workspace_dependency_project() {
  case "$1" in
    plainroot-source) printf '%s\n' plainroot-core ;;
    plainroot-toolkit-lua|plainroot-toolkit-graph-view) printf '%s\n' plainroot-toolkit ;;
    plainroot-editor-document) printf '%s\n' plainroot-editor ;;
    *) printf '%s\n' "$1" ;;
  esac
}

workspace_dependency_root() {
  case "$1" in
    plainroot-editor-document) printf '%s\n' "$CONSUMERS_BUILD_ROOT" ;;
    *) printf '%s\n' "$API_BUILD_ROOT" ;;
  esac
}

pkgconfig_path() {
  local directory
  local -a directories=()
  for directory in "$API_BUILD_ROOT"/plainroot-*/meson-uninstalled; do
    [[ -d "$directory" ]] && directories+=("$directory")
  done
  [[ ! -d "$CONSUMERS_BUILD_ROOT/plainroot-editor/meson-uninstalled" ]] || \
    directories+=("$CONSUMERS_BUILD_ROOT/plainroot-editor/meson-uninstalled")
  for directory in "$BUILD_ROOT"/plainroot-*/meson-uninstalled; do
    [[ -d "$directory" ]] && directories+=("$directory")
  done
  local IFS=:
  printf '%s' "${directories[*]}"
}

library_path() {
  local directory
  local -a directories=()
  for directory in "$API_BUILD_ROOT"/plainroot-* "$CONSUMERS_BUILD_ROOT"/plainroot-* "$BUILD_ROOT"/plainroot-*; do
    [[ -f "$directory/meson-private/coredata.dat" ]] && directories+=("$directory")
  done
  local IFS=:
  printf '%s' "${directories[*]}"
}

LOCAL_PKGCONFIG_PATH="$(pkgconfig_path)"
[[ -n "$LOCAL_PKGCONFIG_PATH" ]] || { printf 'error: build plainroot-api first: %s\n' "$API_BUILD_ROOT" >&2; exit 1; }
export PKG_CONFIG_PATH="$LOCAL_PKGCONFIG_PATH${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
MESON_ARGS=(--prefix "$PREFIX" --buildtype "$BUILD_TYPE" --pkg-config-path "$PKG_CONFIG_PATH")

validate_project() {
  local project=$1 source_dir="$ROOT_DIR/$1" dependency dep_project dep_root package_file expected_prefix resolved_prefix
  local -a dependencies=()
  [[ " ${PROJECTS[*]} " == *" $project "* ]] || { printf 'error: unknown Devtools project: %s\n' "$project" >&2; exit 2; }
  [[ -f "$source_dir/meson.build" ]] || { printf 'error: project checkout missing: %s\n' "$source_dir" >&2; exit 1; }
  mapfile -t dependencies < <(sed -nE "s/.*dependency\(['\"](plainroot-[[:alnum:]-]+)['\"].*/\1/p" "$source_dir/meson.build" | sort -u)
  for dependency in "${dependencies[@]}"; do
    dep_project="$(workspace_dependency_project "$dependency")"
    dep_root="$(workspace_dependency_root "$dependency")"
    package_file="$dep_root/$dep_project/meson-uninstalled/$dependency-uninstalled.pc"
    [[ -f "$package_file" ]] || {
      printf 'error: %s needs %s; build its owner first (missing %s)\n' "$project" "$dependency" "$package_file" >&2
      exit 1
    }
    expected_prefix="$(cd -- "$dep_root/$dep_project" && pwd -P)"
    resolved_prefix="$(PKG_CONFIG_PATH="$LOCAL_PKGCONFIG_PATH" pkg-config --variable=prefix "$dependency")"
    resolved_prefix="$(realpath -m -- "$resolved_prefix")"
    if [[ "$resolved_prefix" != "$expected_prefix" ]]; then
      printf 'error: %s resolves %s from stale or foreign build metadata: %s (expected %s)\n' \
        "$project" "$dependency" "$resolved_prefix" "$expected_prefix" >&2
      printf 'Refresh the owning workspace build before building Devtools.\n' >&2
      exit 1
    fi
  done
  printf '%s\n' "${dependencies[*]}"
}

configure_project() {
  local project=$1 build_dir source_dir
  validate_project "$project" >/dev/null
  source_dir="$ROOT_DIR/$project"
  build_dir="$BUILD_ROOT/$project"
  printf '\n==> Configure %s against API/Consumers build trees\n' "$project"
  plainroot_meson_configure "$source_dir" "$build_dir" "${MESON_ARGS[@]}"
}

configure_all() { local project; for project in "${PROJECTS[@]}"; do configure_project "$project"; done; }
verify_project_dependencies() {
  local project=$1 dependency dependency_info dep_project dep_root expected_build_dir
  local -a dependencies=()
  mapfile -t dependencies < <(sed -nE "s/.*dependency\(['\"](plainroot-[[:alnum:]-]+)['\"].*/\1/p" "$ROOT_DIR/$project/meson.build" | sort -u)
  ((${#dependencies[@]})) || return 0
  dependency_info="$(meson introspect --dependencies "$BUILD_ROOT/$project")"
  for dependency in "${dependencies[@]}"; do
    dep_project="$(workspace_dependency_project "$dependency")"
    dep_root="$(workspace_dependency_root "$dependency")"
    expected_build_dir="$(cd -- "$dep_root/$dep_project" && pwd -P)"
    grep -Fq "$expected_build_dir/" <<<"$dependency_info" || {
      printf 'error: %s did not resolve %s from %s\n' "$project" "$dependency" "$expected_build_dir" >&2
      exit 1
    }
  done
}
build_project() { local project=$1; configure_project "$project"; meson compile -C "$BUILD_ROOT/$project" -j "$JOBS"; verify_project_dependencies "$project"; }
build_all() { local project; printf 'Devtools root: %s\nAPI build tree: %s\nConsumers build tree: %s\nBuild tree: %s\n' "$ROOT_DIR" "$API_BUILD_ROOT" "$CONSUMERS_BUILD_ROOT" "$BUILD_ROOT"; for project in "${PROJECTS[@]}"; do build_project "$project"; done; }
prepare_build() {
  local project
  if [[ "${PLAINROOT_REBUILD:-1}" == 1 ]]; then build_all; return; fi
  for project in "${PROJECTS[@]}"; do
    if ! plainroot_meson_ninja_tree_ready "$BUILD_ROOT/$project"; then
      printf '==> Devtools build is incomplete: %s needs Meson setup\n' "$project"
      build_all
      return
    fi
  done
  printf '==> Reusing existing Devtools build (PLAINROOT_REBUILD=0)\n'
}
run_project() {
  local project=$1 caller_dir=$2; shift 2
  build_project "$project"
  local host_dir="$DESKTOP_BUILD_ROOT/plainroot-plugins"
  if [[ "$project" == plainroot-ide && -x "$host_dir/plainroot-pluginsd" ]]; then export PATH="$host_dir:$PATH"; fi
  local local_library_path; local_library_path="$(library_path)"
  export LD_LIBRARY_PATH="$local_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export PLAINROOT_I18N_LOCALE_DIR="${PLAINROOT_I18N_LOCALE_DIR:-$BUILD_ROOT/$project/po}"
  cd "$caller_dir"
  exec "$locale_runner" "${PLAINROOT_LOCALE:-system}" "$BUILD_ROOT/$project/po" "$BUILD_ROOT/$project/$project" "$@"
}

check_auth_migration() (
  local responses="$BUILD_ROOT/plainroot-ide/plainroot-ide-openai-test"
  local github="$BUILD_ROOT/plainroot-ide/plainroot-ide-git-review-test"
  local fixture="$API_BUILD_ROOT/plainroot-auth/libplainroot-auth-device-fixture.so"
  if [[ ! -x "$responses" || ! -x "$github" || ! -f "$fixture" ]]; then
    printf 'error: build Plainroot Auth with tests and build the Git-enabled IDE first\n' >&2
    return 1
  fi
  local sandbox
  sandbox="$(mktemp -d)"
  trap 'rm -rf -- "$sandbox"' EXIT
  env LD_LIBRARY_PATH="$(library_path)" XDG_DATA_HOME="$sandbox" XDG_DATA_DIRS="$sandbox" \
    PYTHONPATH="$API_ROOT/plainroot-auth/tests" PYTHONDONTWRITEBYTECODE=1 \
    dbus-run-session -- python3 "$ROOT_DIR/tests/auth-migration.py" "$responses" "$github" "$fixture"
)

case "$ACTION" in
  check-auth-migration) check_auth_migration ;;
  configure) configure_all ;;
  build) build_all ;;
  build-project) build_project "$1" ;;
  build-if-needed) prepare_build ;;
  test)
    prepare_build
    local_library_path="$(library_path)"
    status=0
    for project in "${PROJECTS[@]}"; do
      [[ -f "$BUILD_ROOT/$project/build.ninja" ]] || { printf 'error: %s is not built; run just build first\n' "$project" >&2; exit 1; }
      env LD_LIBRARY_PATH="$local_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" meson test -C "$BUILD_ROOT/$project" --print-errorlogs || status=1
    done
    exit "$status" ;;
  test-project)
    project=$1; validate_project "$project" >/dev/null
    [[ -f "$BUILD_ROOT/$project/build.ninja" ]] || { printf 'error: %s is not built; run just build-project %s first\n' "$project" "$project" >&2; exit 1; }
    local_library_path="$(library_path)"
    env LD_LIBRARY_PATH="$local_library_path${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" meson test -C "$BUILD_ROOT/$project" --print-errorlogs "${@:2}" ;;
  stage)
    prepare_build
    mkdir -p -- "$STAGE_ROOT"
    for project in "${PROJECTS[@]}"; do
      meson install --no-rebuild -C "$BUILD_ROOT/$project" --destdir "$STAGE_ROOT"
    done ;;
  run) run_project "$@" ;;
esac
