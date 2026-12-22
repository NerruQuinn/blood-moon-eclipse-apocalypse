--[[
	Config
	Every number a designer may want to change: input, cooldown, damage, the timeline of the
	whole ability, camera options, sky, architecture and quality levels.
	Times are in seconds from the start of the cast. Distances are in studs.
]]

local Workspace = game:GetService("Workspace")

local Config = {}

Config.Input = {
	Keyboard = Enum.KeyCode.R,
	Gamepad = Enum.KeyCode.ButtonY,
}

Config.Ability = {
	Cooldown = 25,
	InterruptCooldown = 6, -- after a cast that was stopped before the strike
	MinRequestInterval = 0.15, -- requests from one player that come faster are dropped
	RequireGrounded = true,
}

-- Damage is calculated on the server only, at the moment of the detonation.
Config.Damage = {
	Radius = 95,
	Min = 12, -- at the edge of the radius
	Max = 60, -- at the centre
	FriendlyFire = true, -- false: players on the same Team are spared
	NpcKnockback = 85,
}

-- The strike lands on the living character closest to the caster's line of sight.
Config.Strike = {
	DefaultDistance = 72, -- without a target
	MinDistance = 34, -- keeps the blast out of the caster's lap
	MaxDistance = 150,
	AimAngle = 45, -- degrees to either side
}

--------------------------------------------------------------------------------
-- Timeline
--------------------------------------------------------------------------------

-- Speed of the whole ability. 1 is the full cinematic (14.6 s). 1.45 squeezes it into 10 s.
Config.TimelineSpeed = 1

Config.Timeline = {
	-- Phase 01, The Red Omen
	Omen = 0,
	MoonRise = 0.55, -- the dark disc catches fire
	-- Phase 02, Crimson Awakening. Kingdom: First Awakening
	Awakening = 2.2,
	Drop = 2.3, -- the moon sheds one drop
	Catch = 2.95,
	Slam = 3.5, -- the palm hits the ground, the runes ignite
	-- Kingdom Rising
	Kingdom = 3.95, -- shot: the first tower
	Ascent = 4.8, -- shot: up along the cathedral
	-- Celestial Revelation
	Revelation = 5.6, -- shot: panorama
	GateOpen = 5.95,
	-- Phase 03, Eclipse Formation. Kingdom: Lunar Descent
	Descent = 6.85, -- shot: silhouette in front of the moon
	Eclipse = 7.6, -- shot: whip up into the rings
	Command = 8.85, -- shot: the caster pulls the sky down
	Lock = 8.95, -- the server fixes the place of the strike
	-- Phase 04, Divine Detonation
	Detonation = 9.5,
	-- Phase 05, Apocalyptic Expansion. Kingdom: Apocalyptic Collapse
	Apocalypse = 10.75,
	-- Phase 06, The Aftermath
	Aftermath = 12.45,
	Return = 13.9,
	Finish = 14.6,

	ConfirmTimeout = 1, -- longest wait for the server's strike position
	MarkerGrace = 0.6, -- longest wait for a marker of an uploaded animation
}

--------------------------------------------------------------------------------
-- Presentation
--------------------------------------------------------------------------------

Config.Camera = {
	Enabled = true, -- false: the caster keeps the normal camera
	Letterbox = true,
	ShakeScale = 1,
	ImpactFrame = true, -- the inverted picture at the detonation
}

Config.Sound = {
	Enabled = true,
	Volume = 1,
}

Config.Sky = {
	-- Players within this distance of the caster also see the red sky and the moon light.
	-- Their camera is never touched. 0 shows the sky to the caster only.
	SharedRadius = 400,
	EffectRadius = 1200, -- players further away see nothing of the cast
}

-- Angles are in degrees as seen from the camera, so the moon looks endlessly far and huge.
Config.Moon = {
	Azimuth = 0, -- 0: straight ahead of the caster, positive: to the right
	Elevation = { Reveal = 37, Kingdom = 29, Eclipse = 27, Aftermath = 29 },
	Radius = { Reveal = 15.5, Kingdom = 19, Eclipse = 27, Aftermath = 21 },
	Light = 34, -- elevation of the light that falls from the moon
}

