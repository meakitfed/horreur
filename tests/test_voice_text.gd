extends TestCase
## Voix -> texte (debug/voice_text) : une phrase de synthèse envoyée au rythme de la parole donne un texte
## provisoire puis définitif avec les deux moteurs. Ignoré si les moteurs ne sont pas installés.

const TIMEOUT: float = 90.0


func run(tree: SceneTree) -> void:
	var path: String = VoiceTextService.home().path_join("synthese/01_normal.wav")
	if not VoiceTextService.available() or not FileAccess.file_exists(path):
		print("moteurs absents : test ignoré")
		return
	var overlay := VoiceTextOverlay.new()
	tree.root.add_child(overlay)
	overlay.open()
	var ready: Dictionary[StringName, bool] = {}
	var partial: Dictionary[StringName, bool] = {}
	var final_text: Dictionary[StringName, String] = {}
	overlay.service.engine_state.connect(func(id: StringName, state: String, info: String) -> void:
		print("%s : %s (%s)" % [id, state, info])
		ready[id] = state == "prêt")
	overlay.service.text_received.connect(func(id: StringName, _n: int, text: String, final: bool, ms: int) -> void:
		print("%s %s %d ms : %s" % [id, "final" if final else "provisoire", ms, text])
		if final:
			final_text[id] = text
		else:
			partial[id] = true)
	await wait_real(tree, func() -> bool: return ready.size() == 2, TIMEOUT)
	check(ready.size() == 2 and not ready.values().has(false), "moteurs non prêts : %s" % ready)
	var pcm: PackedByteArray = AudioStreamWAV.load_from_file(path).data
	var step: int = VoiceTextService.RATE / 10 * 2  # 0,1 s.
	for i: int in range(0, pcm.size(), step):
		overlay.service.push_pcm16(pcm.slice(i, i + step))
		var next: int = Time.get_ticks_msec() + 100
		await wait_real(tree, func() -> bool: return Time.get_ticks_msec() >= next, 1.0)
	await wait_real(tree, func() -> bool: return final_text.size() == 2, 30.0)
	for id: StringName in VoiceTextOverlay.ENGINES:
		check(partial.has(id), "%s : aucun texte provisoire" % id)
		check(str(final_text.get(id, "")).to_lower().contains("porte de la cave"), "%s : texte inattendu « %s »" % [id, final_text.get(id, "")])
	overlay.close()
	overlay.queue_free()
	await tree.process_frame
