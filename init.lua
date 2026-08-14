-- prova-aegis — provision a **hermetic** Aegis Gate Authority and drive it through the `aegis`
-- CLI (zero native code). The CLI is the product's public surface, so a proof exercises Aegis
-- exactly the way a human — or an agent, or the AegisBar app — does. Black-box by construction.
--
--   local aegis = require("aegis")
--   local a = aegis.daemon(t)                                  -- a running, isolated authority
--   local gate = a:simulate{ affordance = "delete", scopes = { "namespace:dev", "*" } }
--   a:respond(gate.gate_id, { allow = true, scope = "namespace:dev", global = true })
--   a:audit()                                                  -- the append-only trail, decoded
--
-- ## Hermetic by construction
--
-- Everything Aegis persists — `gate.sock`, `control.sock`, `rules.json`, `peers.json`,
-- `audit.jsonl` — lives under one state dir, which here is a per-test scratch dir. A proof
-- cannot see, let alone corrupt, the machine's real grants or enrollments — which is what makes
-- these safe to run where Aegis is (or will be) a daily-driver consent authority. Teardown is
-- the context's job.
--
-- ## The published binary, deliberately
--
-- This package drives the `aegis` on PATH (or `opts.bin`). It never builds one: it exists so a
-- THIRD PARTY — a plugin author, a gateway integrator — can prove their thing against the same
-- binary their users run. Working on Aegis itself and want the freshly-built binary? Pass
-- `opts.bin = "<repo>/target/debug/aegis"`, and mind that a stale build is the classic false
-- red: install (or rebuild) after every CLI change before trusting a run.
--
-- **Needs a post-boundary `aegis`.** Since `control_plane_integrity` §1/§2 a client must be
-- ENROLLED to answer a gate, so `daemon()` passes `--trust-local-answers` — a flag an older
-- binary rejects outright, taking the daemon down at boot. Check the binary, don't trust a
-- version string:
--
--   aegis daemon --help | grep -c trust-local-answers   # 0 = too old, reinstall
--
-- ## The simulator IS the human, for a proof
--
-- With no application attached, `aegis simulate` injects a synthetic Ask through the **real**
-- pipeline (enroll → ask → pending → decision → grant → audit), so the gate flow is provable
-- with nothing but this daemon. An `aegis mcp` endpoint or any Gate Protocol application then
-- attaches to the same daemon for the full wire-level story.

