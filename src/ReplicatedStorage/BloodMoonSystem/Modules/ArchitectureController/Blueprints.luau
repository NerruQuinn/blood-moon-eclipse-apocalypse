--[[
	Blueprints
	The buildings of the fallen kingdom, in studs. The origin of a building is the middle of its
	front at ground level, and +Z points towards the caster.

	A building is a list of sections from the bottom to the top. Every section is one stone mesh
	and one glowing mesh, so a cathedral costs a dozen parts, can assemble itself section by
	section, and can break apart the same way.

	`Fallback` names the solid in Assets.FallbackGeometry that replaces the section when meshes
	cannot be generated.
]]

local Masonry = require(script.Parent.Masonry)

type Section = { Name: string, Fallback: string, Build: (any) -> () }
local Blueprints: { [string]: { Section } } = {}

local PI = math.pi
local V = Vector3.new

local function section(name: string, fallback: string, build: (any) -> ()): Section
	return { Name = name, Fallback = fallback, Build = build }
end

-- Doorway made of nested mouldings around a glowing pane.
local function portal(kit, x: number, y: number, width: number, height: number, layers: number, step: number)
	kit:At(CFrame.new(x, y, 0), function()
		kit:Lancet(0, 0, width, height, { Mullions = 0, Bars = 0, Frame = step * 0.6, Depth = step * 0.5, Steps = 6, Heat = 1 })
		for layer = 1, layers do
			local grow = layer * step
			local outline = Masonry.LancetOutline(width + grow * 2, height + grow * 1.5, 6)
			kit:Moulding(outline, V(0, height * 0.4, 0), step * 0.62, step * (0.5 + layer * 0.55))
		end
	end)
end

-- Eight-sided lantern or tower drum with a window on every second side.
local function windowsAround(kit, x: number, z: number, radius: number, y: number, width: number, height: number, sides: number)
	for side = 0, sides - 1 do
		kit:At(CFrame.new(x, 0, z) * CFrame.Angles(0, side / sides * PI * 2, 0) * CFrame.new(0, 0, radius), function()
			kit:Lancet(0, y, width, height, { Mullions = 0, Bars = 1, Steps = 3 })
		end)
	end
end

--------------------------------------------------------------------------------
-- Clock tower: the first tower that rises
--------------------------------------------------------------------------------

