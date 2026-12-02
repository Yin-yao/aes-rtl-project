SHELL := /bin/bash
TIMEOUT            ?= 900
ROOT_DIR           ?= ../..
REPO_DIR           ?= $(ROOT_DIR)/../..
LIB_FOLDER         ?= $(REPO_DIR)/lib
RTL_FOLDER         ?= $(REPO_DIR)/rtl
TB_FOLDER          ?= $(ROOT_DIR)
SIM_FOLDER         ?= $(ROOT_DIR)/sim
SCRIPT_FOLDER      ?= $(ROOT_DIR)/script

TESTCASE            := $(shell pwd | tr "/" "\n" | tail -n 1)
TB_DEPENDENCIES     += $(wildcard $(TB_FOLDER)/*.vh)
STI_FILES           += $(wildcard $(TB_FOLDER)/sti_*.sv)
STI_FILES           += $(wildcard $(TB_FOLDER)/sco_*.sv)
include $(SCRIPT_FOLDER)/rtl.f

.PHONY: all vcs
all: vcs

vcs: $(TB_DEPENDENCIES) $(STI_FILES) $(RTL_FILES)
	vlogan -full64 -kdb +v2k $(RTL_FILES) > compile.log 2>&1
	vlogan -full64 -kdb -sverilog +incdir+$(TB_FOLDER) $(STI_FILES) $(TB_FOLDER)/$(TESTCASE).sv >> compile.log 2>&1
	vcs -full64 -kdb -debug_access+all -timescale=1ns/1ps $(TESTCASE) -o simv > elaborate.log 2>&1
	timeout $(TIMEOUT) ./simv > simulate.log 2>&1
