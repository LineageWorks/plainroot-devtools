default:
    @just --list

configure: (_configure "plainroot-ide") (_configure "plainroot-modeler") (_configure "plainroot-designer")

alias designer := run-designer

# Build and launch Plainroot Designer, optionally opening a design file.
[positional-arguments]
run-designer *args:
    #!/usr/bin/env bash
    set -euo pipefail
    build_dir="$PWD/build/plainroot-designer"
    for pc_dir in "$PWD"/../plainroot-desktop/build/*/meson-uninstalled; do
        [[ -d "$pc_dir" ]] || continue
        export PKG_CONFIG_PATH="${PKG_CONFIG_PATH:+$PKG_CONFIG_PATH:}$pc_dir"
    done
    if [[ ! -f "$build_dir/meson-private/coredata.dat" ]]; then
        just _configure plainroot-designer
    elif [[ -n "${PKG_CONFIG_PATH:-}" ]]; then
        meson configure --pkg-config-path "$PKG_CONFIG_PATH" "$build_dir"
    fi
    meson compile -C "$build_dir" plainroot-designer plainroot-designer-gmo
    export PLAINROOT_I18N_LOCALE_DIR="${PLAINROOT_I18N_LOCALE_DIR:-$build_dir/po}"
    cd {{quote(invocation_directory())}}
    exec "$build_dir/plainroot-designer" "$@"

_configure project:
    @if [ ! -f "{{project}}/meson.build" ]; then \
        printf 'Missing %s. Initialize the workspace submodules first.\n' "{{project}}" >&2; \
        exit 1; \
    fi
    meson setup --reconfigure "build/{{project}}" "{{project}}"
