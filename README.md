# LuauMCP

WebSocket bridge that lets an AI (through an MCP server) inspect and run code inside a Roblox game client running MacSploit.

The MCP server sends JSON requests to the client; the client runs them in-game and sends JSON results back, each tagged with the request's `requestId`. Give this file to the AI (or paste it into the MCP server's instructions) so it knows the URI, message formats and tool behavior.

## Connection

- **URI:** `ws://localhost:4232`
- The MCP server must be listening first, then run `main.luau` in MacSploit (`loadstring(game:HttpGet("https://raw.githubusercontent.com/jailantigravityjail-bit/LuauMCP/main/main.luau"))()` or execute the local workspace copy).
- `main.luau` downloads the repo files into `LuauMCP/` in the executor workspace, loads the modules and opens one WebSocket connection. If the server restarts or the connection drops, the client auto-reconnects after 3 seconds. If you get kicked in-game (`GuiService.ErrorMessageChanged`), the client sends a `kicked` frame with the reason and auto-rejoins the same server (then any server of the same place), queueing `main.luau` via `queue_on_teleport` so it reconnects on the next server.
- `getgenv().Loaded` is set after the first run; re-running `main.luau` (e.g. from autoexec) is a no-op so it never duplicates the connection.
- Frames are JSON text. Every request has a `requestId`; results echo it. Unknown `type` values are ignored. The only unsolicited frame is `kicked`.
- On connect the client sends `{"type":"hello","payload":"LuauMCP connected"}`.

| Request `type` | Result `type` | Result frames |
| --- | --- | --- |
| `find_object` | `find_object_result` | 1 |
| `dump_game` | `dump_game_result` | `totalChunks` (streamed) |
| `decompile_script` | `decompile_result` | 1 |
| `execute_script` | `execute_script_result` | 1 |
| `kicked` (server-initiated, unsolicited) | — | sent when `GuiService.ErrorMessageChanged` fires |

The `kicked` frame is **not a response to a request** — the client sends it proactively when it detects you were kicked/disconnected. It has `requestId: "kick"` and `reason` set to the kick message (or `"Disconnected"` if empty).

The client retries sending the `kicked` frame up to 3 times in case the WebSocket is momentarily flaky during the kick, so the AI should reliably see it. After sending, the client attempts to rejoin the same server (then any server of the same place) and queues `main.luau` via `queue_on_teleport` so it reconnects on the next server. If teleport fails, the rejoin flag resets so a future kick can still be reported.

Auto-rejoin is controlled by `config.AutoRejoin` (default `true`). Set it to `false` to disable kick detection and the `kicked` frame entirely.

## `find_object`

Find instances by name (case-insensitive substring). Use it to get a `path` for `decompile_script` or `execute_script`.

Request:

```json
{ "type": "find_object", "requestId": "1", "name": "Animate", "className": "LocalScript", "refresh": false }
```

- `name` (required): substring to match, case-insensitive.
- `className` (optional): exact `ClassName` filter (e.g. `"LocalScript"`, `"Part"`, `"RemoteEvent"`).
- `refresh` (optional): `true` forces a rebuild of the instance index. Otherwise the cached index is reused; it auto-invalidates on `DescendantAdded` / `DescendantRemoving`.

Result:

```json
{
  "type": "find_object_result",
  "requestId": "1",
  "query": "Animate",
  "count": 39772,
  "matches": [
    { "name": "Animate", "className": "LocalScript", "path": "game.Workspace.MarcPlaysRobloxlol2.Animate" }
  ]
}
```

- `count` is the total number of matches; `matches` holds at most `FindMaxResults` (100) of them.
- Ordering: game-rooted before `<nil>`-rooted, exact name before partial, then alphabetical by path.
- Missing/empty `name` returns `{ "type": "find_object_result", "requestId": ..., "error": "Missing name" }`.

The index covers: all descendants of `game`, `getnilinstances()` and their descendants, `getinstances()`, `getscripts()`, `getloadedmodules()`. The root DataModel is always reported as `{ "name": "game", "className": "DataModel", "path": "game" }`.

## `dump_game`

Snapshot every indexed instance as `{name, className, path}` entries streamed in chunks.

Request:

```json
{ "type": "dump_game", "requestId": "2", "refresh": false }
```

Result (repeated for `chunk = 1 .. totalChunks`):

```json
{
  "type": "dump_game_result",
  "requestId": "2",
  "chunk": 1,
  "totalChunks": 205,
  "total": 102100,
  "objects": [
    { "name": "game", "className": "DataModel", "path": "game" }
  ]
}
```

- Collect all frames with the matching `requestId` until `totalChunks` chunks arrive; chunks are contiguous and in order, each with at most `DumpChunkSize` (500) entries.
- `total` is the total object count; the sum of `objects` lengths equals `total`.
- A dump of ~100k objects arrives in about 1–1.5 seconds.
- The game keeps changing; counts can differ between dumps.

