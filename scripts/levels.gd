class_name Levels
extends RefCounted
## Level layouts in a 720x1280 portrait space.
## hero/girl: pup centers. girl_skin: index into Palette.SKINS.
## bars: [center, length, angle_deg] glass (undiggable, static).
## crates / boulders: spawn centers (physics bodies).
## spikes: [base_center, width] (touching = lose).
## seesaws: [pivot, length].
## Each pup sits on a short glass ledge 46px below its center.

const ALL := [
	{
		"hint": "Drag to dig a tunnel down to your sweetheart!",
		"hero": Vector2(360, 260), "girl": Vector2(360, 1000), "girl_skin": 1,
		"bars": [[Vector2(360, 1046), 150, 0]],
	},
	{
		"hint": "Glass can't be dug. Tunnel around it.",
		"hero": Vector2(170, 250), "girl": Vector2(550, 1000), "girl_skin": 3,
		"bars": [[Vector2(330, 560), 380, 6], [Vector2(550, 1046), 150, 0]],
	},
	{
		"hint": "Zig and zag around the glass.",
		"hero": Vector2(220, 250), "girl": Vector2(420, 1000), "girl_skin": 5,
		"bars": [
			[Vector2(210, 420), 300, 8], [Vector2(500, 640), 300, -8],
			[Vector2(210, 860), 300, 8], [Vector2(420, 1046), 150, 0],
		],
	},
	{
		"hint": "Pink spikes hurt. Keep your pup away from them!",
		"hero": Vector2(360, 250), "girl": Vector2(590, 1000), "girl_skin": 2,
		"bars": [[Vector2(360, 520), 360, 0], [Vector2(590, 1046), 140, 0]],
		"spikes": [[Vector2(280, 1070), 340]],
	},
	{
		"hint": "Crates are heavy. Push them or dig around.",
		"hero": Vector2(540, 240), "girl": Vector2(200, 1000), "girl_skin": 0,
		"bars": [[Vector2(240, 520), 360, 10], [Vector2(470, 780), 320, -10], [Vector2(240, 1046), 240, 0]],
		"crates": [Vector2(310, 994)],
	},
	{
		"hint": "Rocks roll too. Don't let one block the way.",
		"hero": Vector2(200, 240), "girl": Vector2(520, 1010), "girl_skin": 4,
		"bars": [[Vector2(360, 640), 440, 0], [Vector2(520, 1056), 140, 0]],
		"boulders": [Vector2(470, 250)],
		"spikes": [[Vector2(200, 1090), 260]],
	},
	{
		"hint": "Mind the wall. Find the gap.",
		"hero": Vector2(530, 280), "girl": Vector2(260, 1040), "girl_skin": 1,
		"bars": [
			[Vector2(230, 560), 300, 8], [Vector2(560, 640), 220, 0],
			[Vector2(470, 820), 280, 90], [Vector2(260, 1086), 140, 0],
		],
		"boulders": [Vector2(150, 290)],
	},
	{
		"hint": "Seesaws tip when your pup lands on them.",
		"hero": Vector2(200, 240), "girl": Vector2(560, 1020), "girl_skin": 3,
		"bars": [[Vector2(560, 360), 220, -10], [Vector2(560, 1066), 140, 0]],
		"seesaws": [[Vector2(360, 620), 300]],
		"spikes": [[Vector2(230, 1090), 300]],
	},
	{
		"hint": "Two rocks, two spike pits. Plan your path.",
		"hero": Vector2(360, 220), "girl": Vector2(600, 1030), "girl_skin": 5,
		"bars": [[Vector2(360, 400), 260, 0], [Vector2(180, 940), 200, 0], [Vector2(600, 1076), 140, 0]],
		"boulders": [Vector2(150, 230), Vector2(570, 230)],
		"crates": [Vector2(180, 885)],
		"spikes": [[Vector2(360, 760), 240], [Vector2(380, 1110), 280]],
	},
	{
		"hint": "The final dig. Bring them together!",
		"hero": Vector2(110, 220), "girl": Vector2(610, 1060), "girl_skin": 2,
		"bars": [
			[Vector2(250, 400), 340, 12], [Vector2(470, 600), 340, -12],
			[Vector2(250, 800), 340, 12], [Vector2(610, 1106), 140, 0],
		],
		"boulders": [Vector2(600, 220)],
		"seesaws": [[Vector2(560, 880), 220]],
		"spikes": [[Vector2(360, 1120), 300]],
	},
]
