# APB register file verification - build and run targets
#
#   make sim                     run Stage 1 once (Icarus Verilog)
#   make sim SEED=42 TXNS=2000   pick the seed and number of random transactions
#   make waves                   same as sim, plus waves.vcd for GTKWave
#   make bug                     run against the RTL with a planted bug (should FAIL)
#   make regress                 run 20 seeds and summarize
#   make verilator               run Stage 1 on Verilator instead of Icarus
#   make clean

RTL   := rtl/apb_regfile.sv
TB1   := tb/stage1/tb_apb_regfile.sv
BUILD := build

SEED  ?= 1
TXNS  ?= 500
SEEDS ?= 20

IVERILOG := iverilog -g2012
VVP      := vvp -n
PLUSARGS := +seed=$(SEED) +num_txn=$(TXNS)

.PHONY: help sim waves bug regress verilator clean

help:
	@sed -n '3,9p' Makefile

$(BUILD):
	@mkdir -p $(BUILD)

$(BUILD)/stage1.vvp: $(RTL) $(TB1) | $(BUILD)
	$(IVERILOG) -o $@ $(RTL) $(TB1)

$(BUILD)/stage1_bug.vvp: $(RTL) $(TB1) | $(BUILD)
	$(IVERILOG) -DINJECT_BUG -o $@ $(RTL) $(TB1)

sim: $(BUILD)/stage1.vvp
	$(VVP) $< $(PLUSARGS)

waves: $(BUILD)/stage1.vvp
	$(VVP) $< $(PLUSARGS) +waves
	@echo "Open with:  gtkwave waves.vcd"

bug: $(BUILD)/stage1_bug.vvp
	-$(VVP) $< $(PLUSARGS)

regress: $(BUILD)/stage1.vvp
	@bash scripts/regress.sh $(BUILD)/stage1.vvp $(SEEDS) $(TXNS)

verilator: | $(BUILD)
	verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style \
	  --top-module tb_apb_regfile -Mdir $(BUILD)/verilator -o Vtb $(RTL) $(TB1)
	./$(BUILD)/verilator/Vtb $(PLUSARGS)

clean:
	rm -rf $(BUILD) waves.vcd
