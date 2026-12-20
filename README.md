# AI ELF Device Browser

Companion client plugin for the AI ELF `ai-elf` bundle. It replaces the desktop
sidebar's workspace browser with a device-first tree powered by the existing
Orb Mesh bridge (`/.ai-elf/mesh`):

- **本机** keeps the normal local workspaces and sessions and opens them in the
  native DSH Conversation.
- Each paired peer appears automatically with its online state and sessions.
- Selecting a remote session opens it in the main panel, showing its durable
  transcript and offering text prompt, stop, refresh and new-session controls.

The plugin never stores credentials or session contents. It calls the existing
authenticated loopback routes of the `ai-elf` host; removing this plugin
restores DSH's built-in workspace browser.
