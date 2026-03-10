local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")

-- Define your variables
local player = Players.LocalPlayer
local combatRemote = ReplicatedStorage:WaitForChild("CombatSystem"):WaitForChild("Remotes"):WaitForChild("RequestHit")
local teleportRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TeleportToPortal")

-- Configuration
local heightAbove = 7 
local distanceBehind = 1.5 
local loopSpeed = 0.1 
local weaponName = "Shadow Monarch"
local bossCheckInterval = 30 

-- State Tracking
local wasFarmingAizen = false
local wasFarmingYamato = false
local currentTarget = nil
local isTeleporting = false

-- Timers for Scouting
local lastAizenCheck = 0
local lastYamatoCheck = 0

-------------------------------------------------------------------------
-- MOBILE-SAFE ANTI-AFK SYSTEM
-------------------------------------------------------------------------
player.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end)

-------------------------------------------------------------------------
-- MOVERS & TARGETING FUNCTIONS
-------------------------------------------------------------------------

local alignPos = Instance.new("AlignPosition")
alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
alignPos.MaxForce = 9999999
alignPos.MaxVelocity = 150 -- Lowered base speed
alignPos.Responsiveness = 200 

local alignOri = Instance.new("AlignOrientation")
alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
alignOri.MaxTorque = 9999999
alignOri.Responsiveness = 200 

local function setupMovers(character)
	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	if not hrp then return end
	
	local attachment = hrp:FindFirstChild("FarmAttachment")
	if not attachment then
		attachment = Instance.new("Attachment")
		attachment.Name = "FarmAttachment"
		attachment.Parent = hrp
	end
	
	alignPos.Attachment0 = attachment
	alignPos.Parent = hrp
	
	alignOri.Attachment0 = attachment
	alignOri.Parent = hrp
end

local function getAizen()
	local aizen = workspace:FindFirstChild("NPCs") and workspace.NPCs:FindFirstChild("AizenBoss")
	if aizen then
		local hum = aizen:FindFirstChild("Humanoid")
		local hrp = aizen:FindFirstChild("HumanoidRootPart")
		if hum and hrp and hum.Health > 0 then
			return aizen
		end
	end
	return nil
end

local function getYamato()
	local yamato = workspace:FindFirstChild("NPCs") and workspace.NPCs:FindFirstChild("YamatoBoss")
	if yamato then
		local hum = yamato:FindFirstChild("Humanoid")
		local hrp = yamato:FindFirstChild("HumanoidRootPart")
		if hum and hrp and hum.Health > 0 then
			return yamato
		end
	end
	return nil
end

local function getNextQuincy()
	local npcsFolder = workspace:FindFirstChild("NPCs")
	if not npcsFolder then return nil end

	for _, npc in ipairs(npcsFolder:GetChildren()) do
		if npc.Name ~= "AizenBoss" and npc.Name ~= "YamatoBoss" then 
			local humanoid = npc:FindFirstChild("Humanoid")
			local hrp = npc:FindFirstChild("HumanoidRootPart")
			
			if humanoid and hrp and humanoid.Health > 0 then
				return npc 
			end
		end
	end
	return nil 
end

local function ensureWeaponEquipped(character)
    if character:FindFirstChild(weaponName) then return end
    
    local backpack = player:FindFirstChild("Backpack")
    if backpack then
        local weapon = backpack:FindFirstChild(weaponName)
        if weapon then
            local humanoid = character:FindFirstChild("Humanoid")
            if humanoid then
                humanoid:EquipTool(weapon)
            end
        end
    end
end

-------------------------------------------------------------------------
-- UI SETUP
-------------------------------------------------------------------------

local Fluent = loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
local SaveManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/SaveManager.lua"))()
local InterfaceManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/dawid-scripts/Fluent/master/Addons/InterfaceManager.lua"))()

local Window = Fluent:CreateWindow({
    Title = "Auto Farm Hub",
    SubTitle = "Smooth Flight Update",
    TabWidth = 160,
    Size = UDim2.fromOffset(580, 460),
    Acrylic = false, 
    Theme = "Dark",
    MinimizeKey = Enum.KeyCode.LeftControl
})

local Tabs = {
    Main = Window:AddTab({ Title = "Main", Icon = "swords" }),
    Settings = Window:AddTab({ Title = "Settings", Icon = "settings" })
}

local Options = Fluent.Options

do
    Tabs.Main:AddToggle("FarmQuincy", {Title = "Auto Farm Quincy", Default = false })
    Tabs.Main:AddToggle("FarmAizen", {Title = "Auto Farm Quincy + Aizen Boss", Default = false })
    Tabs.Main:AddToggle("FarmYamato", {Title = "Auto Farm Quincy + Yamato Boss", Default = false })
    Tabs.Main:AddToggle("FarmAll", {Title = "Auto Farm Quincy + Aizen + Yamato", Default = false })
end

SaveManager:SetLibrary(Fluent)
InterfaceManager:SetLibrary(Fluent)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({})
InterfaceManager:SetFolder("FluentScriptHub")
SaveManager:SetFolder("FluentScriptHub/BleachGame")

InterfaceManager:BuildInterfaceSection(Tabs.Settings)
SaveManager:BuildConfigSection(Tabs.Settings)

Window:SelectTab(1)

Fluent:Notify({
    Title = "Script Loaded",
    Content = "Flight speeds reduced for stability.",
    Duration = 6
})

-------------------------------------------------------------------------
-- FARMING LOGIC
-------------------------------------------------------------------------