Blueprints.Tower = {
	section("Base", "Block", function(kit)
		kit:Box(0, 0, 0, 50, 4, 50)
		kit:Box(0, 4, 0, 45, 3, 45)
		kit:Box(0, 7, 0, 32, 42, 32)
		kit:Sides(16, function(side)
			if side == 0 then
				portal(kit, 0, 7, 8, 21, 2, 1.8)
			else
				kit:Lancet(0, 14, 6, 21)
			end
			kit:Runes(0, 41, 24, 3.4, side + 1)
			kit:Buttress(-10.5, 5, 2.4, 34, 5)
			kit:Buttress(10.5, 5, 2.4, 34, 5)
		end)
		kit:Corners(16, 16, function(x, z)
			kit:Box(x, 0, z, 11, 28, 11)
			kit:Box(x, 28, z, 11, 5, 11, 0.76)
			kit:Box(x, 33, z, 8.4, 16, 8.4)
		end)
		kit:Course(46, 33, 3.4)
	end),
	section("Shaft", "Block", function(kit)
		kit:Box(0, 49, 0, 28, 58, 28)
		kit:Sides(14, function()
			for _, x in { -5.6, 5.6 } do
				kit:Lancet(x, 54, 5.4, 34, { Mullions = 1, Bars = 4 })
			end
			kit:Box(0, 49, 0.8, 1.6, 50, 1.6)
			kit:Lancet(0, 92, 3, 8, { Mullions = 0, Bars = 0 })
		end)
		kit:Corners(14, 14, function(x, z)
			kit:Box(x, 49, z, 7.6, 24, 7.6)
			kit:Box(x, 73, z, 7.6, 4, 7.6, 0.78)
			kit:Box(x, 77, z, 5.9, 27, 5.9)
		end)
		kit:Course(76, 28.6, 2)
		kit:Course(103, 30, 4)
	end),
	section("Belfry", "Block", function(kit)
		kit:Box(0, 107, 0, 27, 36, 27)
		kit:Sides(13.5, function(side)
			kit:Rose(0, 124, 9.4, 12)
			-- Hands of the clock
			kit:At(CFrame.new(0, 124, 1.6) * CFrame.Angles(0, 0, 0.5 + side), function()
				kit:Box(0, -1, 0, 0.9, 8.6, 0.5, 0.3)
			end)
			kit:At(CFrame.new(0, 124, 1.6) * CFrame.Angles(0, 0, -1.3 + side), function()
				kit:Box(0, -1, 0, 1.1, 6, 0.5, 0.3)
			end)
			kit:At(CFrame.new(0, 0, 0.6), function()
				kit:Gable(0, 141, -2, 24, 17, 4)
				kit:GableTrim(0, 141, 0.4, 24, 17, 1.6)
				kit:Lancet(0, 143, 3.4, 8, { Mullions = 0, Bars = 0 })
			end)
		end)
		kit:Corners(13.5, 13.5, function(x, z)
			kit:Box(x, 107, z, 6.4, 34, 6.4)
			kit:Pinnacle(x, 141, z, 5, 30)
		end)
		kit:Course(139, 28, 3)
	end),
	section("Spire", "Spire", function(kit)
		kit:Frustum(0, 0, 8, 142, 13, 152, 11.4, false)
		windowsAround(kit, 0, 0, 11.4 * math.cos(PI / 8), 143, 2.6, 8, 8)
		kit:Turned(0, 0, 8, { { 152, 12.6 }, { 154, 12.6 }, { 154, 11 } })
		kit:Spire(0, 154, 0, 11, 66, 8, 7)
		kit:Crescent(0, 216, 0, 5, 1.4)
	end),
}

--------------------------------------------------------------------------------
-- Cathedral: the heart of the kingdom, seen against the moon
--------------------------------------------------------------------------------

local function westTower(side: number)
	return function(kit)
		kit:At(CFrame.new(side * 47, 0, -6), function()
			kit:Box(0, 0, 0, 42, 6, 42)
			kit:Box(0, 6, 0, 34, 96, 34)
			kit:Sides(17, function(index)
				if index == 0 then
					portal(kit, 0, 6, 8, 24, 3, 1.7)
				else
					kit:Lancet(0, 20, 7, 28)
				end
				for _, x in { -6, 6 } do
					kit:Lancet(x, 58, 6.4, 34, { Bars = 4 })
				end
				kit:Runes(0, 48, 26, 4, index + 5)
			end)
			kit:Corners(17, 17, function(x, z)
				kit:Box(x, 0, z, 11, 44, 11)
				kit:Box(x, 44, z, 11, 6, 11, 0.78)
				kit:Box(x, 50, z, 8.6, 52, 8.6)
			end)
			kit:Course(52, 34, 3)
			kit:Course(98, 36, 4)
		end)
	end
end

local function westSpire(side: number)
	return function(kit)
		kit:At(CFrame.new(side * 47, 0, -6), function()
			kit:Box(0, 102, 0, 28, 46, 28)
			kit:Sides(14, function()
				for _, x in { -6, 6 } do
					kit:Lancet(x, 106, 6.6, 36, { Bars = 4 })
				end
				kit:Gable(0, 148, -1.6, 22, 15, 4)
				kit:GableTrim(0, 148, 0.8, 22, 15, 1.5)
			end)
			kit:Corners(14, 14, function(x, z)
				kit:Box(x, 102, z, 7, 46, 7)
				kit:Pinnacle(x, 148, z, 5.6, 34)
			end)
			kit:Course(145, 29, 3)
			kit:Spire(0, 148, 0, 13.5, 92, 8, 9)
			kit:Crescent(0, 236, 0, 5.4, 1.6)
		end)
	end
end

