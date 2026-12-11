param([switch]$Extract, [string]$Dll, [string]$Fixture, [string]$Wrapper)
$ErrorActionPreference = 'Stop'
if ($Extract) {
    Add-Type -Path $Wrapper
    [SharpSevenZip.SharpSevenZipBase]::SetLibraryPath($Dll)
    $reader = [SharpSevenZip.SharpSevenZipExtractor]::new($Fixture)
    $stream = [IO.MemoryStream]::new()
    try {
        $reader.ExtractFile('fixture.txt', $stream)
        if ([Text.Encoding]::ASCII.GetString($stream.ToArray()) -cne 'KT archive smoke: inert text') {
            throw "Unexpected archive contents from $Dll"
        }
    } finally {
        $stream.Dispose()
        $reader.Dispose()
    }
    exit 0
}

$root = Split-Path $PSScriptRoot -Parent
$artifact = Join-Path $root 'artifacts/KT-WIRZADE-v1.0.2-win-x64.exe'
$wrapper = Join-Path $root 'KTWirzade.Shared/bin/x64/Release/SharpSevenZip.dll'
$upstreamTool = Join-Path $env:ProgramFiles '7-Zip/7z.exe'
if (!(Test-Path -LiteralPath $upstreamTool)) { throw '7-Zip fixture generator not available on the Windows runner.' }
$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
try {
    $testFile = Join-Path $temp 'fixture.txt'
    [IO.File]::WriteAllText($testFile, 'KT archive smoke: inert text', [Text.Encoding]::ASCII)
    $fixture = Join-Path $temp 'fixture.7z'
    & $upstreamTool a -t7z $fixture $testFile | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the inert archive fixture.' }

    # Read the managed package as metadata. Do not start WIRZADE or run any playbook.
    $resourceCopy = {
        param($AssemblyFile, $Suffix, $OutputFile)
        $asm = [Reflection.Assembly]::ReflectionOnlyLoadFrom($AssemblyFile)
        $resource = @($asm.GetManifestResourceNames() | Where-Object { $_.EndsWith($Suffix, [StringComparison]::OrdinalIgnoreCase) })
        if ($resource.Count -ne 1) { throw "Expected exactly one embedded $Suffix" }
        $resourceStream = $asm.GetManifestResourceStream($resource[0])
        $output = [IO.File]::Create($OutputFile)
        try { $resourceStream.CopyTo($output) } finally { $output.Dispose(); $resourceStream.Dispose() }
    }
    $cli = Join-Path $temp 'KTWirzade.CLI.exe'
    & $resourceCopy $artifact '.KTWirzade.CLI.exe' $cli
    & $resourceCopy $artifact '.7z.dll' (Join-Path $temp '7z.dll')
    & $resourceCopy $cli '.7za.dll' (Join-Path $temp '7za.dll')
    & $resourceCopy $cli '.7zxa.dll' (Join-Path $temp '7zxa.dll')
    $expected = @{
        '7z.dll' = '500db9eb17f3c21b729ba41dd02ecfe1823da05028c7e4ba129084cc74cc364e'
        '7za.dll' = '2fcf9cea76d55f16c8c9113b63ffb82c66e96bc679b22459436031c252916551'
        '7zxa.dll' = '25b19512a0482bca7db4b3e000f41ebe25bed40225dee4ccb86417b7e35a4f57'
    }
    $sharedDll = Join-Path $root 'KTWirzade.Shared/bin/x64/Release/7z.dll'
    if ((Get-FileHash -LiteralPath $sharedDll -Algorithm SHA256).Hash -ne $expected['7z.dll']) { throw 'Unexpected Shared 7-Zip version.' }
    foreach ($name in $expected.Keys) {
        $path = Join-Path $temp $name
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $expected[$name]) { throw "Unexpected bundled $name" }
        & powershell.exe -NoProfile -File $PSCommandPath -Extract -Dll $path -Fixture $fixture -Wrapper $wrapper
        if ($LASTEXITCODE -ne 0) { throw "Archive smoke failed for $name." }
        Write-Host "Official 26.06 $name verified in the binary package."
    }
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
