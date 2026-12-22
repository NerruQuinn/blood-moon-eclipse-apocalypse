--[[
	AnimationController
	Plays the stages Omen, Offering, Raise, Eclipse, Judgement and Recovery on a character.

	If an Animation in BloodMoonSystem.Assets.Animations.<RigType> has a working AnimationId, the
	caster's client plays it through the Animator (Roblox replicates it to everyone) and the
	markers Catch, Slam and Detonate come from the asset.

	If the AnimationId is empty or fails to load, the same motion is generated here by writing
	joint transforms, on every client that shows the cast. Markers then come from the timeline.
	Works with R6 (Motor6D) and R15 (AnimationConstraint or Motor6D).
]]

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local Config = require(script.Parent.Config)

local AnimationController = {}
AnimationController.__index = AnimationController

local STAGES = { "Omen", "Offering", "Raise", "Eclipse", "Judgement", "Recovery" }
AnimationController.Stages = STAGES
local BLEND_IN = 0.35

--------------------------------------------------------------------------------
-- Motion data
--
-- A pose lists joint = { x, y, z, px, py, pz }: rotation in degrees in the space of the parent
-- limb, then an optional offset in studs. +X swings an arm or leg forward (and leans the torso
-- back), +Y turns left, +Z tilts right. Missing joints are at rest.
--
-- A key is { time, pose, hit }. The motion flows through the keys on a smooth curve without
-- stopping at any of them; a "hit" key is struck at full speed instead. Every joint then follows
-- that curve on a spring, and joints further from the hips react later. Together this gives the
-- anticipation, overlap and follow-through that keep the body from looking stiff.
--------------------------------------------------------------------------------

local timeline = Config.Timeline
local LENGTH = {
	Omen = timeline.Awakening,
	Offering = timeline.Kingdom - timeline.Awakening,
	Raise = timeline.Descent - timeline.Kingdom,
	Eclipse = timeline.Command - timeline.Descent,
	Judgement = timeline.Return - timeline.Command,
	Recovery = timeline.Finish - timeline.Return,
}
local CATCH = timeline.Catch - timeline.Awakening
local SLAM = timeline.Slam - timeline.Awakening
local STRIKE = timeline.Detonation - timeline.Command
local CALM = timeline.Aftermath - timeline.Command

