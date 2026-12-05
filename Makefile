# Requires iverilog + gtkwave (Vivado for bit/program). Usage: make sim MOD=timer | make sim_all | make sim_top | make bit | make program | make waves MOD=timer
MODS := timer btn_input lfsr seq_mem score_keep bin2bcd ssdec score_display simon_fsm
PKG  := rtl/simon_pkg.sv
BUILD := build

sim:
	@test -n "$(MOD)" || (echo "usage: make sim MOD=<name>"; exit 1)
	@mkdir -p $(BUILD)
	iverilog -g2012 -I tb -y rtl -Y .sv -o $(BUILD)/$(MOD).vvp $(PKG) rtl/$(MOD).sv tb/tb_$(MOD).sv
	cd $(BUILD) && vvp $(MOD).vvp

sim_all:
	@for m in $(MODS); do $(MAKE) sim MOD=$$m || exit 1; done

# Golden test: top.sv has no tb_top.sv, so it needs its own rule
sim_top:
	@mkdir -p $(BUILD)
	iverilog -g2012 -I tb -y rtl -Y .sv -o $(BUILD)/top_golden.vvp $(PKG) rtl/top.sv tb/tb_top_golden.sv
	cd $(BUILD) && vvp top_golden.vvp

# Basys 3 bitstream and programming (needs Vivado on PATH)
bit:
	@mkdir -p $(BUILD)
	vivado -mode batch -nojournal -log build/vivado.log -source scripts/build.tcl

program:
	@mkdir -p $(BUILD)
	vivado -mode batch -nojournal -log build/program.log -source scripts/program.tcl

waves:
	gtkwave $(BUILD)/$(MOD).vcd

clean:
	rm -rf $(BUILD)

.PHONY: sim sim_all sim_top bit program waves clean
