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
$extension = Join-Path $Stage 'PoShLog.Enrichers/PoShLog.Enrichers.psd1'
if ($Order -eq 'CoreFirst') {
    Import-Module $core -ErrorAction Stop
    Import-Module $extension -ErrorAction Stop
} else {
    Import-Module $extension -ErrorAction Stop
    Import-Module $core -Force -ErrorAction Stop
}
$serilog = @([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'Serilog' })
Assert-True ($serilog.Count -eq 1) 'More than one Serilog identity is loaded.'
$file = Join-Path $Stage "$Order.json"
try {
    New-Logger | Add-EnrichWithEnvironment | Add-EnrichWithProcessId | Add-EnrichWithProcessName |
        Add-EnrichWithExceptionDetails | Add-SinkFile -Path $file -Formatter (Get-JsonFormatter) | Start-Logger
    Write-ErrorLog 'enriched' -Exception ([InvalidOperationException]::new('detail-marker'))
} finally { Close-Logger }
$properties = (Get-Content $file -Raw | ConvertFrom-Json).Properties
Assert-True ($properties.MachineName -eq [Environment]::MachineName) 'Wrong MachineName.'
Assert-True ($properties.EnvironmentUserName -like "*$([Environment]::UserName)") 'Wrong EnvironmentUserName.'
Assert-True ($properties.ProcessId -eq $PID) 'Wrong ProcessId.'
Assert-True ($properties.ProcessName -eq (Get-Process -Id $PID).ProcessName) 'Wrong ProcessName.'
Assert-True ($properties.ExceptionDetail.Message -eq 'detail-marker') 'Missing exception details.'
Write-Output "PASS $Order"
