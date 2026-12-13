// Yeux des monstres procéduraux : ils reflètent la lampe (tapetum), ils ne brillent pas.
// Le reflet suit l'exposition lissée (PMEyeGlow) et l'alignement regard / normale de l'œil ;
// l'émission est bornée sous le seuil HDR du bloom : plus de flash plein écran.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 albedo_color : source_color = vec3(0.1, 0.05, 0.03);
uniform vec3 eye_color : source_color = vec3(1.0, 0.6, 0.2);
uniform float idle_energy = 0.08;     // lueur propre, dans le noir
uniform float reflect_energy = 0.0;   // reflet courant (lissé côté CPU)
uniform float sharpness = 3.0;        // netteté du reflet selon l'alignement
uniform float emission_cap = 0.95;    // plafond absolu de l'énergie
uniform float eye_roughness = 0.38;
uniform float eye_specular = 0.45;

void fragment() {
	// Alignement de la normale avec la direction de vue : le reflet est fort quand on regarde
	// l'œil de face (la lampe d'un joueur est près de ses yeux), nul de profil.
	float align = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), sharpness);
	float energy = min(idle_energy + reflect_energy * align, emission_cap);
	ALBEDO = albedo_color;
	ROUGHNESS = eye_roughness;
	SPECULAR = eye_specular;
	EMISSION = eye_color * energy;
}
