#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Stage,
    [Parameter(Mandatory)][ValidateSet('CoreFirst','ExtensionFirst')][string]$Order
)
$ErrorActionPreference = 'Stop'
function Assert-True([bool]$Value, [string]$Message) { if (!$Value) { throw $Message } }
# This process can discover only our staged modules and inbox modules.
$env:PSModulePath = $Stage + [IO.Path]::PathSeparator + (Join-Path $PSHOME 'Modules')
$core = Join-Path $Stage 'PoShLog/PoShLog.psd1'
$extension = Join-Path $Stage 'PoShLog.Sinks.EventLog/PoShLog.Sinks.EventLog.psd1'
if ($Order -eq 'CoreFirst') {
    Import-Module $core -ErrorAction Stop
    Import-Module $extension -ErrorAction Stop
} else {
    Import-Module $extension -ErrorAction Stop
    Import-Module $core -Force -ErrorAction Stop
}
$serilog = @([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'Serilog' })
Assert-True ($serilog.Count -eq 1) 'More than one Serilog identity is loaded.'
$marker = "PoShLog test $Order $([guid]::NewGuid().ToString('N'))"
$start = [datetime]::Now.AddMinutes(-1)
# The sink reports write failures only to SelfLog, so collect them for the failure message.
$selfLog = [IO.StringWriter]::new()
[Serilog.Debugging.SelfLog]::Enable([IO.TextWriter]::Synchronized($selfLog))
try {
    New-Logger | Add-SinkEventLog -Source 'Application' -LogName Application | Start-Logger
    Write-InfoLog $marker
} finally { Close-Logger }
$deadline = [datetime]::UtcNow.AddSeconds(15)
do {
    $entry = Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Application'; StartTime = $start } -ErrorAction SilentlyContinue |
        Where-Object { $_.Properties.Count -gt 0 -and "$($_.Properties[0].Value)" -like "*$marker*" }
    if (!$entry) { Start-Sleep -Milliseconds 200 }
} while (!$entry -and [datetime]::UtcNow -lt $deadline)
Assert-True ([bool]$entry) "The entry did not reach the Application log. $selfLog"
Write-Output "PASS $Order"