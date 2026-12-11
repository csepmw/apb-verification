# APB Register File Verification

![sim](https://github.com/csepmw/apb-verification/actions/workflows/sim.yml/badge.svg)

One small design, verified five times over. The DUT is an APB3 register file, and each stage
rebuilds the testbench with the next layer of real-world verification practice, ending in a full
UVM environment with a register model.

| Stage | Testbench | What it adds | Status |
|---|---|---|---|
| 1 | Procedural SystemVerilog | Reference model, self-checking, directed + seeded random tests, regression, bug injection | Done |
| 2 | Class-based layered TB | Transaction class with constraints, generator / driver / monitor / scoreboard, mailboxes, virtual interface | Next |
| 3 | Assertions + coverage | SVA protocol checker, covergroups with crosses, coverage-driven test closure | Planned |
| 4 | UVM | Sequence item, sequences, agent, scoreboard, env, tests, factory, config_db | Planned |
| 5 | UVM advanced | RAL model of this register map, built-in register sequences, multi-test regression, coverage report | Planned |

## The design

`rtl/apb_regfile.sv` is an APB3 slave with zero wait states (`PREADY` tied high).

| Address | Name | Access | Reset |
|---|---|---|---|
| `0x00` – `0x18` | REG0 – REG6 | Read/write | `0x0000_0000` |
| `0x1C` | ID | Read-only | `0xA9B0_0001` |

`PSLVERR` is raised during the access phase, with no side effects, for:

- any address at or above `0x20`
- any address that is not 4-byte aligned
- any write to the ID register

A read that errors returns `0`.

## Stage 1: procedural self-checking testbench

`tb/stage1/tb_apb_regfile.sv`

- **Driver tasks** `apb_write` / `apb_read` drive the SETUP and ACCESS phases and wait for `PREADY`.
- **Reference model** mirrors the register contents and predicts `PRDATA` and `PSLVERR` from the spec, not from the RTL.
- **Every transfer is checked**: response code on all transfers, read data on all reads.
- **Protocol monitor** flags `PSLVERR` asserted outside an access phase.
- **Directed tests**: reset values, read/write every register, ID read-only, illegal addresses, reset in the middle of traffic.
- **Random test**: weighted address mix (80% legal, 10% out of range, 10% unaligned), random read/write and data, with a final sweep comparing every register against the model.
- **Coverage counters** report hits per register and per error type.
- **Seeds are portable**: the testbench uses its own xorshift32 generator, so a seed replays the same transactions on Icarus and on Verilator.

### Run it

```bash
make sim                    # one run, seed 1, 500 random transactions
make sim SEED=42 TXNS=2000  # pick seed and length
make regress                # 20 seeds, pass/fail summary
make waves                  # dumps waves.vcd, then: gtkwave waves.vcd
make bug                    # run against RTL with a planted bug
make verilator              # same test on Verilator
```

### Result

```
 checks=560  errors=0
 TEST PASSED
--------------------------------------------
  Regression: 20 passed, 0 failed  (20 seeds x 500 txns)
```

### Does the testbench actually find bugs?

`make bug` compiles the RTL with `INJECT_BUG`, which silently drops bit 31 on every write to
REG5. Every directed test still passes. The random phase catches it on all 20 of 20 seeds, on
average within about 90 transactions (worst case about 250):

```
[4305 ns] ERROR: READ  addr=0x14  PRDATA=0x3dd7791b expected 0xbdd7791b
```

That gap is the point of constrained-random verification, and closing it deterministically is
one of the Stage 1 exercises. CI runs both checks on every push: the clean regression must pass,
and the bug build must fail.

## Repo layout

```
rtl/apb_regfile.sv              DUT
tb/stage1/tb_apb_regfile.sv     Stage 1 testbench
docs/verification_plan.md       features, checks, tests, coverage goals
docs/stage1_exercises.md        hands-on tasks for this stage
scripts/regress.sh              multi-seed regression
.github/workflows/sim.yml       CI: regression + bug-injection check
```

## Tools

Stage 1 runs on free, open-source simulators: Icarus Verilog 12 or Verilator 5, with GTKWave for
waveforms. Stages 2 through 5 use classes, constraints, covergroups and UVM, which need a full
commercial simulator. Those stages run on [EDA Playground](https://www.edaplayground.com)
(free access to Xcelium, VCS and Questa), with the source kept here.

---

Paul Wafula · Design verification engineer. Previously ASIC DV at Marvell Semiconductor and FPGA design at Lockheed Martin.
