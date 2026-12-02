# Lance les tests automatiques du jeu (sans fenetre).
# Utilise une sauvegarde de test : la vraie sauvegarde n'est jamais touchee.
# Usage : .\tools\run_tests.ps1
$Root = Split-Path -Parent $PSScriptRoot
$Godot = Join-Path $Root "godot_bin\Godot_v4.2.2-stable_win64_console.exe"
$env:MENTCHIK_TEST = "1"
& $Godot --headless --path $Root "res://tools/tests/test_all.tscn" --quit-after 90000 2>&1 |
	Where-Object { $_ -match "^==|ECHEC|RESULTAT|SCRIPT ERROR|Refus|at: " }
$code = $LASTEXITCODE
Remove-Item Env:MENTCHIK_TEST
exit $code
