shader_type spatial;
// Fait disparaître les cubes des yeux d'origine (remplacés par LookEyes) : surface réduite à un point.

void vertex() {
	VERTEX = vec3(0.0);
}
