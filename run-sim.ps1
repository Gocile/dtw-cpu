$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    & wsl.exe -d Ubuntu -- bash -lc 'set -o pipefail; mkdir -p logs; make 2>&1 | tee logs/verilator.log'
    if ($LASTEXITCODE -ne 0) { throw 'Verilator simulation failed. See logs/verilator.log.' }
} finally {
    Pop-Location
}
