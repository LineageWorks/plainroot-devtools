default:
    @just --list

configure: (_configure "plainroot-ide") (_configure "plainroot-modeler") (_configure "plainroot-designer")

alias designer := run-designer
alias ide := run-ide
alias modeler := run-modeler

# Build and launch Plainroot Designer, optionally opening a design file.
[positional-arguments]
run-designer *args:
    @just _run plainroot-designer {{quote(invocation_directory())}} "$@"

# Build and launch Plainroot IDE, optionally opening a project folder.
[positional-arguments]
run-ide *args:
    @just _run plainroot-ide {{quote(invocation_directory())}} "$@"

# Build and launch Plainroot Modeler, optionally opening a model file.
[positional-arguments]
run-modeler *args:
    @just _run plainroot-modeler {{quote(invocation_directory())}} "$@"

[positional-arguments]
_run project caller_dir *args:
    #!/usr/bin/env bash
    set -euo pipefail
    project=$1
    caller_dir=$2
    shift 2
    build_dir="$PWD/build/$project"
    for pc_dir in "$PWD"/../plainroot-desktop/build/*/meson-uninstalled; do
        [[ -d "$pc_dir" ]] || continue
        export PKG_CONFIG_PATH="${PKG_CONFIG_PATH:+$PKG_CONFIG_PATH:}$pc_dir"
    done
    widget_host_dir="$PWD/../plainroot-desktop/build/plainroot-plugins"
    if [[ "$project" == plainroot-ide && -x "$widget_host_dir/plainroot-pluginsd" ]]; then
        export PATH="$widget_host_dir:$PATH"
    fi
    if [[ ! -f "$build_dir/meson-private/coredata.dat" ]]; then
        just _configure "$project"
    elif [[ -n "${PKG_CONFIG_PATH:-}" ]]; then
        meson configure --pkg-config-path "$PKG_CONFIG_PATH" "$build_dir"
    fi
    meson compile -C "$build_dir" "$project" "$project-gmo"
    export PLAINROOT_I18N_LOCALE_DIR="${PLAINROOT_I18N_LOCALE_DIR:-$build_dir/po}"
    cd "$caller_dir"
    exec "$build_dir/$project" "$@"

# Check that the IDE's committed shell matches a fresh Designer export.
[positional-arguments]
check-ide-design ide_dir="plainroot-ide":
    #!/usr/bin/env bash
    set -euo pipefail
    ide_dir=$(realpath "$1")
    scratch=$(mktemp -d)
    trap 'rm -rf -- "$scratch"' EXIT
    just run-designer --export-application "$ide_dir/design/workbench.json" "$scratch/generated"
    if [[ ! -f "$ide_dir/design/generated/messages.pot" ]]; then
        rm -- "$scratch/generated/messages.pot"
    fi
    diff -ru -- "$ide_dir/design/generated" "$scratch/generated"

_configure project:
    @if [ ! -f "{{project}}/meson.build" ]; then \
        printf 'Missing %s. Initialize the workspace submodules first.\n' "{{project}}" >&2; \
        exit 1; \
    fi
    meson setup --reconfigure "build/{{project}}" "{{project}}"
