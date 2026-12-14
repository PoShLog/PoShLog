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
$extension = Join-Path $Stage 'PoShLog.Sinks.Splunk.Hec/PoShLog.Sinks.Splunk.Hec.psd1'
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
foreach ($endpointKind in 'Event', 'Raw') {
    $endpoint = [PoShLog.Http.Tests.LoopbackEndpoint]::new()
    try {
        $options = @{ Url = $endpoint.Url; Token = 'loopback-placeholder'; Endpoint = $endpointKind; Index = 'main'; BatchInterval = 0.1 }
        New-Logger | Add-SinkSplunk @options | Start-Logger
        Write-InfoLog 'splunk {Number}' -PropertyValues 42
        $deadline = [datetime]::UtcNow.AddSeconds(15)
        while ($endpoint.Requests.Count -eq 0 -and [datetime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 50 }
        Close-Logger
        Assert-True ($endpoint.Requests.Count -gt 0) "No $endpointKind request reached the collector."
        $request = $endpoint.Requests.ToArray()[0]
        Assert-True ($request.Method -eq 'POST') 'Wrong HTTP method.'
        Assert-True ($request.Authorization -eq 'Splunk loopback-placeholder') 'Wrong Authorization header.'
        Assert-True ($request.Path -eq "/services/collector/$($endpointKind.ToLowerInvariant())") "Wrong path: $($request.Path)"
        if ($endpointKind -eq 'Event') {
            $body = $request.Body | ConvertFrom-Json
            Assert-True ($body.index -eq 'main' -and $body.event.RenderedMessage -eq 'splunk 42') 'Wrong event payload.'
        } else {
            Assert-True ($request.Body -like '*splunk 42*') 'Wrong raw line.'
        }
    } finally {
        Close-Logger
        $endpoint.Dispose()
    }
}
Write-Output "PASS $Order"