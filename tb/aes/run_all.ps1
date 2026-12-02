$ErrorActionPreference = 'Continue'
$tcs = Get-ChildItem -Filter 'tb_*.sv' | Sort-Object Name
$rtl = @(
    '..\..\rtl\aes_top.v',
    '..\..\rtl\aes_ahb_if.v',
    '..\..\rtl\aes_regfile.v',
    '..\..\rtl\aes_ctrl.v',
    '..\..\rtl\aes_key_exp.v',
    '..\..\rtl\aes_core.v',
    '..\..\rtl\aes_ghash.v'
)
$sti = @('sti_saes.sv', 'sti_dma.sv', 'sti_mon.sv')
$pass = 0
$fail = 0

foreach ($tc in $tcs) {
    $name = $tc.BaseName
    $simDir = Join-Path 'sim' $name
    New-Item -ItemType Directory -Path $simDir -Force | Out-Null
    $vvpOut = Join-Path $simDir 'simv.vvp'
    $cmpLog = Join-Path $simDir 'compile.log'
    $simLog = Join-Path $simDir 'simulate.log'

    $rtlArgs = ($rtl + $sti + @($tc.Name)) -join ' '
    cmd /c "iverilog -g2012 -Wall -Wno-timescale -I . -o $vvpOut $rtlArgs > $cmpLog 2>&1"
    if ($LASTEXITCODE -ne 0) {
        Write-Output "FAIL ...... $name (compile error)"
        $fail++
        continue
    }
    cmd /c "vvp $vvpOut > $simLog 2>&1"
    $finishLine = Select-String -Path $simLog -Pattern '\[FINISH\]' | Select-Object -First 1
    if ($finishLine -and ($finishLine.Line -match '\[FINISH\] PASS')) {
        Write-Output "PASS ...... $name"
        $pass++
    } else {
        Write-Output "FAIL ...... $name"
        $fail++
    }
}
Write-Output "SUMMARY: Total=$($pass+$fail) Passed=$pass Failed=$fail"
if ($fail -ne 0) { exit 1 }
