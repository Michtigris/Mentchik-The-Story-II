# Publie un exe du jeu en "Release" GitHub, pour la mise a jour automatique de l'app Windows.
# Les apps deja installees verront cette version au prochain lancement et proposeront de l'installer.
#
# Usage : .\tools\publish_release.ps1            (publie le dernier build/Mentchik The Story II_vNN.exe)
#         .\tools\publish_release.ps1 -Version 102
#
# Ne pousse aucun code : seule une Release (nommee vNN, exe en piece jointe) est creee sur GitHub.
# Donc pas de deploiement Vercel. Demande "gh" connecte au compte du depot.

param([int]$Version = 0)
$ErrorActionPreference = "Stop"
$Repo = "Michtigris/Mentchik-The-Story-II"
$Root = Split-Path -Parent $PSScriptRoot
$BuildDir = Join-Path $Root "build"

if ($Version -le 0) {
    Get-ChildItem -Path $BuildDir -Filter "*_v*.exe" | ForEach-Object {
        if ($_.Name -match 'Mentchik The Story II_v(\d+)\.exe$' -and [int]$Matches[1] -gt $Version) { $Version = [int]$Matches[1] }
    }
}
$Exe = Join-Path $BuildDir "Mentchik The Story II_v$Version.exe"
if ($Version -le 0 -or -not (Test-Path -LiteralPath $Exe)) {
    Write-Error "Exe introuvable : $Exe"
    exit 1
}

$latest = ""
try { $latest = (& gh release view --repo $Repo --json tagName --jq .tagName 2>$null) } catch {}
if ($latest) { Write-Host "Version publiee actuellement : $latest" } else { Write-Host "Aucune version publiee pour l'instant." }
$sizeMb = [math]::Round((Get-Item -LiteralPath $Exe).Length / 1MB, 1)
$answer = Read-Host "Publier v$Version ($sizeMb Mo) pour tous les joueurs ? (o/n)"
if ($answer -notmatch '^[oOyY]') { Write-Host "Annule."; exit 0 }

# Nom sans espaces pour la piece jointe (GitHub remplace les espaces).
$TempDir = Join-Path $env:TEMP "MentchikRelease"
New-Item -ItemType Directory -Force -Path $TempDir | Out-Null
$Asset = Join-Path $TempDir "Mentchik-The-Story-II.exe"
Copy-Item -LiteralPath $Exe -Destination $Asset -Force

$tag = "v$Version"
$exists = $false
& gh release view $tag --repo $Repo *> $null
if ($LASTEXITCODE -eq 0) { $exists = $true }
if ($exists) {
    & gh release upload $tag $Asset --repo $Repo --clobber
    & gh release edit $tag --repo $Repo --latest
} else {
    & gh release create $tag $Asset --repo $Repo --title "Mentchik The Story II - V $Version" --notes "Version $Version de l'app Windows." --latest
}
if ($LASTEXITCODE -ne 0) { Write-Error "Publication echouee (code $LASTEXITCODE)."; exit $LASTEXITCODE }
Remove-Item -LiteralPath $Asset -Force -ErrorAction SilentlyContinue
Write-Host "OK : v$Version publiee. https://github.com/$Repo/releases/tag/$tag"
