--[[
	Toolkit
	Shared building blocks of every visual module: easing, procedural textures and meshes, pooled
	mesh pieces, flat quads, light lines, particle emitters.

	Textures are painted into EditableImages and meshes are built with EditableMesh, so no asset
	has to be uploaded. If those APIs are unavailable (a published experience needs "Allow Mesh /
	Image APIs"), built-in particle textures and the solids in Assets.FallbackGeometry step in.

	Modules add their own meshes with Toolkit.Register before Toolkit.Prepare runs.
]]

local AssetService = game:GetService("AssetService")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Parent.Config)
local Painters = require(script.Parent.Painters)
local Palette = Config.Palette

local Toolkit = {}

Toolkit.Quality = Config.GetQuality()

local TAU = math.pi * 2
local WHITE = Color3.new(1, 1, 1)

--------------------------------------------------------------------------------
-- Maths
--------------------------------------------------------------------------------

function Toolkit.Ease(alpha: number, style: string?, direction: string?): number
	return TweenService:GetValue(
		math.clamp(alpha, 0, 1),
		(Enum.EasingStyle :: any)[style or "Quad"],
		(Enum.EasingDirection :: any)[direction or "Out"]
	)
end

function Toolkit.Lerp(from: number, to: number, alpha: number): number
	return from + (to - from) * alpha
end

-- 0 before `from`, 1 after `to`, linear in between.
function Toolkit.Range(value: number, from: number, to: number): number
	return math.clamp((value - from) / (to - from), 0, 1)
end

-- Rises to 1 at `peak` (0..1) and falls back to 0.
function Toolkit.Pulse(alpha: number, peak: number): number
	if alpha <= 0 or alpha >= 1 then
		return 0
	end
	return if alpha < peak then alpha / peak else (1 - alpha) / (1 - peak)
end

function Toolkit.Fade(...: number): NumberSequence
	local values = { ... }
	local keypoints = {}
	for index = 1, #values, 2 do
		table.insert(keypoints, NumberSequenceKeypoint.new(values[index], values[index + 1]))
	end
	return NumberSequence.new(keypoints)
end

function Toolkit.Gradient(...: Color3): ColorSequence
	local colors = { ... }
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local keypoints = {}
	for index, color in colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keypoints)
end

--------------------------------------------------------------------------------
-- Textures
--------------------------------------------------------------------------------

local BUILT_IN = {
	Glow = "rbxasset://textures/particles/explosion01_implosion_main.dds",
	Spark = "rbxasset://textures/particles/sparkles_main.dds",
	Ash = "rbxasset://textures/particles/fire_sparks_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Burst = "rbxasset://textures/particles/explosion01_implosion_main.dds",
	Stars = "rbxasset://textures/particles/fire_sparks_main.dds",
	Halo = "rbxasset://textures/particles/explosion01_implosion_main.dds",
	Corona = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	PhaseRing = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	ThornRing = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	RuneRing = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
	Sigil = "rbxasset://textures/particles/forcefield_vortex_main.dds",
	Veins = "rbxasset://textures/particles/forcefield_vortex_main.dds",
	Veil = "rbxasset://textures/particles/smoke_main.dds",
}
local FINE = { PhaseRing = true, ThornRing = true, RuneRing = true, Sigil = true } -- need the seal size
-- What a cast needs first is painted first
local PAINT_ORDER = {
	"Glow", "Spark", "Smoke", "Moon", "Disc", "Halo", "Flow", "Ray", "Bolt", "Core", "Veil", "Ash", "Burst", "Crack", "Veins",
	"Corona", "Stars", "RuneRing", "PhaseRing", "ThornRing", "Sigil",
}

local textures: { [string]: Content } = {}

-- Spreads heavy work over frames so that preparing never causes a visible hitch.
local FRAME_BUDGET = 0.005
local budgetStart = 0
local function breathe()
	if os.clock() - budgetStart > FRAME_BUDGET then
		task.wait()
		budgetStart = os.clock()
	end
end
Toolkit.Breathe = breathe

