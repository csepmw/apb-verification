# Stage 1 Exercises

Work through these before moving to Stage 2. Each one is something you will actually do on the
job, and each one leaves a commit in this repo.

## 1. Debug the planted bug from the log and the waveform

```bash
make build/stage1_bug.vvp
vvp -n build/stage1_bug.vvp +seed=1 +waves
gtkwave waves.vcd
```

- Find the first `ERROR` line in the log and note its time.
- In GTKWave, find the write to `0x14` that came before it. Add `paddr`, `pwdata`, `pwrite`,
  `psel`, `penable`, `prdata`.
- Compare `pwdata` on that write with `prdata` on the failing read. Which bit is different?
- Without peeking at the `ifdef`, write the root cause in one sentence as if it were a bug report.
  Then check the RTL.

## 2. Close the coverage hole

`test_rw_all_regs` writes `0x11`, `0x22`, ... `0x77`. None of those set bit 31, which is why the
directed tests missed the bug.

- Add `test_walking_ones`: for every RW register, write a single 1 in each of the 32 bit
  positions and read it back.
- Confirm it passes on clean RTL: `make sim TXNS=0`
- Confirm it fails on the bug build with random traffic turned off: `make bug TXNS=0`
- Commit with a message that says what hole it closes.

## 3. Change the spec, then the RTL, then the testbench

New requirement: REG6 (`0x18`) is only 16 bits wide. Writes keep bits [15:0]. Bits [31:16] always
read as 0.

- Update the register table in `README.md` and the feature list in `docs/verification_plan.md`.
- Update the reference model first and run the test. It should fail against the old RTL. That
  failure is your proof the check works.
- Then change the RTL and confirm the regression passes again.

## 4. Put a waveform in the README

- Run `make waves`, open GTKWave, and frame one write and one read transfer.
- Save a screenshot to `docs/waves_write_read.png`.
- Add it under the Stage 1 section of `README.md` with one line explaining the SETUP and
  ACCESS phases.

## 5. Push the regression harder

```bash
make regress SEEDS=100 TXNS=2000
```

Look at the coverage table from a few seeds. Which bin gets the fewest hits? What would you change
in `rand_addr()` to balance it?