local R15_KEYS = {
	-- Feels it before seeing it: the head sinks, then the gaze follows the rising moon
	Omen = {
		{ 0.5, {
			Root = { -2, 0, 0, 0, -0.08, 0 }, Waist = { -9, 0, 0 }, Neck = { -24, 0, 0 },
			RightShoulder = { -8, 0, 12 }, RightElbow = { 14, 0, 0 }, RightWrist = { -8, 0, 0 },
			LeftShoulder = { -8, 0, -12 }, LeftElbow = { 14, 0, 0 }, LeftWrist = { -8, 0, 0 },
			LeftHip = { 6, 0, -7 }, LeftKnee = { -10, 0, 0 }, LeftAnkle = { 4, 0, 5 },
			RightHip = { -4, 0, 7 }, RightKnee = { -8, 0, 0 }, RightAnkle = { 10, 0, -5 },
		} },
		{ 1.25, {
			Root = { 1, 3, 0, 0, -0.02, 0 }, Waist = { 3, 4, 0 }, Neck = { 8, -4, 0 },
			RightShoulder = { 4, 0, 24 }, RightElbow = { 20, 0, 0 }, RightWrist = { -14, 0, 0 },
			LeftShoulder = { 4, 0, -24 }, LeftElbow = { 20, 0, 0 }, LeftWrist = { -14, 0, 0 },
			LeftHip = { 7, 0, -7 }, LeftKnee = { -8, 0, 0 }, LeftAnkle = { 2, 0, 5 },
			RightHip = { -6, 0, 7 }, RightKnee = { -4, 0, 0 }, RightAnkle = { 9, 0, -5 },
		} },
		{ LENGTH.Omen, {
			Root = { 5, -4, 0, 0, 0.02, 0 }, Waist = { 11, -5, 0 }, Neck = { 26, 4, 0 },
			RightShoulder = { 16, 0, 44 }, RightElbow = { 28, 0, 0 }, RightWrist = { -24, 0, 0 },
			LeftShoulder = { 16, 0, -44 }, LeftElbow = { 28, 0, 0 }, LeftWrist = { -24, 0, 0 },
			LeftHip = { 8, 0, -7 }, LeftKnee = { -6, 0, 0 }, LeftAnkle = { -4, 0, 5 },
			RightHip = { -10, 0, 7 }, RightKnee = { -2, 0, 0 }, RightAnkle = { 6, 0, -5 },
		} },
	},
	-- Reaches for the drop, crushes it, and drives it into the ground
	Offering = {
		{ 0.3, {
			Root = { -7, -22, 0, 0, -0.4, 0 }, Waist = { -14, -18, 4 }, Neck = { 26, 24, 0 },
			RightShoulder = { 24, 0, -10 }, RightElbow = { 62, 0, 0 }, RightWrist = { 10, 0, 0 },
			LeftShoulder = { -34, 0, -32 }, LeftElbow = { 30, 0, 0 }, LeftWrist = { -14, 0, 0 },
			LeftHip = { 34, 0, -8 }, LeftKnee = { -48, 0, 0 }, LeftAnkle = { 14, 0, 6 },
			RightHip = { 4, 0, 10 }, RightKnee = { -44, 0, 0 }, RightAnkle = { 34, 0, -8 },
		} },
		{ CATCH, {
			Root = { 6, 16, -3, 0, 0.14, 0 }, Waist = { 14, 14, -4 }, Neck = { 30, -16, 0 },
			RightShoulder = { 176, 0, 4 }, RightElbow = { 6, 0, 0 }, RightWrist = { 40, 0, 0 },
			LeftShoulder = { -20, 0, -56 }, LeftElbow = { 24, 0, 0 }, LeftWrist = { -20, 0, 0 },
			LeftHip = { 16, 0, -7 }, LeftKnee = { -14, 0, 0 }, LeftAnkle = { -18, 0, 5 },
			RightHip = { -14, 0, 7 }, RightKnee = { -4, 0, 0 }, RightAnkle = { -16, 0, -5 },
		} },
		-- The weight of it bends the arm
		{ CATCH + 0.16, {
			Root = { -2, 12, 0, 0, -0.42, 0 }, Waist = { -4, 10, 0 }, Neck = { 34, -12, 0 },
			RightShoulder = { 158, 0, 14 }, RightElbow = { 66, 0, 0 }, RightWrist = { 46, 0, 0 },
			LeftShoulder = { 20, 0, -62 }, LeftElbow = { 36, 0, 0 }, LeftWrist = { 10, 0, 0 },
			LeftHip = { 36, 0, -8 }, LeftKnee = { -54, 0, 0 }, LeftAnkle = { 18, 0, 6 },
			RightHip = { 4, 0, 9 }, RightKnee = { -46, 0, 0 }, RightAnkle = { 36, 0, -7 },
		}, true },
		{ SLAM - 0.17, {
			Root = { 10, -36, 5, 0, 0.7, 0.1 }, Waist = { 24, -28, 6 }, Neck = { -8, 42, 0 },
			RightShoulder = { 206, 0, 20 }, RightElbow = { 72, 0, 0 }, RightWrist = { 20, 0, 0 },
			LeftShoulder = { 88, 0, -22 }, LeftElbow = { 12, 0, 0 }, LeftWrist = { 0, 0, 0 },
			LeftHip = { 52, 0, -6 }, LeftKnee = { -76, 0, 0 }, LeftAnkle = { -20, 0, 0 },
			RightHip = { -10, 0, 8 }, RightKnee = { -50, 0, 0 }, RightAnkle = { -30, 0, 0 },
		} },
		{ SLAM, {
			Root = { -20, 22, 0, 0, -1.55, -0.6 }, Waist = { -42, 18, 0 }, Neck = { 18, -14, 0 },
			RightShoulder = { 66, 0, 6 }, RightElbow = { 2, 0, 0 }, RightWrist = { 52, 0, 0 },
			LeftShoulder = { -58, 0, -44 }, LeftElbow = { 20, 0, 0 }, LeftWrist = { -20, 0, 0 },
			LeftHip = { 112, 0, -12 }, LeftKnee = { -106, 0, 0 }, LeftAnkle = { 14, 0, 6 },
			RightHip = { 16, 0, 12 }, RightKnee = { -98, 0, 0 }, RightAnkle = { -44, 0, 0 },
		}, true },
		{ LENGTH.Offering, {
			Root = { -16, 16, 0, 0, -1.46, -0.5 }, Waist = { -36, 14, 0 }, Neck = { 40, -14, 0 },
			RightShoulder = { 60, 0, 8 }, RightElbow = { 8, 0, 0 }, RightWrist = { 48, 0, 0 },
			LeftShoulder = { -46, 0, -40 }, LeftElbow = { 30, 0, 0 }, LeftWrist = { -14, 0, 0 },
			LeftHip = { 108, 0, -12 }, LeftKnee = { -104, 0, 0 }, LeftAnkle = { 12, 0, 6 },
			RightHip = { 12, 0, 12 }, RightKnee = { -98, 0, 0 }, RightAnkle = { -44, 0, 0 },
		} },
	},
	-- Pulls the kingdom out of the earth with both arms, against its weight
	Raise = {
		{ 0.5, {
			Root = { -14, 4, 0, 0, -1.3, -0.3 }, Waist = { -34, 4, 0 }, Neck = { 30, 0, 0 },
			RightShoulder = { 48, 0, 26 }, RightElbow = { 20, 0, 0 }, RightWrist = { 44, 0, 0 },
			LeftShoulder = { 48, 0, -26 }, LeftElbow = { 20, 0, 0 }, LeftWrist = { 44, 0, 0 },
			LeftHip = { 100, 0, -14 }, LeftKnee = { -100, 0, 0 }, LeftAnkle = { 14, 0, 6 },
			RightHip = { 14, 0, 14 }, RightKnee = { -92, 0, 0 }, RightAnkle = { -40, 0, 0 },
		} },
		{ 1.15, {
			Root = { -5, -4, 0, 0, -0.72, 0 }, Waist = { -14, -4, 0 }, Neck = { 26, 4, 0 },
			RightShoulder = { 62, 0, 36 }, RightElbow = { 52, 0, 0 }, RightWrist = { 30, 0, 0 },
			LeftShoulder = { 62, 0, -36 }, LeftElbow = { 52, 0, 0 }, LeftWrist = { 30, 0, 0 },
			LeftHip = { 52, 0, -14 }, LeftKnee = { -74, 0, 0 }, LeftAnkle = { 26, 0, 10 },
			RightHip = { 14, 0, 14 }, RightKnee = { -66, 0, 0 }, RightAnkle = { 44, 0, -10 },
		} },
		{ 1.8, {
			Root = { 3, 6, 0, 0, 0.1, 0 }, Waist = { 6, 6, 0 }, Neck = { 22, -4, 0 },
			RightShoulder = { 108, 0, 48 }, RightElbow = { 34, 0, 0 }, RightWrist = { 34, 0, 0 },
			LeftShoulder = { 108, 0, -48 }, LeftElbow = { 34, 0, 0 }, LeftWrist = { 34, 0, 0 },
			LeftHip = { 16, 0, -10 }, LeftKnee = { -22, 0, 0 }, LeftAnkle = { -6, 0, 6 },
			RightHip = { -6, 0, 10 }, RightKnee = { -14, 0, 0 }, RightAnkle = { -8, 0, -6 },
		} },
		-- The ground lets go of them as well
		{ LENGTH.Raise, {
			Root = { 8, -5, 0, 0, 1.6, 0 }, Waist = { 14, -4, 0 }, Neck = { 26, 4, 0 },
			RightShoulder = { 148, 0, 46 }, RightElbow = { 18, 0, 0 }, RightWrist = { 40, 0, 0 },
			LeftShoulder = { 148, 0, -46 }, LeftElbow = { 18, 0, 0 }, LeftWrist = { 40, 0, 0 },
			LeftHip = { 26, 0, -6 }, LeftKnee = { -48, 0, 0 }, LeftAnkle = { -30, 0, 0 },
			RightHip = { -10, 0, 6 }, RightKnee = { -20, 0, 0 }, RightAnkle = { -36, 0, 0 },
		} },
	},
	-- Hangs in front of the moon with open arms
	Eclipse = {
		{ 0.75, {
			Root = { 10, 8, 2, 0, 3.1, 0 }, Waist = { 18, 4, 0 }, Neck = { 30, -4, 0 },
			RightShoulder = { 16, 0, 96 }, RightElbow = { 10, 0, 0 }, RightWrist = { -26, 0, 0 },
			LeftShoulder = { 16, 0, -96 }, LeftElbow = { 10, 0, 0 }, LeftWrist = { -26, 0, 0 },
			LeftHip = { 20, 0, -5 }, LeftKnee = { -44, 0, 0 }, LeftAnkle = { -34, 0, 0 },
			RightHip = { -10, 0, 5 }, RightKnee = { -14, 0, 0 }, RightAnkle = { -40, 0, 0 },
		} },
		{ 1.4, {
			Root = { 14, -7, -2, 0, 3.7, 0 }, Waist = { 22, -5, 0 }, Neck = { 34, 5, 0 },
			RightShoulder = { 34, 0, 112 }, RightElbow = { 16, 0, 0 }, RightWrist = { -34, 0, 0 },
			LeftShoulder = { 34, 0, -112 }, LeftElbow = { 16, 0, 0 }, LeftWrist = { -34, 0, 0 },
			LeftHip = { 12, 0, -5 }, LeftKnee = { -30, 0, 0 }, LeftAnkle = { -38, 0, 0 },
			RightHip = { -16, 0, 5 }, RightKnee = { -26, 0, 0 }, RightAnkle = { -40, 0, 0 },
		} },
		{ LENGTH.Eclipse, {
			Root = { 6, 4, 0, 0, 3.4, 0 }, Waist = { 8, 4, 0 }, Neck = { 22, 0, 0 },
			RightShoulder = { 120, 0, 66 }, RightElbow = { 32, 0, 0 }, RightWrist = { 10, 0, 0 },
			LeftShoulder = { 120, 0, -66 }, LeftElbow = { 32, 0, 0 }, LeftWrist = { 10, 0, 0 },
			LeftHip = { 34, 0, -5 }, LeftKnee = { -62, 0, 0 }, LeftAnkle = { -34, 0, 0 },
			RightHip = { 4, 0, 5 }, RightKnee = { -40, 0, 0 }, RightAnkle = { -38, 0, 0 },
		} },
	},
	-- Takes the sky into both hands and tears it down
	Judgement = {
		{ STRIKE - 0.24, {
			Root = { 9, 0, 0, 0, 4.7, 0.3 }, Waist = { 17, 0, 0 }, Neck = { 16, 0, 0 },
			RightShoulder = { 204, 0, -8 }, RightElbow = { 34, 0, 0 }, RightWrist = { 24, 0, 0 },
			LeftShoulder = { 204, 0, 8 }, LeftElbow = { 34, 0, 0 }, LeftWrist = { 24, 0, 0 },
			LeftHip = { -14, 0, -5 }, LeftKnee = { -84, 0, 0 }, LeftAnkle = { -40, 0, 0 },
			RightHip = { -22, 0, 5 }, RightKnee = { -66, 0, 0 }, RightAnkle = { -42, 0, 0 },
		} },
		{ STRIKE, {
			Root = { -24, 0, 0, 0, 1.6, -0.7 }, Waist = { -50, 0, 0 }, Neck = { 40, 0, 0 },
			RightShoulder = { 58, 0, 2 }, RightElbow = { 4, 0, 0 }, RightWrist = { -34, 0, 0 },
			LeftShoulder = { 58, 0, -2 }, LeftElbow = { 4, 0, 0 }, LeftWrist = { -34, 0, 0 },
			LeftHip = { 78, 0, -6 }, LeftKnee = { -86, 0, 0 }, LeftAnkle = { 0, 0, 0 },
			RightHip = { 14, 0, 6 }, RightKnee = { -50, 0, 0 }, RightAnkle = { -20, 0, 0 },
		}, true },
		-- Lands on one knee
		{ STRIKE + 0.2, {
			Root = { -12, 14, 0, 0, -1.5, -0.4 }, Waist = { -34, 12, 0 }, Neck = { 38, -18, 0 },
			RightShoulder = { 48, 0, 12 }, RightElbow = { 8, 0, 0 }, RightWrist = { 24, 0, 0 },
			LeftShoulder = { -46, 0, -46 }, LeftElbow = { 24, 0, 0 }, LeftWrist = { -20, 0, 0 },
			LeftHip = { 104, 0, -10 }, LeftKnee = { -104, 0, 0 }, LeftAnkle = { 10, 0, 4 },
			RightHip = { 6, 0, 10 }, RightKnee = { -98, 0, 0 }, RightAnkle = { -46, 0, 0 },
		}, true },
		-- The wave rolls over them
		{ STRIKE + 0.46, {
			Root = { 13, -14, 4, 0, -1.3, 0.9 }, Waist = { 14, -18, 0 }, Neck = { -14, 20, 0 },
			RightShoulder = { 28, 0, 38 }, RightElbow = { 30, 0, 0 }, RightWrist = { 20, 0, 0 },
			LeftShoulder = { 120, 0, 26 }, LeftElbow = { 76, 0, 0 }, LeftWrist = { 0, 0, 0 },
			LeftHip = { 92, 0, -12 }, LeftKnee = { -84, 0, 0 }, LeftAnkle = { 4, 0, 4 },
			RightHip = { -12, 0, 12 }, RightKnee = { -92, 0, 0 }, RightAnkle = { -46, 0, 0 },
		}, true },
		{ STRIKE + 1.7, {
			Root = { -4, -6, 0, 0, -1.36, 0.1 }, Waist = { -8, -8, 0 }, Neck = { 6, 10, 0 },
			RightShoulder = { 30, 0, 20 }, RightElbow = { 26, 0, 0 }, RightWrist = { 10, 0, 0 },
			LeftShoulder = { 92, 0, 14 }, LeftElbow = { 58, 0, 0 }, LeftWrist = { 0, 0, 0 },
			LeftHip = { 98, 0, -10 }, LeftKnee = { -96, 0, 0 }, LeftAnkle = { 8, 0, 4 },
			RightHip = { 0, 0, 10 }, RightKnee = { -96, 0, 0 }, RightAnkle = { -46, 0, 0 },
		} },
		{ CALM, {
			Root = { -8, 4, 0, 0, -1.2, 0 }, Waist = { -20, 4, 0 }, Neck = { 8, 0, 0 },
			RightShoulder = { 20, 0, 12 }, RightElbow = { 24, 0, 0 }, RightWrist = { 6, 0, 0 },
			LeftShoulder = { 24, 0, -12 }, LeftElbow = { 40, 0, 0 }, LeftWrist = { -6, 0, 0 },
			LeftHip = { 90, 0, -10 }, LeftKnee = { -94, 0, 0 }, LeftAnkle = { 12, 0, 4 },
			RightHip = { 6, 0, 10 }, RightKnee = { -90, 0, 0 }, RightAnkle = { -40, 0, 0 },
		} },
		-- Rises slowly and looks at what is left
		{ CALM + 0.85, {
			Root = { -2, 2, 0, 0, -0.22, 0 }, Waist = { -6, 2, 0 }, Neck = { 12, 0, 0 },
			RightShoulder = { -4, 0, 14 }, RightElbow = { 16, 0, 0 }, RightWrist = { -6, 0, 0 },
			LeftShoulder = { -4, 0, -14 }, LeftElbow = { 18, 0, 0 }, LeftWrist = { -6, 0, 0 },
			LeftHip = { 22, 0, -8 }, LeftKnee = { -30, 0, 0 }, LeftAnkle = { 8, 0, 5 },
			RightHip = { -4, 0, 8 }, RightKnee = { -18, 0, 0 }, RightAnkle = { 20, 0, -5 },
		} },
		{ LENGTH.Judgement, {
			Root = { 2, -2, 0, 0, 0, 0 }, Waist = { 5, -2, 0 }, Neck = { 20, 2, 0 },
			RightShoulder = { -2, 0, 16 }, RightElbow = { 14, 0, 0 }, RightWrist = { -8, 0, 0 },
			LeftShoulder = { -2, 0, -16 }, LeftElbow = { 14, 0, 0 }, LeftWrist = { -8, 0, 0 },
			LeftHip = { 7, 0, -7 }, LeftKnee = { -7, 0, 0 }, LeftAnkle = { 0, 0, 5 },
			RightHip = { -6, 0, 7 }, RightKnee = { -3, 0, 0 }, RightAnkle = { 8, 0, -5 },
		} },
	},
	Recovery = {
		{ LENGTH.Recovery, {} },
	},
}

