---@meta aegis
--- prova-aegis — provision a hermetic Aegis Gate Authority and drive it through the `aegis` CLI.
---
--- Editor-only type stub for `require("aegis")`: completion and signatures, nothing at runtime.
--- Keep in sync with init.lua's public API.

---@class prova.AegisAuthority
---@field dir string     # the daemon's state dir (a per-test scratch dir; sockets + stores live here)
---@field proc any       # the managed daemon process handle
---@field client prova.AegisAuthority  # the same methods, un-hoisted
local AegisAuthority = {}

--- Run the `aegis` CLI against THIS daemon's state dir. Raises on a non-zero exit, carrying
--- stderr (or stdout when stderr is empty). Returns trimmed stdout.
---@param argv string[]
---@return string stdout
function AegisAuthority:cli(argv) end

--- Inject a synthetic Ask through the real pipeline. Polymorphic on `status`:
--- `{ status = "pending", gate_id }` (a human must answer) or `{ status = "decided", decision }`
--- (a standing grant answered from the store).
---@param opts { affordance: string, app?: string, authority?: string, subject?: string, scopes?: string[], lifetimes?: string[], args?: string, arguments?: string, title?: string, detail?: string, source?: string, always_ask?: boolean }
---@return table
function AegisAuthority:simulate(opts) end

--- Answer a pending gate. Returns the decoded verdict.
---@param gate string
---@param opts { allow?: boolean, deny?: boolean, scope?: string, lifetime?: string, global?: boolean, once?: boolean, expires_at?: integer }
---@return table
function AegisAuthority:respond(gate, opts) end

--- Pending gates, as the CLI's human text.
---@return string
function AegisAuthority:pending() end

--- Grants, as the CLI's human text.
---@return string
function AegisAuthority:grants() end

--- The append-only audit trail as decoded events, newest last.
---@return table[]
function AegisAuthority:audit() end

--- The newest audit event whose `event` field equals `kind`, or nil.
---@param kind string
---@return table|nil
function AegisAuthority:last_event(kind) end

local aegis = {}

--- Provision a hermetic Gate Authority: tempdir state, `--exit-with-parent`, auto-approved
--- enrollment (pass `auto_approve = false` for TOFU proofs), readiness proven by a real
--- control-plane answer. Drives the published `aegis` on PATH unless `bin` points elsewhere.
---@param ctx prova.Context
---@param opts? { bin?: string, auto_approve?: boolean, timeout?: string, args?: string[] }
---@return prova.AegisAuthority
function aegis.daemon(ctx, opts) end

return aegis
