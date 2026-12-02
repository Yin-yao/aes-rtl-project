$ErrorActionPreference = 'Stop'
iverilog -g2005 -Wall -Wno-timescale -o simv.vvp ..\..\rtl\aes_key_exp.v ..\..\rtl\aes_core.v ..\..\rtl\aes_ghash.v ..\..\rtl\aes_ctrl.v aes_ctrl_tb.sv
vvp simv.vvp | Tee-Object -FilePath sim.log
