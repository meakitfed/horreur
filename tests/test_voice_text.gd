extends TestCase
## Voix -> texte (net/voice/text) : réglage enregistré ; phrase de synthèse (voix française de Windows) envoyée
## au rythme de la parole -> texte provisoire puis définitif, coupé à la pause sans arrêt du son ; panneau
## caché par défaut ; modèle dans un dossier accentué, arrêt du moteur.
## La partie moteur est ignorée s'il n'est pas compilé, ou sans modèle ni voix française.

const PHRASE: String = "Il y a quelque chose derrière la porte de la cave."


func run(tree: SceneTree) -> void:
	_test_setting()
	await _test_overlay(tree)
	if not SpeechEngine.available() or not SpeechModel.installed():
		print("moteur ou modèle absent : transcription non testée")
		return
	var pcm: PackedByteArray = _speak()
	if pcm.is_empty():
		print("pas de voix française Windows : transcription non testée")
		return
	await _test_engine(tree, pcm)


func _test_setting() -> void:
	var path: String = "user://test_voice_text.cfg"
	var before: bool = Settings.voice_text
	Settings.voice_text = true
	Settings.save_settings(path)
	Settings.voice_text = false
	Settings.load_settings(path)
	check(Settings.voice_text, "option voix vers texte mal relue")
	DirAccess.remove_absolute(path)
	Settings.voice_text = before


func _test_overlay(tree: SceneTree) -> void:
	var before: Array[bool] = [Settings.voice_text, Settings.voice_text_shown]
	Settings.voice_text = false
	Settings.voice_text_shown = false
	var overlay := VoiceTextOverlay.new()
	tree.root.add_child(overlay)
	var voice: VoiceText = VoiceText.shared(tree)
	await tree.process_frame
	voice.set_process(false)  # Pas de vrai moteur ici.
	var panel: Control = overlay.get(&"_panel")
	Settings.voice_text = true
	await tree.process_frame
	await tree.process_frame
	check(not panel.visible, "texte affiché sans l'option")
	Settings.voice_text_shown = true
	var said: Array[String] = []
	voice.phrase_said.connect(func(text: String) -> void: said.append(text))
	voice.call(&"_on_text", 0, "bonjour", false, 10)
	voice.call(&"_on_text", 0, "bonjour à tous", true, 10)
	await tree.process_frame
	await tree.process_frame
	check(panel.visible, "texte caché malgré l'option")
	check((overlay.get(&"_text") as Label).text == "bonjour à tous", "texte affiché inattendu")
	check(said == ["bonjour à tous"], "phrase_said : %s" % [said])
	Settings.voice_text = before[0]
	Settings.voice_text_shown = before[1]
	overlay.queue_free()
	voice.queue_free()
	await tree.process_frame


func _speak() -> PackedByteArray:
	var wav: String = ProjectSettings.globalize_path("user://test_voice_text.wav")
	var script: String = ("Add-Type -AssemblyName System.Speech; $s=New-Object System.Speech.Synthesis.SpeechSynthesizer;"
			+ "$s.SelectVoiceByHints('NotSet','NotSet',0,[Globalization.CultureInfo]'fr-FR'); if($s.Voice.Culture.Name -ne 'fr-FR'){exit 1};"
			+ "$f=New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(16000,'Sixteen','Mono');"
			+ "$s.SetOutputToWaveFile('%s',$f); $s.Speak('%s'); $s.Dispose()") % [wav, PHRASE]
	if OS.execute("powershell", ["-NoProfile", "-Command", script]) != 0:
		return PackedByteArray()
	var pcm: PackedByteArray = AudioStreamWAV.load_from_file(wav).data
	DirAccess.remove_absolute(wav)
	return pcm


func _test_engine(tree: SceneTree, pcm: PackedByteArray) -> void:
	# Lien vers le modèle, sous un nom accentué (dossiers utilisateur français).
	var dir: String = "user://voix/essai_é"
	var link: String = ProjectSettings.globalize_path(dir)
	OS.execute("cmd", ["/c", "mklink", "/J", link.replace("/", "\\"), ProjectSettings.globalize_path(SpeechModel.DIR).replace("/", "\\")])
	check(SpeechModel.installed(dir), "modèle non vu par le dossier accentué")
	var engine := SpeechEngine.new()
	tree.root.add_child(engine)
	var texts: Array[String] = []
	var finals: Array[String] = []
	engine.text_received.connect(func(_n: int, text: String, final: bool, ms: int) -> void:
		print("%s %d ms : %s" % ["final" if final else "provisoire", ms, text])
		(finals if final else texts).append(text))
	engine.failed.connect(func(message: String) -> void: check(false, message))
	check(engine.start(dir) == "", "moteur non démarré")
	await wait_real(tree, func() -> bool: return engine.is_ready, 30.0)
	check(engine.is_ready, "moteur jamais prêt")
	var step: int = SpeechEngine.RATE / 10 * 2  # 0,1 s.
	# Deux fois la phrase, un silence entre les deux, sans jamais arrêter le son : deux phrases.
	var silence := PackedByteArray()
	silence.resize(SpeechEngine.RATE * 2)  # 1 s.
	pcm = pcm + silence + pcm
	for i: int in range(0, pcm.size(), step):
		engine.push_pcm16(pcm.slice(i, i + step))
		var next: int = Time.get_ticks_msec() + 100
		await wait_real(tree, func() -> bool: return Time.get_ticks_msec() >= next, 1.0)
	await wait_real(tree, func() -> bool: return finals.size() >= 2, 10.0)
	check(texts.size() >= 3, "texte provisoire absent ou trop rare (%d)" % texts.size())
	check(finals.size() == 2 and finals.all(func(t: String) -> bool: return t.to_lower().contains("porte de la cave")), "texte inattendu : %s" % [finals])
	var pid: int = int(engine.get(&"_pid"))
	engine.queue_free()
	await wait_real(tree, func() -> bool: return not OS.is_process_running(pid), 5.0)
	check(not OS.is_process_running(pid), "le moteur survit au jeu")
	DirAccess.remove_absolute(dir)  # Retire le lien, pas le modèle.
	check(SpeechModel.installed(), "le modèle a disparu avec le lien")