Blueprints.Cathedral = {
	section("Nave", "Block", function(kit)
		kit:Box(0, 0, -90, 196, 7, 190)
		kit:Box(0, 7, -90, 56, 96, 160)
		kit:Gable(0, 103, -90, 60, 40, 162)
		for _, side in { -1, 1 } do
			kit:Box(side * 44, 7, -90, 34, 46, 160)
			-- Lean-to roof of the aisle
			kit:Face({ V(side * 61, 53, -10), V(side * 61, 53, -170), V(side * 28, 68, -170), V(side * 28, 68, -10) }, V(side, 2, 0))
			for bay = 0, 4 do
				local z = -28 - bay * 32
				kit:Box(side * 72, 0, z, 9, 62, 9)
				kit:Pinnacle(side * 72, 62, z, 7, 34)
				kit:Flyer(V(side * 68, 62, z), V(side * 28, 92, z), 6, 4)
				kit:At(CFrame.new(side * 61, 0, z - 16) * CFrame.Angles(0, side * PI / 2, 0), function()
					kit:Lancet(0, 14, 9, 30, { Bars = 3 })
				end)
				kit:At(CFrame.new(side * 28, 0, z - 16) * CFrame.Angles(0, side * PI / 2, 0), function()
					kit:Lancet(0, 72, 7, 26, { Bars = 2 })
				end)
			end
		end
	end),
	section("TowerLeft", "Block", westTower(-1)),
	section("TowerRight", "Block", westTower(1)),
	section("Front", "Block", function(kit)
		kit:Box(0, 0, -4, 60, 78, 20)
		kit:At(CFrame.new(0, 0, 6), function()
			for step = 0, 3 do
				kit:Box(0, step * 1.8, 8 - step * 2, 50 - step * 4, 1.8, 12)
			end
			portal(kit, 0, 7, 17, 38, 4, 2.4)
			kit:GableTrim(0, 46, 9, 42, 26, 2.2)
			for index = -4, 4 do
				kit:Lancet(index * 6.2, 62 - math.abs(index) * 0.2, 3.8, 12, { Mullions = 0, Bars = 0 })
			end
			for _, x in { -21, 21 } do
				kit:Lancet(x, 12, 6.4, 30)
			end
			kit:Runes(0, 54.5, 58, 4, 2)
		end)
		kit:Course(76, 60, 3, 21)
	end),
	section("SpireLeft", "Spire", westSpire(-1)),
	section("SpireRight", "Spire", westSpire(1)),
	section("Rose", "Block", function(kit)
		kit:Box(0, 79, -4, 58, 54, 18)
		kit:At(CFrame.new(0, 0, 5), function()
			kit:Rose(0, 106, 20, 16)
			kit:Box(0, 131, -1, 60, 2.4, 3)
			kit:Gable(0, 133, -5, 58, 36, 10)
			kit:GableTrim(0, 133, 1.4, 58, 36, 2.6)
			for index = -2, 2 do
				kit:Lancet(index * 7, 136, 4, 20 - math.abs(index) * 5.5, { Mullions = 0, Bars = 1 })
			end
		end)
	end),
	section("Lantern", "Block", function(kit)
		kit:Frustum(0, -92, 8, 96, 32, 128, 27, false)
		kit:Frustum(0, -92, 8, 128, 24, 176, 24, true)
		windowsAround(kit, 0, -92, 24 * math.cos(PI / 8), 132, 9, 36, 8)
		kit:Turned(0, -92, 8, { { 174, 24 }, { 177, 28 }, { 180, 28 }, { 180, 22 } })
		for index = 0, 7 do
			local angle = (index + 0.5) / 8 * PI * 2
			kit:Box(math.sin(angle) * 25, 128, -92 + math.cos(angle) * 25, 5, 50, 5)
			kit:Pinnacle(math.sin(angle) * 26, 178, -92 + math.cos(angle) * 26, 5.4, 38)
		end
	end),
	section("Crown", "Spire", function(kit)
		kit:Frustum(0, -92, 8, 180, 19, 204, 16, false)
		windowsAround(kit, 0, -92, 17.4 * math.cos(PI / 8), 182, 5, 18, 8)
		kit:Turned(0, -92, 8, { { 204, 16 }, { 206, 19 }, { 208, 19 }, { 208, 15 } })
		kit:Spire(0, 208, -92, 15, 120, 8, 11)
		kit:Crescent(0, 324, -92, 11, 3)
		kit:Sphere(0, 337, -92, 3.4, 1)
	end),
}