-- R6 has no elbows, knees or waist: their share of the motion goes to the joint above.
local function simplified(pose)
	local function get(name: string): { number }
		local value = pose[name] or {}
		return { value[1] or 0, value[2] or 0, value[3] or 0, value[4] or 0, value[5] or 0, value[6] or 0 }
	end
	local root, waist, neck = get("Root"), get("Waist"), get("Neck")
	local result = {
		RootJoint = {
			root[1] + waist[1] * 0.7, root[2] + waist[2] * 0.7, root[3] + waist[3] * 0.6,
			root[4], if root[5] < 0 then root[5] * 0.45 else root[5], root[6],
		},
		Neck = { neck[1] + waist[1] * 0.2, neck[2] + waist[2] * 0.2, neck[3] },
	}
	for _, side in { "Right", "Left" } do
		local shoulder, elbow = get(side .. "Shoulder"), get(side .. "Elbow")
		local hip, knee = get(side .. "Hip"), get(side .. "Knee")
		result[side .. " Shoulder"] = { shoulder[1] + elbow[1] * 0.35, shoulder[2], shoulder[3] }
		result[side .. " Hip"] = { hip[1] + knee[1] * 0.45, hip[2], hip[3] }
	end
	return result
end

local KEYS = { R15 = R15_KEYS, R6 = {} }
for stage, keys in R15_KEYS do
	local converted = {}
	for index, key in keys do
		converted[index] = { key[1], simplified(key[2]), key[3] }
	end
	KEYS.R6[stage] = converted
