$ErrorActionPreference = 'Stop'
iverilog -g2005 -Wall -Wno-timescale -o simv.vvp ..\..\rtl\aes_regfile.v aes_regfile_tb.sv
vvp simv.vvp | Tee-Object -FilePath sim.log
