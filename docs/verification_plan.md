# Verification Plan: APB Register File

## Scope

DUT: `rtl/apb_regfile.sv`, an APB3 slave with seven read/write registers and one read-only ID
register. Zero wait states. Asynchronous active-low reset.

Out of scope for now: wait states, back-to-back transfers with no idle cycle, APB4 signals
(`PSTRB`, `PPROT`). Candidates for later stages.

## Features and how each is checked

| ID | Feature | How it is checked | Stage 1 | Stage 3+ |
|---|---|---|---|---|
| F1 | All RW registers reset to 0 | Read every address after reset, compare to model | Directed | RAL `uvm_reg_hw_reset_seq` (Stage 5) |
| F2 | ID register reads `0xA9B0_0001` after reset and always | Every ID read compared to the constant | Directed + random | Same |
| F3 | Write then read returns written data, all 32 bits, every RW register | Reference model compares every read | Directed + random | RAL bit-bash (Stage 5) |
| F4 | Write to ID returns `PSLVERR`, value unchanged | Response check + follow-up read | Directed + random | Coverage bin |
| F5 | Address `>= 0x20` returns `PSLVERR`, no side effects, read data 0 | Response check + full register sweep | Directed + random | Coverage bin |
| F6 | Unaligned address returns `PSLVERR`, no side effects | Response check + full register sweep | Directed + random | Coverage bin |
| F7 | Reset in the middle of traffic clears every RW register | Write all, reset, read all | Directed | Same |
| F8 | `PSLVERR` only asserted in the access phase | Procedural monitor every clock | Monitor | SVA property |
| F9 | `PSEL` / `PENABLE` sequencing, `PADDR` / `PWRITE` / `PWDATA` stable during access | Not yet checked | — | SVA properties |

## Stimulus

- Directed: one task per feature, listed in the testbench `initial` block.
- Random: weighted address mix (80% legal aligned including ID, 10% out of range, 10% unaligned),
  50/50 read/write, full 32-bit random data. Length set by `+num_txn`. Seed set by `+seed`.

## Checking

- Reference model (`model[]`) updated only on writes the spec says should land.
- `PSLVERR` predicted from the spec on every transfer.
- `PRDATA` predicted on every read.
- Final sweep after random traffic: every register compared to the model.

## Coverage goals

| Bin | Goal | Stage 1 status |
|---|---|---|
| Write to each RW register (7 bins) | ≥ 10 hits each | Met at default 500 txns |
| Read of each register incl. ID (8 bins) | ≥ 10 hits each | Met |
| Out-of-range access | ≥ 10 | Met |
| Unaligned access | ≥ 10 | Met |
| Write to ID | ≥ 5 | Met |
| Bit 31 written as 1 on each RW register | ≥ 1 each | Not measured yet. This is the hole the injected bug lives in. Stage 3 adds it as a real covergroup. |
| Cross: operation × register × response | all legal combinations | Stage 3 |

## Regression and sign-off

- `make regress`: 20 seeds × 500 transactions, all must pass.
- Bug-injection sanity check: the `INJECT_BUG` build must fail. A testbench that cannot catch a
  planted bug cannot be trusted to catch a real one.
- Both run in CI on every push.
