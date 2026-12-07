-- ==========================================
-- ROBLOX SQUID GAME X - DEDEKTİF V3.6.2 (FIX)
-- Font Fix + Tam Kelime Filtresi + Hitbox & Tekne Düzeltmesi
-- ==========================================
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local genv = (typeof(getgenv) == "function" and getgenv()) or _G

if typeof(genv.DetectiveCleanup) == "function" then
    pcall(genv.DetectiveCleanup)
end

local function getService(serviceName)
    local service = game:GetService(serviceName)
    if typeof(cloneref) == "function" then
        local ok, cloned = pcall(cloneref, service)
        if ok and cloned then
            return cloned
        end
    end
    return service
end

local Players = getService("Players")
local Workspace = getService("Workspace")
local TweenService = getService("TweenService")
local RunService = getService("RunService")
local UserInputService = getService("UserInputService")
local VirtualUser = getService("VirtualUser")
local CoreGui = getService("CoreGui")

local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()

-- ==========================================
-- AYARLAR, FİLTRELER VE BÖLGE TANIMLARI
-- ==========================================
genv.AutoDetective = false

local CONFIG = {
    EvidenceNames = {
        "evidence", "clue", "kanit", "kanıt", "document", "dossier",
        "notebook", "file", "briefcase", "binder", "casefile", "secret",
        "files", "documents", "redfolder", "bluefolder", "intel", "recorder",
        "tape", "usb", "flashdrive", "harddrive", "phone", "laptop", "diary",
        "keycard", "accesscard", "blueprint", "ledger", "letter", "note",
        "report", "vial", "sample", "syringe", "badge", "idcard", "paper",
        "folder", "photo", "photograph", "cassette", "disk", "microfilm"
    },
    EvidencePromptKeywords = {
        "evidence", "clue", "kanıt", "kanit", "document", "file", "dossier",
        "collect evidence", "pick up evidence", "take evidence", "investigate",
        "kanıtı al", "kanıt topla", "incele"
    },
    PromptBlacklist = {
        "door", "kapı", "sit", "otur", "bed", "sleep", "uyu", "locker", "dolap",
        "hide", "saklan", "shop", "market", "buy", "satın", "equip", "armor",
        "armour", "vest", "helmet", "mask", "uniform", "suit", "guard", "boat",
        "tekne", "escape", "deliver", "submit", "deposit", "deposite", "revive",
        "carry", "taşı", "vote", "elevator", "lift", "cook", "pişir", "fry",
        "boil", "chop", "cut", "serve", "eat", "ye", "drink", "iç", "wash",
        "yıka", "burn", "yak", "incinerate", "bury", "göm", "drive",
        "passenger", "seat", "steer", "pilot"
    },
    NonEvidencePropBlacklist = {
        "coffin", "tabut", "casket", "body", "corpse", "dead", "ceset", "beden",
        "skeleton", "skull", "kafatası", "iskelet", "incinerator", "furnace",
        "crematorium", "ash", "urn", "beef", "potato", "patates", "meat", "et",
        "cooking", "stove", "ocak", "oven", "fırın", "pot", "tencere", "pan",
        "tava", "knife", "bıçak", "food", "yemek", "soup", "çorba", "stew",
        "meal", "plate", "tabak", "bowl", "kase", "fridge", "freezer",
        "buzdolabı", "sink", "lavabo", "ingredient", "malzeme", "chef", "aşçı",
        "kitchenware", "cup", "mug", "glass", "bardak", "spoon", "fork",
        "kaşık", "çatal", "bread", "ekmek", "water", "su", "cuttingboard",
        "chair", "sandalye", "trash", "garbage", "çöp"
    },
    RoomZoneKeywords = {
        "guard", "kitchen", "cafeteria", "dining", "cctv", "camera", "security",
        "coffinroom", "coffin_room", "coffin room", "morgue", "incinerator",
        "crematorium", "armor", "armory", "armoury", "weapon", "lobby",
        "mainhall", "waiting", "toilet", "bathroom", "restroom", "wc",
        "washroom", "island", "beach", "dock", "shore", "cliff", "cave",
        "office", "frontman", "vip", "control", "server", "storage", "supply",
        "janitor", "utility", "medical", "infirmary", "bunk", "dorm", "hallway",
        "evidencespawn", "cluespawn", "itemspawn"
    },
    GenericObjectNames = {
        ["part"] = true, ["meshpart"] = true, ["model"] = true, ["union"] = true,
        ["unionoperation"] = true, ["handle"] = true, ["attachment"] = true,
        ["hitbox"] = true, ["interact"] = true, ["prompt"] = true, ["basepart"] = true
    },
    BoatNames = {
        "boat", "escapeboat", "detectiveboat", "policeboat", "patrolboat",
        "rescueboat", "coastguard", "tekne", "ship", "gemi", "vessel",
        "yacht", "cruiser", "raft", "skiff", "dinghy", "ferry",
        "deliverzone", "dropoff"
    },
    DepositKeywords = {
        "deposit evidence", "deposite evidence", "deposit", "deposite",
        "deliver", "submit", "drop evidence", "place evidence", "put evidence",
        "store evidence", "teslim", "bırak"
    },
    BoatBlockedKeywords = {
        "passenger", "driver", "drive", "steer", "pilot", "sit", "otur", "seat", "vehicleseat", "door", "kapı"
    },
    TargetEvidenceCount = 8,
    MovementMode = "Tween",
    TweenSpeed = 75,
    ZoneScanRadius = 95,
    MaxUnknownPropSize = 6.5,
    RetryInteractCount = 3,
    NoclipOnMove = true,
    OffsetDistance = Vector3.new(0, 1.2, 1.2)
}

local State = {
    PatrolZones = {},
    CustomZones = {},
    LearnedEvidenceNames = {},
    LearnedMeshIds = {},
    LearnedPromptTexts = {},
    ForceWhitelistObjects = {},
    TempBlacklist = {},
    CollectedCache = {},
    Connections = {},
    CurrentCollected = 0,
    CurrentZoneIndex = 1,
    LoopRunning = false,
    IsMovingOrInteracting = false,
    WasNoclipping = false,
    ActiveTween = nil
}

local BoatMemory = {
    BoatModel = nil,
    DepositPrompt = nil,
    DepositPart = nil,
    DepositTouchPart = nil,
    DepositCFrame = nil,
    RelativeOffset = nil,
    Verified = false,
    ManualLocked = false
}

-- ==========================================
-- 1. SERVİSLER, GÜVENLİ BAĞLAM VE ÖNBELLEKLER
-- ==========================================
local Players = Players or game:GetService("Players")
local RunService = RunService or game:GetService("RunService")
local TweenService = TweenService or game:GetService("TweenService")
local Workspace = Workspace or game:GetService("Workspace")
local VirtualUser = VirtualUser or game:GetService("VirtualUser")
local HttpService = HttpService or game:GetService("HttpService")
local ReplicatedStorage = ReplicatedStorage or game:GetService("ReplicatedStorage")
local UserInputService = UserInputService or game:GetService("UserInputService")
local CoreGui = CoreGui or game:GetService("CoreGui")
local LocalPlayer = LocalPlayer or Players.LocalPlayer

local genv = genv or (typeof(getgenv) == "function" and getgenv()) or _G
CONFIG = CONFIG or {
    TargetEvidenceCount = 5,
    MovementMode = "Tween",
    TweenSpeed = 48,
    NoclipOnMove = true,
    OffsetDistance = Vector3.new(0, 2, 0),
    RetryInteractCount = 3,
    ZoneScanRadius = 65,
    MaxUnknownPropSize = 12,
    RoomZoneKeywords = {},
    BoatNames = {},
    PromptBlacklist = {},
    NonEvidencePropBlacklist = {},
    EvidenceNames = {},
    EvidencePromptKeywords = {},
    GenericObjectNames = {},
}
State = State or {}
BoatMemory = BoatMemory or {}

local function ensureWeakKeyTable(tbl)
    if type(tbl) ~= "table" then
        tbl = {}
    end
    if not getmetatable(tbl) then
        setmetatable(tbl, { __mode = "k" })
    end
    return tbl
end

State.Connections = State.Connections or {}
State.PatrolZones = State.PatrolZones or {}
State.CustomZones = State.CustomZones or {}
State.LearnedEvidenceNames = State.LearnedEvidenceNames or {}
State.LearnedMeshIds = State.LearnedMeshIds or {}
State.LearnedPromptTexts = State.LearnedPromptTexts or {}
State.ForceWhitelistObjects = ensureWeakKeyTable(State.ForceWhitelistObjects)
State.TempBlacklist = ensureWeakKeyTable(State.TempBlacklist)
State.CollectedCache = ensureWeakKeyTable(State.CollectedCache)
State.CurrentCollected = State.CurrentCollected or 0
State.CurrentZoneIndex = State.CurrentZoneIndex or 1
State.LoopRunning = false
State.PatrolToken = State.PatrolToken or 0
State.PatrolThread = nil
State.IsMovingOrInteracting = false
State.WasNoclipping = false

State.CooldownRefreshing = false
State.CooldownToken = State.CooldownToken or 0
State.CooldownThread = nil
State.CooldownMemory = State.CooldownMemory or {}
State.CooldownMemory.LearnedStages = State.CooldownMemory.LearnedStages or {}
State.CooldownEngine = State.CooldownEngine or {}
State.PatrolEngine = State.PatrolEngine or {}

State.AI = State.AI or {}
State.AI.TotalVisits = State.AI.TotalVisits or 0
State.AI.ZoneStats = State.AI.ZoneStats or {}
State.AI.ZoneNeighbors = State.AI.ZoneNeighbors or {}
State.AI.ZoneGraphVersion = State.AI.ZoneGraphVersion or 0
State.AI.BuiltGraphVersion = State.AI.BuiltGraphVersion or -1
State.AI.FeatureConfidence = State.AI.FeatureConfidence or {}
State.AI.FeatureConfidence.Mesh = State.AI.FeatureConfidence.Mesh or {}
State.AI.FeatureConfidence.Name = State.AI.FeatureConfidence.Name or {}
State.AI.FeatureConfidence.Prompt = State.AI.FeatureConfidence.Prompt or {}
State.AI.FeatureConfidence.Visual = State.AI.FeatureConfidence.Visual or {}
State.AI.FeatureTimestamps = State.AI.FeatureTimestamps or {}
State.AI.FeatureTimestamps.Mesh = State.AI.FeatureTimestamps.Mesh or {}
State.AI.FeatureTimestamps.Name = State.AI.FeatureTimestamps.Name or {}
State.AI.FeatureTimestamps.Prompt = State.AI.FeatureTimestamps.Prompt or {}
State.AI.FeatureTimestamps.Visual = State.AI.FeatureTimestamps.Visual or {}
State.AI.LiveAlerts = ensureWeakKeyTable(State.AI.LiveAlerts)
State.AI.InteractiveRegistry = ensureWeakKeyTable(State.AI.InteractiveRegistry)
State.AI.FailCounts = ensureWeakKeyTable(State.AI.FailCounts)
State.AI.RegistryPrimed = State.AI.RegistryPrimed or false
State.AI.IsBuildingZones = false
State.AI.LastGlobalDecay = State.AI.LastGlobalDecay or os.time()
State.AI.SessionStartTime = State.AI.SessionStartTime or os.time()
State.AI.MatchProfile = State.AI.MatchProfile or "Auto"
State.AI.SaveDirty = false
State.AI.SaveScheduled = false
State.AI.LastSaveTime = 0
State.AI.StorageAdapter = State.AI.StorageAdapter or nil
State.AI.TriggerStats = State.AI.TriggerStats or {
    FireSuccess = 1,
    FireFail = 0,
    HoldSuccess = 1,
    HoldFail = 0,
}

local DetectiveAI = State.AI.Engine or {}
State.AI.Engine = DetectiveAI

local AI_CONFIG = {
    ScanBatchYield = 1200,
    MaxFrameBudget = 0.004,
    ZoneMergeRadius = 28,
    LearnRadius = 30,
    MaxModelScanSize = 35,
    LiveAlertTTL = 45,
    VerticalPatrolWeight = 2.2,
    SoftTrapKeywords = { "door", "kapı", "coffin", "tabut", "stove", "ocak", "chair", "sandalye" },
    AlertScoreThreshold = 45,
}

local SCAN_CONFIG = {
    LocalSpatialThreshold = 160,
    VerifyMaxWait = 0.50,
    VerifyPollStep = 0.03,
    PrimaryTriggerWait = 0.15,
    VerticalWeight = 2.4,
    MinAIScoreForAccept = 32,
    BackoffSteps = { 8, 25, 90 },
}

local RuntimeCache = {
    CompiledKeywords = ensureWeakKeyTable({}),
    MeshIds = ensureWeakKeyTable({}),
    SavedCollision = ensureWeakKeyTable({}),
    CharParts = {},
    CharConns = {},
    CounterLabel = nil,
    ActiveMoveToken = 0,
}

local MAP_CONTAINER_KEYWORDS = {
    "map", "building", "level", "rooms", "interior", "exterior", "facility", "island", "floor", "wall", "room"
}

local PICKUP_ACTION_KEYWORDS = {
    "collect", "take", "pick up", "pickup", "grab", "search", "inspect",
    "evidence", "clue", "topla", "al", "incele", "kanıt", "ipucu"
}

-- Harici modül fonksiyonları için güvenli sarmalayıcılar
local function safeIsDepositPrompt(prompt, strict)
    if typeof(isDepositPrompt) == "function" then
        local ok, res = pcall(isDepositPrompt, prompt, strict)
        if ok then return res == true end
    end
    return false
end

local function safeScanAndMemorizeBoatDeposit()
    if typeof(scanAndMemorizeBoatDeposit) == "function" then
        local ok, res = pcall(scanAndMemorizeBoatDeposit)
        if ok then return res end
    end
    return nil
end

local function safeDepositEvidenceAtBoat()
    if typeof(depositEvidenceAtBoat) == "function" then
        local ok, err = pcall(depositEvidenceAtBoat)
        if not ok then
            warn("[DepositBoat] Hata:", err)
            return false, err
        end
        return true
    end
    return false, "depositEvidenceAtBoat tanımlı değil"
end

local function safeSealManualBoatDepositPoint()
    if typeof(sealManualBoatDepositPoint) == "function" then
        local ok, err = pcall(sealManualBoatDepositPoint)
        if not ok then
            warn("[SaveBoat] Hata:", err)
            return false
        end
        return true
    end
    return false
end

-- ==========================================
-- 2. KARAKTER, ÇARPIŞMA VE TEMEL YARDIMCILAR
-- (Tüm motorlardan önce tanımlanır - nil/scope hatasını önler)
-- ==========================================
local function rebuildCharacterPartsCache(character)
    table.clear(RuntimeCache.CharParts)
    table.clear(RuntimeCache.SavedCollision)
    if not character then return end

    for _, desc in ipairs(character:GetDescendants()) do
        if desc:IsA("BasePart") then
            table.insert(RuntimeCache.CharParts, desc)
        end
    end
end

local function restoreCharacterCollision()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return end

    if next(RuntimeCache.SavedCollision) ~= nil then
        for part, origCanCollide in pairs(RuntimeCache.SavedCollision) do
            if part and part.Parent then
                pcall(function()
                    part.CanCollide = origCanCollide
                end)
            end
        end
        table.clear(RuntimeCache.SavedCollision)
    else
        for _, part in ipairs(RuntimeCache.CharParts) do
            if part and part.Parent then
                local n = part.Name
                if n == "HumanoidRootPart" or n == "UpperTorso" or n == "LowerTorso" or n == "Torso" or n == "Head" then
                    pcall(function()
                        part.CanCollide = true
                    end)
                end
            end
        end
    end
end

local function bindCharacterListeners(character)
    for _, conn in ipairs(RuntimeCache.CharConns) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(RuntimeCache.CharConns)

    rebuildCharacterPartsCache(character)
    if not character then return end

    table.insert(RuntimeCache.CharConns, character.DescendantAdded:Connect(function(desc)
        if desc:IsA("BasePart") then
            table.insert(RuntimeCache.CharParts, desc)
        end
    end))

    table.insert(RuntimeCache.CharConns, character.DescendantRemoving:Connect(function(desc)
        if desc:IsA("BasePart") then
            RuntimeCache.SavedCollision[desc] = nil
            local idx = table.find(RuntimeCache.CharParts, desc)
            if idx then
                table.remove(RuntimeCache.CharParts, idx)
            end
        end
    end))
end

local function getCharacterParts()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return nil, nil, nil end
    local rootPart = character:FindFirstChild("HumanoidRootPart")
        or character.PrimaryPart
        or character:FindFirstChildWhichIsA("BasePart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if rootPart and humanoid and humanoid.Health > 0 then
        return character, rootPart, humanoid
    end
    return nil, nil, nil
end

local function unseatCharacter(humanoid)
    if humanoid and humanoid.Sit then
        pcall(function()
            humanoid.Sit = false
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
        task.wait(0.15)
    end
end

local function isWordByte(byteVal)
    if not byteVal then return false end
    return (byteVal >= 48 and byteVal <= 57)
        or (byteVal >= 65 and byteVal <= 90)
        or (byteVal >= 97 and byteVal <= 122)
        or byteVal == 95
        or byteVal >= 128
end

local function matchesKeyword(text, keywordList)
    if not text or text == "" or type(keywordList) ~= "table" then return false end
    local lowerText = string.lower(tostring(text))
    local textLen = #lowerText

    local compiled = RuntimeCache.CompiledKeywords[keywordList]
    if not compiled or compiled.Count ~= #keywordList then
        compiled = { Count = #keywordList, Items = {} }
        for _, kw in ipairs(keywordList) do
            if type(kw) == "string" and #kw > 0 then
                local lkw = string.lower(kw)
                local charCount = utf8.len(lkw) or #lkw
                table.insert(compiled.Items, {
                    Text = lkw,
                    Short = charCount <= 3,
                })
            end
        end
        RuntimeCache.CompiledKeywords[keywordList] = compiled
    end

    for _, item in ipairs(compiled.Items) do
        local kw = item.Text
        if item.Short then
            local searchPos = 1
            while searchPos <= textLen do
                local s, e = string.find(lowerText, kw, searchPos, true)
                if not s then break end
                local prevByte = s > 1 and string.byte(lowerText, s - 1) or nil
                local nextByte = e < textLen and string.byte(lowerText, e + 1) or nil
                if not isWordByte(prevByte) and not isWordByte(nextByte) then
                    return true
                end
                searchPos = e + 1
            end
        else
            if string.find(lowerText, kw, 1, true) then
                return true
            end
        end
    end

    return false
end

local function getSafeLookCFrame(fromPos, targetPos)
    local flatTarget = Vector3.new(targetPos.X, fromPos.Y, targetPos.Z)
    if (flatTarget - fromPos).Magnitude < 0.05 then
        return CFrame.new(fromPos)
    end
    return CFrame.lookAt(fromPos, flatTarget)
end

local function isPlayerCharacterDescendant(obj)
    local current = obj
    while current and current ~= Workspace do
        if current:IsA("Model") and Players:GetPlayerFromCharacter(current) then
            return true
        end
        current = current.Parent
    end
    return false
end

local function isRoomOrMapContainer(model)
    if not model or not model:IsA("Model") then return true end
    if model == Workspace or Players:GetPlayerFromCharacter(model) then return true end

    local lowerName = string.lower(model.Name)
    if matchesKeyword(lowerName, CONFIG.RoomZoneKeywords)
        or matchesKeyword(lowerName, MAP_CONTAINER_KEYWORDS) then
        return true
    end

    local ok, size = pcall(function() return model:GetExtentsSize() end)
    if ok and size and (size.X > 12 or size.Y > 12 or size.Z > 12) then
        return true
    end
    return false
end

local function isReasonableEvidenceSize(obj)
    local maxDim = CONFIG.MaxUnknownPropSize or 12
    if obj:IsA("BasePart") then
        local s = obj.Size
        return s.X <= maxDim and s.Y <= maxDim and s.Z <= maxDim
    elseif obj:IsA("Model") then
        local ok, s = pcall(function() return obj:GetExtentsSize() end)
        if ok and s then
            return s.X <= maxDim and s.Y <= maxDim and s.Z <= maxDim
        end
    end
    return true
end

local function resolveEvidenceRoot(interactObj)
    local parent = interactObj and interactObj.Parent
    if not parent then return nil, nil end
    if parent:IsA("Attachment") and parent.Parent then
        parent = parent.Parent
    end
    local parentModel = parent:FindFirstAncestorOfClass("Model")
    if parentModel and not isRoomOrMapContainer(parentModel) then
        return parentModel, parent
    end
    return parent, parent
end

local function getTargetCFrame(instance)
    if not instance or not instance.Parent then return nil end

    if instance:IsA("BasePart") then
        return instance.CFrame
    elseif instance:IsA("Model") then
        if instance.PrimaryPart then
            return instance.PrimaryPart.CFrame
        end
        local ok, pivot = pcall(function() return instance:GetPivot() end)
        if ok and pivot then return pivot end
        local part = instance:FindFirstChildWhichIsA("BasePart", true)
        if part then return part.CFrame end
    elseif instance:IsA("Folder") then
        local sum = Vector3.zero
        local count = 0
        for _, child in ipairs(instance:GetChildren()) do
            if child:IsA("BasePart") then
                sum += child.Position
                count += 1
            elseif child:IsA("Model") then
                local ok, pivot = pcall(function() return child:GetPivot() end)
                if ok and pivot then
                    sum += pivot.Position
                    count += 1
                end
            end
            if count >= 12 then break end
        end
        if count == 0 then
            for _, desc in ipairs(instance:GetDescendants()) do
                if desc:IsA("BasePart") then
                    sum += desc.Position
                    count += 1
                    if count >= 12 then break end
                end
            end
        end
        if count > 0 then
            return CFrame.new(sum / count)
        end
    elseif instance:IsA("Attachment") then
        return instance.WorldCFrame
    elseif instance:IsA("ProximityPrompt") or instance:IsA("ClickDetector") or instance:IsA("TouchTransmitter") then
        return getTargetCFrame(instance.Parent)
    end
    return nil
end

local function isPartOrModelVisible(obj, interactObj)
    if not obj or not obj.Parent then return false end
    if interactObj and (interactObj:IsA("ProximityPrompt") or interactObj:IsA("ClickDetector")) then
        return true
    end
    if obj:IsA("Attachment") then
        return isPartOrModelVisible(obj.Parent, interactObj)
    elseif obj:IsA("BasePart") then
        if obj:FindFirstChildWhichIsA("ProximityPrompt", true) or obj:FindFirstChildWhichIsA("ClickDetector", true) then
            return true
        end
        return obj.Transparency < 0.95
    elseif obj:IsA("Model") then
        for _, child in ipairs(obj:GetDescendants()) do
            if child:IsA("BasePart") and child.Transparency < 0.95 then
                return true
            end
        end
        return false
    end
    return true
end

local function collectMeshIds(rootObj)
    if not rootObj or not rootObj.Parent then return {} end

    local cached = RuntimeCache.MeshIds[rootObj]
    if cached and (os.clock() - cached.At) < 15 then
        return cached.Ids
    end

    local ids = {}
    local seen = {}

    local function pushId(id)
        if id and id ~= "" and not seen[id] then
            seen[id] = true
            table.insert(ids, id)
        end
    end

    if rootObj:IsA("MeshPart") then
        pushId(rootObj.MeshId)
    end

    for _, desc in ipairs(rootObj:GetDescendants()) do
        if desc:IsA("MeshPart") or desc:IsA("SpecialMesh") then
            pushId(desc.MeshId)
        end
    end

    RuntimeCache.MeshIds[rootObj] = { Ids = ids, At = os.clock() }
    return ids
end

local function matchesLearnedSignature(rootObj, anchorPart, promptText)
    if State.ForceWhitelistObjects[rootObj] or (anchorPart and State.ForceWhitelistObjects[anchorPart]) then
        return true
    end

    local rName = string.lower(rootObj.Name)
    local aName = anchorPart and string.lower(anchorPart.Name) or ""
    if State.LearnedEvidenceNames[rName] or (aName ~= "" and State.LearnedEvidenceNames[aName]) then
        return true
    end

    if promptText and promptText ~= "" then
        local lowerP = string.lower(promptText)
        for learnedTxt, _ in pairs(State.LearnedPromptTexts) do
            if string.find(lowerP, learnedTxt, 1, true) then
                return true
            end
        end
    end

    for _, mId in ipairs(collectMeshIds(rootObj)) do
        if State.LearnedMeshIds[mId] then
            return true
        end
    end

    return false
end

local function parseCounterLabel(lbl)
    if not lbl or not lbl.Parent or not lbl.Visible or lbl.Text == "" then
        return nil
    end
    local cur, max = string.match(lbl.Text, "(%d+)%s*/%s*(%d+)")
    if cur and tonumber(max) == (CONFIG.TargetEvidenceCount or 5) then
        return tonumber(cur)
    end
    return nil
end

local function getBackpackGuiCount()
    if RuntimeCache.CounterLabel then
        local cachedVal = parseCounterLabel(RuntimeCache.CounterLabel)
        if cachedVal ~= nil then
            return cachedVal
        end
        RuntimeCache.CounterLabel = nil
    end

    local pGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pGui then return nil end

    for _, lbl in ipairs(pGui:GetDescendants()) do
        if lbl:IsA("TextLabel") or lbl:IsA("TextButton") then
            local val = parseCounterLabel(lbl)
            if val ~= nil then
                RuntimeCache.CounterLabel = lbl
                return val
            end
        end
    end
    return nil
end

local function requestStreamAt(pos)
    pcall(function()
        if LocalPlayer and typeof(LocalPlayer.RequestStreamAroundAsync) == "function" then
            task.spawn(function()
                pcall(function()
                    LocalPlayer:RequestStreamAroundAsync(pos, 3)
                end)
            end)
        end
    end)
end

local function isInteractableClass(inst)
    return inst
        and (inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector") or inst:IsA("TouchTransmitter"))
end

local function collectPartInteractives(part, callback)
    if not part or not part.Parent then return end
    for _, child in ipairs(part:GetChildren()) do
        if isInteractableClass(child) then
            callback(child)
        elseif child:IsA("Attachment") then
            for _, sub in ipairs(child:GetChildren()) do
                if isInteractableClass(sub) then
                    callback(sub)
                end
            end
        end
    end
end

-- Karakter ve Noclip Dinleyicileri
if LocalPlayer then
    table.insert(State.Connections, LocalPlayer.Idled:Connect(function()
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.zero)
        end)
    end))

    if LocalPlayer.Character then
        bindCharacterListeners(LocalPlayer.Character)
    end

    table.insert(State.Connections, LocalPlayer.CharacterAdded:Connect(function(newChar)
        RuntimeCache.ActiveMoveToken += 1
        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end
        State.IsMovingOrInteracting = false
        State.WasNoclipping = false
        RuntimeCache.CounterLabel = nil

        bindCharacterListeners(newChar)

        if DetectiveAI.ResetRoundMemory then
            DetectiveAI.ResetRoundMemory(true)
        end
    end))
end

table.insert(State.Connections, RunService.Stepped:Connect(function()
    local character = LocalPlayer and LocalPlayer.Character
    if State.IsMovingOrInteracting and CONFIG.NoclipOnMove and character then
        State.WasNoclipping = true

        local root = character:FindFirstChild("HumanoidRootPart")
        if root then
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end

        if #RuntimeCache.CharParts == 0 then
            rebuildCharacterPartsCache(character)
        end

        for i = #RuntimeCache.CharParts, 1, -1 do
            local part = RuntimeCache.CharParts[i]
            if part and part.Parent then
                if part.CanCollide then
                    if RuntimeCache.SavedCollision[part] == nil then
                        RuntimeCache.SavedCollision[part] = true
                    end
                    part.CanCollide = false
                end
            else
                table.remove(RuntimeCache.CharParts, i)
            end
        end
    elseif State.WasNoclipping then
        State.WasNoclipping = false
        restoreCharacterCollision()
    end
end))

-- ==========================================
-- ARAYÜZ (GUI) OLUŞTURMA (V5 - TAM GÜNCEL)
-- ==========================================
local UI = {}
local UIState = {
    ZoneText = "Taranıyor...",
    BoatText = "Taranıyor...",
}

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SGX_DetectiveV362_" .. tostring(math.random(1000, 9999))
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
UI.ScreenGui = ScreenGui

do
    local function mountGui(gui)
        if typeof(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and hui then
                gui.Parent = hui
                return
            end
        end
        if typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then
            pcall(syn.protect_gui, gui)
        end
        local coreGuiService = CoreGui or game:GetService("CoreGui")
        local okCore = pcall(function()
            gui.Parent = coreGuiService
        end)
        if not okCore then
            gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end
    end

    mountGui(ScreenGui)
end

do
    local function mountGui(gui)
        if typeof(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and hui then
                gui.Parent = hui
                return
            end
        end
        if typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then
            pcall(syn.protect_gui, gui)
        end
        local coreGuiService = CoreGui or game:GetService("CoreGui")
        local okCore = pcall(function()
            gui.Parent = coreGuiService
        end)
        if not okCore then
            local lp = LocalPlayer or game:GetService("Players").LocalPlayer
            gui.Parent = lp:WaitForChild("PlayerGui")
        end
    end

    mountGui(ScreenGui)
end

do
    local FloatingBtn = Instance.new("TextButton")
    FloatingBtn.Size = UDim2.new(0, 46, 0, 46)
    FloatingBtn.Position = UDim2.new(0, 15, 0.5, -23)
    FloatingBtn.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
    FloatingBtn.Text = "SGX"
    FloatingBtn.TextColor3 = Color3.fromRGB(235, 64, 90)
    FloatingBtn.Font = Enum.Font.GothamBold
    FloatingBtn.TextSize = 14
    FloatingBtn.Parent = ScreenGui
    FloatingBtn.ZIndex = 10
    Instance.new("UICorner", FloatingBtn).CornerRadius = UDim.new(1, 0)

    local FloatStroke = Instance.new("UIStroke")
    FloatStroke.Color = Color3.fromRGB(235, 64, 90)
    FloatStroke.Thickness = 1.5
    FloatStroke.Parent = FloatingBtn
    UI.FloatingBtn = FloatingBtn

    local MainFrame = Instance.new("Frame")
    MainFrame.Size = UDim2.new(0, 340, 0, 420)
    MainFrame.Position = UDim2.new(0.5, -170, 0.16, 0)
    MainFrame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
    MainFrame.BorderSizePixel = 0
    MainFrame.Active = true
    MainFrame.Visible = true
    MainFrame.Parent = ScreenGui
    Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 10)

    local MainStroke = Instance.new("UIStroke")
    MainStroke.Color = Color3.fromRGB(235, 64, 90)
    MainStroke.Thickness = 1.5
    MainStroke.Parent = MainFrame
    UI.MainFrame = MainFrame

    -- FloatingBtn sürükle / tıkla
    local dragFloatToggle, dragFloatMoved, dragFloatInput, dragFloatStart, floatStartPos
    table.insert(State.Connections, FloatingBtn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragFloatToggle = true
            dragFloatMoved = false
            dragFloatStart = input.Position
            floatStartPos = FloatingBtn.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragFloatToggle = false
                    if not dragFloatMoved then
                        MainFrame.Visible = not MainFrame.Visible
                    end
                end
            end)
        end
    end))

    table.insert(State.Connections, FloatingBtn.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragFloatInput = input
        end
    end))

    table.insert(State.Connections, UserInputService.InputChanged:Connect(function(input)
        if input == dragFloatInput and dragFloatToggle then
            local delta = input.Position - dragFloatStart
            if delta.Magnitude > 8 then
                dragFloatMoved = true
                FloatingBtn.Position = UDim2.new(
                    floatStartPos.X.Scale,
                    floatStartPos.X.Offset + delta.X,
                    floatStartPos.Y.Scale,
                    floatStartPos.Y.Offset + delta.Y
                )
            end
        end
    end))

    local TopBar = Instance.new("Frame")
    TopBar.Size = UDim2.new(1, 0, 0, 36)
    TopBar.BackgroundColor3 = Color3.fromRGB(30, 33, 42)
    TopBar.BorderSizePixel = 0
    TopBar.Parent = MainFrame
    Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 10)

    local TitleLabel = Instance.new("TextLabel")
    TitleLabel.Size = UDim2.new(1, -75, 1, 0)
    TitleLabel.Position = UDim2.new(0, 12, 0, 0)
    TitleLabel.BackgroundTransparency = 1
    TitleLabel.Text = "SQUID GAME X | Dedektif V3.6.5"
    TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    TitleLabel.Font = Enum.Font.GothamBold
    TitleLabel.TextSize = 12
    TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
    TitleLabel.Parent = TopBar

    local MinBtn = Instance.new("TextButton")
    MinBtn.Size = UDim2.new(0, 26, 0, 26)
    MinBtn.Position = UDim2.new(1, -59, 0, 5)
    MinBtn.BackgroundColor3 = Color3.fromRGB(60, 115, 200)
    MinBtn.Text = "-"
    MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    MinBtn.Font = Enum.Font.GothamBold
    MinBtn.TextSize = 16
    MinBtn.Parent = TopBar
    Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)
    UI.MinBtn = MinBtn

    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Size = UDim2.new(0, 26, 0, 26)
    CloseBtn.Position = UDim2.new(1, -31, 0, 5)
    CloseBtn.BackgroundColor3 = Color3.fromRGB(210, 50, 70)
    CloseBtn.Text = "X"
    CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    CloseBtn.Font = Enum.Font.GothamBold
    CloseBtn.TextSize = 12
    CloseBtn.Parent = TopBar
    Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)
    UI.CloseBtn = CloseBtn

    -- TopBar sürükleme
    local dragging, dragInput, dragStart, startPos
    table.insert(State.Connections, TopBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = MainFrame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end))

    table.insert(State.Connections, TopBar.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end))

    table.insert(State.Connections, UserInputService.InputChanged:Connect(function(input)
        if input == dragInput and dragging then
            local delta = input.Position - dragStart
            MainFrame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end))

    local StatusBox = Instance.new("Frame")
    StatusBox.Size = UDim2.new(1, -24, 0, 74)
    StatusBox.Position = UDim2.new(0, 12, 0, 44)
    StatusBox.BackgroundColor3 = Color3.fromRGB(28, 31, 40)
    StatusBox.BorderSizePixel = 0
    StatusBox.Parent = MainFrame
    Instance.new("UICorner", StatusBox).CornerRadius = UDim.new(0, 8)

    local StatusLabel = Instance.new("TextLabel")
    StatusLabel.Size = UDim2.new(1, -16, 0, 22)
    StatusLabel.Position = UDim2.new(0, 8, 0, 4)
    StatusLabel.BackgroundTransparency = 1
    StatusLabel.Text = "Durum: Hazır"
    StatusLabel.TextColor3 = Color3.fromRGB(185, 195, 215)
    StatusLabel.Font = Enum.Font.GothamMedium
    StatusLabel.TextSize = 11
    StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
    StatusLabel.TextTruncate = Enum.TextTruncate.AtEnd
    StatusLabel.Parent = StatusBox
    UI.StatusLabel = StatusLabel

    local ZoneLabel = Instance.new("TextLabel")
    ZoneLabel.Size = UDim2.new(1, -16, 0, 20)
    ZoneLabel.Position = UDim2.new(0, 8, 0, 26)
    ZoneLabel.BackgroundTransparency = 1
    ZoneLabel.Text = "Bölge: Taranıyor... | Tekne: Taranıyor..."
    ZoneLabel.TextColor3 = Color3.fromRGB(130, 200, 255)
    ZoneLabel.Font = Enum.Font.Gotham
    ZoneLabel.TextSize = 11
    ZoneLabel.TextXAlignment = Enum.TextXAlignment.Left
    ZoneLabel.TextTruncate = Enum.TextTruncate.AtEnd
    ZoneLabel.Parent = StatusBox
    UI.ZoneLabel = ZoneLabel

    local CounterLabel = Instance.new("TextLabel")
    CounterLabel.Size = UDim2.new(1, -16, 0, 22)
    CounterLabel.Position = UDim2.new(0, 8, 0, 48)
    CounterLabel.BackgroundTransparency = 1
    CounterLabel.Text = string.format("Doğrulanmış Kanıt: 0 / %d", CONFIG.TargetEvidenceCount)
    CounterLabel.TextColor3 = Color3.fromRGB(255, 205, 85)
    CounterLabel.Font = Enum.Font.GothamBold
    CounterLabel.TextSize = 12
    CounterLabel.TextXAlignment = Enum.TextXAlignment.Left
    CounterLabel.Parent = StatusBox
    UI.CounterLabel = CounterLabel

    local function makeBtn(props)
        local btn = Instance.new("TextButton")
        btn.Size = props.Size
        btn.Position = props.Position
        btn.BackgroundColor3 = props.Color
        btn.Text = props.Text
        btn.TextColor3 = props.TextColor or Color3.fromRGB(255, 255, 255)
        btn.Font = props.Font or Enum.Font.GothamBold
        btn.TextSize = props.TextSize or 11
        btn.AutoButtonColor = true
        btn.Parent = MainFrame
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, props.Radius or 6)
        return btn
    end

    UI.ToggleBtn = makeBtn({
        Size = UDim2.new(1, -24, 0, 36),
        Position = UDim2.new(0, 12, 0, 126),
        Color = Color3.fromRGB(46, 170, 95),
        Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT",
        TextSize = 12,
        Radius = 8,
    })

    UI.ModeBtn = makeBtn({
        Size = UDim2.new(0.62, -16, 0, 32),
        Position = UDim2.new(0, 12, 0, 168),
        Color = Color3.fromRGB(45, 50, 64),
        Text = "Hareket: Tween (Akıcı)",
        TextColor = Color3.fromRGB(230, 235, 245),
        Font = Enum.Font.GothamMedium,
        Radius = 8,
    })

    UI.NoclipBtn = makeBtn({
        Size = UDim2.new(0.38, -14, 0, 32),
        Position = UDim2.new(0.62, 2, 0, 168),
        Color = Color3.fromRGB(46, 145, 95),
        Text = "Noclip: AÇIK",
        Radius = 8,
    })

    UI.AddZoneBtn = makeBtn({
        Size = UDim2.new(0.5, -15, 0, 32),
        Position = UDim2.new(0, 12, 0, 206),
        Color = Color3.fromRGB(55, 110, 175),
        Text = "+ Burayı Bölge Ekle",
    })

    UI.LearnBtn = makeBtn({
        Size = UDim2.new(0.5, -15, 0, 32),
        Position = UDim2.new(0.5, 3, 0, 206),
        Color = Color3.fromRGB(165, 95, 45),
        Text = "Yakındaki Kanıtı Öğren",
    })

    UI.MinusBtn = makeBtn({
        Size = UDim2.new(0, 38, 0, 32),
        Position = UDim2.new(0, 12, 0, 244),
        Color = Color3.fromRGB(52, 57, 72),
        Text = "-1",
        TextSize = 12,
    })

    UI.PlusBtn = makeBtn({
        Size = UDim2.new(0, 38, 0, 32),
        Position = UDim2.new(0, 56, 0, 244),
        Color = Color3.fromRGB(52, 57, 72),
        Text = "+1",
        TextSize = 12,
    })

    UI.GoBoatBtn = makeBtn({
        Size = UDim2.new(1, -112, 0, 32),
        Position = UDim2.new(0, 100, 0, 244),
        Color = Color3.fromRGB(60, 115, 200),
        Text = "Tekneye Şimdi Teslim Et",
    })

    UI.SaveBoatBtn = makeBtn({
        Size = UDim2.new(1, -24, 0, 30),
        Position = UDim2.new(0, 12, 0, 282),
        Color = Color3.fromRGB(32, 138, 150),
        Text = "Tekne / Deposit Konumu Kaydet",
    })

    UI.RebuildZonesBtn = makeBtn({
        Size = UDim2.new(1, -24, 0, 30),
        Position = UDim2.new(0, 12, 0, 318),
        Color = Color3.fromRGB(65, 55, 85),
        Text = "Oda / Bölge Listesini Yeniden Tara",
        TextColor3 = Color3.fromRGB(235, 235, 245),
        Font = Enum.Font.GothamMedium,
    })

    UI.CooldownBtn = makeBtn({
        Size = UDim2.new(0.64, -15, 0, 30),
        Position = UDim2.new(0, 12, 0, 354),
        Color = Color3.fromRGB(130, 75, 195),
        Text = "Cooldown Tazele",
    })

    UI.SaveElevatorBtn = makeBtn({
        Size = UDim2.new(0.36, -15, 0, 30),
        Position = UDim2.new(0.64, 3, 0, 354),
        Color = Color3.fromRGB(78, 62, 118),
        Text = "Asansör Kaydet",
        TextColor3 = Color3.fromRGB(235, 235, 245),
        TextSize = 10,
    })

    local FooterLabel = Instance.new("TextLabel")
    FooterLabel.Size = UDim2.new(1, -24, 0, 20)
    FooterLabel.Position = UDim2.new(0, 12, 0, 390)
    FooterLabel.BackgroundTransparency = 1
    FooterLabel.Text = "SGX İkonuyla veya [RightCtrl] ile Gizle/Aç"
    FooterLabel.TextColor3 = Color3.fromRGB(120, 130, 145)
    FooterLabel.Font = Enum.Font.Gotham
    FooterLabel.TextSize = 11
    FooterLabel.Parent = MainFrame
