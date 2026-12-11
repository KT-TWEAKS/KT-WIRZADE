param(
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version,
    [Parameter(Mandatory)][ValidatePattern('^[a-f0-9]{40}$')][string]$Commit
)
$ErrorActionPreference = 'Stop'
$exeName = "KT-WIRZADE-v$Version-win-x64.exe"
$exe = Join-Path $Bundle $exeName
$manifestFile = Join-Path $Bundle "KT-WIRZADE-v$Version-manifest.json"
$checksumsFile = Join-Path $Bundle 'SHA256SUMS.txt'
foreach ($required in @($exe, $manifestFile, $checksumsFile, (Join-Path $Bundle '7-Zip-26.06.txt'))) {
    if (!(Test-Path -LiteralPath $required -PathType Leaf) -or (Get-Item -LiteralPath $required).Length -le 0) {
        throw "Missing or empty release file: $required"
    }
}

$manifest = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
if ($manifest.version -cne $Version -or $manifest.sourceCommit -cne $Commit -or $manifest.file.name -cne $exeName) {
    throw 'Release manifest version, commit or filename does not match the workflow.'
}
$size = (Get-Item -LiteralPath $exe).Length
$hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
$checksum = (Get-Content -LiteralPath $checksumsFile -Raw).TrimEnd()
if ($manifest.file.size -ne $size -or $manifest.file.sha256 -cne $hash -or $checksum -cne "$hash  $exeName") {
    throw 'Release executable size or SHA-256 does not match the manifest and checksum file.'
}
Write-Host "Verified release bundle: $exeName ($size bytes, SHA-256 $hash)."