## `decompile_script`

Decompile a `LocalScript`, `ModuleScript` or `CoreScript` to Luau source using `decompile()`.

Request:

```json
{ "type": "decompile_script", "requestId": "3", "path": "game.Workspace.eujogorobloxnatv2.Animate" }
```

Result (success):

```json
{ "type": "decompile_result", "requestId": "3", "path": "game.Workspace.eujogorobloxnatv2.Animate", "source": "-- ..." }
```

Result (failure):

```json
{ "type": "decompile_result", "requestId": "3", "error": "Not a decompilable script type: Part" }
```

Path rules:

- Game-rooted paths produced by `find_object` / `dump_game` work verbatim, including bracket form: `game.Workspace["100KGOLD_BYEB5"].Animate`.
- The client evaluates `return <path>` in a sandbox whose globals are `game`, `workspace`, and every service that is a direct child of `game` by name (e.g. `ReplicatedStorage.Modules.Util`, `game:GetService("ReplicatedStorage").Modules.Util`).
- Only these methods are allowed: `:GetService()`, `:FindFirstChild()`, `:FindFirstChildOfClass()`, `:FindFirstChildWhichIsA()`, `:GetChildren()`, `:GetDescendants()`. `:WaitForChild(` is rewritten to `:FindFirstChild(` automatically. Any other method call is rejected with `Method not allowed: <name>`.
- The path must resolve to an `Instance`.
- `<nil>`-rooted paths (instances not under `game`) cannot be used here; they fail with `Could not parse path`.

Error strings: `Missing path`, `Script not found: <path> (<reason>)`, `Not a decompilable script type: <ClassName>`, `Decompile failed: <message>`.

## `execute_script`

Run arbitrary Luau in the executor and capture what it prints and returns.

Request:

```json
{ "type": "execute_script", "requestId": "4", "script": [114,101,116,117,114,110,32,49,32,43,32,49] }
```

- `script`: the source code as a UTF-8 byte array (preferred — e.g. `[...Buffer.from(code, "utf8")]` — avoids escaping issues and handles long scripts), or a plain string. `[114,101,...]` above is `return 1 + 1`.
- Missing `script` returns `error: "Missing script"`. An empty array/string runs an empty chunk.

Result (success):

```json
{ "type": "execute_script_result", "requestId": "4", "success": true, "logs": [], "returns": [2] }
```

Result (runtime error):

```json
{
  "type": "execute_script_result",
  "requestId": "4",
  "success": false,
  "error": "Runtime error: Script Raptor.Thread:3: boom",
  "logs": [
    { "level": "print", "message": "before" },
    { "level": "error", "message": "Script Raptor.Thread:3: boom" }
  ],
  "returns": []
}
```

Result (compile error):

```json
{
  "type": "execute_script_result",
  "requestId": "4",
  "success": false,
  "error": "Compile error: Script Raptor.Thread:1: Expected identifier ...",
  "logs": [],
  "returns": []
}
```

Result (did not finish within `ExecuteTimeout`):

```json
{ "type": "execute_script_result", "requestId": "4", "success": true, "yielded": true, "logs": [ ... ], "returns": [] }
```

### Logs

- Every `print(...)` and `warn(...)` call made by the script (including inside functions it defines and calls) is recorded as `{ "level": "print" | "warn", "message": ... }`. `message` is the arguments converted with `tostring` and joined by a single space: `print("hello", 42, true, nil)` -> `"hello 42 true nil"`.
- Captured output is not echoed to the executor console.
- Capture is bound to the call: `print`/`warn` inside helpers defined in an earlier `execute_script` call (e.g. stored in `getgenv()`) resolve to that earlier call's capture and are not reported in the current response. Define what you need inside the current script.
- On an uncaught error, an extra `{ "level": "error", "message": ... }` entry is appended after any earlier logs, and `error` is `"Runtime error: " .. message`.
- Compile errors (syntax errors, bad bytecode) never run anything: `logs` and `returns` are empty.

### Return values

The chunk's return values come back in `returns`, in order:

- `boolean`, finite `number`, `string`: unchanged.
- `nil`: the string `"nil"` (so positions are preserved, including trailing nils).
- `Instance`: `GetFullName()` (e.g. `workspace` -> `"Workspace"`).
- `table`: round-tripped through `HttpService:JSONEncode` / `JSONDecode`. What survives is JSON-shaped:
  - `{}` -> `[]`; arrays and string-keyed tables keep their contents: `{a = 5, b = "x"}` -> `{"a":5,"b":"x"}`, `{1, 2, 3}` -> `[1,2,3]`, `{1, nil, 3}` -> `[1,null,3]`.
  - Non-JSON values inside a table are dropped: `{a = workspace, b = 1}` -> `{"b":1}` (same for functions). Return Instances as top-level values or call `:GetFullName()` yourself.
  - A table that has both an array part and string keys keeps only the array part: `{[1] = "a", x = 1}` -> `["a"]`.
  - Cycles do not error; the repeated reference comes back as `[]`.
  - Instance keys become strings like `"<Instance> (Workspace)"`.
  - Non-finite numbers come back as `{"m":null,"t":"numeric","v":"nan"}` (or `"inf"`).
  - If encoding fails, the value falls back to `tostring(value)`.