-- Where the kingdom stands is listed in ArchitectureController/Layout.
Config.Architecture = {
	Scale = 1,
	RiseTime = 1.25, -- seconds that one structure needs to come out of the ground
	Stone = Color3.fromRGB(166, 104, 116),
	FloatHeight = 2.2, -- how far floating structures drift up and down
	BlastSpeed = 330, -- studs per second of the wave that breaks the kingdom
}

-- Overall strength of additive light. Lower it if a bright map washes the effects out.
Config.Glow = 0.45

Config.Palette = {
	Blood = Color3.fromRGB(176, 0, 32), -- #B00020
	Deep = Color3.fromRGB(92, 0, 21), -- #5C0015
	Scarlet = Color3.fromRGB(255, 24, 56), -- #FF1838
	Dark = Color3.fromRGB(38, 0, 10), -- #26000A
	Orange = Color3.fromRGB(255, 98, 56), -- #FF6238
	White = Color3.fromRGB(255, 240, 234), -- #FFF0EA
	Black = Color3.fromRGB(8, 0, 3),
}

--------------------------------------------------------------------------------
-- Quality
--------------------------------------------------------------------------------

-- LOW, MEDIUM, HIGH or ULTRA. ULTRA is the complete cinematic experience.
Config.QualityLevel = "ULTRA"
Config.QualityOrder = { "LOW", "MEDIUM", "HIGH", "ULTRA" }

Config.Quality = {
	LOW = {
		Particles = 0.35, TextureSize = 128, SealSize = 256, MoonSize = 320,
		Architecture = 1, Chunks = 14, Crystals = 16, Pillars = 5, Blasts = 5, Billows = 12, Fissures = 7,
		Veils = 2, Shafts = 2, Rays = 6, Bolts = 1, Lights = 1, Shadows = false, DepthOfField = false, MotionBlur = false,
	},
	MEDIUM = {
		Particles = 0.6, TextureSize = 192, SealSize = 384, MoonSize = 448,
		Architecture = 2, Chunks = 30, Crystals = 34, Pillars = 8, Blasts = 8, Billows = 22, Fissures = 10,
		Veils = 4, Shafts = 4, Rays = 10, Bolts = 2, Lights = 2, Shadows = true, DepthOfField = false, MotionBlur = false,
	},
	HIGH = {
		Particles = 0.85, TextureSize = 256, SealSize = 512, MoonSize = 640,
		Architecture = 3, Chunks = 56, Crystals = 56, Pillars = 11, Blasts = 12, Billows = 32, Fissures = 14,
		Veils = 6, Shafts = 6, Rays = 14, Bolts = 3, Lights = 3, Shadows = true, DepthOfField = true, MotionBlur = true,
	},
	ULTRA = {
		Particles = 1, TextureSize = 256, SealSize = 768, MoonSize = 768,
		Architecture = 3, Chunks = 84, Crystals = 78, Pillars = 14, Blasts = 16, Billows = 44, Fissures = 18,
		Veils = 8, Shafts = 8, Rays = 18, Bolts = 4, Lights = 4, Shadows = true, DepthOfField = true, MotionBlur = true,
	},
}

--------------------------------------------------------------------------------
-- Test mode: the attribute "BloodMoonTestMode" on Workspace. Remove it before release.
--------------------------------------------------------------------------------

Config.TestMode = {
	InterruptKey = Enum.KeyCode.X,
	QualityKey = Enum.KeyCode.P,
	Cooldown = 1.5,
	Dummies = 5,
	DummyDistance = 62,
}

function Config.IsTestMode(): boolean
	return Workspace:GetAttribute("BloodMoonTestMode") == true
end

function Config.GetCooldown(): number
	return if Config.IsTestMode() then Config.TestMode.Cooldown else Config.Ability.Cooldown
end

function Config.GetQuality(level: string?)
	return Config.Quality[level or Config.QualityLevel]
end

-- Real seconds after which the entry `name` of the timeline happens.
function Config.TimeOf(name: string): number
	return Config.Timeline[name] / Config.TimelineSpeed
end

return Config
