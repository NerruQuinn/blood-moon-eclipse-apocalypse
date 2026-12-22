--[[
	Masonry
	A small gothic stone-carving kit. A Kit collects two shapes: Stone, which is lit by the moon,
	and Glow, which shines by itself (windows, runes, orbs). Blueprints combine these tools:

	  Box, Frustum, Spire, Pinnacle, Gable      solid volumes
	  Lancet, Rose, Panel                       windows and doors on a wall
	  ArchWall                                  a wall with a pointed opening
	  Buttress, Flyer, Course, Crenels          the details that make a wall look built
	  Crescent, Sphere, Rock, Tracery           ornaments

	Everything is placed relative to kit.Frame. Y is up; a wall tool faces +Z of its frame.
]]

local Config = require(script.Parent.Parent.Config)
local Toolkit = require(script.Parent.Parent.VFXController.Toolkit)
local Palette = Config.Palette

local Masonry = {}
Masonry.__index = Masonry

local sin, cos, sqrt, noise, floor = math.sin, math.cos, math.sqrt, math.noise, math.floor
local TAU = math.pi * 2
local V = Vector3.new

function Masonry.new()
	return setmetatable({
		Stone = Toolkit.NewShape(),
		Glow = Toolkit.NewShape(),
		Frame = CFrame.identity,
		Tone = 1, -- brightness of the next stones
	}, Masonry)
end

-- Runs `build` with the frame moved by `cframe`.
function Masonry:At(cframe: CFrame, build: () -> ())
	local saved = self.Frame
	self.Frame = saved * cframe
	build()
	self.Frame = saved
end

-- Runs `build` for each of the four sides, `distance` away from the axis.
function Masonry:Sides(distance: number, build: (number) -> (), depth: number?)
	for side = 0, 3 do
		local reach = if side % 2 == 1 and depth then depth else distance
		self:At(CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 0, reach), function()
			build(side)
		end)
	end
end

-- Runs `build(x, z)` for the four corners.
function Masonry:Corners(x: number, z: number, build: (number, number) -> ())
	for _, corner in { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } } do
		build(corner[1] * x, corner[2] * z)
	end
end

--------------------------------------------------------------------------------
-- Faces
--------------------------------------------------------------------------------

-- Weathering: blotches, streaks of soot under ledges, paler tops.
local function weather(position: Vector3, normal: Vector3, tone: number): Color3
	local blotch = noise(position.X * 0.09 + 3, position.Y * 0.06, position.Z * 0.09)
	local grain = noise(position.X * 0.7, position.Y * 0.5 + 7, position.Z * 0.7)
	local value = (0.78 + blotch * 0.55 + grain * 0.22) * tone * (if normal.Y > 0.5 then 1.2 else 1)
	value = math.clamp(value, 0.22, 1)
	return Color3.new(value, value * 0.95, value * 0.96)
end

-- Flat polygon of stone. `outward` is any vector that points out of the solid.
function Masonry:Face(points: { Vector3 }, outward: Vector3)
	local frame, shape = self.Frame, self.Stone
	local normal = (points[2] - points[1]):Cross(points[3] - points[1])
	if normal.Magnitude < 1e-6 and points[4] then
		normal = (points[3] - points[1]):Cross(points[4] - points[1])
	end
	if normal.Magnitude < 1e-6 then
		return
	end
	local flip = normal:Dot(outward) < 0
	normal = frame:VectorToWorldSpace(normal.Unit * (if flip then -1 else 1))
	local first
	local count = #points
	for index = 1, count do
		local position = frame * points[if flip then count + 1 - index else index]
		local added = Toolkit.AddPoint(shape, position, weather(position, normal, self.Tone))
		first = first or added
	end
	for index = 1, count - 2 do
		table.insert(shape.Triangles, first)
		table.insert(shape.Triangles, first + index)
		table.insert(shape.Triangles, first + index + 1)
	end
end

