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

The plugin never stores credentials or session contents. It calls the existing
authenticated loopback routes of the `ai-elf` host. It targets DSH
0.3.0-rc.4's `sidebar.workspaces` registration shape; disabling or removing the
plugin leaves the original browser underneath.
