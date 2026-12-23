extends RefCounted
## Shared palette ramps for the living banks and the field cards.
## Dots are transparent.
## Palette order: outline, shadow, midtone, sunlit edge, highlight, two accent colors.
const GREENS := "163733 265440 50823b 93bb46 d2de6b 376b45 76ad45"
const FLOWERS := [
	["5c513b a59476 e9d6b0 fff3d7 fffff6 e9912c ffd951",
	 "564345 ae8f84 e6cbbb fff6de ffffff d96b2b ffb450",
	 "635136 cd9f51 f8ce76 ffe191 fff4bd a35120 f4962f",
	 "553443 b4616c e79e95 ffcba4 fff0c3 9e493a ffd143"],
	["472f46 8b3c50 c45365 f57c6e ffc18e d08c2a ffdb69",
	 "4e2a44 94326c cc4980 f477a0 ffb4b9 dd8f41 fcd452",
	 "584d56 a07386 d69ea1 f5cfbc fff4db d59244 f1ba44",
	 "4b353a aa4d2e de7738 ffab50 ffe897 f2a336 ffffba"],
	["272643 513f86 8361bf ae86ef e2caff f59528 ffdf69",
	 "352848 763d91 a65fba dc8ae4 ffcbf4 e18d3b ffea88",
	 "59343d 9c3f4d dc6949 f5984e ffe092 ffd536 fffbcc",
	 "20224d 43459f 5c6ddd 8ea9ff d5dcff eba22b ffe65a"]
]
const VISITORS := [
	["331f33 993327 f07029 ffb337 fff08b eec879 fff6ec",
	 "171e3b 3748a4 3280d0 5ec9f6 b1ffff e7d78f fff9d4",
	 "102335 245a60 24ac88 69eda9 ddffab edd675 fffeed",
	 "271834 85264c e9455a ff785d ffd891 f5d68a ffffe1"],
	["382533 a85e27 ec9b23 ffce32 fff1a5 91d5d9 edffff",
	 "321e35 863827 d56132 f89138 ffdda0 afcce9 ffffff",
	 "211e34 867389 c6aeae f2d5b4 fffad5 9acbec ffffff",
	 "22252f 777127 cebb2c f3eb47 ffffba a5e4ec ffffff"],
	["122d36 11575c 20ae83 59efb3 d7ffbd 8ccfcb e1fff1",
	 "291a3f 604199 9773db e38cff f7edff deaee7 fff6fd",
	 "3a1c39 943540 d55841 ff8a32 ffea57 fbd5a4 fff7e0",
	 "131d39 2746a1 158ddf 44dbff afffff 7dc1fa e4ffff"]
]

# The collectible field cards retain the original flat miniature artwork.
const ROSETTE := [
	".44....3....",
	"..334..34...",
	"..2333.23..4",
	"...123223433",
	"34..12332321",
	"23332123211.",
	".12233211443",
	"..111222321.",
	"....00000...",
]
const SPEARS := [
	".......4...",
	"..4....3...",
	"..3...43...",
	"..23..43..3",
	"..23..32.32",
	"4.133.3222.",
	".3213.3222.",
	".32132322..",
	"..322231..4",
	"..132231.32",
	"...1322232.",
	"....12221..",
	"....01110..",
]
const FLOWER := [
	["..3.4..", ".32434.", "4336343", "3255632", ".23533.", ".31214.", "...1..."],
	["..44...", ".43443.", "4324343", "3233432", "2323223", "1232321", ".11211.", "...0..."],
	["...44....", "..343.4..", "..32343..", "4.2132..4", "433641343", ".2356432.", ".2111321.", "11.232.1.", "...121...", "....1...."]
]


static func tile(rows: Array, ramp: String) -> Texture2D:
	var colors := ramp.split(" ")
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				image.set_pixel(x, y, Color(colors[int(row[x])]))
	return ImageTexture.create_from_image(image)
