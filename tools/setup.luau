-- Run once in the command bar (Edit mode) after the scripts are in place. Creates the remote, the
-- effects folder, the animation slots with their source sequences, and the fallback solids.
-- Safe to run again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local system = ReplicatedStorage.BloodMoonSystem
local report = {}

local function ensure(parent, class, name)
	local instance = parent:FindFirstChild(name)
	if not instance then
		instance = Instance.new(class)
		instance.Name = name
		instance.Parent = parent
	end
	return instance
end

ensure(ensure(system, "Folder", "Remotes"), "RemoteEvent", "CastBloodMoon")
ensure(workspace, "Folder", "BloodMoonEffects")

-- Animations: empty slots, and the built-in motion as KeyframeSequences that can be uploaded
local assets = ensure(system, "Folder", "Assets")
local animations = ensure(assets, "Folder", "Animations")
local source = ensure(animations, "Folder", "Source")
local copy = system.Modules:Clone() -- a clone is never served from the require cache
copy.Parent = system
local ok, message = pcall(function()
	local AnimationController = require(copy.AnimationController)
	for _, rig in { "R15", "R6" } do
		local slots = ensure(animations, "Folder", rig)
		local sequences = ensure(source, "Folder", rig)
		sequences:ClearAllChildren()
		for _, stage in AnimationController.Stages do
			ensure(slots, "Animation", stage)
			AnimationController.BuildKeyframeSequence(rig, stage).Parent = sequences
		end
	end
end)
copy:Destroy()
table.insert(report, `animations {ok} {message or ""}`)

-- Fallback solids. Only their form matters: Toolkit stretches them to the size of the real mesh.
local geometry = ensure(assets, "Folder", "FallbackGeometry")
geometry:ClearAllChildren()
local bench = Instance.new("Folder")
bench.Name = "BloodMoonBench"
bench.Parent = workspace

local function part(class, size, cframe)
	local item = Instance.new(class)
	item.Size, item.CFrame, item.Anchored = size, cframe or CFrame.identity, true
	item.Parent = bench
	return item
end
local function cylinder(radius, height)
	local item = part("Part", Vector3.new(height, radius * 2, radius * 2), CFrame.Angles(0, 0, math.pi / 2))
	item.Shape = Enum.PartType.Cylinder
	-- A union takes the axes of its first part: this one makes the axis of the cylinder Y again
	return part("Part", Vector3.one * height * 0.5):UnionAsync({ item })
end
local function store(name, item)
	item.Name = name
	item.Anchored, item.CanCollide, item.CanQuery, item.CanTouch = true, false, false, false
	if item:IsA("UnionOperation") then
		item.UsePartColor = true
	end
	item.CFrame = CFrame.identity
	item.Parent = geometry
	table.insert(report, `{name} {item.Size}`)
end

local built, problem = pcall(function()
	store("Block", part("Part", Vector3.one * 10))
	local ball = part("Part", Vector3.one * 10)
	ball.Shape = Enum.PartType.Ball
	store("Ball", part("Part", Vector3.one * 2):UnionAsync({ ball }))
	local inner = cylinder(9.2, 6)
	inner.Parent = bench
	local outer = cylinder(10, 1)
	outer.Parent = bench
	store("Ring", outer:SubtractAsync({ inner }))
	-- Pyramid: four corner wedges
	local corners = {}
	for turn = 0, 3 do
		local corner = part("CornerWedgePart", Vector3.new(5, 10, 5))
		corner.CFrame = CFrame.Angles(0, turn * math.pi / 2, 0) * CFrame.new(-2.5, 0, 2.5)
		table.insert(corners, corner)
	end
	store("Spire", table.remove(corners, 1):UnionAsync(corners))
	local wall = part("Part", Vector3.new(10, 10, 3))
	local opening = part("Part", Vector3.new(5.6, 6, 6), CFrame.new(0, -2.5, 0))
	local vault = cylinder(2.8, 6)
	vault.CFrame = CFrame.new(0, 0.5, 0) * CFrame.Angles(math.pi / 2, 0, 0)
	vault.Parent = bench
	store("Arch", wall:SubtractAsync({ opening, vault }))
	store("Rock", part("Part", Vector3.new(8, 6, 9)):UnionAsync({
		part("Part", Vector3.new(7, 7, 7), CFrame.Angles(0.7, 0.5, 0.3)),
		part("Part", Vector3.new(6, 9, 6), CFrame.Angles(-0.4, 1.1, -0.6)),
	}))
end)
bench:Destroy()
table.insert(report, `solids {built} {problem or ""}`)
return table.concat(report, "\n")
