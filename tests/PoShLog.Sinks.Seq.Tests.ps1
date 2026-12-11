#Requires -Version 5.1
# Every import order gets a clean process against a freshly staged dual-target package.
BeforeAll {
    $root = (Resolve-Path "$PSScriptRoot/..").Path
    $stage = Join-Path ([IO.Path]::GetTempPath()) ("PoShLog-seq-stage-" + [guid]::NewGuid().ToString('N'))
    $modernHost = (Get-Command pwsh -ErrorAction Stop).Source
    foreach ($name in 'PoShLog', 'PoShLog.Sinks.Seq') {
        & $modernHost -NoProfile -File "$root/build/Stage-Module.ps1" -Module $name -Destination $stage
        if ($LASTEXITCODE) { throw "Staging $name failed ($LASTEXITCODE)." }
    }
    & dotnet build "$root/tests/http/Fixtures.csproj" -c Release --configfile "$root/build/nuget.config"
    if ($LASTEXITCODE) { throw 'Loopback fixture build failed.' }
    $hostPath = if ($PSEdition -eq 'Desktop') { Join-Path $PSHOME 'powershell.exe' } else { Join-Path $PSHOME 'pwsh' }
}

Describe 'Seq package' {
    It 'ships only the Seq binary for both runtime targets' {
        $package = Join-Path $stage 'PoShLog.Sinks.Seq'
        foreach ($target in 'net472', 'net10.0') {
            (Get-ChildItem "$package/lib/$target" -File).Name | Should -Be 'Serilog.Sinks.Seq.dll'
        }
        @(Get-ChildItem $package -Recurse -File -Filter '*.dll').Count | Should -Be 2
        $data = Import-PowerShellDataFile "$package/PoShLog.Sinks.Seq.psd1"
        $data.CompatiblePSEditions | Should -Contain 'Desktop'
        $data.CompatiblePSEditions | Should -Contain 'Core'
        $data.PowerShellVersion | Should -Be '5.1'
    }

    It 'delivers events to a loopback server in order <Order> on the current real host' -TestCases @{ Order = 'CoreFirst' }, @{ Order = 'ExtensionFirst' } {
        param($Order)
        $output = & $hostPath -NoProfile -NonInteractive -File "$root/tests/seq/Test-Seq.ps1" -Stage $stage -Order $Order
        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match "PASS $Order"
    }
}