$ErrorActionPreference = 'Stop'
iverilog -g2005 -Wall -o simv.vvp ..\..\rtl\aes_key_exp.v ..\..\rtl\aes_core.v aes_core_tb.sv
vvp simv.vvp | Tee-Object -FilePath sim.log
