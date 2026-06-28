--[[
    Project: LC * SpaghettiX
    Developer: ul0verrs
    StartTime: 28/6/2026
    Version: b26.1
]]

--!optimize 2
--!strict

-- /Locals
local services, insts, folders, requires, utils, vars = {}, {}, {}, {}, {}, {}, {}, {}
local genv                  = getgenv()
local getService            = game.GetService
local waitForChild          = game.WaitForChild
local findFirstChild        = game.FindFirstChild
local findFirstChildofClass = game.FindFirstChildOfClass
local getChildren           = game.GetChildren
local Vector3_new           = Vector3.new
local random                = math.random

-- /Global_Tables
genv.connections = genv.connections or {}

-- /Services
services.Players           = getService(game, "Players")
services.ReplicatedStorage = getService(game, "ReplicatedStorage")
services.Lighting          = getService(game, "Lighting")
services.RunService        = getService(game, "RunService")
services.heartbeat         = services.RunService.Heartbeat
services.stepped           = services.RunService.Stepped

-- /Folders
folders.References = services.ReplicatedStorage.REFERENCES

-- /Requires
requires.PacketRef = require(folders.References.PacketReference)

-- /Instances
insts.loc_Plr  = services.Players.LocalPlayer
insts.loc_Char = insts.loc_Plr.Character
insts.Terrain  = waitForChild(workspace, "Terrain")

-- /Vars & Tables
vars.ragebot_Lasthit = 0
vars.hitQueue        = {}
vars.currentGun      = nil
vars.hitDelayFrames  = 0

-- /Constants
local NaN = 0/0
local Inf = math.huge

-- /Configs
genv.cfg_ragebot_Cooldown = genv.cfg_ragebot_Cooldown or 7
genv.cfg_ragebot_Offset   = genv.cfg_ragebot_Offset   or 1024

-- /Types
type shootArg = {
    loc_Gun    : Tool?,
    origin_Pos : Vector3?,
    tar_Pos    : Vector3?
}

type hitArg = {
    loc_Gun      : Tool?,
    tar_Char     : Model?,
    tar_PartName : string?
}

function utils:bindConnection(name: string, signal: RBXScriptSignal, callback: () -> ())
    if genv.connections[name] then
        genv.connections[name]:Disconnect()
        genv.connections[name] = nil
    end

    genv.connections[name] = signal:Connect(callback)

    return genv.connections[name]
end

function utils:clearConnections()
    for name, conn in genv.connections do
        conn:Disconnect()
        genv.connections[name] = nil
    end
end

function utils.getNearestInst(parts: table): (BasePart?, number?)
    if not parts or next(parts) == nil or not insts.loc_Char then return nil, Inf end

    local root        = findFirstChild(insts.loc_Char, "HumanoidRootPart") ; if not root then return nil, Inf end
    local rootPos     = root.Position
    local nearestInst = nil
    local minDist     = Inf

    for _, inst in ipairs(parts) do
        if not inst:IsA("BasePart") then continue end

        local dist = (rootPos - inst.Position).Magnitude

        if dist < minDist then
            minDist = dist
            nearestInst = inst
        end
    end

    return nearestInst, minDist
end

function utils.getAllPlrsChar(): table
    local chars = {}

    for _, plr in ipairs(services.Players:GetPlayers()) do
        if plr.Character then
            table.insert(chars, plr.Character)
        end
    end

    return chars
end

function utils.getAllHrp(): table
    local allHrp = {}

    for _, plr in ipairs(services.Players:GetPlayers()) do

        if plr == insts.loc_Plr then continue end
        if not plr.Character then continue end
        if plr.Team == insts.loc_Plr.Team then continue end

        local hrp = findFirstChild(plr.Character, "HumanoidRootPart")
        if hrp then
            table.insert(allHrp, hrp)
        end
    end

    return allHrp
end

function utils.getCharItems(char: Model): (string?, Tool?)
    if not char then return nil, nil end
    local char_Tool = findFirstChildofClass(char, "Tool") ; if not char_Tool then return nil, nil end

    if findFirstChild(char_Tool, "Muzzle") then
        return "Gun", char_Tool
    elseif findFirstChild(char_Tool, "WeaponModel") then
        return "Weapon", char_Tool
    elseif findFirstChild(char_Tool, "ConstructRotationValue") then
        return "BuildingTool", char_Tool
    end

    return nil, nil
