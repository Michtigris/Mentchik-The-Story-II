# Export Mentchik The Story II for browser, sync to web/ (Vercel root via GitHub).
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $Root

$Godot = Join-Path $Root "godot_bin\Godot_v4.2.2-stable_win64_console.exe"
$BuildDir = Join-Path $Root "build\web"
$WebDir = Join-Path $Root "web"
$OutHtml = Join-Path $BuildDir "index.html"

New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null
# Godot prints warnings on stderr; don't treat them as terminating errors.
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& $Godot --headless --path $Root --export-release "Web" $OutHtml 2>&1 | Out-Host
$exportCode = $LASTEXITCODE
$ErrorActionPreference = $prevEap
if ($exportCode -ne 0) { throw "Godot web export failed ($exportCode)" }
if (-not (Test-Path $OutHtml)) { throw "Web export missing output: $OutHtml" }

# Vide web/ mais garde le lien Vercel (.vercel, .env.local, .gitignore)
New-Item -ItemType Directory -Force -Path $WebDir | Out-Null
Get-ChildItem $WebDir -Force | Where-Object { $_.Name -notin @(".vercel", ".env.local", ".gitignore") } | Remove-Item -Recurse -Force
Copy-Item (Join-Path $BuildDir "*") -Destination $WebDir -Recurse -Force
Get-ChildItem $WebDir -Filter "*.import" -File -ErrorAction SilentlyContinue | Remove-Item -Force

$Coi = Join-Path $WebDir "coi-serviceworker.min.js"
if (-not (Test-Path $Coi)) {
	Invoke-WebRequest -Uri "https://raw.githubusercontent.com/gzuidhof/coi-serviceworker/master/coi-serviceworker.min.js" -OutFile $Coi -UseBasicParsing
}

# Favicon for browsers that ignore PNG engine icon / aggressive cache
Copy-Item (Join-Path $Root "img\icon.ico") (Join-Path $WebDir "favicon.ico") -Force
Copy-Item (Join-Path $Root "img\favicon.png") (Join-Path $WebDir "favicon.png") -Force -ErrorAction SilentlyContinue
# Icone ecran d'accueil iPhone : Godot la reencode et perd les coins arrondis, on remet l'originale (tools/make_icon.py)
Copy-Item (Join-Path $Root "img\icon_180.png") (Join-Path $WebDir "index.apple-touch-icon.png") -Force

$htmlPath = Join-Path $WebDir "index.html"
$html = Get-Content $htmlPath -Raw
$html = $html.Replace("href='index.apple-touch-icon.png'", "href='index.apple-touch-icon.png?v=4'")
# iPhone en paysage : le jeu remplit tout l'ecran, encoche comprise (sinon deux bandes noires sur les cotes).
# Le jeu lit les marges de l'encoche (tools/web_mobile.html) et y tient ses boutons et son HUD.
$html = $html.Replace('content="width=device-width, user-scalable=no"', 'content="width=device-width, user-scalable=no, viewport-fit=cover"')
$html = $html -replace "<title>[^<]*</title>", "<title>Mentchik The Story II</title>"
if ($html -notmatch "coi-serviceworker") {
	$html = $html -replace "<title>Mentchik The Story II</title>", "<title>Mentchik The Story II</title>`n`t`t<script src=`"coi-serviceworker.min.js`"></script>"
}
# Force Mentchik icons ahead of any leftover Godot defaults
$iconBlock = @"
<link rel="icon" href="favicon.ico?v=3" sizes="any" />
		<link rel="icon" type="image/png" href="index.icon.png?v=3" />
		<link rel="apple-touch-icon" href="index.apple-touch-icon.png?v=4" />
"@
if ($html -notmatch 'favicon\.ico\?v=') {
	$html = $html -replace "<head>", "<head>`n`t`t$iconBlock"
}
# Telephone : plein ecran + paysage au toucher, ecran "Tourne ton telephone" en portrait (tools/web_mobile.html)
$mobileBlock = [IO.File]::ReadAllText((Join-Path $Root "tools\web_mobile.html"))
# Page en francais : pas de barre "traduire de l'anglais" sur telephone
$html = $html -replace '<html lang="en">', '<html lang="fr" translate="no" class="notranslate">'
# Ecran d'accueil (iPhone surtout, ou le navigateur refuse le plein ecran) : le jeu s'ouvre en grand, a l'horizontale
@'
{
  "name": "Mentchik The Story II",
  "short_name": "Mentchik",
  "start_url": "./index.html",
  "scope": "./",
  "display": "fullscreen",
  "orientation": "landscape",
  "background_color": "#000000",
  "theme_color": "#000000",
  "icons": [
    { "src": "index.apple-touch-icon.png?v=4", "sizes": "180x180", "type": "image/png" },
    { "src": "index.icon.png", "sizes": "512x512", "type": "image/png" }
  ]
}
'@ | ForEach-Object { [IO.File]::WriteAllText((Join-Path $WebDir "manifest.json"), $_) }
if ($html -notmatch "mentchik-mobile") {
	$idx = $html.IndexOf("</head>")
	if ($idx -lt 0) { throw "index.html : </head> introuvable" }
	$html = $html.Substring(0, $idx) + $mobileBlock + $html.Substring($idx)
}
Set-Content -Path $htmlPath -Value $html -NoNewline

@'
{
  "headers": [
    {
      "source": "/(.*)",
      "headers": [
        { "key": "Cross-Origin-Opener-Policy", "value": "same-origin" },
        { "key": "Cross-Origin-Embedder-Policy", "value": "require-corp" },
        { "key": "Cross-Origin-Resource-Policy", "value": "same-origin" }
      ]
    },
    {
      "source": "/index.html",
      "headers": [
        { "key": "Cache-Control", "value": "no-cache" }
      ]
    }
  ]
}
'@ | ForEach-Object { [IO.File]::WriteAllText((Join-Path $WebDir "vercel.json"), $_) }

@'
/*
  Cross-Origin-Opener-Policy: same-origin
  Cross-Origin-Embedder-Policy: require-corp
  Cross-Origin-Resource-Policy: same-origin
'@ | ForEach-Object { [IO.File]::WriteAllText((Join-Path $WebDir "_headers"), $_) }

Write-Host "Web build synced to: $WebDir"
Write-Host "Push to GitHub to auto-deploy on Vercel (root directory = web)."
