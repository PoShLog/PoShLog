#Requires -Version 5.1
# Every import order gets a clean process against a freshly staged dual-target package.
# The delivery test writes one informational entry per order to the local Application log, under the log's own
# default source, so it needs neither elevation nor a new event source.
BeforeAll {
    $root = (Resolve-Path "$PSScriptRoot/..").Path
    $stage = Join-Path ([IO.Path]::GetTempPath()) ("PoShLog-eventlog-stage-" + [guid]::NewGuid().ToString('N'))
    $modernHost = (Get-Command pwsh -ErrorAction Stop).Source
    foreach ($name in 'PoShLog', 'PoShLog.Sinks.EventLog') {
        & $modernHost -NoProfile -File "$root/build/Stage-Module.ps1" -Module $name -Destination $stage
        if ($LASTEXITCODE) { throw "Staging $name failed ($LASTEXITCODE)." }
    }
    $hostPath = if ($PSEdition -eq 'Desktop') { Join-Path $PSHOME 'powershell.exe' } else { Join-Path $PSHOME 'pwsh' }
}

Describe 'EventLog package' {
    It 'ships only the listed binaries for both runtime targets' {
        $package = Join-Path $stage 'PoShLog.Sinks.EventLog'
        $expected = (Import-PowerShellDataFile "$root/build/DualTargetExtensions.psd1")['PoShLog.Sinks.EventLog']
        foreach ($target in 'net472', 'net10.0') {
            (Get-ChildItem "$package/lib/$target" -File).Name | Sort-Object | Should -Be ($expected[$target] | Sort-Object)
        }
        @(Get-ChildItem $package -Recurse -File -Filter '*.dll').Count | Should -Be 4
        # The .NET facade next to the Windows implementation only throws PlatformNotSupportedException.
        (Get-Item "$package/lib/net10.0/System.Diagnostics.EventLog.dll").Length | Should -BeGreaterThan 100kb
        $data = Import-PowerShellDataFile "$package/PoShLog.Sinks.EventLog.psd1"
        $data.CompatiblePSEditions | Should -Contain 'Desktop'
        $data.CompatiblePSEditions | Should -Contain 'Core'
        $data.PowerShellVersion | Should -Be '5.1'
    }

    # $IsWindows does not exist on Windows PowerShell 5.1.
    It 'writes to the Application log in order <Order> on the current real host' -Skip:($PSEdition -eq 'Core' -and !$IsWindows) -TestCases @{ Order = 'CoreFirst' }, @{ Order = 'ExtensionFirst' } {
        param($Order)
        $output = & $hostPath -NoProfile -NonInteractive -File "$root/tests/eventlog/Test-EventLog.ps1" -Stage $stage -Order $Order
        $LASTEXITCODE | Should -Be 0
        ($output -join "`n") | Should -Match "PASS $Order"
    }
}