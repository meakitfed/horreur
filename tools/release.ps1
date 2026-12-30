# Publie une version jouable sur GitHub Releases.
#   powershell -ExecutionPolicy Bypass -File tools/release.ps1 0.1.1
# Étapes : version dans project.godot -> commit + tag vX.Y.Z -> export Windows (headless)
# -> mondes précalculés (refaits seulement si core/ ou procgen/ a changé)
# -> zip (Horreur.exe, Horreur.pck, DLL Steam) -> push + gh release create.
# Prérequis : godot dans le PATH (ou $env:GODOT), gh connecté, arbre git propre.
param(
    [Parameter(Mandatory = $true)][string]$Version,
    [string]$Notes = ""
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Version attendue : X.Y.Z (reçu : $Version)" }
$tag = "v$Version"
$godot = if ($env:GODOT) { $env:GODOT } else { "godot" }

$dirty = git status --porcelain
if ($dirty) { throw "Des modifications ne sont pas commitées : commit d'abord." }
if (git tag --list $tag) { throw "Le tag $tag existe déjà." }

# 1. Version
$proj = Get-Content project.godot -Raw -Encoding UTF8
$proj = $proj -replace 'config/version="[^"]*"', "config/version=""$Version"""
[System.IO.File]::WriteAllText((Join-Path $root "project.godot"), $proj, (New-Object System.Text.UTF8Encoding $false))
git add project.godot
if (git diff --cached --name-only) { git commit -m "Version $Version" | Out-Null }
git tag $tag

# 2. Export
$build = Join-Path $root "build"
$out = Join-Path $build "Horreur-$tag"
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
New-Item -ItemType Directory -Force $out | Out-Null
# godot.exe est une application graphique : sans -Wait, PowerShell n'attendrait pas la fin de l'export.
$exportArgs = @("--headless", "--path", ".", "--export-release", "Windows Desktop", (Join-Path $out "Horreur.exe"))
$proc = Start-Process -FilePath $godot -ArgumentList ($exportArgs | ForEach-Object { if ($_ -match ' ') { '"' + $_ + '"' } else { $_ } }) -Wait -NoNewWindow -PassThru
if ($proc.ExitCode -ne 0) { throw "Export raté (code $($proc.ExitCode))." }
if (-not (Test-Path (Join-Path $out "Horreur.exe"))) { throw "Export raté : Horreur.exe absent." }
if (-not (Test-Path (Join-Path $out "steam_api64.dll"))) {
    Copy-Item "addons/godotsteam/win64/steam_api64.dll" $out
}
& (Join-Path $PSScriptRoot "voix/moteur/compiler.ps1") -Dest (Join-Path $out "voix")
$mondes = Start-Process -FilePath $godot -ArgumentList "--headless", "--path", ".", "--fixed-fps", "1000", "-s", "res://tools/mondes/calculer.gd" -Wait -NoNewWindow -PassThru
if ($mondes.ExitCode -ne 0) { throw "Calcul des mondes raté (code $($mondes.ExitCode))." }
New-Item -ItemType Directory -Force (Join-Path $out "mondes") | Out-Null
Copy-Item (Join-Path $build "mondes/*") (Join-Path $out "mondes") -Include "*.monde", "version.txt"
@"
Horreur $tag
1. Lance Steam et connecte-toi.
2. Lance Horreur.exe.
3. Héberger une partie, puis inviter un ami (bouton du lobby ou Maj+Tab).
   Ou : Rejoindre un ami / accepter l'invitation Steam.
Steam affiche « Spacewar » comme jeu en cours : c'est normal (App ID de test 480).
"@ | Set-Content -Encoding UTF8 (Join-Path $out "LISEZMOI.txt")

$zip = Join-Path $build "Horreur-$tag-windows.zip"
if (Test-Path $zip) { Remove-Item -Force $zip }
Compress-Archive -Path (Join-Path $out "*") -DestinationPath $zip

# 3. Publication
git push
git push origin $tag
if (-not $Notes) { $Notes = "Horreur $tag (Windows). Dézipper, lancer Steam, puis Horreur.exe." }
gh release create $tag $zip --title "Horreur $tag" --notes $Notes
Write-Host "Publié : $tag -> $zip"
