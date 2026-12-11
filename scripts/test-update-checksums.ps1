param([Parameter(Mandatory=$true)][string]$SharedAssembly)
$ErrorActionPreference = 'Stop'
$assembly = [Reflection.Assembly]::LoadFrom($SharedAssembly)
$type = $assembly.GetType('KTWirzade.Shared.Updates.UpdateChecker', $true)
$method = $type.GetMethod('ResolveExpectedHashFromChecksums')
$asset = 'KT-WIRZADE-v1.0.2-win-x64.exe'
$first = 'a' * 64
$second = 'b' * 64

function Check-Manifest($text, $expected, [string]$case) {
    $actual = $method.Invoke($null, [object[]]@($text, $asset))
    if ($actual -cne $expected) { throw "Unexpected checksum parse result: $case" }
}
Check-Manifest "$first  $asset" $first 'one exact text row'
Check-Manifest "$first *$asset" $first 'standard binary marker'
Check-Manifest "$first  $asset`r`n$second  unrelated.exe" $first 'unrelated row ignored'
Check-Manifest "$first  $asset.bak" $null 'different exact filename'
Check-Manifest "bad  $asset" $null 'malformed hash'
Check-Manifest "$first  $asset`n$second  $asset" $null 'conflicting duplicate'
Check-Manifest "$first  $asset`n$first *$asset" $null 'duplicate row'
Check-Manifest "$first  $asset`ninvalid  $asset" $null 'malformed duplicate'
Write-Host 'Update checksum fallback checks passed (8 synthetic cases).'
