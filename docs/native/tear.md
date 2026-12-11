# Property and model tests (tear)

CauldronKit uses [tear](https://github.com/anomalyco/tear) for two kinds of tests beyond the example-based ones. It is a test-only dependency: the app never links it.

## Property tests

`apple/CauldronKit/Tests/CauldronKitTests/Properties/` holds rules that must hold for every generated input, such as "the quantity field reads back what it shows" or "an export reads back as the same bytes". They run with the rest of the package tests (`make test-kit`, `make ready`, CI).

- Each property checks 100 generated cases, then shrinks a failure to a minimal one. `PBT_PROFILE=nightly make test-kit` runs 1,000 cases each.
- A failure prints a replay line, `PBT_REPLAY=tpbt1_… swift test --filter …`, which reruns exactly that case. Failures are also saved to `.tear-failures/` (ignored by Git) and tried first on the next run.
- A property that fails on a known, filed bug is wrapped in `withKnownIssue("#<issue>: …")`. Once the bug is fixed, Swift Testing reports that the known issue is gone, and the wrapper should come off.
- Fail by throwing (`try cx.assert`, `try cx.fail`), not `#expect`, or tear can't shrink the failure.

## Model tests

`apple/CauldronKit/Models/` holds tear hosts: executables that let tear drive a piece of CauldronKit through random sequences of actions and check it after every step. `BrewTimers` drives `BrewTimerBoard` over a fake clock.

```sh
make -C apple test-models                       # 300 random runs
bunx @anomaly/tear@0.3.1 test --host apple/CauldronKit/.build/debug/brew-timer-model --plant-bug --runs 300   # check that the model still catches its planted bug
```

Models need Bun (tear's CLI comes from npm) and aren't part of `make ready`. A failure prints the shrunk steps and a `--replay tpbt1_…` command. A known, filed bug ends a run with `TestFailure.knownBug(name, issue:)` so exploration continues past it; `--masks run` makes those fail.