-- Flat polygon of light. `heat` 0..1 per point: deep crimson to hot orange.
function Masonry:Light(points: { Vector3 }, outward: Vector3, heats: { number } | number)
	local frame, shape = self.Frame, self.Glow
	local normal = (points[2] - points[1]):Cross(points[3] - points[1])
	local flip = normal:Dot(outward) < 0
	local count, first = #points, nil
	for index = 1, count do
		local source = if flip then count + 1 - index else index
		local heat = if type(heats) == "number" then heats else heats[source]
		local color = if heat < 0.5
			then Palette.Deep:Lerp(Palette.Scarlet, heat * 2)
			else Palette.Scarlet:Lerp(Palette.Orange, heat * 2 - 1)
		local added = Toolkit.AddPoint(shape, frame * points[source], color)
		first = first or added
	end
	for index = 1, count - 2 do
		table.insert(shape.Triangles, first)
		table.insert(shape.Triangles, first + index)
		table.insert(shape.Triangles, first + index + 1)
	end
end

--------------------------------------------------------------------------------
-- Volumes
--------------------------------------------------------------------------------

-- Box standing on `y`, centred on x, z. The top may be smaller: `topX`, `topZ` are factors.
function Masonry:Box(x: number, y: number, z: number, width: number, height: number, depth: number, topX: number?, topZ: number?)
	local a, b = width / 2, depth / 2
	local c, d = a * (topX or 1), b * (topZ or topX or 1)
	local base = V(x, y, z)
	local low = { base + V(-a, 0, b), base + V(a, 0, b), base + V(a, 0, -b), base + V(-a, 0, -b) }
	local up = V(x, y + height, z)
	local high = { up + V(-c, 0, d), up + V(c, 0, d), up + V(c, 0, -d), up + V(-c, 0, -d) }
	local outward = { V(0, 0, 1), V(1, 0, 0), V(0, 0, -1), V(-1, 0, 0) }
	for side = 1, 4 do
		local after = side % 4 + 1
		self:Face({ low[side], low[after], high[after], high[side] }, outward[side])
	end
	if c > 0.01 and d > 0.01 then
		self:Face(high, V(0, 1, 0))
	end
	self:Face(low, V(0, -1, 0))
end

-- Prism or cone with `sides` flat sides from radius r0 at y0 to r1 at y1.
function Masonry:Frustum(x: number, z: number, sides: number, y0: number, r0: number, y1: number, r1: number, cap: boolean?)
	local top, bottom = {}, {}
	for side = 0, sides - 1 do
		local a0, a1 = (side - 0.5) / sides * TAU, (side + 0.5) / sides * TAU
		local n0, n1 = V(sin(a0), 0, cos(a0)), V(sin(a1), 0, cos(a1))
		local centre0, centre1 = V(x, y0, z), V(x, y1, z)
		local points = { centre0 + n0 * r0, centre0 + n1 * r0 }
		if r1 > 0.01 then
			table.insert(points, centre1 + n1 * r1)
			table.insert(points, centre1 + n0 * r1)
		else
			table.insert(points, centre1)
		end
		self:Face(points, (n0 + n1) + V(0, (r0 - r1) / math.max(y1 - y0, 0.01), 0))
		table.insert(top, centre1 + n0 * r1)
		table.insert(bottom, centre0 + n0 * r0)
	end
	if cap ~= false then
		if r1 > 0.01 then
			self:Face(top, V(0, 1, 0))
		end
		self:Face(bottom, V(0, -1, 0))
	end
end

-- Rows of { y, radius } around the axis x, z with flat sides.
function Masonry:Turned(x: number, z: number, sides: number, profile: { { number } })
	for index = 1, #profile - 1 do
		local a, b = profile[index], profile[index + 1]
		if a[1] == b[1] then
			-- A ledge
			for side = 0, sides - 1 do
				local a0, a1 = (side - 0.5) / sides * TAU, (side + 0.5) / sides * TAU
				local n0, n1 = V(sin(a0), 0, cos(a0)), V(sin(a1), 0, cos(a1))
				local centre = V(x, a[1], z)
				self:Face({ centre + n0 * a[2], centre + n1 * a[2], centre + n1 * b[2], centre + n0 * b[2] }, V(0, a[2] - b[2], 0))
			end
		else
			self:Frustum(x, z, sides, a[1], a[2], b[1], b[2], false)
		end
	end