--------------------------------------------------------------------------------
-- The ceremonial gate and its two leaves
--------------------------------------------------------------------------------

Blueprints.Gate = {
	section("Piers", "Block", function(kit)
		for _, side in { -1, 1 } do
			kit:At(CFrame.new(side * 44, 0, -10), function()
				kit:Box(0, 0, 0, 40, 6, 38)
				kit:Box(0, 6, 0, 32, 84, 28)
				kit:Sides(14, function(index)
					kit:Lancet(0, 20, 8, 32, { Mullions = if index % 2 == 0 then 1 else 0 })
					kit:Lancet(-6, 62, 4.6, 18, { Mullions = 0 })
					kit:Lancet(6, 62, 4.6, 18, { Mullions = 0 })
					kit:Runes(0, 12, 22, 4, index + side * 3)
				end, 16)
				kit:Corners(16, 14, function(x, z)
					kit:Box(x, 0, z, 9, 40, 9)
					kit:Box(x, 40, z, 9, 5, 9, 0.78)
					kit:Box(x, 45, z, 7, 45, 7)
				end)
				kit:Course(56, 33, 2.4, 29)
				kit:Course(88, 34, 4, 30)
			end)
		end
	end),
	section("Arch", "Arch", function(kit)
		kit:ArchWall(0, 0, 60, 104, 44, 82, 18)
		for layer = 0, 3 do
			local outline = Masonry.LancetOutline(44 + layer * 5, 82 + layer * 4, 9)
			kit:Moulding(outline, V(0, 30, 0), 2.6, 1.4 + layer * 1.6)
		end
		kit:Box(0, 100, -9, 66, 5, 24)
	end),
	section("Crest", "Spire", function(kit)
		for _, side in { -1, 1 } do
			kit:At(CFrame.new(side * 44, 0, -10), function()
				kit:Box(0, 92, 0, 24, 22, 20)
				kit:Sides(10, function()
					kit:Lancet(0, 94, 6, 16)
				end, 12)
				kit:Corners(14, 12, function(x, z)
					kit:Pinnacle(x, 92, z, 6, 40)
				end)
				kit:Spire(0, 114, 0, 14, 52, 8, 6)
				kit:Crescent(0, 163, 0, 4, 1.2)
			end)
		end
		kit:Gable(0, 105, -9, 62, 38, 14)
		kit:At(CFrame.new(0, 0, -2), function()
			kit:GableTrim(0, 105, 2.4, 62, 38, 2.8)
			kit:Rose(0, 117, 8.6, 10)
		end)
		kit:Crescent(0, 146, -9, 13, 4)
		kit:Sphere(0, 162, -9, 4, 1)
	end),
}