-- NOCLIP
RunService.Stepped:Connect(function()
    if isTeleporting then return end 

    local isFarmingToggle = (Options.FarmQuincy and Options.FarmQuincy.Value) or 
                            (Options.FarmAizen and Options.FarmAizen.Value) or 
                            (Options.FarmYamato and Options.FarmYamato.Value) or
                            (Options.FarmAll and Options.FarmAll.Value)
	
    if isFarmingToggle and currentTarget and player.Character then
		for _, part in ipairs(player.Character:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
			end
		end
	end
end)

-- Main loop
task.spawn(function()
	while true do
        local farmQ = Options.FarmQuincy and Options.FarmQuincy.Value
        local farmA = Options.FarmAizen and Options.FarmAizen.Value
        local farmY = Options.FarmYamato and Options.FarmYamato.Value
        local farmAll = Options.FarmAll and Options.FarmAll.Value
        
        local isFarming = farmQ or farmA or farmY or farmAll

		local character = player.Character
		
		if isFarming and character and character:FindFirstChild("HumanoidRootPart") and character:FindFirstChild("Humanoid") then
			local humanoid = character.Humanoid
			local hrp = character.HumanoidRootPart
            
			if humanoid.Health > 0 then
				
				if alignPos.Parent ~= hrp then
					setupMovers(character)
				end
				
				ensureWeaponEquipped(character)
				
				-- 1. Check if current target is dead or missing
				if currentTarget then
					local hum = currentTarget:FindFirstChild("Humanoid")
					if not currentTarget.Parent or (hum and hum.Health <= 0) then
                        if wasFarmingAizen then
                            wasFarmingAizen = false
                            lastAizenCheck = os.time() 
                            currentTarget = nil
                            humanoid.Health = 0 
                            task.wait(4)
                            continue 
                        elseif wasFarmingYamato then
                            wasFarmingYamato = false
                            lastYamatoCheck = os.time() 
                            currentTarget = nil
                            humanoid.Health = 0 
                            task.wait(4)
                            continue 
                        else
                            currentTarget = nil
                        end
					end
				end
				
				-- 2. Timer-Based Scout System
                local timeNow = os.time()
                local shouldCheckAizen = (farmA or farmAll) and (timeNow - lastAizenCheck >= bossCheckInterval) and not wasFarmingAizen and not wasFarmingYamato
                local shouldCheckYamato = (farmY or farmAll) and (timeNow - lastYamatoCheck >= bossCheckInterval) and not wasFarmingAizen and not wasFarmingYamato

                if shouldCheckAizen then
                    currentTarget = nil 
                    isTeleporting = true
                    alignPos.Enabled = false
                    alignOri.Enabled = false
                    hrp.Anchored = false 
                    
                    teleportRemote:FireServer("HuecoMundo")
                    task.wait(6) 
                    isTeleporting = false
                    
                    local aizenBoss = getAizen()
                    if aizenBoss then
                        currentTarget = aizenBoss
                        wasFarmingAizen = true
                    else
                        lastAizenCheck = os.time()
                        humanoid.Health = 0
                        task.wait(4)
                        continue
                    end

                elseif shouldCheckYamato then
                    currentTarget = nil 
                    isTeleporting = true
                    alignPos.Enabled = false
                    alignOri.Enabled = false
                    hrp.Anchored = false 
                    
                    teleportRemote:FireServer("Judgement")
                    task.wait(6) 
                    isTeleporting = false
                    
                    local yamatoBoss = getYamato()
                    if yamatoBoss then
                        currentTarget = yamatoBoss
                        wasFarmingYamato = true
                    else
                        lastYamatoCheck = os.time()
                        humanoid.Health = 0
                        task.wait(4)
                        continue
                    end

                -- 3. If timers are not up, keep farming Quincies
				elseif not currentTarget then
                    currentTarget = getNextQuincy()
                end
				
				-- 4. Move to target and attack
				if currentTarget and not isTeleporting then
                    local targetHRP = currentTarget:FindFirstChild("HumanoidRootPart")
                    
                    if targetHRP then
                        hrp.Anchored = false
                        
                        -- Greatly Reduced Speed Settings
                        if currentTarget.Name == "YamatoBoss" then
                            alignPos.MaxVelocity = 80 
                        elseif currentTarget.Name == "AizenBoss" then
                            alignPos.MaxVelocity = 100 
                        else
                            alignPos.MaxVelocity = 150 
                        end
                        
                        alignPos.Enabled = true
                        alignOri.Enabled = true
                        
                        -- Global Height Math
                        local targetPos = targetHRP.Position
                        
                        local flatLook = Vector3.new(targetHRP.CFrame.LookVector.X, 0, targetHRP.CFrame.LookVector.Z)
                        if flatLook.Magnitude > 0 then
                            flatLook = flatLook.Unit
                        else
                            flatLook = Vector3.new(0, 0, 1) 
                        end
                        
                        local goalPos = targetPos + Vector3.new(0, heightAbove, 0) - (flatLook * distanceBehind)
                        local goalCFrame = CFrame.lookAt(goalPos, targetPos)
                        
                        alignPos.Position = goalPos
                        alignOri.CFrame = goalCFrame
                        
                        combatRemote:FireServer() 
                    end
				else
					alignPos.Enabled = false
					alignOri.Enabled = false
                    if not isTeleporting then
                        hrp.Anchored = true 
                    end
				end
			end
        else
            alignPos.Enabled = false
            alignOri.Enabled = false
            if character and character:FindFirstChild("HumanoidRootPart") then
                character.HumanoidRootPart.Anchored = false
            end
		end
		
		task.wait(loopSpeed)
	end
end)

SaveManager:LoadAutoloadConfig()