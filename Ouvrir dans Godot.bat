@echo off
rem Ouvre Mentchik The Story II dans l'éditeur Godot fourni avec le projet.
start "" "%~dp0godot_bin\Godot_v4.2.2-stable_win64.exe" --path "%~dp0." -e
