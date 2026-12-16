# studio-rbxm-bridge

Save an instance from Roblox Studio straight to a `.rbxm` file on disk, driven by an AI agent through the Roblox Studio MCP. Use it to bring Studio edits (UI, models) back into a Rojo project without a manual Save to File.

The file never passes through the agent's context. Studio serializes the instance and posts it to a one-shot listener on `localhost`, which writes it to disk. The agent only sees a one-line result, so file size doesn't matter.

```
Studio (execute_luau)                          this machine
SerializationService → base64 → HTTP POST  →  ReceiveRbxm.ps1 → file.rbxm
```

## Files

| File | Runs in | Does |
|---|---|---|
| `ReceiveRbxm.ps1` | PowerShell, in the background | Waits on `localhost:34999` for one POST, writes it to `-OutPath`, exits. Refuses anything that isn't a binary rbxm. |
| `SendRbxm.luau` | Studio, through the MCP's `execute_luau` (Edit datamodel) | Serializes `Target` and posts it to the receiver, with a 15 s timeout. |
| `TreeHashStudio.luau` | Studio, through `execute_luau` | Prints the instance count and a checksum of `Target`'s tree. |
| `TreeHashFile.luau` | Lune: `lune run TreeHashFile.luau file.rbxm` | Prints the same for a file. Matching output means the file holds the same tree. |

## One-time setup (per person, per experience)

Studio only lets MCP-run code make HTTP requests to domains you allow:

1. In Studio, open the **MCP Permissions** tab: the **MCP** button in the bottom-right corner, or **Assistant → … → Settings → MCP Permissions**.
2. Turn on **Connect to the internet**.
3. Add `localhost:34999` to its **HTTP domain allow list** (the list sits inside that permission's settings).

Permissions are saved per experience and per person: each collaborator sets their own, and the place must be published.

Requirements: Windows PowerShell 5.1 or later, the Roblox Studio MCP, and [Lune](https://github.com/lune-org/lune) for the check.

## Saving an instance

1. Start the receiver in the background: `powershell -NoProfile -File <bridge>/ReceiveRbxm.ps1 -OutPath <project>/src/StarterGui/Inventory.rbxm`
2. Run `SendRbxm.luau` through `execute_luau` with `Target` set to the instance, for example `game.StarterGui.Inventory`. Expect `sent N bytes from …, status 200, reply ok N`.
3. Check it: run `TreeHashStudio.luau` (same `Target`) and `lune run TreeHashFile.luau <saved file>`, and compare the outputs.
4. Review `git diff` before committing.

The receiver overwrites `OutPath`. To try it out safely, point it at a temporary file first.

## Limits

- One instance (and its descendants) per run. Scripts, service properties and references between separate files still need `rojo syncback`.
- Rojo names the instance after the file, so the file name should match the instance name.
- The checksum covers names, classes, hierarchy, text and some GUI layout properties. It is a sanity check, not a full property comparison.
- Studio's serializer and Rojo's write slightly different bytes for the same tree, so `git diff` may show a binary change even when nothing meaningful changed.

## Troubleshooting

| Result | Cause |
|---|---|
| `domain localhost:34999 is not in the Assistant HTTP allowlist` | The domain isn't allowed yet: see setup. |
| `lacking capability Network` | **Connect to the internet** is off. |
| `HttpError: ConnectFail` or similar | The receiver isn't running, or is on another port. |
| `timed out` | Serialization or the request stalled; run it again. |
| `status 400, reply rejected` | The body wasn't a binary rbxm; nothing was written. |

## For a project's CLAUDE.md

Paste this into a project that should use the bridge, with the path filled in:

```markdown
## Saving Studio instances to files

To save one instance from Studio into its `.rbxm` (instead of asking for Save to File), use the bridge in `<path to studio-rbxm-bridge>` (see its README):
1. Start `ReceiveRbxm.ps1 -OutPath <file>` in the background.
2. Run `SendRbxm.luau` through `execute_luau` (Edit datamodel) with `Target` set.
3. Compare `TreeHashStudio.luau` with `lune run TreeHashFile.luau <file>`, then review `git diff`.
It needs `localhost:34999` in the HTTP domain allow list of Studio's MCP Permissions. If a request is refused, tell the user; don't work around the permission.
```
