# studio-rbxm-bridge

Save instances from Roblox Studio straight to `.rbxm` files on disk, driven by an AI agent through the Roblox Studio MCP. Use it to bring Studio edits (UI, models) back into a Rojo project without a manual Save to File.

The files never pass through the agent's context. Studio serializes the instances and posts them to a one-shot listener on `localhost`, which writes them to disk. The agent only sees a short result, so file size doesn't matter.

```
Studio (execute_luau)                            this machine
SerializationService → base64 → one HTTP POST →  ReceiveRbxm.ps1 → file(s).rbxm
```

## Files

| File | Runs in | Does |
|---|---|---|
| `ReceiveRbxm.ps1` | PowerShell, in the background | Waits on `localhost:34999` for one POST, writes each file to its output path, exits. |
| `SendRbxm.luau` | Studio, through the MCP's `execute_luau` (Edit datamodel) | Serializes the `Targets` and posts them to the receiver. |
| `TreeHashStudio.luau` | Studio, through `execute_luau` | Prints an instance count and a checksum of each target's tree. |
| `TreeHashFile.luau` | Lune: `lune run TreeHashFile.luau a.rbxm [b.rbxm ...]` | Prints the same for each top-level instance in the files. Matching lines mean matching trees. |

## One-time setup (per person, per experience)

Studio only lets MCP-run code make HTTP requests to domains you allow:

1. In Studio, open the **MCP Permissions** tab: the **MCP** button in the bottom-right corner, or **Assistant → … → Settings → MCP Permissions**.
2. Turn on **Connect to the internet**.
3. Add `localhost:34999` to its **HTTP domain allow list** (inside that permission's settings).

Permissions are saved per experience and per person: each collaborator sets their own, and the place must be published.

Requirements: Windows PowerShell 5.1 or later, the Roblox Studio MCP, and [Lune](https://github.com/lune-org/lune) for the check. With Rokit, run Lune from a folder whose `rokit.toml` lists it.

## Saving instances

### One file per target

1. Start the receiver in the background with one output path per target:
   ```
   powershell -NoProfile -File <bridge>/ReceiveRbxm.ps1 src/StarterGui/Inventory.rbxm src/StarterGui/Shop.rbxm
   ```
2. Run `SendRbxm.luau` through `execute_luau` with `Targets` in the same order:
   ```lua
   local Targets: { Instance } = {
   	game.StarterGui.Inventory,
   	game.StarterGui.Shop,
   }
   local Combine = false
   ```
   It returns what it sent, and the receiver's list of `bytes -> path` lines.
3. Check: run `TreeHashStudio.luau` with the same `Targets` and `lune run TreeHashFile.luau <saved files>`, and compare the lines.
4. Review `git diff` before committing.

### Every target in one file

Start the receiver with `-Combine` and a single path, and set `Combine = true` in `SendRbxm.luau`:

```
powershell -NoProfile -File <bridge>/ReceiveRbxm.ps1 -Combine build/StarterGuiBackup.rbxm
```

The file holds every target as a top-level instance, in `Targets` order. Rojo only reads `.rbxm` files with one top-level instance, so use this for backups, sharing or inserting into Studio, not for a Rojo `src/` folder.

### Options

| Receiver | Sender | Default | |
|---|---|---|---|
| `-Port` | `Port` | 34999 | Must match each other and the allow list. |
| `-TimeoutSeconds` | `TimeoutSeconds` | 120 / 30 | The receiver gives up and writes nothing if no request arrives; the sender stops waiting for Studio. |
| `-Combine` | `Combine` | off | Set both together. |

### Safety

- Output paths come only from the receiver's command line. Studio decides what is sent, never where it goes.
- Nothing is written unless the request holds exactly one file per output path and every file is a binary rbxm. A rejected request changes no files, and the reply says why (including a hint when `Combine` is set on only one side).
- The receiver overwrites its output paths. To try it out, point it at temporary files first.
- It handles one request, then exits, so nothing keeps listening afterwards.

## Limits

- Scripts, service properties and references between separate files still need `rojo syncback`.
- Rojo names an instance after its file, so file names should match instance names.
- The checksum covers names, classes, hierarchy, text and some GUI layout properties. It is a sanity check, not a full property comparison.
- Studio's serializer and Rojo's write slightly different bytes for the same tree, so `git diff` may show a binary change even when nothing meaningful changed.

## Troubleshooting

| Result | Cause |
|---|---|
| `domain localhost:34999 is not in the Assistant HTTP allowlist` | The domain isn't allowed yet: see setup. |
| `lacking capability Network` | **Connect to the internet** is off. |
| `HttpError: ConnectFail` | The receiver isn't running (check its output: it may have failed to start), or it's on another port. |
| `Edit datamodel is not available in Play mode` | Stop the playtest first. |
| `timed out` | Serialization or the request stalled; run it again. |
| `status 400: rejected: …` | The counts didn't match or a file wasn't an rbxm; nothing was written. |

## As a Claude Code skill

`skill/SKILL.md` makes this a personal skill, so Claude uses it in every project without per-repo setup. To install or update it:

```powershell
$K = "$HOME\.claude\skills\studio-rbxm-bridge"
New-Item -ItemType Directory -Force "$K\scripts" | Out-Null
Copy-Item skill\SKILL.md $K -Force
Copy-Item ReceiveRbxm.ps1, SendRbxm.luau, TreeHashStudio.luau, TreeHashFile.luau "$K\scripts" -Force
```

The Studio permission (setup above) is still needed once per game.

## For a project's CLAUDE.md

For a project whose collaborators don't have the skill, copy the scripts into it instead.

Paste this into a project that should use the bridge, with the path filled in:

```markdown
## Saving Studio instances to files

To save instances from Studio into `.rbxm` files (instead of asking for Save to File), use the bridge in `<path to studio-rbxm-bridge>` (see its README):
1. Start `ReceiveRbxm.ps1 <file> [<file> ...]` in the background, one path per instance (or `-Combine <file>` for all in one file, not for Rojo).
2. Run `SendRbxm.luau` through `execute_luau` (Edit datamodel) with `Targets` in the same order (and `Combine` to match).
3. Compare `TreeHashStudio.luau` with `lune run TreeHashFile.luau <files>`, then review `git diff`.
It needs `localhost:34999` in the HTTP domain allow list of Studio's MCP Permissions. If a request is refused, tell the user; don't work around the permission.
```
