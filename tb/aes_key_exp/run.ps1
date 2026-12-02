$ErrorActionPreference = 'Stop'
iverilog -g2005 -Wall -o simv.vvp ..\..\rtl\aes_key_exp.v aes_key_exp_tb.sv
vvp simv.vvp | Tee-Object -FilePath sim.log
