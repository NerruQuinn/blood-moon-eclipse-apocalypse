--[[
	VFXController
	Owns the effect modules. A Stage is one cast in the world: it creates the modules, connects
	them to the timeline of the cast, steps them in the right order and cleans everything up.

	  Toolkit, Painters        procedural textures, meshes and particles
	  CrimsonEnergy            around the caster
	  GroundEnergy             seals, cracks and glow on the ground
	  EnergyBurst              the explosion and its children
	  CrimsonPillars           pillars of light
	  BloodCrystals            thorns that break out of the ground
	  AtmosphericParticles     embers, ash and dust

	Next to this folder: BloodMoonController, EclipseController, ShockwaveController,
	ArchitectureController and EnvironmentController.
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)
local Toolkit = require(script.Toolkit)
local ArchitectureController = require(script.Parent.ArchitectureController)
local BloodMoonController = require(script.Parent.BloodMoonController)
local EclipseController = require(script.Parent.EclipseController)
local ShockwaveController = require(script.Parent.ShockwaveController)
local AtmosphericParticles = require(script.AtmosphericParticles)
local BloodCrystals = require(script.BloodCrystals)
local CrimsonEnergy = require(script.CrimsonEnergy)
local CrimsonPillars = require(script.CrimsonPillars)
local EnergyBurst = require(script.EnergyBurst)
local GroundEnergy = require(script.GroundEnergy)

local timeline = Config.Timeline

local VFXController = {}

local SPEAR = 0.16 -- seconds that the spear of the eclipse needs to reach the ground

local container: Folder

function VFXController.GetFolder(): Folder
	if not container or not container.Parent then
		container = Workspace:FindFirstChild("BloodMoonEffects") :: Folder
		if not container then
			container = Instance.new("Folder")
			container.Name = "BloodMoonEffects"
			container.Parent = Workspace
		end
	end
	return container
end

-- Builds all textures and meshes in the background. The attribute "Ready" of the effects folder
-- is true on this client when it is done; casts before that use the fallback solids.
function VFXController.Init()
	local folder = VFXController.GetFolder()
	task.spawn(function()
		Toolkit.Prepare()
		folder:SetAttribute("Ready", true)
	end)
end

-- Applies to casts that start afterwards.
function VFXController.SetQuality(level: string)
	Toolkit.Quality = Config.GetQuality(level)
end

--------------------------------------------------------------------------------
-- Stage
--------------------------------------------------------------------------------

local Stage = {}
Stage.__index = Stage

--[[
	options = {
		Ground       CFrame on the ground under the caster, looking along the cast
		Focus        where the strike will land, as far as it is known
		Seed         the same on every client, so everybody sees the same kingdom
		Timeline     TimelineController of the cast
		Environment  EnvironmentController, or nil if this client does not see the red sky
		Ignore       instances that are not ground
	}
	OnShake(position, strength) is called for every impact.
]]
function VFXController.CreateStage(options)
	local self = setmetatable({}, Stage)
	local folder = Instance.new("Folder")
	folder.Name = "Cast"
	folder.Parent = VFXController.GetFolder()
	self.Folder = folder
	self.Ground = options.Ground
	self.Focus = options.Focus
	self.Timeline = options.Timeline
	self.Environment = options.Environment
	self.Random = Random.new(options.Seed)

	self.Shockwaves = ShockwaveController.new(folder)
	self.Architecture = ArchitectureController.new(options.Ground, folder, options.Seed, options.Ignore)
	self.Energy = CrimsonEnergy.new(self)
	self.GroundEnergy = GroundEnergy.new(self)
	self.Burst = EnergyBurst.new(self, self.Shockwaves)
	self.Pillars = CrimsonPillars.new(self)
	self.Crystals = BloodCrystals.new(self)
	self.Air = AtmosphericParticles.new(self)
	if self.Environment then
		self.Moon = BloodMoonController.new(options.Ground, folder)
		self.Eclipse = EclipseController.new(folder, self.Moon, options.Seed)
		self.Eclipse.OnBolt = function(position)
			self.Environment:Spark(1)
			self:_shake(position, 0.2)
			if self.OnBolt then
				self.OnBolt(position)
			end
		end
	end
	self.Burst.OnBlast = function(position, size)
		self:_shake(position, size / 90)
		if self.OnBlast then
			self.OnBlast(position, size)
		end
	end
	self:_schedule()
	return self
end

function Stage:_shake(position: Vector3, strength: number)
	if self.OnShake then
		self.OnShake(position, strength)
	end
end

function Stage:_schedule()
	local clock = self.Timeline
	local caster = self.Ground.Position
	for _, delay in { 0, 0.45, 0.85 } do
		clock:At(timeline.Awakening + delay, function()
			self.Shockwaves:Pulse(caster, 20 + delay * 26)
		end)
	end
	clock:At(timeline.Catch, function()
		self.Shockwaves:Pulse(caster, 60)
	end)
	clock:At(timeline.Slam, function()
		self.Shockwaves:Slam(caster)
		self.GroundEnergy:Slam()
		self.Energy:Lift()
	end)
	clock:At(timeline.Eclipse, function()
		self.GroundEnergy:Mark(self.Focus)
		if self.Eclipse then
			self.Eclipse:SetTargets(self.Architecture:GetTargets())
		end
		self.Shockwaves:Pulse(caster, 90)
	end)
	clock:At(timeline.Detonation - SPEAR, function()
		self.Burst:Spear(self.Focus, SPEAR)
	end)
	clock:At(timeline.Detonation, function()
		self:_detonate()
	end)
	clock:At(timeline.Apocalypse, function()
		self.Shockwaves:Expand(self.Focus)
	end)
	clock:At(timeline.Return - 0.5, function()
		self.Architecture:Dissolve(timeline.Finish - timeline.Return)
	end)
end

function Stage:_detonate()
	local focus, random = self.Focus, self.Random
	local speed = Config.Architecture.BlastSpeed
	self.Detonated = true
	self.Shockwaves:Detonate(focus)
	self.Burst:Detonate(focus)
	self.GroundEnergy:Detonate(focus)
	self.Crystals:Erupt(focus, 190, timeline.Aftermath - timeline.Detonation - 0.75)
	self.Pillars:Erupt(focus, speed * 0.8)
	self.Air:Detonate(focus)
	self.Architecture:Strike(focus, timeline.Detonation)
	if self.Moon then
		self.Moon:Burst(timeline.Detonation)
	end
	-- Secondary explosions: the high places of the kingdom first, then the ground between them
	local targets = self.Architecture:GetTargets()
	random:Shuffle(targets)
	for index = 1, Toolkit.Quality.Blasts do
		local position = targets[index]
		-- Never beside the camera, which looks at all this from behind the caster
		local behind = position and self.Ground:PointToObjectSpace(position).Z > -30
		if not position or behind or index % 3 == 0 then
			local angle, radius = random:NextNumber(-1.4, 1.4), random:NextNumber(110, 380)
			position = focus + self.Ground:VectorToWorldSpace(Vector3.new(math.sin(angle) * radius, 0, -math.cos(angle) * radius))
				+ Vector3.yAxis * random:NextNumber(10, 130)
		end
		local distance = (position - focus).Magnitude
		self.Burst:Blast(position, random:NextNumber(26, 44) * (0.75 + distance / 460), distance / speed + random:NextNumber(0.05, 0.7))
	end
end

-- The strike lands here. Until the server has decided, the seal may still move.
function Stage:SetFocus(position: Vector3)
	if self.Detonated then
		return
	end
	self.Focus = position
	self.GroundEnergy.Focus = position
end

-- `eye` is the CFrame of the camera, `body` the caster's root, `palm` the energy in their hands.
function Stage:Step(dt: number, eye: CFrame, body: CFrame, palm: Vector3)
	local time = self.Timeline.Time
	local position = eye.Position
	local moon = self.Moon
	if moon then
		local since = time - timeline.Detonation
		moon.Flare = if since < 0
			then 0.5 * Toolkit.Range(time, timeline.Command, timeline.Detonation)
			else math.exp(-since * 1.4)
		moon.Opacity = self.Environment:GetNight()
		moon:Step(dt, time, position, palm)
		self.Eclipse:Step(dt, time)
	end
	self.Architecture:SetPower(Toolkit.Range(time, timeline.Eclipse, timeline.Detonation))
	self.Architecture:Step(dt, time)
	self.Energy:Step(dt, time, position, body, palm)
	self.GroundEnergy:Step(dt, time)
	self.Pillars:Step(dt, time)
	self.Crystals:Step(dt, time)
	self.Burst:Step(dt, position, moon)
	self.Shockwaves:Step(dt, position)
	self.Air:Step(time, position, eye.LookVector)
end

-- The cast was cancelled: everything sinks back into the dark within `duration` seconds.
function Stage:Dissolve(duration: number)
	self.Architecture:Dissolve(duration)
	self.Energy:Stop()
	self.GroundEnergy:Stop(self.Timeline.Time)
	self.Air:Stop()
end

-- Another cast takes over the sky: the moon and its eclipse belong to it.
function Stage:RemoveSky()
	if self.Moon then
		self.Eclipse:Destroy()
		self.Moon:Destroy()
		self.Eclipse, self.Moon, self.Environment = nil, nil, nil
	end
end

function Stage:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	for _, module in {
		self.Shockwaves, self.Architecture, self.Energy, self.GroundEnergy,
		self.Burst, self.Pillars, self.Crystals, self.Air,
	} do
		module:Destroy()
	end
	self:RemoveSky()
	self.Folder:Destroy()
end

return VFXController