--- Drive the `aegis` CLI against OUR state dir. Argv — no shell, no quoting — so scope ladders
--- with arrows (`key:M→Photoshop`), args with spaces, and JSON all cross as data.
---@param bin string
---@param state_dir string
local function make_client(bin, state_dir)
  local client = { dir = state_dir }

  ---@param argv string[]
  function client:cli(argv)
    local cmd = { bin, "--state-dir", state_dir }
    for _, a in ipairs(argv) do
      cmd[#cmd + 1] = a
    end
    local ok, r = pcall(shell.run, cmd)
    if not ok then
      error(("aegis %s could not run %s: %s"):format(
        table.concat(argv, " "), bin, tostring(r):gsub("\nstack traceback.*", "")), 2)
    end
    if r.code ~= 0 then
      error(("aegis %s exited %d: %s"):format(
        table.concat(argv, " "), r.code, r.stderr ~= "" and r.stderr or r.stdout))
    end
    return (r.stdout:gsub("%s+$", ""))
  end

  --- Inject a synthetic Ask through the real pipeline. The result is **polymorphic on
  --- `status`**, and that fork is the point — it is the same fork an application's grant
  --- cache sees:
  ---
  ---   * `{ status = "pending", gate_id = "g1" }` — a human must answer; `gate_id` is the handle.
  ---   * `{ status = "decided", decision = { verdict, scope, lifetime, … } }` — a standing grant
  ---     answered from the store, and nobody was interrupted.
  ---@param opts { affordance: string, app?: string, authority?: string, subject?: string, scopes?: string[], lifetimes?: string[], args?: string, arguments?: string, title?: string, detail?: string, source?: string, always_ask?: boolean }
  function client:simulate(opts)
    local argv = { "simulate", "--affordance", opts.affordance }
    if opts.app then argv[#argv + 1] = "--app"; argv[#argv + 1] = opts.app end
    if opts.authority then argv[#argv + 1] = "--authority"; argv[#argv + 1] = opts.authority end
    if opts.subject then argv[#argv + 1] = "--subject"; argv[#argv + 1] = opts.subject end
    if opts.scopes then argv[#argv + 1] = "--scopes"; argv[#argv + 1] = table.concat(opts.scopes, ",") end
    if opts.lifetimes then argv[#argv + 1] = "--lifetimes"; argv[#argv + 1] = table.concat(opts.lifetimes, ",") end
    if opts.args then argv[#argv + 1] = "--args"; argv[#argv + 1] = opts.args end
    if opts.arguments then argv[#argv + 1] = "--arguments"; argv[#argv + 1] = opts.arguments end
    if opts.title then argv[#argv + 1] = "--title"; argv[#argv + 1] = opts.title end
    if opts.detail then argv[#argv + 1] = "--detail"; argv[#argv + 1] = opts.detail end
    if opts.source then argv[#argv + 1] = "--source"; argv[#argv + 1] = opts.source end
    if opts.always_ask then argv[#argv + 1] = "--always-ask" end
    return json.decode(self:cli(argv))
  end

  --- Answer a pending gate; returns the decoded verdict.
  ---@param gate string
  ---@param opts { allow?: boolean, deny?: boolean, scope?: string, lifetime?: string, global?: boolean, once?: boolean, expires_at?: integer }
  function client:respond(gate, opts)
    local argv = { "respond", gate }
    if opts.allow then argv[#argv + 1] = "--allow" end
    if opts.deny then argv[#argv + 1] = "--deny" end
    if opts.scope then argv[#argv + 1] = "--scope"; argv[#argv + 1] = opts.scope end
    if opts.lifetime then argv[#argv + 1] = "--lifetime"; argv[#argv + 1] = opts.lifetime end
    if opts.global then argv[#argv + 1] = "--global" end
    if opts.once then argv[#argv + 1] = "--once" end
    if opts.expires_at then argv[#argv + 1] = "--expires-at"; argv[#argv + 1] = tostring(opts.expires_at) end
    return json.decode(self:cli(argv))
  end

  --- Pending gates, as the CLI's human text (the operator's view). Assert `:find` on it.
  function client:pending()
    return self:cli({ "pending" })
  end

  --- Grants, as the CLI's human text.
  function client:grants()
    return self:cli({ "grants" })
  end

  --- The append-only audit trail as **decoded events** (one table per JSONL line), newest last.
  --- Each event has an `event` field: `enroll_approved` | `ask` | `decision` | `grant_reaped` | …
  function client:audit()
    local out = self:cli({ "audit", "--tail" })
    local events = {}
    for line in (out .. "\n"):gmatch("([^\n]*)\n") do
      if line:match("%S") then events[#events + 1] = json.decode(line) end
    end
    return events
  end

  --- The last audit event whose `event` field equals `kind`, or nil.
  function client:last_event(kind)
    local events = self:audit()
    for i = #events, 1, -1 do
      if events[i].event == kind then return events[i] end
    end
    return nil
  end

  return client
end

local aegis = {}

--- Provision a hermetic Gate Authority. Returns `{ client, dir, proc }` with the client's own
--- methods hoisted onto the returned table, so `a:simulate{…}` reads naturally.
---@param ctx prova.Context
---@param opts? { bin?: string, auto_approve?: boolean, trust_local_answers?: boolean, timeout?: string, args?: string[] }
function aegis.daemon(ctx, opts)
  opts = opts or {}
  -- The published binary on PATH, unless the caller points at one. See the header: this package
  -- never builds a binary — a repo working on Aegis itself passes its own `target/debug/aegis`.
  local bin = opts.bin or "aegis"
  if opts.bin and not fs.exists(opts.bin) then
    error(("aegis.daemon: no binary at %s"):format(opts.bin), 2)
  end

  local dir = ctx:tempdir()

  -- `--exit-with-parent`: if this test process dies WITHOUT a clean teardown (a crash, a kill),
  -- the daemon reparents and exits itself rather than orphaning and holding its sockets. The
  -- context stops it on the normal path; this is the backstop for the abnormal one.
  local argv = { bin, "daemon", "--state-dir", dir, "--exit-with-parent" }
  -- Default `--auto-approve`: a proof about the GATE flow should not also hand-approve every
  -- enrollment. Proofs specifically about TOFU enrollment pass `auto_approve = false`.
  if opts.auto_approve ~= false then
    argv[#argv + 1] = "--auto-approve"
  end
  -- Answering is an ENROLLED presenter's capability (`control_plane_integrity` §2), and a proof
  -- answers gates from this unenrolled test process. The dev flag says so out loud rather than
  -- the harness quietly enrolling itself — which would restore exactly what §2 removes and let a
  -- whole suite go green while proving nothing about the boundary. A proof ABOUT that refusal
  -- passes `trust_local_answers = false`: the same shape `auto_approve = false` has for TOFU.
  -- Needs a post-boundary binary (see the header); an older one rejects the flag outright.
  if opts.trust_local_answers ~= false then
    argv[#argv + 1] = "--trust-local-answers"
  end
  -- Anything else the daemon takes, for proofs about a flag rather than the gate flow (a short
  -- `--gate-timeout`, most usefully — a proof cannot wait out a production default).
  for _, extra in ipairs(opts.args or {}) do
    argv[#argv + 1] = extra
  end
  local proc = ctx:manage(shell.spawn(argv))

  local client = make_client(bin, dir)

  -- Readiness: retry a REAL control-plane call. Socket files appear before the daemon serves, so
  -- a file probe would pass early — `pending` is the first thing true only when it is up.
  --
  -- Crash-aware, and generous by design. Inside `prova.retry` a raised error means "not ready
  -- yet", so daemon death is RETURNED (truthy ends the retry at once), never raised: a crashed
  -- daemon — including one that never existed, because `aegis` is not installed — fails in
  -- milliseconds with its own words, while a merely slow boot on a loaded machine gets the whole
  -- window. The window costs nothing when healthy; a short one converts machine load into fake
  -- reds. Do not "tidy" it down — each shrink has resurrected a load flake somewhere.
  local ok, boot = pcall(prova.retry, function()
    if not proc:running() then
      return { died = true }
    end
    if not fs.exists(dir .. "/control.sock") then
      error("control.sock not created yet")
    end
    client:pending()
    return { died = false }
  end, { timeout = opts.timeout or "360s" })
  if not ok or boot.died then
    local out = proc:output()
    -- Two causes, and the output below tells them apart: no binary at all, or a binary too OLD
    -- for a flag this package passes (an unknown-flag exit reads as "never booted" otherwise).
    local why = ok and "the daemon exited during boot (is `aegis` installed, on PATH, and "
      .. "post-boundary? `aegis daemon --help | grep -c trust-local-answers`)"
      or ("the daemon never served its control socket: " .. tostring(boot):gsub("\nstack traceback.*", ""))
    error(("aegis.daemon: %s\n--- daemon output ---\n%s"):format(
      why, out ~= "" and out or "(none)"), 2)
  end

  -- Hoist the client's methods so `a:simulate{…}` works alongside `a.client:simulate{…}`.
  local a = { client = client, dir = dir, proc = proc }
  setmetatable(a, { __index = function(_, k)
    local v = client[k]
    if type(v) == "function" then
      return function(_, ...) return v(client, ...) end
    end
    return v
  end })
  return a
end

return aegis
