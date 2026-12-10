#Requires -Version 5.1
# Every import order gets a clean process against a freshly staged dual-target package.
BeforeAll {
    $root = (Resolve-Path "$PSScriptRoot/..").Path
    $stage = Join-Path ([IO.Path]::GetTempPath()) ("PoShLog-enrichers-stage-" + [guid]::NewGuid().ToString('N'))
    $modernHost = (Get-Command pwsh -ErrorAction Stop).Source
    foreach ($name in 'PoShLog', 'PoShLog.Enrichers') {
        & $modernHost -NoProfile -File "$root/build/Stage-Module.ps1" -Module $name -Destination $stage
        if ($LASTEXITCODE) { throw "Staging $name failed ($LASTEXITCODE)." }
    }
    $hostPath = if ($PSEdition -eq 'Desktop') { Join-Path $PSHOME 'powershell.exe' } else { Join-Path $PSHOME 'pwsh' }
}

Describe 'Enrichers package' {
    It 'ships only the enricher binaries for both runtime targets' {
        $package = Join-Path $stage 'PoShLog.Enrichers'
        $expected = (Import-PowerShellDataFile "$root/build/DualTargetExtensions.psd1")['PoShLog.Enrichers'] | Sort-Object
        foreach ($target in 'net472', 'net10.0') {
            (Get-ChildItem "$package/lib/$target" -File).Name | Sort-Object | Should -Be $expected
        }
        @(Get-ChildItem $package -Recurse -File -Filter '*.dll').Count | Should -Be (2 * $expected.Count)
        $data = Import-PowerShellDataFile "$package/PoShLog.Enrichers.psd1"
        $data.CompatiblePSEditions | Should -Contain 'Desktop'
        $data.CompatiblePSEditions | Should -Contain 'Core'
        $data.PowerShellVersion | Should -Be '5.1'
    }

    It 'adds every property in order <Order> on the current real host' -TestCases @{ Order = 'CoreFirst' }, @{ Order = 'ExtensionFirst' } {
        param($Order)
        $output = & $hostPath -NoProfile -NonInteractive -File "$root/tests/enrichers/Test-Enrichers.ps1" -Stage $stage -Order $Order
        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match "PASS $Order"
    }
}
