param([ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
Push-Location $projectRoot
try {
    & powershell.exe -NoProfile -File (Join-Path $PSScriptRoot 'test-runtime-cache.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Runtime cache safety checks failed.' }
    $versionSource = Get-Content KTWirzade.Shared/Globals.cs -Raw
    $declared = [regex]::Match($versionSource, '(?m)^\s*public const string CurrentVersion = "([0-9]+\.[0-9]+\.[0-9]+)";\s*$')
    if (!$declared.Success) { throw 'Could not read CurrentVersion in Globals.cs.' }
    if ([string]::IsNullOrEmpty($Version)) { $Version = $declared.Groups[1].Value }
    if ($Version -cne $declared.Groups[1].Value) { throw 'Version mismatch in Globals.cs.' }
    $msbuildCommand = Get-Command msbuild -ErrorAction SilentlyContinue
    if ($msbuildCommand) { $buildTool = $msbuildCommand.Source }
    else {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
        $buildTool = & $vswhere -latest -products '*' -requires Microsoft.Component.MSBuild -find 'MSBuild/**/Bin/amd64/MSBuild.exe' | Select-Object -First 1
    }
    if (!$buildTool -or !(Test-Path -LiteralPath $buildTool)) { throw 'MSBuild not found.' }
    $helperDir = Join-Path $projectRoot 'Core/Helper/x64/Release'
    New-Item -ItemType Directory -Force $helperDir | Out-Null
    Copy-Item KTWirzade.GUI/src/Resources/client-helper.dll $helperDir -Force
    & $buildTool KT-Wirzade.sln /restore /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:PostBuildEvent= /v:minimal /nologo
    if ($LASTEXITCODE -ne 0) { throw 'Shared/CLI build failed.' }
    $shared = Join-Path $projectRoot 'KTWirzade.Shared/bin/x64/Release'
    & powershell.exe -NoProfile -File (Join-Path $PSScriptRoot 'test-update-checksums.ps1') -SharedAssembly (Join-Path $shared 'KTWirzade.Shared.dll')
    if ($LASTEXITCODE -ne 0) { throw 'Update checksum regression checks failed.' }
    $resources = Join-Path $projectRoot 'KTWirzade.GUI/src/Resources'
    Get-ChildItem $shared -Filter *.dll | Copy-Item -Destination $resources -Force
    Copy-Item KTWirzade.CLI/bin/x64/Release/KTWirzade.CLI.exe $resources -Force
    Copy-Item KTWirzade.CLI/bin/x64/Release/KTWirzade.CLI.exe.config $resources -Force
    dotnet build KTWirzade.GUI/src/KTWirzade.GUI.csproj -c Release -p:Platform=x64 -p:PostBuildEvent= --nologo
    if ($LASTEXITCODE -ne 0) { throw 'GUI build failed.' }

    $gui = Join-Path $projectRoot 'KTWirzade.GUI/src/bin/x64/Release/net4.8-windows'
    $artifactRoot = Join-Path $projectRoot 'artifacts'
    New-Item -ItemType Directory -Force $artifactRoot | Out-Null
    $singleExe = Join-Path $artifactRoot "KT-WIRZADE-v$Version-win-x64.exe"
    Copy-Item -LiteralPath (Join-Path $gui 'KTWirzade.GUI.exe') -Destination $singleExe -Force

    $expectedAssemblyVersion = [version]"$Version.0"
    $versionedFiles = @(
        (Join-Path $shared 'KTWirzade.Shared.dll'),
        (Join-Path $projectRoot 'KTWirzade.CLI/bin/x64/Release/KTWirzade.CLI.exe'),
        $singleExe
    )
    foreach ($component in $versionedFiles) {
        if ([Reflection.AssemblyName]::GetAssemblyName($component).Version -ne $expectedAssemblyVersion) {
            throw "Assembly version does not match $Version : $component"
        }
    }
    Write-Host "GUI, CLI and Shared assembly versions match: $Version."

    $actual = [Diagnostics.FileVersionInfo]::GetVersionInfo($singleExe).FileVersion
    if ($actual -notin @($Version, "$Version.0")) { throw "Stale executable: $actual" }
    if ((Get-Item -LiteralPath $singleExe).Length -lt 20MB) { throw 'Single-file executable is missing embedded resources.' }

    $requiredResources = @(
        'KTWirzade.GUI.Resources.KTWirzade.CLI.exe',
        'KTWirzade.GUI.Resources.KTWirzade.Shared.dll',
        'KTWirzade.GUI.Resources.FluentIcons.Common.dll',
        'KTWirzade.GUI.Resources.FluentIcons.WPF.dll',
        'KTWirzade.GUI.Resources.7z.dll'
    )
    $resourceList = & powershell.exe -NoProfile -Command "[Reflection.Assembly]::ReflectionOnlyLoadFrom('$($singleExe.Replace("'", "''"))').GetManifestResourceNames()"
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect embedded resources.' }
    foreach ($resource in $requiredResources) {
        if ($resourceList -notcontains $resource) { throw "Missing embedded resource: $resource" }
    }

    $jsonDll = Join-Path $shared 'System.Text.Json.dll'
    $cliJsonDll = Join-Path $projectRoot 'KTWirzade.CLI/bin/x64/Release/System.Text.Json.dll'
    if (!(Test-Path -LiteralPath $jsonDll) -or !(Test-Path -LiteralPath $cliJsonDll)) { throw 'Missing restored System.Text.Json runtime.' }
    $sharedJsonHash = (Get-FileHash -LiteralPath $jsonDll -Algorithm SHA256).Hash
    if ((Get-FileHash -LiteralPath $cliJsonDll -Algorithm SHA256).Hash -ne $sharedJsonHash) { throw 'CLI and shared JSON runtimes differ.' }
    if ([Reflection.AssemblyName]::GetAssemblyName($jsonDll).Version -lt [version]'10.0.0.16') { throw 'Stale System.Text.Json runtime.' }
    $exeForCheck = $singleExe.Replace("'", "''")
    $embeddedJsonHash = & powershell.exe -NoProfile -Command "[System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Reflection.Assembly]::ReflectionOnlyLoadFrom('$exeForCheck').GetManifestResourceStream('KTWirzade.GUI.Resources.System.Text.Json.dll'))).Replace('-', '')"
    if ($LASTEXITCODE -ne 0 -or $embeddedJsonHash -ne $sharedJsonHash) { throw 'GUI embeds a different System.Text.Json runtime.' }

    $digest = (Get-FileHash -LiteralPath $singleExe -Algorithm SHA256).Hash.ToLowerInvariant()
    $manifestPath = Join-Path $artifactRoot "KT-WIRZADE-v$Version-manifest.json"
    $sourceCommit = (& git rev-parse HEAD).Trim()
    $workingTreeChanges = @(& git status --short)
    [ordered]@{
        version = $Version
        sourceCommit = $sourceCommit
        workingTreeDirty = ($workingTreeChanges.Count -gt 0)
        workingTreeChanges = $workingTreeChanges
        file = [ordered]@{ name=(Split-Path $singleExe -Leaf); size=(Get-Item $singleExe).Length; sha256=$digest }
        singleExecutable = $true
        embeddedApplicationDependencies = $true
        targetFramework = '.NET Framework 4.8 (precisa estar instalado no Windows)'
        runtimeEmbedded = $false
    } | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 $manifestPath
    "$digest  $(Split-Path $singleExe -Leaf)" | Set-Content -Encoding ascii (Join-Path $artifactRoot 'SHA256SUMS.txt')
    Copy-Item (Join-Path $projectRoot 'licenses/7-Zip-26.06.txt') -Destination $artifactRoot -Force
    Write-Host "Single-file release verified: $singleExe"
} finally { Pop-Location }
)][string]$Version)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
Push-Location $projectRoot
try {
    & powershell.exe -NoProfile -File (Join-Path $PSScriptRoot 'test-runtime-cache.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Runtime cache safety checks failed.' }
    $versionSource = Get-Content KTWirzade.Shared/Globals.cs -Raw
    if ($versionSource -notmatch ('CurrentVersion = "' + [regex]::Escape($Version) + '"')) { throw 'Version mismatch in Globals.cs' }
    $msbuildCommand = Get-Command msbuild -ErrorAction SilentlyContinue
    if ($msbuildCommand) { $buildTool = $msbuildCommand.Source }
    else {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
        $buildTool = & $vswhere -latest -products '*' -requires Microsoft.Component.MSBuild -find 'MSBuild/**/Bin/amd64/MSBuild.exe' | Select-Object -First 1
    }
    if (!$buildTool -or !(Test-Path -LiteralPath $buildTool)) { throw 'MSBuild not found.' }
    $helperDir = Join-Path $projectRoot 'Core/Helper/x64/Release'
    New-Item -ItemType Directory -Force $helperDir | Out-Null
    Copy-Item KTWirzade.GUI/src/Resources/client-helper.dll $helperDir -Force
    & $buildTool KT-Wirzade.sln /restore /t:Rebuild /p:Configuration=Release /p:Platform=x64 /p:PostBuildEvent= /v:minimal /nologo
    if ($LASTEXITCODE -ne 0) { throw 'Shared/CLI build failed.' }
    $shared = Join-Path $projectRoot 'KTWirzade.Shared/bin/x64/Release'
    & powershell.exe -NoProfile -File (Join-Path $PSScriptRoot 'test-update-checksums.ps1') -SharedAssembly (Join-Path $shared 'KTWirzade.Shared.dll')
    if ($LASTEXITCODE -ne 0) { throw 'Update checksum regression checks failed.' }
    $resources = Join-Path $projectRoot 'KTWirzade.GUI/src/Resources'
    Get-ChildItem $shared -Filter *.dll | Copy-Item -Destination $resources -Force
    Copy-Item KTWirzade.CLI/bin/x64/Release/KTWirzade.CLI.exe $resources -Force
    Copy-Item KTWirzade.CLI/bin/x64/Release/KTWirzade.CLI.exe.config $resources -Force
    dotnet build KTWirzade.GUI/src/KTWirzade.GUI.csproj -c Release -p:Platform=x64 -p:PostBuildEvent= --nologo
    if ($LASTEXITCODE -ne 0) { throw 'GUI build failed.' }

    $gui = Join-Path $projectRoot 'KTWirzade.GUI/src/bin/x64/Release/net4.8-windows'
    $artifactRoot = Join-Path $projectRoot 'artifacts'
    New-Item -ItemType Directory -Force $artifactRoot | Out-Null
    $singleExe = Join-Path $artifactRoot "KT-WIRZADE-v$Version-win-x64.exe"
    Copy-Item -LiteralPath (Join-Path $gui 'KTWirzade.GUI.exe') -Destination $singleExe -Force

    $actual = [Diagnostics.FileVersionInfo]::GetVersionInfo($singleExe).FileVersion
    if ($actual -notin @($Version, "$Version.0")) { throw "Stale executable: $actual" }
    if ((Get-Item -LiteralPath $singleExe).Length -lt 20MB) { throw 'Single-file executable is missing embedded resources.' }

    $requiredResources = @(
        'KTWirzade.GUI.Resources.KTWirzade.CLI.exe',
        'KTWirzade.GUI.Resources.KTWirzade.Shared.dll',
        'KTWirzade.GUI.Resources.FluentIcons.Common.dll',
        'KTWirzade.GUI.Resources.FluentIcons.WPF.dll',
        'KTWirzade.GUI.Resources.7z.dll'
    )
    $resourceList = & powershell.exe -NoProfile -Command "[Reflection.Assembly]::ReflectionOnlyLoadFrom('$($singleExe.Replace("'", "''"))').GetManifestResourceNames()"
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect embedded resources.' }
    foreach ($resource in $requiredResources) {
        if ($resourceList -notcontains $resource) { throw "Missing embedded resource: $resource" }
    }

    $jsonDll = Join-Path $shared 'System.Text.Json.dll'
    $cliJsonDll = Join-Path $projectRoot 'KTWirzade.CLI/bin/x64/Release/System.Text.Json.dll'
    if (!(Test-Path -LiteralPath $jsonDll) -or !(Test-Path -LiteralPath $cliJsonDll)) { throw 'Missing restored System.Text.Json runtime.' }
    $sharedJsonHash = (Get-FileHash -LiteralPath $jsonDll -Algorithm SHA256).Hash
    if ((Get-FileHash -LiteralPath $cliJsonDll -Algorithm SHA256).Hash -ne $sharedJsonHash) { throw 'CLI and shared JSON runtimes differ.' }
    if ([Reflection.AssemblyName]::GetAssemblyName($jsonDll).Version -lt [version]'10.0.0.16') { throw 'Stale System.Text.Json runtime.' }
    $exeForCheck = $singleExe.Replace("'", "''")
    $embeddedJsonHash = & powershell.exe -NoProfile -Command "[System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([Reflection.Assembly]::ReflectionOnlyLoadFrom('$exeForCheck').GetManifestResourceStream('KTWirzade.GUI.Resources.System.Text.Json.dll'))).Replace('-', '')"
    if ($LASTEXITCODE -ne 0 -or $embeddedJsonHash -ne $sharedJsonHash) { throw 'GUI embeds a different System.Text.Json runtime.' }

    $digest = (Get-FileHash -LiteralPath $singleExe -Algorithm SHA256).Hash.ToLowerInvariant()
    $manifestPath = Join-Path $artifactRoot "KT-WIRZADE-v$Version-manifest.json"
    $sourceCommit = (& git rev-parse HEAD).Trim()
    $workingTreeChanges = @(& git status --short)
    [ordered]@{
        version = $Version
        sourceCommit = $sourceCommit
        workingTreeDirty = ($workingTreeChanges.Count -gt 0)
        workingTreeChanges = $workingTreeChanges
        file = [ordered]@{ name=(Split-Path $singleExe -Leaf); size=(Get-Item $singleExe).Length; sha256=$digest }
        singleExecutable = $true
        embeddedApplicationDependencies = $true
        targetFramework = '.NET Framework 4.8 (precisa estar instalado no Windows)'
        runtimeEmbedded = $false
    } | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 $manifestPath
    "$digest  $(Split-Path $singleExe -Leaf)" | Set-Content -Encoding ascii (Join-Path $artifactRoot 'SHA256SUMS.txt')
    Copy-Item (Join-Path $projectRoot 'licenses/7-Zip-26.06.txt') -Destination $artifactRoot -Force
    Write-Host "Single-file release verified: $singleExe"
} finally { Pop-Location }
