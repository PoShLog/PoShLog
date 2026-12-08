# 0036 — Install-PoShLogExtension refuses unsupported editions

- **Status:** accepted
- **Date:** 2026-12-08
- **Related:** [0021](0021-extension-catalog-in-core.md), [0031](0031-windows-powershell-desktop-support.md).

## Context

With Core on Windows PowerShell 5.1, `Install-PoShLogExtension` could install a Core-only extension that Desktop cannot import. The catalogue already carries each manifest's `CompatiblePSEditions`.

## Decision

Before installing, compare the catalogue's `CompatiblePSEditions` with the running edition. On a mismatch write the non-terminating error `ExtensionEditionNotSupported` and skip that name. A platform (OS) mismatch stays a warning.

## Consequences

- No unusable module lands in the Windows PowerShell module path.
- Installing a Core-only extension has to be done from PowerShell 7.
- The catalogue describes the commit Core was built from. An older published extension version may declare fewer editions, so a release must publish the extensions together with Core.

## Alternatives considered

- **Warning and install anyway:** leaves a module that fails at import.
- **A -Force override:** no known use; it can be added later without breaking anyone.
