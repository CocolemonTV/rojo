# Local pipeline fork

This fork is maintained on `pipeline-fixes`, version `7.7.1-pipeline.2`. Build the
server with `cargo build --release --locked`, then build the plugin with
`./target/release/rojo build plugin.project.json -o /tmp/RojoManagedPlugin.rbxm`.
Install that model in Studio's local Plugins directory and restart the existing
Studio application deliberately. Never open additional places for verification.
Pipeline builds suppress upstream update notifications; upgrades use this fork.

## Automatic connection

In Edit mode, Auto Connect probes `localhost:34872` every two seconds while
disconnected. The plugin setting `Rojo_autoConnectPort` overrides the port without
an environment variable. A project matching `game.Name` or its filename without
`.rbxl`/`.rbxlx` connects and accepts initial synchronization automatically.
Different projects retain the existing reminder and confirmation flow.

Auto Connect and Auto Reconnect default to true. A one-time pipeline.2 migration
enables both, including previously saved false values; later user choices are
preserved. Auto Reconnect recovers dropped sessions with backoff and accepts
recovery synchronization only for the same project. Disable Auto Connect in
settings when a manual disconnect should remain disconnected.

## Studio MCP control

Select the intended place using `list_roblox_studios`. In `execute_luau`, use
`datamodel_type="Edit"` and send a command through TestService:

```lua
local control = game:GetService("TestService")
control:SetAttribute("RojoCommand", "connect localhost:34872")
-- Other commands: "disconnect", "resync"
return control:GetAttributes()
```

Read again in a later call. The plugin clears `RojoCommand` and writes
`RojoCommandResult`: `pending: ...`, `pending: confirmation required`,
`ok: connect`, `ok: disconnected`, `ok: resync`, or `error: ...`. Wait for the
result before issuing another command unless deliberately canceling it. Resync
requires a session and repeats initial synchronization against its endpoint.
Auto Connect can reconnect on the next probe after a manual disconnect.

The plugin maintains these status attributes:

| Attribute | Value |
| --- | --- |
| `RojoStatus` | `disconnected`, `connecting`, `connected`, `reconnecting`, or `error: <message>` |
| `RojoProject` | Current project, or an empty string when unavailable |
| `RojoHost` | Current `host:port`, or an empty string when disconnected |
| `RojoLastSync` | `os.time()` of the most recent applied patch or initial sync |
| `RojoVersion` | Plugin version |

TestService is non-archivable while the Edit control surface is active, excluding
it and its children from saved places. Keep game content outside TestService.
Unload clears the eight Rojo attributes and restores its previous Archivable
value. The control surface belongs to the Edit datamodel.

Verify automatic connection on the intended place, command round trips, and a
temporary `src/shared` file appearing and disappearing through sync. Make all
synced source changes on disk; never edit Script.Source through MCP.

## Checks

Run `cargo test --locked`, `cargo clippy --locked`, `cargo fmt --check`,
`stylua --check plugin/src scripts/test-reconnect.luau`, and `selene plugin/src`.
`lune run scripts/test-reconnect.luau` covers mocked recovery, confirmation,
automatic probes, migration, version notifications, and socket lifecycle without
launching Studio. Engine-backed TestEZ specs include `ConnectionControl.spec.lua`.
The default `scripts/unit-test-plugin.sh` opens a separate test place; do not use
it when the task restricts Studio to the existing place.