local function paint(name: string, size: number): Content?
	local painter = Painters[name]
	local pixels = buffer.create(size * size * 4)
	local function byte(value: number?): number
		return math.floor(math.clamp(value or 1, 0, 1) * 255)
	end
	for row = 0, size - 1 do
		local y = (row + 0.5) / size * 2 - 1
		for column = 0, size - 1 do
			local alpha, red, green, blue = painter((column + 0.5) / size * 2 - 1, y)
			local color = if red
				then bit32.bor(byte(red), bit32.lshift(byte(green), 8), bit32.lshift(byte(blue), 16))
				else 0x00FFFFFF
			buffer.writeu32(pixels, (row * size + column) * 4, bit32.bor(color, bit32.lshift(byte(alpha), 24)))
		end
		breathe()
	end
	local dimensions = Vector2.new(size, size)
	local image = AssetService:CreateEditableImage({ Size = dimensions })
	image:WritePixelsBuffer(Vector2.zero, dimensions, pixels)
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(image))
	image:Destroy()
	return if result == Enum.CreateContentResult.Success then content else nil
end

-- Sets the texture of a Beam or ParticleEmitter.
function Toolkit.SetTexture(target: any, name: string)
	local content = textures[name]
	if content then
		target.TextureContent = content
	else
		target.Texture = BUILT_IN[name] or ""
	end
end

function Toolkit.HasTexture(name: string): boolean
	return textures[name] ~= nil
end

--------------------------------------------------------------------------------
-- Meshes
--
-- A shape is a list of points with colour and opacity, and triangles between them. Points are
-- shared where the surface should look round and repeated where it should have an edge.
--------------------------------------------------------------------------------

export type Shape = { Points: { Vector3 }, Colors: { Color3 }, Alphas: { number }, Triangles: { number } }

function Toolkit.NewShape(): Shape
	return { Points = {}, Colors = {}, Alphas = {}, Triangles = {} }
end

function Toolkit.AddPoint(shape: Shape, position: Vector3, color: Color3, alpha: number?): number
	table.insert(shape.Points, position)
	table.insert(shape.Colors, color)
	table.insert(shape.Alphas, alpha or 1)
	return #shape.Points
end

-- Rows of { position, colour, alpha } joined into a surface.
function Toolkit.AddGrid(shape: Shape, rows: { { { any } } })
	local indices = {}
	for rowIndex, row in rows do
		indices[rowIndex] = {}
		for column, item in row do
			indices[rowIndex][column] = Toolkit.AddPoint(shape, item[1], item[2] or WHITE, item[3])
		end
	end
	local triangles = shape.Triangles
	for row = 1, #indices - 1 do
		for column = 1, #indices[row] - 1 do
			local a, b = indices[row][column], indices[row][column + 1]
			local c, d = indices[row + 1][column + 1], indices[row + 1][column]
			for _, index in { a, b, c, a, c, d } do
				table.insert(triangles, index)
			end
		end
	end
end

-- `Tint` stands in for the painted colours that fallback solids do not have.
export type Template = { Part: BasePart, Size: Vector3, Offset: Vector3, Tint: Color3 }
type Recipe = { Build: () -> Shape, Material: Enum.Material, Solid: boolean, Shadow: boolean, Fallback: string?, Tint: Color3? }

local recipes: { [string]: Recipe } = {}
local recipeOrder: { string } = {}
local templates: { [string]: Template } = {}

function Toolkit.IsRegistered(name: string): boolean
	return recipes[name] ~= nil
end

-- `options`: Material (Neon), Solid (true: fully opaque), Shadow, Fallback (name of a solid in
-- Assets.FallbackGeometry), Tint (its colour), Precise (never simplified in the distance).
function Toolkit.Register(name: string, build: () -> Shape, options: { [string]: any }?)
	local settings = options or {}
	recipes[name] = {
		Build = build,
		Material = settings.Material or Enum.Material.Neon,
		Solid = settings.Solid == true,
		Shadow = settings.Shadow == true,
		Fallback = settings.Fallback,
		Tint = settings.Tint,
		Precise = settings.Precise == true,
	}
	table.insert(recipeOrder, name)
end

local function prepareTemplate(part: BasePart, recipe: Recipe)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = recipe.Shadow
	part.Material = recipe.Material
	part.Transparency = if recipe.Solid then 0 else 0.02 -- point opacity needs a part that is not opaque
