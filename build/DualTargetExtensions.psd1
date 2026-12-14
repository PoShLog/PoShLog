# Extensions that ship lib/net472 and lib/net10.0 (ADR 0031), with the only binaries each target carries.
# Serilog and the System.* libraries they need come from Core. A list applies to both targets; a table lists each
# target separately.
@{
    'PoShLog.Sinks.Http' = @('PoShLog.Sinks.Http.dll')
    'PoShLog.Sinks.Seq'  = @('Serilog.Sinks.Seq.dll')
    # .NET Framework has System.Diagnostics.EventLog built in; .NET ships the Windows implementation.
    'PoShLog.Sinks.EventLog' = @{
        'net472'  = @('Serilog.Sinks.EventLog.dll')
        'net10.0' = @('Serilog.Sinks.EventLog.dll', 'System.Diagnostics.EventLog.dll', 'System.Diagnostics.EventLog.Messages.dll')
    }
    'PoShLog.Sinks.Splunk.Hec' = @('PoShLog.Sinks.Splunk.Hec.dll', 'Serilog.Sinks.Splunk.dll')
    'PoShLog.Enrichers'  = @(
        'Serilog.Enrichers.Environment.dll'
        'Serilog.Enrichers.Process.dll'
        'Serilog.Enrichers.Thread.dll'
        'Serilog.Exceptions.dll'
    )
}