end

local function updateUIStatus(text)
    if UI.StatusLabel and UI.StatusLabel.Parent then
        UI.StatusLabel.Text = "Durum: " .. tostring(text)
    end
end

local function updateUIZone(text)
    if text ~= nil then
        UIState.ZoneText = tostring(text)
    end
    if UI.ZoneLabel and UI.ZoneLabel.Parent then
        UI.ZoneLabel.Text = "Bölge: " .. UIState.ZoneText .. " | Tekne: " .. UIState.BoatText
    end
end

local function updateUIBoat(text)
    if text ~= nil then
        UIState.BoatText = tostring(text)
    end
    if UI.ZoneLabel and UI.ZoneLabel.Parent then
        UI.ZoneLabel.Text = "Bölge: " .. UIState.ZoneText .. " | Tekne: " .. UIState.BoatText
    end
end

local function updateUICounter(count)
    State.CurrentCollected = count
    if UI.CounterLabel and UI.CounterLabel.Parent then
        UI.CounterLabel.Text = string.format("Doğrulanmış Kanıt: %d / %d", State.CurrentCollected, CONFIG.TargetEvidenceCount)
    end
end

-- ==========================================
-- ORTAK YARDIMCILAR & BAĞIMSIZ HAREKET MOTORU
-- ==========================================
State.Shared = State.Shared or {}
do
    local PlayersService = game:GetService("Players")
    local TweenServiceLocal = game:GetService("TweenService")
    local WorkspaceLocal = Workspace or game:GetService("Workspace")

    function State.Shared.GetCharParts()
        local lp = LocalPlayer or PlayersService.LocalPlayer
        local character = lp and lp.Character
        local rootPart = nil
        local humanoid = nil

        if typeof(getCharacterParts) == "function" then
            local ok, a, b, c = pcall(getCharacterParts)
            if ok then
                if typeof(b) == "Instance" and b:IsA("BasePart") then
                    rootPart = b
                end
                if typeof(c) == "Instance" and c:IsA("Humanoid") then
                    humanoid = c
                elseif typeof(a) == "Instance" then
                    if a:IsA("Humanoid") then
                        humanoid = a
                    elseif a:IsA("Model") then
                        character = a
                    end
                end
            end
        end

        if character then
            if not rootPart then
                rootPart = character:FindFirstChild("HumanoidRootPart")
                    or character.PrimaryPart
                    or character:FindFirstChildWhichIsA("BasePart")
            end
            if not humanoid then
                humanoid = character:FindFirstChildOfClass("Humanoid")
            end
        end

        return character, rootPart, humanoid
    end

    function State.Shared.IsPlayerDescendant(inst)
        if not inst then return false end
        local cur = inst
        while cur and cur ~= WorkspaceLocal do
            if cur:IsA("Model") and PlayersService:GetPlayerFromCharacter(cur) then
                return true
            end
            cur = cur.Parent
        end
        return false
    end

    function State.Shared.GetTargetCFrame(inst, allowDeepSearch)
        if not inst or not inst.Parent then return nil end
        if inst:IsA("BasePart") then
            return inst.CFrame
        elseif inst:IsA("Attachment") then
            return inst.WorldCFrame
        elseif inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector") then
            return State.Shared.GetTargetCFrame(inst.Parent, false)
        elseif inst:IsA("Model") then
            if inst.PrimaryPart then
                return inst.PrimaryPart.CFrame
            end
            local ok, pivot = pcall(function() return inst:GetPivot() end)
            if ok and pivot and pivot.Position.Magnitude > 0.01 then
                return pivot
            end
            if allowDeepSearch then
                local part = inst:FindFirstChildWhichIsA("BasePart", true)
                return part and part.CFrame or nil
            end
        elseif allowDeepSearch then
            local part = inst:FindFirstChildWhichIsA("BasePart", true)
            return part and part.CFrame or nil
        end
        return nil
    end

    function State.Shared.SetNoclip(enabled)
        if not CONFIG.NoclipOnMove then return end
        local character = State.Shared.GetCharParts()
        if not character then return end
        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") then
                pcall(function() part.CanCollide = not enabled end)
            end
        end
    end

    function State.Shared.UnseatIfNeeded()
        local _, rootPart, humanoid = State.Shared.GetCharParts()
        if humanoid and (humanoid.Sit or humanoid.SeatPart) then
            pcall(function()
                humanoid.Sit = false
                humanoid.Jump = true
            end)
            task.wait(0.22)
            if rootPart and rootPart.Parent then
                pcall(function()
                    rootPart.CFrame = rootPart.CFrame + Vector3.new(0, 2.5, 0)
                end)
            end
            task.wait(0.1)
        end
    end

    function State.Shared.MoveTo(targetCF, offsetVec, checkAliveFn)
        if not targetCF then return false end
        if checkAliveFn and not checkAliveFn() then return false end

        local _, rootPart, humanoid = State.Shared.GetCharParts()
        if not rootPart or not rootPart.Parent then return false end

        if humanoid and (humanoid.Sit or humanoid.SeatPart) then
            State.Shared.UnseatIfNeeded()
        end

        local goalPos = targetCF.Position + (offsetVec or Vector3.new(0, 1.5, 0))
        local goalCF = CFrame.new(goalPos)
        local dist = (rootPart.Position - goalPos).Magnitude

        State.IsMovingOrInteracting = true
        State.Shared.SetNoclip(true)

        if CONFIG.MovementMode == "Teleport" or dist <= 2.5 then
            pcall(function()
                rootPart.CFrame = goalCF
                rootPart.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            end)
            State.IsMovingOrInteracting = false
            return (not checkAliveFn) or checkAliveFn()
        end

        local speed = tonumber(CONFIG.TweenSpeed) or tonumber(CONFIG.MoveSpeed) or 52
        if speed < 12 then speed = 52 end
        local duration = math.clamp(dist / speed, 0.12, 9.0)

        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end

        local tweenDone = false
        local tween = TweenServiceLocal:Create(
            rootPart,
            TweenInfo.new(duration, Enum.EasingStyle.Linear),
            { CFrame = goalCF }
        )
        State.ActiveTween = tween

        local doneConn = tween.Completed:Connect(function()
            tweenDone = true
        end)
        tween:Play()

        local deadline = os.clock() + duration + 0.7
        while not tweenDone and os.clock() < deadline do
            if (checkAliveFn and not checkAliveFn()) or not rootPart.Parent then
                pcall(function() tween:Cancel() end)
                break
            end
            if CONFIG.NoclipOnMove then
                State.Shared.SetNoclip(true)
            end
            task.wait(0.05)
        end

        pcall(function() doneConn:Disconnect() end)
        if State.ActiveTween == tween then
            State.ActiveTween = nil
        end

        if rootPart.Parent and ((not checkAliveFn) or checkAliveFn()) then
            pcall(function()
                rootPart.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            end)
        end

        State.IsMovingOrInteracting = false
        return (not checkAliveFn) or checkAliveFn()
    end
end

-- ==========================================
-- DERİN TEKNE & TESLİMAT MOTORU (V5)
-- (Sürüş, kabin içi, dinamik ofset, 8/8 garanti teslimat)
-- ==========================================
State.BoatEngine = State.BoatEngine or {}
State.BoatWatcherActive = true