-- The hinge is the origin. The leaf reaches 22 studs towards +X (side 1) or -X (side -1).
local function gateLeaf(side: number)
	return function(kit)
		local outline = Masonry.LancetOutline(44, 82, 9)
		local half = {}
		for _, position in outline do
			if position.X <= 0.01 then
				table.insert(half, V((position.X + 22) * side, position.Y, 0))
			end
		end
		local corner = V(22 * side, 0, 0)
		local front, back = V(0, 0, 1.6), V(0, 0, -1.6)
		for index = 1, #half - 1 do
			kit:Face({ corner + front, half[index] + front, half[index + 1] + front }, V(0, 0, 1))
			kit:Face({ corner + back, half[index] + back, half[index + 1] + back }, V(0, 0, -1))
		end
		kit:Face({ corner + front, half[#half] + front, half[#half] + back, corner + back }, V(side, 0, 0))
		for _, z in { 1.6, -1.6 } do
			kit:At(CFrame.new(11 * side, 0, z) * CFrame.Angles(0, if z > 0 then 0 else PI, 0), function()
				for row = 0, 3 do
					for _, x in { -4.8, 4.8 } do
						kit:Box(x, 4 + row * 13, 0.4, 8, 11, 0.8)
					end
					kit:Runes(0, 6 + row * 13, 15, 7, row + side * 2, 0.95)
				end
				kit:Box(0, 1, 0.8, 21, 1.6, 1.6)
				kit:Box(0, 55.6, 0.8, 19, 1.6, 1.6)
				kit:Crescent(4 * side, 57, 0.8, 5, 1, 0, true)
			end)
		end
	end
end

Blueprints.GateLeft = { section("Leaf", "Block", gateLeaf(1)) }
Blueprints.GateRight = { section("Leaf", "Block", gateLeaf(-1)) }

--------------------------------------------------------------------------------
-- Slender towers and side buildings
--------------------------------------------------------------------------------

Blueprints.Needle = {
	section("Drum", "Block", function(kit)
		kit:Turned(0, 0, 8, { { 0, 18 }, { 5, 18 }, { 8, 14 }, { 66, 12 }, { 70, 14.5 }, { 73, 14.5 }, { 73, 11.6 } })
		for side = 0, 7 do
			local angle = (side + 0.5) / 8 * PI * 2
			kit:Box(math.sin(angle) * 13.4, 0, math.cos(angle) * 13.4, 3.6, 44, 3.6, 0.7)
		end
		windowsAround(kit, 0, 0, 13 * math.cos(PI / 8), 14, 4.4, 22, 4)
		windowsAround(kit, 0, 0, 12 * math.cos(PI / 8), 46, 3.4, 16, 8)
	end),
	section("Gallery", "Block", function(kit)
		kit:Turned(0, 0, 8, { { 73, 11 }, { 112, 10 }, { 122, 17 }, { 127, 17 }, { 127, 12 }, { 144, 12 } })
		windowsAround(kit, 0, 0, 10.6 * math.cos(PI / 8), 80, 3.4, 26, 8)
		windowsAround(kit, 0, 0, 12 * math.cos(PI / 8), 128, 5, 13, 8)
		for side = 0, 7 do
			local angle = (side + 0.5) / 8 * PI * 2
			kit:Pinnacle(math.sin(angle) * 16, 127, math.cos(angle) * 16, 3.4, 20)
		end
	end),
	section("Cap", "Spire", function(kit)
		kit:Turned(0, 0, 8, { { 143, 12 }, { 145, 15 }, { 147, 15 }, { 147, 13 } })
		kit:Spire(0, 147, 0, 13, 74, 8, 8)
		kit:Crescent(0, 217, 0, 4.6, 1.3)
	end),
}

-- Fortress block with a stepped skyline, for the distance.
Blueprints.Keep = {
	section("Mass", "Block", function(kit)
		kit:Box(0, 0, -30, 130, 8, 66)
		kit:Box(0, 8, -30, 116, 62, 54)
		kit:At(CFrame.new(0, 0, -3), function()
			for index = -4, 4 do
				kit:Lancet(index * 12, 18, 5.6, 32, { Bars = 3 })
				kit:Buttress(index * 12 + 6, 8, 3, 52, 6)
			end
			kit:Runes(0, 57, 104, 4.4, 8)
			kit:Crenels(0, 70, -1.6, 112, 5, 3.2)
		end)
		kit:Box(-18, 70, -34, 62, 34, 38)
		kit:At(CFrame.new(-18, 0, -15), function()
			for index = -2, 2 do
				kit:Lancet(index * 11, 76, 5, 22, { Bars = 2 })
			end
		end)
		kit:Gable(-18, 104, -34, 66, 26, 40)
	end),
	section("Towers", "Spire", function(kit)
		for _, item in { { -58, -6, 15, 104, 62 }, { 58, -6, 15, 92, 54 }, { 30, -30, 17, 138, 78 }, { -52, -52, 12, 128, 60 } } do
			local x, z, r, height, roof = item[1], item[2], item[3], item[4], item[5]
			kit:Turned(x, z, 8, { { 0, r + 3 }, { 10, r }, { height - 8, r - 1.5 }, { height, r + 3 }, { height + 4, r + 3 }, { height + 4, r } })
			windowsAround(kit, x, z, (r - 1) * math.cos(PI / 8), height - 36, r * 0.32, 22, 8)
			kit:Spire(x, height + 4, z, r + 1, roof, 8, 6)
			for side = 0, 7 do
				local angle = (side + 0.5) / 8 * PI * 2
				kit:Pinnacle(x + math.sin(angle) * (r + 2), height + 4, z + math.cos(angle) * (r + 2), 2.6, 14)
			end
		end
	end),
}

Blueprints.Arcade = {
	section("Arches", "Block", function(kit)
		for index = -1, 1 do
			kit:ArchWall(index * 32, 0, 32, 58, 20, 44, 11)
			kit:At(CFrame.new(index * 32, 0, 0), function()
				kit:Moulding(Masonry.LancetOutline(20, 44, 6), V(0, 16, 0), 2, 1.6)
				kit:Runes(0, 49, 26, 4, index + 4)
			end)
		end
		for index = -1.5, 1.5 do
			kit:Buttress(index * 32, 0, 5, 54, 7)
			kit:Pinnacle(index * 32, 60, -5, 4.4, 24)
		end
		kit:Box(0, 57, -5.5, 98, 3, 14)
		kit:Crenels(0, 60, 0.4, 92, 4, 2.4)
	end),
}

-- The same wall after a thousand years.
Blueprints.Ruin = {
	section("Wall", "Block", function(kit)
		kit:ArchWall(-14, 0, 26, 42, 14, 32, 8)
		kit:At(CFrame.new(-14, 0, 0), function()
			kit:Moulding(Masonry.LancetOutline(14, 32, 6), V(0, 12, 0), 1.6, 1.4)
		end)
		kit:Buttress(1, 0, 4, 40, 6)
		kit:Buttress(-28, 0, 4, 34, 6)
		for index = 0, 6 do
			local height = 36 - index * 4.6 + 6 * math.noise(index * 1.7, 3.1)
			kit:Box(3 + index * 4.4, 0, -4, 4.6, math.max(height, 4), 8, 0.96)
		end
		kit:Lancet(12, 6, 5, 15, { Mullions = 0 })
		for index = 0, 5 do
			local x = 8 + index * 6
			kit:Box(x, 0, 6 + 5 * math.noise(index, 0.5), 4 - index * 0.3, 3, 4, 0.7)
		end
		kit:Pinnacle(-28, 38, -3, 4, 20)
	end),
}

--------------------------------------------------------------------------------
-- The processional way
--------------------------------------------------------------------------------

local function column(kit, height: number)
	kit:Box(0, 0, 0, 11, 2.4, 11)
	kit:Box(0, 2.4, 0, 9.4, 2, 9.4)
	kit:Frustum(0, 0, 8, 4.4, 4.4, 7, 3.4, false)
	kit:Frustum(0, 0, 8, 7, 2.9, height, 2.7, true)
	for index = 0, 3 do
		local angle = (index + 0.5) / 4 * PI * 2
		kit:Frustum(math.sin(angle) * 2.5, math.cos(angle) * 2.5, 6, 6, 1.25, height, 1.15, true)
	end
end

Blueprints.Pillar = {
	section("Shaft", "Block", function(kit)
		column(kit, 40)
		kit:Turned(0, 0, 8, { { 22, 4 }, { 22.8, 4.4 }, { 23.6, 4 } })
		kit:Turned(0, 0, 8, { { 39, 3.6 }, { 44, 6.6 }, { 46, 6.6 }, { 46, 5 } })
		kit:Corners(4, 4, function(x, z)
			kit:Pinnacle(x, 46, z, 1.9, 9)
		end)
		kit:Crescent(0, 46, 0, 4.4, 1.2)
		kit:Sphere(0, 51.4, 0, 1.7, 1)
		kit:Sides(3.6, function(side)
			kit:Runes(0, 12, 3.4, 4, side + 2)
			kit:Runes(0, 28, 3.4, 4, side + 6)
		end)
	end),
}

Blueprints.PillarBroken = {
	section("Shaft", "Block", function(kit)
		column(kit, 21)
		for index = 0, 5 do
			local angle = index / 6 * PI * 2
			kit:Frustum(math.sin(angle) * 1.9, math.cos(angle) * 1.9, 5, 20, 1.5, 24 + 4 * math.noise(index * 1.3, 0.7) + (index % 3) * 1.8, 0.3, true)
		end
		kit:At(CFrame.new(9, 2.4, 5) * CFrame.Angles(0.2, 0.7, PI / 2 - 0.08), function()
			kit:Frustum(0, 0, 8, -8, 2.8, 8, 2.7, true)
		end)
		kit:Box(-7, 0, 6, 4, 2.6, 3.4, 0.8)
	end),
}

-- Hooded giant that leans on a sword. Two of them guard the gate.
Blueprints.Guardian = {
	section("Robe", "Block", function(kit)
		kit:Box(0, 0, 0, 34, 6, 30)
		kit:Box(0, 6, 0, 29, 5, 25)
		kit:Sides(12.6, function(side)
			kit:Runes(0, 7, 20, 3, side + 9)
		end, 14.6)
		-- Folds: a many-sided robe with ridges in front
		kit:Turned(0, 0, 14, { { 11, 11.4 }, { 26, 9.8 }, { 44, 8.6 }, { 58, 9.4 }, { 64, 8 }, { 68, 4.4 } })
		for index = -3, 3 do
			local angle = index * 0.36
			kit:At(CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 9.4), function()
				kit:Box(0, 11, 0, 1.7, 36, 2.6, 0.5, 0.35)
			end)
		end
		-- Shoulders, sleeves and hands on the pommel
		for _, side in { -1, 1 } do
			kit:At(CFrame.new(side * 8.6, 60, 1.5) * CFrame.Angles(-0.75, 0, side * -0.32), function()
				kit:Frustum(0, 0, 8, -25, 4.8, 3, 4, true)
			end)
			kit:Box(side * 2, 40.5, 11.8, 3, 4.6, 3.4, 0.8)
		end
		-- Hood
		kit:Turned(0, 1, 10, { { 65, 5.4 }, { 70, 6.4 }, { 76, 6 }, { 82, 3.4 }, { 87, 0.4 } })
		kit:Box(0, 68, 6.2, 6.6, 9.6, 2.4, 0.5)
		for _, side in { -1, 1 } do
			kit:Light({ V(side * 1, 73.2, 7.6), V(side * 2.5, 74, 7.5), V(side * 2.2, 72.8, 7.6) }, V(0, 0, 1), 1)
		end
		-- Sword
		kit:Box(0, 11, 14, 3, 27, 1, 1)
		kit:Box(0, 38, 14, 12, 1.8, 2)
		kit:Box(0, 39.8, 14, 1.6, 7, 1.6)
		kit:Crescent(0, 46, 14, 2.4, 1)
		kit:At(CFrame.new(0, 0, 14.5), function()
			kit:Runes(0, 16, 2, 5, 3, 1)
			kit:Runes(0, 24, 2, 5, 5, 1)
		end)
	end),
}

-- Celestial monument: an obelisk that carries the moon.
Blueprints.Monument = {
	section("Obelisk", "Spire", function(kit)
		for step = 0, 3 do
			kit:Frustum(0, 0, 8, step * 2.4, 17 - step * 2.6, step * 2.4 + 2.4, 17 - step * 2.6, true)
		end
		kit:Box(0, 9.6, 0, 10, 38, 10, 0.55)
		kit:Box(0, 47.6, 0, 8, 2, 8)
		kit:Sides(4.4, function(side)
			for row = 0, 3 do
				kit:Runes(0, 13 + row * 7.6, 4, 5.4, side * 4 + row, 0.95)
			end
		end)
		kit:Crescent(0, 49, 0, 12, 3)
		kit:Sphere(0, 61, 0, 4.4, 1)
		kit:Corners(9, 9, function(x, z)
			kit:Pinnacle(x, 4.8, z, 3.4, 17)
		end)
	end),
}

--------------------------------------------------------------------------------
-- Things that fly. The origin is the middle of the walkable top.
--------------------------------------------------------------------------------

Blueprints.Island = {
	section("Castle", "Rock", function(kit)
		kit.Tone = 0.8
		kit:Rock(0, 0, 0, 36, 58, 2.3)
		kit:Rock(17, -4, 9, 16, 34, 5.1)
		kit.Tone = 1
		kit:Box(0, -2, 0, 40, 14, 34)
		kit:At(CFrame.new(0, 0, 17), function()
			portal(kit, 0, 0, 5, 10, 1, 1.4)
			kit:Lancet(-12, 2, 3, 7, { Mullions = 0 })
			kit:Lancet(12, 2, 3, 7, { Mullions = 0 })
			kit:Crenels(0, 12, -1, 38, 2.6, 2)
		end)
		for _, item in { { -18, 14, 6, 30, 24 }, { 18, 14, 6, 24, 20 }, { 4, -6, 8.5, 52, 40 }, { -14, -14, 6, 40, 26 } } do
			local x, z, r, height, roof = item[1], item[2], item[3], item[4], item[5]
			kit:Turned(x, z, 8, { { 0, r }, { height - 4, r - 0.8 }, { height, r + 1.8 }, { height + 2, r + 1.8 }, { height + 2, r } })
			windowsAround(kit, x, z, (r - 0.6) * math.cos(PI / 8), height - 16, 2, 9, 4)
			kit:Spire(x, height + 2, z, r + 0.8, roof, 8, 4)
		end
		kit:Crescent(4, 91, -6, 3.4, 1)
	end),
}

Blueprints.IslandArch = {
	section("Arch", "Rock", function(kit)
		kit.Tone = 0.8
		kit:Rock(0, 0, 0, 26, 40, 7.7)
		kit.Tone = 1
		kit:ArchWall(0, -2, 30, 40, 16, 31, 8)
		kit:At(CFrame.new(0, -2, 0), function()
			kit:Moulding(Masonry.LancetOutline(16, 31, 6), V(0, 12, 0), 1.8, 1.6)
		end)
		kit:Pinnacle(-14, 38, -4, 4, 18)
		kit:Pinnacle(14, 38, -4, 4, 11)
		kit:Gable(0, 38, -4, 24, 13, 6)
		kit:Box(-19, -1, 8, 5, 17, 5, 0.9)
		kit:Box(19, -1, 10, 5, 9, 5, 0.8)
	end),
}

-- Round platform with a ring of columns.
Blueprints.Platform = {
	section("Disc", "Rock", function(kit)
		kit:Turned(0, 0, 20, { { -3.4, 11 }, { -1.6, 14 }, { 0, 14 }, { 0, 12.4 }, { 0.5, 12.4 }, { 0.5, 0.01 } })
		kit.Tone = 0.8
		kit:Rock(0, -3, 0, 11, 21, 9.2)
		kit.Tone = 1
		for index = 0, 9 do
			local angle = index / 10 * PI * 2
			local x, z = math.sin(angle) * 13, math.cos(angle) * 13
			local height = if index % 3 == 1 then 4.5 else 10
			kit:Box(x, 0, z, 1.9, height, 1.9, 0.86)
			if height > 5 then
				kit:Pinnacle(x, height, z, 1.6, 6)
			end
		end
		for index = 0, 19 do
			kit:At(CFrame.Angles(0, index / 20 * PI * 2, 0) * CFrame.new(0, 0, 13.9), function()
				kit:Runes(0, -1.5, 2, 1.3, index, 1)
			end)
		end
		kit:Sphere(0, 6, 0, 2, 1)
		kit:Turned(0, 0, 6, { { 0.5, 2.6 }, { 1.4, 2.6 }, { 1.4, 1.2 }, { 3, 0.8 }, { 3.6, 1.8 } })
	end),
}

return Blueprints