end

local MARKERS = {
	Omen = {},
	Offering = { { "Catch", CATCH }, { "Slam", SLAM } },
	Raise = {},
	Eclipse = {},
	Judgement = { { "Detonate", STRIKE } },
	Recovery = {},
}

-- Spring frequency in Hz, damping ratio (below 1 overshoots) and delay in seconds
local DYNAMICS = {
	Root = { 4.6, 0.8, 0 }, RootJoint = { 4.6, 0.8, 0 }, Waist = { 4.4, 0.62, 0.02 }, Neck = { 3.8, 0.6, 0.03 },
	Shoulder = { 4.6, 0.55, 0.03 }, Elbow = { 4.4, 0.48, 0.065 }, Wrist = { 4, 0.4, 0.1 },
	Hip = { 4.2, 0.62, 0.02 }, Knee = { 4, 0.54, 0.05 }, Ankle = { 3.6, 0.5, 0.08 },
}
local STIFFNESS = { Omen = 0.7, Offering = 1.7, Raise = 1, Eclipse = 0.8, Judgement = 1.8, Recovery = 1.2 }
local LEAD = 0.05 -- looks ahead on the curve, which makes up for the lag of the springs

-- Life on top of the keys: breathing, trembling under power, drifting in the air.
local SWAY = {
	Omen = { Root = { 0.03, 0.8, 0.5 }, Limb = { 1.8, 0.45 }, Tremble = 0 },
	Offering = { Root = { 0, 0, 1 }, Limb = { 0.8, 1 }, Tremble = 0.5 },
	Raise = { Root = { 0.05, 1.2, 0.7 }, Limb = { 2.4, 0.9 }, Tremble = 1.7 },
	Eclipse = { Root = { 0.3, 3, 0.5 }, Limb = { 5, 0.7 }, Tremble = 1.1 },
	Judgement = { Root = { 0.03, 1, 0.8 }, Limb = { 1.4, 0.8 }, Tremble = 0.6 },
	Recovery = { Root = { 0, 0, 1 }, Limb = { 0, 1 }, Tremble = 0 },
}