end

-- Pointed roof with knobs along its edges.
function Masonry:Spire(x: number, y: number, z: number, radius: number, height: number, sides: number, knobs: number?)
	self:Frustum(x, z, sides, y, radius, y + height, 0, false)
	for step = 1, knobs or 0 do
		local t = step / ((knobs :: number) + 1)
		local size = radius * 0.13 * (1 - t * 0.55)
		for side = 0, sides - 1 do
			local angle = (side + 0.5) / sides * TAU
			local r = radius * (1 - t) + size * 0.35
			self:Box(x + sin(angle) * r, y + height * t, z + cos(angle) * r, size, size * 1.7, size, 0.3)
		end
	end
end

-- Small tower that crowns a buttress.
function Masonry:Pinnacle(x: number, y: number, z: number, width: number, height: number)
	self:Box(x, y, z, width, height * 0.36, width)
	self:Box(x, y + height * 0.36, z, width * 1.3, height * 0.05, width * 1.3)
	self:Frustum(x, z, 4, y + height * 0.41, width * 0.72, y + height, 0, false)
	local knob = width * 0.24
	for _, t in { 0.55, 0.7 } do
		local r = width * 0.5 * (1 - (t - 0.41) / 0.59)
		self:Corners(r, r, function(cx, cz)
			self:Box(x + cx, y + height * t, z + cz, knob, knob * 1.4, knob, 0.4)
		end)
	end
end

-- Pitched roof. The ridge runs along z.
function Masonry:Gable(x: number, y: number, z: number, width: number, height: number, depth: number)
	local a, b = width / 2, depth / 2
	local base = V(x, y, z)
	local l0, l1, r0, r1 = base + V(-a, 0, b), base + V(-a, 0, -b), base + V(a, 0, b), base + V(a, 0, -b)
	local t0, t1 = base + V(0, height, b), base + V(0, height, -b)
	self:Face({ l0, r0, t0 }, V(0, 0, 1))
	self:Face({ l1, r1, t1 }, V(0, 0, -1))
	self:Face({ l0, l1, t1, t0 }, V(-1, 1, 0))
	self:Face({ r0, r1, t1, t0 }, V(1, 1, 0))
end

-- Raised coping along both slopes of a gable, on the +Z side, with knobs and a cross-shaped top.
function Masonry:GableTrim(x: number, y: number, z: number, width: number, height: number, size: number)
	local a = width / 2
	local slope = V(a, height, 0)
	local count = math.max(3, floor(slope.Magnitude / (size * 3.2)))
	for _, side in { -1, 1 } do
		local from, to = V(x + side * a, y, z), V(x, y + height, z)
		local along = to - from
		local normal = V(side * height, a, 0).Unit
		self:Face({ from, to, to + normal * size, from + normal * size }, V(0, 0, 1))
		self:Face({ from + V(0, 0, -size), to + V(0, 0, -size), to + normal * size + V(0, 0, -size), from + normal * size + V(0, 0, -size) }, V(0, 0, -1))
		self:Face({ from + normal * size, to + normal * size, to + normal * size + V(0, 0, -size), from + normal * size + V(0, 0, -size) }, normal)
		for knob = 1, count - 1 do
			local p = from + along * (knob / count) + normal * size
			self:Box(p.X, p.Y - size * 0.3, p.Z - size / 2, size * 0.9, size * 1.6, size * 0.9, 0.3)
		end
	end
	self:Pinnacle(x, y + height, z - size / 2, size * 1.4, size * 7)
end

--------------------------------------------------------------------------------
-- Openings. They stand on the plane z = 0 of the frame, centred on x = 0, and face +Z.
--------------------------------------------------------------------------------

