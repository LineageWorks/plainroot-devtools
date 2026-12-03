set shell := ["bash", "-euo", "pipefail", "-c"]

locale := env_var_or_default("PLAINROOT_LOCALE", "system")
shared_scripts := env_var_or_default("PLAINROOT_SCRIPTS_ROOT", "../plainroot-scripts")

default:
    @just --list

configure:
    ./scripts/workspace.sh configure

build:
    ./scripts/workspace.sh build

[group("build")]
build-project project:
    ./scripts/workspace.sh build-project "{{project}}"

test:
    ./scripts/workspace.sh test

[group("tests")]
[positional-arguments]
test-project project *tests:
    ./scripts/workspace.sh test-project "{{project}}" {{tests}}

# Verify upgraded IDE provider paths against a private keyring and fake HTTP transport.
[group("tests")]
check-auth-migration:
    ./scripts/workspace.sh check-auth-migration

stage:
    ./scripts/workspace.sh stage

[group("repos")]
update:
    {{quote(shared_scripts / "bin/update-repos-if-requested")}} .

[group("repos")]
status:
    {{quote(shared_scripts / "bin/workspace-repos")}} . status

[group("repos")]
push:
    {{quote(shared_scripts / "bin/workspace-repos")}} . push

alias designer := run-designer
alias ide := run-ide
alias modeler := run-modeler

# Build and launch Plainroot Designer, optionally opening a design file.
[positional-arguments]
run-designer *args:
    PLAINROOT_LOCALE={{quote(locale)}} ./scripts/workspace.sh run plainroot-designer {{quote(invocation_directory())}} "$@"

# Build and launch Plainroot IDE, optionally opening a project folder.
[positional-arguments]
run-ide *args:
    PLAINROOT_LOCALE={{quote(locale)}} ./scripts/workspace.sh run plainroot-ide {{quote(invocation_directory())}} "$@"

# Build and launch Plainroot Modeler, optionally opening a model file.
[positional-arguments]
run-modeler *args:
    PLAINROOT_LOCALE={{quote(locale)}} ./scripts/workspace.sh run plainroot-modeler {{quote(invocation_directory())}} "$@"

# Check that the IDE's committed shell matches a fresh Designer export.
[positional-arguments]
check-ide-design ide_dir="plainroot-ide":
    #!/usr/bin/env bash
    set -euo pipefail
    ide_dir=$(realpath "$1")
    options=()
    template="$ide_dir/design/generated/messages.pot"
    if [[ ! -e "$template" && ! -L "$template" ]]; then options+=(--without-messages); fi
    just --set locale {{quote(locale)}} run-designer --check-application-export \
        "$ide_dir/design/workbench.json" "$ide_dir/design/generated" "${options[@]}"
