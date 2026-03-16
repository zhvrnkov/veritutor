# Simulator
SIM ?= icarus

# Project paths
TOPLEVEL_LANG = verilog
VERILOG_SOURCES = $(PWD)/src/main.sv
TOPLEVEL = processor
COMPILE_ARGS += -I$(PWD)/src

# Python test module
COCOTB_TEST_MODULES = test.test_main

# Cocotb
include $(shell cocotb-config --makefiles)/Makefile.sim

# Clean target
clean::
	rm -rf __pycache__ test/__pycache__ test/helpers/__pycache__
	rm -rf sim_build
	rm -f results.xml
	rm -f *.vcd
