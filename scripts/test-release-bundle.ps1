$ErrorActionPreference = 'Stop'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('kt-release-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixture | Out-Null
try {
    $version = '1.0.2'
    $commit = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $exeName = "KT-WIRZADE-v$version-win-x64.exe"
    $exe = Join-Path $fixture $exeName
    $manifest = Join-Path $fixture "KT-WIRZADE-v$version-manifest.json"
    [IO.File]::WriteAllBytes($exe, [byte[]](16, 32, 64))
    $hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
    @{
        version = $version
        sourceCommit = $commit
        file = @{ name = $exeName; size = 3; sha256 = $hash }
    } | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $manifest -Encoding utf8
    "$hash  $exeName" | Set-Content -LiteralPath (Join-Path $fixture 'SHA256SUMS.txt') -Encoding ascii
    'Inert license fixture.' | Set-Content -LiteralPath (Join-Path $fixture '7-Zip-26.06.txt') -Encoding ascii
    function Verify([string]$source) {
        & (Join-Path $PSScriptRoot 'verify-release-bundle.ps1') -Bundle $fixture -Version $version -Commit $source
    }
    function ExpectRejected([scriptblock]$attempt, [string]$expectedError) {
        try { & $attempt }
        catch {
            if ($_.Exception.Message -notlike $expectedError) { throw }
            return
        }
        throw 'An invalid release bundle was accepted.'
    }
    Verify $commit
    ExpectRejected { Verify 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' } 'Release manifest version, commit or filename*'
    [IO.File]::WriteAllBytes($exe, [byte[]](16, 32, 65))
    ExpectRejected { Verify $commit } 'Release executable size or SHA-256*'
    Write-Host 'Release bundle fixtures: valid accepted; wrong source and modified bytes rejected.'
} finally {
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
