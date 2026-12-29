# Compile le moteur voix -> texte et le range, avec ses DLL et licences, dans un dossier.
#   powershell -ExecutionPolicy Bypass -File tools/voix/moteur/compiler.ps1 [-Dest build/voix]
# build/voix : utilisé par le jeu lancé depuis l'éditeur. Versions publiées : dossier « voix » à côté de Horreur.exe.
# Prérequis : Visual Studio 2022 ou plus récent avec les outils C++. sherpa-onnx est téléchargé (version et empreinte fixées).
param([string]$Dest = "")
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$root = (Resolve-Path (Join-Path $PSScriptRoot "../../..")).Path
if (-not $Dest) { $Dest = Join-Path $root "build/voix" }
$Dest = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Dest)

$version = "2.0.4"
$name = "sherpa-onnx-v$version-win-x64-shared-MT-Release-no-tts"
$sha = "156c0bc9d11c2e487988af145b1884e52b407930e4fbe5f0ff16fb65c7a639a8"
$cache = Join-Path $root "build/voix_cache"
New-Item -ItemType Directory -Force $cache, $Dest | Out-Null
$ignore = Join-Path $root "build/.gdignore"   # Godot n'a rien à importer ici.
if (-not (Test-Path $ignore)) { New-Item -ItemType File $ignore | Out-Null }

$archive = Join-Path $cache "$name.tar.bz2"
if (-not (Test-Path $archive) -or (Get-FileHash $archive -Algorithm SHA256).Hash -ne $sha) {
    Invoke-WebRequest -UseBasicParsing "https://github.com/k2-fsa/sherpa-onnx/releases/download/v$version/$name.tar.bz2" -OutFile $archive
    if ((Get-FileHash $archive -Algorithm SHA256).Hash -ne $sha) { throw "Archive sherpa-onnx inattendue (empreinte)." }
}
$lib = Join-Path $cache $name
if (-not (Test-Path (Join-Path $lib "lib/sherpa-onnx-c-api.lib"))) {
    & "$env:SystemRoot\System32\tar.exe" -xjf $archive -C $cache
    if ($LASTEXITCODE -ne 0) { throw "Extraction ratée." }
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw "Outils C++ de Visual Studio introuvables." }
$bat = Join-Path $cache "compiler.bat"
@"
@echo off
call "$vs\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
cl /nologo /std:c++17 /O2 /MT /EHsc /utf-8 /W3 /I "$lib\include" "$PSScriptRoot\moteur_voix.cpp" /Fo"$cache\\" /Fe"$Dest\moteur_voix.exe" /link /LIBPATH:"$lib\lib" sherpa-onnx-c-api.lib
"@ | Set-Content -Encoding Default $bat
& $env:ComSpec /c "`"$bat`""
if ($LASTEXITCODE -ne 0) { throw "Compilation ratée." }
Copy-Item (Join-Path $lib "lib/sherpa-onnx-c-api.dll"), (Join-Path $lib "lib/onnxruntime.dll") $Dest -Force
Copy-Item (Join-Path $PSScriptRoot "LICENCES.txt") $Dest -Force
Write-Host "Moteur prêt : $Dest"
