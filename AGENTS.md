# Plainroot Dev Tools

This optional sibling workspace pins the independent IDE, software modeler,
and UI/UX designer repositories. Make application changes in the owning
repository and commit them there before updating the workspace submodule pin.
Keep each app independently configurable. The workspace resolves uninstalled
Plainroot packages from the sibling `plainroot-api/build` tree and
`plainroot-desktop-consumers/build` for `plainroot-editor-document`; it keeps
its own app builds under `build/`. Use the workspace for integration checks
when apps share a dependency or workflow.

Use `plainroot-toolkit` for native application lifecycle and UI integration.
Keep editing, model, and design document rules in the owning projects. The IDE
owns workspace policy and agent sessions. The modeler and designer own their
document commands and validation. Keep Agent Memory optional.

For user-facing work, follow the [Plainroot consumer localization skill](https://github.com/LineageWorks/plainroot-skills/tree/main/skills/plainroot-consumer-localization)
in the adjacent `plainroot-skills` checkout. Each app owns its English source strings
and German, Italian, Russian, Arabic, and Hebrew catalogs.

Before committing, run the relevant checks, inspect the staged diff, and run
`git diff --check`. Preserve the human Git author and use the project family's
`AI-Assisted-By` trailer for AI-assisted changes.

Use the sibling `plainroot-scripts` checkout for common Meson helpers and
workspace repository operations. Its location can be overridden with
`PLAINROOT_SCRIPTS_ROOT`. Keep Just recipes as Devtools entry points and keep
dependency selection and project ordering in this workspace's scripts.
