[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('PoShLog.Sinks.Seq', 'PoShLog.Sinks.EventLog', 'PoShLog.Enrichers', 'PoShLog.Sinks.Http', 'PoShLog.Sinks.OpenTelemetry', 'PoShLog.Sinks.Splunk.Hec', 'PoShLog.Sinks.Syslog.Rfc5424', 'PoShLog.Sinks.Elastic', 'PoShLog.Sinks.MSSqlServer')]
    [string]$Module,
    [string]$Configuration = 'Release'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$directory = Join-Path $root "extensions/$Module"
$dualTarget = Import-PowerShellDataFile "$PSScriptRoot/DualTargetExtensions.psd1"
if ($dualTarget.ContainsKey($Module)) {
    foreach ($target in 'net472', 'net10.0') {
        $targetStage = Join-Path $directory "obj/target-publish/$target"
        dotnet publish "$directory/Dependencies.csproj" -f $target -c $Configuration -o $targetStage --configfile "$PSScriptRoot/nuget.config"
        if ($LASTEXITCODE) { throw "Publishing $Module $target failed ($LASTEXITCODE)." }
        $targetLib = Join-Path $directory "lib/$target"
        New-Item -ItemType Directory -Force $targetLib | Out-Null
        $files = $dualTarget[$Module]
        if ($files -is [Collections.IDictionary]) { $files = $files[$target] }
        foreach ($file in $files) {
            # Prefer the Windows implementation to the portable platform-not-supported facade next to it, even when
            # the package is built on Linux.
            $binary = Get-ChildItem "$targetStage/runtimes/win/lib/*/$file" -File -ErrorAction SilentlyContinue |
                Select-Object -First 1 -ExpandProperty FullName
            if (!$binary) { $binary = Join-Path $targetStage $file }
            $shippingBinary = Join-Path $targetLib $file
            # Windows locks assemblies loaded by an earlier test in this process. Leave identical builds intact.
            if (!(Test-Path $shippingBinary) -or (Get-FileHash $binary).Hash -ne (Get-FileHash $shippingBinary).Hash) {
                Copy-Item $binary -Destination $shippingBinary -Force
            }
        }
    }
    Write-Output "Built $Module -> lib/net472 and lib/net10.0"
    return
}
# Stage first: shared Core assemblies must never enter the module's shipping lib.
$staging = Join-Path $directory 'obj/publish'
dotnet publish "$directory/Dependencies.csproj" -c $Configuration -o $staging --configfile "$PSScriptRoot/nuget.config"
if ($LASTEXITCODE) { throw "Publishing $Module failed ($LASTEXITCODE)." }
$lib = Join-Path $directory 'lib'
New-Item -ItemType Directory -Force $lib | Out-Null
Get-ChildItem $lib -File | Remove-Item
$shared = @('Serilog.dll', 'Serilog.Sinks.File.dll', 'Serilog.Sinks.Console.dll', 'System.Management.Automation.dll')
Get-ChildItem $staging -File -Filter '*.dll' |
    Where-Object { $_.Name -notin $shared -and ($_.Name -ne 'Dependencies.dll') } |
    Copy-Item -Destination $lib

if ($Module -eq 'PoShLog.Sinks.MSSqlServer') {
    # Preserve deps.json and all RID assets: SqlClient's root DLL is a portable facade.
    $private = Join-Path $lib 'private'
    dotnet publish "$directory/Private/Worker.csproj" -c $Configuration -o $private --configfile "$PSScriptRoot/nuget.config"
    if ($LASTEXITCODE) { throw 'Publishing the isolated MSSqlServer worker failed.' }
    # Serilog is always supplied by Core, including inside the private context.
    $sharedSerilog = Join-Path $private 'Serilog.dll'
    if (Test-Path $sharedSerilog) { Remove-Item -LiteralPath $sharedSerilog }
    if (!(Test-Path "$private/runtimes/win-x64/native/Microsoft.Data.SqlClient.SNI.dll")) {
        throw 'Missing win-x64 SQL Server native SNI asset.'
    }
    # Linux SqlClient uses managed SNI; no native Linux SNI package is required.
}
Write-Output "Built $Module -> $lib"