end


function utils:Shoot(arg: shootArg, offset: number?)
    if not arg or not arg.loc_Gun or not arg.origin_Pos or not arg.tar_Pos or offset == nil then return end

    local request = {
    ["Gun"]          = arg.loc_Gun,
    ["bulletOrigin"] = arg.origin_Pos - Vector3_new(0, offset, 0),
    ["bulletEnd"]    = arg.tar_Pos    - Vector3_new(0, offset, 0)
    }

    requires.PacketRef.RegisterGunShooting.send(request)
end

function utils:Hit(arg: hitArg)
    if not arg or not arg.loc_Gun or not arg.tar_Char or not arg.tar_PartName then return end

    local request = {
        ["Gun"]            = arg.loc_Gun,
        ["otherCharacter"] = arg.tar_Char,
        ["hitLimb"]        = arg.tar_PartName
    }

    requires.PacketRef.gunshotChracterHit.send(request)
end

function utils.init()
    utils:clearConnections()

end

--------------------------------Init--------------------------------
utils.init()

--------------------------------Conntions--------------------------------
utils:bindConnection("Main", services.heartbeat, function()
    insts.loc_Plr  = services.Players.LocalPlayer
    insts.loc_Char = insts.loc_Plr.Character
end)

utils:bindConnection("Ragebot_Shoot", services.heartbeat, function()
    if vars.hitDelayFrames > 0 or #vars.hitQueue > 0 then return end

    local now = tick() ; if now - vars.ragebot_Lasthit < genv.cfg_ragebot_Cooldown then return end

    if not insts.loc_Char then return end
    local tooltype, loc_Gun = utils.getCharItems(insts.loc_Char) ; if tooltype ~= "Gun" then return end

    local loc_Hrp    = findFirstChild(insts.loc_Char, "HumanoidRootPart") ; if not loc_Hrp then return end
    local loc_HrpPos = loc_Hrp.Position

    local nearestPart, _ = utils.getNearestInst(utils.getAllHrp()) ; if not nearestPart then return end
    local tar_Char       = nearestPart.Parent
    local tar_Plr        = services.Players:GetPlayerFromCharacter(tar_Char)

    if not tar_Plr or not tar_Char then return end

    if tar_Plr.Team ~= nil and insts.loc_Plr.Team ~= nil then
        if tar_Plr.Team == insts.loc_Plr.Team then return end
    end

    local tar_Hrp = findFirstChild(tar_Char, "HumanoidRootPart")
    if not tar_Hrp then return end
    local tar_HrpPos = tar_Hrp.Position

    local chars = utils.getAllPlrsChar()

    local shootArg = {
        loc_Gun    = loc_Gun,
        origin_Pos = Vector3_new(loc_HrpPos.X, loc_HrpPos.Y, loc_HrpPos.Z),
        tar_Pos    = Vector3_new(tar_HrpPos.X, tar_HrpPos.Y, tar_HrpPos.Z)
    }

    utils:Shoot(shootArg, genv.cfg_ragebot_Offset)
    vars.ragebot_Lasthit = now
    vars.hitQueue = {}
    for _, char in ipairs(chars) do
        if char then
            local locplr = services.Players:GetPlayerFromCharacter(char)
            if locplr and locplr ~= insts.loc_Plr then
                local isSameTeam = false
                if locplr.Team ~= nil and insts.loc_Plr.Team ~= nil then
                    isSameTeam = (locplr.Team == insts.loc_Plr.Team)
                end
                if not isSameTeam then
                    table.insert(vars.hitQueue, char)
                end
            end
        end
    end

    vars.currentGun = loc_Gun
    vars.hitDelayFrames = random(30, 90)
end)

utils:bindConnection("Ragebot_Hit", services.heartbeat, function()
    if vars.hitDelayFrames > 0 then
        vars.hitDelayFrames -= 1
        return
    end

    if #vars.hitQueue == 0 then return end

    local char = table.remove(vars.hitQueue, 1)
    utils:Hit({
        loc_Gun      = vars.currentGun,
        tar_Char     = char,
        tar_PartName = "Head"
    })
end)