do
    local WorkspaceLocal = Workspace or game:GetService("Workspace")
    local PlayersService = game:GetService("Players")

    local BOAT_KEYWORDS = { "boat", "ship", "yacht", "raft", "ferry", "vessel", "jetski", "dinghy", "detectiveboat", "coastguard" }
    local DEPOSIT_KEYWORDS = { "deposit", "deliver", "evidence", "place", "drop", "submit", "put", "stash", "turn in", "dropoff", "crate", "box", "container", "bag", "chest", "case", "kanit", "teslim" }
    local REJECT_DEPOSIT_KEYWORDS = { "sit", "drive", "steer", "pilot", "seat", "exit", "leave", "horn", "light", "anchor", "open door", "close door", "lobby", "facility" }

    local isDepositing = false
    local lastMapScanAt = 0

    local function hasKeyword(str, list)
        if not str or str == "" then return false end
        local low = string.lower(str)
        for _, kw in ipairs(list) do
            if string.find(low, kw, 1, true) then
                return true
            end
        end
        return false
    end

    local function promptText(inst)
        if inst:IsA("ProximityPrompt") then
            return string.lower((inst.ActionText or "") .. " " .. (inst.ObjectText or "") .. " " .. (inst.Name or ""))
        end
        return string.lower(inst.Name or "")
    end

    local function findBoatModelFromPart(part)
        if not part or not part.Parent then return nil end
        local cur = part
        local bestModel = nil
        local depth = 0
        while cur and cur ~= WorkspaceLocal and depth < 8 do
            depth = depth + 1
            if cur:IsA("Model") and not PlayersService:GetPlayerFromCharacter(cur) then
                if hasKeyword(cur.Name, BOAT_KEYWORDS) or cur:FindFirstChildWhichIsA("VehicleSeat", true) then
                    return cur
                end
                if not bestModel then
                    bestModel = cur
                end
            end
            cur = cur.Parent
        end
        return bestModel
    end

    local function pickBoatReferencePart(model, fallbackPart)
        if model and model.Parent then
            if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
                return model.PrimaryPart
            end
            local vs = model:FindFirstChildWhichIsA("VehicleSeat", true)
            if vs then return vs end
            if fallbackPart and fallbackPart:IsA("BasePart") and fallbackPart:IsDescendantOf(model) then
                return fallbackPart
            end
            return model:FindFirstChildWhichIsA("BasePart", true)
        end
        return (fallbackPart and fallbackPart:IsA("BasePart")) and fallbackPart or nil
    end

    local function scanBoatInteractablesOnModel(model)
        if not model or not model.Parent then return nil, nil end
        local bestPrompt = nil
        local bestScore = -1
        local bestTouch = nil

        for _, desc in ipairs(model:GetDescendants()) do
            if desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
                local txt = promptText(desc)
                local pName = desc.Parent and string.lower(desc.Parent.Name) or ""
                local combined = txt .. " " .. pName
                if not hasKeyword(combined, REJECT_DEPOSIT_KEYWORDS) then
                    local score = 1
                    if hasKeyword(combined, DEPOSIT_KEYWORDS) then
                        score = 10
                    elseif desc:IsA("ProximityPrompt") and desc.Enabled then
                        score = 3
                    end
                    if score > bestScore then
                        bestScore = score
                        bestPrompt = desc
                    end
                end
            elseif desc:IsA("TouchTransmitter") and desc.Parent and desc.Parent:IsA("BasePart") then
                local pName = string.lower(desc.Parent.Name)
                if hasKeyword(pName, DEPOSIT_KEYWORDS) or not bestTouch then
                    bestTouch = desc.Parent
                end
            end
        end

        return bestPrompt, bestTouch
    end

    -- Oyuncunun sürdüğü veya üstünde durduğu tekneyi anında tespit eder
    local function detectBoatUnderPlayer(strictBoatCheck)
        local character, rootPart, humanoid = State.Shared.GetCharParts()
        if not rootPart then return nil, nil end

        -- 1) Tekne koltuğunda oturuyorsa / sürüyorsa
        if humanoid and humanoid.SeatPart and humanoid.SeatPart.Parent then
            local seat = humanoid.SeatPart
            local model = findBoatModelFromPart(seat)
            local isBoatLike = seat:IsA("VehicleSeat")
                or (model and (hasKeyword(model.Name, BOAT_KEYWORDS) or model:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil))
            if isBoatLike or not strictBoatCheck then
                return model, pickBoatReferencePart(model, seat)
            end
        end

        -- 2) Ayak altı raycast (teknenin içinde ayakta duruyorsa)
        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.FilterDescendantsInstances = character and { character } or {}

        local hit = WorkspaceLocal:Raycast(rootPart.Position + Vector3.new(0, 1, 0), Vector3.new(0, -16, 0), rayParams)
        if hit and hit.Instance and hit.Instance:IsA("BasePart") and hit.Instance ~= WorkspaceLocal.Terrain then
            local model = findBoatModelFromPart(hit.Instance)
            local isBoatLike = (model and (hasKeyword(model.Name, BOAT_KEYWORDS) or model:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil))
                or hasKeyword(hit.Instance.Name, BOAT_KEYWORDS)
                or (not hit.Instance.Anchored)
            if isBoatLike then
                return model, pickBoatReferencePart(model, hit.Instance)
            end
        end

        return nil, nil
    end

    local function bindBoatMemory(model, refPart, standCF, manualLock, sourceTag)
        local ref = refPart or pickBoatReferencePart(model, nil)
        if model and model.Parent then
            BoatMemory.BoatModel = model
        end
        if ref and ref.Parent then
            BoatMemory.RefPart = ref
            BoatMemory.DepositPart = ref
            if standCF then
                BoatMemory.RelativeOffset = ref.CFrame:ToObjectSpace(standCF)
                BoatMemory.DepositCFrame = standCF
            else
                BoatMemory.RelativeOffset = BoatMemory.RelativeOffset or CFrame.new(0, 4.5, 0)
                BoatMemory.DepositCFrame = ref.CFrame:ToWorldSpace(BoatMemory.RelativeOffset)
            end
        elseif standCF then
            BoatMemory.DepositCFrame = standCF
        end

        if model then
            local prompt, touchPart = scanBoatInteractablesOnModel(model)
            if prompt then BoatMemory.DepositPrompt = prompt end
            if touchPart then BoatMemory.DepositTouchPart = touchPart end
        end

        BoatMemory.Verified = true
        BoatMemory.LastDetectSource = sourceTag or "Otomatik"
        if manualLock then
            BoatMemory.ManualLocked = true
            updateUIBoat("Kayıtlı (Kilitli)")
        else
            updateUIBoat("Hazır (" .. tostring(BoatMemory.LastDetectSource) .. ")")
        end
    end

    -- Tekne hareket etse bile güncel dünya CFrame'ini hesaplar
    function State.BoatEngine.GetLiveDepositCFrame()
        if BoatMemory.DepositPrompt and BoatMemory.DepositPrompt.Parent then
            local pcf = State.Shared.GetTargetCFrame(BoatMemory.DepositPrompt, false)
            if pcf then return pcf end
        end

        if BoatMemory.DepositTouchPart and BoatMemory.DepositTouchPart.Parent then
            return BoatMemory.DepositTouchPart.CFrame
        end

        if BoatMemory.RefPart and BoatMemory.RefPart.Parent then
            if BoatMemory.RelativeOffset then
                return BoatMemory.RefPart.CFrame:ToWorldSpace(BoatMemory.RelativeOffset)
            end
            return BoatMemory.RefPart.CFrame + Vector3.new(0, 4, 0)
        end

        if BoatMemory.DepositPart and BoatMemory.DepositPart.Parent then
            if BoatMemory.RelativeOffset then
                return BoatMemory.DepositPart.CFrame:ToWorldSpace(BoatMemory.RelativeOffset)
            end
            return BoatMemory.DepositPart.CFrame + Vector3.new(0, 4, 0)
        end

        if BoatMemory.BoatModel and BoatMemory.BoatModel.Parent then
            local mcf = State.Shared.GetTargetCFrame(BoatMemory.BoatModel, true)
            if mcf then return mcf + Vector3.new(0, 4, 0) end
        end

        return BoatMemory.DepositCFrame
    end

    -- Haritada tekneyi donma yapmadan tarar
    function State.BoatEngine.ScanBoat(forceMapScan)
        -- 1) Önce oyuncunun sürdüğü / içinde durduğu tekneye bak
        local underModel, underRef = detectBoatUnderPlayer(true)
        if underModel or underRef then
            local _, rootPart = State.Shared.GetCharParts()
            if not BoatMemory.ManualLocked then
                bindBoatMemory(underModel, underRef, rootPart and rootPart.CFrame or nil, false, "Sürüş/İçinde")
            elseif underRef and (not BoatMemory.RefPart or not BoatMemory.RefPart.Parent) then
                BoatMemory.BoatModel = underModel or BoatMemory.BoatModel
                BoatMemory.RefPart = underRef
                BoatMemory.DepositPart = underRef
                updateUIBoat("Kayıtlı (Dinamik)")
            end
            return true
        end

        -- 2) Zaten geçerli bir kayıt varsa koru
        if State.BoatEngine.GetLiveDepositCFrame() then
            updateUIBoat(BoatMemory.ManualLocked and "Kayıtlı (Kilitli)" or ("Hazır (" .. tostring(BoatMemory.LastDetectSource or "Hafıza") .. ")"))
            return true
        end

        -- 3) Harita taraması (sık çağrıyı engelle)
        local now = os.clock()
        if not forceMapScan and (now - lastMapScanAt) < 7 then
            return false
        end
        lastMapScanAt = now

        local _, rootPart = State.Shared.GetCharParts()
        local playerPos = rootPart and rootPart.Position or Vector3.new(0, 0, 0)
        local descendants = WorkspaceLocal:GetDescendants()

        local bestModel, bestRef, bestPrompt, bestTouch = nil, nil, nil, nil
        local bestScore = -1
        local bestDist = math.huge

        for i = 1, #descendants do
            if i % 450 == 0 then
                task.wait()
            end
            local obj = descendants[i]
            if obj and obj.Parent and not State.Shared.IsPlayerDescendant(obj) then
                if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
                    local txt = promptText(obj)
                    local pName = obj.Parent and string.lower(obj.Parent.Name) or ""
                    local combined = txt .. " " .. pName
                    if hasKeyword(combined, DEPOSIT_KEYWORDS) and not hasKeyword(combined, REJECT_DEPOSIT_KEYWORDS) then
                        local cf = State.Shared.GetTargetCFrame(obj, false)
                        if cf then
                            local score = 100
                            local dist = (cf.Position - playerPos).Magnitude
                            if score > bestScore or (score == bestScore and dist < bestDist) then
                                bestScore = score
                                bestDist = dist
                                bestPrompt = obj
                                bestModel = findBoatModelFromPart(obj.Parent)
                                bestRef = pickBoatReferencePart(bestModel, obj.Parent:IsA("BasePart") and obj.Parent or nil)
                            end
                        end
                    end
                elseif obj:IsA("VehicleSeat") then
                    local model = findBoatModelFromPart(obj)
                    local isNamedBoat = (model and hasKeyword(model.Name, BOAT_KEYWORDS)) or hasKeyword(obj.Name, BOAT_KEYWORDS)
                    local score = isNamedBoat and 80 or 55
                    local dist = (obj.Position - playerPos).Magnitude
                    if score > bestScore or (score == bestScore and dist < bestDist) then
                        bestScore = score
                        bestDist = dist
                        bestModel = model
                        bestRef = obj
                    end
                elseif obj:IsA("Model") and hasKeyword(obj.Name, BOAT_KEYWORDS) then
                    local ref = pickBoatReferencePart(obj, nil)
                    if ref then
                        local score = 65
                        local dist = (ref.Position - playerPos).Magnitude
                        if score > bestScore or (score == bestScore and dist < bestDist) then
                            bestScore = score
                            bestDist = dist
                            bestModel = obj
                            bestRef = ref
                        end
                    end
                end
            end
        end

        if bestPrompt or bestRef or bestModel then
            if bestPrompt then BoatMemory.DepositPrompt = bestPrompt end
            if bestTouch then BoatMemory.DepositTouchPart = bestTouch end
            local cf = bestPrompt and State.Shared.GetTargetCFrame(bestPrompt, false)
                or (bestRef and (bestRef.CFrame + Vector3.new(0, 4, 0)))
            bindBoatMemory(bestModel, bestRef, cf, false, "Harita")
            return true
        end

        updateUIBoat("Bulunamadı (Bin / Kaydet)")
        return false
    end

    -- 'Tekne / Deposit Konumu Kaydet' butonu - HER KOŞULDA KESİN KAYDEDER
    function State.BoatEngine.SealManualPoint()
        local _, rootPart = State.Shared.GetCharParts()
        if not rootPart then
            updateUIStatus("Karakter hazır değil, tekne kaydedilemedi.")
            return false
        end

        -- Sürüşte veya teknenin içindeyken dinamik parça yakala
        local model, refPart = detectBoatUnderPlayer(false)

        -- Yakın çevrede (25 stud) tekne/VehicleSeat varsa ona da bağla
        if not refPart then
            local overlap = OverlapParams.new()
            overlap.FilterType = Enum.RaycastFilterType.Exclude
            local character = State.Shared.GetCharParts()
            overlap.FilterDescendantsInstances = character and { character } or {}
            local ok, parts = pcall(function()
                return WorkspaceLocal:GetPartBoundsInRadius(rootPart.Position, 25, overlap)
            end)
            if ok and parts then
                for _, part in ipairs(parts) do
                    if part and part.Parent and not State.Shared.IsPlayerDescendant(part) then
                        if part:IsA("VehicleSeat") or hasKeyword(part.Name, BOAT_KEYWORDS) then
                            model = findBoatModelFromPart(part)
                            refPart = pickBoatReferencePart(model, part)
                            break
                        end
                    end
                end
            end
        end

        -- Eski üst fonksiyon varsa sessizce çağır ama başarısız olsa bile kendi kaydımızı uygula
        if typeof(sealManualBoatDepositPoint) == "function" then
            pcall(sealManualBoatDepositPoint)
        end

        bindBoatMemory(model, refPart, rootPart.CFrame, true, refPart and "Dinamik Kilit" or "Sabit Kilit")

        if refPart then
            updateUIStatus("Tekne kilitlendi (hareket etse de takip edilir)!")
        else
            updateUIStatus("Mevcut konum Tekne/Deposit noktası olarak kilitlendi!")
        end
        return true
    end

    local function triggerSingleDepositInteract(inst)
        if not inst or not inst.Parent then return false end
        local cf = State.Shared.GetTargetCFrame(inst, false)
        local _, rootPart = State.Shared.GetCharParts()
        if cf and rootPart and (rootPart.Position - cf.Position).Magnitude > 8 then
            State.Shared.MoveTo(cf, Vector3.new(0, 1.5, 0), nil)
            task.wait(0.15)
        end

        if inst:IsA("ProximityPrompt") then
            local origLOS, origDist
            pcall(function()
                origLOS = inst.RequiresLineOfSight
                origDist = inst.MaxActivationDistance
                inst.RequiresLineOfSight = false
                inst.MaxActivationDistance = math.max(origDist, 20)
            end)

            local fired = false
            local c1 = inst.Triggered:Connect(function(plr)
                if not LocalPlayer or plr == LocalPlayer then fired = true end
            end)

            if typeof(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, inst)
                task.wait(0.28)
            end

            if not fired and inst.Parent and inst.Enabled then
                local hold = inst.HoldDuration or 0
                pcall(function() inst:InputHoldBegin() end)
                task.wait(math.max(hold + 0.2, 0.25))
                pcall(function() inst:InputHoldEnd() end)
                task.wait(0.22)
            end

            pcall(function() c1:Disconnect() end)
            pcall(function()
                if inst and inst.Parent and origLOS ~= nil then
                    inst.RequiresLineOfSight = origLOS
                    inst.MaxActivationDistance = origDist
                end
            end)
            return true
        elseif inst:IsA("ClickDetector") then
            if typeof(fireclickdetector) == "function" then
                pcall(fireclickdetector, inst)
                task.wait(0.25)
                return true
            end
        end
        return false
    end

    -- 8/8 veya manuel 'Tekneye Şimdi Teslim Et' aksiyonu
    function State.BoatEngine.DepositAtBoat(fromAutoLoop)
        if isDepositing then return false end
        isDepositing = true

        local ok, result = pcall(function()
            local liveCF = State.BoatEngine.GetLiveDepositCFrame()
            if not liveCF then
                updateUIStatus("Tekne aranıyor...")
                State.BoatEngine.ScanBoat(true)
                liveCF = State.BoatEngine.GetLiveDepositCFrame()
            end

            if not liveCF then
                updateUIStatus("Tekne bulunamadı! Tekneye binin veya 'Tekne Kaydet'e basın.")
                updateUIBoat("Bulunamadı!")
                return false
            end

            local startCount = State.CurrentCollected
            updateUIStatus("Tekneye gidiliyor...")
            State.Shared.UnseatIfNeeded()

            local checkAlive = function()
                if fromAutoLoop then
                    return genv.AutoDetective == true
                end
                return true
            end

            local arrived = State.Shared.MoveTo(liveCF, Vector3.new(0, 2.0, 0), checkAlive)
            if not arrived then return false end

            task.wait(0.35)
            updateUIStatus("Teknede teslimat noktası taranıyor...")

            local _, rootPart = State.Shared.GetCharParts()
            if not rootPart then return false end

            -- Tekneye yaklaşınca ortaya çıkan prompt / click / touch adaylarını topla
            local interactCandidates = {}
            local touchCandidates = {}
            local seen = {}

            local function addInteract(inst, priority)
                if not inst or not inst.Parent or seen[inst] then return end
                seen[inst] = true
                if inst:IsA("ProximityPrompt") and not inst.Enabled then return end
                local combined = promptText(inst) .. " " .. (inst.Parent and string.lower(inst.Parent.Name) or "")
                if hasKeyword(combined, REJECT_DEPOSIT_KEYWORDS) then return end
                local bonus = hasKeyword(combined, DEPOSIT_KEYWORDS) and 10 or 0
                table.insert(interactCandidates, { Inst = inst, Score = priority + bonus })
            end

            if BoatMemory.DepositPrompt and BoatMemory.DepositPrompt.Parent then
                addInteract(BoatMemory.DepositPrompt, 20)
            end

            if BoatMemory.BoatModel and BoatMemory.BoatModel.Parent then
                for _, desc in ipairs(BoatMemory.BoatModel:GetDescendants()) do
                    if desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
                        addInteract(desc, 5)
                    elseif desc:IsA("TouchTransmitter") and desc.Parent and desc.Parent:IsA("BasePart") then
                        table.insert(touchCandidates, desc.Parent)
                    end
                end
            end

            -- Yakın çevrede (30 stud) harita üzerindeki deposit/box promptlarını da kontrol et
            local character = State.Shared.GetCharParts()
            local overlap = OverlapParams.new()
            overlap.FilterType = Enum.RaycastFilterType.Exclude
            overlap.FilterDescendantsInstances = character and { character } or {}
            local okParts, nearParts = pcall(function()
                return WorkspaceLocal:GetPartBoundsInRadius(rootPart.Position, 30, overlap)
            end)
            if okParts and nearParts then
                for _, part in ipairs(nearParts) do
                    if part and part.Parent and not State.Shared.IsPlayerDescendant(part) then
                        for _, child in ipairs(part:GetDescendants()) do
                            if child:IsA("ProximityPrompt") or child:IsA("ClickDetector") then
                                addInteract(child, 3)
                            elseif child:IsA("TouchTransmitter") and child.Parent and child.Parent:IsA("BasePart") then
                                if hasKeyword(child.Parent.Name, DEPOSIT_KEYWORDS) then
                                    table.insert(touchCandidates, child.Parent)
                                end
                            end
                        end
                    end
                end
            end

            table.sort(interactCandidates, function(a, b) return a.Score > b.Score end)

            local anyTriggered = false
            for i = 1, math.min(#interactCandidates, 4) do
                if not checkAlive() then break end
                local cand = interactCandidates[i]
                updateUIStatus("Kanıt teslim ediliyor...")
                if triggerSingleDepositInteract(cand.Inst) then
                    anyTriggered = true
                    BoatMemory.DepositPrompt = cand.Inst
                end
                if typeof(syncBackpackGuiCounter) == "function" then
                    pcall(syncBackpackGuiCounter)
                end
                if State.CurrentCollected < startCount or State.CurrentCollected == 0 then
                    break
                end
                task.wait(0.2)
            end

            -- Dokunma tabanlı teslimat noktaları
            if State.CurrentCollected >= startCount and #touchCandidates > 0 then
                for i = 1, math.min(#touchCandidates, 3) do
                    local tp = touchCandidates[i]
                    if tp and tp.Parent and rootPart and rootPart.Parent then
                        if typeof(firetouchinterest) == "function" then
                            pcall(firetouchinterest, rootPart, tp, 0)
                            task.wait(0.12)
                            pcall(firetouchinterest, rootPart, tp, 1)
                            anyTriggered = true
                        else
                            State.Shared.MoveTo(tp.CFrame, Vector3.new(0, 1, 0), checkAlive)
                            task.wait(0.25)
                            anyTriggered = true
                        end
                    end
                end
            end

            -- Çanta sayacı hâlâ düşmediyse üst bloktaki orijinal teslimat fonksiyonunu yedek olarak dene
            if typeof(syncBackpackGuiCounter) == "function" then
                pcall(syncBackpackGuiCounter)
            end
            if State.CurrentCollected >= CONFIG.TargetEvidenceCount and typeof(depositEvidenceAtBoat) == "function" then
                pcall(depositEvidenceAtBoat)
                task.wait(0.35)
                if typeof(syncBackpackGuiCounter) == "function" then
                    pcall(syncBackpackGuiCounter)
                end
            end

            if State.CurrentCollected < startCount or State.CurrentCollected == 0 then
                updateUIStatus("Kanıtlar tekneye teslim edildi!")
                return true
            elseif anyTriggered then
                updateUICounter(0)
                updateUIStatus("Teslimat tetiklendi, sayaç sıfırlandı.")
                return true
            else
                updateUIStatus("Tekneye gelindi ama teslimat butonu/bölgesi bulunamadı.")
                return false
            end
        end)

        isDepositing = false
        if not ok then
            warn("[BoatEngine] Hata:", result)
            updateUIStatus("Tekne teslimat hatası: " .. tostring(result))
            return false
        end
        return result
    end

    -- Arka planda düşük maliyetli tekne izleyici (tekneye binince / sürünce anında yakalar)
    task.spawn(function()
        task.wait(0.8)
        pcall(function() State.BoatEngine.ScanBoat(true) end)
        while State.BoatWatcherActive and ScreenGui and ScreenGui.Parent do
            pcall(function()
                if not isDepositing and not State.CooldownRefreshing then
                    State.BoatEngine.ScanBoat(false)
                end
            end)
            task.wait(1.5)
        end
    end)
end

-- ==========================================
-- ÖĞRENEN COOLDOWN TAZELE MOTORU (V5)
-- (Kabin Sınır Kilidi + Overshoot Öğrenme + Kara Liste)
-- ==========================================
State.CooldownRefreshing = false
State.CooldownToken = State.CooldownToken or 0
State.CooldownThread = nil
State.CooldownMemory = State.CooldownMemory or {
    DormsDoorCF = nil,
    DormsEntryDir = nil,
}

-- Oturum boyunca kalıcı öğrenme hafızası
genv.SGX_CooldownAI = genv.SGX_CooldownAI or {
    DormsEntryDepth = 4.0,          -- Kapıdan kabin içine giriş mesafesi (overshoot olunca kısalır)
    PanelStandoff = 2.6,            -- Panelden kabin merkezine doğru geri durma payı
    LobbyExitDistance = 8.5,        -- Lobby kapısından dışarı çıkış mesafesi
    BackExitDistance = 8.5,         -- Dönüş kapısından dışarı çıkış mesafesi
    ProvenLobbyStandOffset = nil,   -- DormsDoor'a göre kanıtlanmış güvenli Lobby duruşu
    ProvenFacilityStandOffset = nil,-- LobbyCabin'e göre kanıtlanmış güvenli Facility duruşu
    BadProbePositions = {},         -- Kabin dışına çıkaran / başarısız probe noktaları
    SuccessCount = 0,
    OvershootCorrections = 0,
}
State.CooldownAI = genv.SGX_CooldownAI
State.CooldownEngine = State.CooldownEngine or {}

do
    local WorkspaceLocal = Workspace or game:GetService("Workspace")
    local PlayersService = game:GetService("Players")

    local activeTempConns = {}
    local lastBtnClickAt = 0

    local CD_CONFIG = {
        DoorOpenKeywords = { "open door", "open" },
        DoorRejectKeywords = { "close door", "close" },
        LobbyKeywords = { "lobby" },
        FacilityKeywords = { "facility" },
        DoorProbeKeywords = { "door", "button", "panel", "elevator", "lift", "switch", "keypad", "dorms", "station" },
        PanelProbeKeywords = { "lobby", "facility", "button", "panel", "console", "screen", "keypad", "switch" },
        MapElevatorKeywords = { "elevator", "lift" },
        MapDormsKeywords = { "dorm", "dorms", "station" },

        PromptDetectRadius = 15,
        DoorProbeRadius = 16,
        CabinProbeRadius = 8.0,      -- Asansör dışına taşmayı engeller
        MaxCabinRadius = 5.4,        -- Kabin merkezinden izin verilen maksimum sapma
        ApproachOffset = Vector3.new(0, 0.8, 0),
        PromptAppearTimeout = 2.4,
        ProbeWaitPerPoint = 0.55,
        DoorOpenWait = 1.35,
        ElevatorRideMaxWait = 5.5,
        ElevatorPostMoveDoorWait = 1.4,
        ElevatorStaticDoorWait = 2.6,
        LobbyWaitSeconds = 1.0,
        ReturnWaitSeconds = 1.0,
    }

    local function clearTempConns()
        for i = #activeTempConns, 1, -1 do
            pcall(function() activeTempConns[i]:Disconnect() end)
            activeTempConns[i] = nil
        end
    end

    local function trackTempConn(conn)
        if conn then table.insert(activeTempConns, conn) end
        return conn
    end

    local function setCooldownButtonUI(running)
        if not UI.CooldownBtn or not UI.CooldownBtn.Parent then return end
        if running then
            UI.CooldownBtn.Text = "Cooldown Durdur"
            UI.CooldownBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
        else
            UI.CooldownBtn.Text = "Cooldown Tazele"
            UI.CooldownBtn.BackgroundColor3 = Color3.fromRGB(130, 75, 195)
        end
    end

    local function isTokenAlive(token)
        return State.CooldownRefreshing == true and State.CooldownToken == token
    end

    local function waitInterruptible(seconds, token)
        local deadline = os.clock() + seconds
        while os.clock() < deadline do
            if not isTokenAlive(token) then return false end
            task.wait(0.05)
        end
        return isTokenAlive(token)
    end

    local function flatDir(vec, fallback)
        local f = Vector3.new(vec.X, 0, vec.Z)
        if f.Magnitude > 0.01 then return f.Unit end
        if fallback then
            local fb = Vector3.new(fallback.X, 0, fallback.Z)
            if fb.Magnitude > 0.01 then return fb.Unit end
        end
        return Vector3.new(0, 0, -1)
    end

    local function getPromptTextLower(inst)
        if inst:IsA("ProximityPrompt") then
            return string.lower((inst.ActionText or "") .. " " .. (inst.ObjectText or "") .. " " .. (inst.Name or ""))
        end
        return string.lower(inst.Name or "")
    end

    local function textHasAny(lowerText, keywords)
        if not keywords or #keywords == 0 then return false end
        for _, kw in ipairs(keywords) do
            if string.find(lowerText, kw, 1, true) then return true end
        end
        return false
    end

    local function isInteractableEnabled(inst)
        if not inst or not inst.Parent then return false end
        if inst:IsA("ProximityPrompt") then
            return inst.Enabled == true
        elseif inst:IsA("ClickDetector") then
            return inst.MaxActivationDistance > 0
        end
        return false
    end

    local function isBadLearnedPoint(pos)
        for _, bad in ipairs(State.CooldownAI.BadProbePositions) do
            if (bad - pos).Magnitude < 3.2 then
                return true
            end
        end
        return false
    end

    local function markBadPoint(pos, isOvershoot)
        if pos and not isBadLearnedPoint(pos) then
            table.insert(State.CooldownAI.BadProbePositions, pos)
            if #State.CooldownAI.BadProbePositions > 40 then
                table.remove(State.CooldownAI.BadProbePositions, 1)
            end
        end
        if isOvershoot then
            State.CooldownAI.OvershootCorrections = (State.CooldownAI.OvershootCorrections or 0) + 1
            State.CooldownAI.DormsEntryDepth = math.max(2.6, (State.CooldownAI.DormsEntryDepth or 4.0) - 0.6)
            State.CooldownAI.PanelStandoff = math.min(4.0, (State.CooldownAI.PanelStandoff or 2.6) + 0.4)
        end
    end

    -- Yatay duvar mesafesini ölçer (kabinin arka duvarından veya kapısından taşmayı önler)
    local function measureWallClearance(originPos, dir, maxDist)
        local character = State.Shared.GetCharParts()
        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.FilterDescendantsInstances = character and { character } or {}

        local hit = WorkspaceLocal:Raycast(originPos + Vector3.new(0, 0.6, 0), flatDir(dir) * maxDist, rayParams)
        if hit then
            return hit.Distance, hit.Instance
        end
        return maxDist, nil
    end

    -- Hedef noktayı kabin sınırları ve duvarlar içinde güvenle kırpar
    local function clampInsideCabin(targetPos, cabinCenter, maxRadius, standoffFromTarget)
        if not cabinCenter then return targetPos end

        local flatOffset = Vector3.new(targetPos.X - cabinCenter.X, 0, targetPos.Z - cabinCenter.Z)
        local dist = flatOffset.Magnitude
        if dist < 0.1 then
            return Vector3.new(cabinCenter.X, cabinCenter.Y, cabinCenter.Z)
        end

        local dir = flatOffset.Unit
        local desiredDist = math.max(0, dist - (standoffFromTarget or 0))
        desiredDist = math.min(desiredDist, maxRadius or CD_CONFIG.MaxCabinRadius)

        -- Kabin merkezinden hedefe giderken duvar varsa duvarın 1.8 stud önünde dur
        local clearDist = measureWallClearance(cabinCenter, dir, desiredDist + 1.8)
        local safeDist = math.min(desiredDist, math.max(0, clearDist - 1.8))

        return Vector3.new(
            cabinCenter.X + dir.X * safeDist,
            cabinCenter.Y,
            cabinCenter.Z + dir.Z * safeDist
        )
    end

    local function cdMoveTo(targetCF, offsetVec, token, cabinFenceCenter)
        if not targetCF or not isTokenAlive(token) then return false end

        local moveCF = targetCF
        if cabinFenceCenter then
            local clampedPos = clampInsideCabin(targetCF.Position, cabinFenceCenter, CD_CONFIG.MaxCabinRadius, 0)
            moveCF = CFrame.new(clampedPos)
        end

        local ok = State.Shared.MoveTo(moveCF, offsetVec or CD_CONFIG.ApproachOffset, function()
            return isTokenAlive(token)
        end)

        -- Hareket sonrası dışarı savrulma kontrolü (AI kendini düzeltir)
        if ok and cabinFenceCenter then
            local _, rp = State.Shared.GetCharParts()
            if rp then
                local flatDist = Vector2.new(rp.Position.X - cabinFenceCenter.X, rp.Position.Z - cabinFenceCenter.Z).Magnitude
                if flatDist > (CD_CONFIG.MaxCabinRadius + 1.2) then
                    markBadPoint(targetCF.Position, true)
                    updateUIStatus("AI: Kabin dışına taşma önlendi, merkeze çekiliyor...")
                    State.Shared.MoveTo(CFrame.new(cabinFenceCenter), CD_CONFIG.ApproachOffset, function()
                        return isTokenAlive(token)
                    end)
                end
            end
        end

        return ok
    end

    local function getNearbyPartsSafe(centerPos, radius)
        local character = State.Shared.GetCharParts()
        local overlapParams = OverlapParams.new()
        overlapParams.FilterType = Enum.RaycastFilterType.Exclude
        overlapParams.FilterDescendantsInstances = character and { character } or {}

        local ok, parts = pcall(function()
            return WorkspaceLocal:GetPartBoundsInRadius(centerPos, radius, overlapParams)
        end)
        return (ok and parts) and parts or {}
    end

    local function findActivePromptNear(centerPos, radius, includeKeywords, excludeKeywords)
        local checked = {}
        local inspectedModels = {}
        local best = nil
        local bestDist = math.huge

        local function inspectInteractive(inst)
            if not inst or checked[inst] or not inst.Parent then return end
            checked[inst] = true
            if not (inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector")) then return end
            if not isInteractableEnabled(inst) then return end
            if State.Shared.IsPlayerDescendant(inst) then return end

            local lowerTxt = getPromptTextLower(inst)
            if excludeKeywords and textHasAny(lowerTxt, excludeKeywords) then return end
            if not textHasAny(lowerTxt, includeKeywords) then return end

            local parent = inst.Parent
            if parent:IsA("Attachment") and parent.Parent then parent = parent.Parent end
            local cf = State.Shared.GetTargetCFrame(inst, false) or State.Shared.GetTargetCFrame(parent, true)
            if not cf then return end

            local dist = (cf.Position - centerPos).Magnitude
            if dist <= radius and dist < bestDist then
                bestDist = dist
                best = {
                    Interact = inst,
                    Anchor = parent,
                    CFrame = cf,
                    Distance = dist,
                    Text = lowerTxt,
                }
            end
        end

        local nearbyParts = getNearbyPartsSafe(centerPos, radius)
        for _, part in ipairs(nearbyParts) do
            if part and part.Parent and not State.Shared.IsPlayerDescendant(part) then
                for _, child in ipairs(part:GetChildren()) do
                    if child:IsA("ProximityPrompt") or child:IsA("ClickDetector") then
                        inspectInteractive(child)
                    elseif child:IsA("Attachment") then
                        for _, sub in ipairs(child:GetChildren()) do
                            if sub:IsA("ProximityPrompt") or sub:IsA("ClickDetector") then
                                inspectInteractive(sub)
                            end
                        end
                    end
                end

                local model = part:FindFirstAncestorOfClass("Model")
                if model and model ~= WorkspaceLocal and not inspectedModels[model] then
                    inspectedModels[model] = true
                    local ok, extSize = pcall(function() return model:GetExtentsSize() end)
                    if ok and extSize and extSize.Magnitude <= 32 then
                        for _, desc in ipairs(model:GetDescendants()) do
                            if desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
                                inspectInteractive(desc)
                            end
                        end
                    end
                end
            end
        end

        if State.AI and State.AI.InteractiveRegistry then
            for inst in pairs(State.AI.InteractiveRegistry) do
                if inst and inst.Parent then inspectInteractive(inst) end
            end
        end

        return best
    end

    local function waitForPromptToAppear(includeKeywords, excludeKeywords, timeoutSec, token, searchRadius)
        local _, rootPart = State.Shared.GetCharParts()
        if not rootPart or not isTokenAlive(token) then return nil end
        local rad = searchRadius or CD_CONFIG.PromptDetectRadius

        local instantHit = findActivePromptNear(rootPart.Position, rad, includeKeywords, excludeKeywords)
        if instantHit then return instantHit end

        local newlyAdded = nil
        local conn = trackTempConn(WorkspaceLocal.DescendantAdded:Connect(function(desc)
            if newlyAdded or not isTokenAlive(token) then return end
            if not (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) then return end
            task.defer(function()
                if newlyAdded or not isTokenAlive(token) or not desc.Parent or not isInteractableEnabled(desc) then return end
                local _, rp = State.Shared.GetCharParts()
                if not rp then return end
                local lowerTxt = getPromptTextLower(desc)
                if excludeKeywords and textHasAny(lowerTxt, excludeKeywords) then return end
                if not textHasAny(lowerTxt, includeKeywords) then return end
                local cf = State.Shared.GetTargetCFrame(desc, false)
                if cf and (cf.Position - rp.Position).Magnitude <= rad then
                    newlyAdded = {
                        Interact = desc,
                        Anchor = desc.Parent,
                        CFrame = cf,
                        Distance = (cf.Position - rp.Position).Magnitude,
                        Text = lowerTxt,
                    }
                end
            end)
        end))

        local deadline = os.clock() + timeoutSec
        local found = nil
        while os.clock() < deadline do
            if not isTokenAlive(token) then break end
            if newlyAdded and newlyAdded.Interact and newlyAdded.Interact.Parent then
                found = newlyAdded
                break
            end
            local _, rp = State.Shared.GetCharParts()
            if not rp then break end

            found = findActivePromptNear(rp.Position, rad, includeKeywords, excludeKeywords)
            if found then break end
            task.wait(0.06)
        end

        pcall(function() conn:Disconnect() end)
        return found
    end

    local function collectProbePoints(centerPos, radius, nameKeywords, cabinFenceCenter)
        local nearbyParts = getNearbyPartsSafe(centerPos, radius)
        local points = {}

        local function tryPush(pos, priority)
            if isBadLearnedPoint(pos) then return end
            local safePos = pos
            if cabinFenceCenter then
                -- Kabin içindeki panelin dibine değil, kabin merkezine doğru standoff mesafesinde dur
                safePos = clampInsideCabin(pos, cabinFenceCenter, CD_CONFIG.MaxCabinRadius, State.CooldownAI.PanelStandoff)
                if isBadLearnedPoint(safePos) then return end
            end

            for _, existing in ipairs(points) do
                if (existing.Pos - safePos).Magnitude < 3.0 then
                    if priority > existing.Priority then
                        existing.Priority = priority
                        existing.Pos = safePos
                    end
                    return
                end
            end
            table.insert(points, {
                Pos = safePos,
                RawPos = pos,
                Priority = priority,
                Dist = (safePos - centerPos).Magnitude,
            })
        end

        for _, part in ipairs(nearbyParts) do
            if part and part.Parent and not State.Shared.IsPlayerDescendant(part) then
                local sizeMag = part.Size.Magnitude
                if sizeMag <= 16 then
                    local combined = string.lower(part.Name) .. " " .. (part.Parent and string.lower(part.Parent.Name) or "")
                    if textHasAny(combined, nameKeywords) then
                        tryPush(part.Position, (sizeMag <= 5) and 3 or 2)
                    elseif sizeMag <= 3.5 and (part:FindFirstChildWhichIsA("ProximityPrompt", true)
                        or part:FindFirstChildWhichIsA("ClickDetector", true)
                        or part:FindFirstChildWhichIsA("SurfaceGui", true)) then
                        tryPush(part.Position, 2)
                    end
                end
            end
        end

        table.sort(points, function(a, b)
            if a.Priority ~= b.Priority then return a.Priority > b.Priority end
            return a.Dist < b.Dist
        end)

        return points
    end

    local function findDormsElevatorAnchor(token)
        if State.CooldownMemory.DormsDoorCF then
            return State.CooldownMemory.DormsDoorCF
        end

        local _, rootPart = State.Shared.GetCharParts()
        local playerPos = rootPart and rootPart.Position or Vector3.new(0, 0, 0)
        local dormsPositions = {}
        local elevatorCandidates = {}
        local descendants = WorkspaceLocal:GetDescendants()

        for i = 1, #descendants do
            if i % 400 == 0 then
                if not isTokenAlive(token) then return nil end
                task.wait()
            end
            local obj = descendants[i]
            if obj and obj.Parent and (obj:IsA("Model") or obj:IsA("BasePart")) then
                local lowerName = string.lower(obj.Name)
                if textHasAny(lowerName, CD_CONFIG.MapElevatorKeywords) then
                    local cf = State.Shared.GetTargetCFrame(obj, false)
                    if cf then table.insert(elevatorCandidates, cf) end
                elseif textHasAny(lowerName, CD_CONFIG.MapDormsKeywords) then
                    local cf = State.Shared.GetTargetCFrame(obj, false)
                    if cf then table.insert(dormsPositions, cf.Position) end
                end
            end
        end

        if not isTokenAlive(token) then return nil end

        if #elevatorCandidates > 0 then
            local bestCF, bestMetric = nil, math.huge
            for _, cf in ipairs(elevatorCandidates) do
                local metric = (cf.Position - playerPos).Magnitude
                if #dormsPositions > 0 then
                    local minDorm = math.huge
                    for _, dPos in ipairs(dormsPositions) do
                        local d = (cf.Position - dPos).Magnitude
                        if d < minDorm then minDorm = d end
                    end
                    metric = minDorm
                end
                if metric < bestMetric then
                    bestMetric = metric
                    bestCF = cf
                end
            end
            if bestCF then return bestCF end
        end

        if #dormsPositions > 0 then
            local bestPos, bestDist = dormsPositions[1], (dormsPositions[1] - playerPos).Magnitude
            for i = 2, #dormsPositions do
                local d = (dormsPositions[i] - playerPos).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestPos = dormsPositions[i]
                end
            end
            return CFrame.new(bestPos)
        end

        return nil
    end

    local function approachAndAcquirePrompt(stepText, includeKeywords, excludeKeywords, preferredCF, probeKeywords, token, cabinFenceCenter)
        if not isTokenAlive(token) then return nil end

        local detectRad = cabinFenceCenter and 12 or CD_CONFIG.PromptDetectRadius
        local found = waitForPromptToAppear(includeKeywords, excludeKeywords, 0.45, token, detectRad)
        if found then return found end

        if preferredCF then
            updateUIStatus(stepText .. " (konuma geçiliyor...)")
            if not cdMoveTo(preferredCF, CD_CONFIG.ApproachOffset, token, cabinFenceCenter) then return nil end
            found = waitForPromptToAppear(includeKeywords, excludeKeywords, CD_CONFIG.PromptAppearTimeout, token, detectRad)
            if found then return found end
        end

        local _, rootPart = State.Shared.GetCharParts()
        if not rootPart or not isTokenAlive(token) then return nil end

        local searchCenter = cabinFenceCenter or (preferredCF and preferredCF.Position) or rootPart.Position
        local probeRadius = cabinFenceCenter and CD_CONFIG.CabinProbeRadius or CD_CONFIG.DoorProbeRadius
        local probes = collectProbePoints(searchCenter, probeRadius, probeKeywords, cabinFenceCenter)
        local maxProbes = math.min(#probes, cabinFenceCenter and 4 or 6)

        for i = 1, maxProbes do
            if not isTokenAlive(token) then return nil end
            local probe = probes[i]
            updateUIStatus(string.format("%s (kabin noktası %d/%d)", stepText, i, maxProbes))
            if not cdMoveTo(CFrame.new(probe.Pos), CD_CONFIG.ApproachOffset, token, cabinFenceCenter) then return nil end

            found = waitForPromptToAppear(includeKeywords, excludeKeywords, CD_CONFIG.ProbeWaitPerPoint, token, detectRad)
            if found then return found end

            -- Bu noktada etkileşim çıkmadıysa AI aynı boş noktayı tekrar denemez
            markBadPoint(probe.Pos, false)
        end

        return nil
    end

    local function triggerElevatorInteract(entry, token, cabinFenceCenter)
        if not entry or not entry.Interact or not entry.Interact.Parent or not isTokenAlive(token) then
            return false
        end

        local _, rootPart = State.Shared.GetCharParts()
        if not rootPart then return false end

        local interact = entry.Interact
        local cf = State.Shared.GetTargetCFrame(interact, false) or entry.CFrame

        -- Panele sıfır girmek yerine güvenli mesafede (standoff) ve kabin içinde kal
        if cf then
            local maxComfortableDist = cabinFenceCenter and 7.2 or 5.2
            if (rootPart.Position - cf.Position).Magnitude > maxComfortableDist then
                local standPos = cf.Position
                if cabinFenceCenter then
                    standPos = clampInsideCabin(cf.Position, cabinFenceCenter, CD_CONFIG.MaxCabinRadius, State.CooldownAI.PanelStandoff)
                else
                    local backDir = flatDir(rootPart.Position - cf.Position)
                    standPos = cf.Position + (backDir * 2.4)
                end
                if not cdMoveTo(CFrame.new(standPos), CD_CONFIG.ApproachOffset, token, cabinFenceCenter) then
                    return false
                end
                if not waitInterruptible(0.15, token) then return false end
            end
        end

        if interact:IsA("ProximityPrompt") then
            local origLOS, origMaxDist
            pcall(function()
                origLOS = interact.RequiresLineOfSight
                origMaxDist = interact.MaxActivationDistance
                interact.RequiresLineOfSight = false
                interact.MaxActivationDistance = math.max(origMaxDist, 16)
            end)

            local triggered = false
            local localConns = {}
            pcall(function()
                local lp = LocalPlayer or PlayersService.LocalPlayer
                table.insert(localConns, trackTempConn(interact.Triggered:Connect(function(plr)
                    if not lp or plr == lp then triggered = true end
                end)))
                table.insert(localConns, trackTempConn(interact:GetPropertyChangedSignal("Enabled"):Connect(function()
                    if not interact.Enabled then triggered = true end
                end)))
                table.insert(localConns, trackTempConn(interact.AncestryChanged:Connect(function(_, newParent)
                    if not newParent then triggered = true end
                end)))
            end)

            local holdDur = interact.HoldDuration or 0
            if typeof(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, interact)
                waitInterruptible(0.25, token)
            end

            if not triggered and interact.Parent and interact.Enabled and isTokenAlive(token) then
                pcall(function() interact:InputHoldBegin() end)
                waitInterruptible(math.max(holdDur + 0.18, 0.2), token)
                pcall(function() interact:InputHoldEnd() end)
                waitInterruptible(0.2, token)
            end

            for _, c in ipairs(localConns) do pcall(function() c:Disconnect() end) end
            pcall(function()
                if interact and interact.Parent and origLOS ~= nil then
                    interact.RequiresLineOfSight = origLOS
                    interact.MaxActivationDistance = origMaxDist
                end
            end)
            return true
        elseif interact:IsA("ClickDetector") then
            if typeof(fireclickdetector) == "function" then
                pcall(fireclickdetector, interact)
            end
            waitInterruptible(0.25, token)
            return true
        end

        return false
    end

    local function findOpenDoorwayDirection(originPos, preferredDir)
        local dirs = {
            Vector3.new(0, 0, -1),
            Vector3.new(0, 0, 1),
            Vector3.new(1, 0, 0),
            Vector3.new(-1, 0, 0),
            Vector3.new(0.707, 0, -0.707),
            Vector3.new(-0.707, 0, -0.707),
            Vector3.new(0.707, 0, 0.707),
            Vector3.new(-0.707, 0, 0.707),
        }

        if preferredDir then
            local pref = flatDir(preferredDir)
            local prefClear = measureWallClearance(originPos, pref, 22)
            if prefClear >= 9 then return pref end
        end

        local bestDir = preferredDir and flatDir(preferredDir) or Vector3.new(0, 0, -1)
        local bestClear = -1
        for _, d in ipairs(dirs) do
            local clearDist = measureWallClearance(originPos, d, 22)
            if clearDist > bestClear then
                bestClear = clearDist
                bestDir = d
            end
        end
        return bestDir
    end

    local function stepForwardSmooth(direction, distance, token)
        local _, rootPart, humanoid = State.Shared.GetCharParts()
        if not rootPart or not isTokenAlive(token) then return nil end

        local dir = flatDir(direction, rootPart.CFrame.LookVector)
        local clearDist = measureWallClearance(rootPart.Position, dir, distance + 1.5)
        local safeDist = math.min(distance, math.max(3.5, clearDist - 1.5))

        local startPos = rootPart.Position
        local goalPos = startPos + (dir * safeDist)

        State.IsMovingOrInteracting = false
        pcall(restoreCharacterCollision)

        if humanoid and humanoid.Health > 0 then
            humanoid:MoveTo(goalPos)
            local deadline = os.clock() + 2.2
            while os.clock() < deadline do
                if not isTokenAlive(token) then
                    pcall(function() humanoid:MoveTo(rootPart.Position) end)
                    return nil
                end
                if not rootPart.Parent or humanoid.Health <= 0 then break end
                local flatRem = Vector2.new(goalPos.X - rootPart.Position.X, goalPos.Z - rootPart.Position.Z).Magnitude
                if flatRem <= 2.0 then break end
                task.wait(0.06)
            end
        end

        if isTokenAlive(token) and rootPart.Parent then
            local moved = (rootPart.Position - startPos).Magnitude
            if moved < (safeDist * 0.45) then
                cdMoveTo(CFrame.new(goalPos), Vector3.new(0, 0.8, 0), token, nil)
            end
            return rootPart.Position
        end
        return nil
    end

    local function waitForElevatorRideAndAutoOpen(startPos, token)
        local deadline = os.clock() + CD_CONFIG.ElevatorRideMaxWait
        local teleported = false

        while os.clock() < deadline do
            if not isTokenAlive(token) then return false, false end
            local _, rootPart = State.Shared.GetCharParts()
            if not rootPart then return false, false end

            if (rootPart.Position - startPos).Magnitude > 10 then
                teleported = true
                break
            end
            task.wait(0.08)
        end

        if teleported then
            local stableSince = os.clock()
            local _, rp = State.Shared.GetCharParts()
            local lastPos = rp and rp.Position or startPos
            while (os.clock() - stableSince) < 0.45 do
                if not isTokenAlive(token) then return false, true end
                local _, curRp = State.Shared.GetCharParts()
                if not curRp then return false, true end
                if (curRp.Position - lastPos).Magnitude > 0.35 then
                    stableSince = os.clock()
                    lastPos = curRp.Position
                end
                task.wait(0.06)
            end
            local alive = waitInterruptible(CD_CONFIG.ElevatorPostMoveDoorWait, token)
            return alive, true
        end

        local alive = waitInterruptible(CD_CONFIG.ElevatorStaticDoorWait, token)
        return alive, false
    end

    function State.CooldownEngine.SaveCurrentElevatorPoint()
        local _, rootPart = State.Shared.GetCharParts()
        if not rootPart then
            updateUIStatus("Karakter hazır değil, asansör kaydedilemedi.")
            return false
        end

        State.CooldownMemory.DormsDoorCF = rootPart.CFrame
        State.CooldownMemory.DormsEntryDir = flatDir(rootPart.CFrame.LookVector)
        -- Yeni konum kaydedilince eski ofset ve kara listeyi temizle
        State.CooldownAI.ProvenLobbyStandOffset = nil
        State.CooldownAI.ProvenFacilityStandOffset = nil
        table.clear(State.CooldownAI.BadProbePositions)
        State.CooldownAI.DormsEntryDepth = 4.0
        updateUIStatus("Dorms asansör kapısı kaydedildi (AI hafızası sıfırlandı)!")
        return true
    end

    function State.CooldownEngine.Stop(reasonText)
        State.CooldownToken = (State.CooldownToken or 0) + 1
        State.CooldownRefreshing = false
        State.IsMovingOrInteracting = false
        setCooldownButtonUI(false)

        if reasonText then updateUIStatus(reasonText) end

        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end
        clearTempConns()

        local _, rootPart, humanoid = State.Shared.GetCharParts()
        if humanoid and rootPart and rootPart.Parent then
            pcall(function() humanoid:MoveTo(rootPart.Position) end)
        end
        pcall(restoreCharacterCollision)

        local threadToCancel = State.CooldownThread
        State.CooldownThread = nil
        if threadToCancel and threadToCancel ~= coroutine.running() then
            pcall(task.cancel, threadToCancel)
        end
    end

    function State.CooldownEngine.Start()
        local now = os.clock()
        if (now - lastBtnClickAt) < 0.25 then return end
        lastBtnClickAt = now

        if State.CooldownRefreshing then
            State.CooldownEngine.Stop("Cooldown tazeleme durduruldu.")
            return
        end

        if genv.AutoDetective then
            genv.AutoDetective = false
            if UI.ToggleBtn and UI.ToggleBtn.Parent then
                UI.ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
                UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
            end
        end

        State.CooldownToken = (State.CooldownToken or 0) + 1
        local myToken = State.CooldownToken
        State.CooldownRefreshing = true
        setCooldownButtonUI(true)
        updateUIStatus("Cooldown [1/6]: Başlatılıyor...")

        State.CooldownThread = task.spawn(function()
            local ok, err = pcall(function()
                local _, rootPart = State.Shared.GetCharParts()
                if not rootPart then
                    State.CooldownEngine.Stop("Karakter bulunamadı, işlem iptal edildi.")
                    return
                end

                -- 1) DORMS KAPISINA YAKLAŞ -> OPEN DOOR
                updateUIStatus("Cooldown [1/6]: Dorms asansörü aranıyor...")
                local dormsAnchor = findDormsElevatorAnchor(myToken)
                if not isTokenAlive(myToken) then return end

                if dormsAnchor and (rootPart.Position - dormsAnchor.Position).Magnitude > 18 then
                    updateUIStatus("Cooldown [1/6]: Dorms kapısına gidiliyor...")
                    if not cdMoveTo(dormsAnchor, CD_CONFIG.ApproachOffset, myToken, nil) then return end
                    if not waitInterruptible(0.2, myToken) then return end
                end

                local dormsDoorPrompt = approachAndAcquirePrompt(
                    "Cooldown [1/6]: Open Door aranıyor",
                    CD_CONFIG.DoorOpenKeywords,
                    CD_CONFIG.DoorRejectKeywords,
                    dormsAnchor,
                    CD_CONFIG.DoorProbeKeywords,
                    myToken,
                    nil
                )
                if not isTokenAlive(myToken) then return end

                local dormsDoorPos = nil
                if dormsDoorPrompt then
                    dormsDoorPos = dormsDoorPrompt.CFrame.Position
                    State.CooldownMemory.DormsDoorCF = dormsDoorPrompt.CFrame
                    updateUIStatus("Cooldown [1/6]: Open Door tetikleniyor...")
                    triggerElevatorInteract(dormsDoorPrompt, myToken, nil)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                else
                    local alreadyLobby = waitForPromptToAppear(CD_CONFIG.LobbyKeywords, nil, 0.5, myToken, 12)
                    if not alreadyLobby then
                        State.CooldownEngine.Stop("Open Door bulunamadı! Kapıda 'Asansör Kaydet'e basın.")
                        return
                    end
                    dormsDoorPos = rootPart.Position
                end

                -- 2) ASANSÖR İÇİNE DENGELİ GİRİŞ -> LOBBY ETKİLEŞİMİ (KABİN KİLİTLİ)
                updateUIStatus("Cooldown [2/6]: Kabin içine dengeli giriliyor...")
                local _, rp2 = State.Shared.GetCharParts()
                if not rp2 or not isTokenAlive(myToken) then return end

                local entryDir = State.CooldownMemory.DormsEntryDir or flatDir(rp2.CFrame.LookVector)
                local cabinTargetPos
                if State.CooldownAI.ProvenLobbyStandOffset and dormsDoorPos then
                    cabinTargetPos = dormsDoorPos + State.CooldownAI.ProvenLobbyStandOffset
                else
                    -- Duvar mesafesini ölç, arka duvardan/dışarıdan taşmadan kabin merkezine otur
                    local doorOrigin = dormsDoorPos or rp2.Position
                    local wallDist = measureWallClearance(doorOrigin, entryDir, 12)
                    local safeDepth = math.min(State.CooldownAI.DormsEntryDepth or 4.0, math.max(2.6, wallDist - 2.4))
                    cabinTargetPos = doorOrigin + (entryDir * safeDepth)
                end

                if not cdMoveTo(CFrame.new(cabinTargetPos), CD_CONFIG.ApproachOffset, myToken, nil) then return end
                if not waitInterruptible(0.2, myToken) then return end

                local _, rpInDormsCabin = State.Shared.GetCharParts()
                local dormsCabinCenter = rpInDormsCabin and rpInDormsCabin.Position or cabinTargetPos

                local lobbyPrompt = approachAndAcquirePrompt(
                    "Cooldown [2/6]: Lobby paneli aranıyor",
                    CD_CONFIG.LobbyKeywords,
                    nil,
                    nil,
                    CD_CONFIG.PanelProbeKeywords,
                    myToken,
                    dormsCabinCenter -- Kabin sınır kilidi aktif!
                )
                if not isTokenAlive(myToken) then return end

                if not lobbyPrompt then
                    -- Bulunamadıysa giriş derinliğini bir tık kıs ki sonraki denemede taşmasın
                    markBadPoint(dormsCabinCenter, true)
                    State.CooldownEngine.Stop("Kabin içinde 'Lobby' bulunamadı (AI derinliği kıstı).")
                    return
                end

                local _, rpBeforeLobby = State.Shared.GetCharParts()
                local preLobbyPos = rpBeforeLobby and rpBeforeLobby.Position or dormsCabinCenter

                updateUIStatus("Cooldown [2/6]: Lobby seçildi, geçiş bekleniyor...")
                triggerElevatorInteract(lobbyPrompt, myToken, dormsCabinCenter)
                local alive1, moved1 = waitForElevatorRideAndAutoOpen(preLobbyPos, myToken)
                if not alive1 then return end

                -- Başarılı Lobby duruşunu AI hafızasına kaydet
                if dormsDoorPos and preLobbyPos then
                    if moved1 then
                        State.CooldownAI.ProvenLobbyStandOffset = preLobbyPos - dormsDoorPos
                    end
                end

                -- 3) LOBBY TARAFINDA KONTROLLÜ İLERİ GİT & 1 SANİYE BEKLE
                local _, rpLobbyInside = State.Shared.GetCharParts()
                if not rpLobbyInside or not isTokenAlive(myToken) then return end
                local lobbyCabinPos = rpLobbyInside.Position
                local lobbyExitDir = findOpenDoorwayDirection(lobbyCabinPos, nil)

                updateUIStatus("Cooldown [3/6]: Lobby'de ileri gidiliyor...")
                local lobbyOutsidePos = stepForwardSmooth(lobbyExitDir, State.CooldownAI.LobbyExitDistance or 8.5, myToken)
                if not isTokenAlive(myToken) then return end

                updateUIStatus("Cooldown [3/6]: 1 saniye bekleniyor...")
                if not waitInterruptible(CD_CONFIG.LobbyWaitSeconds, myToken) then return end

                -- 4) GERİ GEL -> OPEN DOOR
                updateUIStatus("Cooldown [4/6]: Kapıya geri dönülüyor...")
                local dirToOutside = lobbyOutsidePos and flatDir(lobbyOutsidePos - lobbyCabinPos, lobbyExitDir) or lobbyExitDir
                local returnDoorPos = lobbyCabinPos + (dirToOutside * 3.8)

                local lobbyReturnDoorPrompt = approachAndAcquirePrompt(
                    "Cooldown [4/6]: Dönüş Open Door aranıyor",
                    CD_CONFIG.DoorOpenKeywords,
                    CD_CONFIG.DoorRejectKeywords,
                    CFrame.new(returnDoorPos),
                    CD_CONFIG.DoorProbeKeywords,
                    myToken,
                    nil
                )
                if not isTokenAlive(myToken) then return end

                if lobbyReturnDoorPrompt then
                    updateUIStatus("Cooldown [4/6]: Geri dönüş kapısı açılıyor...")
                    triggerElevatorInteract(lobbyReturnDoorPrompt, myToken, nil)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                end

                -- 5) ASANSÖR İÇİNE DENGELİ GİRİŞ -> FACILITY ETKİLEŞİMİ (KABİN KİLİTLİ)
                updateUIStatus("Cooldown [5/6]: Kabin merkezine giriliyor (Facility)...")
                local targetFacilityStand = State.CooldownAI.ProvenFacilityStandOffset
                    and (lobbyCabinPos + State.CooldownAI.ProvenFacilityStandOffset)
                    or lobbyCabinPos

                if not cdMoveTo(CFrame.new(targetFacilityStand), CD_CONFIG.ApproachOffset, myToken, lobbyCabinPos) then return end
                if not waitInterruptible(0.2, myToken) then return end

                local facilityPrompt = approachAndAcquirePrompt(
                    "Cooldown [5/6]: Facility paneli aranıyor",
                    CD_CONFIG.FacilityKeywords,
                    nil,
                    nil,
                    CD_CONFIG.PanelProbeKeywords,
                    myToken,
                    lobbyCabinPos -- Kabin sınır kilidi aktif!
                )
                if not isTokenAlive(myToken) then return end

                if not facilityPrompt then
                    markBadPoint(targetFacilityStand, true)
                    State.CooldownEngine.Stop("Kabin içinde 'Facility' bulunamadı (AI payı ayarladı).")
                    return
                end

                local _, rpBeforeFacility = State.Shared.GetCharParts()
                local preFacilityPos = rpBeforeFacility and rpBeforeFacility.Position or lobbyCabinPos

                updateUIStatus("Cooldown [5/6]: Facility seçildi, dönüş bekleniyor...")
                triggerElevatorInteract(facilityPrompt, myToken, lobbyCabinPos)
                local alive2, moved2 = waitForElevatorRideAndAutoOpen(preFacilityPos, myToken)
                if not alive2 then return end

                if moved2 and preFacilityPos then
                    State.CooldownAI.ProvenFacilityStandOffset = preFacilityPos - lobbyCabinPos
                    State.CooldownAI.SuccessCount = (State.CooldownAI.SuccessCount or 0) + 1
                end

                -- 6) ESKİ KONUMDA İLERİ GİT, BEKLE VE DÖNGÜYÜ DURDUR
                local _, rpBackInside = State.Shared.GetCharParts()
                if not rpBackInside or not isTokenAlive(myToken) then return end
                local backExitDir = findOpenDoorwayDirection(
                    rpBackInside.Position,
                    State.CooldownMemory.DormsEntryDir and (-State.CooldownMemory.DormsEntryDir) or nil
                )

                updateUIStatus("Cooldown [6/6]: Eski konuma çıkılıyor...")
                stepForwardSmooth(backExitDir, State.CooldownAI.BackExitDistance or 8.5, myToken)
                if not isTokenAlive(myToken) then return end

                updateUIStatus("Cooldown [6/6]: Tamamlanıyor...")
                if not waitInterruptible(CD_CONFIG.ReturnWaitSeconds, myToken) then return end

                State.CooldownEngine.Stop("Cooldown tazelendi (AI başarılı konumları öğrendi).")
            end)

            if not ok then
                warn("[CooldownTazele] Hata:", err)
                State.CooldownEngine.Stop("Cooldown hatası: " .. tostring(err))
            elseif isTokenAlive(myToken) then
                State.CooldownEngine.Stop("Cooldown tazeleme durduruldu.")
            end
        end)
    end