end

local function boundsOf(shape: Shape): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, position in shape.Points do
		low, high = low:Min(position), high:Max(position)
	end
	return low, high
end

-- Too small to be seen: for a shape without any points and for a missing fallback solid.
local function emptyTemplate(name: string, recipe: Recipe): Template
	local part = Instance.new("Part")
	part.Name = name
	prepareTemplate(part, recipe)
	return { Part = part, Size = Vector3.one * 0.01, Offset = Vector3.zero, Tint = Color3.new() }
end

local function buildTemplate(name: string, recipe: Recipe): Template
	local shape = recipe.Build()
	if #shape.Points == 0 then
		return emptyTemplate(name, recipe)
	end
	local low, high = boundsOf(shape)
	local centre = (low + high) / 2
	local mesh = AssetService:CreateEditableMesh()
	local vertices, colors = {}, {}
	for index, position in shape.Points do
		vertices[index] = mesh:AddVertex(position - centre)
		colors[index] = mesh:AddColor(shape.Colors[index], shape.Alphas[index])
		if index % 64 == 0 then
			breathe()
		end
	end
	local triangles = shape.Triangles
	for index = 1, #triangles, 3 do
		local a, b, c = triangles[index], triangles[index + 1], triangles[index + 2]
		mesh:SetFaceColors(mesh:AddTriangle(vertices[a], vertices[b], vertices[c]), { colors[a], colors[b], colors[c] })
		if index % 96 == 1 then
			breathe()
		end
	end
	local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
	mesh:Destroy()
	assert(result == Enum.CreateContentResult.Success, `mesh content failed: {result}`)
	local part = AssetService:CreateMeshPartAsync(content, {
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = if recipe.Precise then Enum.RenderFidelity.Precise else Enum.RenderFidelity.Automatic,
	})
	part.Name = name
	part.DoubleSided = true
	prepareTemplate(part, recipe)
	return { Part = part, Size = (high - low):Max(Vector3.one * 0.001), Offset = centre, Tint = WHITE }
end

-- A solid stand-in, saved with the place and stretched to the bounds of the real shape.
local function fallbackTemplate(name: string): Template
	local recipe = recipes[name]
	local assets = script.Parent.Parent.Parent:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("FallbackGeometry")
	local source = folder and recipe.Fallback and folder:FindFirstChild(recipe.Fallback)
	if not source then
		return emptyTemplate(name, recipe)
	end
	local part = source:Clone()
	local low, high = boundsOf(recipe.Build())
	part.Name = name
	prepareTemplate(part, recipe)
	part.Color = recipe.Tint or WHITE
	return { Part = part, Size = (high - low):Max(Vector3.one * 0.001), Offset = (low + high) / 2, Tint = part.Color }
end

--------------------------------------------------------------------------------
-- Pieces: pooled instances of a mesh
--------------------------------------------------------------------------------

local pool: { [string]: { any } } = {}
local built: { [string]: boolean } = {} -- meshes that really exist, not their stand-ins
local POOL_LIMIT = 96

local Piece = {}
Piece.__index = Piece

function Toolkit.HasMesh(name: string): boolean
	return built[name] == true
end

function Toolkit.Piece(name: string, parent: Instance, color: Color3?)
	local free = pool[name]
	local self = free and table.remove(free)
	if not self then
		local template = templates[name]
		if not template then
			template = fallbackTemplate(name)
			templates[name] = template
		end
		self = setmetatable({ Name = name, Part = template.Part:Clone(), Template = template }, Piece)
	end
	self.Released = false
	self._scale = nil
	self.Part.Color = color or self.Template.Part.Color
	self.Part.Transparency = self.Template.Part.Transparency
	self.Part.Material = self.Template.Part.Material
	self.Part.CastShadow = self.Template.Part.CastShadow
	self.Part.Parent = parent
	return self
end

-- `scale` is a number or a Vector3 in units of the shape.
function Piece:Place(cframe: CFrame, scale: any)
	local vector = if typeof(scale) == "number" then Vector3.one * scale else scale
	if vector ~= self._scale then
		self._scale = vector
		self.Part.Size = (self.Template.Size * vector):Max(Vector3.one * 0.001)
	end
	self.Part.CFrame = cframe * CFrame.new(self.Template.Offset * vector)
