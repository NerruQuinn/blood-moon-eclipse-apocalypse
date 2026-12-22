--[[
	ArchitectureController
	The fallen kingdom: carves its buildings (Blueprints, Masonry), places them (Layout), lifts
	them out of the ground, lights their windows, opens the gate, lets islands drift, ties
	everything together with streams of energy, and breaks it when the blast arrives.

	All parts are anchored meshes without collision that only exist on the client. Nothing here
	uses physics.
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)
local Toolkit = require(script.Parent.VFXController.Toolkit)
local Blueprints = require(script.Blueprints)
local Layout = require(script.Layout)
local Masonry = require(script.Masonry)

local Palette = Config.Palette
local Settings = Config.Architecture
local timeline = Config.Timeline
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local ArchitectureController = {}
ArchitectureController.__index = ArchitectureController

--------------------------------------------------------------------------------
-- Meshes
--------------------------------------------------------------------------------

for name, sections in Blueprints do
	for _, section in sections do
		-- Stone and glow come from one carving, which is dropped once both have been fetched
		local carved
		local function fetch(shape: string)
			local kit = carved
			if kit then
				carved = nil
			else
				kit = Masonry.new()
				section.Build(kit)
				carved = kit
			end
			return kit[shape]
		end
		local id = `{name}/{section.Name}`
		Toolkit.Register(id, function()
			return fetch("Stone")
		end, {
			Solid = true, Shadow = true, Material = Enum.Material.Slate, Fallback = section.Fallback, Tint = Settings.Stone,
		})
		Toolkit.Register(`{id}/Glow`, function()
			return fetch("Glow")
		end, { Solid = true })
	end
end

--------------------------------------------------------------------------------
-- Construction
--------------------------------------------------------------------------------

local function groundAt(position: Vector3, level: number, params: RaycastParams): number
	local result = Workspace:Raycast(Vector3.new(position.X, level + 60, position.Z), Vector3.yAxis * -90, params)
	-- Roofs and pits do not count: the kingdom keeps the level of the caster
	return if result and math.abs(result.Position.Y - level) < 14 then result.Position.Y else level
end

-- `ground` is the upright CFrame on the ground under the caster, looking along the cast.
function ArchitectureController.new(ground: CFrame, folder: Instance, seed: number, ignore: { Instance })
	local self = setmetatable({}, ArchitectureController)
	self.Ground = ground
	self._folder = folder
	self._random = Random.new(seed)
	self._buildings = {}
	self._chunks = {}
	self._links = {}
	self._opacity = 1
	self._gateOpen = 0
	self._power = 0

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local tier = Toolkit.Quality.Architecture
	for index, entry in Layout do
		if entry.Tier <= tier then
			self:_add(entry, index, params)
		end
	end
	-- The leaves hang in the gate
	for _, side in { "GateLeft", "GateRight" } do
		if self.Gate then
			self:_addLeaf(side)
		end
	end
	return self
end

function ArchitectureController:_sections(name: string, folder: Instance, castShadow: boolean)
	local sections = {}
	for _, section in Blueprints[name] do
		local id = `{name}/{section.Name}`
		local stone = Toolkit.Piece(id, folder)
		stone:SetColor(Settings.Stone)
		stone.Part.CastShadow = castShadow and Toolkit.Quality.Shadows
		local glow = Toolkit.Piece(`{id}/Glow`, folder, Color3.new())
		local top = stone.Template.Offset.Y + stone.Template.Size.Y / 2
		table.insert(sections, {
			Stone = stone,
			Glow = glow,
			Top = top,
			Middle = stone.Template.Offset,
			Extent = stone.Template.Size,
			Swing = CFrame.Angles(0, self._random:NextNumber(0, 6.28), 0) * Vector3.new(0, 0, self._random:NextNumber(50, 120)),
			Tilt = Vector3.new(self._random:NextNumber(-0.5, 0.5), self._random:NextNumber(-1.6, 1.6), self._random:NextNumber(-0.5, 0.5)),
			Noise = self._random:NextNumber(0, 100),
		})
	end
	return sections
end

function ArchitectureController:_add(entry, index: number, params: RaycastParams)
	local scale = (entry.Scale or 1) * Settings.Scale
	local spot = self.Ground * CFrame.new(entry.X * Settings.Scale, 0, -entry.Ahead * Settings.Scale)
	local floating = entry.Mode == "Float"
	local level = if floating then spot.Y else groundAt(spot.Position, spot.Y, params) - 0.4
	local home = spot.Rotation * CFrame.Angles(0, math.rad(entry.Yaw or 0), 0)
		+ Vector3.new(spot.X, level + (entry.Up or 0) * Settings.Scale, spot.Z)
	local building = {
		Entry = entry,
		Name = entry.Name,
		Home = home,
		Scale = scale,
		Start = entry.Start,
		Floating = floating,
		Phase = index * 1.37,
		Sections = self:_sections(entry.Name, self._folder, entry.Ahead < 400 and entry.Tier < 3),
		Stay = entry.Stay or 0,
	}
	building.Height = 0
	for order, section in building.Sections do
		building.Height = math.max(building.Height, section.Top * scale)
		section.Start = building.Start + (if entry.Mode == "Assemble" then (order - 1) * (entry.Gap or 0.15) else 0)
		section.Assemble = entry.Mode == "Assemble" and order > 1
		section.Home = home
		section.Stone.Part.Parent = nil -- appears when it starts to move
		if section.Glow then
			section.Glow.Part.Parent = nil
		end
	end
	table.insert(self._buildings, building)
	if entry.Name == "Gate" then
		self.Gate = building
	elseif entry.Name == "Cathedral" then
		self.Cathedral = building
	elseif entry.Name == "Tower" and not self.Tower then
		self.Tower = building
	end
end

function ArchitectureController:_addLeaf(name: string)
	local gate = self.Gate
	local side = if name == "GateLeft" then -1 else 1
	local building = {
		Entry = { Ahead = 0 },
		Name = name,
		Home = gate.Home * CFrame.new(22 * side * gate.Scale, 0, -9 * gate.Scale),
		Scale = gate.Scale,
		Start = gate.Start + 0.1,
		Leaf = side,
		Phase = 0,
		Sections = self:_sections(name, self._folder, true),
		Stay = 0,
		Height = 90 * gate.Scale,
	}
	local section = building.Sections[1]
	section.Start = building.Start
	section.Home = building.Home
	section.Stone.Part.Parent = nil
	section.Glow.Part.Parent = nil
	table.insert(self._buildings, building)
end

-- World position of a point of a building, in the units of its blueprint.
function ArchitectureController:PointOf(building, point: Vector3): Vector3
	return building.Home * (point * building.Scale)
end

-- Places that lightning and secondary explosions like to hit.
function ArchitectureController:GetTargets(): { Vector3 }
	local targets = {}
	for _, building in self._buildings do
		if not building.Leaf and building.Height > 60 then
			table.insert(targets, building.Home.Position + Vector3.yAxis * building.Height * 0.8)
		end
	end
	return targets
end

--------------------------------------------------------------------------------
-- Streams of energy between the buildings
--------------------------------------------------------------------------------

function ArchitectureController:_link(from: Vector3, to: Vector3, width: number, bend: Vector3, start: number)
	local color = Toolkit.Gradient(Palette.Orange, Palette.Scarlet, Palette.Blood)
	local line = Toolkit.Line(self._folder, "Flow", color, {
		Brightness = 5, TextureMode = Enum.TextureMode.Wrap, TextureLength = 70, TextureSpeed = 0.9,
		Segments = 14, Fade = { 0.9, 1, 0.9 },
	})
	line:SetOpacity(0)
	table.insert(self._links, { Line = line, From = from, To = to, Width = width, Bend = bend, Start = start })
end

function ArchitectureController:Connect()
	if self._connected then
		return
	end
	self._connected = true
	local gate, cathedral, tower = self.Gate, self.Cathedral, self.Tower
	local crest = self:PointOf(gate, Vector3.new(0, 162, -9))
	local crown = self:PointOf(cathedral, Vector3.new(0, 337, -92))
	local up = Vector3.yAxis
	self:_link(crest, crown, 13, up * 40, timeline.GateOpen + 0.15)
	self:_link(self:PointOf(tower, Vector3.new(0, 221, 0)), self:PointOf(cathedral, Vector3.new(-47, 240, -6)), 9, up * -34, timeline.GateOpen)
	local pillars, monuments = {}, {}
	for _, building in self._buildings do
		if building.Name == "Pillar" then
			table.insert(pillars, building)
		elseif building.Name == "Monument" then
			table.insert(monuments, building)
			self:_link(self:PointOf(building, Vector3.new(0, 61, 0)), crest, 9, up * 24, timeline.Revelation + 0.1)
		elseif building.Floating and building.Name ~= "Platform" then
			-- The islands bleed
			local from = building.Home.Position - up * 20 * building.Scale
			self:_link(from, Vector3.new(from.X, self.Ground.Y - 4, from.Z), 15 * building.Scale, Vector3.zero, building.Start + 1.1)
		elseif building.Name == "Needle" and building.Entry.Tier == 1 then
			self:_link(self:PointOf(building, Vector3.new(0, 221, 0)), self:PointOf(cathedral, Vector3.new(47, 240, -6)), 9, up * -30, timeline.GateOpen)
		end
	end
	for _, building in pillars do
		local best, distance = nil, 44
		for _, other in pillars do
			local offset = other.Home.Position - building.Home.Position
			if other ~= building and offset.Magnitude < distance and self.Ground:VectorToObjectSpace(offset).Z < -5 then
				best, distance = other, offset.Magnitude
			end
		end
		if best then
			local orb = Vector3.new(0, 51.4, 0)
			self:_link(self:PointOf(building, orb), self:PointOf(best, orb), 3.4, up * -5, building.Start + 1.4)
		end
	end
end

function ArchitectureController:_stepLinks(time: number)
	for _, link in self._links do
		local grow = Ease(Range(time, link.Start, link.Start + 0.55), "Sine", "InOut")
		local broken = link.BreakAt and Range(time, link.BreakAt, link.BreakAt + 0.25) or 0
		local opacity = (if grow > 0 then 1 else 0) * (1 - broken) * self._opacity
		link.Line:SetOpacity(opacity * 0.85)
		if opacity > 0 and grow ~= link.Grow then
			link.Grow = grow
			local bend = if link.Bend.Magnitude > 0 then link.Bend * grow else nil
			link.Line:Place(link.From, link.From:Lerp(link.To, math.max(grow, 0.02)), link.Width, link.Width, bend)
		end
	end
end

-- Light that pours out of the opening gate and runs down the processional way.
function ArchitectureController:_stepGateLight(time: number)
	local gate = self.Gate
	if not self._gateLight then
		if time < timeline.GateOpen then
			return
		end
		local gradient = Toolkit.Gradient
		local rays = {}
		for index = -2, 2 do
			local ray = Toolkit.Line(self._folder, "Ray", gradient(Palette.White, Palette.Orange, Palette.Scarlet), { Brightness = 3.4, Fade = { 1, 0.6, 0 } })
			table.insert(rays, { Line = ray, Side = index })
		end
		self._gateLight = {
			Glow = Toolkit.Quad(self._folder, "Glow", gradient(Palette.White, Palette.Orange), 5),
			Rays = rays,
		}
	end
	local broken = gate.Sections[2].BreakAt and Range(time, gate.Sections[2].BreakAt, gate.Sections[2].BreakAt + 0.3) or 0
	local open = Ease(self._gateOpen, "Quint", "InOut") * (1 - broken) * self._opacity
	local scale = gate.Scale
	local light = self._gateLight
	light.Glow:Place(gate.Home * CFrame.new(0, 34 * scale, -30 * scale) * CFrame.Angles(math.pi / 2, 0, 0), 62 * scale)
	light.Glow:SetOpacity(open)
	for _, ray in light.Rays do
		local from = gate.Home * (Vector3.new(ray.Side * 5, 34 - math.abs(ray.Side) * 5, -6) * scale)
		local to = gate.Home * (Vector3.new(ray.Side * 34, 4 + 6 * math.abs(ray.Side), 40 + 110 * open) * scale)
		ray.Line:Place(from, to, 26 * scale * open, 54 * scale)
		ray.Line:SetOpacity(open * (0.42 + 0.12 * math.sin(time * 3 + ray.Side * 2)))
	end
end

--------------------------------------------------------------------------------
-- Emergence
--------------------------------------------------------------------------------

function ArchitectureController:_dust(building)
	local radius = math.clamp(building.Height * 0.2, 8, 60)
	local anchor = Toolkit.Anchor(self._folder, building.Home.Rotation + Vector3.new(building.Home.X, self.Ground.Y + 1, building.Home.Z), "Dust")
	anchor.Size = Vector3.new(radius * 1.6, 1, radius * 1.6)
	local smoke = Toolkit.Emitter(anchor, {
		Texture = "Smoke",
		Color = Toolkit.Gradient(Palette.Blood, Palette.Deep, Palette.Dark),
		LightEmission = 0.35,
		Brightness = 1.6,
		Size = Toolkit.Fade(0, radius * 0.5, 0.3, radius * 1.1, 1, radius * 1.7),
		Transparency = Toolkit.Fade(0, 1, 0.12, 0.45, 0.5, 0.7, 1, 1),
		Lifetime = NumberRange.new(1.1, 2),
		Speed = NumberRange.new(radius * 0.4, radius * 1),
		SpreadAngle = Vector2.new(75, 75),
		Drag = 1.6,
		RotSpeed = NumberRange.new(-35, 35),
		EmissionDirection = Enum.NormalId.Top,
	})
	Toolkit.Emit(smoke, 9)
	building.Smoke = smoke
	if building.Entry.Ahead < 300 then
		Toolkit.Emit(Toolkit.Emitter(anchor, {
			Texture = "Spark",
			Color = Toolkit.Gradient(Palette.White, Palette.Orange, Palette.Scarlet),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Rotation = NumberRange.new(90),
			Size = Toolkit.Fade(0, radius * 0.09, 1, 0),
			Squash = Toolkit.Fade(0, -1.4, 1, -1.4),
			Lifetime = NumberRange.new(0.5, 1.2),
			Speed = NumberRange.new(radius * 1.6, radius * 4),
			SpreadAngle = Vector2.new(40, 40),
			Acceleration = Vector3.yAxis * -70,
			EmissionDirection = Enum.NormalId.Top,
			Brightness = 5,
		}), 26)
	end
end

function ArchitectureController:_placeSection(building, section, cframe: CFrame)
	section.CFrame = cframe
	section.Stone:Place(cframe, building.Scale)
	if section.Glow then
		section.Glow:Place(cframe, building.Scale)
	end
end

-- Where a rising section is, `time` on the timeline.
function ArchitectureController:_rise(building, section, time: number): CFrame
	local duration = Settings.RiseTime
	local home = section.Home
	if building.Floating then
		local alpha = Ease(Range(time, section.Start, section.Start + duration * 1.5), "Cubic", "Out")
		local drop = (home.Y - self.Ground.Y + 70) * (1 - alpha)
		local age = time - section.Start
		local drift = math.sin(age * 0.8 + building.Phase) * Settings.FloatHeight * alpha
		return (home + Vector3.yAxis * (drift - drop))
			* CFrame.Angles(math.sin(age * 0.5 + building.Phase) * 0.03, age * 0.035 + (1 - alpha) * 1.5, math.cos(age * 0.4 + building.Phase) * 0.03)
	end
	local alpha = Range(time, section.Start, section.Start + duration)
	if section.Assemble then
		-- Climbs beside its place, hangs for a breath, then slams in
		duration *= 0.85
		alpha = Range(time, section.Start, section.Start + duration)
		local lift = Ease(alpha / 0.62, "Cubic", "Out")
		local join = Ease((alpha - 0.38) / 0.62, "Back", "InOut")
		local height = section.Top * building.Scale + 20
		local offset = section.Swing * building.Scale * (1 - join) * 0.75
		local rise = -height * (1 - lift) + 16 * building.Scale * lift * (1 - join)
		local tilt = section.Tilt * (1 - join)
		local pivot = section.Middle * building.Scale
		return home * CFrame.new(offset + Vector3.yAxis * rise) * CFrame.new(pivot) * CFrame.Angles(tilt.X, tilt.Y, tilt.Z) * CFrame.new(-pivot)
	end
	local up = Ease(alpha, "Quart", "Out")
	local rumble = (1 - alpha) * 0.7
	return home
		* CFrame.new(math.noise(time * 23, section.Noise) * rumble, -(section.Top * building.Scale + 6) * (1 - up), math.noise(section.Noise, time * 23) * rumble)
		* CFrame.Angles(math.noise(time * 9, 2, section.Noise) * 0.04 * (1 - alpha), 0, math.noise(time * 9, 8, section.Noise) * 0.04 * (1 - alpha))
end

-- Sections on their way through the air must not pass right in front of the lens.
local LENS_GAP = 24
local function blocksLens(part: BasePart): boolean
	local eye = part.CFrame:PointToObjectSpace(Workspace.CurrentCamera.CFrame.Position)
	local half = part.Size / 2
	return Vector3.new(
		math.max(math.abs(eye.X) - half.X, 0),
		math.max(math.abs(eye.Y) - half.Y, 0),
		math.max(math.abs(eye.Z) - half.Z, 0)
	).Magnitude < LENS_GAP
end

function ArchitectureController:_showSection(section, shown: boolean)
	if section.Shown ~= shown then
		section.Shown = shown
		local parent = if shown then self._folder else nil
		section.Stone.Part.Parent = parent
		if section.Glow then
			section.Glow.Part.Parent = parent
		end
	end
end

function ArchitectureController:_stepBuilding(building, time: number)
	if time < building.Start then
		return
	end
	if not building.Started then
		building.Started = true
		building.Begin = true
		self:_dust(building)
	elseif building.Smoke and not building.Second and time > building.Start + 0.35 then
		building.Second = true
		Toolkit.Emit(building.Smoke, 7)
	end
	for order, section in building.Sections do
		if time < section.Start or section.Gone then
			continue
		end
		local flying = section.Assemble and time < section.Start + Settings.RiseTime * 0.8
		if not flying then
			self:_showSection(section, true)
		end
		if section.BreakAt and time >= section.BreakAt then
			self:_stepBroken(building, section, time)
			continue
		end
		local duration = Settings.RiseTime * (if building.Floating then 1.5 else 1)
		if building.Leaf then
			local swing = Ease(self._gateOpen, "Quint", "InOut") * math.rad(104)
			self:_placeSection(building, section, self:_rise(building, section, time) * CFrame.Angles(0, swing * building.Leaf, 0))
		elseif building.Floating or time < section.Start + duration + 0.1 then
			self:_placeSection(building, section, self:_rise(building, section, time))
		end
		if flying then
			self:_showSection(section, not blocksLens(section.Stone.Part))
		end
		if section.Glow then
			-- The windows catch fire from the ground upwards
			local lit = Range(time, section.Start + duration * 0.72, section.Start + duration * 0.72 + 0.4)
			local flicker = if lit < 1 then lit * (0.55 + 0.9 * math.abs(math.noise(time * 14, section.Noise))) else 1
			local pulse = 0.72 + 0.12 * math.sin(time * 2.2 + building.Phase + order) + self._power * 0.4
			local value = math.clamp(flicker * pulse, 0, 1) * self._opacity
			section.Glow:SetColor(Color3.new(value, value, value))
		end
		if self._opacity < 1 then
			section.Stone:SetOpacity(self._opacity)
			if section.Glow then
				section.Glow:SetOpacity(self._opacity)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- Collapse
--------------------------------------------------------------------------------

-- The blast starts at `origin` when the timeline shows `time`. Every section learns when the wave
-- reaches it.
function ArchitectureController:Strike(origin: Vector3, time: number)
	self._origin = origin
	for _, building in self._buildings do
		local count = #building.Sections
		for order, section in building.Sections do
			local middle = section.Home * (section.Middle * building.Scale)
			local distance = (middle - origin).Magnitude
			section.BreakAt = time + 0.12 + distance / Settings.BlastSpeed + self._random:NextNumber(0, 0.12)
			if order <= building.Stay and count >= building.Stay then
				section.Survives = true
				section.BreakAt = nil
			end
		end
	end
	for _, link in self._links do
		link.BreakAt = time + math.min((link.From - origin).Magnitude, (link.To - origin).Magnitude) / Settings.BlastSpeed
	end
end

function ArchitectureController:_spawnChunks(section, building, count: number)
	local limit = Toolkit.Quality.Chunks
	local random = self._random
	local extent = section.Extent * building.Scale
	local size = math.clamp(math.min(extent.X, extent.Y, extent.Z) * 0.17, 1.6, 15)
	for _ = 1, count do
		if #self._chunks >= limit then
			return
		end
		local offset = Vector3.new(random:NextNumber(-0.4, 0.4), random:NextNumber(-0.4, 0.4), random:NextNumber(-0.4, 0.4)) * extent
		local position = section.CFrame * (section.Middle * building.Scale + offset)
		local away = (position - self._origin) * Vector3.new(1, 0.6, 1)
		local piece = Toolkit.Piece(`Chunk{random:NextInteger(1, 3)}`, self._folder)
		piece:SetColor(Settings.Stone)
		table.insert(self._chunks, {
			Piece = piece,
			Position = position,
			Velocity = away.Unit * random:NextNumber(40, 120) + Vector3.new(random:NextNumber(-22, 22), random:NextNumber(20, 85), random:NextNumber(-22, 22)),
			Spin = Vector3.new(random:NextNumber(-3, 3), random:NextNumber(-3, 3), random:NextNumber(-3, 3)),
			Size = size * random:NextNumber(0.5, 1.5),
			Age = 0,
			Life = random:NextNumber(1.5, 2.8),
		})
	end
end

function ArchitectureController:_stepBroken(building, section, time: number)
	local age = time - section.BreakAt
	local middle = section.Middle * building.Scale
	if not section.Broken then
		section.Broken = section.CFrame or section.Home
		local centre = section.Broken * middle
		local away = (centre - self._origin) * Vector3.new(1, 0.25, 1)
		local random = self._random
		section.Push = away.Unit * random:NextNumber(34, 62) + Vector3.yAxis * random:NextNumber(12, 34)
		section.Turn = Vector3.new(random:NextNumber(-0.5, 0.5), random:NextNumber(-0.6, 0.6), random:NextNumber(-0.5, 0.5))
			+ self.Ground:VectorToWorldSpace(Vector3.new(-0.35, 0, 0))
		self:_spawnChunks(section, building, if building.Height > 90 then 5 else 2)
		self.LastBreak = centre
		if self.OnBreak then
			self.OnBreak(centre, section.Extent.Magnitude * building.Scale)
		end
	end
	local fade = Range(age, 0.45, 1.5)
	if fade >= 1 then
		section.Gone = true
		section.Stone.Part.Parent = nil
		if section.Glow then
			section.Glow.Part.Parent = nil
		end
		return
	end
	local start = section.Broken
	local slide = (1 - math.exp(-age * 1.1)) / 1.1
	local pivot = start * middle
	local turned = CFrame.Angles(section.Turn.X * slide, section.Turn.Y * slide, section.Turn.Z * slide)
	local cframe = CFrame.new(pivot + section.Push * slide - Vector3.yAxis * age * age * 9) * turned * start.Rotation * CFrame.new(-middle)
	section.CFrame = cframe
	section.Stone:Place(cframe, building.Scale)
	-- Burns from the inside before it falls to dust
	local heat = math.max(0, 1 - age / 0.7)
	section.Stone:SetColor(Settings.Stone:Lerp(Color3.fromRGB(255, 70, 60), heat * 0.8))
	section.Stone:SetOpacity(math.min(1 - fade, self._opacity))
	if section.Glow then
		section.Glow:Place(cframe, building.Scale)
		section.Glow:SetColor(Palette.White:Lerp(Palette.Blood, Range(age, 0.1, 0.7)))
		section.Glow:SetOpacity(math.min(1 - fade, self._opacity))
	end
end

function ArchitectureController:_stepChunks(dt: number)
	local floor = self.Ground.Y
	for index = #self._chunks, 1, -1 do
		local chunk = self._chunks[index]
		chunk.Age += dt
		if chunk.Age >= chunk.Life then
			chunk.Piece:Release()
			table.remove(self._chunks, index)
			continue
		end
		-- The magic wears off slowly: fragments hang in the air before they fall
		chunk.Velocity = chunk.Velocity * math.exp(-dt * 0.9) - Vector3.yAxis * dt * 34 * math.min(chunk.Age, 1)
		chunk.Position += chunk.Velocity * dt
		if chunk.Position.Y < floor then
			chunk.Position = Vector3.new(chunk.Position.X, floor, chunk.Position.Z)
			chunk.Velocity *= Vector3.new(0.5, -0.25, 0.5)
		end
		local spin = chunk.Spin * chunk.Age
		local fade = Range(chunk.Age, chunk.Life * 0.65, chunk.Life)
		chunk.Piece:Place(CFrame.new(chunk.Position) * CFrame.Angles(spin.X, spin.Y, spin.Z), chunk.Size * (1 - fade * 0.8))
	end
end

--------------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------------

-- 0..1: extra light in windows and runes.
function ArchitectureController:SetPower(power: number)
	self._power = power
end

function ArchitectureController:Step(dt: number, time: number)
	self._gateOpen = Range(time, timeline.GateOpen, timeline.GateOpen + 1.05)
	if time >= timeline.Kingdom + 0.6 then
		self:Connect()
	end
	if self._fadeRate then
		self._opacity = math.max(0, self._opacity - dt * self._fadeRate)
	end
	for _, building in self._buildings do
		self:_stepBuilding(building, time)
	end
	self:_stepLinks(time)
	self:_stepGateLight(time)
	self:_stepChunks(dt)
end

-- Lets everything that still stands fade away within `duration` seconds.
function ArchitectureController:Dissolve(duration: number)
	self._fadeRate = self._fadeRate or 1 / duration
end

function ArchitectureController:Destroy()
	for _, building in self._buildings do
		for _, section in building.Sections do
			for _, piece in { section.Stone, section.Glow } do
				if piece then
					piece.Part.Parent = self._folder -- hidden sections return to the pool as well
					piece:Release()
				end
			end
		end
	end
	for _, chunk in self._chunks do
		chunk.Piece:Release()
	end
	for _, link in self._links do
		link.Line:Release()
	end
	if self._gateLight then
		self._gateLight.Glow:Release()
		for _, ray in self._gateLight.Rays do
			ray.Line:Release()
		end
	end
	table.clear(self._buildings)
	table.clear(self._chunks)
	table.clear(self._links)
end

return ArchitectureController
