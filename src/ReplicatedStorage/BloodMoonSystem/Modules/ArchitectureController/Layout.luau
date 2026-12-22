--[[
	Layout
	Where the kingdom stands, seen from the caster: X studs to the right, Ahead studs in front of
	them, Up above the ground. Yaw turns the front of a building; 0 faces the caster.

	Start   when the building begins to rise, as a time of Config.Timeline
	Mode    "Rise"      comes out of the ground in one piece
	        "Assemble"  its sections fly in one after another, Gap seconds apart
	        "Float"     rises out of the mist and keeps drifting
	Tier    lowest quality step that shows it (1 LOW, 2 MEDIUM, 3 HIGH and ULTRA)
	Stay    number of sections that survive the blast as a ruin (default 0)

	The composition: a processional way of pillars leads over the plaza, where the strike lands,
	to the gate. The cathedral stands behind it, exactly under the moon.
]]

local Layout = {
	-- The processional way
	{ Name = "Pillar", X = -34, Ahead = 22, Start = 3.55, Tier = 1, Stay = 1 },
	{ Name = "Pillar", X = 34, Ahead = 22, Start = 3.62, Tier = 1 },
	{ Name = "PillarBroken", X = -35, Ahead = 52, Yaw = 70, Start = 3.7, Tier = 1, Stay = 1 },
	{ Name = "Pillar", X = 34, Ahead = 50, Start = 3.76, Tier = 1 },
	{ Name = "Pillar", X = -36, Ahead = 82, Start = 3.84, Tier = 1 },
	{ Name = "Pillar", X = 36, Ahead = 82, Start = 3.9, Tier = 1, Stay = 1 },
	{ Name = "Pillar", X = -38, Ahead = 114, Start = 3.98, Tier = 1, Stay = 1 },
	{ Name = "PillarBroken", X = 38, Ahead = 112, Yaw = 200, Start = 4.04, Tier = 1, Stay = 1 },
	{ Name = "Pillar", X = -40, Ahead = 146, Start = 4.12, Tier = 1 },
	{ Name = "Pillar", X = 40, Ahead = 146, Start = 4.18, Tier = 1 },
	{ Name = "Monument", X = -64, Ahead = 112, Yaw = 18, Start = 4.3, Tier = 1 },
	{ Name = "Monument", X = 80, Ahead = 112, Yaw = -18, Start = 4.4, Tier = 1, Stay = 1 },

	-- The great buildings
	{ Name = "Tower", X = -132, Ahead = 150, Yaw = 14, Start = 3.55, Mode = "Assemble", Gap = 0.14, Tier = 1, Stay = 2 },
	{ Name = "Cathedral", X = 0, Ahead = 345, Start = 3.95, Mode = "Assemble", Gap = 0.08, Tier = 1, Stay = 4 },
	{ Name = "Gate", X = 0, Ahead = 205, Start = 4.75, Mode = "Assemble", Gap = 0.22, Tier = 1, Stay = 1 },
	{ Name = "Guardian", X = -66, Ahead = 176, Yaw = 12, Scale = 1.15, Start = 4.6, Tier = 1, Stay = 1 },
	{ Name = "Guardian", X = 66, Ahead = 176, Yaw = -12, Scale = 1.15, Start = 4.68, Tier = 1 },
	{ Name = "Needle", X = 138, Ahead = 172, Yaw = -14, Scale = 1.08, Start = 4.25, Mode = "Assemble", Gap = 0.2, Tier = 1, Stay = 1 },
	{ Name = "Arcade", X = -114, Ahead = 212, Start = 4.85, Tier = 2, Stay = 1 },
	{ Name = "Arcade", X = 114, Ahead = 212, Start = 4.92, Tier = 2 },
	{ Name = "Keep", X = 224, Ahead = 300, Yaw = -24, Scale = 1.05, Start = 4.9, Tier = 1 },
	{ Name = "Keep", X = -236, Ahead = 326, Yaw = 26, Scale = 1.15, Start = 4.8, Tier = 1, Stay = 1 },
	{ Name = "Needle", X = -184, Ahead = 262, Yaw = 20, Scale = 0.92, Start = 4.7, Tier = 2, Stay = 1 },

	-- The horizon
	{ Name = "Tower", X = -352, Ahead = 440, Yaw = 30, Scale = 1.55, Start = 5.0, Tier = 2, Stay = 3 },
	{ Name = "Needle", X = 318, Ahead = 470, Yaw = -20, Scale = 1.7, Start = 5.05, Tier = 2, Stay = 2 },
	{ Name = "Keep", X = -158, Ahead = 610, Yaw = 8, Scale = 1.6, Start = 5.1, Tier = 3, Stay = 2 },
	{ Name = "Keep", X = 176, Ahead = 630, Yaw = -8, Scale = 1.5, Start = 5.15, Tier = 3, Stay = 2 },
	{ Name = "Tower", X = 420, Ahead = 330, Yaw = -40, Scale = 1.4, Start = 5.0, Tier = 3, Stay = 2 },
	{ Name = "Needle", X = -440, Ahead = 270, Yaw = 40, Scale = 1.4, Start = 5.1, Tier = 3, Stay = 1 },

	-- Around the caster
	{ Name = "Ruin", X = -92, Ahead = 6, Yaw = 74, Start = 4.1, Tier = 1, Stay = 1 },
	{ Name = "Ruin", X = 98, Ahead = 30, Yaw = -62, Scale = 1.1, Start = 4.2, Tier = 1, Stay = 1 },
	{ Name = "Needle", X = 190, Ahead = 60, Yaw = -70, Scale = 0.8, Start = 4.6, Tier = 3 },
	{ Name = "Tower", X = -236, Ahead = 60, Yaw = 72, Scale = 0.85, Start = 4.5, Tier = 3, Stay = 1 },
	{ Name = "Keep", X = 292, Ahead = 120, Yaw = -68, Scale = 0.85, Start = 4.8, Tier = 3 },
	{ Name = "Ruin", X = -74, Ahead = -62, Yaw = 140, Start = 4.3, Tier = 2, Stay = 1 },
	{ Name = "PillarBroken", X = -52, Ahead = -22, Yaw = 30, Start = 4.0, Tier = 2, Stay = 1 },
	{ Name = "Arcade", X = 182, Ahead = -96, Yaw = 215, Start = 4.6, Tier = 3 },
	{ Name = "Needle", X = -132, Ahead = -140, Yaw = 135, Scale = 0.75, Start = 4.6, Tier = 3 },

	-- The sky
	{ Name = "Island", X = -112, Ahead = 268, Up = 172, Yaw = 25, Scale = 0.9, Start = 5.0, Mode = "Float", Tier = 1 },
	{ Name = "Island", X = 126, Ahead = 262, Up = 208, Yaw = -30, Scale = 0.85, Start = 5.1, Mode = "Float", Tier = 1 },
	{ Name = "Island", X = -300, Ahead = 226, Up = 150, Yaw = 50, Scale = 1.15, Start = 5.0, Mode = "Float", Tier = 2 },
	{ Name = "Island", X = 316, Ahead = 214, Up = 196, Yaw = -50, Scale = 1.05, Start = 5.05, Mode = "Float", Tier = 3 },
	{ Name = "IslandArch", X = -92, Ahead = 128, Up = 104, Yaw = 30, Scale = 0.8, Start = 4.7, Mode = "Float", Tier = 1 },
	{ Name = "IslandArch", X = 104, Ahead = 130, Up = 88, Yaw = -24, Scale = 0.72, Start = 4.8, Mode = "Float", Tier = 1 },
	{ Name = "IslandArch", X = 196, Ahead = 104, Up = 132, Yaw = -60, Scale = 0.95, Start = 4.9, Mode = "Float", Tier = 3 },
	{ Name = "IslandArch", X = -200, Ahead = 84, Up = 118, Yaw = 66, Scale = 0.9, Start = 4.9, Mode = "Float", Tier = 3 },
	{ Name = "Platform", X = -58, Ahead = 66, Up = 20, Scale = 0.8, Start = 4.4, Mode = "Float", Tier = 1 },
	{ Name = "Platform", X = 60, Ahead = 74, Up = 36, Scale = 0.85, Start = 4.5, Mode = "Float", Tier = 1 },
	{ Name = "Platform", X = -62, Ahead = 142, Up = 56, Scale = 0.9, Start = 4.6, Mode = "Float", Tier = 2 },
	{ Name = "Platform", X = 58, Ahead = 156, Up = 78, Scale = 0.9, Start = 4.7, Mode = "Float", Tier = 2 },
}

return Layout