end

function Piece:SetOpacity(opacity: number)
	self.Part.Transparency = 1 - math.clamp(opacity, 0, 0.98)
end

-- Multiplies the painted colours; fallback solids use their own tint.
function Piece:SetColor(color: Color3)
	local tint = self.Template.Tint
	self.Part.Color = Color3.new(color.R * tint.R, color.G * tint.G, color.B * tint.B)
end

function Piece:Release()
	if self.Released then
		return
	end
	self.Released = true
	if not self.Part.Parent then
		return -- destroyed together with its folder: do not reuse it
	end
	self.Part.Parent = nil
	local free = pool[self.Name] or {}
	pool[self.Name] = free
	if #free < POOL_LIMIT then
		table.insert(free, self)
	else
		self.Part:Destroy()
	end
end

--------------------------------------------------------------------------------
-- Shapes that several modules use. Unit sized: radius or height 1.
--------------------------------------------------------------------------------

local cos, sin, abs, noise = math.cos, math.sin, math.abs, math.noise

-- Flat ring. `profile` lists radius and opacity pairs.
local function annulus(segments: number, profile: { { number } }): Shape
	local rows = {}
	for segment = 0, segments do
		local angle = segment / segments * TAU
		local row = {}
		for _, entry in profile do
			table.insert(row, { Vector3.new(cos(angle) * entry[1], 0, sin(angle) * entry[1]), WHITE, entry[2] })
		end
		table.insert(rows, row)
	end
	local shape = Toolkit.NewShape()
	Toolkit.AddGrid(shape, rows)
	return shape
end

Toolkit.Register("Ring", function()
	return annulus(128, { { 0.93, 0 }, { 0.968, 0.22 }, { 0.982, 1 }, { 0.992, 1 }, { 1, 0 } })
end, { Fallback = "Ring" })

Toolkit.Register("Shock", function()
	return annulus(128, { { 0.5, 0 }, { 0.8, 0.06 }, { 0.93, 0.32 }, { 0.978, 1 }, { 1, 0 } })
end, { Fallback = "Ring" })

-- Wave of blood: a wall that thins upwards, breaks into tongues and curls over at the crest.
Toolkit.Register("Tide", function()
	local segments = 144
	local rows = {}
	for _, entry in { { 0, 1, 0.95 }, { 0.08, 0.985, 0.9 }, { 0.3, 0.955, 0.55 }, { 0.6, 0.945, 0.34 }, { 0.85, 0.96, 0.4 }, { 1, 1.0, 0 } } do
		local row = {}
		for segment = 0, segments do
			local angle = segment / segments * TAU
			local x, z = cos(angle), sin(angle)
			local tongue = math.clamp(0.42 + 0.95 * abs(noise(x * 7, z * 7, 0.4)) + 0.6 * noise(x * 23, z * 23, 2.2), 0.2, 1)
			local radius = entry[2] + 0.02 * noise(x * 12, z * 12, entry[1] * 2)
			local color = Palette.White:Lerp(Palette.Scarlet, math.min(entry[1] * 4, 1)):Lerp(Palette.Blood, entry[1] ^ 2 * 0.7)
			table.insert(row, { Vector3.new(x * radius, entry[1] * tongue, z * radius), color, entry[3] })
		end
		table.insert(rows, row)
	end
	local shape = Toolkit.NewShape()
	Toolkit.AddGrid(shape, rows)
	return shape
end, { Fallback = "Ring", Tint = Palette.Scarlet })

local function ball(segments: number, rings: number, build: (Vector3) -> (Vector3, Color3)): Shape
	local rows = {}
	for ring = 0, rings do
		local pitch = ring / rings * math.pi
		local row = {}
		for segment = 0, segments do
			local angle = segment / segments * TAU
			local position, color = build(Vector3.new(cos(angle) * sin(pitch), cos(pitch), sin(angle) * sin(pitch)))
			table.insert(row, { position, color, 1 })
		end
		table.insert(rows, row)
	end
	local shape = Toolkit.NewShape()
	Toolkit.AddGrid(shape, rows)
	return shape
