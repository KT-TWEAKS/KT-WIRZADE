$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$helper = Join-Path $root 'KTWirzade.GUI/src/Utils/EmbeddedRuntimeCache.cs'
$work = Join-Path ([IO.Path]::GetTempPath()) ('kt-runtime-check-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work

$test = @'
using System;
using System.IO;
using System.Text;
using KTWirzade.GUI.Utils;

public static class RuntimeCacheChecks
{
    private static Stream Bundled()
    {
        return new MemoryStream(Encoding.UTF8.GetBytes("known packaged bytes"));
    }

    private static void Check(string path)
    {
        using (var file = EmbeddedRuntimeCache.OpenVerified(path, Bundled))
        using (var reader = new StreamReader(file))
            if (reader.ReadToEnd() != "known packaged bytes")
                throw new InvalidOperationException("Unexpected bytes returned by cache.");
    }

    public static void Main(string[] args)
    {
        string target = Path.Combine(args[0], "component.test");
        Check(target); // Clean installation.
        File.WriteAllText(target, "old cache");
        Check(target); // Legacy cache is repaired, not reused.
        using (var lockFile = File.Open(target, FileMode.Open, FileAccess.Read, FileShare.Read))
            Check(target); // An active copy is safe when the contents match.
        File.WriteAllText(target, "stale locked cache");
        bool blocked = false;
        using (var lockFile = File.Open(target, FileMode.Open, FileAccess.Read, FileShare.Read))
        {
            try { Check(target); }
            catch (IOException) { blocked = true; }
        }
        if (!blocked || File.ReadAllText(target) != "stale locked cache")
            throw new InvalidOperationException("Locked stale cache was reused or modified.");
        if (Directory.GetFiles(args[0], ".kt-runtime-*").Length != 0)
            throw new InvalidOperationException("Temporary cache artifacts remain.");
        Check(target);
        Console.WriteLine("Runtime cache checks passed: clean, stale, matching locked and stale locked.");
    }
}
'@

try {
    $testFile = Join-Path $work 'RuntimeCacheChecks.cs'
    $testExe = Join-Path $work 'RuntimeCacheChecks.exe'
    Set-Content -LiteralPath $testFile -Value $test -Encoding UTF8
    $compiler = Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'csc.exe'
    & $compiler /nologo /target:exe "/out:$testExe" $helper $testFile
    if ($LASTEXITCODE -ne 0) { throw 'Could not compile runtime cache checks.' }
    & $testExe $work
    if ($LASTEXITCODE -ne 0) { throw 'Runtime cache regression.' }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