type Motion = { Rotation: Vector3, Offset: Vector3 }
local REST: Motion = { Rotation = Vector3.zero, Offset = Vector3.zero }

local function toMotion(value: { number }?): Motion
	if not value then
		return REST
	end
	return {
		Rotation = Vector3.new(value[1] or 0, value[2] or 0, value[3] or 0),
		Offset = Vector3.new(value[4] or 0, value[5] or 0, value[6] or 0),
	}
end

local function hermite(a: Vector3, b: Vector3, tangentA: Vector3, tangentB: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return a * (2 * t3 - 3 * t2 + 1) + tangentA * (t3 - 2 * t2 + t) + b * (3 * t2 - 2 * t3) + tangentB * (t3 - t2)
end

-- Position on the curve of one joint, `time` seconds into a stage that started from `initial`.
local function sampleCurve(keys, jointName: string, time: number, initial: Motion): Motion
	local count = #keys
	if time >= keys[count][1] then
		return toMotion(keys[count][2][jointName])
	end
	time = math.max(time, 0)
	local index = 1
	while keys[index][1] < time do
		index += 1
	end
	local function at(position: number): (number, Motion)
		if position <= 0 then
			return 0, initial
		end
		return keys[position][1], toMotion(keys[position][2][jointName])
	end
	local t1, a = at(index - 1)
	local t2, b = at(index)
	local span = math.max(t2 - t1, 1e-3)
	local alpha = math.clamp((time - t1) / span, 0, 1)
	if keys[index][3] then
		local eased = alpha * alpha
		return { Rotation = a.Rotation:Lerp(b.Rotation, eased), Offset = a.Offset:Lerp(b.Offset, eased) }
	end
	local t0, before = at(math.max(index - 2, 0))
	local t3, after = at(math.min(index + 1, count))
	local still = index == 1 or keys[index - 1][3] -- starts from rest, or from a blow
	local slopeA = if still then 0 else span / (t2 - t0)
	local slopeB = if index == count then 0 else span / (t3 - t1)
	return {
		Rotation = hermite(a.Rotation, b.Rotation, (b.Rotation - before.Rotation) * slopeA, (after.Rotation - a.Rotation) * slopeB, alpha),
		Offset = hermite(a.Offset, b.Offset, (b.Offset - before.Offset) * slopeA, (after.Offset - a.Offset) * slopeB, alpha),
	}
end

local function dynamicsOf(jointName: string): { number }
	return DYNAMICS[jointName] or DYNAMICS[string.match(jointName, "(%a+)$") :: string] or DYNAMICS[string.gsub(jointName, "^%u%l+", "")]
end

-- Springs of a whole body. Used by the live motion and by the exporter.
local Body = {}
Body.__index = Body

local function newBody(rigType: string, jointNames: { string })
	local joints = {}
	for index, name in jointNames do
		joints[name] = {
			Dynamics = dynamicsOf(name),
			IsRoot = name == "Root" or name == "RootJoint",
			Phase = index * 2.4,
			Rotation = Vector3.zero, RotationSpeed = Vector3.zero,
			Offset = Vector3.zero, OffsetSpeed = Vector3.zero,
			Goal = REST, Initial = REST,
		}
	end
	return setmetatable({ Keys = KEYS[rigType], Joints = joints, Stage = "Omen", Time = 0, Age = 0 }, Body)
end

function Body:Start(stage: string)
	self.Stage = stage
	self.Time = 0
	for _, joint in self.Joints do
		-- A finished full turn is the same pose as no turn
		local turns = Vector3.new(0, 360 * math.round(joint.Rotation.Y / 360), 0)
		joint.Rotation -= turns
		joint.Initial = { Rotation = joint.Goal.Rotation - turns, Offset = joint.Goal.Offset }
	end
end

function Body:_goal(name: string, joint): Motion
	local stage = self.Stage
	local goal = sampleCurve(self.Keys[stage], name, self.Time + LEAD - joint.Dynamics[3], joint.Initial)
	joint.Goal = goal
	local sway = SWAY[stage]
	local age = self.Age
	local tremble = Vector3.new(math.noise(age * 19, joint.Phase), math.noise(joint.Phase, age * 19), 0) * 2 * sway.Tremble
	if joint.IsRoot then
		local angle = age * sway.Root[3] * math.pi * 2
		return {
			Rotation = goal.Rotation + Vector3.new(math.sin(angle * 0.7), 0, math.cos(angle * 0.5)) * sway.Root[2] + tremble * 0.4,
			Offset = goal.Offset + Vector3.new(0, math.sin(angle), 0) * sway.Root[1],
		}
	end
	local angle = age * sway.Limb[2] * math.pi * 2 + joint.Phase
	return {
		Rotation = goal.Rotation + Vector3.new(math.sin(angle), 0, math.cos(angle * 0.8) * 0.6) * sway.Limb[1] + tremble,
		Offset = goal.Offset,
	}
end

function Body:Step(dt: number)
	local steps = math.clamp(math.ceil(dt * 120), 1, 12)
	local slice = dt / steps
	for _ = 1, steps do
		self.Time += slice
		self.Age += slice
		for name, joint in self.Joints do
			local goal = self:_goal(name, joint)
			local omega = joint.Dynamics[1] * STIFFNESS[self.Stage] * math.pi * 2
			local stiffness, damping = omega * omega, 2 * joint.Dynamics[2] * omega
			joint.RotationSpeed += ((goal.Rotation - joint.Rotation) * stiffness - joint.RotationSpeed * damping) * slice
			joint.Rotation += joint.RotationSpeed * slice
			joint.OffsetSpeed += ((goal.Offset - joint.Offset) * stiffness - joint.OffsetSpeed * damping) * slice
			joint.Offset += joint.OffsetSpeed * slice
		end
	end
end

function Body:Pose(name: string): CFrame
	local joint = self.Joints[name]
	local rotation = joint.Rotation
	return CFrame.new(joint.Offset) * CFrame.Angles(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
end

--------------------------------------------------------------------------------
-- Asset lookup
--------------------------------------------------------------------------------

local assetState: { [Animation]: boolean } = {}

local function rigTypeOf(character: Model): string
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then "R6" else "R15"
end

local function getAnimation(rigType: string, stage: string): Animation?
	local assets = script.Parent.Parent:FindFirstChild("Assets")
	local animations = assets and assets:FindFirstChild("Animations")
	local rigFolder = animations and animations:FindFirstChild(rigType)
	local animation = rigFolder and rigFolder:FindFirstChild(stage)
	return if animation and animation:IsA("Animation") then animation else nil
end

-- Loads every configured animation once, and remembers which ones work.
function AnimationController.Preload()
	for _, rigType in { "R15", "R6" } do
		for _, stage in STAGES do
			local animation = getAnimation(rigType, stage)
			if animation and animation.AnimationId ~= "" then
				local id = animation.AnimationId
				local ok, err = pcall(function()
					ContentProvider:PreloadAsync({ animation }, function(_, status)
						assetState[animation] = status == Enum.AssetFetchStatus.Success
					end)
				end)
				if not ok or not assetState[animation] then
					assetState[animation] = false
					warn(`[BloodMoon] {rigType} {stage} animation {id} did not load, using the built-in motion. {err or ""}`)
				end
			end
		end
	end
end

local function usableAnimation(rigType: string, stage: string): Animation?
	local animation = getAnimation(rigType, stage)
	return if animation and assetState[animation] then animation else nil
end

--------------------------------------------------------------------------------
-- Built-in motion: one shared PreSimulation connection for all posed characters
--------------------------------------------------------------------------------

local posed = {}
local poseConnection: RBXScriptConnection?

local function stepPoses(dt: number)
	for controller in posed do
		controller:_stepPose(dt)
	end
	if next(posed) == nil and poseConnection then
		poseConnection:Disconnect()
		poseConnection = nil
	end
end

-- Only body joints are posed. Tool grips and custom joints keep their own motion.
local BODY_JOINTS = {}
for _, name in {
	"Root", "Waist", "Neck",
	"LeftShoulder", "LeftElbow", "LeftWrist", "RightShoulder", "RightElbow", "RightWrist",
	"LeftHip", "LeftKnee", "LeftAnkle", "RightHip", "RightKnee", "RightAnkle",
	"RootJoint", "Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip",
} do
	BODY_JOINTS[name] = true
end

local function collectJoints(character: Model)
	local joints = {}
	for _, item in character:GetDescendants() do
		if
			(item:IsA("Motor6D") or item:IsA("AnimationConstraint"))
			and BODY_JOINTS[item.Name]
			and not joints[item.Name]
		then
			joints[item.Name] = { Instance = item, Basis = item.C0.Rotation }
		end
	end
	return joints
end

function AnimationController:_startPose(stage: string)
	if not self._joints then
		self._joints = collectJoints(self.Character)
		self._weight = 0
		local names = {}
		for name in self._joints do
			table.insert(names, name)
		end
		table.sort(names)
		self._body = newBody(self.RigType, names)
	end
	self._body:Start(stage)
	self._poseStage = stage
	self._poseTime = 0
	posed[self] = true
	if not poseConnection then
		poseConnection = RunService.PreSimulation:Connect(stepPoses)
	end
end

function AnimationController:_stepPose(dt: number)
	dt *= Config.TimelineSpeed
	local animator = self._animator
	self._poseTime += dt
	local stage = self._poseStage
	if stage == "Recovery" and not self._fadeOut then
		-- Hands the body back to the character's own animations
		self._weight = math.min(self._weight, 1 - math.clamp(self._poseTime / LENGTH.Recovery, 0, 1))
	elseif self._fadeOut then
		self._weight = math.max(0, self._weight - dt / self._fadeOut)
	else
		self._weight = math.min(1, self._weight + dt / BLEND_IN)
	end
	if self._weight <= 0 and (stage == "Recovery" or self._fadeOut) then
		posed[self] = nil
		return
	end
	if not self.Character:IsDescendantOf(workspace) or (animator and animator.EvaluationThrottled) then
		return
	end

	self._body:Step(math.min(dt, 0.1))
	local weight = self._weight * self._weight * (3 - 2 * self._weight)
	for name, joint in self._joints do
		local transform = joint.Basis:Inverse() * self._body:Pose(name) * joint.Basis
		joint.Instance.Transform = joint.Instance.Transform:Lerp(transform, weight)
	end
end

--------------------------------------------------------------------------------
-- Public API
--------------------------------------------------------------------------------

-- `isOwner`: true on the client that controls the character.
function AnimationController.new(character: Model, isOwner: boolean)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return setmetatable({
		Character = character,
		RigType = rigTypeOf(character),
		IsOwner = isOwner,
		_animator = humanoid and humanoid:FindFirstChildOfClass("Animator"),
		_track = nil :: AnimationTrack?,
		_connections = {} :: { RBXScriptConnection },
		_reached = {} :: { [string]: boolean },
	}, AnimationController)
end

function AnimationController:Play(stage: string)
	local animation = usableAnimation(self.RigType, stage)
	local previous = self._track
	self._track = nil
	if animation then
		if self.IsOwner and self._animator then
			local track = self._animator:LoadAnimation(animation)
			track.Priority = Enum.AnimationPriority.Action4
			track.Looped = false
			track:Play(if previous then 0.08 else 0.15, 1, Config.TimelineSpeed)
			self._track = track
			for _, marker in MARKERS[stage] do
				table.insert(self._connections, track:GetMarkerReachedSignal(marker[1]):Connect(function()
					self._reached[marker[1]] = true
				end))
			end
		end
		if self._joints then
			self._fadeOut = 0.1 -- an earlier stage used the built-in motion
		end
	else
		self._fadeOut = nil
		self:_startPose(stage)
	end
	if previous then
		previous:Stop(0.1)
		task.delay(0.5, previous.Destroy, previous)
	end
end

-- True as soon as the playing asset has reached `marker`. Built-in motion follows the timeline
-- exactly, so there is nothing to wait for.
function AnimationController:HasReached(marker: string): boolean
	return not self._track or self._reached[marker] == true
end

-- Stops everything this controller started. Safe to call at any time, more than once.
function AnimationController:Stop(fadeTime: number?)
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	if self._track then
		self._track:Stop(fadeTime or 0.2)
		task.delay(1, self._track.Destroy, self._track)
		self._track = nil
	end
	if self._poseStage ~= "Recovery" then
		self._fadeOut = fadeTime or 0.2
	end
end

local function handOf(character: Model, side: string): Vector3?
	local hand = character:FindFirstChild(side .. "Hand")
	if hand and hand:IsA("BasePart") then
		return (hand.CFrame * CFrame.new(0, -0.3, 0)).Position
	end
	local arm = character:FindFirstChild(side .. " Arm")
	if arm and arm:IsA("BasePart") then
		return (arm.CFrame * CFrame.new(0, -arm.Size.Y / 2, 0)).Position
	end
	return nil
end

-- World position of the energy in the caster's hands: the right palm, or, with `both`, the
-- point between the palms.
function AnimationController.GetPalm(character: Model, both: boolean?): Vector3
	local right = handOf(character, "Right") or (character:GetPivot() * CFrame.new(1.2, 3, 0)).Position
	local left = both and handOf(character, "Left")
	return if left then (left + right) / 2 else right
end

--------------------------------------------------------------------------------
-- Export: turns the built-in motion into a KeyframeSequence that can be uploaded
--------------------------------------------------------------------------------

local R15_TREE = {
	HumanoidRootPart = { "Root", "LowerTorso" },
	LowerTorso = { "Waist", "UpperTorso", "LeftHip", "LeftUpperLeg", "RightHip", "RightUpperLeg" },
	UpperTorso = { "Neck", "Head", "LeftShoulder", "LeftUpperArm", "RightShoulder", "RightUpperArm" },
	LeftUpperArm = { "LeftElbow", "LeftLowerArm" },
	LeftLowerArm = { "LeftWrist", "LeftHand" },
	RightUpperArm = { "RightElbow", "RightLowerArm" },
	RightLowerArm = { "RightWrist", "RightHand" },
	LeftUpperLeg = { "LeftKnee", "LeftLowerLeg" },
	LeftLowerLeg = { "LeftAnkle", "LeftFoot" },
	RightUpperLeg = { "RightKnee", "RightLowerLeg" },
	RightLowerLeg = { "RightAnkle", "RightFoot" },
}
local R6_TREE = {
	HumanoidRootPart = { "RootJoint", "Torso" },
	Torso = {
		"Neck", "Head", "Right Shoulder", "Right Arm", "Left Shoulder", "Left Arm",
		"Right Hip", "Right Leg", "Left Hip", "Left Leg",
	},
}
local R6_UPRIGHT = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local R6_RIGHT = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local R6_LEFT = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
local R6_BASIS = {
	RootJoint = R6_UPRIGHT, Neck = R6_UPRIGHT,
	["Right Shoulder"] = R6_RIGHT, ["Right Hip"] = R6_RIGHT,
	["Left Shoulder"] = R6_LEFT, ["Left Hip"] = R6_LEFT,
}

function AnimationController.BuildKeyframeSequence(rigType: string, stage: string): KeyframeSequence
	local tree = if rigType == "R6" then R6_TREE else R15_TREE
	-- Play the whole ability up to this stage, so the springs start with the right momentum
	local names = {}
	for _, children in tree do
		for index = 1, #children, 2 do
			table.insert(names, children[index])
		end
	end
	table.sort(names)
	local body = newBody(rigType, names)
	for _, earlier in STAGES do
		body:Start(earlier)
		if earlier == stage then
			break
		end
		body:Step(0)
		while body.Time < LENGTH[earlier] - 1e-4 do
			body:Step(math.min(1 / 60, LENGTH[earlier] - body.Time))
		end
	end

	local sequence = Instance.new("KeyframeSequence")
	sequence.Name = stage
	sequence.Loop = false
	sequence.Priority = Enum.AnimationPriority.Action4

	local times = {}
	for time = 0, LENGTH[stage] - 0.02, 1 / 30 do
		table.insert(times, time)
	end
	table.insert(times, LENGTH[stage])
	for _, marker in MARKERS[stage] do
		table.insert(times, marker[2])
	end
	table.sort(times)

	local function buildPose(partName: string, jointName: string?): Pose
		local pose = Instance.new("Pose")
		pose.Name = partName
		if jointName then
			local basis = R6_BASIS[jointName] or CFrame.identity
			pose.CFrame = basis:Inverse() * body:Pose(jointName) * basis
		else
			pose.Weight = 0
		end
		local children = tree[partName]
		if children then
			for index = 1, #children, 2 do
				pose:AddSubPose(buildPose(children[index + 1], children[index]))
			end
		end
		return pose
	end

	for _, time in times do
		if time > body.Time then
			body:Step(time - body.Time)
		end
		local keyframe = Instance.new("Keyframe")
		keyframe.Time = time
		keyframe:AddPose(buildPose("HumanoidRootPart"))
		for _, marker in MARKERS[stage] do
			if marker[2] == time then
				keyframe.Name = marker[1]
				local markerInstance = Instance.new("KeyframeMarker")
				markerInstance.Name = marker[1]
				markerInstance.Value = ""
				keyframe:AddMarker(markerInstance)
			end
		end
		sequence:AddKeyframe(keyframe)
	end
	return sequence
end

return AnimationController
