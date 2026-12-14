#Requires -Version 5.1
# Every import order gets a clean process against a freshly staged dual-target package.
BeforeAll {
    $root = (Resolve-Path "$PSScriptRoot/..").Path
    $stage = Join-Path ([IO.Path]::GetTempPath()) ("PoShLog-splunk-stage-" + [guid]::NewGuid().ToString('N'))
    $modernHost = (Get-Command pwsh -ErrorAction Stop).Source
    foreach ($name in 'PoShLog', 'PoShLog.Sinks.Splunk.Hec') {
        & $modernHost -NoProfile -File "$root/build/Stage-Module.ps1" -Module $name -Destination $stage
        if ($LASTEXITCODE) { throw "Staging $name failed ($LASTEXITCODE)." }
    }
    & dotnet build "$root/tests/http/Fixtures.csproj" -c Release --configfile "$root/build/nuget.config"
    if ($LASTEXITCODE) { throw 'Loopback fixture build failed.' }
    $hostPath = if ($PSEdition -eq 'Desktop') { Join-Path $PSHOME 'powershell.exe' } else { Join-Path $PSHOME 'pwsh' }
}

Describe 'Splunk HEC package' {
    It 'ships only the cmdlet and the sink for both runtime targets' {
        $package = Join-Path $stage 'PoShLog.Sinks.Splunk.Hec'
        foreach ($target in 'net472', 'net10.0') {
            (Get-ChildItem "$package/lib/$target" -File).Name | Sort-Object |
                Should -Be 'PoShLog.Sinks.Splunk.Hec.dll', 'Serilog.Sinks.Splunk.dll'
        }
        @(Get-ChildItem $package -Recurse -File -Filter '*.dll').Count | Should -Be 4
        $data = Import-PowerShellDataFile "$package/PoShLog.Sinks.Splunk.Hec.psd1"
        $data.CompatiblePSEditions | Should -Contain 'Desktop'
        $data.CompatiblePSEditions | Should -Contain 'Core'
        $data.PowerShellVersion | Should -Be '5.1'
    }

    It 'sends both endpoints to a loopback collector in order <Order> on the current real host' -TestCases @{ Order = 'CoreFirst' }, @{ Order = 'ExtensionFirst' } {
        param($Order)
        $output = & $hostPath -NoProfile -NonInteractive -File "$root/tests/splunk/Test-Splunk.ps1" -Stage $stage -Order $Order
        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match "PASS $Order"
    }
}