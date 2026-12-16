---
name: studio-rbxm-bridge
description: "Save instances from Roblox Studio (UI, models, anything in the place) straight to .rbxm files on disk through the Roblox Studio MCP, without the file passing through your context. Use it when Studio edits (yours through the MCP, or the user's) need to come back into a Rojo project's src/, when the user asks to save, export or back up an instance to a file, or instead of asking the user to right-click Save to File. Several instances per run, one file each or all in one combined file. Not for scripts, service properties or references between files: those still need rojo syncback."
---

# Save Studio instances to .rbxm files

Studio serializes the instances in `execute_luau` and posts them to a one-shot listener on `localhost:34999`, which writes them to disk and exits. You only see a short result line, so file size doesn't matter.

The scripts are in the `scripts/` folder inside this skill's own folder: the "Base directory for this skill" shown when it loads. Below, `<skill>` stands for that folder; always use the full path, since commands run from the project, not from here.

| Script | Runs in |
|---|---|
| `ReceiveRbxm.ps1` | PowerShell, in the background. Writes the files. |
| `SendRbxm.luau` | Studio, through `execute_luau` (Edit datamodel). Sends them. |
| `TreeHashStudio.luau` | Studio, through `execute_luau`. Checksum of each target. |
| `TreeHashFile.luau` | Lune. The same checksum for each saved file. |

The README in the studio-rbxm-bridge repo has the full details. Edit the scripts there, not in an installed copy, which the next update overwrites.

## Before you start

- The receiver is a PowerShell script, so this runs on Windows only. On another OS, say so and offer Save to File instead.
- Make sure you're in the right Studio instance (`list_roblox_studios`), and that it isn't in Play mode: the Edit datamodel is unavailable then. If it is, ask the user to stop the playtest and wait for them.
- Check what you'd overwrite. Saving over a file in `src/` replaces it; if the file has uncommitted changes, say so before going ahead.
- Rojo names an instance after its file, so each file name should match its instance's name.
- **Watch out for a live Rojo connection.** If the target is an instance Rojo synced from a file and Rojo is connected, then saving over that file after *adding* instances to it in Studio leaves duplicates in Studio: Rojo adds the file's copies next to yours, because it doesn't know about instances made in Studio. Property changes are fine. To avoid it, make additions on a copy outside the synced services (such as a temporary folder in Workspace) and save that copy over the file. If it happens, the files are still right: ask the user to reconnect Rojo, which makes Studio match the files again. Don't delete one of the duplicates yourself, as you can't tell which one Rojo is tracking.

## Steps

1. **Start the receiver** in the background (Bash or PowerShell with `run_in_background`), one output path per target, in order:
   ```
   powershell -NoProfile -File "<skill>\scripts\ReceiveRbxm.ps1" <out1.rbxm> [<out2.rbxm> ...]
   ```
   Relative paths resolve against the folder it starts in. Options: `-Port` (default 34999), `-TimeoutSeconds` (default 120: after that it exits and writes nothing), `-Combine` (see below).

2. **Send from Studio.** Read `scripts/SendRbxm.luau`, set `Targets` to the instances in the same order as the paths, and run the whole script through `execute_luau` (Edit datamodel). Add `task.wait(1)` at the top so the receiver has time to start. Expect:
   ```
   sent StarterGui.Inventory (22412 bytes), ...
   status 200: ok
   22412 bytes -> C:\...\Inventory.rbxm
   ```

3. **Check the files.** Run `scripts/TreeHashStudio.luau` through `execute_luau` with the same `Targets`, and `lune run "<skill>\scripts\TreeHashFile.luau" <files>`. The counts and hashes must match line for line. With Rokit, run Lune from a folder whose `rokit.toml` lists it (usually the project root), or call `~/.rokit/bin/lune.exe` from there. If Lune isn't available, say so and rely on step 4.

   The checksum covers names, classes, hierarchy, text and GUI layout, not every property. If the change was to anything else (a ScreenGui's `Enabled`, a part's `Material`, an attribute…), also read that property from the saved file with a short Lune script (`roblox.deserializeModel(fs.readFile(path))`) and confirm it has the new value.

4. **Review `git diff`**, then commit if the project lets you. Studio's serializer and Rojo's write different bytes for the same tree, so a binary diff alone doesn't mean anything changed.

### All targets in one file

Start the receiver with `-Combine <one path>` and set `Combine = true` in `SendRbxm.luau`. The file holds every target as a top-level instance, in `Targets` order, and `TreeHashFile.luau` prints one line per root. Rojo can't read `.rbxm` files with more than one top-level instance, so use this for backups or sharing, never for a Rojo `src/` folder.

## Rules

- **Never work around a refused permission.** If `execute_luau` reports `domain localhost:34999 is not in the Assistant HTTP allowlist` or `lacking capability Network`, stop and tell the user what to turn on (below). Don't try another port, address, plugin, playtest or API to get the same effect.
- Output paths come only from the receiver's command line. Don't change the scripts so that Studio chooses where files are written.
- Stop the receiver (TaskStop) if the send fails, so it doesn't sit waiting until its timeout.
- If the user would rather save it themselves (right-click → Save to File), that's fine too.

## One-time setup the user does (per person, per experience)

In Studio, open **MCP Permissions** (the **MCP** button in the bottom-right corner, or **Assistant → … → Settings → MCP Permissions**) with the game's place open, then:
1. Turn on **Connect to the internet**.
2. Add `localhost:34999` to its **HTTP domain allow list** (inside that permission's settings).

The place must be published. Each collaborator sets their own permissions.

## Troubleshooting

| Result | Cause |
|---|---|
| `…not in the Assistant HTTP allowlist` / `lacking capability Network` | Setup isn't done for this game: tell the user. |
| `HttpError: ConnectFail` | The receiver isn't running (read its output: it may have failed to start) or is on another port. |
| `Edit datamodel is not available in Play mode` | Ask the user to stop the playtest. |
| `timed out` | Serialization or the request stalled; run it again. |
| `status 400: rejected: …` | The number of files didn't match the paths (often `Combine` set on one side only) or one wasn't an rbxm. Nothing was written. |
