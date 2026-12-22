# AI ELF Device Browser

Companion client plugin for the AI ELF `ai-elf` bundle. It puts a device-first
strip above the desktop sidebar's **real, unchanged WorkspaceBrowser**, powered
by the existing Orb Mesh bridge (`/.ai-elf/mesh`):

- **本机** keeps DSH's complete native workspace browser below the device strip:
  batch delete, workspace/session search, view options, add workspace, drag
  ordering, rename/delete, archive/pin menus, hover actions and plugin-provided
  row/menu contributions all come from the original component and its own child
  slots. The original component is wrapped in place, not replaced or
  reimplemented.
- Each paired peer appears automatically with its online state and sessions.
- Selecting a remote session opens it in the main panel, showing its durable
  transcript and offering text prompt, stop, refresh and new-session controls.

## Interconnect Control virtual device

`互联控制` is pinned at the top of **My devices**, always present even when no
peer is online. The first click creates (or reuses) a local DSH conversation
with the existing **Computer Use** agent preset, sends an orchestrator briefing
automatically, and remembers that session on this device. Later clicks return
to the same control conversation; its history stays local to the initiating
device.

The briefing directs the existing Computer Use agent to use the already
installed remote tools: `remote_fs_roots/search/read` to locate session
resources, `remote_fs_copy` to stream a file between two devices through the
controller, `remote_exec` for read-only inspection, and `device_agent` for
delegated work. Cross-device copies and writes keep the existing approval
cards. This first version adds the pinned entry to the desktop sidebar; the
native phone/tablet clients are not updated yet.

### Cold-start reliability (0.2.1)

The sidebar wrapper subscribes to `sidebar.workspaces` occupant changes before
it attempts to wrap the built-in browser. Earlier versions tried once during
plugin injection; if the linked plugin initialized before the built-in
occupant was registered (a normal cold-start order), the device strip stayed
absent until a hot reload happened. 0.2.1 keeps watching the slot, wraps the
first priority-zero non-device occupant when it arrives, and restores exactly
that component on unload.

The plugin never stores credentials or session contents. It calls the existing
authenticated loopback routes of the `ai-elf` host. It targets DSH
0.3.0-rc.4's `sidebar.workspaces` registration shape; disabling or removing the
plugin leaves the original browser underneath.