end
Toolkit.Ball = ball

-- Smooth ball. Large built-in balls show their corners in silhouette.
Toolkit.Register("Orb", function()
	return ball(72, 36, function(direction)
		return direction, WHITE
	end)
end, { Solid = true, Fallback = "Ball" })

Toolkit.Register("Shell", function()
	return ball(72, 36, function(direction)
		return direction, WHITE
	end)
end, { Material = Enum.Material.ForceField, Fallback = "Ball" })

-- Billow of the explosion: black skin, blood in the creases, white heat deep inside.
Toolkit.Register("Billow", function()
	local ramp = { Color3.fromRGB(26, 2, 8), Color3.fromRGB(92, 2, 20), Color3.fromRGB(214, 10, 34), Color3.fromRGB(255, 120, 66), Color3.fromRGB(255, 236, 214) }
	return ball(28, 18, function(direction)
		local large = noise(direction.X * 1.8 + 5, direction.Y * 1.8, direction.Z * 1.8)
		local small = noise(direction.X * 4.4, direction.Y * 4.4 + 9, direction.Z * 4.4)
		local lump = abs(large) * 1.5 + abs(small) * 0.65
		local heat = math.clamp(0.66 - 0.42 * direction.Y - 0.95 * lump, 0, 1) * (#ramp - 1)
		local step = math.min(math.floor(heat), #ramp - 2)
		return direction * (0.8 + 0.32 * lump), ramp[step + 1]:Lerp(ramp[step + 2], heat - step)
	end)
end, { Solid = true, Fallback = "Ball", Tint = Color3.fromRGB(120, 6, 22) })

-- Cluster of frozen blood along +Y: dark blades with burning ridges that grow out of a hot root.
Toolkit.Register("Crystal", function()
	local shape = Toolkit.NewShape()
	local rows = { { 0, 0.75 }, { 0.16, 1 }, { 0.6, 0.66 }, { 1, 0 } }
	local function blade(frame: CFrame, length: number, radius: number, sides: number, seed: number)
		local function corner(row: number, side: number): Vector3
			local angle = (side + 0.35 * noise(side % sides * 1.7, seed)) / sides * TAU
			local reach = radius * rows[row][2] * (0.75 + 0.6 * abs(noise(side % sides * 1.9, seed, 3)))
			local cut = if row == 3 then 0.3 * noise(side % sides * 2.3, seed, 7) else 0 -- no straight shoulders
			return frame * Vector3.new(cos(angle) * reach, (rows[row][1] + cut) * length, sin(angle) * reach)
		end
		for side = 0, sides - 1 do
			local tone = 0.35 + 0.65 * abs(noise(side * 2.1, seed, 8))
			local columns = {}
			for _, cell in { { 0, true }, { 0.09, false }, { 0.91, false }, { 1, true } } do
				local column = {}
				for row = 1, #rows do
					local height = rows[row][1]
					local face = Color3.fromRGB(30, 0, 8):Lerp(Color3.fromRGB(176, 0, 34), tone * (1 - height * 0.55))
					local ridge = Palette.Scarlet:Lerp(Palette.Orange, height)
					local root = Palette.Orange:Lerp(Palette.White, 0.4)
					local color = (if cell[2] then ridge else face):Lerp(root, math.clamp(1 - height * 7, 0, 1))
					column[row] = Toolkit.AddPoint(shape, corner(row, side):Lerp(corner(row, side + 1), cell[1]), color)
				end
				table.insert(columns, column)
			end
			for index = 1, 3 do
				local left, right = columns[index], columns[index + 1]
				for row = 1, #rows - 1 do
					for _, point in { left[row], right[row], right[row + 1], left[row], right[row + 1], left[row + 1] } do
						table.insert(shape.Triangles, point)
					end
				end
			end
		end
	end
	blade(CFrame.Angles(0.04, 0, 0.05), 1, 0.62, 5, 1.3)
	blade(CFrame.new(0.5, 0, 0.2) * CFrame.Angles(0.02, 0.6, -0.055), 0.62, 0.46, 4, 4.1)
	blade(CFrame.new(-0.55, 0, 0.1) * CFrame.Angles(-0.02, 2, 0.075), 0.48, 0.42, 4, 6.7)
	blade(CFrame.new(0.05, 0, -0.6) * CFrame.Angles(-0.06, 4, 0), 0.36, 0.4, 4, 9.2)
	return shape
end, { Solid = true, Fallback = "Spire", Tint = Color3.fromRGB(150, 0, 28) })

-- Broken stone, lit by the moon like the kingdom it comes from.
for variant = 1, 3 do
	Toolkit.Register(`Chunk{variant}`, function()
		local shape = Toolkit.NewShape()
		local source = ball(7, 5, function(direction)
			local rough = 0.72 + 0.62 * noise(direction.X * 1.5 + variant * 7, direction.Y * 1.5, direction.Z * 1.5)
			return direction * Vector3.new(1, 0.72 + 0.2 * variant, 0.8) * rough, WHITE
		end)
		for index = 1, #source.Triangles do -- repeated points: hard edges
			local tone = 0.75 + 0.35 * noise(math.floor((index - 1) / 6) * 0.7, variant)
			table.insert(shape.Triangles, Toolkit.AddPoint(shape, source.Points[source.Triangles[index]], Color3.new(tone, tone, tone)))
		end
		return shape
	end, { Solid = true, Material = Enum.Material.Slate, Fallback = "Rock", Shadow = true })
end

--------------------------------------------------------------------------------
-- Instances
--------------------------------------------------------------------------------

-- Invisible anchored part that carries attachments, emitters, beams and lights.
function Toolkit.Anchor(parent: Instance, cframe: CFrame, name: string?): Part
	local part = Instance.new("Part")
	part.Name = name or "Anchor"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.CFrame = cframe
	part.Parent = parent
	return part
end

function Toolkit.Attachment(parent: Instance, cframe: CFrame?): Attachment
	local attachment = Instance.new("Attachment")
	attachment.CFrame = cframe or CFrame.identity
	attachment.Parent = parent
	return attachment
end

function Toolkit.Light(parent: Instance, color: Color3, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 0
	light.Shadows = false
	light.Parent = parent
	return light
end

local EMITTER_DEFAULTS = {
	Rate = 0,
	LightEmission = 1,
	LightInfluence = 0,
	Brightness = 2,
	Speed = NumberRange.new(0),
	SpreadAngle = Vector2.new(180, 180),
	Rotation = NumberRange.new(0, 360),
}

-- Creates a particle emitter. `Texture` is a painter name; `Rate` is scaled by quality.
function Toolkit.Emitter(parent: Instance, properties: { [string]: any }): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	for name, value in EMITTER_DEFAULTS do
		(emitter :: any)[name] = value
	end
	for name, value in properties do
		if name == "Texture" then
			Toolkit.SetTexture(emitter, value)
		elseif name == "Rate" then
			emitter.Rate = value * Toolkit.Quality.Particles
		elseif name == "Brightness" then
			emitter.Brightness = value * Config.Glow
		else
			(emitter :: any)[name] = value
		end
	end
	emitter.Parent = parent
	return emitter
end

function Toolkit.Emit(emitter: ParticleEmitter, count: number)
	emitter:Emit(math.max(1, math.floor(count * Toolkit.Quality.Particles + 0.5)))
end

--------------------------------------------------------------------------------
-- Quad: a flat textured square made from a Beam. Additive unless `solid`.
--------------------------------------------------------------------------------

local Quad = {}
Quad.__index = Quad

local FLAT = CFrame.Angles(math.pi / 2, 0, 0)

function Toolkit.Quad(parent: Instance, texture: string, color: ColorSequence, brightness: number, solid: boolean?)
	local anchor = Toolkit.Anchor(parent, CFrame.identity, "Quad")
	local beam = Instance.new("Beam")
	beam.FaceCamera = false
	beam.Segments = 1
	beam.LightEmission = if solid then 0 else 1
	beam.LightInfluence = 0
	beam.Brightness = if solid then brightness else brightness * Config.Glow
	beam.Color = color
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureLength = 1
	beam.TextureSpeed = 0
	beam.Attachment0 = Toolkit.Attachment(anchor, FLAT)
	beam.Attachment1 = Toolkit.Attachment(anchor, FLAT)
	Toolkit.SetTexture(beam, texture)
	beam.Parent = anchor
	return setmetatable({ Anchor = anchor, Beam = beam }, Quad)
end

-- `radius` is half of the side length. The quad lies in the XZ plane of `cframe`.
function Quad:Place(cframe: CFrame, radius: number)
	self.Anchor.CFrame = cframe
	if radius ~= self._radius then
		self._radius = radius
		self.Beam.Width0 = radius * 2
		self.Beam.Width1 = radius * 2
		self.Beam.Attachment0.CFrame = CFrame.new(-radius, 0, 0) * FLAT
		self.Beam.Attachment1.CFrame = CFrame.new(radius, 0, 0) * FLAT
	end
end

function Quad:SetOpacity(opacity: number)
	opacity = math.clamp(opacity, 0, 1)
	if opacity ~= self._opacity then
		self._opacity = opacity
		self.Beam.Enabled = opacity > 0.003
		self.Beam.Transparency = NumberSequence.new(1 - opacity)
	end
end

-- Places the quad upright so that it faces `eye`.
function Quad:Face(position: Vector3, eye: Vector3, radius: number, roll: number?)
	self:Place(CFrame.lookAt(position, eye) * CFrame.Angles(math.pi / 2, roll or 0, 0), radius)
end

function Quad:Release()
	self.Anchor:Destroy()
end

--------------------------------------------------------------------------------
-- Strip: a flat textured rectangle on the ground
--------------------------------------------------------------------------------

local Strip = {}
Strip.__index = Strip

function Toolkit.Strip(parent: Instance, texture: string, color: ColorSequence, brightness: number)
	local quad = Toolkit.Quad(parent, texture, color, brightness)
	return setmetatable({ Anchor = quad.Anchor, Beam = quad.Beam }, Strip)
end

-- Starts at `cframe` and runs `length` studs along its look vector, lying in its XZ plane.
function Strip:Place(cframe: CFrame, length: number, width: number)
	self.Anchor.CFrame = cframe
	self.Beam.Width0, self.Beam.Width1 = width, width
	local turn = CFrame.Angles(0, math.pi / 2, 0) * FLAT
	self.Beam.Attachment0.CFrame = turn
	self.Beam.Attachment1.CFrame = CFrame.new(0, 0, -length) * turn
end

Strip.SetOpacity = Quad.SetOpacity
Strip.Release = Quad.Release

--------------------------------------------------------------------------------
-- Trail: a ribbon behind a moving part. Trails ignore generated textures, so they use the soft
-- built-in glow; stretched over the trail it fades both edges and both ends.
--------------------------------------------------------------------------------

function Toolkit.Trail(part: BasePart, width: number, properties: { [string]: any }): Trail
	local trail = Instance.new("Trail")
	trail.Texture = BUILT_IN.Glow
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.MinLength = 0.05
	trail.TextureMode = Enum.TextureMode.Stretch
	for name, value in properties do
		(trail :: any)[name] = if name == "Brightness" then value * Config.Glow else value
	end
	trail.Attachment0 = Toolkit.Attachment(part, CFrame.new(0, width / 2, 0))
	trail.Attachment1 = Toolkit.Attachment(part, CFrame.new(0, -width / 2, 0))
	trail.Parent = part
	return trail
end

--------------------------------------------------------------------------------
-- Line: a strip of light between two points in the world
--------------------------------------------------------------------------------

local Line = {}
Line.__index = Line

local LINE_DEFAULTS = {
	LightEmission = 1,
	LightInfluence = 0,
	FaceCamera = true,
	Segments = 1,
	TextureMode = Enum.TextureMode.Stretch,
	TextureLength = 1,
	TextureSpeed = 0,
}

-- `properties` go to the Beam. `Fade` = { opacity at start, middle, end } (default 0, 1, 0).
function Toolkit.Line(parent: Instance, texture: string, color: ColorSequence, properties: { [string]: any }?)
	local anchor = Toolkit.Anchor(parent, CFrame.identity, "Line")
	local beam = Instance.new("Beam")
	for name, value in LINE_DEFAULTS do
		(beam :: any)[name] = value
	end
	local fade = { 0, 1, 0 }
	beam.Brightness = 2 * Config.Glow
	for name, value in properties or {} do
		if name == "Fade" then
			fade = value
		elseif name == "Brightness" then
			beam.Brightness = value * Config.Glow
		else
			(beam :: any)[name] = value
		end
	end
	beam.Color = color
	beam.Attachment0 = Toolkit.Attachment(anchor)
	beam.Attachment1 = Toolkit.Attachment(anchor)
	Toolkit.SetTexture(beam, texture)
	beam.Parent = anchor
	-- Without its painted texture a strip has hard edges, so it is drawn as a thin one
	local slim = if textures[texture] or BUILT_IN[texture] then 1 else 0.22
	return setmetatable({ Anchor = anchor, Beam = beam, Fade = fade, Slim = slim }, Line)
end

-- `bend` moves the middle of the strip away from the straight line, as a vector in studs.
function Line:Place(from: Vector3, to: Vector3, width0: number, width1: number?, bend: Vector3?)
	local beam = self.Beam
	self.Anchor.CFrame = CFrame.new(from)
	local way = to - from
	if bend then
		-- A cubic curve whose control points sit a third of the way along, pushed by the bend
		local first, last = way / 3 + bend, way / 3 - bend
		beam.Attachment0.CFrame = CFrame.fromMatrix(Vector3.zero, first.Unit, first.Unit:Cross(Vector3.new(0.13, 0.97, 0.21)).Unit)
		beam.Attachment1.CFrame = CFrame.fromMatrix(way, last.Unit, last.Unit:Cross(Vector3.new(0.13, 0.97, 0.21)).Unit)
		beam.CurveSize0 = first.Magnitude
		beam.CurveSize1 = last.Magnitude
	else
		beam.Attachment0.CFrame = CFrame.identity
		beam.Attachment1.CFrame = CFrame.new(way)
	end
	beam.Width0 = width0 * self.Slim
	beam.Width1 = (width1 or width0) * self.Slim
end

function Line:SetOpacity(opacity: number)
	opacity = math.clamp(opacity, 0, 1)
	if opacity ~= self._opacity then
		self._opacity = opacity
		self.Beam.Enabled = opacity > 0.003
		local fade = self.Fade
		self.Beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - fade[1] * opacity),
			NumberSequenceKeypoint.new(0.18, 1 - (fade[1] * 0.35 + fade[2] * 0.65) * opacity),
			NumberSequenceKeypoint.new(0.5, 1 - fade[2] * opacity),
			NumberSequenceKeypoint.new(0.82, 1 - (fade[3] * 0.35 + fade[2] * 0.65) * opacity),
			NumberSequenceKeypoint.new(1, 1 - fade[3] * opacity),
		})
	end
