param([string]$VivadoBin = 'D:\Vivado\new\Vivado\2023.2\bin')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$logDir = Join-Path $root 'logs'
[System.IO.Directory]::CreateDirectory($logDir) | Out-Null

function Invoke-VivadoTool([string]$tool, [string[]]$toolArgs) {
    $exe = Join-Path $VivadoBin "$tool.bat"
    if (-not [System.IO.File]::Exists($exe)) { throw "Missing Vivado tool: $exe" }
    $process = Start-Process -FilePath $exe -ArgumentList $toolArgs `
        -WorkingDirectory $root -Wait -NoNewWindow -PassThru
    if ($process.ExitCode -ne 0) { throw "$tool failed with exit code $($process.ExitCode)" }
}

function Test-SimulationLog([string]$name, [string]$marker) {
    $log = [System.IO.File]::ReadAllText((Join-Path $logDir $name))
    if (-not $log.Contains($marker) -or $log -match '(?im)^\s*(?:Fatal|Error):') {
        throw "Simulation failed. See logs/$name"
    }
}

Invoke-VivadoTool xvlog @('-sv', '-i', 'mycpu', '-i', 'soc', '-log', 'logs/xvlog.log',
    'mycpu/mycpu_top.sv', 'mycpu/alu.sv', 'mycpu/regfile.sv',
    'soc/soc_lite_top.sv', 'soc/bridge_1x2.v', 'soc/confreg.v',
    'sim/tb_soc.sv', 'sim/tb_calendar.sv', 'basys3/basys3_calendar.sv', 'sim/tb_basys3_calendar.sv')

Invoke-VivadoTool xelab @('tb_soc', '-s', 'cpuDesign_sim', '-debug', 'typical', '-log', 'logs/xelab.log')
Invoke-VivadoTool xsim @('cpuDesign_sim', '-tclbatch', 'sim/run_xsim.tcl', '-wdb', 'dump.wdb', '-log', 'logs/xsim.log')
Test-SimulationLog 'xsim.log' 'Test PASS!!!'

Invoke-VivadoTool xelab @('tb_calendar', '-s', 'calendar_sim', '-debug', 'typical', '-log', 'logs/calendar_elab.log')
Invoke-VivadoTool xsim @('calendar_sim', '-runall', '-log', 'logs/calendar.log')
Test-SimulationLog 'calendar.log' 'Calendar PASS: 98/98 cases'
Invoke-VivadoTool xelab @('tb_basys3_calendar', '-s', 'basys3_io_sim', '-log', 'logs/basys3_elab.log')
Invoke-VivadoTool xsim @('basys3_io_sim', '-runall', '-log', 'logs/basys3_sim.log')
Test-SimulationLog 'basys3_sim.log' 'Basys3 calendar PASS: 87/87 cases'
Write-Host 'Vivado PASS: CPU trace, calendar program and Basys3 switch-to-display tests.'
