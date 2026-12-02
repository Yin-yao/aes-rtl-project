$ErrorActionPreference = 'Stop'
iverilog -g2005 -Wall -o simv.vvp ..\..\rtl\aes_ghash.v aes_ghash_tb.sv
vvp simv.vvp | Tee-Object -FilePath sim.log
