extends Node
## Mise à jour de l'app Windows.
## Au lancement : on demande à GitHub la dernière version publiée (une « Release » du dépôt du jeu,
## nommée vNN, avec l'exe en pièce jointe). Plus récente que la nôtre → signal `update_found`.
## Pas d'internet, réponse lente ou bizarre → rien du tout, en silence ; le jeu n'attend jamais.
## Installer : l'exe est téléchargé dans le dossier temporaire de Windows, puis un petit script PowerShell
## attend que le jeu soit fermé, remplace l'exe et le relance. La sauvegarde (user://) n'est jamais touchée.
## Désactivé sur la version web (toujours à jour), dans l'éditeur et pendant les tests.

const BuildVersion = preload("res://scripts/core/BuildVersion.gd")

const RELEASE_API := "https://api.github.com/repos/Michtigris/Mentchik-The-Story-II/releases/latest"
const CHECK_TIMEOUT := 5.0
const MIN_EXE_BYTES := 1000000

signal update_found(local_version: int, remote_version: int)
signal download_progress(ratio: float)
signal download_failed
signal installing

enum State { IDLE, CHECKING, SILENT, FOUND, DOWNLOADING, INSTALLING, FAILED }

var state := State.IDLE
var local_version := BuildVersion.NUMBER
var remote_version := 0
var download_url := ""
var _http: HTTPRequest
var _download_path := ""

## Seule l'app Windows exportée se met à jour (pas le web, pas l'éditeur, pas les tests, pas une version sans numéro).
static func is_supported() -> bool:
	if OS.has_feature("web") or not OS.has_feature("windows") or not OS.has_feature("template"):
		return false
	if OS.has_environment("MENTCHIK_TEST"):
		return false
	return BuildVersion.NUMBER > 0

## « v102 », « V 102 », « 102 » → 102 ; tout le reste → 0.
static func parse_version(text: String) -> int:
	var t := text.strip_edges()
	if t.begins_with("v") or t.begins_with("V"):
		t = t.substr(1).strip_edges()
	if t.is_empty() or not t.is_valid_int():
		return 0
	return maxi(0, t.to_int())

## On ne propose que plus récent que ce qu'on a (jamais de retour en arrière vers une vieille version).
static func should_offer(local: int, remote: int) -> bool:
	return local > 0 and remote > 0 and remote > local

## Réponse de l'API GitHub → { "version": NN, "url": lien de l'exe } ; {} si elle est inutilisable.
static func parse_release(body: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(body) != OK:
		return {}
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var version := parse_version(str(data.get("tag_name", "")))
	if version <= 0:
		return {}
	var assets = data.get("assets", [])
	if typeof(assets) != TYPE_ARRAY:
		return {}
	for asset in assets:
		if typeof(asset) != TYPE_DICTIONARY:
			continue
		var name := str(asset.get("name", "")).to_lower()
		var url := str(asset.get("browser_download_url", ""))
		if name.ends_with(".exe") and url.begins_with("https://"):
			return {"version": version, "url": url}
	return {}

func check() -> void:
	if state != State.IDLE:
		return
	state = State.CHECKING
	_http = HTTPRequest.new()
	_http.timeout = CHECK_TIMEOUT
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_check_completed)
	var err := _http.request(RELEASE_API, ["User-Agent: Mentchik-Updater", "Accept: application/vnd.github+json"])
	if err != OK:
		_go_silent()

## Tout échec (hors ligne, délai dépassé, page d'erreur, réponse illisible) → silence.
func _on_check_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if state != State.CHECKING:
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_go_silent()
		return
	var info := parse_release(body.get_string_from_utf8())
	if info.is_empty() or not should_offer(local_version, int(info["version"])):
		_go_silent()
		return
	remote_version = int(info["version"])
	download_url = str(info["url"])
	state = State.FOUND
	_free_http()
	update_found.emit(local_version, remote_version)

func _go_silent() -> void:
	state = State.SILENT
	_free_http()

func _free_http() -> void:
	if _http != null and is_instance_valid(_http):
		_http.cancel_request()
		_http.queue_free()
	_http = null

# ------------------------------------------------------------------ installation
func start_download() -> void:
	if state != State.FOUND and state != State.FAILED:
		return
	var temp_dir := OS.get_environment("TEMP")
	if temp_dir.is_empty():
		temp_dir = OS.get_cache_dir()
	temp_dir = temp_dir.path_join("MentchikUpdate")
	DirAccess.make_dir_recursive_absolute(temp_dir)
	_download_path = temp_dir.path_join("Mentchik The Story II_v%d.exe" % remote_version)
	state = State.DOWNLOADING
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.download_file = _download_path
	add_child(_http)
	_http.request_completed.connect(_on_download_completed)
	if _http.request(download_url, ["User-Agent: Mentchik-Updater"]) != OK:
		_fail()

func cancel_download() -> void:
	if state == State.DOWNLOADING:
		_free_http()
		DirAccess.remove_absolute(_download_path)
		state = State.FOUND

func _process(_delta: float) -> void:
	if state == State.DOWNLOADING and _http != null:
		var total := _http.get_body_size()
		if total > 0:
			download_progress.emit(clampf(float(_http.get_downloaded_bytes()) / float(total), 0.0, 1.0))

func _on_download_completed(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if state != State.DOWNLOADING:
		return
	_free_http()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not is_valid_exe(_download_path):
		_fail()
		return
	_install()

## Un vrai exe Windows : assez gros et commence par « MZ » (pas une page d'erreur enregistrée à sa place).
static func is_valid_exe(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var ok := f.get_length() >= MIN_EXE_BYTES and f.get_buffer(2) == PackedByteArray([0x4D, 0x5A])
	f.close()
	return ok

func _fail() -> void:
	_free_http()
	if not _download_path.is_empty():
		DirAccess.remove_absolute(_download_path)
	state = State.FAILED
	download_failed.emit()

## Le script attend la fermeture du jeu, met l'ancien exe de côté, pose le nouveau, relance.
## En cas d'échec il remet l'ancien exe : on ne se retrouve jamais sans jeu.
const INSTALL_SCRIPT := """param([int]$GamePid, [string]$Source, [string]$Target)
try { Wait-Process -Id $GamePid -Timeout 60 -ErrorAction Stop } catch {}
$old = "$Target.old"
$ok = $false
for ($i = 0; $i -lt 40 -and -not $ok; $i++) {
	try {
		if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction Stop }
		Move-Item -LiteralPath $Target -Destination $old -Force -ErrorAction Stop
		try {
			Move-Item -LiteralPath $Source -Destination $Target -Force -ErrorAction Stop
			$ok = $true
		} catch {
			Move-Item -LiteralPath $old -Destination $Target -Force
			throw
		}
	} catch { Start-Sleep -Milliseconds 500 }
}
if ($ok) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
Start-Process -FilePath $Target
"""

func _install() -> void:
	var script_path := _download_path.get_base_dir().path_join("install_update.ps1")
	var f := FileAccess.open(script_path, FileAccess.WRITE)
	if f == null:
		_fail()
		return
	f.store_string(INSTALL_SCRIPT)
	f.close()
	var target := OS.get_executable_path().replace("/", "\\")
	var args := PackedStringArray([
		"-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
		"-File", script_path.replace("/", "\\"),
		"-GamePid", str(OS.get_process_id()),
		"-Source", _download_path.replace("/", "\\"),
		"-Target", target,
	])
	if OS.create_process("powershell.exe", args) <= 0:
		_fail()
		return
	state = State.INSTALLING
	installing.emit()
	get_tree().quit()
