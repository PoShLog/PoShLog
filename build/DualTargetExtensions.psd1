# Extensions that ship lib/net472 and lib/net10.0 (ADR 0031), with the only binaries each target carries.
# Serilog and the System.* libraries they need come from Core.
@{
    'PoShLog.Sinks.Http' = @('PoShLog.Sinks.Http.dll')
    'PoShLog.Sinks.Seq'  = @('Serilog.Sinks.Seq.dll')
    'PoShLog.Enrichers'  = @(
        'Serilog.Enrichers.Environment.dll'
        'Serilog.Enrichers.Process.dll'
        'Serilog.Enrichers.Thread.dll'
        'Serilog.Exceptions.dll'
    )
}
