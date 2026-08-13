# prova-aegis

Provision a **hermetic [Aegis](https://github.com/anemnez/aegis) Gate Authority** in a
[Prova](https://github.com/prova-rs/prova) proof and drive it through the `aegis` CLI —
gates, grants, audit, black-box. This is the harness Aegis's own acceptance suites use,
published so a third party proving something *against* Aegis — an authorizer plugin, a
gateway integration, an app speaking the Gate Protocol — does not hand-roll the daemon
spawn, the crash-aware readiness gate, and the CLI/audit plumbing that this package
already carries.

```lua
local aegis = require("aegis")

prova.test("one grant per namespace", { requires = { "aegis" } }, function(t)
  local a = aegis.daemon(t)              -- a running, isolated authority

  local gate = a:simulate{ affordance = "deploy", scopes = { "namespace:dev", "*" } }
  a:respond(gate.gate_id, { allow = true, scope = "namespace:dev", global = true })

  local again = a:simulate{ affordance = "deploy", scopes = { "namespace:dev", "*" } }
  t:expect(again.status):equals("decided")     -- the standing grant answered; nobody was asked
end)
```

## Using it

```toml
[dependencies]
aegis = { git = "https://github.com/anemnez/prova-aegis", tag = "v1" }
```

The package drives the **published `aegis` binary on PATH** — deliberately, because a third
party's proofs should run against the binary their users run. `requires = { "aegis" }` on a
test makes the binary a capability gate: machines without it skip cleanly instead of failing
inside the factory. Working on Aegis itself? Pass `opts.bin = "<repo>/target/debug/aegis"` —
and rebuild before trusting a run; a stale binary is the classic false red.

Note that Aegis itself is not yet generally available; this package is published ahead of it
so integration authors can build against the surface as it stabilizes.

## What you get

- `aegis.daemon(ctx, opts?)` — a hermetic authority: tempdir state (your machine's real
  grants are unreachable by construction), `--exit-with-parent` as the orphan backstop,
  auto-approved enrollment by default (`auto_approve = false` for TOFU proofs), and
  readiness proven by a real control-plane answer, crash-aware — a dead daemon fails in
  milliseconds with its own output, a slow boot on a loaded machine gets the whole window.
- `a:cli(argv)` — any `aegis` verb against that daemon, argv-style, raising with stderr on
  failure.
- `a:simulate{…}` — a synthetic Ask through the **real** pipeline; the result is
  polymorphic on `status` (`pending` with a `gate_id`, or `decided` from the store), which
  is the same fork an application's grant cache sees.
- `a:respond(gate_id, {…})`, `a:pending()`, `a:grants()` — answer and observe.
- `a:audit()` / `a:last_event(kind)` — the append-only trail as decoded events.

## Proving it

```
prova
```

Hermetic tier always runs; the live tier needs `aegis` on PATH and skips with a stated
reason without it.