end

function Line:Release()
	self.Anchor:Destroy()
end

--------------------------------------------------------------------------------
-- Preparation
--------------------------------------------------------------------------------

local preparing = false
Toolkit.Ready = false -- true once every mesh and texture exists

local function buildMeshes()
	for _, name in recipeOrder do
		local ok, result = pcall(buildTemplate, name, recipes[name])
		if ok then
			templates[name] = result
			built[name] = true
			pool[name] = nil -- drop stand-ins that an early cast may have left
		else
			warn(`[BloodMoon] Procedural meshes are unavailable, using the fallback geometry. {result}`)
			break
		end
	end
end

-- Builds every mesh and paints every texture once. Yields; call it early from a task.
function Toolkit.Prepare()
	if preparing then
		return
	end
	preparing = true
	budgetStart = os.clock()
	buildMeshes()
	local quality = Toolkit.Quality
	for _, name in PAINT_ORDER do
		local size = if name == "Moon" then quality.MoonSize elseif FINE[name] then quality.SealSize else quality.TextureSize
		if name == "Veins" or name == "Corona" or name == "Halo" then
			size = math.min(size * 2, quality.SealSize)
		end
		local ok, result = pcall(paint, name, size)
		if ok and result then
			textures[name] = result
		else
			warn(`[BloodMoon] Procedural textures are unavailable, using built-in textures. {result}`)
			break
		end
	end
	Toolkit.Ready = true
end

return Toolkit
