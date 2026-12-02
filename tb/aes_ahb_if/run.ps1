$ErrorActionPreference = 'Stop'
iverilog -g2005 -Wall -Wno-timescale -o simv.vvp ..\..\rtl\aes_ahb_if.v aes_ahb_if_tb.sv
vvp simv.vvp | Tee-Object -FilePath sim.log