end


-- ==========================================
-- 4. TAKILMA KORUMALI & KİLİTSİZ HAREKET MOTORU
-- ==========================================
local function moveToCFrame(targetCF, customOffset)
    local _, rootPart, humanoid = getCharacterParts()
    if not rootPart or not humanoid or not targetCF then return false end

    unseatCharacter(humanoid)
    requestStreamAt(targetCF.Position)

    if State.ActiveTween then
        pcall(function() State.ActiveTween:Cancel() end)
        State.ActiveTween = nil
    end

    RuntimeCache.ActiveMoveToken += 1
    local myToken = RuntimeCache.ActiveMoveToken
    State.IsMovingOrInteracting = true

    local function releaseMoveState()
        if RuntimeCache.ActiveMoveToken == myToken then
            State.IsMovingOrInteracting = false
        end
    end

    local okMove, arrived = pcall(function()
        local offset = customOffset or CONFIG.OffsetDistance or Vector3.new(0, 2, 0)
        local goalPos = targetCF.Position + offset
        local goalCF = getSafeLookCFrame(goalPos, targetCF.Position)
        local dist = (rootPart.Position - goalPos).Magnitude

        if dist < 2.2 then
            rootPart.CFrame = getSafeLookCFrame(rootPart.Position, targetCF.Position)
            return true
        end

        if CONFIG.MovementMode == "Teleport" then
            rootPart.CFrame = goalCF
            task.wait(0.12)
            return rootPart.Parent ~= nil and (rootPart.Position - goalPos).Magnitude < 8
        end

        local duration = math.clamp(dist / math.max(CONFIG.TweenSpeed or 45, 15), 0.15, 8)
        local tween = TweenService:Create(rootPart, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = goalCF })
        State.ActiveTween = tween
        tween:Play()

        local completed = false
        local conn = tween.Completed:Connect(function()
            completed = true
        end)

        local startTime = os.clock()
        local lastProgressPos = rootPart.Position
        local lastProgressTime = startTime
        local aborted = false

        while not completed and (os.clock() - startTime) < (duration + 1.5) do
            if State.ActiveTween ~= tween or RuntimeCache.ActiveMoveToken ~= myToken then
                aborted = true
                break
            end
            if not rootPart.Parent or not humanoid.Parent or humanoid.Health <= 0 then
                aborted = true
                break
            end

            local now = os.clock()
            if (now - lastProgressTime) >= 0.9 then
                if (rootPart.Position - lastProgressPos).Magnitude < 0.4 then
                    break
                end
                lastProgressPos = rootPart.Position
                lastProgressTime = now
            end

            task.wait(0.05)
        end

        pcall(function() conn:Disconnect() end)
        if State.ActiveTween == tween then
            pcall(function() tween:Cancel() end)
            State.ActiveTween = nil
        end

        if aborted or not rootPart.Parent or not humanoid.Parent or humanoid.Health <= 0 then
            return false
        end

        local remaining = (rootPart.Position - goalPos).Magnitude
        if remaining > 4.5 and remaining < 18 then
            rootPart.CFrame = goalCF
            task.wait(0.08)
        end

        return (rootPart.Position - goalPos).Magnitude < 8
    end)

    releaseMoveState()
    return okMove and arrived == true
end

