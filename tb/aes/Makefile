# 从模板拷贝并适配 aes 测试平台调度 Makefile
SHELL := /bin/bash
REPO_DIR           ?= ../..
RTL_FOLDER         ?= $(REPO_DIR)/rtl
LIB_FOLDER         ?= $(REPO_DIR)/lib
TB_FOLDER          ?= .
SIM_FOLDER         ?= ./sim
SCRIPT_FOLDER      ?= ./script

SKIP_LIST           := $(if $(wildcard $(SCRIPT_FOLDER)/skip.list),$(shell sed 's/\#.*//' $(SCRIPT_FOLDER)/skip.list))
TESTCASE            := $(filter-out $(SKIP_LIST),$(notdir $(basename $(wildcard $(TB_FOLDER)/tb_*.sv))))
TB_DEPENDENCIES     += $(wildcard $(TB_FOLDER)/*.vh)
TB_DEPENDENCIES     += $(wildcard $(TB_FOLDER)/sti_*.sv)
TB_DEPENDENCIES     += $(wildcard $(TB_FOLDER)/sco_*.sv)
-include $(SCRIPT_FOLDER)/rtl.f

.PHONY: all rerun retest clean cleanf report list $(TESTCASE)
all: $(TESTCASE)
rerun: cleanf all
retest: clean all

$(TESTCASE):
	@if test ! -f "$(SIM_FOLDER)/$@/simulate.log" ; then \
		mkdir -p $(SIM_FOLDER)/$@ ; \
		if test ! -f "$(SIM_FOLDER)/$@/Makefile" ; then \
			cp $(SCRIPT_FOLDER)/library.mk $(SIM_FOLDER)/$@/Makefile ; \
		fi ; \
		$(MAKE) -C $(SIM_FOLDER)/$@ ; \
	fi ;

cleanf:
	@for si in $(TESTCASE) ; do \
		if test -f "$(SIM_FOLDER)/$$si/simulate.log" ; then \
			result=$$(grep -m1 FINISH $(SIM_FOLDER)/$$si/simulate.log | awk '{print $$2}') ; \
			if [ -z "$$result" ] || [ "$$result" != PASS ]; then rm -rf $(SIM_FOLDER)/$$si ; fi ; \
		else rm -rf $(SIM_FOLDER)/$$si ; fi ; \
	done ;

report:
	@for si in $(TESTCASE) ; do \
		if test -f "$(SIM_FOLDER)/$$si/simulate.log" ; then \
			result=$$(grep -m1 FINISH $(SIM_FOLDER)/$$si/simulate.log | awk '{print $$2}') ; \
			if [ "$$result" = PASS ]; then echo "PASS ...... $$si" ; else echo "FAIL ...... $$si" ; fi ; \
		else echo "NOT FINISH ...... $$si" ; fi ; \
	done ;

clean:
	rm -rf $(SIM_FOLDER)/*

list:
	@echo $(TESTCASE) | tr " " "\n"
