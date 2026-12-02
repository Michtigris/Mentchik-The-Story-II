# Bot d'equilibrage : combat le boss des niveaux 1 a 7 sans gemme et affiche duree + coups recus.
# Dure environ 10 minutes. La vraie sauvegarde n'est pas touchee.
# Usage : .\tools\run_balance.ps1
$Root = Split-Path -Parent $PSScriptRoot
$Godot = Join-Path $Root "godot_bin\Godot_v4.2.2-stable_win64_console.exe"
$env:MENTCHIK_TEST = "1"
& $Godot --headless --path $Root "res://tools/tests/balance_bot.tscn" 2>&1 |
	Where-Object { $_ -match "^niveau|^\d \||SCRIPT ERROR|Refus|at: [_a-z]" }
Remove-Item Env:MENTCHIK_TEST
