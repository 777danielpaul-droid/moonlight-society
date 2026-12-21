class_name LightBudget
extends Node
## Zentrales Licht-Budget: blendet weit von der Kamera entfernte Punkt- und Spotlichter automatisch aus.
##
## Die Stadt hat rund 160 Punkt-/Spotlichter. Jedes Licht kostet die Grafikkarte Zeit, auch wenn es weit weg
## ist und kaum etwas beleuchtet, das man sieht (gemessen in der Nachtszene: Fade an statt aus = ca. 2 ms weniger pro Frame).
## Der Entfernungs-Fade ist ein Renderer-Feature: Lichter jenseits von fade_begin + fade_length (Abstand zur
## Kamera) werden nicht mehr berechnet, dazwischen blenden sie weich aus. Nahe Lichter bleiben unveraendert.
##
## Lichter, die selbst distance_fade_enabled setzen (z. B. Restaurant, KI-Scheinwerfer), werden nicht angefasst.
## Lichter mit dem Meta-Eintrag "no_distance_fade" ebenfalls nicht.

## Abstand zur Kamera (m), ab dem ein Licht ausblendet. Wird vom GraphicsTuner je nach Grafik-Preset gesetzt.
var fade_begin := 90.0
## Laenge des weichen Ausblendens (m). Ab fade_begin + fade_length ist das Licht komplett aus.
var fade_length := 30.0

var _tuned: Array[Light3D] = []
var _enabled := true


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_scan(get_tree().root)


func _scan(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children():
		_scan(c)


func _on_node_added(n: Node) -> void:
	if not (n is OmniLight3D or n is SpotLight3D):
		return
	var l := n as Light3D
	if l.distance_fade_enabled or l.has_meta("no_distance_fade"):
		return # eigene Einstellung des Lichts respektieren
	l.distance_fade_begin = fade_begin
	l.distance_fade_length = fade_length
	l.distance_fade_enabled = _enabled
	_tuned.append(l)


## Aendert die Reichweite fuer alle vom Budget gesteuerten Lichter (auch bereits vorhandene) und fuer neue.
func set_distances(begin: float, length: float) -> void:
	fade_begin = begin
	fade_length = length
	var alive: Array[Light3D] = []
	for l in _tuned:
		if is_instance_valid(l):
			l.distance_fade_begin = begin
			l.distance_fade_length = length
			alive.append(l)
	_tuned = alive


## Schaltet den automatischen Fade fuer alle bisher angepassten Lichter ein oder aus (fuer Messungen und Debugging).
func set_enabled(on: bool) -> void:
	_enabled = on
	var alive: Array[Light3D] = []
	for l in _tuned:
		if is_instance_valid(l):
			l.distance_fade_enabled = on
			alive.append(l)
	_tuned = alive


func tuned_count() -> int:
	return _tuned.size()