-- Outline of a pointed arch from the bottom left, over the tip, to the bottom right.
local function lancet(width: number, height: number, steps: number): { Vector3 }
	local half = width / 2
	local spring = math.max(height - width * 0.866, 0)
	local rise = height - spring
	local points = { V(-half, 0, 0) }
	for step = 0, steps do
		local angle = math.pi - (math.pi / 3) * step / steps
		table.insert(points, V(half + width * cos(angle), spring + width * sin(angle) * (rise / (width * 0.866)), 0))
	end
	for step = steps - 1, 0, -1 do
		local angle = (math.pi / 3) * step / steps
		table.insert(points, V(-half + width * cos(angle), spring + width * sin(angle) * (rise / (width * 0.866)), 0))
	end
	table.insert(points, V(half, 0, 0))
	return points
end
Masonry.LancetOutline = lancet

-- Square moulding that follows an outline.
function Masonry:Moulding(points: { Vector3 }, centre: Vector3, width: number, depth: number, back: number?)
	local rear = V(0, 0, back or 0)
	local outer = {}
	for index, position in points do
		local before, after = points[math.max(index - 1, 1)], points[math.min(index + 1, #points)]
		local along = (after - before).Unit
		local normal = V(-along.Y, along.X, 0)
		if normal:Dot(position - centre) < 0 then
			normal = -normal
		end
		outer[index] = position + normal * width
	end
	local front = V(0, 0, depth)
	for index = 1, #points - 1 do
		local a, b, c, d = points[index], points[index + 1], outer[index + 1], outer[index]
		local out = (c + d - a - b) / 2
		self:Face({ a + front, b + front, c + front, d + front }, V(0, 0, 1))
		self:Face({ d + rear, c + rear, c + front, d + front }, out)
		self:Face({ a + rear, b + rear, b + front, a + front }, -out)
	end
end

-- Glowing pointed window with a frame, a mullion and cross bars.
function Masonry:Lancet(x: number, y: number, width: number, height: number, options: { [string]: any }?)
	local settings = options or {}
	self:At(CFrame.new(x, y, 0), function()
		local outline = lancet(width, height, settings.Steps or 4)
		local pane = {}
		for index, position in outline do
			pane[index] = position + V(0, 0, 0.12)
		end
		local centre = V(0, height * 0.35, 0.12)
		local heat = settings.Heat or 0.8
		for index = 1, #pane - 1 do
			local function hot(p: Vector3): number
				return heat * (1 - 0.75 * (p.Y / height) ^ 0.8)
			end
			self:Light({ centre, pane[index], pane[index + 1] }, V(0, 0, 1), { heat, hot(pane[index]), hot(pane[index + 1]) })
		end
		self:Light({ centre, pane[#pane], pane[1] }, V(0, 0, 1), { heat, heat * 0.9, heat * 0.9 })
		local bar = settings.Bar or width * 0.13
		self:Moulding(outline, V(0, height * 0.4, 0), settings.Frame or width * 0.2, settings.Depth or width * 0.3)
		if settings.Mullions ~= 0 then
			for index = 1, settings.Mullions or 1 do
				local at = (index / ((settings.Mullions or 1) + 1) - 0.5) * width
				self:Box(at, 0, 0.3, bar, height * (1 - 0.32 * (math.abs(at) * 2 / width) ^ 1.5) * 0.97, 0.6)
			end
			for index = 1, settings.Bars or 2 do
				self:Box(0, height * 0.62 * index / ((settings.Bars or 2) + 0.4), 0.25, width, bar * 0.8, 0.45)
			end
		end
		-- Sill
		self:Box(0, -width * 0.16, 0.4, width * 1.5, width * 0.16, width * 0.5)
	end)
end

-- Round window: petals around a heart.
function Masonry:Rose(x: number, y: number, radius: number, petals: number)
	self:At(CFrame.new(x, y, 0), function()
		local steps = petals * 2
		local function around(r: number, angle: number, z: number): Vector3
			return V(sin(angle) * r, cos(angle) * r, z)
		end
		for step = 0, steps - 1 do
			local a0, a1 = step / steps * TAU, (step + 1) / steps * TAU
			self:Light({ around(radius * 0.3, a0, 0.12), around(radius * 0.3, a1, 0.12), around(radius, a1, 0.12), around(radius, a0, 0.12) }, V(0, 0, 1), { 1, 1, 0.42, 0.42 })
			self:Light({ V(0, 0, 0.12), around(radius * 0.3, a0, 0.12), around(radius * 0.3, a1, 0.12) }, V(0, 0, 1), 1)
		end
		local function ring(r: number, width: number, depth: number, count: number)
			local outline = {}
			for step = 0, count do
				table.insert(outline, around(r, step / count * TAU, 0))
			end
			self:Moulding(outline, Vector3.zero, width, depth)
		end
		ring(radius, radius * 0.14, radius * 0.22, 28)
		ring(radius * 1.2, radius * 0.07, radius * 0.14, 28)
		ring(radius * 0.26, radius * 0.07, radius * 0.1, 12)
		for petal = 0, petals - 1 do
			self:At(CFrame.Angles(0, 0, petal / petals * TAU), function()
				self:Box(0, radius * 0.3, 0.3, radius * 0.055, radius * 0.7, 0.7)
				self:At(CFrame.Angles(0, 0, math.pi / petals) * CFrame.new(0, radius * 0.76, 0), function()
					local outline = {}
					for step = 0, 6 do
						local angle = -math.pi / 2 + step / 6 * math.pi
						table.insert(outline, V(sin(angle) * radius * 0.17, cos(angle) * radius * 0.17, 0))
					end
					self:Moulding(outline, Vector3.zero, radius * 0.045, 0.6)
				end)
			end)
		end
	end)
end

-- Wall with a pointed opening, from z = -depth to 0.
function Masonry:ArchWall(x: number, y: number, width: number, height: number, opening: number, openingHeight: number, depth: number)
	self:At(CFrame.new(x, y, 0), function()
		local outline = lancet(opening, openingHeight, 6)
		local half = width / 2
		for _, side in { { 0, V(0, 0, 1) }, { -depth, V(0, 0, -1) } } do
			local z, out = side[1], side[2]
			self:Face({ V(-half, 0, z), V(-opening / 2, 0, z), V(-opening / 2, height, z), V(-half, height, z) }, out)
			self:Face({ V(opening / 2, 0, z), V(half, 0, z), V(half, height, z), V(opening / 2, height, z) }, out)
			for index = 2, #outline - 2 do
				local a, b = outline[index], outline[index + 1]
				if b.X - a.X > 1e-3 then
					self:Face({ a + V(0, 0, z), b + V(0, 0, z), V(b.X, height, z), V(a.X, height, z) }, out)
				end
			end
		end
		for index = 1, #outline - 1 do
			local a, b = outline[index], outline[index + 1]
			self:Face({ a, b, b - V(0, 0, depth), a - V(0, 0, depth) }, V(0, openingHeight * 0.4, -depth / 2) - (a + b) / 2)
		end
		self:Face({ V(-half, 0, 0), V(-half, height, 0), V(-half, height, -depth), V(-half, 0, -depth) }, V(-1, 0, 0))
		self:Face({ V(half, 0, 0), V(half, height, 0), V(half, height, -depth), V(half, 0, -depth) }, V(1, 0, 0))
		self:Face({ V(-half, height, 0), V(half, height, 0), V(half, height, -depth), V(-half, height, -depth) }, V(0, 1, 0))
	end)
end

--------------------------------------------------------------------------------
-- Details
--------------------------------------------------------------------------------

-- Band that runs around a square tower.
function Masonry:Course(y: number, width: number, height: number, depth: number?)
	self:Box(0, y, 0, width, height * 0.5, depth or width, 1 + height * 0.35 / width)
	self:Box(0, y + height * 0.5, 0, width + height * 0.7, height * 0.5, (depth or width) + height * 0.7)
end

-- Stepped pillar against a wall that faces +Z.
function Masonry:Buttress(x: number, y: number, width: number, height: number, depth: number, steps: number?)
	local count = steps or 3
	local bottom = y
	for step = 1, count do
		local part = height / count
		local reach = depth * (1 - (step - 1) / count * 0.72)
		local after = depth * (1 - step / count * 0.72)
		self:Box(x, bottom, reach / 2 - 0.2, width, part * 0.86, reach)
		-- Sloping shoulder
		local z0, z1, y0, y1 = reach - 0.2, after - 0.2, bottom + part * 0.86, bottom + part
		local a = width / 2
		self:Face({ V(x - a, y0, z0), V(x + a, y0, z0), V(x + a, y1, z1), V(x - a, y1, z1) }, V(0, 1, 1))
		self:Face({ V(x - a, y0, z0), V(x - a, y1, z1), V(x - a, y1, 0), V(x - a, y0, 0) }, V(-1, 0, 0))
		self:Face({ V(x + a, y0, z0), V(x + a, y1, z1), V(x + a, y1, 0), V(x + a, y0, 0) }, V(1, 0, 0))
		bottom += part
	end
end

-- Flying buttress: a half arch from `low` (outside) up to `high` (at the wall), `width` thick.
function Masonry:Flyer(low: Vector3, high: Vector3, thickness: number, width: number)
	local steps = 7
	local side = (high - low):Cross(Vector3.yAxis).Unit * width / 2
	local previousTop, previousBottom
	for step = 0, steps do
		local t = step / steps
		local top = low:Lerp(high, t)
		local arch = low + (high - low) * V(t, 0, t) + V(0, (high.Y - low.Y) * sqrt(math.max(0, 1 - (1 - t) ^ 2)) * 0.98 - thickness, 0)
		local bottom = V(arch.X, math.min(arch.Y, top.Y - thickness * 0.55), arch.Z)
		if previousTop then
			self:Face({ previousTop + side, top + side, bottom + side, previousBottom + side }, side)
			self:Face({ previousTop - side, top - side, bottom - side, previousBottom - side }, -side)
			self:Face({ previousTop + side, top + side, top - side, previousTop - side }, V(0, 1, 0))
			self:Face({ previousBottom + side, bottom + side, bottom - side, previousBottom - side }, V(0, -1, 0))
		end
		previousTop, previousBottom = top, bottom
	end
end

-- Battlements along x.
function Masonry:Crenels(x: number, y: number, z: number, width: number, size: number, depth: number)
	local count = math.max(2, floor(width / (size * 1.9)))
	for index = 0, count do
		self:Box(x + (index / count - 0.5) * (width - size), y, z, size, size * 1.15, depth)
	end
end

-- Moon sickle standing on `y`, horns upwards. `turn` rolls it.
function Masonry:Crescent(x: number, y: number, z: number, radius: number, depth: number, turn: number?, glow: boolean?)
	self:At(CFrame.new(x, y + radius, z) * CFrame.Angles(0, 0, turn or 0), function()
		local steps = 18
		local previousOuter, previousInner
		for step = 0, steps do
			local angle = math.rad(215) * (step / steps - 0.5) + math.pi
			local outer = V(sin(angle), cos(angle), 0) * radius
			local thickness = radius * 0.42 * sin(step / steps * math.pi) ^ 0.8
			local inner = outer * (1 - thickness / radius) + V(0, thickness * 0.1, 0)
			if previousOuter then
				local z0 = V(0, 0, depth / 2)
				if glow then
					self:Light({ previousOuter + z0, outer + z0, inner + z0, previousInner + z0 }, V(0, 0, 1), 0.85)
					self:Light({ previousOuter - z0, outer - z0, inner - z0, previousInner - z0 }, V(0, 0, -1), 0.85)
				else
					self:Face({ previousOuter + z0, outer + z0, inner + z0, previousInner + z0 }, V(0, 0, 1))
					self:Face({ previousOuter - z0, outer - z0, inner - z0, previousInner - z0 }, V(0, 0, -1))
				end
				self:Face({ previousOuter + z0, outer + z0, outer - z0, previousOuter - z0 }, outer)
				self:Face({ previousInner + z0, inner + z0, inner - z0, previousInner - z0 }, -inner)
			end
			previousOuter, previousInner = outer, inner
		end
	end)
end

-- Ball of light.
function Masonry:Sphere(x: number, y: number, z: number, radius: number, heat: number)
	local rings, segments = 5, 8
	for ring = 0, rings - 1 do
		for segment = 0, segments - 1 do
			local function at(r: number, s: number): Vector3
				local pitch, angle = r / rings * math.pi, s / segments * TAU
				return V(x, y, z) + V(cos(angle) * sin(pitch), cos(pitch), sin(angle) * sin(pitch)) * radius
			end
			local a, b, c, d = at(ring, segment), at(ring, segment + 1), at(ring + 1, segment + 1), at(ring + 1, segment)
			local out = (a + c) / 2 - V(x, y, z)
			if ring > 0 then
				self:Light({ a, b, c }, out, heat)
			end
			if ring < rings - 1 then
				self:Light({ a, c, d }, out, heat)
			end
		end
	end
end

-- Band of light on a wall that faces +Z: runes between two lines.
function Masonry:Runes(x: number, y: number, width: number, height: number, seed: number, heat: number?)
	local count = math.max(1, floor(width / (height * 0.9)))
	local cell = width / count
	for index = 0, count - 1 do
		local left = x - width / 2 + cell * (index + 0.5)
		local bits = floor((noise(index * 1.7 + seed, seed * 3.1) + 0.5) * 31) + 1
		local function stroke(x0: number, y0: number, x1: number, y1: number)
			local from, to = V(left + x0 * cell * 0.62, y + y0 * height, 0.15), V(left + x1 * cell * 0.62, y + y1 * height, 0.15)
			local side = (to - from).Unit:Cross(V(0, 0, 1)) * height * 0.055
			self:Light({ from - side, to - side, to + side, from + side }, V(0, 0, 1), heat or 0.7)
		end
		stroke(0, 0.05, 0, 0.95)
		if bit32.btest(bits, 1) then stroke(-0.5, 0.95, 0.5, 0.75) end
		if bit32.btest(bits, 2) then stroke(-0.5, 0.35, 0.5, 0.6) end
		if bit32.btest(bits, 4) then stroke(-0.5, 0.05, -0.5, 0.5) end
		if bit32.btest(bits, 8) then stroke(0.5, 0.45, 0.5, 0.95) end
		if bit32.btest(bits, 16) then stroke(-0.5, 0.5, 0, 0.75) end
	end
end

-- Hanging rock under a floating island: a ragged cone from the radius `radius` at `y` downwards.
function Masonry:Rock(x: number, y: number, z: number, radius: number, depth: number, seed: number)
	local segments = 16
	local rows = { { 1, 0 }, { 1.04, 0.07 }, { 0.86, 0.24 }, { 0.62, 0.46 }, { 0.36, 0.72 }, { 0.12, 0.94 }, { 0, 1 } }
	local function at(row: number, segment: number): Vector3
		local entry = rows[row]
		local angle = (segment % segments) / segments * TAU
		local cx, cz = cos(angle), sin(angle)
		local rough = 1 + 0.5 * noise(cx * 1.7 + seed, cz * 1.7, entry[2] * 2.4) + 0.24 * noise(cx * 4.6, cz * 4.6 + seed, entry[2] * 6)
		local drop = entry[2] * (1 + 0.5 * noise(cx * 2.2, cz * 2.2, seed + 4))
		return V(x + cx * entry[1] * rough * radius, y - drop * depth, z + cz * entry[1] * rough * radius)
	end
	for row = 1, #rows - 1 do
		for segment = 0, segments - 1 do
			local a, b, c, d = at(row, segment), at(row, segment + 1), at(row + 1, segment + 1), at(row + 1, segment)
			local out = (a + c) / 2 - V(x, y - depth * 0.3, z)
			self:Face({ a, b, c }, out)
			if row < #rows - 1 then
				self:Face({ a, c, d }, out)
			end
		end
	end
	local top = {}
	for segment = 0, segments - 1 do
		table.insert(top, at(1, segment))
	end
	self:Face(top, V(0, 1, 0))
end

return Masonry
