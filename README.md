<div align="center">
    <a href="https://rojo.space"><img src="assets/brand_images/logo-512.png" alt="Rojo" height="217" /></a>
</div>

<div>&nbsp;</div>

<div align="center">
    <a href="https://github.com/rojo-rbx/rojo/actions"><img src="https://github.com/rojo-rbx/rojo/workflows/CI/badge.svg" alt="Actions status" /></a>
    <a href="https://crates.io/crates/rojo"><img src="https://img.shields.io/crates/v/rojo.svg?label=latest%20release" alt="Latest server version" /></a>
    <a href="https://rojo.space/docs"><img src="https://img.shields.io/badge/docs-website-brightgreen.svg" alt="Rojo Documentation" /></a>
</div>

<hr />

> [!NOTE]
> **This is a fork: CocolemonTV/rojo, branch `pipeline-fixes`, version `7.7.1-pipeline.2`.**
> It is upstream Rojo 7.7.1 plus three changes made for a Studio + AI-agent workflow, where files change
> constantly and nobody wants to reconnect the plugin by hand. See [PIPELINE.md](PIPELINE.md) for usage.
>
> 1. **No more serve crash on file churn.** Upstream 7.7.1 could panic in `change_processor.rs` when a
>    filesystem event arrived for a path that had already been deleted (for example, when a tool rewrites or
>    replaces a folder). The fork resolves vanished paths through their surviving parent, keeps directory
>    watches alive when a folder is deleted and recreated, and adds serve tests and a churn repro script
>    (`scripts/repro-filesystem-churn.py`). Files: `src/change_processor.rs`, `crates/memofs/src/std_backend.rs`.
> 2. **The plugin reconnects by itself.** If the server restarts or the connection drops, the plugin retries
>    with bounded backoff (cancelable), and when it reconnects to the *same* project it resyncs without
>    asking. A *different* project still asks for confirmation. Files: `plugin/src/ServeSession.lua`,
>    `plugin/src/App/init.lua`, `plugin/src/ApiContext.lua`.
> 3. **Auto-connect and agent control.** In Edit mode the plugin probes `localhost:34872` every 2 seconds
>    and connects automatically when the project name matches the open place. Auto Connect and Auto
>    Reconnect default to on (a one-time migration turns them on once). Agents such as Studio MCP can send
>    `connect`, `disconnect` and `resync` through a `RojoCommand` attribute on TestService and read status
>    attributes back. Upstream update notifications are hidden for these builds. Files:
>    `plugin/src/ConnectionControl.lua`, `plugin/src/ConnectionSettings.lua`, `plugin/src/Version.lua`.
>
> Each change has tests (`cargo test`, plugin specs, `lune run scripts/test-reconnect.luau`). Listed in
> [CHANGELOG.md](CHANGELOG.md) under Unreleased.

**Rojo** is a tool designed to enable Roblox developers to use professional-grade software engineering tools.

With Rojo, it's possible to use industry-leading tools like **Visual Studio Code** and **Git**.

Rojo is designed for power users who want to use the best tools available for building games, libraries, and plugins.

## Features
Rojo enables:

* Working on scripts and models from the filesystem, in your favorite editor
* Versioning your game, library, or plugin using Git or another VCS
* Streaming `rbxmx` and `rbxm` models into your game in real time
* Packaging and deploying your project to Roblox.com from the command line
* Pulling Instances from Roblox place and model files back into an existing Rojo project with `rojo syncback`

Rojo also has an optional two-way sync setting in the Studio plugin for syncing supported Studio edits back to the filesystem.

Some workflows, like fully automatic conversion of every existing game into a Rojo project, are still limited and may require manual project configuration.

## [Documentation](https://rojo.space/docs)
Documentation is hosted in the [rojo.space repository](https://github.com/rojo-rbx/rojo.space).

## Contributing
Check out our [contribution guide](CONTRIBUTING.md) for detailed instructions for helping work on Rojo!

Pull requests are welcome!

Rojo supports Rust 1.88 and newer. The minimum supported version of Rust is based on the latest versions of the dependencies that Rojo has.

## License
Rojo is available under the terms of the Mozilla Public License, Version 2.0. See [LICENSE.txt](LICENSE.txt) for details.
