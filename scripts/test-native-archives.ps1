param([Parameter(Mandatory)][ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$artifact = Join-Path $root "artifacts/KT-WIRZADE-v$Version-win-x64.exe"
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

    # A dedicated CLR host uses the built CLI's real assembly binding redirects.
    # PowerShell itself does not use this app.config.
    $source = Join-Path $temp 'ArchiveSmoke.cs'
    $testExe = Join-Path $temp 'ArchiveSmoke.exe'
    @'
using System;
using System.IO;
using System.Reflection;
using System.Text;

public static class ArchiveSmoke
{
    public static void Main(string[] args)
    {
        var wrapper = Assembly.LoadFrom(args[0]);
        var native = wrapper.GetType("SharpSevenZip.SharpSevenZipBase", true);
        native.GetMethod("SetLibraryPath").Invoke(null, new object[] { args[1] });
        var type = wrapper.GetType("SharpSevenZip.SharpSevenZipExtractor", true);
        using (var reader = (IDisposable)Activator.CreateInstance(type, new object[] { args[2] }))
        using (var stream = new MemoryStream())
        {
            type.GetMethod("ExtractFile", new[] { typeof(string), typeof(Stream) }).Invoke(
                reader, new object[] { "fixture.txt", stream });
            if (Encoding.ASCII.GetString(stream.ToArray()) != "KT archive smoke: inert text")
                throw new InvalidOperationException("Unexpected fixture contents.");
        }
    }
}
'@ | Set-Content -LiteralPath $source -Encoding UTF8
    $compiler = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
    & $compiler /nologo /target:exe /platform:x64 "/out:$testExe" $source
    if ($LASTEXITCODE -ne 0) { throw 'Could not compile the archive smoke host.' }
    $config = Join-Path $root 'KTWirzade.CLI/bin/x64/Release/KTWirzade.CLI.exe.config'
    Copy-Item -LiteralPath $config -Destination "$testExe.config"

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
        & $testExe $wrapper $path $fixture
        if ($LASTEXITCODE -ne 0) { throw "Archive smoke failed for $name." }
        Write-Host "Official 26.06 $name verified in the binary package."
    }
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
