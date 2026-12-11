param([string]$Zig='zig',[string]$OutputName='history-budget-coop.dll')
$ErrorActionPreference='Stop'
$out=Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Path $out -Force|Out-Null
if($OutputName -notmatch '^history-budget[\w-]*\.dll$'){throw 'Invalid output name'}
& $Zig cc -target x86_64-windows-gnu -std=c11 -O2 -Wall -Wextra -shared (Join-Path $PSScriptRoot 'history-budget.c') -o (Join-Path $out $OutputName) -lkernel32 -lgdi32 -luser32 -lwinhttp -lcrypt32
if($LASTEXITCODE -ne 0){throw 'History budget build failed'}
Get-FileHash (Join-Path $out $OutputName) -Algorithm SHA256
