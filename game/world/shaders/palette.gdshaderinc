// Every world color comes from res://art/palette.png: one row per ramp, darkest shade on the left.
// Recolor the world by editing that PNG. art_src/aseprite/make_palette.lua made the first version.
// The ramp numbers below must match the row order in that script.
global uniform sampler2D palette;

const int WATER = 0;
const int SKY = 1;
const int GRASS = 2;
const int EARTH = 3;
const int ROCK = 4;
const int FOREST = 5;
const int BARK = 6;
const int BLOSSOM = 7;
const int HAZE = 8;
const int ACCENT = 9;

// The Compatibility renderer writes shader colors straight to the screen, so the PNG's
// values are used as they are. Converting them to linear color made every color too dark.
vec3 pal(int ramp, int shade) {
	return texelFetch(palette, ivec2(shade, ramp), 0).rgb;
}