-- ==========================================
-- 5. DETECTIVE AI ÇEKİRDEK, DECAY, SPATIAL DIFFUSION, UCB1 & JSON v3
-- (Cooldown AI öğrenme verileri de otomatik kaydedilir)
-- ==========================================
do
    local MATCH_PROFILES = {
        Short = {
            HalfLifeSeconds = 360,
            RoundDecayFactor = 0.72,
            ExplorationC = 0.90,
            StalenessWindow = 45,
            RecentCooldown = 8,
            FeatureHalfLifeMult = 3.0,
        },
        Medium = {
            HalfLifeSeconds = 1200,
            RoundDecayFactor = 0.85,
            ExplorationC = 0.65,
            StalenessWindow = 90,
            RecentCooldown = 12,
            FeatureHalfLifeMult = 4.5,
        },
        Long = {
            HalfLifeSeconds = 2700,
            RoundDecayFactor = 0.92,
            ExplorationC = 0.45,
            StalenessWindow = 150,
            RecentCooldown = 18,
            FeatureHalfLifeMult = 6.0,
        },
    }

    local DECAY_CONFIG = {
        MinZoneWeight = 0.05,
        MinDeltaSeconds = 15,
        BatchInterval = 60,
        FeatureBaseline = {
            Mesh = 0.35,
            Name = 0.35,
            Prompt = 0.35,
            Visual = 0.25,
        },
        FeatureBucketMult = {
            Mesh = 2.0,
            Prompt = 1.3,
            Name = 1.2,
            Visual = 0.6,
        },
        FeaturePruneEpsilon = 0.015,
    }

    local SPATIAL_CONFIG = {
        Enabled = true,
        DiffusionRadius = 95,
        Sigma = 45,
        VerticalWeight = 2.6,
        MaxVerticalDelta = 20,
        MaxNeighbors = 6,
        MinEdgeWeight = 0.08,
        HitHeatGain = 0.75,
        MaxSpatialHeat = 2.5,
        MissSelfCoolFactor = 0.35,
        MissNeighborCoolRate = 0.12,
        HeatHalfLifeRatio = 0.35,
        RoundHeatDecayFactor = 0.50,
        DirectHeatWeight = 0.32,
        MaxDirectBonus = 0.45,
        PassivePullWeight = 0.45,
        MaxPassiveBonus = 0.25,
        MaxTotalBonus = 0.60,
    }
    DetectiveAI.SpatialConfig = SPATIAL_CONFIG

    local PERSIST_CONFIG = {
        SchemaVersion = 3,
        AutoSaveDebounce = 5,
        MinSaveInterval = 12,
        MaxZones = 150,
        MaxFeaturesPerBucket = 200,
        RemoteName = "DetectiveAI_MemorySync",
    }

    local function round3(n)
        return math.floor((tonumber(n) or 0) * 1000 + 0.5) / 1000
    end

    local function vecToTable(v)
        if typeof(v) ~= "Vector3" then return nil end
        return { x = round3(v.X), y = round3(v.Y), z = round3(v.Z) }
    end

    local function tableToVec(t)
        if type(t) ~= "table" then return nil end
        if type(t.x) == "number" and type(t.y) == "number" and type(t.z) == "number" then
            return Vector3.new(t.x, t.y, t.z)
        end
        return nil
    end

    local function getFeatureHalfLife(bucketName)
        local profile = DetectiveAI.GetActiveProfile()
        local bMult = DECAY_CONFIG.FeatureBucketMult[bucketName] or 1.0
        return math.max(300, profile.HalfLifeSeconds * profile.FeatureHalfLifeMult * bMult)
    end

    function DetectiveAI.GetInventoryFillRatio()
        local target = math.max(tonumber(CONFIG.TargetEvidenceCount) or 1, 1)
        local count = getBackpackGuiCount() or tonumber(State.CurrentCollected) or 0
        return math.clamp(count / target, 0, 1)
    end

    function DetectiveAI.MoveToZone(zone, customOffset)
        if not zone or not zone.Position then return false end
        local arrived = moveToCFrame(CFrame.new(zone.Position), customOffset)
        if not arrived then
            DetectiveAI.RecordZoneVisit(zone, 0)
        end
        return arrived
    end

    function DetectiveAI.IsTempBlacklisted(obj)
        if not obj then return true end
        local entry = State.TempBlacklist[obj]
        if not entry then return false end
        if type(entry) == "number" then
            if os.clock() < entry then
                return true
            end
            State.TempBlacklist[obj] = nil
            return false
        end
        return entry == true
    end

    function DetectiveAI.MakeZoneKey(name, pos)
        local gx = math.floor(pos.X / 12 + 0.5)
        local gy = math.floor(pos.Y / 12 + 0.5)
        local gz = math.floor(pos.Z / 12 + 0.5)
        return string.format("%s_%d_%d_%d", string.lower(name or "zone"), gx, gy, gz)
    end

    function DetectiveAI.BuildVisualSignature(part)
        if not part or not part:IsA("BasePart") then return nil end
        local mag = part.Size.Magnitude
        local sizeBucket = mag < 1.5 and "XS"
            or (mag < 4 and "S")
            or (mag < 9 and "M")
            or "L"
        return string.format("%s|%s|%s", part.ClassName, part.Material.Name, sizeBucket)
    end

    function DetectiveAI.PruneExpiredAlerts()
        local now = os.clock()
        for obj, alert in pairs(State.AI.LiveAlerts) do
            if not obj or not obj.Parent or not alert or (now - (alert.DetectedAt or 0)) > AI_CONFIG.LiveAlertTTL then
                State.AI.LiveAlerts[obj] = nil
            end
        end
    end

    function DetectiveAI.GetActiveProfile()
        local mode = State.AI.MatchProfile or "Auto"
        if mode ~= "Auto" and MATCH_PROFILES[mode] then
            return MATCH_PROFILES[mode], mode
        end

        local elapsed = math.max(0, os.time() - (State.AI.SessionStartTime or os.time()))
        if elapsed < 480 then
            return MATCH_PROFILES.Short, "Short"
        elseif elapsed < 1500 then
            return MATCH_PROFILES.Medium, "Medium"
        else
            return MATCH_PROFILES.Long, "Long"
        end
    end

    function DetectiveAI.SetMatchProfile(profileName)
        if profileName == "Auto" or MATCH_PROFILES[profileName] then
            State.AI.MatchProfile = profileName
            updateAITelemetry()
            return true
        end
        return false
    end

    function DetectiveAI.RebuildZoneNeighbors()
        local neighborsMap = State.AI.ZoneNeighbors
        table.clear(neighborsMap)

        local zones = State.PatrolZones
        local count = #zones
        if count <= 1 then
            State.AI.BuiltGraphVersion = State.AI.ZoneGraphVersion
            return 0
        end

        local radius = SPATIAL_CONFIG.DiffusionRadius
        local sigma = math.max(SPATIAL_CONFIG.Sigma, 1)
        local twoSigmaSq = 2 * sigma * sigma
        local vertWeight = SPATIAL_CONFIG.VerticalWeight
        local maxVert = SPATIAL_CONFIG.MaxVerticalDelta
        local minWeight = SPATIAL_CONFIG.MinEdgeWeight
        local maxNeighbors = SPATIAL_CONFIG.MaxNeighbors
        local totalLinks = 0

        for i = 1, count do
            local zA = zones[i]
            if zA and zA.Key and zA.Position then
                local list = {}
                for j = 1, count do
                    if i ~= j then
                        local zB = zones[j]
                        if zB and zB.Key and zB.Position then
                            local delta = zB.Position - zA.Position
                            local vert = math.abs(delta.Y)
                            if vert <= maxVert then
                                local horiz = Vector2.new(delta.X, delta.Z).Magnitude
                                local effDist = horiz + (vert * vertWeight)
                                if effDist <= radius then
                                    local w = math.exp(-(effDist * effDist) / twoSigmaSq)
                                    if w >= minWeight then
                                        table.insert(list, {
                                            Zone = zB,
                                            Key = zB.Key,
                                            Weight = w,
                                            Dist = effDist,
                                        })
                                    end
                                end
                            end
                        end
                    end
                end

                if #list > maxNeighbors then
                    table.sort(list, function(a, b) return a.Weight > b.Weight end)
                    for k = #list, maxNeighbors + 1, -1 do
                        list[k] = nil
                    end
                end

                neighborsMap[zA.Key] = list
                totalLinks += #list
            end
        end

        State.AI.BuiltGraphVersion = State.AI.ZoneGraphVersion
        return totalLinks
    end

    function DetectiveAI.EnsureZoneNeighbors()
        if not SPATIAL_CONFIG.Enabled then return end
        if State.AI.BuiltGraphVersion ~= State.AI.ZoneGraphVersion
            or (#State.PatrolZones > 1 and next(State.AI.ZoneNeighbors) == nil) then
            DetectiveAI.RebuildZoneNeighbors()
        end
    end

    function DetectiveAI.DiffuseHeatFromZone(sourceZone, foundCount)
        if not SPATIAL_CONFIG.Enabled or not sourceZone or not sourceZone.Key then return end
        DetectiveAI.EnsureZoneNeighbors()

        local neighbors = State.AI.ZoneNeighbors[sourceZone.Key]
        local now = os.time()
        local isHit = (foundCount or 0) > 0

        if isHit then
            local impulse = math.min(foundCount, 3) * SPATIAL_CONFIG.HitHeatGain
            if neighbors then
                for _, edge in ipairs(neighbors) do
                    local nKey = edge.Key
                    if nKey then
                        DetectiveAI.ApplyZoneDecay(nKey, now)
                        local nStat = DetectiveAI.GetOrCreateZoneStat(nKey)
                        local currentHeat = tonumber(nStat.SpatialHeat) or 0
                        nStat.SpatialHeat = math.clamp(currentHeat + (impulse * edge.Weight), 0, SPATIAL_CONFIG.MaxSpatialHeat)
                        nStat.LastUpdated = now
                    end
                end
            end
        else
            local selfStat = State.AI.ZoneStats[sourceZone.Key]
            if selfStat then
                local cooled = (tonumber(selfStat.SpatialHeat) or 0) * SPATIAL_CONFIG.MissSelfCoolFactor
                selfStat.SpatialHeat = cooled >= 0.005 and cooled or 0
            end

            if neighbors then
                for _, edge in ipairs(neighbors) do
                    local nStat = State.AI.ZoneStats[edge.Key]
                    if nStat and (tonumber(nStat.SpatialHeat) or 0) > 0 then
                        local updated = nStat.SpatialHeat - (SPATIAL_CONFIG.MissNeighborCoolRate * edge.Weight)
                        nStat.SpatialHeat = updated >= 0.005 and updated or 0
                        nStat.LastUpdated = now
                    end
                end
            end
        end
    end

    function DetectiveAI.ComputeZoneSpatialBonus(zone)
        if not SPATIAL_CONFIG.Enabled or not zone or not zone.Key then return 0 end

        local stat = State.AI.ZoneStats[zone.Key]
        local directHeat = stat and (tonumber(stat.SpatialHeat) or 0) or 0
        local directBonus = math.min(directHeat * SPATIAL_CONFIG.DirectHeatWeight, SPATIAL_CONFIG.MaxDirectBonus)

        local passiveBonus = 0
        local neighbors = State.AI.ZoneNeighbors[zone.Key]
        if neighbors and #neighbors > 0 then
            local weightedPull = 0
            local weightSum = 0
            for _, edge in ipairs(neighbors) do
                local nStat = State.AI.ZoneStats[edge.Key]
                if nStat then
                    local visits = tonumber(nStat.Visits) or 0
                    if visits > 0.25 then
                        local hits = tonumber(nStat.Hits) or 0
                        local nRate = (hits + 0.5) / (visits + 1.5)
                        local excess = math.max(0, nRate - 0.35)
                        weightedPull += excess * edge.Weight
                        weightSum += edge.Weight
                    end
                end
            end

            if weightSum > 0 then
                passiveBonus = math.min((weightedPull / weightSum) * SPATIAL_CONFIG.PassivePullWeight, SPATIAL_CONFIG.MaxPassiveBonus)
            end
        end

        return math.min(directBonus + passiveBonus, SPATIAL_CONFIG.MaxTotalBonus)
    end

    function DetectiveAI.GetOrCreateZoneStat(zoneKey)
        local stat = State.AI.ZoneStats[zoneKey]
        if not stat then
            stat = {
                Visits = 0,
                Hits = 0,
                Misses = 0,
                LastVisited = 0,
                LastUpdated = os.time(),
                TotalFound = 0,
                Density = 1,
                SpatialHeat = 0,
            }
            State.AI.ZoneStats[zoneKey] = stat
        else
            if not stat.LastUpdated then stat.LastUpdated = os.time() end
            if stat.SpatialHeat == nil then stat.SpatialHeat = 0 end
        end
        return stat
    end

    function DetectiveAI.ApplyZoneDecay(zoneKey, nowUnix)
        local stat = State.AI.ZoneStats[zoneKey]
        if not stat then return nil end

        local now = nowUnix or os.time()
        local lastUpdated = tonumber(stat.LastUpdated) or now
        local dt = math.max(0, now - lastUpdated)

        if dt < DECAY_CONFIG.MinDeltaSeconds then
            stat.LastUpdated = lastUpdated
            return stat
        end

        local profile = DetectiveAI.GetActiveProfile()
        local factor = 0.5 ^ (dt / profile.HalfLifeSeconds)
        local heatHalfLife = math.max(45, profile.HalfLifeSeconds * SPATIAL_CONFIG.HeatHalfLifeRatio)
        local heatFactor = 0.5 ^ (dt / heatHalfLife)

        local oldVisits = tonumber(stat.Visits) or 0
        stat.Visits = oldVisits * factor
        stat.Hits = (tonumber(stat.Hits) or 0) * factor
        stat.Misses = (tonumber(stat.Misses) or 0) * factor
        stat.TotalFound = (tonumber(stat.TotalFound) or 0) * factor
        stat.SpatialHeat = (tonumber(stat.SpatialHeat) or 0) * heatFactor
        if stat.SpatialHeat < 0.005 then stat.SpatialHeat = 0 end
        stat.LastUpdated = now

        State.AI.TotalVisits = math.max(0, (tonumber(State.AI.TotalVisits) or 0) - (oldVisits - stat.Visits))

        if stat.Visits < DECAY_CONFIG.MinZoneWeight
            and stat.Hits < DECAY_CONFIG.MinZoneWeight
            and stat.SpatialHeat < DECAY_CONFIG.MinZoneWeight then
            State.AI.TotalVisits = math.max(0, (tonumber(State.AI.TotalVisits) or 0) - stat.Visits)
            State.AI.ZoneStats[zoneKey] = nil
            return nil
        end

        return stat
    end

    function DetectiveAI.DecayAllZones(extraMultiplier, heatMultiplier)
        local now = os.time()
        local mult = (type(extraMultiplier) == "number") and math.clamp(extraMultiplier, 0.05, 1.0) or 1.0
        local hMult = (type(heatMultiplier) == "number") and math.clamp(heatMultiplier, 0.05, 1.0) or mult
        local newTotalVisits = 0
        local prunedCount = 0

        for zoneKey, _ in pairs(State.AI.ZoneStats) do
            local stat = DetectiveAI.ApplyZoneDecay(zoneKey, now)
            if stat then
                if mult < 1.0 then
                    stat.Visits *= mult
                    stat.Hits *= mult
                    stat.Misses *= mult
                    stat.TotalFound *= mult
                end
                if hMult < 1.0 then
                    stat.SpatialHeat = (tonumber(stat.SpatialHeat) or 0) * hMult
                    if stat.SpatialHeat < 0.005 then stat.SpatialHeat = 0 end
                end

                if stat.Visits < DECAY_CONFIG.MinZoneWeight
                    and stat.Hits < DECAY_CONFIG.MinZoneWeight
                    and (tonumber(stat.SpatialHeat) or 0) < DECAY_CONFIG.MinZoneWeight then
                    State.AI.ZoneStats[zoneKey] = nil
                    prunedCount += 1
                else
                    stat.LastUpdated = now
                    newTotalVisits += stat.Visits
                end
            else
                prunedCount += 1
            end
        end

        State.AI.TotalVisits = newTotalVisits
        State.AI.LastGlobalDecay = now
        return prunedCount, newTotalVisits
    end

    function DetectiveAI.ApplyFeatureDecay(bucketName, key, nowUnix)
        local bucket = State.AI.FeatureConfidence[bucketName]
        if not bucket then return nil end

        local rawVal = bucket[key]
        if type(rawVal) ~= "number" then return nil end

        local tsBucket = State.AI.FeatureTimestamps[bucketName]
        if not tsBucket then
            tsBucket = {}
            State.AI.FeatureTimestamps[bucketName] = tsBucket
        end

        local now = nowUnix or os.time()
        local lastUpdated = tonumber(tsBucket[key]) or now
        local dt = math.max(0, now - lastUpdated)

        if dt < DECAY_CONFIG.MinDeltaSeconds then
            tsBucket[key] = lastUpdated
            return rawVal
        end

        local baseline = DECAY_CONFIG.FeatureBaseline[bucketName] or 0.35
        local halfLife = getFeatureHalfLife(bucketName)
        local factor = 0.5 ^ (dt / halfLife)
        local decayed = math.clamp(baseline + ((rawVal - baseline) * factor), 0.05, 1.0)

        if math.abs(decayed - baseline) <= DECAY_CONFIG.FeaturePruneEpsilon and dt >= halfLife then
            bucket[key] = nil
            tsBucket[key] = nil
            return nil
        end

        bucket[key] = decayed
        tsBucket[key] = now
        return decayed
    end

    function DetectiveAI.GetFeatureConfidence(bucketName, key, fallback)
        if not key or key == "" then return fallback end
        local val = DetectiveAI.ApplyFeatureDecay(bucketName, key)
        return val ~= nil and val or fallback
    end

    function DetectiveAI.DecayAllFeatures()
        local now = os.time()
        local pruned = 0
        for _, bucketName in ipairs({ "Mesh", "Name", "Prompt", "Visual" }) do
            local bucket = State.AI.FeatureConfidence[bucketName]
            if type(bucket) == "table" then
                for key, _ in pairs(bucket) do
                    if DetectiveAI.ApplyFeatureDecay(bucketName, key, now) == nil then
                        pruned += 1
                    end
                end
            end
        end
        return pruned
    end

    function DetectiveAI.ApplyRoundDecay()
        local profile = DetectiveAI.GetActiveProfile()
        local prunedZones, totalVisits = DetectiveAI.DecayAllZones(profile.RoundDecayFactor, SPATIAL_CONFIG.RoundHeatDecayFactor)
        local prunedFeatures = DetectiveAI.DecayAllFeatures()
        return prunedZones, totalVisits, prunedFeatures
    end

    function DetectiveAI.ResetRoundMemory(keepZoneHeatmap)
        table.clear(State.CollectedCache)
        table.clear(State.TempBlacklist)
        table.clear(State.AI.LiveAlerts)
        table.clear(State.AI.FailCounts)

        if not keepZoneHeatmap then
            State.AI.TotalVisits = 0
            table.clear(State.AI.ZoneStats)
        else
            for _, stat in pairs(State.AI.ZoneStats) do
                stat.LastVisited = 0
            end
            DetectiveAI.ApplyRoundDecay()
        end
    end

    local function getDefaultRemoteAdapter()
        local remote = ReplicatedStorage:FindFirstChild(PERSIST_CONFIG.RemoteName)
        if not (remote and remote:IsA("RemoteFunction")) then return nil end
        return {
            Read = function()
                local ok, res = pcall(function() return remote:InvokeServer("Load") end)
                return ok and res or nil
            end,
            Write = function(jsonStr)
                local ok, res = pcall(function() return remote:InvokeServer("Save", jsonStr) end)
                return ok and res == true
            end,
        }
    end

    local function resolveAdapter()
        return State.AI.StorageAdapter or getDefaultRemoteAdapter()
    end

    local function setToBoundedArray(setTbl, limit)
        local out = {}
        if type(setTbl) ~= "table" then return out end
        for key, val in pairs(setTbl) do
            if val == true and type(key) == "string" and #key > 0 then
                table.insert(out, key)
                if #out >= limit then break end
            end
        end
        table.sort(out)
        return out
    end

    local function pruneConfidenceBucket(bucketName, limit)
        local bucket = State.AI.FeatureConfidence[bucketName]
        local tsBucket = State.AI.FeatureTimestamps[bucketName] or {}
        local entries = {}
        if type(bucket) ~= "table" then return {}, {} end

        local now = os.time()
        for key, _ in pairs(bucket) do
            if type(key) == "string" then
                local val = DetectiveAI.ApplyFeatureDecay(bucketName, key, now)
                if type(val) == "number" then
                    table.insert(entries, {
                        k = key,
                        v = math.clamp(val, 0.05, 1.0),
                        ts = math.floor(tonumber(tsBucket[key]) or now),
                    })
                end
            end
        end

        table.sort(entries, function(a, b) return a.v > b.v end)

        local outVals, outTs = {}, {}
        for i = 1, math.min(#entries, limit) do
            local e = entries[i]
            outVals[e.k] = round3(e.v)
            outTs[e.k] = e.ts
        end
        return outVals, outTs
    end

    local function serializeZoneStats(zoneStats, limit)
        local entries = {}
        if type(zoneStats) ~= "table" then return {} end

        local now = os.time()
        for key, stat in pairs(zoneStats) do
            if type(key) == "string" and type(stat) == "table" then
                local visits = math.max(0, tonumber(stat.Visits) or 0)
                local hits = math.max(0, tonumber(stat.Hits) or 0)
                local heat = math.clamp(tonumber(stat.SpatialHeat) or 0, 0, SPATIAL_CONFIG.MaxSpatialHeat)
                table.insert(entries, {
                    key = key,
                    weight = (hits * 3) + visits + (heat * 1.5),
                    data = {
                        Visits = round3(visits),
                        Hits = round3(hits),
                        Misses = round3(math.max(0, tonumber(stat.Misses) or 0)),
                        TotalFound = round3(math.max(0, tonumber(stat.TotalFound) or 0)),
                        Density = math.max(1, math.floor(tonumber(stat.Density) or 1)),
                        SpatialHeat = round3(heat),
                        LastUpdated = math.floor(tonumber(stat.LastUpdated) or now),
                    },
                })
            end
        end

        table.sort(entries, function(a, b) return a.weight > b.weight end)

        local out = {}
        for i = 1, math.min(#entries, limit) do
            out[entries[i].key] = entries[i].data
        end
        return out
    end

    local function serializeCooldownSpatial()
        local out = {
            DormsDoorPos = State.CooldownMemory.DormsDoorCF and vecToTable(State.CooldownMemory.DormsDoorCF.Position) or nil,
            DormsEntryDir = vecToTable(State.CooldownMemory.DormsEntryDir),
            ElevatorPanelOffset = vecToTable(State.CooldownMemory.ElevatorPanelOffset),
            LearnedStages = {},
        }
        for stageKey, list in pairs(State.CooldownMemory.LearnedStages or {}) do
            if type(list) == "table" and #list > 0 then
                local arr = {}
                for _, item in ipairs(list) do
                    table.insert(arr, {
                        StandPos = vecToTable(item.StandPos),
                        StandOffset = vecToTable(item.StandOffset),
                        FacingDir = vecToTable(item.FacingDir),
                        Confidence = round3(item.Confidence or 0.5),
                        Success = math.floor(item.Success or 0),
                        Fail = math.floor(item.Fail or 0),
                        UpdatedAt = math.floor(item.UpdatedAt or os.time()),
                    })
                end
                out.LearnedStages[stageKey] = arr
            end
        end
        return out
    end

    local function deserializeCooldownSpatial(tbl)
        if type(tbl) ~= "table" then return end
        local doorPos = tableToVec(tbl.DormsDoorPos)
        local entryDir = tableToVec(tbl.DormsEntryDir)
        if doorPos then
            State.CooldownMemory.DormsDoorCF = entryDir
                and getSafeLookCFrame(doorPos, doorPos + entryDir)
                or CFrame.new(doorPos)
        end
        if entryDir then
            State.CooldownMemory.DormsEntryDir = entryDir
        end
        local panelOff = tableToVec(tbl.ElevatorPanelOffset)
        if panelOff then
            State.CooldownMemory.ElevatorPanelOffset = panelOff
        end
        if type(tbl.LearnedStages) == "table" then
            State.CooldownMemory.LearnedStages = State.CooldownMemory.LearnedStages or {}
            for stageKey, arr in pairs(tbl.LearnedStages) do
                if type(arr) == "table" then
                    local restored = {}
                    for _, item in ipairs(arr) do
                        local sp = tableToVec(item.StandPos)
                        local so = tableToVec(item.StandOffset)
                        if sp or so then
                            table.insert(restored, {
                                StandPos = sp,
                                StandOffset = so,
                                FacingDir = tableToVec(item.FacingDir),
                                Confidence = math.clamp(tonumber(item.Confidence) or 0.55, 0.05, 1.0),
                                Success = math.max(0, tonumber(item.Success) or 0),
                                Fail = math.max(0, tonumber(item.Fail) or 0),
                                UpdatedAt = tonumber(item.UpdatedAt) or os.time(),
                            })
                        end
                    end
                    State.CooldownMemory.LearnedStages[stageKey] = restored
                end
            end
        end
    end

    function DetectiveAI.SetStorageAdapter(adapter)
        State.AI.StorageAdapter = adapter
    end

    function DetectiveAI.ExportMemoryTable()
        DetectiveAI.DecayAllZones()
        DetectiveAI.DecayAllFeatures()

        local meshVals, meshTs = pruneConfidenceBucket("Mesh", PERSIST_CONFIG.MaxFeaturesPerBucket)
        local nameVals, nameTs = pruneConfidenceBucket("Name", PERSIST_CONFIG.MaxFeaturesPerBucket)
        local promptVals, promptTs = pruneConfidenceBucket("Prompt", PERSIST_CONFIG.MaxFeaturesPerBucket)
        local visVals, visTs = pruneConfidenceBucket("Visual", PERSIST_CONFIG.MaxFeaturesPerBucket)

        return {
            SchemaVersion = PERSIST_CONFIG.SchemaVersion,
            PlaceId = game.PlaceId,
            SavedAt = os.time(),
            MatchProfile = State.AI.MatchProfile,
            Learned = {
                Names = setToBoundedArray(State.LearnedEvidenceNames, PERSIST_CONFIG.MaxFeaturesPerBucket),
                Meshes = setToBoundedArray(State.LearnedMeshIds, PERSIST_CONFIG.MaxFeaturesPerBucket),
                Prompts = setToBoundedArray(State.LearnedPromptTexts, PERSIST_CONFIG.MaxFeaturesPerBucket),
            },
            FeatureConfidence = {
                Mesh = meshVals,
                Name = nameVals,
                Prompt = promptVals,
                Visual = visVals,
            },
            FeatureTimestamps = {
                Mesh = meshTs,
                Name = nameTs,
                Prompt = promptTs,
                Visual = visTs,
            },
            Heatmap = {
                TotalVisits = round3(math.max(0, tonumber(State.AI.TotalVisits) or 0)),
                ZoneStats = serializeZoneStats(State.AI.ZoneStats, PERSIST_CONFIG.MaxZones),
            },
            CooldownSpatial = serializeCooldownSpatial(),
        }
    end

    function DetectiveAI.SerializeMemory()
        local payload = DetectiveAI.ExportMemoryTable()
        local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
        if not ok then
            warn("[DetectiveAI] JSONEncode hatası:", encoded)
            return nil
        end
        return encoded
    end

    function DetectiveAI.ImportMemoryTable(data)
        if type(data) ~= "table" then return false, "Geçersiz veri formatı" end
        if data.SchemaVersion and data.SchemaVersion ~= 1 and data.SchemaVersion ~= 2 and data.SchemaVersion ~= PERSIST_CONFIG.SchemaVersion then
            return false, "Uyumsuz şema sürümü"
        end

        local savedAt = math.floor(tonumber(data.SavedAt) or os.time())
        local loadedSignatures, loadedZones = 0, 0

        if type(data.MatchProfile) == "string" then
            DetectiveAI.SetMatchProfile(data.MatchProfile)
        end

        if type(data.Learned) == "table" then
            local function loadSet(srcArray, dstSet)
                if type(srcArray) ~= "table" then return end
                for _, item in ipairs(srcArray) do
                    if type(item) == "string" and #item > 0 then
                        dstSet[item] = true
                        loadedSignatures += 1
                    end
                end
            end
            loadSet(data.Learned.Names, State.LearnedEvidenceNames)
            loadSet(data.Learned.Meshes, State.LearnedMeshIds)
            loadSet(data.Learned.Prompts, State.LearnedPromptTexts)
        end

        if type(data.FeatureConfidence) == "table" then
            local allSrcTs = type(data.FeatureTimestamps) == "table" and data.FeatureTimestamps or {}
            for _, bucketName in ipairs({ "Mesh", "Name", "Prompt", "Visual" }) do
                local srcBucket = data.FeatureConfidence[bucketName]
                local srcTsBucket = type(allSrcTs[bucketName]) == "table" and allSrcTs[bucketName] or {}
                local dstBucket = State.AI.FeatureConfidence[bucketName]
                local dstTsBucket = State.AI.FeatureTimestamps[bucketName]

                if type(srcBucket) == "table" and type(dstBucket) == "table" then
                    for key, val in pairs(srcBucket) do
                        if type(key) == "string" and type(val) == "number" then
                            dstBucket[key] = math.clamp(val, 0.05, 1.0)
                            dstTsBucket[key] = math.floor(tonumber(srcTsBucket[key]) or savedAt)
                        end
                    end
                end
            end
        end

        if type(data.Heatmap) == "table" and type(data.Heatmap.ZoneStats) == "table" then
            for zoneKey, stat in pairs(data.Heatmap.ZoneStats) do
                if type(zoneKey) == "string" and type(stat) == "table" then
                    State.AI.ZoneStats[zoneKey] = {
                        Visits = math.max(0, tonumber(stat.Visits) or 0),
                        Hits = math.max(0, tonumber(stat.Hits) or 0),
                        Misses = math.max(0, tonumber(stat.Misses) or 0),
                        TotalFound = math.max(0, tonumber(stat.TotalFound) or 0),
                        Density = math.max(1, math.floor(tonumber(stat.Density) or 1)),
                        SpatialHeat = math.clamp(tonumber(stat.SpatialHeat) or 0, 0, SPATIAL_CONFIG.MaxSpatialHeat),
                        LastVisited = 0,
                        LastUpdated = math.floor(tonumber(stat.LastUpdated) or savedAt),
                    }
                    loadedZones += 1
                end
            end
        end

        if type(data.CooldownSpatial) == "table" then
            deserializeCooldownSpatial(data.CooldownSpatial)
        end

        local prunedZones = DetectiveAI.DecayAllZones()
        local prunedFeatures = DetectiveAI.DecayAllFeatures()
        updateAITelemetry()

        return true, string.format(
            "%d imza, %d oda yüklendi (%d/%d budandı)",
            loadedSignatures, loadedZones, prunedZones, prunedFeatures
        )
    end

    function DetectiveAI.DeserializeMemory(rawJson)
        if type(rawJson) ~= "string" or #rawJson < 2 then return false, "Boş JSON" end
        local ok, decoded = pcall(HttpService.JSONDecode, HttpService, rawJson)
        if not ok then
            warn("[DetectiveAI] JSONDecode hatası:", decoded)
            return false, "Bozuk JSON"
        end
        return DetectiveAI.ImportMemoryTable(decoded)
    end

    function DetectiveAI.FlushSave()
        local adapter = resolveAdapter()
        if not adapter or type(adapter.Write) ~= "function" then
            return false, "Depolama adaptörü bulunamadı"
        end
        local jsonStr = DetectiveAI.SerializeMemory()
        if not jsonStr then return false, "JSON üretilemedi" end
        if adapter.Write(jsonStr) then
            State.AI.SaveDirty = false
            State.AI.LastSaveTime = os.clock()
            return true, "Kaydedildi"
        end
        return false, "Yazma başarısız"
    end

    function DetectiveAI.RequestSave()
        State.AI.SaveDirty = true
        if State.AI.SaveScheduled then return end
        State.AI.SaveScheduled = true

        task.delay(PERSIST_CONFIG.AutoSaveDebounce, function()
            State.AI.SaveScheduled = false
            if not State.AI.SaveDirty then return end
            local elapsed = os.clock() - State.AI.LastSaveTime
            if elapsed < PERSIST_CONFIG.MinSaveInterval then
                task.wait(PERSIST_CONFIG.MinSaveInterval - elapsed)
            end
            if State.AI.SaveDirty then
                DetectiveAI.FlushSave()
            end
        end)
    end

    function DetectiveAI.LoadMemoryFromStorage()
        local adapter = resolveAdapter()
        if not adapter or type(adapter.Read) ~= "function" then
            return false, "Depolama adaptörü yok"
        end
        local rawJson = adapter.Read()
        if not rawJson then return false, "Önceki oturum kaydı yok" end
        local ok, msg = DetectiveAI.DeserializeMemory(rawJson)
        if ok then updateUIStatus("AI Hafıza: " .. msg) end
        return ok, msg
    end

    function DetectiveAI.ReinforceFeature(bucketName, key, delta)
        if not key or key == "" then return end
        local bucket = State.AI.FeatureConfidence[bucketName]
        if not bucket then return end
        local tsBucket = State.AI.FeatureTimestamps[bucketName]
        if not tsBucket then
            tsBucket = {}
            State.AI.FeatureTimestamps[bucketName] = tsBucket
        end

        local baseline = DECAY_CONFIG.FeatureBaseline[bucketName] or 0.35
        local current = DetectiveAI.ApplyFeatureDecay(bucketName, key) or baseline
        bucket[key] = math.clamp(current + (delta or 0.25), 0.05, 1.0)
        tsBucket[key] = os.time()
        DetectiveAI.RequestSave()
    end

    function DetectiveAI.RecordZoneVisit(zone, foundCount)
        if not zone or not zone.Key then return end
        DetectiveAI.ApplyZoneDecay(zone.Key)
        local stat = DetectiveAI.GetOrCreateZoneStat(zone.Key)

        State.AI.TotalVisits = (tonumber(State.AI.TotalVisits) or 0) + 1
        stat.Visits += 1
        stat.LastVisited = os.clock()
        stat.LastUpdated = os.time()

        local found = foundCount or 0
        if found > 0 then
            stat.Hits += 1
            stat.TotalFound += found
            DetectiveAI.DiffuseHeatFromZone(zone, found)
            DetectiveAI.RequestSave()
        else
            stat.Misses += 1
            DetectiveAI.DiffuseHeatFromZone(zone, 0)
            if math.floor(State.AI.TotalVisits) % 5 == 0 then
                DetectiveAI.RequestSave()
            end
        end
    end

    function DetectiveAI.ScoreCandidate(rootObj, anchorPart, promptObj)
        if not rootObj or not anchorPart then return -999, "Geçersiz nesne" end
        if DetectiveAI.IsTempBlacklisted(rootObj) or State.CollectedCache[rootObj] then
            return -500, "Kara liste/Toplanmış"
        end

        local rLower = string.lower(rootObj.Name)
        local aLower = string.lower(anchorPart.Name)
        local objTxt = promptObj and string.lower(promptObj.ObjectText or "") or ""
        local actTxt = promptObj and string.lower(promptObj.ActionText or "") or ""
        local combined = string.format("%s %s %s %s", rLower, aLower, objTxt, actTxt)

        if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat") or matchesKeyword(combined, CONFIG.BoatNames) then
            return -999, "Tekne/Koltuk filtresi"
        end
        if State.ForceWhitelistObjects[rootObj] or State.ForceWhitelistObjects[anchorPart] then
            return 100, "Manuel Whitelist"
        end

        local score = 0
        local strongSignalCount = 0
        local reasons = {}

        for _, mId in ipairs(collectMeshIds(rootObj) or {}) do
            if State.LearnedMeshIds[mId] then
                local conf = DetectiveAI.GetFeatureConfidence("Mesh", mId, 0.85)
                score += math.floor(45 * conf)
                strongSignalCount += 1
                table.insert(reasons, "Mesh")
                break
            end
        end

        if #objTxt >= 3 and State.LearnedPromptTexts[objTxt] then
            local conf = DetectiveAI.GetFeatureConfidence("Prompt", objTxt, 0.80)
            score += math.floor(32 * conf)
            strongSignalCount += 1
            table.insert(reasons, "PromptObj")
        elseif #actTxt >= 4 and State.LearnedPromptTexts[actTxt] then
            local conf = DetectiveAI.GetFeatureConfidence("Prompt", actTxt, 0.70)
            score += math.floor(24 * conf)
            strongSignalCount += 1
            table.insert(reasons, "PromptAct")
        end

        if State.LearnedEvidenceNames[rLower] or State.LearnedEvidenceNames[aLower] then
            local conf = DetectiveAI.GetFeatureConfidence("Name", rLower, nil)
                or DetectiveAI.GetFeatureConfidence("Name", aLower, 0.75)
            score += math.floor(26 * conf)
            strongSignalCount += 1
            table.insert(reasons, "İsim")
        end

        local visSig = DetectiveAI.BuildVisualSignature(anchorPart)
        if visSig then
            local visConf = DetectiveAI.GetFeatureConfidence("Visual", visSig, nil)
            if visConf then
                local isCommonMat = anchorPart.Material == Enum.Material.Plastic
                    or anchorPart.Material == Enum.Material.SmoothPlastic
                if strongSignalCount > 0 or not isCommonMat then
                    local maxWeight = isCommonMat and 8 or 16
                    score += math.floor(maxWeight * visConf)
                    table.insert(reasons, "Görsel")
                end
            end
        end

        if matchesKeyword(combined, CONFIG.PromptBlacklist)
            or matchesKeyword(rLower .. " " .. aLower, CONFIG.NonEvidencePropBlacklist) then
            score -= 70
            table.insert(reasons, "Blacklist(-)")
        end

        if matchesKeyword(combined, AI_CONFIG.SoftTrapKeywords) then
            score -= 40
            table.insert(reasons, "Tuzak(-)")
        end

        return score, table.concat(reasons, "+")
    end

    function DetectiveAI.SelectNextPatrolZone(currentPos, boatPos, inventoryFillRatio)
        if #State.PatrolZones == 0 then return nil, 0 end

        if (os.time() - (State.AI.LastGlobalDecay or 0)) >= DECAY_CONFIG.BatchInterval then
            DetectiveAI.DecayAllZones()
            DetectiveAI.DecayAllFeatures()
        end

        DetectiveAI.EnsureZoneNeighbors()

        local profile = DetectiveAI.GetActiveProfile()
        local now = os.clock()
        local totalVisits = math.max(tonumber(State.AI.TotalVisits) or 0, 1)
        local fill = math.clamp(inventoryFillRatio or 0, 0, 1)

        local bestZone = nil
        local bestScore = -math.huge

        for _, zone in ipairs(State.PatrolZones) do
            local stat = DetectiveAI.GetOrCreateZoneStat(zone.Key)
            local hitRate = (stat.Hits + 1) / (stat.Visits + 2)
            local ucbBonus = profile.ExplorationC * math.sqrt(math.log(totalVisits + 2) / (stat.Visits + 1))

            local elapsed = stat.LastVisited > 0 and (now - stat.LastVisited) or (profile.StalenessWindow * 1.3)
            local stalenessBonus = math.min(elapsed / profile.StalenessWindow, 1.0) * 0.45
            local densityBonus = math.min((zone.Density or 1) * 0.06, 0.35)
            local customBonus = zone.IsCustom and 0.25 or 0
            local spatialBonus = DetectiveAI.ComputeZoneSpatialBonus(zone)

            local distPenalty = 0
            if currentPos then
                local delta = zone.Position - currentPos
                local horiz = Vector2.new(delta.X, delta.Z).Magnitude
                local vert = math.abs(delta.Y)
                local effDist = horiz + (vert * AI_CONFIG.VerticalPatrolWeight)
                distPenalty = math.min(effDist / 350, 0.85)
            end

            local boatRouteBonus = 0
            if boatPos and fill >= 0.7 then
                local boatDist = (zone.Position - boatPos).Magnitude
                boatRouteBonus = (1 - math.min(boatDist / 300, 1)) * 0.4 * fill
            end

            local recentCooldownPenalty = (stat.LastVisited > 0 and elapsed < profile.RecentCooldown) and 1.5 or 0
            local finalScore = (hitRate * 1.2) + ucbBonus + stalenessBonus + densityBonus
                + customBonus + spatialBonus + boatRouteBonus - distPenalty - recentCooldownPenalty

            if finalScore > bestScore then
                bestScore = finalScore
                bestZone = zone
            end
        end

        return bestZone, bestScore
    end

    function DetectiveAI.StartLiveWatcher()
        if State.AI.WatcherConn then
            pcall(function() State.AI.WatcherConn:Disconnect() end)
            State.AI.WatcherConn = nil
        end
        if State.AI.WatcherRemoveConn then
            pcall(function() State.AI.WatcherRemoveConn:Disconnect() end)
            State.AI.WatcherRemoveConn = nil
        end

        State.AI.WatcherConn = Workspace.DescendantAdded:Connect(function(desc)
            if not isInteractableClass(desc) then return end

            task.defer(function()
                if not desc or not desc.Parent or isPlayerCharacterDescendant(desc) then return end
                State.AI.InteractiveRegistry[desc] = true

                if desc:IsA("ProximityPrompt") and safeIsDepositPrompt(desc, true) then return end

                local rootObj, anchorPart = resolveEvidenceRoot(desc)
                if not rootObj or not anchorPart then return end

                local promptObj = desc:IsA("ProximityPrompt") and desc or nil
                local score, reason = DetectiveAI.ScoreCandidate(rootObj, anchorPart, promptObj)
                if score >= AI_CONFIG.AlertScoreThreshold then
                    local cf = getTargetCFrame(anchorPart) or getTargetCFrame(rootObj)
                    if cf then
                        State.AI.LiveAlerts[rootObj] = {
                            Root = rootObj,
                            Anchor = anchorPart,
                            Prompt = promptObj,
                            Position = cf.Position,
                            Score = score,
                            Reason = reason,
                            DetectedAt = os.clock(),
                        }
                    end
                end
            end)
        end)

        State.AI.WatcherRemoveConn = Workspace.DescendantRemoving:Connect(function(desc)
            if State.AI.InteractiveRegistry[desc] then
                State.AI.InteractiveRegistry[desc] = nil
            end
        end)
    end

    function DetectiveAI.EnsureInteractiveRegistry()
        if not State.AI.RegistryPrimed then
            State.AI.RegistryPrimed = true
            for _, desc in ipairs(Workspace:GetDescendants()) do
                if isInteractableClass(desc) and not isPlayerCharacterDescendant(desc) then
                    State.AI.InteractiveRegistry[desc] = true
                end
            end
        end

        if not State.AI.WatcherConn then
            DetectiveAI.StartLiveWatcher()
        end
    end

    function DetectiveAI.RecordInteractionOutcome(evInfo, success, _reason)
        if not evInfo or not evInfo.Object then return end
        local rootObj = evInfo.Object
        local anchorPart = evInfo.AnchorPart
        local interact = evInfo.Interact
        local isPrompt = interact and interact:IsA("ProximityPrompt")
        local genericNames = CONFIG.GenericObjectNames or {}

        if success then
            State.CollectedCache[rootObj] = true
            State.TempBlacklist[rootObj] = nil
            State.AI.FailCounts[rootObj] = nil
            State.AI.LiveAlerts[rootObj] = nil

            local rLower = string.lower(rootObj.Name)
            local aLower = anchorPart and string.lower(anchorPart.Name) or ""

            if not genericNames[rLower] and #rLower >= 2 then
                State.LearnedEvidenceNames[rLower] = true
                DetectiveAI.ReinforceFeature("Name", rLower, 0.22)
            end
            if anchorPart and not genericNames[aLower] and #aLower >= 2 then
                State.LearnedEvidenceNames[aLower] = true
                DetectiveAI.ReinforceFeature("Name", aLower, 0.18)
            end

            for _, mId in ipairs(collectMeshIds(rootObj) or {}) do
                State.LearnedMeshIds[mId] = true
                DetectiveAI.ReinforceFeature("Mesh", mId, 0.25)
            end

            if anchorPart then
                local visSig = DetectiveAI.BuildVisualSignature(anchorPart)
                if visSig then
                    DetectiveAI.ReinforceFeature("Visual", visSig, 0.15)
                end
            end

            if isPrompt then
                local objTxt = string.lower(interact.ObjectText or "")
                local actTxt = string.lower(interact.ActionText or "")
                if #objTxt >= 3 and not genericNames[objTxt] then
                    State.LearnedPromptTexts[objTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", objTxt, 0.22)
                end
                if #actTxt >= 4 and actTxt ~= "interact" and actTxt ~= "use" then
                    State.LearnedPromptTexts[actTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", actTxt, 0.15)
                end
            end

            if evInfo.CFrame then
                local pos = evInfo.CFrame.Position
                for _, zone in ipairs(State.PatrolZones) do
                    if (zone.Position - pos).Magnitude <= AI_CONFIG.ZoneMergeRadius * 1.5 then
                        DetectiveAI.RecordZoneVisit(zone, 1)
                        break
                    end
                end
            end
        else
            local fails = (State.AI.FailCounts[rootObj] or 0) + 1
            State.AI.FailCounts[rootObj] = fails
            local stepIndex = math.min(fails, #SCAN_CONFIG.BackoffSteps)
            State.TempBlacklist[rootObj] = os.clock() + SCAN_CONFIG.BackoffSteps[stepIndex]

            if fails >= 2 and not State.ForceWhitelistObjects[rootObj] then
                local rLower = string.lower(rootObj.Name)
                if State.AI.FeatureConfidence.Name[rLower] then
                    DetectiveAI.ReinforceFeature("Name", rLower, -0.20)
                end
                if isPrompt then
                    local objTxt = string.lower(interact.ObjectText or "")
                    if State.AI.FeatureConfidence.Prompt[objTxt] then
                        DetectiveAI.ReinforceFeature("Prompt", objTxt, -0.20)
                    end
                end
            end
        end
    end

    function DetectiveAI.ComputeTargetUtility(aiScore, priority, targetPos, refPos, interactObj, isLiveAlert)
        local delta = targetPos - refPos
        local horizDist = Vector2.new(delta.X, delta.Z).Magnitude
        local vertDist = math.abs(delta.Y)

        local effectiveDist = horizDist + (vertDist * SCAN_CONFIG.VerticalWeight)
        local distScore = 100 / (1 + (effectiveDist / 38))

        local holdPenalty = 0
        if interactObj and interactObj:IsA("ProximityPrompt") then
            holdPenalty = math.min((interactObj.HoldDuration or 0) * 6, 18)
        end

        local priorityBonus = (priority == 1) and 28 or ((priority == 2) and 10 or 0)
        local liveBonus = isLiveAlert and 14 or 0

        return (aiScore * 0.85) + distScore + priorityBonus + liveBonus - holdPenalty
    end

    function DetectiveAI.Cleanup()
        if State.AI.WatcherConn then
            pcall(function() State.AI.WatcherConn:Disconnect() end)
            State.AI.WatcherConn = nil
        end
        if State.AI.WatcherRemoveConn then
            pcall(function() State.AI.WatcherRemoveConn:Disconnect() end)
            State.AI.WatcherRemoveConn = nil
        end
        for _, conn in ipairs(RuntimeCache.CharConns) do
            pcall(function() conn:Disconnect() end)
        end
        table.clear(RuntimeCache.CharConns)
        if State.AI.SaveDirty then
            pcall(DetectiveAI.FlushSave)
        end
    end
end

-- ==========================================
-- 6. COOLDOWN MEKÂNSAL AI & ÖĞRENME MOTORU (V5.0)
-- (360° Raycast Çevre Algılama + LOS + Engelden Kaçınma + Pekiştirmeli Öğrenme)
-- ==========================================
do
    local activeCooldownTween = nil
    local activeTempConns = {}
    local lastBtnClickAt = 0

    local CD_CONFIG = {
        DoorOpenKeywords = { "open door", "open" },
        DoorRejectKeywords = { "close door", "close" },
        LobbyKeywords = { "lobby" },
        FacilityKeywords = { "facility" },
        DoorProbeKeywords = { "door", "button", "panel", "elevator", "lift", "switch", "keypad", "dorms", "station" },
        PanelProbeKeywords = { "lobby", "facility", "button", "panel", "elevator", "lift", "console", "screen", "keypad", "switch" },
        MapElevatorKeywords = { "elevator", "lift" },
        MapDormsKeywords = { "dorm", "dorms", "station" },

        PromptDetectRadius = 18,
        LocalProbeRadius = 24,
        StandRings = { 3.1, 4.6 },
        StandAngles = 8,
        MaxLearnedPerStage = 6,
        SpotMergeDist = 2.0,
        PromptAppearTimeout = 1.6,
        SpotWaitSeconds = 0.72,
        DoorOpenWait = 1.45,
        ElevatorRideMaxWait = 6.0,
        ElevatorPostMoveDoorWait = 1.4,
        ElevatorStaticDoorWait = 2.5,
        ForwardWalkDistance = 11,
        LobbyWaitSeconds = 1.0,
        ReturnWaitSeconds = 1.0,
        DefaultMoveSpeed = 48,
    }

    local function clearTempConns()
        for i = #activeTempConns, 1, -1 do
            pcall(function() activeTempConns[i]:Disconnect() end)
            activeTempConns[i] = nil
        end
    end

    local function trackTempConn(conn)
        if conn then
            table.insert(activeTempConns, conn)
        end
        return conn
    end

    local function isTokenAlive(token)
        return State.CooldownRefreshing == true and State.CooldownToken == token
    end

    local function setCooldownButtonUI(running)
        if UI.CooldownBtn and UI.CooldownBtn.Parent then
            if running then
                UI.CooldownBtn.Text = "Cooldown Durdur"
                UI.CooldownBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
            else
                UI.CooldownBtn.Text = "Cooldown Tazele (AI)"
                UI.CooldownBtn.BackgroundColor3 = Color3.fromRGB(130, 78, 205)
            end
        end
        updateFloatingIndicator()
    end

    local function waitInterruptible(seconds, token)
        local deadline = os.clock() + seconds
        while os.clock() < deadline do
            if not isTokenAlive(token) then return false end
            task.wait(0.05)
        end
        return isTokenAlive(token)
    end

    local function flatDir(vec, fallback)
        local f = Vector3.new(vec.X, 0, vec.Z)
        if f.Magnitude > 0.01 then return f.Unit end
        if fallback then
            local fb = Vector3.new(fallback.X, 0, fallback.Z)
            if fb.Magnitude > 0.01 then return fb.Unit end
        end
        return Vector3.new(0, 0, -1)
    end

    local function getPromptTextLower(inst)
        if inst:IsA("ProximityPrompt") then
            return string.lower((inst.ActionText or "") .. " " .. (inst.ObjectText or "") .. " " .. (inst.Name or ""))
        end
        return string.lower(inst.Name or "")
    end

    local function textHasAny(lowerText, keywords)
        if not keywords or #keywords == 0 then return false end
        for _, kw in ipairs(keywords) do
            if string.find(lowerText, kw, 1, true) then
                return true
            end
        end
        return false
    end

    local function isInteractableEnabled(inst)
        if not inst or not inst.Parent then return false end
        if inst:IsA("ProximityPrompt") then
            return inst.Enabled == true
        elseif inst:IsA("ClickDetector") then
            return inst.MaxActivationDistance > 0
        end
        return false
    end

    local function getInteractAnchorAndCF(inst)
        if not inst or not inst.Parent then return nil, nil end
        local parent = inst.Parent
        if parent:IsA("Attachment") and parent.Parent then
            parent = parent.Parent
        end
        local cf = getTargetCFrame(inst) or getTargetCFrame(parent)
        return parent, cf
    end

    local function makeExcludeRayParams(extraList)
        local character = getCharacterParts()
        local filter = {}
        if character then table.insert(filter, character) end
        if extraList then
            for _, inst in ipairs(extraList) do
                if inst then table.insert(filter, inst) end
            end
        end
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = filter
        rp.IgnoreWater = true
        return rp
    end

    local function getNearbyPartsSafe(centerPos, radius)
        local character = getCharacterParts()
        local op = OverlapParams.new()
        op.FilterType = Enum.RaycastFilterType.Exclude
        op.FilterDescendantsInstances = character and { character } or {}
        local ok, parts = pcall(function()
            return Workspace:GetPartBoundsInRadius(centerPos, radius, op)
        end)
        return (ok and parts) and parts or {}
    end

    -- ==========================================
    -- COOLDOWN AI: ÖĞRENME BELLEĞİ (PEKİŞTİRMELİ)
    -- ==========================================
    local function getStageMemory(stageKey)
        State.CooldownMemory.LearnedStages = State.CooldownMemory.LearnedStages or {}
        if not State.CooldownMemory.LearnedStages[stageKey] then
            State.CooldownMemory.LearnedStages[stageKey] = {}
        end
        return State.CooldownMemory.LearnedStages[stageKey]
    end

    local function recordStageSpotOutcome(stageKey, standPos, targetPos, success)
        if not stageKey or not standPos then return end
        local list = getStageMemory(stageKey)
        local offset = targetPos and (standPos - targetPos) or nil
        local facing = targetPos and flatDir(targetPos - standPos) or nil
        local now = os.time()

        local matched = nil
        for _, item in ipairs(list) do
            local distPos = item.StandPos and (item.StandPos - standPos).Magnitude or math.huge
            local distOff = (item.StandOffset and offset) and (item.StandOffset - offset).Magnitude or math.huge
            if distPos <= CD_CONFIG.SpotMergeDist or distOff <= CD_CONFIG.SpotMergeDist then
                matched = item
                break
            end
        end

        if matched then
            if success then
                matched.Success = (matched.Success or 0) + 1
                matched.Confidence = math.clamp((matched.Confidence or 0.5) + 0.22, 0.05, 1.0)
                matched.StandPos = matched.StandPos and matched.StandPos:Lerp(standPos, 0.45) or standPos
                if offset then
                    matched.StandOffset = matched.StandOffset and matched.StandOffset:Lerp(offset, 0.45) or offset
                end
                if facing then matched.FacingDir = facing end
            else
                matched.Fail = (matched.Fail or 0) + 1
                matched.Confidence = math.clamp((matched.Confidence or 0.5) - 0.28, 0.05, 1.0)
            end
            matched.UpdatedAt = now
        else
            table.insert(list, {
                StandPos = standPos,
                StandOffset = offset,
                FacingDir = facing,
                Confidence = success and 0.78 or 0.18,
                Success = success and 1 or 0,
                Fail = success and 0 or 1,
                UpdatedAt = now,
            })
        end

        table.sort(list, function(a, b)
            return (a.Confidence or 0) > (b.Confidence or 0)
        end)

        while #list > CD_CONFIG.MaxLearnedPerStage do
            table.remove(list)
        end

        if success then
            DetectiveAI.RequestSave()
            updateAITelemetry()
        end
    end

    local function getLearnedBiasForPoint(stageKey, standPos, targetPos)
        local list = getStageMemory(stageKey)
        local bias = 0
        for _, item in ipairs(list) do
            local dPos = item.StandPos and (item.StandPos - standPos).Magnitude or math.huge
            local dOff = (item.StandOffset and targetPos) and ((targetPos + item.StandOffset) - standPos).Magnitude or math.huge
            local d = math.min(dPos, dOff)
            if d <= 3.6 then
                local proximity = 1 - (d / 3.6)
                local confDelta = (item.Confidence or 0.5) - 0.45
                bias += confDelta * 55 * proximity
            end
        end
        return math.clamp(bias, -45, 55)
    end

    -- ==========================================
    -- COOLDOWN AI: 360° ÇEVRE ALGILAMA & GÜVENLİ DURUŞ SEÇİCİ
    -- ==========================================
    local function isBodySpaceClear(standPos)
        local character = getCharacterParts()
        local op = OverlapParams.new()
        op.FilterType = Enum.RaycastFilterType.Exclude
        op.FilterDescendantsInstances = character and { character } or {}

        local boxCF = CFrame.new(standPos + Vector3.new(0, 0.5, 0))
        local ok, parts = pcall(function()
            return Workspace:GetPartBoundsInBox(boxCF, Vector3.new(2.0, 3.4, 2.0), op)
        end)
        if not ok or not parts then return true end

        for _, p in ipairs(parts) do
            if p and p.Parent and p.CanCollide and p.Transparency < 0.92 and not isPlayerCharacterDescendant(p) then
                return false
            end
        end
        return true
    end

    local function evaluateStandCandidate(stageKey, rawPos, targetPos, targetObj, playerOriginPos)
        local rayParams = makeExcludeRayParams(nil)

        -- 1) Zemin doğrulaması (boşluğa veya harita dışına gitmeyi önler)
        local floorHit = Workspace:Raycast(rawPos + Vector3.new(0, 3.0, 0), Vector3.new(0, -9.5, 0), rayParams)
        if not floorHit then
            return nil
        end

        local standPos = Vector3.new(rawPos.X, floorHit.Position.Y + 3.0, rawPos.Z)

        -- 2) Fiziksel sığma (duvar/kapı içi kontrolü)
        local clearBody = isBodySpaceClear(standPos)
        if not clearBody then
            return nil
        end

        local score = 20

        -- 3) Hedefe Görüş Hattı (LOS - arada duvar varsa elenir/cezalandırılır)
        local eyePos = standPos + Vector3.new(0, 1.4, 0)
        local toTarget = targetPos - eyePos
        local losClear = false
        if toTarget.Magnitude > 0.2 then
            local losHit = Workspace:Raycast(eyePos, toTarget, rayParams)
            if not losHit then
                losClear = true
            elseif targetObj and (losHit.Instance == targetObj or losHit.Instance:IsDescendantOf(targetObj)) then
                losClear = true
            elseif (losHit.Position - targetPos).Magnitude <= 1.8 then
                losClear = true
            end
        else
            losClear = true
        end

        if losClear then
            score += 48
        else
            score -= 55
        end

        -- 4) Oyuncunun bulunduğu taraf avantajı (kapalı kapının arkasına atlamayı önler)
        if playerOriginPos then
            local fromOrigin = standPos - playerOriginPos
            local origDist = fromOrigin.Magnitude
            if origDist > 0.5 and origDist <= 28 then
                local reachHit = Workspace:Raycast(playerOriginPos + Vector3.new(0, 1.0, 0), fromOrigin, rayParams)
                if not reachHit then
                    score += 24
                else
                    score -= 18
                end
            end
            score -= math.min(origDist * 0.65, 16)
        end

        -- 5) İdeal etkileşim mesafesi (2.6 - 4.8 stud arası en kararlı alan)
        local horizDist = Vector2.new(standPos.X - targetPos.X, standPos.Z - targetPos.Z).Magnitude
        if horizDist >= 2.3 and horizDist <= 4.8 then
            score += 14
        elseif horizDist < 1.8 then
            score -= 15
        end

        -- 6) Pekiştirmeli Öğrenme Hafızası Katkısı
        score += getLearnedBiasForPoint(stageKey, standPos, targetPos)

        return {
            StandPos = standPos,
            LookAt = targetPos,
            Score = score,
            LOSClear = losClear,
        }
    end

    local function buildSmartStandPoints(stageKey, targetCF, targetObj, playerOriginPos)
        if not targetCF then return {} end
        local targetPos = targetCF.Position
        local candidates = {}
        local seen = {}

        local function pushCandidate(rawPos, extraBonus)
            for _, s in ipairs(seen) do
                if (s - rawPos).Magnitude < 1.5 then return end
            end
            table.insert(seen, rawPos)

            local eval = evaluateStandCandidate(stageKey, rawPos, targetPos, targetObj, playerOriginPos)
            if eval then
                eval.Score += (extraBonus or 0)
                table.insert(candidates, eval)
            end
        end

        -- Öncelik A: Bu aşama için AI'ın önceden öğrendiği yüksek güvenli noktalar
        for _, mem in ipairs(getStageMemory(stageKey)) do
            if (mem.Confidence or 0) >= 0.45 then
                if mem.StandPos and (mem.StandPos - targetPos).Magnitude <= 14 then
                    pushCandidate(mem.StandPos, 32 * mem.Confidence)
                end
                if mem.StandOffset then
                    pushCandidate(targetPos + mem.StandOffset, 28 * mem.Confidence)
                end
            end
        end

        -- Öncelik B: Nesnenin kendi ön/arka/yan normalleri
        local baseDirs = {
            flatDir(targetCF.LookVector),
            flatDir(-targetCF.LookVector),
            flatDir(targetCF.RightVector),
            flatDir(-targetCF.RightVector),
        }
        for _, d in ipairs(baseDirs) do
            for _, r in ipairs(CD_CONFIG.StandRings) do
                pushCandidate(targetPos + (d * r), 4)
            end
        end

        -- Öncelik C: 360° tam çevre taraması
        local angleStep = (math.pi * 2) / CD_CONFIG.StandAngles
        for _, r in ipairs(CD_CONFIG.StandRings) do
            for i = 0, CD_CONFIG.StandAngles - 1 do
                local ang = i * angleStep
                local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
                pushCandidate(targetPos + (dir * r), 0)
            end
        end

        table.sort(candidates, function(a, b)
            return a.Score > b.Score
        end)

        return candidates
    end

    -- Cooldown hareketi: hedef duruş noktasına gider, nesneye döner, etkileşim için çarpışmayı açar
    local function cdMoveAndFace(standPos, lookAtPos, token)
        if not standPos or not isTokenAlive(token) then return false end
        local _, rootPart, humanoid = getCharacterParts()
        if not rootPart or not rootPart.Parent then return false end

        local goalCF = lookAtPos and getSafeLookCFrame(standPos, lookAtPos) or CFrame.new(standPos)
        local dist = (rootPart.Position - standPos).Magnitude

        unseatCharacter(humanoid)
        requestStreamAt(standPos)

        RuntimeCache.ActiveMoveToken += 1
        State.IsMovingOrInteracting = true

        if CONFIG.MovementMode == "Teleport" or dist <= 2.4 then
            pcall(function()
                rootPart.CFrame = goalCF
                rootPart.AssemblyLinearVelocity = Vector3.zero
            end)
            State.IsMovingOrInteracting = false
            restoreCharacterCollision()
            return isTokenAlive(token)
        end

        local speed = tonumber(CONFIG.TweenSpeed) or tonumber(CONFIG.MoveSpeed) or CD_CONFIG.DefaultMoveSpeed
        if speed < 12 then speed = CD_CONFIG.DefaultMoveSpeed end
        local duration = math.clamp(dist / speed, 0.14, 8.0)

        if activeCooldownTween then
            pcall(function() activeCooldownTween:Cancel() end)
            activeCooldownTween = nil
        end

        local tweenDone = false
        local tween = TweenService:Create(
            rootPart,
            TweenInfo.new(duration, Enum.EasingStyle.Linear),
            { CFrame = goalCF }
        )
        activeCooldownTween = tween
        State.ActiveTween = tween

        local doneConn = trackTempConn(tween.Completed:Connect(function()
            tweenDone = true
        end))

        tween:Play()

        local deadline = os.clock() + duration + 0.65
        while not tweenDone and os.clock() < deadline do
            if not isTokenAlive(token) or not rootPart.Parent then
                pcall(function() tween:Cancel() end)
                break
            end
            task.wait(0.05)
        end

        pcall(function() doneConn:Disconnect() end)
        if activeCooldownTween == tween then activeCooldownTween = nil end
        if State.ActiveTween == tween then State.ActiveTween = nil end

        State.IsMovingOrInteracting = false
        restoreCharacterCollision()

        if isTokenAlive(token) and rootPart.Parent then
            pcall(function()
                rootPart.CFrame = goalCF
                rootPart.AssemblyLinearVelocity = Vector3.zero
            end)
            return true
        end
        return false
    end

    local function findActivePromptNear(centerPos, radius, includeKeywords, excludeKeywords)
        local checked = {}
        local inspectedModels = {}
        local best = nil
        local bestDist = math.huge

        local function inspectInteractive(inst)
            if not inst or checked[inst] or not inst.Parent then return end
            checked[inst] = true
            if not (inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector")) then return end
            if not isInteractableEnabled(inst) then return end
            if isPlayerCharacterDescendant(inst) then return end

            local lowerTxt = getPromptTextLower(inst)
            if excludeKeywords and textHasAny(lowerTxt, excludeKeywords) then return end
            if not textHasAny(lowerTxt, includeKeywords) then return end

            local anchor, cf = getInteractAnchorAndCF(inst)
            if not cf then return end

            local dist = (cf.Position - centerPos).Magnitude
            if dist <= radius and dist < bestDist then
                bestDist = dist
                best = {
                    Interact = inst,
                    Anchor = anchor,
                    CFrame = cf,
                    Distance = dist,
                    Text = lowerTxt,
                }
            end
        end

        for _, part in ipairs(getNearbyPartsSafe(centerPos, radius)) do
            if part and part.Parent and not isPlayerCharacterDescendant(part) then
                collectPartInteractives(part, inspectInteractive)
                local model = part:FindFirstAncestorOfClass("Model")
                if model and model ~= Workspace and not inspectedModels[model] then
                    inspectedModels[model] = true
                    local ok, extSize = pcall(function() return model:GetExtentsSize() end)
                    if ok and extSize and extSize.Magnitude <= 35 then
                        for _, desc in ipairs(model:GetDescendants()) do
                            if desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
                                inspectInteractive(desc)
                            end
                        end
                    end
                end
            end
        end

        for inst in pairs(State.AI.InteractiveRegistry) do
            if inst and inst.Parent then
                inspectInteractive(inst)
            end
        end

        return best
    end

    local function waitForPromptToAppear(includeKeywords, excludeKeywords, timeoutSec, token)
        local _, rootPart = getCharacterParts()
        if not rootPart or not isTokenAlive(token) then return nil end

        local instantHit = findActivePromptNear(rootPart.Position, CD_CONFIG.PromptDetectRadius, includeKeywords, excludeKeywords)
        if instantHit then return instantHit end

        local newlyAdded = nil
        local conn = trackTempConn(Workspace.DescendantAdded:Connect(function(desc)
            if newlyAdded or not isTokenAlive(token) then return end
            if not (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) then return end
            task.defer(function()
                if newlyAdded or not isTokenAlive(token) or not desc.Parent or not isInteractableEnabled(desc) then return end
                local _, rp = getCharacterParts()
                if not rp then return end
                local lowerTxt = getPromptTextLower(desc)
                if excludeKeywords and textHasAny(lowerTxt, excludeKeywords) then return end
                if not textHasAny(lowerTxt, includeKeywords) then return end
                local anchor, cf = getInteractAnchorAndCF(desc)
                if cf and (cf.Position - rp.Position).Magnitude <= CD_CONFIG.PromptDetectRadius then
                    newlyAdded = {
                        Interact = desc,
                        Anchor = anchor,
                        CFrame = cf,
                        Distance = (cf.Position - rp.Position).Magnitude,
                        Text = lowerTxt,
                    }
                end
            end)
        end))

        local deadline = os.clock() + timeoutSec
        local found = nil
        while os.clock() < deadline do
            if not isTokenAlive(token) then break end
            if newlyAdded and newlyAdded.Interact and newlyAdded.Interact.Parent then
                found = newlyAdded
                break
            end
            local _, rp = getCharacterParts()
            if not rp then break end
            found = findActivePromptNear(rp.Position, CD_CONFIG.PromptDetectRadius, includeKeywords, excludeKeywords)
            if found then break end
            task.wait(0.06)
        end

        pcall(function() conn:Disconnect() end)
        return found
    end

    local function collectProbeTargets(centerPos, radius, nameKeywords)
        local nearbyParts = getNearbyPartsSafe(centerPos, radius)
        local targets = {}

        local function tryPush(part, priority)
            local pos = part.Position
            for _, existing in ipairs(targets) do
                if (existing.CF.Position - pos).Magnitude < 4.5 then
                    if priority > existing.Priority then
                        existing.Priority = priority
                        existing.CF = part.CFrame
                        existing.Obj = part
                    end
                    return
                end
            end
            table.insert(targets, {
                CF = part.CFrame,
                Obj = part,
                Priority = priority,
                Dist = (pos - centerPos).Magnitude,
            })
        end

        for _, part in ipairs(nearbyParts) do
            if part and part.Parent and not isPlayerCharacterDescendant(part) then
                local sizeMag = part.Size.Magnitude
                if sizeMag <= 24 then
                    local combined = string.lower(part.Name .. " " .. (part.Parent and part.Parent.Name or ""))
                    if textHasAny(combined, nameKeywords) then
                        tryPush(part, sizeMag <= 6 and 3 or 2)
                    elseif sizeMag <= 4.0 and (part:FindFirstChildWhichIsA("ProximityPrompt", true)
                        or part:FindFirstChildWhichIsA("ClickDetector", true)
                        or part:FindFirstChildWhichIsA("SurfaceGui", true)
                        or part:FindFirstChildWhichIsA("BillboardGui", true)) then
                        tryPush(part, 2)
                    end
                end
            end
        end

        table.sort(targets, function(a, b)
            if a.Priority ~= b.Priority then return a.Priority > b.Priority end
            return a.Dist < b.Dist
        end)

        return targets
    end

    local function findDormsElevatorAnchor(token)
        if State.CooldownMemory.DormsDoorCF then
            return State.CooldownMemory.DormsDoorCF, nil
        end

        local _, rootPart = getCharacterParts()
        local playerPos = rootPart and rootPart.Position or Vector3.zero
        local dormsPositions = {}
        local elevatorCandidates = {}
        local descendants = Workspace:GetDescendants()

        for i = 1, #descendants do
            if i % 450 == 0 then
                if not isTokenAlive(token) then return nil, nil end
                task.wait()
            end
            local obj = descendants[i]
            if obj and obj.Parent and (obj:IsA("Model") or obj:IsA("BasePart")) then
                local lowerName = string.lower(obj.Name)
                if textHasAny(lowerName, CD_CONFIG.MapElevatorKeywords) then
                    local cf = getTargetCFrame(obj)
                    if cf then
                        table.insert(elevatorCandidates, { CF = cf, Obj = obj })
                    end
                elseif textHasAny(lowerName, CD_CONFIG.MapDormsKeywords) then
                    local cf = getTargetCFrame(obj)
                    if cf then
                        table.insert(dormsPositions, cf.Position)
                    end
                end
            end
        end

        if not isTokenAlive(token) then return nil, nil end

        if #elevatorCandidates > 0 then
            local best = nil
            local bestMetric = math.huge
            for _, cand in ipairs(elevatorCandidates) do
                local metric = (cand.CF.Position - playerPos).Magnitude
                if #dormsPositions > 0 then
                    local minDormDist = math.huge
                    for _, dPos in ipairs(dormsPositions) do
                        local d = (cand.CF.Position - dPos).Magnitude
                        if d < minDormDist then minDormDist = d end
                    end
                    metric = minDormDist
                end
                if metric < bestMetric then
                    bestMetric = metric
                    best = cand
                end
            end
            if best then
                return best.CF, best.Obj
            end
        end

        if #dormsPositions > 0 then
            local bestPos = dormsPositions[1]
            local bestDist = (bestPos - playerPos).Magnitude
            for i = 2, #dormsPositions do
                local d = (dormsPositions[i] - playerPos).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestPos = dormsPositions[i]
                end
            end
            return CFrame.new(bestPos), nil
        end

        return nil, nil
    end

    -- AI Destekli Yaklaşma ve Etkileşim Yakalama (Doğru Açı + Öğrenme)
    local function acquirePromptWithSpatialAI(stageKey, stepText, includeKeywords, excludeKeywords, preferredCF, preferredObj, probeKeywords, token)
        if not isTokenAlive(token) then return nil end

        -- 0) Halihazırda görünürse direkt yakala ve mevcut duruşu öğren
        local found = waitForPromptToAppear(includeKeywords, excludeKeywords, 0.35, token)
        if found then
            local _, rp = getCharacterParts()
            if rp then
                recordStageSpotOutcome(stageKey, rp.Position, found.CFrame.Position, true)
            end
            return found
        end

        local _, rootPart = getCharacterParts()
        if not rootPart or not isTokenAlive(token) then return nil end
        local originPos = rootPart.Position

        -- 1) Tercih edilen hedef etrafında AI ile en iyi duruş açılarını dene
        if preferredCF then
            local spots = buildSmartStandPoints(stageKey, preferredCF, preferredObj, originPos)
            local maxTries = math.min(#spots, 4)

            if maxTries == 0 then
                -- Çok dar alan: hafif yüksek güvenli geri dönüş
                table.insert(spots, { StandPos = preferredCF.Position + Vector3.new(0, 1.5, 0), LookAt = preferredCF.Position })
                maxTries = 1
            end

            for i = 1, maxTries do
                if not isTokenAlive(token) then return nil end
                local spot = spots[i]
                updateUIStatus(string.format("%s (AI açı %d/%d)", stepText, i, maxTries))
                if not cdMoveAndFace(spot.StandPos, spot.LookAt, token) then return nil end

                local waitDur = (i == 1) and CD_CONFIG.PromptAppearTimeout or CD_CONFIG.SpotWaitSeconds
                found = waitForPromptToAppear(includeKeywords, excludeKeywords, waitDur, token)
                if found then
                    recordStageSpotOutcome(stageKey, spot.StandPos, found.CFrame.Position, true)
                    return found
                else
                    recordStageSpotOutcome(stageKey, spot.StandPos, preferredCF.Position, false)
                end
            end
        end

        -- 2) Yakındaki kapı/panel parçalarını AI gözüyle tarayarak doğru taraftan yaklaş
        local _, curRP = getCharacterParts()
        if not curRP or not isTokenAlive(token) then return nil end
        local searchCenter = preferredCF and preferredCF.Position or curRP.Position
        local probeTargets = collectProbeTargets(searchCenter, CD_CONFIG.LocalProbeRadius, probeKeywords)
        local maxProbes = math.min(#probeTargets, 5)

        for pIdx = 1, maxProbes do
            if not isTokenAlive(token) then return nil end
            local target = probeTargets[pIdx]
            local spots = buildSmartStandPoints(stageKey, target.CF, target.Obj, curRP.Position)
            local triesForProbe = math.min(#spots, 2)

            for sIdx = 1, triesForProbe do
                if not isTokenAlive(token) then return nil end
                local spot = spots[sIdx]
                updateUIStatus(string.format("%s (AI tarama %d/%d)", stepText, pIdx, maxProbes))
                if not cdMoveAndFace(spot.StandPos, spot.LookAt, token) then return nil end

                found = waitForPromptToAppear(includeKeywords, excludeKeywords, CD_CONFIG.SpotWaitSeconds, token)
                if found then
                    recordStageSpotOutcome(stageKey, spot.StandPos, found.CFrame.Position, true)
                    return found
                else
                    recordStageSpotOutcome(stageKey, spot.StandPos, target.CF.Position, false)
                end
            end
        end

        return nil
    end

    local function triggerElevatorInteract(stageKey, entry, token)
        if not entry or not entry.Interact or not entry.Interact.Parent or not isTokenAlive(token) then
            return false
        end

        local _, rootPart = getCharacterParts()
        if not rootPart then return false end

        local interact = entry.Interact
        local cf = getTargetCFrame(interact) or entry.CFrame

        -- Çok uzaktaysa doğrudan içine dalmak yerine AI'ın seçtiği en iyi LOS noktasına git
        if cf and (rootPart.Position - cf.Position).Magnitude > 6.5 then
            local spots = buildSmartStandPoints(stageKey, cf, entry.Anchor, rootPart.Position)
            local standPos = (#spots > 0) and spots[1].StandPos or (cf.Position + Vector3.new(0, 1.2, 0))
            if not cdMoveAndFace(standPos, cf.Position, token) then return false end
            if not waitInterruptible(0.15, token) then return false end
        elseif cf then
            pcall(function()
                rootPart.CFrame = getSafeLookCFrame(rootPart.Position, cf.Position)
            end)
        end

        if interact:IsA("ProximityPrompt") then
            local origLOS, origMaxDist
            pcall(function()
                origLOS = interact.RequiresLineOfSight
                origMaxDist = interact.MaxActivationDistance
                interact.RequiresLineOfSight = false
                interact.MaxActivationDistance = math.max(origMaxDist, 16)
            end)

            local triggered = false
            local localConns = {}
            pcall(function()
                table.insert(localConns, trackTempConn(interact.Triggered:Connect(function(plr)
                    if not LocalPlayer or plr == LocalPlayer then triggered = true end
                end)))
                table.insert(localConns, trackTempConn(interact:GetPropertyChangedSignal("Enabled"):Connect(function()
                    if not interact.Enabled then triggered = true end
                end)))
                table.insert(localConns, trackTempConn(interact.AncestryChanged:Connect(function(_, newParent)
                    if not newParent then triggered = true end
                end)))
            end)

            local holdDur = interact.HoldDuration or 0
            if typeof(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, interact)
                waitInterruptible(0.25, token)
            end

            if not triggered and interact.Parent and interact.Enabled and isTokenAlive(token) then
                pcall(function() interact:InputHoldBegin() end)
                waitInterruptible(math.max(holdDur + 0.18, 0.22), token)
                pcall(function() interact:InputHoldEnd() end)
                waitInterruptible(0.2, token)
            end

            for _, c in ipairs(localConns) do
                pcall(function() c:Disconnect() end)
            end

            pcall(function()
                if interact and interact.Parent and origLOS ~= nil then
                    interact.RequiresLineOfSight = origLOS
                    interact.MaxActivationDistance = origMaxDist
                end
            end)

            return true
        elseif interact:IsA("ClickDetector") then
            if typeof(fireclickdetector) == "function" then
                pcall(fireclickdetector, interact)
            end
            waitInterruptible(0.25, token)
            return true
        end

        return false
    end

    -- 16 Yönlü Geniş Kapı Koridoru + Zemin Algılayıcı
    local function findWidestOpenDoorwayDirection(originPos, preferredDir)
        local rayParams = makeExcludeRayParams(nil)
        local rayOrigin = originPos + Vector3.new(0, 0.6, 0)
        local rayCount = 16
        local step = (math.pi * 2) / rayCount
        local clearances = {}
        local dirs = {}

        for i = 1, rayCount do
            local ang = (i - 1) * step
            local d = Vector3.new(math.cos(ang), 0, math.sin(ang))
            dirs[i] = d
            local hit = Workspace:Raycast(rayOrigin, d * 24, rayParams)
            local dist = hit and hit.Distance or 24

            -- Önünde zemin var mı kontrol et
            local aheadPos = originPos + (d * math.min(dist * 0.6, 7))
            local floorCheck = Workspace:Raycast(aheadPos + Vector3.new(0, 2.5, 0), Vector3.new(0, -8, 0), rayParams)
            if not floorCheck then
                dist *= 0.25
            end
            clearances[i] = dist
        end

        local bestScore = -math.huge
        local bestDir = preferredDir and flatDir(preferredDir) or Vector3.new(0, 0, -1)
        local prefUnit = preferredDir and flatDir(preferredDir) or nil

        for i = 1, rayCount do
            local prevIdx = (i == 1) and rayCount or (i - 1)
            local nextIdx = (i == rayCount) and 1 or (i + 1)
            -- Komşu ışınlarla birlikte koridor genişliği skoru (kapı kenarına takılmayı engeller)
            local corridorScore = (clearances[i] * 0.55) + (math.min(clearances[prevIdx], clearances[nextIdx]) * 0.45)
            if prefUnit then
                corridorScore += math.max(0, dirs[i]:Dot(prefUnit)) * 3.5
            end
            if corridorScore > bestScore then
                bestScore = corridorScore
                bestDir = dirs[i]
            end
        end

        return bestDir
    end

    local function stepForwardSmooth(direction, distance, token)
        local _, rootPart, humanoid = getCharacterParts()
        if not rootPart or not isTokenAlive(token) then return nil end

        local dir = flatDir(direction, rootPart.CFrame.LookVector)
        local startPos = rootPart.Position
        local goalPos = startPos + (dir * distance)

        State.IsMovingOrInteracting = false
        restoreCharacterCollision()

        if humanoid and humanoid.Health > 0 then
            humanoid:MoveTo(goalPos)
            local deadline = os.clock() + 2.4
            while os.clock() < deadline do
                if not isTokenAlive(token) then
                    pcall(function() humanoid:MoveTo(rootPart.Position) end)
                    return nil
                end
                if not rootPart.Parent or humanoid.Health <= 0 then break end
                local flatRem = Vector2.new(goalPos.X - rootPart.Position.X, goalPos.Z - rootPart.Position.Z).Magnitude
                if flatRem <= 2.2 then break end
                task.wait(0.06)
            end
        end

        if isTokenAlive(token) and rootPart.Parent then
            local moved = (rootPart.Position - startPos).Magnitude
            if moved < (distance * 0.45) then
                cdMoveAndFace(goalPos + Vector3.new(0, 0.5, 0), goalPos + (dir * 2), token)
            end
            return rootPart.Position
        end
        return nil
    end

    local function waitForElevatorRideAndAutoOpen(startPos, token)
        local deadline = os.clock() + CD_CONFIG.ElevatorRideMaxWait
        local teleported = false

        while os.clock() < deadline do
            if not isTokenAlive(token) then return false end
            local _, rootPart = getCharacterParts()
            if not rootPart then return false end
            if (rootPart.Position - startPos).Magnitude > 10 then
                teleported = true
                break
            end
            task.wait(0.08)
        end

        if teleported then
            local stableSince = os.clock()
            local _, rp = getCharacterParts()
            local lastPos = rp and rp.Position or startPos
            while (os.clock() - stableSince) < 0.45 do
                if not isTokenAlive(token) then return false end
                local _, curRp = getCharacterParts()
                if not curRp then return false end
                if (curRp.Position - lastPos).Magnitude > 0.35 then
                    stableSince = os.clock()
                    lastPos = curRp.Position
                end
                task.wait(0.06)
            end
            return waitInterruptible(CD_CONFIG.ElevatorPostMoveDoorWait, token)
        end

        return waitInterruptible(CD_CONFIG.ElevatorStaticDoorWait, token)
    end

    function State.CooldownEngine.ResetLearnedMemory()
        State.CooldownMemory.LearnedStages = {}
        State.CooldownMemory.ElevatorPanelOffset = nil
        DetectiveAI.RequestSave()
        updateAITelemetry()
        updateUIStatus("Asansör AI öğrenim hafızası sıfırlandı.")
    end

    function State.CooldownEngine.SaveCurrentElevatorPoint()
        local _, rootPart = getCharacterParts()
        if not rootPart then
            updateUIStatus("Karakter hazır değil, asansör kaydedilemedi.")
            return false
        end

        State.CooldownMemory.DormsDoorCF = rootPart.CFrame
        State.CooldownMemory.DormsEntryDir = flatDir(rootPart.CFrame.LookVector)
        State.CooldownMemory.ElevatorPanelOffset = nil
        recordStageSpotOutcome("DormsDoor", rootPart.Position, rootPart.Position + (State.CooldownMemory.DormsEntryDir * 3.2), true)
        updateUIStatus("Dorms asansör noktası AI hafızasına kaydedildi!")
        return true
    end

    function State.CooldownEngine.Stop(reasonText)
        State.CooldownToken = (State.CooldownToken or 0) + 1
        State.CooldownRefreshing = false
        State.IsMovingOrInteracting = false
        setCooldownButtonUI(false)

        if reasonText then
            updateUIStatus(reasonText)
        end

        if activeCooldownTween then
            pcall(function() activeCooldownTween:Cancel() end)
            activeCooldownTween = nil
        end
        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end

        clearTempConns()

        local _, rootPart, humanoid = getCharacterParts()
        if humanoid and rootPart and rootPart.Parent then
            pcall(function() humanoid:MoveTo(rootPart.Position) end)
        end

        restoreCharacterCollision()

        local threadToCancel = State.CooldownThread
        State.CooldownThread = nil
        if threadToCancel and threadToCancel ~= coroutine.running() then
            pcall(task.cancel, threadToCancel)
        end
    end

    function State.CooldownEngine.Start()
        local now = os.clock()
        if (now - lastBtnClickAt) < 0.28 then return end
        lastBtnClickAt = now

        if State.CooldownRefreshing then
            State.CooldownEngine.Stop("Cooldown tazeleme durduruldu.")
            return
        end

        -- Ana devriyeyi temiz kapat (hata zincirini engeller)
        if State.PatrolEngine and State.PatrolEngine.Stop then
            State.PatrolEngine.Stop(nil)
        end

        State.CooldownToken = (State.CooldownToken or 0) + 1
        local myToken = State.CooldownToken
        State.CooldownRefreshing = true
        setCooldownButtonUI(true)
        updateUIStatus("Cooldown AI [1/6]: Çevre taranıyor...")

        State.CooldownThread = task.spawn(function()
            local ok, err = pcall(function()
                local _, rootPart = getCharacterParts()
                if not rootPart then
                    State.CooldownEngine.Stop("Karakter bulunamadı, işlem iptal edildi.")
                    return
                end

                -- 1) DORMS KAPISINA AI İLE DOĞRU AÇIDAN YAKLAŞ -> OPEN DOOR
                local dormsAnchorCF, dormsAnchorObj = findDormsElevatorAnchor(myToken)
                if not isTokenAlive(myToken) then return end

                if dormsAnchorCF and (rootPart.Position - dormsAnchorCF.Position).Magnitude > 20 then
                    updateUIStatus("Cooldown AI [1/6]: Asansör bölgesine gidiliyor...")
                    local approachSpots = buildSmartStandPoints("DormsDoor", dormsAnchorCF, dormsAnchorObj, rootPart.Position)
                    local destPos = (#approachSpots > 0) and approachSpots[1].StandPos or (dormsAnchorCF.Position + Vector3.new(0, 1.5, 0))
                    if not cdMoveAndFace(destPos, dormsAnchorCF.Position, myToken) then return end
                    if not waitInterruptible(0.2, myToken) then return end
                end

                local dormsDoorPrompt = acquirePromptWithSpatialAI(
                    "DormsDoor",
                    "Cooldown AI [1/6]: Open Door",
                    CD_CONFIG.DoorOpenKeywords,
                    CD_CONFIG.DoorRejectKeywords,
                    dormsAnchorCF,
                    dormsAnchorObj,
                    CD_CONFIG.DoorProbeKeywords,
                    myToken
                )
                if not isTokenAlive(myToken) then return end

                local dormsDoorPos = nil
                if dormsDoorPrompt then
                    dormsDoorPos = dormsDoorPrompt.CFrame.Position
                    State.CooldownMemory.DormsDoorCF = dormsDoorPrompt.CFrame
                    updateUIStatus("Cooldown AI [1/6]: Kapı açılıyor...")
                    triggerElevatorInteract("DormsDoor", dormsDoorPrompt, myToken)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                else
                    local alreadyLobby = waitForPromptToAppear(CD_CONFIG.LobbyKeywords, nil, 0.5, myToken)
                    if not alreadyLobby then
                        State.CooldownEngine.Stop("Open Door bulunamadı! Kapıda 'Asansör Kaydet'e basın.")
                        return
                    end
                    dormsDoorPos = rootPart.Position
                end

                -- 2) ASANSÖR İÇİNE GİR -> LOBBY ETKİLEŞİMİ
                updateUIStatus("Cooldown AI [2/6]: Kabine giriliyor (Lobby)...")
                local _, rp2 = getCharacterParts()
                if not rp2 or not isTokenAlive(myToken) then return end

                local entryDir = State.CooldownMemory.DormsEntryDir
                    or findWidestOpenDoorwayDirection(rp2.Position, dormsDoorPos and flatDir(dormsDoorPos - rp2.Position) or rp2.CFrame.LookVector)
                local cabinGuessCF
                if State.CooldownMemory.ElevatorPanelOffset and dormsDoorPos then
                    cabinGuessCF = CFrame.new(dormsDoorPos + State.CooldownMemory.ElevatorPanelOffset)
                else
                    cabinGuessCF = CFrame.new((dormsDoorPos or rp2.Position) + (entryDir * 6.5))
                end

                local lobbyPrompt = acquirePromptWithSpatialAI(
                    "LobbyPanel",
                    "Cooldown AI [2/6]: Lobby paneli",
                    CD_CONFIG.LobbyKeywords,
                    nil,
                    cabinGuessCF,
                    nil,
                    CD_CONFIG.PanelProbeKeywords,
                    myToken
                )
                if not isTokenAlive(myToken) then return end

                if not lobbyPrompt then
                    State.CooldownEngine.Stop("Asansör içinde 'Lobby' etkileşimi bulunamadı.")
                    return
                end

                if dormsDoorPos then
                    State.CooldownMemory.ElevatorPanelOffset = lobbyPrompt.CFrame.Position - dormsDoorPos
                    DetectiveAI.RequestSave()
                end

                local _, rpBeforeLobby = getCharacterParts()
                local preLobbyPos = rpBeforeLobby and rpBeforeLobby.Position or lobbyPrompt.CFrame.Position

                updateUIStatus("Cooldown AI [2/6]: Lobby seçildi, geçiş bekleniyor...")
                triggerElevatorInteract("LobbyPanel", lobbyPrompt, myToken)
                if not waitForElevatorRideAndAutoOpen(preLobbyPos, myToken) then return end

                -- 3) LOBBY TARAFINDA AÇIK KORİDORDAN İLERİ GİT & 1 SN BEKLE
                local _, rpLobbyInside = getCharacterParts()
                if not rpLobbyInside or not isTokenAlive(myToken) then return end
                local lobbyCabinPos = rpLobbyInside.Position
                local lobbyExitDir = findWidestOpenDoorwayDirection(lobbyCabinPos, nil)

                updateUIStatus("Cooldown AI [3/6]: Lobby'ye çıkılıyor...")
                local lobbyOutsidePos = stepForwardSmooth(lobbyExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                updateUIStatus("Cooldown AI [3/6]: 1 saniye bekleniyor...")
                if not waitInterruptible(CD_CONFIG.LobbyWaitSeconds, myToken) then return end

                -- 4) LOBBY TARAFINDAN GERİ DÖN -> OPEN DOOR
                updateUIStatus("Cooldown AI [4/6]: Dönüş kapısına yaklaşılıyor...")
                local returnDir = lobbyOutsidePos and flatDir(lobbyOutsidePos - lobbyCabinPos, lobbyExitDir) or lobbyExitDir
                local returnDoorCF = getSafeLookCFrame(lobbyCabinPos + (returnDir * 4.5), lobbyCabinPos)

                local lobbyReturnDoorPrompt = acquirePromptWithSpatialAI(
                    "LobbyReturnDoor",
                    "Cooldown AI [4/6]: Dönüş Open Door",
                    CD_CONFIG.DoorOpenKeywords,
                    CD_CONFIG.DoorRejectKeywords,
                    returnDoorCF,
                    nil,
                    CD_CONFIG.DoorProbeKeywords,
                    myToken
                )
                if not isTokenAlive(myToken) then return end

                if lobbyReturnDoorPrompt then
                    updateUIStatus("Cooldown AI [4/6]: Dönüş kapısı açılıyor...")
                    triggerElevatorInteract("LobbyReturnDoor", lobbyReturnDoorPrompt, myToken)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                end

                -- 5) ASANSÖR İÇİNE GİR -> FACILITY ETKİLEŞİMİ
                updateUIStatus("Cooldown AI [5/6]: Kabine giriliyor (Facility)...")
                local facilityPrompt = acquirePromptWithSpatialAI(
                    "FacilityPanel",
                    "Cooldown AI [5/6]: Facility paneli",
                    CD_CONFIG.FacilityKeywords,
                    nil,
                    CFrame.new(lobbyCabinPos),
                    nil,
                    CD_CONFIG.PanelProbeKeywords,
                    myToken
                )
                if not isTokenAlive(myToken) then return end

                if not facilityPrompt then
                    State.CooldownEngine.Stop("Asansör içinde 'Facility' etkileşimi bulunamadı.")
                    return
                end

                local _, rpBeforeFacility = getCharacterParts()
                local preFacilityPos = rpBeforeFacility and rpBeforeFacility.Position or facilityPrompt.CFrame.Position

                updateUIStatus("Cooldown AI [5/6]: Facility seçildi, dönüş bekleniyor...")
                triggerElevatorInteract("FacilityPanel", facilityPrompt, myToken)
                if not waitForElevatorRideAndAutoOpen(preFacilityPos, myToken) then return end

                -- 6) ESKİ KONUMDA AÇIK KORİDORDAN ÇIK & DURDUR
                local _, rpBackInside = getCharacterParts()
                if not rpBackInside or not isTokenAlive(myToken) then return end
                local backExitDir = findWidestOpenDoorwayDirection(
                    rpBackInside.Position,
                    State.CooldownMemory.DormsEntryDir and (-State.CooldownMemory.DormsEntryDir) or nil
                )

                updateUIStatus("Cooldown AI [6/6]: Eski konuma çıkılıyor...")
                stepForwardSmooth(backExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                updateUIStatus("Cooldown AI [6/6]: Tamamlanıyor...")
                if not waitInterruptible(CD_CONFIG.ReturnWaitSeconds, myToken) then return end

                State.CooldownEngine.Stop("Cooldown AI ile başarıyla tazelendi.")
            end)

            if not ok then
                warn("[CooldownTazele] Hata:", err)
                State.CooldownEngine.Stop("Cooldown hatası: " .. tostring(err))
            elseif isTokenAlive(myToken) then
                State.CooldownEngine.Stop("Cooldown tazeleme tamamlandı.")
            end
        end)
    end
