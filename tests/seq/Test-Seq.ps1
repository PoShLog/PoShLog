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
$extension = Join-Path $Stage 'PoShLog.Sinks.Seq/PoShLog.Sinks.Seq.psd1'
if ($Order -eq 'CoreFirst') {
    Import-Module $core -ErrorAction Stop
    Import-Module $extension -ErrorAction Stop
} else {
    Import-Module $extension -ErrorAction Stop
    Import-Module $core -Force -ErrorAction Stop
}
$target = if ($PSEdition -eq 'Desktop') { 'net472' } else { 'net10.0' }
$null = [Reflection.Assembly]::LoadFrom("$PSScriptRoot/../http/bin/Release/$target/PoShLog.Http.TestFixtures.dll")
$serilog = @([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'Serilog' })
Assert-True ($serilog.Count -eq 1) 'More than one Serilog identity is loaded.'
Assert-True ($serilog[0].Location -eq (Join-Path $Stage "PoShLog/lib/$target/Serilog.dll")) 'Serilog was not loaded from staged Core.'
$seq = @([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq 'Serilog.Sinks.Seq' })
Assert-True ($seq.Count -eq 1 -and $seq[0].Location -eq (Join-Path $Stage "PoShLog.Sinks.Seq/lib/$target/Serilog.Sinks.Seq.dll")) 'Seq was not loaded from the staged extension.'
$endpoint = [PoShLog.Http.Tests.LoopbackEndpoint]::new()
try {
    New-Logger | Add-SinkSeq -ServerUrl $endpoint.Url -Period ([timespan]::FromMilliseconds(100)) | Start-Logger
    Write-InfoLog 'seq {Number}' -PropertyValues 42
    $deadline = [datetime]::UtcNow.AddSeconds(15)
    while ($endpoint.Requests.Count -eq 0 -and [datetime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 50 }
    Close-Logger
    Assert-True ($endpoint.Requests.Count -gt 0) 'No request reached the endpoint.'
    $request = $endpoint.Requests.ToArray()[0]
    Assert-True ($request.Method -eq 'POST') 'Wrong HTTP method.'
    Assert-True ($request.Body -like '*seq {Number}*' -and $request.Body -like '*42*') 'The event was not delivered.'
} finally {
    Close-Logger
    $endpoint.Dispose()
}
Write-Output "PASS $Order"