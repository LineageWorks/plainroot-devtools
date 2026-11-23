# Plainroot Dev Tools

Plainroot Dev Tools is the optional workspace for Lineage Works' agent-assisted
development applications. It is a sibling of `plainroot-desktop`, like
`plainroot-games`. Each application has its own repository and Meson project.

Build the Designer first. The IDE will use its generated native workspace shell
as the first application integration. [Designer roadmap](plainroot-designer/docs/roadmap.md)

| Repository | First milestone |
| --- | --- |
| [`plainroot-ide`](plainroot-ide/) | Open a local workspace, browse its folders, and edit and save a file. |
| [`plainroot-modeler`](plainroot-modeler/) | Save and reopen C4 context and container views that reference the same model elements. |
| [`plainroot-designer`](plainroot-designer/) | Preview a Plainroot settings form and generate C++ and Lua views from the same design. |

The [agentic applications roadmap](https://github.com/LineageWorks/plainroot-docs/blob/main/plainroot-agentic-apps-roadmap.md)
covers shared language support, MCP, and the Agent Memory evaluation.

## Workspace setup

Initialize the three pinned Git submodules in a clone:

```sh
git submodule update --init --recursive
```

With the Plainroot Toolkit development package available through `pkg-config`,
run `just configure` to configure every project under `build/`. The initial
Meson projects check the Toolkit dependency and provide the build entry point
for each app. For a standalone checkout, run `meson setup build` in the app's
repository. Set `PKG_CONFIG_PATH` when using a non-system installation.

## License

GNU General Public License version 3 or later. See [LICENSE](LICENSE).