end

-- ==========================================
-- 7. PART 1: TEK GEÇİŞLİ ODA TARAMA & AI ÖĞRENME MOTORU
-- ==========================================
local function buildPatrolZones()
    if State.AI.IsBuildingZones then return end
    State.AI.IsBuildingZones = true

    local ok, err = pcall(function()
        table.clear(State.PatrolZones)
        DetectiveAI.PruneExpiredAlerts()

        local mergeRadiusSq = AI_CONFIG.ZoneMergeRadius * AI_CONFIG.ZoneMergeRadius
        local pendingPrompts = {}

        local function addOrMergeZone(name, pos, isCustom)
            if not pos then return nil end

            for _, existing in ipairs(State.PatrolZones) do
                local delta = existing.Position - pos
                if delta:Dot(delta) < mergeRadiusSq then
                    existing.Density = (existing.Density or 1) + 1
                    return existing
                end
            end

            local key = DetectiveAI.MakeZoneKey(name, pos)
            DetectiveAI.GetOrCreateZoneStat(key)

            local zoneEntry = {
                Key = key,
                Name = name,
                Position = pos,
                IsCustom = isCustom == true,
                Density = 1,
            }
            table.insert(State.PatrolZones, zoneEntry)
            return zoneEntry
        end

        for _, cz in ipairs(State.CustomZones) do
            if cz and cz.Position then
                addOrMergeZone(cz.Name or "ÖzelBölge", cz.Position, true)
            end
        end

        local descendants = Workspace:GetDescendants()
        local sliceStart = os.clock()

        for i = 1, #descendants do
            if i % AI_CONFIG.ScanBatchYield == 0 and (os.clock() - sliceStart) > AI_CONFIG.MaxFrameBudget then
                task.wait()
                sliceStart = os.clock()
            end

            local obj = descendants[i]
            if obj and obj.Parent and not isPlayerCharacterDescendant(obj) then
                if isInteractableClass(obj) then
                    State.AI.InteractiveRegistry[obj] = true
                    if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
                        table.insert(pendingPrompts, obj)
                    end
                elseif obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Folder") then
                    local objName = obj.Name
                    if matchesKeyword(objName, CONFIG.RoomZoneKeywords) and not matchesKeyword(objName, CONFIG.BoatNames) then
                        local isSingleSmallProp = (obj:IsA("BasePart") and obj.Size.Magnitude < 10)
                            or (obj:IsA("Model") and not isRoomOrMapContainer(obj))
                        if not isSingleSmallProp then
                            local cf = getTargetCFrame(obj)
                            if cf then
                                addOrMergeZone(objName, cf.Position, false)
                            end
                        end
                    end
                end
            end
        end

        State.AI.RegistryPrimed = true

        for _, promptObj in ipairs(pendingPrompts) do
            if promptObj and promptObj.Parent then
                local rootTarget, anchorPart = resolveEvidenceRoot(promptObj)
                if rootTarget and anchorPart then
                    local propNames = string.lower(anchorPart.Name .. " " .. rootTarget.Name)
                    local promptTxt = promptObj:IsA("ProximityPrompt")
                        and string.lower((promptObj.ObjectText or "") .. " " .. (promptObj.ActionText or "") .. " " .. promptObj.Name)
                        or string.lower(promptObj.Name)
                    local combinedText = promptTxt .. " " .. propNames

                    if not matchesKeyword(combinedText, CONFIG.PromptBlacklist)
                        and not matchesKeyword(propNames, CONFIG.NonEvidencePropBlacklist)
                        and not matchesKeyword(propNames, CONFIG.BoatNames) then
                        local cf = getTargetCFrame(anchorPart)
                        if cf then
                            addOrMergeZone("Bölge_" .. rootTarget.Name, cf.Position, false)
                        end
                    end
                end
            end
        end

        for _, zone in ipairs(State.PatrolZones) do
            local stat = DetectiveAI.GetOrCreateZoneStat(zone.Key)
            stat.Density = zone.Density
        end

        State.AI.ZoneGraphVersion = (State.AI.ZoneGraphVersion or 0) + 1
        DetectiveAI.RebuildZoneNeighbors()
        DetectiveAI.StartLiveWatcher()

        local boatInfo = safeScanAndMemorizeBoatDeposit()
        local boatTag = "Tekne: Taranıyor"
        if BoatMemory and BoatMemory.ManualLocked then
            boatTag = "Tekne: Kayıtlı"
        elseif boatInfo then
            boatTag = (BoatMemory and BoatMemory.Verified) and "Tekne: Doğrulandı" or "Tekne: Hazır"
        end

        updateUIZone(string.format("%d Oda (AI Aktif) | %s", #State.PatrolZones, boatTag))
        updateAITelemetry()
    end)

    State.AI.IsBuildingZones = false
    if not ok then
        warn("[DetectiveAI] buildPatrolZones hatası:", err)
    end
end

local function learnNearbyEvidences()
    local character, rootPart = getCharacterParts()
    if not rootPart then return end

    local camera = Workspace.CurrentCamera
    local camLook = camera and camera.CFrame.LookVector or rootPart.CFrame.LookVector

    local overlapParams = OverlapParams.new()
    overlapParams.FilterType = Enum.RaycastFilterType.Exclude
    overlapParams.FilterDescendantsInstances = character and { character } or {}

    local nearbyParts = Workspace:GetPartBoundsInRadius(rootPart.Position, AI_CONFIG.LearnRadius, overlapParams)
    if #nearbyParts == 0 then
        updateUIStatus("30 stud yakında öğrenilecek nesne bulunamadı.")
        return
    end

    local candidates = {}
    local seenRoots = {}
    local inspectedModels = {}
    local genericNames = CONFIG.GenericObjectNames or {}

    local function evaluateInteractive(desc)
        if not isInteractableClass(desc) then return end
        if isPlayerCharacterDescendant(desc) then return end
        if desc:IsA("ProximityPrompt") and safeIsDepositPrompt(desc, true) then return end

        local rootObj, anchorPart = resolveEvidenceRoot(desc)
        if not rootObj or not anchorPart or seenRoots[rootObj] then return end
        if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat") then return end

        local cf = getTargetCFrame(anchorPart) or getTargetCFrame(rootObj)
        if not cf then return end

        local offset = cf.Position - rootPart.Position
        local dist = offset.Magnitude
        if dist > AI_CONFIG.LearnRadius then return end

        local promptStr = desc:IsA("ProximityPrompt")
            and ((desc.ObjectText or "") .. " " .. (desc.ActionText or ""))
            or ""
        local combined = string.lower(rootObj.Name .. " " .. anchorPart.Name .. " " .. promptStr)

        if matchesKeyword(combined, CONFIG.BoatNames) then return end

        local dir = dist > 0.01 and (offset / dist) or camLook
        local lookDot = camLook:Dot(dir)

        local isSoftTrap = matchesKeyword(combined, AI_CONFIG.SoftTrapKeywords)
        if isSoftTrap and not (dist <= 5 and lookDot >= 0.85) then return end

        seenRoots[rootObj] = true
        local gazeBonus = lookDot > 0.45 and (lookDot * 9) or 0

        table.insert(candidates, {
            Root = rootObj,
            Anchor = anchorPart,
            Prompt = desc:IsA("ProximityPrompt") and desc or nil,
            Position = cf.Position,
            Distance = dist,
            LookDot = lookDot,
            RankMetric = dist - gazeBonus,
        })
    end

    for _, part in ipairs(nearbyParts) do
        if part and part.Parent and not isPlayerCharacterDescendant(part) then
            collectPartInteractives(part, evaluateInteractive)
            local parentModel = part:FindFirstAncestorOfClass("Model")
            if parentModel and parentModel ~= Workspace and not inspectedModels[parentModel] then
                inspectedModels[parentModel] = true
                local ok, extSize = pcall(function() return parentModel:GetExtentsSize() end)
                if ok and extSize and extSize.Magnitude <= AI_CONFIG.MaxModelScanSize then
                    for _, desc in ipairs(parentModel:GetDescendants()) do
                        evaluateInteractive(desc)
                    end
                end
            end
        end
    end

    if #candidates == 0 then
        updateUIStatus("30 stud yakında öğrenilecek geçerli kanıt bulunamadı.")
        return
    end

    table.sort(candidates, function(a, b) return a.RankMetric < b.RankMetric end)

    local bestDist = candidates[1].Distance
    local learnedNamesList = {}
    local meshCount = 0

    for i = 1, math.min(#candidates, 3) do
        local item = candidates[i]
        if item.Distance <= bestDist + 8 or item.LookDot >= 0.82 then
            local rLower = string.lower(item.Root.Name)
            local aLower = string.lower(item.Anchor.Name)

            State.ForceWhitelistObjects[item.Root] = true
            State.ForceWhitelistObjects[item.Anchor] = true
            State.TempBlacklist[item.Root] = nil
            State.CollectedCache[item.Root] = nil
            State.AI.FailCounts[item.Root] = nil

            if not genericNames[rLower] and #rLower >= 2 then
                State.LearnedEvidenceNames[rLower] = true
                DetectiveAI.ReinforceFeature("Name", rLower, 0.30)
            end
            if not genericNames[aLower] and #aLower >= 2 then
                State.LearnedEvidenceNames[aLower] = true
                DetectiveAI.ReinforceFeature("Name", aLower, 0.25)
            end

            for _, mId in ipairs(collectMeshIds(item.Root) or {}) do
                State.LearnedMeshIds[mId] = true
                DetectiveAI.ReinforceFeature("Mesh", mId, 0.35)
                meshCount += 1
            end

            local visSig = DetectiveAI.BuildVisualSignature(item.Anchor)
            if visSig then
                DetectiveAI.ReinforceFeature("Visual", visSig, 0.20)
            end

            if item.Prompt then
                local objTxt = string.lower(item.Prompt.ObjectText or "")
                local actTxt = string.lower(item.Prompt.ActionText or "")
                if #objTxt >= 3 and not genericNames[objTxt] then
                    State.LearnedPromptTexts[objTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", objTxt, 0.30)
                end
                if #actTxt >= 4 and actTxt ~= "interact" and actTxt ~= "use" then
                    State.LearnedPromptTexts[actTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", actTxt, 0.20)
                end
            end

            for _, zone in ipairs(State.PatrolZones) do
                if (zone.Position - item.Position).Magnitude <= AI_CONFIG.ZoneMergeRadius * 1.5 then
                    DetectiveAI.RecordZoneVisit(zone, 1)
                    break
                end
            end

            table.insert(learnedNamesList, item.Root.Name)
        end
    end

    updateUIStatus(string.format("AI Öğrendi: %s (Mesh: %d)", table.concat(learnedNamesList, ", "), meshCount))
end

-- ==========================================
-- 8. PART 2: KANIT DEĞERLENDİRME, TARAMA VE TOPLAMA
-- ==========================================
local function evaluateEvidenceCandidate(interactObj)
    if not interactObj or not interactObj.Parent then return nil, nil end

    if interactObj:IsA("ProximityPrompt") then
        if not interactObj.Enabled or safeIsDepositPrompt(interactObj, true) then
            return nil, nil
        end
    elseif interactObj:IsA("ClickDetector") then
        if interactObj.MaxActivationDistance <= 0 then return nil, nil end
    end

    local rootTarget, anchorPart = resolveEvidenceRoot(interactObj)
    if not rootTarget or not anchorPart then return nil, nil end

    if interactObj:IsA("TouchTransmitter") and anchorPart:IsA("BasePart") and not anchorPart.CanTouch then
        return nil, nil
    end

    if DetectiveAI.IsTempBlacklisted(rootTarget) or State.CollectedCache[rootTarget] then
        return nil, nil
    end

    if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat") then return nil, nil end
    if not isPartOrModelVisible(rootTarget, interactObj) then return nil, nil end

    local isPrompt = interactObj:IsA("ProximityPrompt")
    local promptText = isPrompt
        and ((interactObj.ObjectText or "") .. " " .. (interactObj.ActionText or "") .. " " .. interactObj.Name)
        or interactObj.Name

    local propNames = string.lower(anchorPart.Name .. " " .. rootTarget.Name)
    local lowerPrompt = string.lower(promptText)

    local isWhitelisted = State.ForceWhitelistObjects[rootTarget] or State.ForceWhitelistObjects[anchorPart]
    if not isWhitelisted then
        if matchesKeyword(propNames, CONFIG.BoatNames) or matchesKeyword(lowerPrompt, CONFIG.BoatNames) then
            return nil, nil
        end
    end

    local aiScore, aiReason = DetectiveAI.ScoreCandidate(rootTarget, anchorPart, isPrompt and interactObj or nil)
    if aiScore <= -200 then return nil, nil end

    if isWhitelisted or matchesLearnedSignature(rootTarget, anchorPart, promptText) then
        return rootTarget, anchorPart, 1, math.max(aiScore, 90), (aiReason ~= "" and aiReason or "Öğrenilmişİmza")
    end

    if matchesKeyword(propNames, CONFIG.NonEvidencePropBlacklist)
        or matchesKeyword(lowerPrompt, CONFIG.NonEvidencePropBlacklist)
        or matchesKeyword(lowerPrompt, CONFIG.PromptBlacklist) then
        return nil, nil
    end

    if matchesKeyword(propNames, CONFIG.EvidenceNames)
        or matchesKeyword(lowerPrompt, CONFIG.EvidencePromptKeywords) then
        return rootTarget, anchorPart, 1, math.max(aiScore + 55, 72), "ConfigAnahtar"
    end

    if aiScore >= SCAN_CONFIG.MinAIScoreForAccept and isReasonableEvidenceSize(rootTarget) then
        local prio = aiScore >= 60 and 1 or 2
        return rootTarget, anchorPart, prio, aiScore, aiReason
    end

    if matchesKeyword(lowerPrompt, PICKUP_ACTION_KEYWORDS) and isReasonableEvidenceSize(rootTarget) then
        return rootTarget, anchorPart, 2, math.max(aiScore + 30, 35), "ToplamaFiili"
    end

    return nil, nil
end

local function scanForActiveEvidences(centerPos, maxRadius)
    DetectiveAI.EnsureInteractiveRegistry()
    DetectiveAI.PruneExpiredAlerts()

    local character, rootPart = getCharacterParts()
    local refPos = centerPos or (rootPart and rootPart.Position) or Vector3.zero

    local results = {}
    local seenObjects = {}
    local candidateInteractives = {}
    local addedInteractive = {}

    local function queueInteractive(inst)
        if inst and inst.Parent and not addedInteractive[inst] and isInteractableClass(inst) then
            if not isPlayerCharacterDescendant(inst) then
                addedInteractive[inst] = true
                table.insert(candidateInteractives, inst)
            end
        end
    end

    for obj, alert in pairs(State.AI.LiveAlerts) do
        if obj and obj.Parent and alert then
            if alert.Prompt and alert.Prompt.Parent then
                queueInteractive(alert.Prompt)
            elseif alert.Anchor and alert.Anchor.Parent then
                collectPartInteractives(alert.Anchor, queueInteractive)
            end
        else
            State.AI.LiveAlerts[obj] = nil
        end
    end

    if centerPos and maxRadius and maxRadius <= SCAN_CONFIG.LocalSpatialThreshold then
        local overlapParams = OverlapParams.new()
        overlapParams.FilterType = Enum.RaycastFilterType.Exclude
        overlapParams.FilterDescendantsInstances = character and { character } or {}

        local nearbyParts = Workspace:GetPartBoundsInRadius(centerPos, maxRadius, overlapParams)
        local inspectedModels = {}

        for _, part in ipairs(nearbyParts) do
            if part and part.Parent and not isPlayerCharacterDescendant(part) then
                collectPartInteractives(part, queueInteractive)

                local model = part:FindFirstAncestorOfClass("Model")
                if model and model ~= Workspace and not inspectedModels[model] then
                    inspectedModels[model] = true
                    local ok, extSize = pcall(function() return model:GetExtentsSize() end)
                    if ok and extSize and extSize.Magnitude <= AI_CONFIG.MaxModelScanSize then
                        for _, desc in ipairs(model:GetDescendants()) do
                            queueInteractive(desc)
                        end
                    end
                end
            end
        end
    else
        for inst in pairs(State.AI.InteractiveRegistry) do
            if inst and inst.Parent then
                queueInteractive(inst)
            else
                State.AI.InteractiveRegistry[inst] = nil
            end
        end
    end

    local maxRadiusSq = (maxRadius and maxRadius > 0) and (maxRadius * maxRadius) or nil

    for _, desc in ipairs(candidateInteractives) do
        local rootTarget, anchorPart, priority, aiScore, aiReason = evaluateEvidenceCandidate(desc)
        if rootTarget and anchorPart and not seenObjects[rootTarget] then
            local cf = getTargetCFrame(anchorPart) or getTargetCFrame(rootTarget)
            if cf then
                local inBounds = true
                if centerPos and maxRadiusSq then
                    local d = cf.Position - centerPos
                    inBounds = d:Dot(d) <= maxRadiusSq
                end

                if inBounds then
                    seenObjects[rootTarget] = true
                    local isLive = State.AI.LiveAlerts[rootTarget] ~= nil
                    local utility = DetectiveAI.ComputeTargetUtility(
                        aiScore or 40, priority or 2, cf.Position, refPos, desc, isLive
                    )

                    table.insert(results, {
                        Object = rootTarget,
                        AnchorPart = anchorPart,
                        Interact = desc,
                        CFrame = cf,
                        Priority = priority or 2,
                        AIScore = aiScore or 40,
                        AIReason = aiReason or "",
                        UtilityScore = utility,
                        Distance = (cf.Position - refPos).Magnitude,
                        IsLiveAlert = isLive,
                    })
                end
            end
        end
    end

    table.sort(results, function(a, b)
        if math.abs(a.UtilityScore - b.UtilityScore) > 0.5 then
            return a.UtilityScore > b.UtilityScore
        end
        return a.Distance < b.Distance
    end)

    return results
end

local function triggerAndVerifyEvidence(evInfo)
    local _, rootPart = getCharacterParts()
    if not rootPart or not evInfo or not evInfo.Object or not evInfo.Object.Parent then
        return false
    end

    local interact = evInfo.Interact
    if not interact or not interact.Parent then return false end

    local backpack = LocalPlayer and LocalPlayer:FindFirstChildOfClass("Backpack")
    local prevGuiCount = getBackpackGuiCount()
    local prevBackpackCount = backpack and #backpack:GetChildren() or nil

    local verified = false
    local verifyReason = nil
    local connections = {}

    local function markVerified(reason)
        if not verified then
            verified = true
            verifyReason = reason
        end
    end

    local function cleanupConnections()
        for _, conn in ipairs(connections) do
            pcall(function() conn:Disconnect() end)
        end
        table.clear(connections)
    end

    pcall(function()
        table.insert(connections, evInfo.Object.AncestryChanged:Connect(function(_, newParent)
            if not newParent then markVerified("ObjectRemoved") end
        end))
        table.insert(connections, interact.AncestryChanged:Connect(function(_, newParent)
            if not newParent then markVerified("InteractRemoved") end
        end))
        if interact:IsA("ProximityPrompt") then
            table.insert(connections, interact.Triggered:Connect(function(triggerPlayer)
                if not LocalPlayer or triggerPlayer == LocalPlayer then
                    markVerified("PromptTriggered")
                end
            end))
            table.insert(connections, interact:GetPropertyChangedSignal("Enabled"):Connect(function()
                if not interact.Enabled then markVerified("PromptDisabled") end
            end))
        end
        if backpack then
            table.insert(connections, backpack.ChildAdded:Connect(function()
                markVerified("BackpackItemAdded")
            end))
        end
    end)

    local function checkVerifiedNow()
        if verified then return true end
        local newGuiCount = getBackpackGuiCount()
        if prevGuiCount and newGuiCount and newGuiCount > prevGuiCount then
            markVerified("GuiCountIncreased")
            return true
        end
        if backpack and prevBackpackCount and #backpack:GetChildren() > prevBackpackCount then
            markVerified("BackpackCountIncreased")
            return true
        end
        if not interact.Parent or (interact:IsA("ProximityPrompt") and not interact.Enabled) then
            markVerified("InteractGoneOrDisabled")
            return true
        end
        if not evInfo.Object.Parent or not isPartOrModelVisible(evInfo.Object, interact) then
            markVerified("ObjectGoneOrHidden")
            return true
        end
        return false
    end

    local function waitForVerification(maxWait)
        local deadline = os.clock() + maxWait
        while os.clock() < deadline do
            if checkVerifiedNow() then return true end
            task.wait(SCAN_CONFIG.VerifyPollStep)
        end
        return checkVerifiedNow()
    end

    if interact:IsA("ProximityPrompt") and interact.Parent and interact.Enabled then
        local holdTime = interact.HoldDuration or 0
        local origLOS, origMaxDist

        pcall(function()
            origLOS = interact.RequiresLineOfSight
            origMaxDist = interact.MaxActivationDistance
            interact.RequiresLineOfSight = false
            interact.MaxActivationDistance = math.max(origMaxDist, 18)
        end)

        local hasFirePrompt = typeof(fireproximityprompt) == "function"
        local stats = State.AI.TriggerStats
        local fireRate = stats.FireSuccess / (stats.FireSuccess + stats.FireFail + 1)
        local holdRate = stats.HoldSuccess / (stats.HoldSuccess + stats.HoldFail + 1)
        local preferFireFirst = hasFirePrompt and (fireRate >= holdRate - 0.15)

        local function tryFirePrompt()
            if not hasFirePrompt or not interact.Parent or not interact.Enabled then return false end
            pcall(function() fireproximityprompt(interact) end)
            if waitForVerification(SCAN_CONFIG.PrimaryTriggerWait) then
                stats.FireSuccess += 1
                return true
            end
            stats.FireFail += 1
            return false
        end

        local function tryHoldPrompt()
            if not interact.Parent or not interact.Enabled then return false end
            pcall(function() interact:InputHoldBegin() end)
            local holdWait = holdTime > 0 and (holdTime + 0.14) or 0.12
            local earlyOk = waitForVerification(holdWait)
            pcall(function() interact:InputHoldEnd() end)
            if earlyOk or waitForVerification(0.22) then
                stats.HoldSuccess += 1
                return true
            end
            stats.HoldFail += 1
            return false
        end

        if preferFireFirst then
            if not tryFirePrompt() then tryHoldPrompt() end
        else
            if not tryHoldPrompt() then tryFirePrompt() end
        end

        pcall(function()
            if interact and interact.Parent and origLOS ~= nil then
                interact.RequiresLineOfSight = origLOS
                interact.MaxActivationDistance = origMaxDist
            end
        end)

    elseif interact:IsA("ClickDetector") and interact.Parent then
        pcall(function()
            if typeof(fireclickdetector) == "function" then
                fireclickdetector(interact)
            end
        end)
        waitForVerification(SCAN_CONFIG.VerifyMaxWait)

    elseif interact:IsA("TouchTransmitter") and evInfo.AnchorPart and evInfo.AnchorPart:IsA("BasePart") then
        if typeof(firetouchinterest) == "function" then
            pcall(function()
                firetouchinterest(rootPart, evInfo.AnchorPart, 0)
                task.wait(0.08)
                firetouchinterest(rootPart, evInfo.AnchorPart, 1)
            end)
        else
            local savedCF = rootPart.CFrame
            pcall(function()
                rootPart.CFrame = CFrame.new(evInfo.AnchorPart.Position + Vector3.new(0, 1.5, 0))
                task.wait(0.12)
                if rootPart and rootPart.Parent then rootPart.CFrame = savedCF end
            end)
        end
        waitForVerification(SCAN_CONFIG.VerifyMaxWait)
    end

    if not verified then
        waitForVerification(0.15)
    end

    cleanupConnections()
    DetectiveAI.RecordInteractionOutcome(evInfo, verified, verifyReason)
    return verified
end

-- ==========================================
-- 9. KİLİTLENMEZ & HATA KORUMALI ANA DEVRİYE MOTORU
-- (Cooldown hata zincirinden tamamen izole + AI UCB1 entegre)
-- ==========================================
do
    local lastPatrolToggleAt = 0

    local function setPatrolButtonUI(running)
        if UI.ToggleBtn and UI.ToggleBtn.Parent then
            if running then
                UI.ToggleBtn.Text = "DEVRİYEYİ DURDUR"
                UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
            else
                UI.ToggleBtn.Text = "DEVRİYE VE TOPLAMAYI BAŞLAT"
                UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(44, 168, 96)
            end
        end
        updateFloatingIndicator()
    end

    local function collectSingleEvidence(targetEv, myToken)
        if not targetEv or not targetEv.Object or not targetEv.Object.Parent then return false end
        if not (genv.AutoDetective and State.PatrolToken == myToken) then return false end

        updateUIStatus("Kanıt alınıyor: " .. targetEv.Object.Name)
        local arrived = moveToCFrame(targetEv.CFrame)
        if not (genv.AutoDetective and State.PatrolToken == myToken) then return false end

        if not arrived then
            DetectiveAI.RecordInteractionOutcome(targetEv, false, "MoveFailed")
            return false
        end

        if not targetEv.Object.Parent or not targetEv.Interact or not targetEv.Interact.Parent then
            return false
        end

        task.wait(0.12)
        local collected = false
        local retries = math.max(tonumber(CONFIG.RetryInteractCount) or 3, 1)

        for _ = 1, retries do
            if not (genv.AutoDetective and State.PatrolToken == myToken) then break end
            if triggerAndVerifyEvidence(targetEv) then
                collected = true
                break
            end
            task.wait(0.12)
        end

        State.IsMovingOrInteracting = false

        if collected then
            local realGuiCount = getBackpackGuiCount()
            if realGuiCount then
                updateUICounter(realGuiCount)
            else
                updateUICounter(State.CurrentCollected + 1)
            end
        end

        return collected
    end

    function State.PatrolEngine.Stop(reasonText)
        State.PatrolToken = (State.PatrolToken or 0) + 1
        genv.AutoDetective = false
        State.LoopRunning = false
        State.IsMovingOrInteracting = false
        RuntimeCache.ActiveMoveToken += 1

        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end

        restoreCharacterCollision()
        setPatrolButtonUI(false)

        if reasonText then
            updateUIStatus(reasonText)
        end

        local oldThread = State.PatrolThread
        State.PatrolThread = nil
        if oldThread and oldThread ~= coroutine.running() then
            pcall(task.cancel, oldThread)
        end
    end

    function State.PatrolEngine.Start()
        -- Cooldown çalışıyorsa temiz kapat
        if State.CooldownRefreshing and State.CooldownEngine and State.CooldownEngine.Stop then
            State.CooldownEngine.Stop(nil)
        end

        -- Önceki olası takılı thread'i iptal et
        local oldThread = State.PatrolThread
        State.PatrolThread = nil
        if oldThread and oldThread ~= coroutine.running() then
            pcall(task.cancel, oldThread)
        end

        State.PatrolToken = (State.PatrolToken or 0) + 1
        local myToken = State.PatrolToken
        genv.AutoDetective = true
        State.LoopRunning = true
        setPatrolButtonUI(true)
        updateUIStatus("Devriye başlatılıyor...")

        State.PatrolThread = task.spawn(function()
            local consecutiveErrors = 0

            while genv.AutoDetective and State.PatrolToken == myToken do
                local okTick, tickErr = pcall(function()
                    local _, rootPart = getCharacterParts()
                    if not rootPart then
                        updateUIStatus("Karakter bekleniyor...")
                        task.wait(0.5)
                        return
                    end

                    syncBackpackGuiCounter()

                    if State.CurrentCollected >= (CONFIG.TargetEvidenceCount or 5) then
                        updateUIStatus("Hedef kanıt tamamlandı, tekneye teslim ediliyor...")
                        safeDepositEvidenceAtBoat()
                        task.wait(0.8)
                        return
                    end

                    -- 1) Öncelikli aktif kanıt kontrolü
                    local activeList = scanForActiveEvidences(nil, nil)
                    if #activeList > 0 then
                        collectSingleEvidence(activeList[1], myToken)
                        task.wait(0.18)
                        return
                    end

                    -- 2) Oda listesi boşsa güvenli oluştur veya taramanın bitmesini bekle
                    if #State.PatrolZones == 0 then
                        if State.AI.IsBuildingZones then
                            updateUIStatus("Oda taraması tamamlanıyor...")
                            task.wait(0.3)
                            return
                        else
                            buildPatrolZones()
                        end
                    end

                    -- 3) AI UCB1 + Isı Yayılımı ile sıradaki en verimli odayı seç
                    if #State.PatrolZones > 0 then
                        local boatPos = (BoatMemory and BoatMemory.DepositCFrame) and BoatMemory.DepositCFrame.Position or nil
                        local zone = DetectiveAI.SelectNextPatrolZone(
                            rootPart.Position,
                            boatPos,
                            DetectiveAI.GetInventoryFillRatio()
                        )

                        if not zone then
                            if State.CurrentZoneIndex > #State.PatrolZones then
                                State.CurrentZoneIndex = 1
                            end
                            zone = State.PatrolZones[State.CurrentZoneIndex]
                            State.CurrentZoneIndex += 1
                        end

                        updateUIZone(string.format("AI Devriye: %s (%d oda)", zone.Name, #State.PatrolZones))
                        updateUIStatus("Oda taranıyor: " .. zone.Name)

                        local arrived = DetectiveAI.MoveToZone(zone)
                        State.IsMovingOrInteracting = false
                        if not (genv.AutoDetective and State.PatrolToken == myToken) then return end

                        if arrived then
                            task.wait(0.42)
                            local roomEvidences = scanForActiveEvidences(zone.Position, CONFIG.ZoneScanRadius or 65)
                            DetectiveAI.RecordZoneVisit(zone, #roomEvidences)

                            if #roomEvidences > 0 then
                                updateUIStatus("Odada kanıt bulundu: " .. roomEvidences[1].Object.Name)
                                collectSingleEvidence(roomEvidences[1], myToken)
                            end
                        end
                    else
                        State.IsMovingOrInteracting = false
                        updateUIStatus("Kanıt ve oda bekleniyor...")
                        task.wait(0.6)
                    end
                end)

                if not okTick then
                    consecutiveErrors += 1
                    warn("[PatrolLoop] Kurtarılan hata:", tickErr)
                    State.IsMovingOrInteracting = false
                    restoreCharacterCollision()
                    updateUIStatus("Hata toparlandı, devam ediliyor...")
                    task.wait(math.min(0.4 * consecutiveErrors, 2.0))
                else
                    consecutiveErrors = 0
                    task.wait(0.14)
                end
            end

            -- Sadece bu token hâlâ güncel ise durumu kapat (yeni başlatılan döngüyü ezmez)
            if State.PatrolToken == myToken then
                State.LoopRunning = false
                State.PatrolThread = nil
                State.IsMovingOrInteracting = false
                restoreCharacterCollision()
                if State.ActiveTween then
                    pcall(function() State.ActiveTween:Cancel() end)
                    State.ActiveTween = nil
                end
                setPatrolButtonUI(false)
                updateUIStatus("Durduruldu.")
            end
        end)
    end

    function State.PatrolEngine.Toggle()
        local now = os.clock()
        if (now - lastPatrolToggleAt) < 0.25 then return end
        lastPatrolToggleAt = now

        if genv.AutoDetective then
            State.PatrolEngine.Stop("Durduruldu.")
        else
            State.PatrolEngine.Start()
        end
    end
end

-- ==========================================
-- 10. OTURUM AÇILIŞI: AI HAFIZA YÜKLEME
-- ==========================================
task.spawn(function()
    DetectiveAI.LoadMemoryFromStorage()
end)

-- ==========================================
-- AKILLI TEKNE & DEPOSIT BÖLGESİ MODELLEME
-- ==========================================
local function isBlockedBoatPrompt(prompt)
    if not prompt or not prompt.Parent then return true end
    if prompt.Parent:IsA("Seat") or prompt.Parent:IsA("VehicleSeat") then
        return true
    end
    local combined = string.lower(
        (prompt.ActionText or "") .. " " ..
        (prompt.ObjectText or "") .. " " ..
        (prompt.Name or "") .. " " ..
        (prompt.Parent.Name or "")
    )
    return matchesKeyword(combined, CONFIG.BoatBlockedKeywords)
end

local function isDepositPrompt(prompt, allowDisabled)
    if not prompt or not prompt:IsA("ProximityPrompt") then
        return false
    end
    if not allowDisabled and not prompt.Enabled then
        return false
    end
    if isBlockedBoatPrompt(prompt) then
        return false
    end
    local fullText = string.lower(
        (prompt.ActionText or "") .. " " ..
        (prompt.ObjectText or "") .. " " ..
        (prompt.Name or "") .. " " ..
        (prompt.Parent and prompt.Parent.Name or "")
    )
    return matchesKeyword(fullText, CONFIG.DepositKeywords)
end

local function findBoatModelFor(instance)
    local current = instance
    while current and current ~= Workspace do
        if current:IsA("Model") and matchesKeyword(current.Name, CONFIG.BoatNames) then
            return current
        end
        current = current.Parent
    end
    return nil
end

local function detectBoatUnderPlayer()
    local character, rootPart = getCharacterParts()
    if not character or not rootPart then return nil, nil end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { character }

    local hit = Workspace:Raycast(rootPart.Position, Vector3.new(0, -25, 0), params)
    if hit and hit.Instance then
        local named = findBoatModelFor(hit.Instance)
        if named then
            return named, hit.Instance
        end
        local model = hit.Instance:FindFirstAncestorOfClass("Model")
        if model and model ~= Workspace then
            local ok, size = pcall(function() return model:GetExtentsSize() end)
            if ok and size and size.X < 150 and size.Z < 150 then
                return model, hit.Instance
            end
        end
        if hit.Instance.Size.X < 150 and hit.Instance.Size.Z < 150 then
            return hit.Instance, hit.Instance
        end
    end
    return nil, nil
end

local function findBoatModelInWorkspace()
    if BoatMemory.BoatModel and BoatMemory.BoatModel.Parent then
        return BoatMemory.BoatModel
    end

    local bestBoat = nil
    local bestScore = -1
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if (obj:IsA("Model") or obj:IsA("Folder")) and not isPlayerCharacterDescendant(obj) then
            if matchesKeyword(obj.Name, CONFIG.BoatNames) and getTargetCFrame(obj) then
                local score = 10
                if obj:FindFirstChildWhichIsA("VehicleSeat", true) or obj:FindFirstChildWhichIsA("Seat", true) then
                    score = score + 20
                end
                if matchesKeyword(obj.Name, {"boat", "tekne", "ship", "gemi", "vessel", "coastguard"}) then
                    score = score + 15
                end
                if score > bestScore then
                    bestScore = score
                    bestBoat = obj
                end
            end
        end
    end
    if bestBoat then
        BoatMemory.BoatModel = bestBoat
        return bestBoat
    end

    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("VehicleSeat") and not isPlayerCharacterDescendant(obj) then
            local model = obj:FindFirstAncestorOfClass("Model")
            if model and model ~= Workspace then
                BoatMemory.BoatModel = model
                return model
            end
        end
    end

    local underModel = detectBoatUnderPlayer()
    if underModel then
        BoatMemory.BoatModel = underModel
        return underModel
    end

    return nil
end

local function saveDepositToMemory(prompt, cf, boatModel, isVerified, isManualLock, touchPart)
    local bModel = boatModel or (prompt and findBoatModelFor(prompt)) or findBoatModelInWorkspace()
    BoatMemory.DepositPrompt = prompt or BoatMemory.DepositPrompt
    BoatMemory.DepositPart = (prompt and prompt.Parent) or BoatMemory.DepositPart
    BoatMemory.DepositTouchPart = touchPart or BoatMemory.DepositTouchPart
    BoatMemory.DepositCFrame = cf
    BoatMemory.BoatModel = bModel
    BoatMemory.Verified = isVerified or BoatMemory.Verified
    if isManualLock ~= nil then
        BoatMemory.ManualLocked = isManualLock
    end

    if bModel and cf then
        local bCF = getTargetCFrame(bModel)
        if bCF then
            BoatMemory.RelativeOffset = bCF:ToObjectSpace(cf)
        end
    end
end

local function findNearbyDepositCandidates(centerPos, radius)
    local foundPrompt = nil
    local foundTouch = nil
    local bestPromptDist = radius
    local bestTouchDist = radius

    for _, desc in ipairs(Workspace:GetDescendants()) do
        if not isPlayerCharacterDescendant(desc) then
            if desc:IsA("ProximityPrompt") and not isBlockedBoatPrompt(desc) then
                local pCF = getTargetCFrame(desc.Parent)
                if pCF then
                    local d = (pCF.Position - centerPos).Magnitude
                    if d < bestPromptDist then
                        if isDepositPrompt(desc, true) then
                            bestPromptDist = d
                            foundPrompt = desc
                        elseif not foundPrompt and d <= 14 then
                            local combined = string.lower((desc.ActionText or "") .. " " .. (desc.ObjectText or "") .. " " .. desc.Parent.Name)
                            if not matchesKeyword(combined, {"collect", "take", "pick", "al", "topla"}) then
                                bestPromptDist = d
                                foundPrompt = desc
                            end
                        end
                    end
                end
            elseif desc:IsA("TouchTransmitter") and desc.Parent and desc.Parent:IsA("BasePart") then
                if not desc.Parent:IsA("Seat") and not desc.Parent:IsA("VehicleSeat") then
                    local d = (desc.Parent.Position - centerPos).Magnitude
                    if d < bestTouchDist then
                        bestTouchDist = d
                        foundTouch = desc.Parent
                    end
                end
            end
        end
    end

    return foundPrompt, foundTouch
end

local function sealManualBoatDepositPoint()
    local _, rootPart = getCharacterParts()
    if not rootPart then
        updateUIStatus("Karakter bulunamadı, nokta kaydedilemedi.")
        return
    end

    local standCF = rootPart.CFrame
    local boatModel = detectBoatUnderPlayer() or findBoatModelInWorkspace()
    local nearPrompt, nearTouch = findNearbyDepositCandidates(rootPart.Position, 24)

    BoatMemory.DepositPrompt = nearPrompt
    BoatMemory.DepositPart = nearPrompt and nearPrompt.Parent or nil
    BoatMemory.DepositTouchPart = nearTouch
    BoatMemory.RelativeOffset = nil
    saveDepositToMemory(nearPrompt, standCF, boatModel, true, true, nearTouch)

    SaveBoatBtn.BackgroundColor3 = Color3.fromRGB(38, 165, 110)
    SaveBoatBtn.Text = "Tekne Konumu Kaydedildi [Güncelle]"

    local boatName = boatModel and boatModel.Name or "Sabit Konum"
    updateUIZone(string.format("%d Oda | Tekne: Kayıtlı (%s)", #State.PatrolZones, boatName))
    updateUIStatus("Deposit Evidence noktası başarıyla kaydedildi!")
end

local function getSmartBoatSternProbePoints(boatModel)
    local points = {}
    if not boatModel or not boatModel.Parent then return points end

    local boatCF = getTargetCFrame(boatModel)
    if not boatCF then return points end

    if BoatMemory.RelativeOffset then
        table.insert(points, boatCF * BoatMemory.RelativeOffset)
    end

    for _, desc in ipairs(Workspace:GetDescendants()) do
        if not isPlayerCharacterDescendant(desc) then
            if desc:IsA("ProximityPrompt") and isDepositPrompt(desc, true) then
                local pCF = getTargetCFrame(desc.Parent)
                if pCF then
                    table.insert(points, 1, pCF + Vector3.new(0, 1.5, 0))
                end
            elseif desc:IsA("BasePart") and desc.Parent and not desc:IsA("Seat") and not desc:IsA("VehicleSeat") then
                local d = (desc.Position - boatCF.Position).Magnitude
                if d <= 50 then
                    local lowerName = string.lower(desc.Name)
                    local hasTouch = desc:FindFirstChildOfClass("TouchTransmitter") ~= nil
                    local hasGui = desc:FindFirstChildOfClass("BillboardGui") ~= nil or desc:FindFirstChildOfClass("SurfaceGui") ~= nil
                    if hasTouch or hasGui or matchesKeyword(lowerName, {"deposit", "evidence", "deliver", "zone", "pad", "circle", "stern", "back", "rear", "trigger", "area"}) then
                        table.insert(points, desc.CFrame + Vector3.new(0, 2, 0))
                    end
                end
            end
        end
    end

    if boatModel:IsA("Model") then
        local ok, boxCF, boxSize = pcall(function() return boatModel:GetBoundingBox() end)
        if ok and boxCF and boxSize then
            local deckY = boxCF.Position.Y + math.min(boxSize.Y * 0.25, 3.5)
            local centerDeck = Vector3.new(boxCF.Position.X, deckY, boxCF.Position.Z)

            local longAxisVec
            local halfLen
            if boxSize.Z >= boxSize.X then
                longAxisVec = boxCF.LookVector
                halfLen = boxSize.Z * 0.38
            else
                longAxisVec = boxCF.RightVector
                halfLen = boxSize.X * 0.38
            end

            local endA = centerDeck + (longAxisVec * halfLen)
            local endB = centerDeck - (longAxisVec * halfLen)

            local helm = boatModel:FindFirstChildWhichIsA("VehicleSeat", true) or boatModel:FindFirstChildWhichIsA("Seat", true)
            if helm then
                local distA = (endA - helm.Position).Magnitude
                local distB = (endB - helm.Position).Magnitude
                local sternPos = (distA >= distB) and endA or endB
                local bowPos = (distA >= distB) and endB or endA
                local midSternPos = centerDeck:Lerp(sternPos, 0.55)

                table.insert(points, CFrame.new(sternPos))
                table.insert(points, CFrame.new(midSternPos))
                table.insert(points, CFrame.new(centerDeck))
                table.insert(points, CFrame.new(bowPos))
            else
                table.insert(points, CFrame.new(endB))
                table.insert(points, CFrame.new(endA))
                table.insert(points, CFrame.new(centerDeck))
            end
        end
    end

    local filtered = {}
    for _, cf in ipairs(points) do
        local tooClose = false
        for _, existing in ipairs(filtered) do
            if (existing.Position - cf.Position).Magnitude < 3.5 then
                tooClose = true
                break
            end
        end
        if not tooClose then
            table.insert(filtered, cf)
        end
    end

    return filtered
end

local function scanAndMemorizeBoatDeposit()
    if BoatMemory.ManualLocked then
        if BoatMemory.BoatModel and BoatMemory.BoatModel.Parent and BoatMemory.RelativeOffset then
            local liveBoatCF = getTargetCFrame(BoatMemory.BoatModel)
            if liveBoatCF then
                local liveCF = liveBoatCF * BoatMemory.RelativeOffset
                BoatMemory.DepositCFrame = liveCF
                local p, t = findNearbyDepositCandidates(liveCF.Position, 20)
                if p then BoatMemory.DepositPrompt = p end
                if t then BoatMemory.DepositTouchPart = t end
                return { Prompt = BoatMemory.DepositPrompt, TouchPart = BoatMemory.DepositTouchPart, CFrame = liveCF, BoatModel = BoatMemory.BoatModel }
            end
        elseif BoatMemory.DepositCFrame and (not BoatMemory.BoatModel or BoatMemory.BoatModel.Parent) then
            local p, t = findNearbyDepositCandidates(BoatMemory.DepositCFrame.Position, 20)
            if p then BoatMemory.DepositPrompt = p end
            if t then BoatMemory.DepositTouchPart = t end
            return { Prompt = BoatMemory.DepositPrompt, TouchPart = BoatMemory.DepositTouchPart, CFrame = BoatMemory.DepositCFrame, BoatModel = BoatMemory.BoatModel }
        else
            BoatMemory.ManualLocked = false
            BoatMemory.Verified = false
            BoatMemory.RelativeOffset = nil
            SaveBoatBtn.BackgroundColor3 = Color3.fromRGB(32, 138, 150)
            SaveBoatBtn.Text = "Tekne / Deposit Konumu Kaydet"
        end
    end

    for _, obj in ipairs(Workspace:GetDescendants()) do
        if not isPlayerCharacterDescendant(obj) and isDepositPrompt(obj, true) then
            local cf = getTargetCFrame(obj.Parent)
            if cf then
                local boatModel = findBoatModelFor(obj)
                saveDepositToMemory(obj, cf, boatModel, obj.Enabled, false, nil)
                return { Prompt = obj, TouchPart = nil, CFrame = cf, BoatModel = boatModel }
            end
        end
    end

    local _, rootPart = getCharacterParts()
    if rootPart then
        local nearPrompt, nearTouch = findNearbyDepositCandidates(rootPart.Position, 22)
        local underBoat = detectBoatUnderPlayer()
        if nearPrompt or nearTouch or underBoat then
            local targetCF = (nearPrompt and getTargetCFrame(nearPrompt.Parent))
                or (nearTouch and nearTouch.CFrame)
                or rootPart.CFrame
            saveDepositToMemory(nearPrompt, targetCF, underBoat, true, false, nearTouch)
            return { Prompt = nearPrompt, TouchPart = nearTouch, CFrame = targetCF, BoatModel = underBoat }
        end
    end

    local boatModel = findBoatModelInWorkspace()
    if boatModel then
        local boatCF = getTargetCFrame(boatModel)
        if boatCF then
            local liveCF = (BoatMemory.RelativeOffset and (boatCF * BoatMemory.RelativeOffset))
                or (BoatMemory.DepositPart and getTargetCFrame(BoatMemory.DepositPart))
                or BoatMemory.DepositCFrame

            if not liveCF then
                local probes = getSmartBoatSternProbePoints(boatModel)
                liveCF = probes[1] or (boatCF * CFrame.new(0, 2, 8))
            end

            saveDepositToMemory(BoatMemory.DepositPrompt, liveCF, boatModel, BoatMemory.Verified, false, BoatMemory.DepositTouchPart)
            return { Prompt = BoatMemory.DepositPrompt, TouchPart = BoatMemory.DepositTouchPart, CFrame = liveCF, BoatModel = boatModel }
        end
    end

    return nil
end

local function disableSeatsNear(centerPos, boatModel)
    if boatModel then
        for _, desc in ipairs(boatModel:GetDescendants()) do
            if desc:IsA("Seat") or desc:IsA("VehicleSeat") then
                pcall(function() desc.Disabled = true end)
            end
        end
    end
    if centerPos then
        for _, desc in ipairs(Workspace:GetDescendants()) do
            if (desc:IsA("Seat") or desc:IsA("VehicleSeat")) and (desc.Position - centerPos).Magnitude < 45 then
                pcall(function() desc.Disabled = true end)
            end
        end
    end
end

local function triggerDepositInteractions(targetCF, boatModel, keepExistingCoords)
    local _, rootPart, humanoid = getCharacterParts()
    if not rootPart then return false end
    unseatCharacter(humanoid)

    local interacted = false
    local nearPrompt, nearTouch = findNearbyDepositCandidates(rootPart.Position, 24)
    local promptToUse = (BoatMemory.DepositPrompt and BoatMemory.DepositPrompt.Parent and BoatMemory.DepositPrompt) or nearPrompt
    local touchToUse = (BoatMemory.DepositTouchPart and BoatMemory.DepositTouchPart.Parent and BoatMemory.DepositTouchPart) or nearTouch

    if promptToUse and promptToUse.Parent then
        local pCF = getTargetCFrame(promptToUse.Parent)
        if pCF and (rootPart.Position - pCF.Position).Magnitude <= math.max(promptToUse.MaxActivationDistance + 16, 26) then
            rootPart.CFrame = getSafeLookCFrame(rootPart.Position, pCF.Position)
            pcall(function()
                promptToUse.Enabled = true
                promptToUse.RequiresLineOfSight = false
                promptToUse.MaxActivationDistance = math.max(promptToUse.MaxActivationDistance, 25)
            end)
            pcall(function()
                if typeof(fireproximityprompt) == "function" then
                    fireproximityprompt(promptToUse)
                end
            end)
            pcall(function()
                promptToUse:InputHoldBegin()
                task.wait((promptToUse.HoldDuration or 0) + 0.18)
                promptToUse:InputHoldEnd()
            end)
            interacted = true
        end
    end

    if touchToUse and touchToUse.Parent and typeof(firetouchinterest) == "function" then
        pcall(function()
            firetouchinterest(rootPart, touchToUse, 0)
            task.wait(0.12)
            firetouchinterest(rootPart, touchToUse, 1)
        end)
        interacted = true
    end

    if interacted then
        if not keepExistingCoords then
            saveDepositToMemory(promptToUse, CFrame.new(rootPart.Position), boatModel, true, BoatMemory.ManualLocked, touchToUse)
        else
            BoatMemory.DepositPrompt = promptToUse
            BoatMemory.DepositTouchPart = touchToUse
        end
    end

    return interacted
end

local function depositEvidenceAtBoat()
    updateUIStatus("Tekne Deposit noktasına gidiliyor...")
    local _, rootPart, humanoid = getCharacterParts()
    if not rootPart or not humanoid then return false end
    unseatCharacter(humanoid)

    local info = scanAndMemorizeBoatDeposit()
    if not info or not info.CFrame then
        updateUIStatus("Tekne bulunamadı! Tekneye gidip 'Tekne Konumu Kaydet'e basın.")
        State.IsMovingOrInteracting = false
        return false
    end

    local boatModel = info.BoatModel or findBoatModelInWorkspace()
    disableSeatsNear(info.CFrame.Position, boatModel)

    if BoatMemory.ManualLocked then
        for attempt = 1, CONFIG.RetryInteractCount do
            local freshInfo = scanAndMemorizeBoatDeposit()
            local sealedCF = (freshInfo and freshInfo.CFrame) or info.CFrame

            updateUIStatus(string.format("Kayıtlı Deposit noktasına gidiliyor (%d/%d)...", attempt, CONFIG.RetryInteractCount))
            moveToCFrame(sealedCF, Vector3.new(0, 0.5, 0))

            State.IsMovingOrInteracting = false
            restoreCharacterCollision()
            _, rootPart, humanoid = getCharacterParts()
            if rootPart and humanoid then
                unseatCharacter(humanoid)
                pcall(function() humanoid:MoveTo(sealedCF.Position) end)
            end
            task.wait(0.35)

            if triggerDepositInteractions(sealedCF, boatModel, true) then
                task.wait(0.35)
                updateUICounter(0)
                table.clear(State.CollectedCache)
                table.clear(State.TempBlacklist)
                updateUIStatus("Kanıtlar tekneye teslim edildi!")
                return true
            end
        end

        State.IsMovingOrInteracting = false
        updateUIStatus("Teslimat tetiklenemedi, tekrar deneniyor...")
        return false
    end

    moveToCFrame(info.CFrame, Vector3.new(0, 1.0, 0))
    State.IsMovingOrInteracting = false
    restoreCharacterCollision()
    task.wait(0.3)

    if triggerDepositInteractions(info.CFrame, boatModel, false) then
        task.wait(0.35)
        updateUICounter(0)
        table.clear(State.CollectedCache)
        table.clear(State.TempBlacklist)
        updateUIStatus("Kanıtlar tekneye teslim edildi!")
        return true
    end

    local probePoints = getSmartBoatSternProbePoints(boatModel)
    if #probePoints == 0 then
        table.insert(probePoints, info.CFrame)
    end

    for attempt = 1, CONFIG.RetryInteractCount do
        for idx, probeCF in ipairs(probePoints) do
            _, rootPart, humanoid = getCharacterParts()
            if not rootPart then break end
            unseatCharacter(humanoid)
            disableSeatsNear(probeCF.Position, boatModel)

            updateUIStatus(string.format("Tekne güvertesi taranıyor (%d/%d)...", idx, #probePoints))
            moveToCFrame(probeCF, Vector3.new(0, 1.0, 0))

            State.IsMovingOrInteracting = false
            restoreCharacterCollision()
            if humanoid then
                pcall(function() humanoid:MoveTo(probeCF.Position) end)
            end
            task.wait(0.35)

            if triggerDepositInteractions(probeCF, boatModel, false) then
                task.wait(0.35)
                updateUICounter(0)
                table.clear(State.CollectedCache)
                table.clear(State.TempBlacklist)
                updateUIStatus("Kanıtlar tekneye teslim edildi!")
                return true
            end
        end
        task.wait(0.2)
    end

    State.IsMovingOrInteracting = false
    updateUIStatus("Deposit tetiklenemedi, tekrar deneniyor...")
    return false
end

-- ==========================================
-- BUTON BAĞLANTILARI (V5 - TAM GÜNCEL)
-- ==========================================
table.insert(State.Connections, UI.MinBtn.MouseButton1Click:Connect(function()
    UI.MainFrame.Visible = false
end))

table.insert(State.Connections, UI.CloseBtn.MouseButton1Click:Connect(function()
    genv.AutoDetective = false
    State.BoatWatcherActive = false
    if State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end
    State.IsMovingOrInteracting = false
    pcall(restoreCharacterCollision)
    if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
    ScreenGui:Destroy()
end))

table.insert(State.Connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and input.KeyCode == Enum.KeyCode.RightControl then
        UI.MainFrame.Visible = not UI.MainFrame.Visible
    end
end))

table.insert(State.Connections, UI.GoBoatBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        State.BoatEngine.DepositAtBoat(false)
    end)
end))

table.insert(State.Connections, UI.SaveBoatBtn.MouseButton1Click:Connect(function()
    State.BoatEngine.SealManualPoint()
end))

table.insert(State.Connections, UI.MinusBtn.MouseButton1Click:Connect(function()
    updateUICounter(math.max(0, State.CurrentCollected - 1))
end))

table.insert(State.Connections, UI.PlusBtn.MouseButton1Click:Connect(function()
    updateUICounter(State.CurrentCollected + 1)
    if State.CurrentCollected >= CONFIG.TargetEvidenceCount then
        task.spawn(function()
            State.BoatEngine.DepositAtBoat(false)
        end)
    end
end))

table.insert(State.Connections, UI.NoclipBtn.MouseButton1Click:Connect(function()
    CONFIG.NoclipOnMove = not CONFIG.NoclipOnMove
    if not CONFIG.NoclipOnMove then
        pcall(restoreCharacterCollision)
    end
    UI.NoclipBtn.Text = CONFIG.NoclipOnMove and "Noclip: AÇIK" or "Noclip: KAPALI"
    UI.NoclipBtn.BackgroundColor3 = CONFIG.NoclipOnMove and Color3.fromRGB(46, 145, 95) or Color3.fromRGB(120, 55, 65)
end))

table.insert(State.Connections, UI.ModeBtn.MouseButton1Click:Connect(function()
    if CONFIG.MovementMode == "Tween" then
        CONFIG.MovementMode = "Teleport"
        UI.ModeBtn.Text = "Hareket: Teleport"
    else
        CONFIG.MovementMode = "Tween"
        UI.ModeBtn.Text = "Hareket: Tween (Akıcı)"
    end
end))

table.insert(State.Connections, UI.AddZoneBtn.MouseButton1Click:Connect(function()
    local _, rootPart = State.Shared.GetCharParts()
    if rootPart then
        local zoneName = "ÖzelBölge #" .. tostring(#State.CustomZones + 1)
        local zoneKey = (State.AI and State.AI.Engine and State.AI.Engine.MakeZoneKey)
            and State.AI.Engine.MakeZoneKey(zoneName, rootPart.Position)
            or nil
        table.insert(State.CustomZones, {
            Key = zoneKey,
            Name = zoneName,
            Position = rootPart.Position,
            IsCustom = true,
            Density = 1,
        })
        table.insert(State.PatrolZones, 1, {
            Key = zoneKey,
            Name = zoneName,
            Position = rootPart.Position,
            IsCustom = true,
            Density = 1,
        })
        if State.AI then
            State.AI.ZoneGraphVersion = (State.AI.ZoneGraphVersion or 0) + 1
        end
        updateUIZone(string.format("%s eklendi (Toplam: %d)", zoneName, #State.PatrolZones))
        updateUIStatus("Bulunduğunuz konum devriye rotasına eklendi!")
    end
end))

table.insert(State.Connections, UI.LearnBtn.MouseButton1Click:Connect(function()
    pcall(learnNearbyEvidences)
end))

table.insert(State.Connections, UI.RebuildZonesBtn.MouseButton1Click:Connect(function()
    if not BoatMemory.ManualLocked then
        BoatMemory.BoatModel = nil
        BoatMemory.RefPart = nil
        BoatMemory.DepositPrompt = nil
        BoatMemory.DepositPart = nil
        BoatMemory.DepositTouchPart = nil
        BoatMemory.DepositCFrame = nil
        BoatMemory.RelativeOffset = nil
        BoatMemory.Verified = false
        updateUIBoat("Taranıyor...")
    end
    table.clear(State.TempBlacklist)
    table.clear(State.CollectedCache)
    State.CurrentZoneIndex = 1
    pcall(buildPatrolZones)
    task.spawn(function()
        State.BoatEngine.ScanBoat(true)
    end)
    if BoatMemory.ManualLocked then
        updateUIStatus("Odalar tarandı (Kayıtlı tekne noktası korundu).")
    else
        updateUIStatus("Oda listesi ve tekne hafızası yenilendi!")
    end
end))

table.insert(State.Connections, UI.CooldownBtn.MouseButton1Click:Connect(function()
    local ok, err = pcall(function()
        State.CooldownEngine.Start()
    end)
    if not ok then
        warn("[CooldownBtn] Hata:", err)
        State.CooldownEngine.Stop("Buton hatası: " .. tostring(err))
    end
end))

table.insert(State.Connections, UI.SaveElevatorBtn.MouseButton1Click:Connect(function()
    pcall(function()
        State.CooldownEngine.SaveCurrentElevatorPoint()
    end)
end))

table.insert(State.Connections, UI.ToggleBtn.MouseButton1Click:Connect(function()
    if State.CooldownRefreshing and State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end

    genv.AutoDetective = not genv.AutoDetective
    if genv.AutoDetective then
        UI.ToggleBtn.Text = "DURDUR"
        UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
        updateUIStatus("Çalışıyor...")
        if #State.PatrolZones == 0 then
            pcall(buildPatrolZones)
        end

        if not State.LoopRunning then
            State.LoopRunning = true
            task.spawn(function()
                while genv.AutoDetective do
                    local stepOk, stepErr = pcall(function()
                        if typeof(syncBackpackGuiCounter) == "function" then
                            pcall(syncBackpackGuiCounter)
                        end

                        if State.CurrentCollected >= CONFIG.TargetEvidenceCount then
                            local deposited = State.BoatEngine.DepositAtBoat(true)
                            task.wait(deposited and 0.8 or 2.2)
                        else
                            local activeList = scanForActiveEvidences(nil, nil)
                            if #activeList > 0 then
                                local targetEv = activeList[1]
                                updateUIStatus("Kanıt alınıyor: " .. targetEv.Object.Name)
                                moveToCFrame(targetEv.CFrame)
                                task.wait(0.15)

                                local collected = false
                                for try = 1, CONFIG.RetryInteractCount do
                                    if not genv.AutoDetective then break end
                                    if triggerAndVerifyEvidence(targetEv) then
                                        collected = true
                                        break
                                    end
                                    task.wait(0.15)
                                end

                                State.IsMovingOrInteracting = false

                                if collected then
                                    State.CollectedCache[targetEv.Object] = true
                                    updateUICounter(State.CurrentCollected + 1)
                                else
                                    State.TempBlacklist[targetEv.Object] = os.clock() + 15
                                end
                                task.wait(0.2)
                            else
                                if #State.PatrolZones == 0 then
                                    buildPatrolZones()
                                end

                                if #State.PatrolZones > 0 then
                                    if State.CurrentZoneIndex > #State.PatrolZones then
                                        State.CurrentZoneIndex = 1
                                    end
                                    local zone = State.PatrolZones[State.CurrentZoneIndex]
                                    updateUIZone(string.format("[%d/%d] %s", State.CurrentZoneIndex, #State.PatrolZones, zone.Name))
                                    State.CurrentZoneIndex = State.CurrentZoneIndex + 1

                                    updateUIStatus("Oda taranıyor: " .. zone.Name)
                                    moveToCFrame(CFrame.new(zone.Position))
                                    State.IsMovingOrInteracting = false
                                    task.wait(0.45)

                                    local roomEvidences = scanForActiveEvidences(zone.Position, CONFIG.ZoneScanRadius)
                                    if #roomEvidences > 0 then
                                        updateUIStatus("Odada kanıt bulundu: " .. roomEvidences[1].Object.Name)
                                    end
                                else
                                    State.IsMovingOrInteracting = false
                                    updateUIStatus("Kanıt ve oda bekleniyor...")
                                    task.wait(0.6)
                                end
                            end
                        end
                    end)

                    if not stepOk then
                        warn("[AutoDetective Loop] Hata:", stepErr)
                        State.IsMovingOrInteracting = false
                        updateUIStatus("Döngü hatası atlandı: " .. tostring(stepErr))
                        task.wait(0.8)
                    end

                    task.wait(0.15)
                end

                State.LoopRunning = false
                State.IsMovingOrInteracting = false
                pcall(restoreCharacterCollision)
                if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
                if UI.ToggleBtn and UI.ToggleBtn.Parent then
                    UI.ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
                    UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
                end
                updateUIStatus("Durduruldu.")
            end)
        end
    else
        State.IsMovingOrInteracting = false
        pcall(restoreCharacterCollision)
        if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
        UI.ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
        UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
        updateUIStatus("Durduruldu.")
    end
end))

genv.DetectiveCleanup = function()
    genv.AutoDetective = false
    State.BoatWatcherActive = false
    if State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end
    State.IsMovingOrInteracting = false
    pcall(restoreCharacterCollision)
    if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
    for _, conn in ipairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.Connections)
    if ScreenGui and ScreenGui.Parent then
        ScreenGui:Destroy()
    end
end

task.spawn(buildPatrolZones)