- Anything else (function, thread, userdata, ...): `tostring(value)`, e.g. `"function: 0x..."`.

### Execution environment

- The chunk runs in a sandbox proxy over the real global environment: reads and writes of globals fall through to the real one. `game`, `workspace`, `getgenv()`, `hookfunction`, `gethui`, `HttpService`, every MacSploit API works normally, and globals persist between `execute_script` calls (no need to re-declare state).
- Only `print` and `warn` are overridden (per execution) to capture output; reassigning them inside the chunk does not leak out.
- The chunk runs in its own `task.spawn` thread, so it may yield (`task.wait`, `:Wait()`, ...) without blocking the WebSocket or other requests. Fast requests are answered while a slow one is still yielding.
- If the chunk does not finish within `ExecuteTimeout` (default 10 seconds), the client responds once with `success: true, yielded: true`, the logs captured so far and `returns: []`. The script keeps running in the background. If it finishes later, no second response is sent, and anything it prints after the timeout response is not reported.
- Errors raised in threads the script spawns itself (`task.spawn`, `task.delay`, event connections) after the main chunk has returned or timed out are not captured.

## How to use the tools

1. **Locate** with `find_object` (targeted) or `dump_game` (full snapshot).
2. **Read** a script with `decompile_script` using the `path` from step 1.
3. **Act or inspect** with `execute_script`. Anything a dedicated tool does not expose (properties, attributes, tags, remotes, connections, hooks, players, ...) is reachable directly from Lua, and `returns` / `logs` bring the data back. Use `return` instead of `print` when you can, and only rely on `print`/`warn` capture for output produced inside functions you call.
4. **Scripts that yield:** a `yielded: true` response means the script is still running. Publish progress through a global, e.g. `getgenv().job = { done = false }`, and poll it with a later `execute_script` such as `return getgenv().job`.

Examples (plain-string scripts are fine for short snippets; serialize longer ones as UTF-8 byte arrays):

```json
{ "type": "execute_script", "requestId": "p1", "script": "local p = game.Players.LocalPlayer\nreturn p and p.DisplayName, p and p.UserId" }
```

```json
{ "type": "execute_script", "requestId": "p2", "script": "local part = workspace:FindFirstChild('Baseplate')\nreturn part and part.Position, part and part:GetFullName()" }
```

```json
{ "type": "find_object", "requestId": "p3", "name": "Animate", "className": "LocalScript" }
```

`find_object` matches on instance `name` (substring), not on class; `className` only filters results. To list instances of a class regardless of name, use `execute_script`, e.g.:

```lua
local out = {}
for _, d in ipairs(game:GetDescendants()) do
	if d:IsA("RemoteEvent") then
		table.insert(out, d:GetFullName())
	end
end
return out
```

## Config (`config.lua`)

Every module reads its settings from `LuauMCP/config.lua` at load time; re-run `main.luau` to apply changes.

| Key | Default | Effect |
| --- | --- | --- |
| `WebSocketURI` | `"ws://localhost:4232"` | WebSocket endpoint the client connects to |
| `DumpChunkSize` | `500` | Objects per `dump_game_result` frame |
| `FindMaxResults` | `100` | Max `matches` returned by `find_object` |
| `ExecuteTimeout` | `10` | Seconds before `execute_script` replies `yielded: true` |
| `AutoRejoin` | `true` | When `true`, auto-rejoins on kick (`GuiService.ErrorMessageChanged`) and sends a `kicked` frame. Set `false` to disable. |
| `DecompileAllowedMethods` | `{ GetService, FindFirstChild, FindFirstChildOfClass, FindFirstChildWhichIsA, GetChildren, GetDescendants }` | Method whitelist for `decompile_script` paths |

## Repository layout

```
main.luau                         syncs repo files into the workspace and connects the WebSocket
config.lua                        tunables (table above)
Connection/
  WebSocket.luau                  thin wrapper over MacSploit's WebSocket.connect
Modules/
  instanceIndex.luau              builds/caches the instance list, byName map and Lua-evaluable paths
  findObject.luau                 find_object handler
  dumpGame.luau                   dump_game handler
  decompileScript.luau            decompile_script handler
  executeScript.luau              execute_script handler
  antiKick.luau                   kick detection (`kicked` frame) + auto-rejoin via TeleportService
```

`main.luau` downloads every `.luau`, `.lua` and `.json` blob from `jailantigravityjail-bit/LuauMCP` (`main` branch) into `LuauMCP/` in the executor workspace with `game:HttpGet`, skipping files whose blob SHA already matches `LuauMCP/.cache.json`. `README.md` is not downloaded.
