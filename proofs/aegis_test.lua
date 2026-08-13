-- Self-test for prova-aegis. `require("aegis")` resolves to THIS package — prova.toml declares it
-- as a path dependency at "." — so the suite proves the package exactly the way a consumer uses it.
--
-- Two tiers, deliberately:
--
--   * HERMETIC (no binary needed) — the surface exists and is shaped right. The bar the package
--     must ALWAYS clear, on any machine, in any CI runner.
--   * LIVE (`requires = { "aegis" }` — the binary on PATH is the capability) — a real daemon is
--     provisioned, driven through a whole gate flow, and torn down. Skips cleanly where the
--     binary is absent, which on a public CI runner it will be: Aegis is not public yet, and a
--     skip that says what was missing is this suite degrading honestly.

local aegis = require("aegis")

--------------------------------------------------------------------------------------------------
-- Hermetic — the contract, with nothing running
--------------------------------------------------------------------------------------------------

prova.test("exports the authority factory a consumer requires", function(t)
  t:expect(type(aegis.daemon)):equals("function")
end)

prova.test("a named binary that does not exist fails fast, not a minute later", function(t)
  local ok, err = pcall(aegis.daemon, t, { bin = "/no/such/aegis-binary" })
  t:expect(ok):equals(false)
  t:expect(tostring(err), "the error names the path it looked at"):contains("/no/such/aegis-binary")
end)

--------------------------------------------------------------------------------------------------
-- Live — a real authority, black-box through its own CLI
--------------------------------------------------------------------------------------------------

local LIVE = { requires = { "aegis" }, timeout = "420s" }

prova.test("a daemon boots hermetically and answers its control plane", LIVE, function(t)
  local a = aegis.daemon(t)
  t:expect(a.dir, "the state dir is the test's own scratch, never the machine's"):never():equals("")
  t:expect(a:pending(), "the control plane answers"):contains("no pending")
end)

prova.test("the whole gate flow: ask parks, a human answers, the grant stands and the trail says so", LIVE, function(t)
  local a = aegis.daemon(t)

  -- A synthetic Ask through the REAL pipeline: with no standing grant it parks on the human.
  local first = a:simulate{ affordance = "deploy", scopes = { "namespace:dev", "*" },
                            args = "deploy web to dev" }
  t:expect(first.status, "nothing is pre-authorized in a fresh authority"):equals("pending")
  t:expect(a:pending(), "the operator's view shows the parked gate"):contains("deploy")

  -- The human answers at a rung, for keeps.
  a:respond(first.gate_id, { allow = true, scope = "namespace:dev", global = true })
  t:expect(a:grants(), "the grant is visible where a person audits themselves")
    :contains("namespace:dev")

  -- The same question again: answered from the store, nobody interrupted.
  local second = a:simulate{ affordance = "deploy", scopes = { "namespace:dev", "*" } }
  t:expect(second.status, "a standing grant answers without a second gate"):equals("decided")
  t:expect(second.decision.verdict):equals("allow")

  -- The trail kept the whole story: the ask, and the decision at the chosen rung.
  local decision = a:last_event("decision")
  t:expect(decision ~= nil):equals(true)
  t:expect(decision and decision.scope):equals("namespace:dev")
end)

prova.test("two daemons are two worlds — state never bleeds between authorities", LIVE, function(t)
  local one = aegis.daemon(t)
  local two = aegis.daemon(t)
  local gate = one:simulate{ affordance = "act", scopes = { "*" } }
  one:respond(gate.gate_id, { allow = true, scope = "*", global = true })
  t:expect(one:grants(), "the first authority holds its grant"):contains("act")
  t:expect(two:grants(), "the second never heard of it"):never():contains("act")
end)
