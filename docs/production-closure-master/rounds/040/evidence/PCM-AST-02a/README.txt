reproduction_status: NOT REPRODUCED THIS ROUND
defect_location: ref.invalidate(localAssistantServiceProvider) inside the provider own builder at lines 217, 264, 290
hypothesis: self-invalidation during build produces a doubled provider row / rebuild loop in debug
next_action: author failing widget test in app/test/modules/assistant/ capturing doubled row BEFORE any source edit, then minimal fix
before.log = probe run (exit 0) proving a trivial test passes; NO failing reproduction of the doubled row was achieved.
status: OPEN_SOFTWARE (not blocked, not fixed)
