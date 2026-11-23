default:
    @just --list

configure: (_configure "plainroot-ide") (_configure "plainroot-modeler") (_configure "plainroot-designer")

_configure project:
    @if [ ! -f "{{project}}/meson.build" ]; then \
        printf 'Missing %s. Initialize the workspace submodules first.\n' "{{project}}" >&2; \
        exit 1; \
    fi
    meson setup --reconfigure "build/{{project}}" "{{project}}"
