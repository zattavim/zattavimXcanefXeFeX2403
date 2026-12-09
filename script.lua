-- ==========================================
-- 0. BAŞLATMA, SERVİSLER VE GÜVENLİ TEMİZLİK (V6)
-- ==========================================
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local genv = (typeof(getgenv) == "function" and getgenv()) or _G

-- Önceki oturumdan kalan tüm motor, bağlantı ve arayüzü temizle
if typeof(genv.DetectiveCleanup) == "function" then
    pcall(genv.DetectiveCleanup)
end

local prevState = (type(genv.State) == "table" and genv.State)
    or (type(State) == "table" and State)
    or nil

-- DetectiveCleanup çalışmadıysa veya yarım kaldıysa eski oturum kaynaklarını zorla durdur
if type(prevState) == "table" then
    prevState.SessionToken = (tonumber(prevState.SessionToken) or 0) + 1
    prevState.BoatWatcherActive = false
    prevState.LoopRunning = false
    prevState.CooldownRefreshing = false
    prevState.IsMovingOrInteracting = false

    if prevState.ActiveTween then
        pcall(function() prevState.ActiveTween:Cancel() end)
        prevState.ActiveTween = nil
    end

    local function disconnectList(tbl)
        if type(tbl) ~= "table" then return end
        for k, conn in pairs(tbl) do
            pcall(function() conn:Disconnect() end)
            tbl[k] = nil
        end
    end

    disconnectList(prevState.Connections)
    disconnectList(prevState.CharConns)
    disconnectList(prevState.CooldownTempConns)

    if type(prevState.AI) == "table" then
        if prevState.AI.WatcherConn then
            pcall(function() prevState.AI.WatcherConn:Disconnect() end)
            prevState.AI.WatcherConn = nil
        end
        if prevState.AI.WatcherRemoveConn then
            pcall(function() prevState.AI.WatcherRemoveConn:Disconnect() end)
            prevState.AI.WatcherRemoveConn = nil
        end
    end

    local curThread = coroutine.running()
    if prevState.PatrolThread and prevState.PatrolThread ~= curThread then
        pcall(task.cancel, prevState.PatrolThread)
    end
    prevState.PatrolThread = nil

    if prevState.CooldownThread and prevState.CooldownThread ~= curThread then
        pcall(task.cancel, prevState.CooldownThread)
    end
    prevState.CooldownThread = nil
end

if genv.SGX_ActiveScreenGui and genv.SGX_ActiveScreenGui.Parent then
    pcall(function() genv.SGX_ActiveScreenGui:Destroy() end)
    genv.SGX_ActiveScreenGui = nil
end

local function getService(serviceName, optional)
    local ok, service = pcall(game.GetService, game, serviceName)
    if ok and service then
        return service
    end
    local okFind, found = pcall(game.FindService, game, serviceName)
    if okFind and found then
        return found
    end
    if optional then
        return nil
    end
    return game:GetService(serviceName)
end

local Players = getService("Players", false)
local Workspace = getService("Workspace", false)
local TweenService = getService("TweenService", false)
local RunService = getService("RunService", false)
local UserInputService = getService("UserInputService", false)
local VirtualUser = getService("VirtualUser", true)
local HttpService = getService("HttpService", false)
local ReplicatedStorage = getService("ReplicatedStorage", false)
local CoreGui = getService("CoreGui", true)

local LocalPlayer = Players and Players.LocalPlayer or nil
while Players and not LocalPlayer do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    LocalPlayer = Players.LocalPlayer
end

local function makeWeakKeyTable()
    return setmetatable({}, { __mode = "k" })
end

-- ==========================================
-- AYARLAR, FİLTRELER VE BÖLGE TANIMLARI
-- ==========================================
genv.AutoDetective = false

CONFIG = {
    -- Hedef ve hareket ayarları
    TargetEvidenceCount = 8,
    MovementMode = "Tween", -- "Tween" | "Teleport"
    TweenSpeed = 75,
    ZoneScanRadius = 95,
    MaxUnknownPropSize = 6.5,
    RetryInteractCount = 3,
    NoclipOnMove = true,
    OffsetDistance = Vector3.new(0, 1.2, 1.2),

    -- Kanıt algılama anahtar kelimeleri
    EvidenceNames = {
        "evidence", "clue", "kanit", "kanıt", "document", "dossier",
        "notebook", "file", "briefcase", "binder", "casefile", "secret",
        "files", "documents", "redfolder", "bluefolder", "intel", "recorder",
        "tape", "usb", "flashdrive", "harddrive", "phone", "laptop", "diary",
        "keycard", "accesscard", "blueprint", "ledger", "letter", "note",
        "report", "vial", "sample", "syringe", "badge", "idcard", "paper",
        "folder", "photo", "photograph", "cassette", "disk", "microfilm",
    },
    EvidencePromptKeywords = {
        "evidence", "clue", "kanıt", "kanit", "document", "file", "dossier",
        "collect evidence", "pick up evidence", "take evidence", "investigate",
        "kanıtı al", "kanıt topla", "incele",
    },

    -- Etkileşim ve dekor kara listeleri
    PromptBlacklist = {
        "door", "kapı", "sit", "otur", "bed", "sleep", "uyu", "locker", "dolap",
        "hide", "saklan", "shop", "market", "buy", "satın", "equip", "armor",
        "armour", "vest", "helmet", "mask", "uniform", "suit", "guard", "boat",
        "tekne", "escape", "deliver", "submit", "deposit", "deposite", "revive",
        "carry", "taşı", "vote", "elevator", "lift", "cook", "pişir", "fry",
        "boil", "chop", "cut", "serve", "eat", "ye", "drink", "iç", "wash",
        "yıka", "burn", "yak", "incinerate", "bury", "göm", "drive",
        "passenger", "seat", "steer", "pilot", "lobby", "facility",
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
        "chair", "sandalye", "trash", "garbage", "çöp",
    },

    -- Bölgesel devriye oda anahtar kelimeleri
    RoomZoneKeywords = {
        "guard", "kitchen", "cafeteria", "dining", "cctv", "camera", "security",
        "coffinroom", "coffin_room", "coffin room", "morgue", "incinerator",
        "crematorium", "armor", "armory", "armoury", "weapon", "lobby",
        "mainhall", "waiting", "toilet", "bathroom", "restroom", "wc",
        "washroom", "island", "beach", "dock", "shore", "cliff", "cave",
        "office", "frontman", "vip", "control", "server", "storage", "supply",
        "janitor", "utility", "medical", "infirmary", "bunk", "dorm", "dorms",
        "hallway", "corridor", "evidencespawn", "cluespawn", "itemspawn",
    },

    -- Genel parça isimleri (AI isim öğrenmesinde yoksayılır)
    GenericObjectNames = {
        ["part"] = true, ["meshpart"] = true, ["mesh"] = true, ["model"] = true,
        ["union"] = true, ["unionoperation"] = true, ["handle"] = true,
        ["attachment"] = true, ["hitbox"] = true, ["interact"] = true,
        ["prompt"] = true, ["basepart"] = true, ["main"] = true, ["root"] = true,
        ["primary"] = true, ["prop"] = true, ["object"] = true, ["item"] = true,
        ["trigger"] = true,
    },

    -- Tekne ve teslimat filtreleri
    BoatNames = {
        "boat", "escapeboat", "detectiveboat", "policeboat", "patrolboat",
        "rescueboat", "coastguard", "tekne", "ship", "gemi", "vessel",
        "yacht", "cruiser", "raft", "skiff", "dinghy", "ferry",
        "deliverzone", "dropoff",
    },
    DepositKeywords = {
        "deposit evidence", "deposite evidence", "deposit", "deposite",
        "deliver", "submit", "drop evidence", "place evidence", "put evidence",
        "store evidence", "turn in", "dropoff", "teslim", "bırak",
    },
    BoatBlockedKeywords = {
        "passenger", "driver", "drive", "steer", "pilot", "sit", "otur",
        "seat", "vehicleseat", "door", "kapı", "open door", "close door",
    },
}
genv.CONFIG = CONFIG

-- ==========================================
-- MERKEZİ DURUM (STATE) VE TEKNE HAFIZASI
-- ==========================================
local prevSessionToken = math.max(
    (type(prevState) == "table" and tonumber(prevState.SessionToken)) or 0,
    (type(State) == "table" and tonumber(State.SessionToken)) or 0
)
local prevPatrolToken = (type(prevState) == "table" and tonumber(prevState.PatrolToken)) or 0
local prevCooldownToken = (type(prevState) == "table" and tonumber(prevState.CooldownToken)) or 0

State = {
    SessionToken = prevSessionToken,
    Connections = {},
    CharConns = {},
    CooldownTempConns = {},
    PatrolZones = {},
    CustomZones = {},

    -- Kanıt öğrenme ve doğrulama önbellekleri
    LearnedEvidenceNames = {},
    LearnedMeshIds = {},
    LearnedPromptTexts = {},
    ForceWhitelistObjects = makeWeakKeyTable(),
    TempBlacklist = makeWeakKeyTable(),
    CollectedCache = makeWeakKeyTable(),
    CountedEvidenceObjects = makeWeakKeyTable(),

    -- Sayaç ve devriye durumu
    CurrentCollected = 0,
    VerifiedCollected = 0,
    CurrentZoneIndex = 1,
    LoopRunning = false,
    PatrolToken = prevPatrolToken,
    PatrolThread = nil,
    IsMovingOrInteracting = false,
    WasNoclipping = false,
    ActiveTween = nil,

    -- Cooldown durumu
    CooldownRefreshing = false,
    CooldownToken = prevCooldownToken,
    CooldownThread = nil,
    CooldownMemory = {
        DormsDoorCF = nil,
        DormsEntryDir = nil,
        ElevatorPanelOffset = nil,
        LearnedStages = {},
    },

    -- Alt motor konteynerleri (1–10. bölümler doldurur)
    Shared = {},
    BoatEngine = {},
    EvidenceCounter = {},
    PatrolEngine = {},
    CooldownEngine = {},
    BoatWatcherActive = true,

    -- Detective AI çekirdek durumu
    AI = {
        Engine = {},
        TotalVisits = 0,
        ZoneStats = {},
        ZoneNeighbors = {},
        ZoneGraphVersion = 0,
        BuiltGraphVersion = -1,
        FeatureConfidence = { Mesh = {}, Name = {}, Prompt = {}, Visual = {} },
        FeatureTimestamps = { Mesh = {}, Name = {}, Prompt = {}, Visual = {} },
        LiveAlerts = makeWeakKeyTable(),
        InteractiveRegistry = makeWeakKeyTable(),
        FailCounts = makeWeakKeyTable(),
        RegistryPrimed = false,
        IsBuildingZones = false,
        LastGlobalDecay = os.time(),
        SessionStartTime = os.time(),
        MatchProfile = "Auto",
        SaveDirty = false,
        SaveScheduled = false,
        LastSaveTime = 0,
        StorageAdapter = nil,
        TriggerStats = {
            FireSuccess = 1,
            FireFail = 0,
            HoldSuccess = 1,
            HoldFail = 0,
        },
    },
}
genv.State = State

BoatMemory = {
    BoatModel = nil,
    RefPart = nil,
    DepositPrompt = nil,
    DepositPart = nil,
    DepositTouchPart = nil,
    DepositCFrame = nil,
    RelativeOffset = nil,
    SpawnPart = nil,
    SpawnRelativeOffset = nil,
    CapturedSpawnCF = nil,
    CapturedSpawnOffset = nil,
    LearnedSternOffset = nil,
    Verified = false,
    VerifiedAt = 0,
    ManualLocked = false,
    LastDetectSource = nil,
}
genv.BoatMemory = BoatMemory

-- ==========================================
-- 1. SERVİSLER, OTURUM TEMİZLİĞİ, CONFIG VE GÜVENLİ UI BAĞLAMI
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

local DEFAULT_CONFIG = {
    TargetEvidenceCount = 5,
    MovementMode = "Tween",
    TweenSpeed = 48,
    NoclipOnMove = true,
    OffsetDistance = Vector3.new(0, 2, 0),
    RetryInteractCount = 3,
    ZoneScanRadius = 65,
    MaxUnknownPropSize = 12,
    RoomZoneKeywords = {
        "room", "dorm", "dorms", "hall", "hallway", "corridor", "kitchen", "office",
        "med", "medical", "infirmary", "clinic", "bath", "bathroom", "storage",
        "lab", "laboratory", "control", "security", "lobby", "cafe", "cafeteria",
        "dining", "bedroom", "cell", "guard", "locker", "stairs", "vip", "arena",
        "dock", "pier", "cabin", "garage", "basement", "attic", "ward", "library",
        "oda", "koridor", "mutfak", "yatakhane", "depo", "ofis", "revir",
    },
    BoatNames = {
        "boat", "ship", "yacht", "raft", "ferry", "vessel", "jetski",
        "dinghy", "detectiveboat", "coastguard", "tekne", "gemi", "bot",
    },
    PromptBlacklist = {
        "sit", "drive", "steer", "pilot", "seat", "sleep", "lie", "open door",
        "close door", "lock", "unlock", "lobby", "facility", "elevator", "lift",
        "deposit", "deliver", "turn in", "dropoff", "stash", "submit",
        "shop", "buy", "sell", "upgrade", "teleport", "leave", "exit", "respawn",
        "otur", "sür", "kapı", "asansör", "teslim",
    },
    NonEvidencePropBlacklist = {
        "door", "kapı", "chair", "sandalye", "bench", "bed", "yatak", "sofa",
        "couch", "seat", "vehicleseat", "elevator", "lift", "stairs", "ladder",
        "vending", "trash", "bin", "sink", "toilet", "shower", "lamp", "light",
        "switch", "vent", "gate", "fence", "wall", "floor", "ceiling", "window",
        "coffin", "tabut", "stove", "ocak", "fridge", "table", "desk",
    },
    EvidenceNames = {
        "evidence", "clue", "file", "folder", "document", "doc", "paper", "note",
        "letter", "dossier", "report", "photo", "picture", "camera", "phone",
        "usb", "drive", "tape", "cassette", "disk", "keycard", "card", "badge",
        "id", "wallet", "knife", "weapon", "blood", "fingerprint", "print",
        "sample", "vial", "syringe", "pill", "mask", "diary", "journal", "book",
        "log", "clipboard", "blueprint", "map", "record", "intel", "secret",
        "kanıt", "kanit", "ipucu", "belge", "dosya", "not", "fotoğraf", "bıçak",
    },
    EvidencePromptKeywords = {
        "collect", "take", "pick up", "pickup", "grab", "gather", "claim",
        "inspect", "investigate", "examine", "analyze", "search", "evidence",
        "clue", "intel", "document", "file", "topla", "al", "incele", "kanıt", "kanit", "ipucu",
    },
    GenericObjectNames = {
        part = true, meshpart = true, unionoperation = true, model = true,
        handle = true, main = true, base = true, root = true, primary = true,
        hitbox = true, interact = true, prompt = true, attachment = true,
        prop = true, object = true, item = true, mesh = true, trigger = true,
    },
}

CONFIG = (type(CONFIG) == "table" and CONFIG) or (type(genv.CONFIG) == "table" and genv.CONFIG) or {}
genv.CONFIG = CONFIG

for k, defaultVal in pairs(DEFAULT_CONFIG) do
    local current = CONFIG[k]
    if current == nil then
        if type(defaultVal) == "table" then
            local copy = {}
            for dk, dv in pairs(defaultVal) do
                copy[dk] = dv
            end
            CONFIG[k] = copy
        else
            CONFIG[k] = defaultVal
        end
    elseif type(defaultVal) == "table" and type(current) == "table" and next(current) == nil then
        for dk, dv in pairs(defaultVal) do
            current[dk] = dv
        end
    end
end

State = (type(State) == "table" and State) or (type(genv.State) == "table" and genv.State) or {}
genv.State = State

BoatMemory = (type(BoatMemory) == "table" and BoatMemory) or (type(genv.BoatMemory) == "table" and genv.BoatMemory) or {}
genv.BoatMemory = BoatMemory

-- Yeniden çalıştırmada önceki oturumun döngülerini, tween'lerini ve bağlantılarını temizle
State.SessionToken = (State.SessionToken or 0) + 1
local CURRENT_SESSION_TOKEN = State.SessionToken

if State.ActiveTween then
    pcall(function() State.ActiveTween:Cancel() end)
    State.ActiveTween = nil
end

if type(State.Connections) == "table" then
    for k, conn in pairs(State.Connections) do
        pcall(function() conn:Disconnect() end)
        State.Connections[k] = nil
    end
end

if type(State.AI) == "table" then
    if State.AI.WatcherConn then
        pcall(function() State.AI.WatcherConn:Disconnect() end)
        State.AI.WatcherConn = nil
    end
    if State.AI.WatcherRemoveConn then
        pcall(function() State.AI.WatcherRemoveConn:Disconnect() end)
        State.AI.WatcherRemoveConn = nil
    end
end

local currentThread = coroutine.running()
if State.PatrolThread and State.PatrolThread ~= currentThread then
    pcall(task.cancel, State.PatrolThread)
end
State.PatrolThread = nil

if State.CooldownThread and State.CooldownThread ~= currentThread then
    pcall(task.cancel, State.CooldownThread)
end
State.CooldownThread = nil

local function ensureWeakKeyTable(tbl)
    if type(tbl) ~= "table" then
        tbl = {}
    end
    if not getmetatable(tbl) then
        setmetatable(tbl, { __mode = "k" })
    end
    return tbl
end

State.Connections = {}
State.PatrolZones = State.PatrolZones or {}
State.CustomZones = State.CustomZones or {}
State.LearnedEvidenceNames = State.LearnedEvidenceNames or {}
State.LearnedMeshIds = State.LearnedMeshIds or {}
State.LearnedPromptTexts = State.LearnedPromptTexts or {}
State.ForceWhitelistObjects = ensureWeakKeyTable(State.ForceWhitelistObjects)
State.TempBlacklist = ensureWeakKeyTable(State.TempBlacklist)
State.CollectedCache = ensureWeakKeyTable(State.CollectedCache)
State.CountedEvidenceObjects = ensureWeakKeyTable(State.CountedEvidenceObjects)
State.CurrentCollected = State.CurrentCollected or 0
State.VerifiedCollected = State.VerifiedCollected or 0
State.CurrentZoneIndex = State.CurrentZoneIndex or 1
State.LoopRunning = false
State.PatrolToken = (State.PatrolToken or 0) + 1
State.PatrolThread = nil
State.IsMovingOrInteracting = false
State.WasNoclipping = false
State.ActiveTween = nil

State.CooldownRefreshing = false
State.CooldownToken = (State.CooldownToken or 0) + 1
State.CooldownThread = nil
State.CooldownMemory = State.CooldownMemory or {}
State.CooldownMemory.LearnedStages = State.CooldownMemory.LearnedStages or {}
State.CooldownEngine = State.CooldownEngine or {}
State.PatrolEngine = State.PatrolEngine or {}
State.BoatEngine = State.BoatEngine or {}
State.EvidenceCounter = State.EvidenceCounter or {}
State.Shared = State.Shared or {}
State.BoatWatcherActive = true

State.AI = type(State.AI) == "table" and State.AI or {}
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
State.AI.RegistryPrimed = false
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
    VerifyMaxWait = 0.65,
    VerifyPollStep = 0.03,
    PrimaryTriggerWait = 0.22,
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
    CounterValueObj = nil,
    ActiveMoveToken = 0,
}

local MAP_CONTAINER_KEYWORDS = {
    "map", "building", "level", "rooms", "interior", "exterior",
    "facility", "island", "floor", "wall", "room", "dorm", "dorms",
}

local PICKUP_ACTION_KEYWORDS = {
    "collect", "take", "pick up", "pickup", "grab", "search", "inspect",
    "investigate", "examine", "gather", "claim", "evidence", "clue",
    "topla", "al", "incele", "kanıt", "kanit", "ipucu",
}

-- Güvenli UI köprüleri (UI bu bloktan önce veya sonra yüklense de asla nil hatası vermez)
local function safeUpdateUIStatus(msg)
    if typeof(updateUIStatus) == "function" then
        pcall(updateUIStatus, msg)
    end
end

local function safeUpdateUIBoat(msg)
    if typeof(updateUIBoat) == "function" then
        pcall(updateUIBoat, msg)
    end
end

local function safeUpdateUICounter(val)
    local num = math.max(0, math.floor(tonumber(val) or 0))
    State.CurrentCollected = num
    if typeof(updateUICounter) == "function" then
        pcall(updateUICounter, num)
    end
end

local function safeUpdateUIZone(msg)
    if typeof(updateUIZone) == "function" then
        pcall(updateUIZone, msg)
    end
end

local function safeUpdateAITelemetry()
    if typeof(updateAITelemetry) == "function" then
        pcall(updateAITelemetry)
    end
end

local function safeUpdateFloatingIndicator()
    if typeof(updateFloatingIndicator) == "function" then
        pcall(updateFloatingIndicator)
    end
end

-- Tekne motoruna doğrudan bağlı güvenli sarmalayıcılar
local function safeIsDepositPrompt(prompt, strict)
    if State.BoatEngine and typeof(State.BoatEngine.IsDepositPrompt) == "function" then
        local ok, res = pcall(State.BoatEngine.IsDepositPrompt, prompt, strict)
        if ok then return res == true end
    end
    return false
end

local function safeScanAndMemorizeBoatDeposit(forceMapScan)
    if State.BoatEngine and typeof(State.BoatEngine.ScanBoat) == "function" then
        local ok, res = pcall(State.BoatEngine.ScanBoat, forceMapScan == true)
        if ok then return res end
    end
    return false
end

local function safeVerifyBoat(forceRescan)
    if State.BoatEngine and typeof(State.BoatEngine.VerifyBoat) == "function" then
        local ok, valid, info = pcall(State.BoatEngine.VerifyBoat, forceRescan)
        if ok then return valid == true, info end
    end
    return false, "BoatEngine hazır değil"
end

local function safeGoToBoat(checkAliveFn)
    if State.BoatEngine and typeof(State.BoatEngine.GoToBoat) == "function" then
        local ok, arrived, cf = pcall(State.BoatEngine.GoToBoat, checkAliveFn)
        if ok then return arrived == true, cf end
    end
    return false, nil
end

local function safeDepositEvidenceAtBoat(fromAutoLoop)
    if State.BoatEngine and typeof(State.BoatEngine.DepositAtBoat) == "function" then
        local ok, res, extra = pcall(State.BoatEngine.DepositAtBoat, fromAutoLoop == true)
        if not ok then
            warn("[DepositBoat] Hata:", res)
            return false, res
        end
        return res == true, extra
    end
    return false, "BoatEngine.DepositAtBoat tanımlı değil"
end

local function safeSealManualBoatDepositPoint()
    if State.BoatEngine and typeof(State.BoatEngine.SealManualPoint) == "function" then
        local ok, res = pcall(State.BoatEngine.SealManualPoint)
        if not ok then
            warn("[SaveBoat] Hata:", res)
            return false
        end
        return res == true
    end
    return false
end

-- ==========================================
-- 2. KARAKTER, ÇARPIŞMA, YARDIMCILAR VE BİRLEŞİK HAREKET MOTORU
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
    if not character then
        table.clear(RuntimeCache.SavedCollision)
        return
    end

    if next(RuntimeCache.SavedCollision) ~= nil then
        for part, origCanCollide in pairs(RuntimeCache.SavedCollision) do
            if part and part.Parent and part:IsDescendantOf(character) then
                pcall(function()
                    part.CanCollide = origCanCollide
                end)
            end
        end
        table.clear(RuntimeCache.SavedCollision)
    else
        for _, part in ipairs(RuntimeCache.CharParts) do
            if part and part.Parent and part:IsDescendantOf(character) then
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

local function disconnectCharListeners()
    if type(State.CharConns) == "table" then
        for i = #State.CharConns, 1, -1 do
            pcall(function() State.CharConns[i]:Disconnect() end)
            State.CharConns[i] = nil
        end
    end
    for i = #RuntimeCache.CharConns, 1, -1 do
        pcall(function() RuntimeCache.CharConns[i]:Disconnect() end)
        RuntimeCache.CharConns[i] = nil
    end
end

local function bindCharacterListeners(character)
    disconnectCharListeners()
    State.CharConns = {}

    rebuildCharacterPartsCache(character)
    if not character then return end

    local addedConn = character.DescendantAdded:Connect(function(desc)
        if desc:IsA("BasePart") and not table.find(RuntimeCache.CharParts, desc) then
            table.insert(RuntimeCache.CharParts, desc)
        end
    end)

    local removingConn = character.DescendantRemoving:Connect(function(desc)
        if desc:IsA("BasePart") then
            RuntimeCache.SavedCollision[desc] = nil
            local idx = table.find(RuntimeCache.CharParts, desc)
            if idx then
                table.remove(RuntimeCache.CharParts, idx)
            end
        end
    end)

    table.insert(RuntimeCache.CharConns, addedConn)
    table.insert(RuntimeCache.CharConns, removingConn)
    table.insert(State.CharConns, addedConn)
    table.insert(State.CharConns, removingConn)
end

local function getCharacterParts()
    local lp = LocalPlayer or Players.LocalPlayer
    local character = lp and lp.Character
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

local function unseatCharacter(humanoid, rootPart)
    if humanoid and (humanoid.Sit or humanoid.SeatPart) then
        pcall(function()
            humanoid.Sit = false
            humanoid.Jump = true
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
        task.wait(0.18)
        if rootPart and rootPart.Parent then
            pcall(function()
                rootPart.CFrame = rootPart.CFrame + Vector3.new(0, 2.2, 0)
            end)
        end
        task.wait(0.08)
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

local function isGenericObjectName(name)
    if not name or name == "" then return true end
    local lower = string.lower(tostring(name))
    local generic = CONFIG.GenericObjectNames
    if type(generic) ~= "table" then return false end
    if generic[lower] == true then return true end
    for _, v in ipairs(generic) do
        if type(v) == "string" and string.lower(v) == lower then
            return true
        end
    end
    return false
end

local function getSafeLookCFrame(fromPos, targetPos)
    if not targetPos then return CFrame.new(fromPos) end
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
    if ok and size and (size.X > 14 or size.Y > 14 or size.Z > 14) then
        return true
    end
    return false
end

local function isReasonableEvidenceSize(obj)
    if not obj or obj == Workspace then return false end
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
    if not parent or parent == Workspace then return nil, nil end
    if parent:IsA("Attachment") and parent.Parent then
        parent = parent.Parent
        if parent == Workspace then return nil, nil end
    end
    local parentModel = parent:FindFirstAncestorOfClass("Model")
    if parentModel and not isRoomOrMapContainer(parentModel) then
        -- Küçük/orta ölçekli kanıt modeli ise modeli root yap; büyük masa/oda ise doğrudan parçayı tut
        if isReasonableEvidenceSize(parentModel) then
            return parentModel, parent
        end
    end
    return parent, parent
end

local function getTargetCFrame(instance)
    if not instance or not instance.Parent or instance == Workspace then return nil end

    if instance:IsA("BasePart") then
        return instance.CFrame
    elseif instance:IsA("Attachment") then
        return instance.WorldCFrame
    elseif instance:IsA("ProximityPrompt") or instance:IsA("ClickDetector") or instance:IsA("TouchTransmitter") then
        return getTargetCFrame(instance.Parent)
    elseif instance:IsA("Model") then
        if instance.PrimaryPart then
            return instance.PrimaryPart.CFrame
        end
        local ok, pivot = pcall(function() return instance:GetPivot() end)
        if ok and pivot and pivot.Position.Magnitude > 0.01 then
            return pivot
        end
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
                local childCF = getTargetCFrame(child)
                if childCF then
                    sum += childCF.Position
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
    end
    return nil
end

local function getWalkableFloorPosition(rawPos, fallbackObj)
    if not rawPos then return nil end
    local character = LocalPlayer and LocalPlayer.Character
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = character and { character } or {}
    rp.IgnoreWater = true
    pcall(function() rp.RespectCanCollide = true end)

    -- Önce mevcut noktanın biraz üstünden aşağı zemin ara
    local hit = Workspace:Raycast(rawPos + Vector3.new(0, 6, 0), Vector3.new(0, -28, 0), rp)
    if hit and hit.Position then
        return Vector3.new(rawPos.X, hit.Position.Y + 3.0, rawPos.Z)
    end

    -- Eğer nesne büyük bir oda modeliyse taban yüksekliğini kullan
    if fallbackObj and fallbackObj:IsA("Model") and fallbackObj ~= Workspace then
        local ok, cf, size = pcall(function() return fallbackObj:GetBoundingBox() end)
        if ok and cf and size then
            local floorY = cf.Position.Y - (size.Y * 0.5) + 3.0
            return Vector3.new(cf.Position.X, floorY, cf.Position.Z)
        end
    end

    return rawPos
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

    if rootObj:IsA("MeshPart") or rootObj:IsA("SpecialMesh") then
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
    if not rootObj then return false end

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

local function getNearbyPartsSafe(centerPos, radius)
    local character = LocalPlayer and LocalPlayer.Character
    local overlapParams = OverlapParams.new()
    overlapParams.FilterType = Enum.RaycastFilterType.Exclude
    overlapParams.FilterDescendantsInstances = character and { character } or {}

    local ok, parts = pcall(function()
        return Workspace:GetPartBoundsInRadius(centerPos, radius, overlapParams)
    end)
    return (ok and parts) and parts or {}
end

-- Tek birleşik, takılma korumalı ve Noclip senkronlu hareket motoru
local function moveToCFrame(targetCF, customOffset, checkAliveFn)
    if not targetCF then return false end
    if checkAliveFn and not checkAliveFn() then return false end

    local _, rootPart, humanoid = getCharacterParts()
    if not rootPart or not humanoid then return false end

    unseatCharacter(humanoid, rootPart)
    if checkAliveFn and not checkAliveFn() then return false end
    if not rootPart.Parent or not humanoid.Parent or humanoid.Health <= 0 then return false end

    requestStreamAt(targetCF.Position)

    if State.ActiveTween then
        pcall(function() State.ActiveTween:Cancel() end)
        State.ActiveTween = nil
    end

    RuntimeCache.ActiveMoveToken += 1
    local myToken = RuntimeCache.ActiveMoveToken
    State.IsMovingOrInteracting = true

    local activeTween = nil
    local activeConn = nil

    local function releaseMoveState()
        if activeConn then
            pcall(function() activeConn:Disconnect() end)
            activeConn = nil
        end
        if activeTween then
            if State.ActiveTween == activeTween then
                State.ActiveTween = nil
            end
            pcall(function() activeTween:Cancel() end)
            pcall(function() activeTween:Destroy() end)
            activeTween = nil
        end
        if RuntimeCache.ActiveMoveToken == myToken then
            if rootPart and rootPart.Parent then
                pcall(function()
                    rootPart.AssemblyLinearVelocity = Vector3.zero
                    rootPart.AssemblyAngularVelocity = Vector3.zero
                end)
            end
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
            rootPart.AssemblyLinearVelocity = Vector3.zero
            return rootPart.Parent ~= nil
                and humanoid.Parent ~= nil
                and humanoid.Health > 0
                and ((not checkAliveFn) or checkAliveFn())
        end

        if CONFIG.MovementMode == "Teleport" then
            rootPart.CFrame = goalCF
            rootPart.AssemblyLinearVelocity = Vector3.zero
            task.wait(0.12)
            return rootPart.Parent ~= nil
                and humanoid.Parent ~= nil
                and humanoid.Health > 0
                and (rootPart.Position - goalPos).Magnitude < 8
                and ((not checkAliveFn) or checkAliveFn())
        end

        local speed = math.max(tonumber(CONFIG.TweenSpeed) or tonumber(CONFIG.MoveSpeed) or 48, 15)
        local duration = math.clamp(dist / speed, 0.14, 9.0)
        local tween = TweenService:Create(
            rootPart,
            TweenInfo.new(duration, Enum.EasingStyle.Linear),
            { CFrame = goalCF }
        )
        activeTween = tween
        State.ActiveTween = tween
        tween:Play()

        local completed = false
        activeConn = tween.Completed:Connect(function()
            completed = true
        end)

        local startTime = os.clock()
        local lastProgressPos = rootPart.Position
        local lastProgressTime = startTime
        local aborted = false

        while not completed and (os.clock() - startTime) < (duration + 1.5) do
            if State.ActiveTween ~= tween
                or RuntimeCache.ActiveMoveToken ~= myToken
                or (checkAliveFn and not checkAliveFn())
                or not rootPart.Parent
                or not humanoid.Parent
                or humanoid.Health <= 0 then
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

        if activeConn then
            pcall(function() activeConn:Disconnect() end)
            activeConn = nil
        end
        if activeTween then
            if State.ActiveTween == activeTween then
                State.ActiveTween = nil
            end
            pcall(function() activeTween:Cancel() end)
            pcall(function() activeTween:Destroy() end)
            activeTween = nil
        end

        if aborted or not rootPart.Parent or not humanoid.Parent or humanoid.Health <= 0 then
            return false
        end

        local remaining = (rootPart.Position - goalPos).Magnitude
        if remaining > 4.5 and remaining < 20 then
            rootPart.CFrame = goalCF
            rootPart.AssemblyLinearVelocity = Vector3.zero
            task.wait(0.08)
        end

        return rootPart.Parent ~= nil
            and humanoid.Parent ~= nil
            and humanoid.Health > 0
            and (rootPart.Position - goalPos).Magnitude < 9
    end)

    releaseMoveState()
    return okMove and arrived == true
end

-- State.Shared tüm alt motorlar için ortak ve çakışmasız köprü
State.Shared.GetCharParts = getCharacterParts
State.Shared.IsPlayerDescendant = isPlayerCharacterDescendant
State.Shared.GetTargetCFrame = function(inst) return getTargetCFrame(inst) end
State.Shared.UnseatIfNeeded = function()
    local _, rp, hum = getCharacterParts()
    unseatCharacter(hum, rp)
end
State.Shared.MoveTo = moveToCFrame

-- Karakter ve Noclip Dinleyicileri
disconnectCharListeners()
LocalPlayer = LocalPlayer or Players.LocalPlayer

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
        RuntimeCache.CounterValueObj = nil

        bindCharacterListeners(newChar)

        if DetectiveAI and typeof(DetectiveAI.ResetRoundMemory) == "function" then
            pcall(DetectiveAI.ResetRoundMemory, true)
        end
    end))
end

table.insert(State.Connections, RunService.Stepped:Connect(function()
    local character = LocalPlayer and LocalPlayer.Character
    if State.IsMovingOrInteracting and CONFIG.NoclipOnMove and character then
        State.WasNoclipping = true

        local root = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
        if root then
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end

        if #RuntimeCache.CharParts == 0 then
            rebuildCharacterPartsCache(character)
        end

        for i = #RuntimeCache.CharParts, 1, -1 do
            local part = RuntimeCache.CharParts[i]
            if part and part.Parent and part:IsDescendantOf(character) then
                if part.CanCollide then
                    if RuntimeCache.SavedCollision[part] == nil then
                        RuntimeCache.SavedCollision[part] = true
                    end
                    part.CanCollide = false
                end
            else
                if part ~= nil then
                    RuntimeCache.SavedCollision[part] = nil
                end
                table.remove(RuntimeCache.CharParts, i)
            end
        end
    elseif State.WasNoclipping then
        State.WasNoclipping = false
        restoreCharacterCollision()
    end
end))

-- ==========================================
-- 3. DOĞRULANMIŞ KANIT SAYMA ARACI (HUD + STAT + VERİFİYE SAYACI)
-- ==========================================
do
    local EVIDENCE_HUD_KEYWORDS = {
        "evidence", "clue", "kanıt", "kanit", "ipucu", "bag", "backpack",
        "detective", "collect", "collected", "case", "dossier", "intel", "topla",
    }
    local REJECT_HUD_KEYWORDS = {
        "health", "hp", "stamina", "energy", "ammo", "clip", "mag", "player",
        "alive", "survivor", "time", "timer", "round", "wave", "level", "xp",
        "exp", "fps", "ping", "money", "cash", "coin", "won", "robux", "guard",
    }

    local function getLabelText(lbl)
        local ok, content = pcall(function()
            return lbl.ContentText
        end)
        if ok and type(content) == "string" and content ~= "" then
            return content
        end
        return lbl.Text or ""
    end

    local function isGuiActuallyVisible(inst)
        local cur = inst
        while cur do
            if cur:IsA("LayerCollector") then
                if not cur.Enabled then return false end
            elseif cur:IsA("GuiObject") then
                if not cur.Visible then return false end
            elseif cur:IsA("PlayerGui") then
                return cur.Parent ~= nil
            end
            cur = cur.Parent
        end
        return false
    end

    local function getGuiContextString(lbl)
        local parts = { lbl.Name or "", getLabelText(lbl) }
        local cur = lbl.Parent
        local depth = 0
        while cur and depth < 4 and not cur:IsA("PlayerGui") do
            table.insert(parts, cur.Name or "")
            cur = cur.Parent
            depth += 1
        end
        return string.lower(table.concat(parts, " "))
    end

    local function scoreAndParseCounterLabel(lbl)
        if not lbl or not lbl.Parent or not isGuiActuallyVisible(lbl) then
            return nil, nil, -1
        end
        local txt = getLabelText(lbl)
        if not txt or txt == "" or #txt > 48 then
            return nil, nil, -1
        end

        local curStr, maxStr = string.match(txt, "(%d+)%s*/%s*(%d+)")
        if not curStr or not maxStr then
            return nil, nil, -1
        end

        local cur = tonumber(curStr)
        local max = tonumber(maxStr)
        if not cur or not max or max < 1 or max > 30 or cur > max + 2 then
            return nil, nil, -1
        end

        local ctx = getGuiContextString(lbl)
        if matchesKeyword(ctx, REJECT_HUD_KEYWORDS) and not matchesKeyword(ctx, EVIDENCE_HUD_KEYWORDS) then
            return nil, nil, -1
        end

        local target = tonumber(CONFIG.TargetEvidenceCount) or 5
        local hasEvWord = matchesKeyword(ctx, EVIDENCE_HUD_KEYWORDS)

        if not hasEvWord and max ~= target then
            return nil, nil, -1
        end

        local score = 10
        if hasEvWord then score += 50 end
        if max == target then score += 25 end
        if lbl.TextTransparency < 0.8 then score += 5 end

        return cur, max, score
    end

    local function readPlayerStatCounter()
        local lp = LocalPlayer or Players.LocalPlayer
        if not lp then return nil end

        -- 1) Önbellekteki IntValue/NumberValue
        if RuntimeCache.CounterValueObj and RuntimeCache.CounterValueObj:IsDescendantOf(lp) then
            local v = tonumber(RuntimeCache.CounterValueObj.Value)
            if v and math.abs(v) < math.huge then
                return math.max(0, math.floor(v))
            end
        end
        RuntimeCache.CounterValueObj = nil

        -- 2) Player Attribute kontrolü
        local okAttrs, attrs = pcall(function() return lp:GetAttributes() end)
        if okAttrs and type(attrs) == "table" then
            for k, v in pairs(attrs) do
                if type(v) == "number" and math.abs(v) < math.huge
                    and matchesKeyword(k, EVIDENCE_HUD_KEYWORDS)
                    and not matchesKeyword(k, REJECT_HUD_KEYWORDS) then
                    return math.max(0, math.floor(v))
                end
            end
        end

        -- 3) Player altındaki IntValue / NumberValue nesneleri (leaderstats vb.)
        for _, desc in ipairs(lp:GetDescendants()) do
            if desc:IsA("IntValue") or desc:IsA("NumberValue") then
                if matchesKeyword(desc.Name, EVIDENCE_HUD_KEYWORDS)
                    and not matchesKeyword(desc.Name, REJECT_HUD_KEYWORDS) then
                    local v = tonumber(desc.Value)
                    if v and math.abs(v) < math.huge then
                        RuntimeCache.CounterValueObj = desc
                        return math.max(0, math.floor(v))
                    end
                end
            end
        end

        return nil
    end

    local function applyDetectedHudTarget(source, detectedMax)
        if source == "HUD" and detectedMax and detectedMax >= 1 and detectedMax <= 20 then
            -- Oyun HUD'ı farklı hedef gösteriyorsa (ör. 5 yerine 8) otomatik hizala
            if detectedMax ~= CONFIG.TargetEvidenceCount then
                CONFIG.TargetEvidenceCount = detectedMax
            end
        end
    end

    function State.EvidenceCounter.GetGuiCount()
        if RuntimeCache.CounterLabel then
            local cCur, cMax, cScore = scoreAndParseCounterLabel(RuntimeCache.CounterLabel)
            if cCur ~= nil and cScore > 0 then
                return cCur, cMax, "HUD"
            end
            RuntimeCache.CounterLabel = nil
        end

        local lp = LocalPlayer or Players.LocalPlayer
        local pGui = lp and lp:FindFirstChildOfClass("PlayerGui")
        if pGui then
            local bestLbl, bestCur, bestMax, bestScore = nil, nil, nil, -1
            for _, desc in ipairs(pGui:GetDescendants()) do
                if desc:IsA("TextLabel") or desc:IsA("TextButton") then
                    local cur, max, score = scoreAndParseCounterLabel(desc)
                    if cur ~= nil and score > bestScore then
                        bestScore = score
                        bestLbl = desc
                        bestCur = cur
                        bestMax = max
                    end
                end
            end
            if bestLbl then
                RuntimeCache.CounterLabel = bestLbl
                return bestCur, bestMax, "HUD"
            end
        end

        local statVal = readPlayerStatCounter()
        if statVal ~= nil then
            return statVal, tonumber(CONFIG.TargetEvidenceCount) or 5, "Stat"
        end

        return nil, nil, nil
    end

    function State.EvidenceCounter.Sync()
        local realCount, detectedMax, source = State.EvidenceCounter.GetGuiCount()
        if realCount ~= nil then
            applyDetectedHudTarget(source, detectedMax)
            State.VerifiedCollected = realCount
            safeUpdateUICounter(realCount)
            return realCount, detectedMax or CONFIG.TargetEvidenceCount, source
        end

        safeUpdateUICounter(State.VerifiedCollected or State.CurrentCollected or 0)
        return State.CurrentCollected, CONFIG.TargetEvidenceCount, "Internal"
    end

    function State.EvidenceCounter.RegisterVerified(rootObj, _reason)
        if rootObj and State.CountedEvidenceObjects[rootObj] then
            return State.EvidenceCounter.Sync()
        end
        if rootObj then
            State.CountedEvidenceObjects[rootObj] = true
        end

        local realCount, detectedMax, source = State.EvidenceCounter.GetGuiCount()
        if realCount ~= nil then
            applyDetectedHudTarget(source, detectedMax)
            State.VerifiedCollected = realCount
            safeUpdateUICounter(realCount)
            return realCount, detectedMax or CONFIG.TargetEvidenceCount, source
        end

        State.VerifiedCollected = (State.VerifiedCollected or 0) + 1
        safeUpdateUICounter(State.VerifiedCollected)
        return State.VerifiedCollected, CONFIG.TargetEvidenceCount, "VerifiedInternal"
    end

    function State.EvidenceCounter.Reset()
        table.clear(State.CountedEvidenceObjects)
        State.VerifiedCollected = 0
        safeUpdateUICounter(0)
    end
end

local function getBackpackGuiCount()
    local cur = State.EvidenceCounter.GetGuiCount()
    return cur
end

local function syncBackpackGuiCounter()
    return State.EvidenceCounter.Sync()
end

-- ==========================================
-- 4. TEKNE DOĞRULAMA, SPAWN POINT HEDEFLEME VE TESLİMAT MOTORU (V8)
-- ==========================================
do
    local BOAT_KEYWORDS = {
        "boat", "escapeboat", "detectiveboat", "policeboat", "patrolboat",
        "rescueboat", "coastguard", "ship", "yacht", "raft", "ferry",
        "vessel", "jetski", "dinghy", "tekne", "gemi",
    }
    local NON_BOAT_STRUCTURE_KEYWORDS = {
        "dock", "pier", "house", "building", "room", "lobby", "facility",
        "map", "island", "port", "harbor", "iskele", "liman",
    }
    local EXACT_DEPOSIT_KEYWORDS = {
        "deposit evidence", "deposite evidence",
    }
    local STRICT_DEPOSIT_KEYWORDS = {
        "deposit evidence", "deposite evidence", "deposit", "deposite",
        "deliver evidence", "drop evidence", "place evidence", "put evidence",
        "store evidence", "turn in", "dropoff", "teslim",
    }
    local SPAWN_PART_KEYWORDS = {
        "spawn", "respawn", "deposit", "dropoff", "deliver", "evidence",
    }
    local REJECT_DEPOSIT_KEYWORDS = {
        "boat drive", "boat passenger", "drive", "driver", "passenger",
        "sit", "seat", "vehicleseat", "steer", "pilot", "ride", "board",
        "enter", "exit", "leave", "horn", "light", "anchor", "otur", "sür",
        "open door", "close door", "lobby", "facility",
    }
    local WORD_BOUNDARY_KEYWORDS = {
        sit = true, ride = true, exit = true, enter = true, light = true,
        board = true, horn = true, otur = true, ["sür"] = true,
    }

    local isDepositing = false
    local lastMapScanAt = 0
    local watcherSessionToken = State.SessionToken

    local function hasKeyword(str, list, useWordBoundaryForShort)
        if not str or str == "" or type(list) ~= "table" then return false end
        local low = string.lower(tostring(str))
        local lowLen = #low
        for _, kw in ipairs(list) do
            if type(kw) == "string" and #kw > 0 then
                local lkw = string.lower(kw)
                local needsBoundary = useWordBoundaryForShort
                    and (WORD_BOUNDARY_KEYWORDS[lkw] or (utf8.len(lkw) or #lkw) <= 3)
                if needsBoundary then
                    local searchPos = 1
                    while searchPos <= lowLen do
                        local s, e = string.find(low, lkw, searchPos, true)
                        if not s then break end
                        local prevByte = s > 1 and string.byte(low, s - 1) or nil
                        local nextByte = e < lowLen and string.byte(low, e + 1) or nil
                        if not isWordByte(prevByte) and not isWordByte(nextByte) then
                            return true
                        end
                        searchPos = e + 1
                    end
                else
                    if string.find(low, lkw, 1, true) then
                        return true
                    end
                end
            end
        end
        return false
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

    local function promptText(inst)
        if not inst then return "" end
        if inst:IsA("ProximityPrompt") then
            return string.lower((inst.ActionText or "") .. " " .. (inst.ObjectText or "") .. " " .. (inst.Name or ""))
        end
        return string.lower(inst.Name or "")
    end

    local function resolvePromptAnchorPart(inst)
        local p = inst and inst.Parent
        if not p then return nil end
        if p:IsA("Attachment") then
            p = p.Parent
        end
        return (p and p:IsA("BasePart")) and p or nil
    end

    local function isInsideSeat(inst)
        local cur = inst
        local depth = 0
        while cur and cur ~= Workspace and depth < 6 do
            depth += 1
            if cur:IsA("Seat") or cur:IsA("VehicleSeat") then
                return true
            end
            local lowName = string.lower(cur.Name or "")
            if string.find(lowName, "seat", 1, true)
                or string.find(lowName, "driver", 1, true)
                or string.find(lowName, "passenger", 1, true) then
                return true
            end
            cur = cur.Parent
        end
        return false
    end

    local function isBlockedBoatPrompt(inst)
        if not inst or not inst.Parent then return true end
        if isInsideSeat(inst) then return true end

        local txt = promptText(inst)
        local pName = inst.Parent and string.lower(inst.Parent.Name) or ""
        local combined = txt .. " " .. pName

        if hasKeyword(combined, REJECT_DEPOSIT_KEYWORDS, true) then
            return true
        end
        if type(CONFIG.BoatBlockedKeywords) == "table" and matchesKeyword(combined, CONFIG.BoatBlockedKeywords) then
            return true
        end
        return false
    end

    local function isOversizedOrMapModel(model)
        if not model or model == Workspace or not model:IsA("Model") then return true end
        local lowName = string.lower(model.Name)
        if lowName ~= "boat" then
            if matchesKeyword(lowName, MAP_CONTAINER_KEYWORDS)
                or hasKeyword(lowName, NON_BOAT_STRUCTURE_KEYWORDS, false) then
                return true
            end
        end
        local ok, size = pcall(function() return model:GetExtentsSize() end)
        if ok and size and (size.X > 180 or size.Y > 180 or size.Z > 180) then
            return true
        end
        return false
    end

    local function findBoatModelFromPart(part, allowGenericFallback)
        if not part or not part.Parent then return nil end
        local cur = part
        local bestNamedBoat = nil
        local bestSeatBoat = nil
        local firstGeneric = nil
        local depth = 0

        while cur and cur ~= Workspace and depth < 10 do
            depth += 1
            if cur:IsA("Model") and not Players:GetPlayerFromCharacter(cur) then
                local lowName = string.lower(cur.Name)
                if lowName == "boat" then
                    return cur
                end

                local isMapOrStruct = isOversizedOrMapModel(cur)
                if not isMapOrStruct then
                    local nameMatches = hasKeyword(lowName, BOAT_KEYWORDS, false)
                        or matchesKeyword(lowName, CONFIG.BoatNames)
                    local isSeatSubmodel = string.find(lowName, "seat", 1, true) ~= nil

                    if nameMatches and not isSeatSubmodel then
                        if not bestNamedBoat then
                            bestNamedBoat = cur
                        end
                    elseif not bestSeatBoat and cur:FindFirstChildWhichIsA("VehicleSeat", true) then
                        bestSeatBoat = cur
                    elseif allowGenericFallback and not firstGeneric and not isSeatSubmodel then
                        firstGeneric = cur
                    end
                end
            end
            cur = cur.Parent
        end

        return bestNamedBoat or bestSeatBoat or (allowGenericFallback and firstGeneric or nil)
    end

    local function isInstanceOnKnownBoat(inst)
        if not inst or not inst.Parent then return false end
        if BoatMemory.BoatModel and BoatMemory.BoatModel.Parent and inst:IsDescendantOf(BoatMemory.BoatModel) then
            return true
        end
        local m = findBoatModelFromPart(inst, false)
        return m ~= nil
    end

    -- Yalnızca gerçek "Deposit Evidence" / teslimat etkileşimlerini onaylar (Drive/Passenger ASLA geçmez)
    local function isStrictDepositEvidencePrompt(inst, requireEnabled)
        if not inst or not inst.Parent then return false, 0 end
        if not (inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector")) then return false, 0 end
        if requireEnabled then
            if inst:IsA("ProximityPrompt") and not inst.Enabled then return false, 0 end
            if inst:IsA("ClickDetector") and inst.MaxActivationDistance <= 0 then return false, 0 end
        end
        if isBlockedBoatPrompt(inst) then return false, 0 end

        local txt = promptText(inst)
        local pName = inst.Parent and string.lower(inst.Parent.Name) or ""
        local combined = txt .. " " .. pName

        if hasKeyword(combined, EXACT_DEPOSIT_KEYWORDS, false) then
            return true, 200
        end
        if hasKeyword(combined, STRICT_DEPOSIT_KEYWORDS, false) then
            return true, 120
        end
        if type(CONFIG.DepositKeywords) == "table" and matchesKeyword(combined, CONFIG.DepositKeywords) then
            return true, 110
        end
        return false, 0
    end

    function State.BoatEngine.IsDepositPrompt(prompt, strict)
        if not prompt or not prompt.Parent then return false end
        if not (prompt:IsA("ProximityPrompt") or prompt:IsA("ClickDetector")) then return false end
        if not strict and isBlockedBoatPrompt(prompt) and isInstanceOnKnownBoat(prompt) then
            return true
        end
        local okDeposit = isStrictDepositEvidencePrompt(prompt, false)
        return okDeposit == true
    end

    local function pickBoatReferencePart(model, fallbackPart)
        if model and model.Parent then
            local vs = model:FindFirstChildWhichIsA("VehicleSeat", true)
            if vs then return vs end
            if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
                return model.PrimaryPart
            end
            if fallbackPart and fallbackPart:IsA("BasePart") and fallbackPart:IsDescendantOf(model) then
                return fallbackPart
            end
            return model:FindFirstChildWhichIsA("BasePart", true)
        end
        return (fallbackPart and fallbackPart:IsA("BasePart")) and fallbackPart or nil
    end

    -- Bir SpawnLocation / BasePart'ın tam üst duruş noktasını yatay sapmasız hesaplar
    local function getStandingCFrameOnPad(padPart, boatModel)
        if not padPart or not padPart:IsDescendantOf(Workspace) then return nil end
        local topWorldPos = (padPart.CFrame * CFrame.new(0, (padPart.Size.Y * 0.5) + 3.0, 0)).Position
        if boatModel and boatModel:IsDescendantOf(Workspace) then
            local refCF = getTargetCFrame(boatModel)
            if refCF then
                return getSafeLookCFrame(topWorldPos, refCF.Position)
            end
        end
        return CFrame.new(topWorldPos)
    end

    local function isSpawnPartValidForBoat(part, boatModel, boatPos)
        if not part or not part:IsA("BasePart") or not part:IsDescendantOf(Workspace) then
            return false
        end
        if isInsideSeat(part) then
            return false
        end
        if boatModel and boatModel:IsDescendantOf(Workspace) and part:IsDescendantOf(boatModel) then
            return true
        end
        if boatPos then
            return (part.Position - boatPos).Magnitude <= 65
        end
        return true
    end

    -- Teknedeki veya tekneye bağlı tam Spawn Point'i tespit eder
    local function findBoatSpawnPart(boatModel)
        local boatCF = boatModel and boatModel:IsDescendantOf(Workspace) and getTargetCFrame(boatModel) or nil
        local boatPos = boatCF and boatCF.Position or nil

        -- 1) Mevcut SpawnPart hâlâ yaşıyor ve tekneyle uyumluysa direkt kullan
        if BoatMemory.SpawnPart then
            if isSpawnPartValidForBoat(BoatMemory.SpawnPart, boatModel, boatPos) then
                return BoatMemory.SpawnPart
            else
                BoatMemory.SpawnPart = nil
            end
        end

        local bestPart = nil
        local bestScore = -1
        local bestDist = math.huge

        local function evaluateSpawnCandidate(part, baseScore)
            if not isSpawnPartValidForBoat(part, boatModel, boatPos) then return end

            local score = baseScore
            local dist = boatPos and (part.Position - boatPos).Magnitude or 0

            if boatModel and part:IsDescendantOf(boatModel) then
                score += 120
            elseif boatPos then
                if dist <= 35 then
                    score += 75
                elseif dist <= 65 then
                    score += 35
                end
            end

            if part:IsA("SpawnLocation") then
                score += 60
                if LocalPlayer and not part.Neutral and LocalPlayer.TeamColor == part.TeamColor then
                    score += 50
                end
            end

            local lowName = string.lower(part.Name)
            if string.find(lowName, "boat", 1, true) or string.find(lowName, "detective", 1, true) then
                score += 45
            end
            if hasKeyword(lowName, SPAWN_PART_KEYWORDS, false) then
                score += 25
            end

            if score > bestScore or (score == bestScore and dist < bestDist) then
                bestScore = score
                bestDist = dist
                bestPart = part
            end
        end

        -- A) Oyuncuya doğrudan atanmış RespawnLocation (tekne yakını/içi doğrulanarak)
        local respawnLoc = LocalPlayer and LocalPlayer.RespawnLocation
        if respawnLoc and respawnLoc:IsA("BasePart") and respawnLoc:IsDescendantOf(Workspace) then
            evaluateSpawnCandidate(respawnLoc, 220)
        end

        -- B) Boat modelinin içindeki SpawnLocation veya spawn/deposit parçaları
        if boatModel and boatModel:IsDescendantOf(Workspace) then
            for _, desc in ipairs(boatModel:GetDescendants()) do
                if desc:IsA("SpawnLocation") then
                    evaluateSpawnCandidate(desc, 200)
                elseif desc:IsA("BasePart") and not isInsideSeat(desc) then
                    local lowName = string.lower(desc.Name)
                    if hasKeyword(lowName, SPAWN_PART_KEYWORDS, false) then
                        evaluateSpawnCandidate(desc, 130)
                    end
                end
            end
        end

        -- C) Tekneye yakın çevredeki (40 stud) bağımsız SpawnLocation parçaları
        if boatPos then
            for _, part in ipairs(getNearbyPartsSafe(boatPos, 40)) do
                if part and part.Parent and part:IsA("SpawnLocation") then
                    evaluateSpawnCandidate(part, 150)
                end
            end
        end

        -- D) Harita genelindeki tekne/dedektif isimli veya tekneye yakın SpawnLocation nesneleri
        if not bestPart then
            for _, desc in ipairs(Workspace:GetDescendants()) do
                if desc:IsA("SpawnLocation") then
                    local dist = boatPos and (desc.Position - boatPos).Magnitude or math.huge
                    local teamMatch = LocalPlayer and (not desc.Neutral) and (LocalPlayer.TeamColor == desc.TeamColor)
                    local nameMatch = hasKeyword(desc.Name, BOAT_KEYWORDS, false) or string.find(string.lower(desc.Name), "detective", 1, true)
                    if (boatPos and dist <= 55) or (not boatPos and (nameMatch or teamMatch)) then
                        evaluateSpawnCandidate(desc, 120)
                    end
                end
            end
        end

        if bestPart then
            BoatMemory.SpawnPart = bestPart
            local ref = (BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace))
                and BoatMemory.RefPart
                or pickBoatReferencePart(boatModel, nil)
            if ref and ref:IsDescendantOf(Workspace) then
                local standCF = getStandingCFrameOnPad(bestPart, boatModel)
                if standCF then
                    BoatMemory.SpawnRelativeOffset = ref.CFrame:ToObjectSpace(standCF)
                end
            end
        end

        return bestPart
    end

    -- Karakterin teknede/yakınında doğduğu veya düştükten sonra respawn olduğu tam konumu yakalar
    local function captureSpawnPositionIfOnBoat(character)
        if not character or State.SessionToken ~= watcherSessionToken then return end
        local rootPart = character:WaitForChild("HumanoidRootPart", 3)
        if not rootPart or not rootPart.Parent or State.SessionToken ~= watcherSessionToken then return end
        task.wait(0.2)
        if not rootPart.Parent or State.SessionToken ~= watcherSessionToken then return end
        if LocalPlayer and LocalPlayer.Character ~= character then return end

        local spawnCF = rootPart.CFrame
        local boatModel = (BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace))
            and BoatMemory.BoatModel
            or nil

        -- Ayak altı veya yakın çevre ile tekneyi doğrula
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { character }
        rp.IgnoreWater = true
        pcall(function() rp.RespectCanCollide = true end)

        local hit = Workspace:Raycast(spawnCF.Position + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), rp)
        local hitModel = hit and hit.Instance and findBoatModelFromPart(hit.Instance, false) or nil
        local isOnBoat = false

        if hitModel then
            boatModel = hitModel
            isOnBoat = true
        elseif boatModel then
            local bcf = getTargetCFrame(boatModel)
            if bcf and (bcf.Position - spawnCF.Position).Magnitude <= 42 then
                isOnBoat = true
            end
        end

        if isOnBoat then
            BoatMemory.CapturedSpawnCF = spawnCF
            if boatModel and boatModel:IsDescendantOf(Workspace) then
                BoatMemory.BoatModel = boatModel
                local existingRef = BoatMemory.RefPart
                local ref = (existingRef and existingRef:IsDescendantOf(Workspace) and existingRef:IsDescendantOf(boatModel))
                    and existingRef
                    or pickBoatReferencePart(boatModel, hit and hit.Instance or nil)
                if ref and ref:IsDescendantOf(Workspace) then
                    BoatMemory.RefPart = ref
                    BoatMemory.DepositPart = ref
                    BoatMemory.CapturedSpawnOffset = ref.CFrame:ToObjectSpace(spawnCF)
                end
            end
            safeUpdateUIBoat("Boat (Spawn Yakalandı)")
        end
    end

    if LocalPlayer then
        table.insert(State.Connections, LocalPlayer.CharacterAdded:Connect(function(newChar)
            task.spawn(captureSpawnPositionIfOnBoat, newChar)
        end))
        if LocalPlayer.Character then
            task.spawn(captureSpawnPositionIfOnBoat, LocalPlayer.Character)
        end
    end

    -- Öncelikli teslimat noktalarını üretir: Manuel Kilit -> Spawn Point -> Yakalanan Respawn -> Öğrenilen -> Touch -> İç Kıç
    local function getBoatDepositTargetCandidates(model, refPart)
        local candidates = {}
        local boatCF = model and model:IsDescendantOf(Workspace) and getTargetCFrame(model) or nil
        local boatPos = boatCF and boatCF.Position or (refPart and refPart:IsDescendantOf(Workspace) and refPart.Position or nil)

        local function pushUnique(cf, label)
            if not cf then return end
            for _, existing in ipairs(candidates) do
                if (existing.CF.Position - cf.Position).Magnitude < 1.2 then
                    return
                end
            end
            table.insert(candidates, { CF = cf, Label = label })
        end

        -- 1) Kullanıcının manuel kilitlediği konum (en yüksek öncelik)
        if BoatMemory.ManualLocked then
            if refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.RelativeOffset then
                pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.RelativeOffset), "ManuelKilit")
            elseif BoatMemory.DepositCFrame then
                pushUnique(BoatMemory.DepositCFrame, "ManuelKonum")
            end
        end

        -- 2) Teknedeki / tekneye bağlı tam SpawnLocation noktası
        local spawnPart = findBoatSpawnPart(model)
        if spawnPart and spawnPart:IsDescendantOf(Workspace) then
            pushUnique(getStandingCFrameOnPad(spawnPart, model), "SpawnPoint")
        elseif refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.SpawnRelativeOffset then
            pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.SpawnRelativeOffset), "SpawnOfset")
        end

        -- 3) Haritadan düşünce/başlarken teknede doğulan yakalanmış tam konum
        if refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.CapturedSpawnOffset then
            pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.CapturedSpawnOffset), "RespawnOfset")
        elseif BoatMemory.CapturedSpawnCF then
            if (not boatPos) or (BoatMemory.CapturedSpawnCF.Position - boatPos).Magnitude <= 70 then
                pushUnique(BoatMemory.CapturedSpawnCF, "RespawnKonum")
            end
        end

        -- 4) Daha önce "Deposit Evidence"ın çıktığı öğrenilmiş ofset
        if refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.LearnedSternOffset then
            pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.LearnedSternOffset), "ÖğrenilenKıç")
        end

        -- 5) Tekne üzerinde doğrulanmış dokunmalı teslimat parçası varsa
        if BoatMemory.DepositTouchPart and BoatMemory.DepositTouchPart:IsDescendantOf(Workspace) then
            pushUnique(getStandingCFrameOnPad(BoatMemory.DepositTouchPart, model), "TouchTeslim")
        end

        -- 6) Yedek: Güverte sınırları İÇİNDE kalan, taşmayan geri çekilmiş arka kıç noktaları
        if model and model:IsDescendantOf(Workspace) then
            local okBB, bbCF, bbSize = pcall(function() return model:GetBoundingBox() end)
            local vs = model:FindFirstChildWhichIsA("VehicleSeat", true)

            if okBB and bbCF and bbSize then
                local fwdSource = vs and vs.CFrame.LookVector
                    or (model.PrimaryPart and model.PrimaryPart.CFrame.LookVector)
                    or bbCF.LookVector
                local fwd = flatDir(fwdSource)

                local halfLen = math.abs(bbCF.RightVector:Dot(fwd)) * (bbSize.X * 0.5)
                    + math.abs(bbCF.UpVector:Dot(fwd)) * (bbSize.Y * 0.5)
                    + math.abs(bbCF.LookVector:Dot(fwd)) * (bbSize.Z * 0.5)

                local deckY = vs and (vs.Position.Y + 1.8)
                    or (refPart and (refPart.Position.Y + 2.0))
                    or (bbCF.Position.Y + math.min(bbSize.Y * 0.18, 2.2))

                local centerFlat = Vector3.new(bbCF.Position.X, deckY, bbCF.Position.Z)
                local rearDir = -fwd

                -- Taşmayı önlemek için motor/korkuluk payını düşüp güverte içine oturur
                local dSafe1 = math.max(halfLen - 5.2, 1.5)
                local dSafe2 = math.max(halfLen - 3.6, 2.0)
                local dSafe3 = math.max(halfLen - 2.2, 2.4)

                pushUnique(getSafeLookCFrame(centerFlat + (rearDir * dSafe1), centerFlat), "Kıçİç1")
                pushUnique(getSafeLookCFrame(centerFlat + (rearDir * dSafe2), centerFlat), "Kıçİç2")
                pushUnique(getSafeLookCFrame(centerFlat + (rearDir * dSafe3), centerFlat), "Kıçİç3")
            end
        end

        if #candidates == 0 then
            if refPart and refPart:IsDescendantOf(Workspace) then
                local rearDir = -flatDir(refPart.CFrame.LookVector)
                pushUnique(CFrame.new(refPart.Position + (rearDir * 5.0) + Vector3.new(0, 2.2, 0)), "RefKıç")
            elseif BoatMemory.DepositCFrame then
                pushUnique(BoatMemory.DepositCFrame, "Hafıza")
            end
        end

        return candidates
    end

    local function scanBoatInteractablesOnModel(model)
        if not model or not model.Parent then return nil, nil end
        local bestPrompt = nil
        local bestScore = -1
        local bestTouch = nil

        for _, desc in ipairs(model:GetDescendants()) do
            if desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
                local isValid, score = isStrictDepositEvidencePrompt(desc, false)
                if isValid and score > bestScore then
                    bestScore = score
                    bestPrompt = desc
                end
            elseif desc:IsA("TouchTransmitter") and desc.Parent and desc.Parent:IsA("BasePart") then
                if not isInsideSeat(desc.Parent) then
                    local pName = string.lower(desc.Parent.Name)
                    if hasKeyword(pName, STRICT_DEPOSIT_KEYWORDS, false) then
                        bestTouch = desc.Parent
                    end
                end
            end
        end

        return bestPrompt, bestTouch
    end

    local function detectBoatUnderPlayer(strictBoatCheck)
        local character, rootPart, humanoid = getCharacterParts()
        if not rootPart then return nil, nil end

        if humanoid and humanoid.SeatPart and humanoid.SeatPart.Parent then
            local seat = humanoid.SeatPart
            local model = findBoatModelFromPart(seat, not strictBoatCheck)
            local isBoatLike = seat:IsA("VehicleSeat") or (model ~= nil)
            if isBoatLike or not strictBoatCheck then
                return model, pickBoatReferencePart(model, seat)
            end
        end

        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.FilterDescendantsInstances = character and { character } or {}
        rayParams.IgnoreWater = true
        pcall(function() rayParams.RespectCanCollide = true end)

        local hit = Workspace:Raycast(rootPart.Position + Vector3.new(0, 1, 0), Vector3.new(0, -16, 0), rayParams)
        if hit and hit.Instance and hit.Instance:IsA("BasePart") and hit.Instance ~= Workspace.Terrain then
            local model = findBoatModelFromPart(hit.Instance, not strictBoatCheck)
            local isBoatLike = (model ~= nil) or hasKeyword(hit.Instance.Name, BOAT_KEYWORDS, false)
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
            if manualLock and standCF then
                BoatMemory.RelativeOffset = ref.CFrame:ToObjectSpace(standCF)
                BoatMemory.DepositCFrame = standCF
            end
        elseif manualLock and standCF then
            BoatMemory.DepositCFrame = standCF
        end

        if model and model.Parent then
            local prompt, touchPart = scanBoatInteractablesOnModel(model)
            if prompt then BoatMemory.DepositPrompt = prompt end
            if touchPart then BoatMemory.DepositTouchPart = touchPart end
            findBoatSpawnPart(model)
        end

        local hasLiveRef = (BoatMemory.SpawnPart and BoatMemory.SpawnPart:IsDescendantOf(Workspace))
            or (BoatMemory.DepositPrompt and BoatMemory.DepositPrompt:IsDescendantOf(Workspace))
            or (BoatMemory.DepositTouchPart and BoatMemory.DepositTouchPart:IsDescendantOf(Workspace))
            or (BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace))
            or (BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace))

        BoatMemory.Verified = (hasLiveRef == true) or (manualLock == true and BoatMemory.DepositCFrame ~= nil)
        BoatMemory.VerifiedAt = os.clock()
        BoatMemory.LastDetectSource = sourceTag or "Otomatik"

        if manualLock then
            BoatMemory.ManualLocked = true
            safeUpdateUIBoat(hasLiveRef and "Doğrulandı (Kilitli)" or "Kayıtlı (Sabit)")
        elseif BoatMemory.SpawnPart and BoatMemory.SpawnPart:IsDescendantOf(Workspace) then
            safeUpdateUIBoat("Boat (Spawn Hazır)")
        elseif BoatMemory.Verified then
            safeUpdateUIBoat("Doğrulandı (" .. tostring(BoatMemory.LastDetectSource) .. ")")
        else
            safeUpdateUIBoat("Doğrulanamadı")
        end
    end

    function State.BoatEngine.GetLiveDepositCFrame()
        local refPart = (BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace))
            and BoatMemory.RefPart
            or ((BoatMemory.DepositPart and BoatMemory.DepositPart:IsDescendantOf(Workspace)) and BoatMemory.DepositPart or nil)

        -- 1) Kullanıcı manuel kilitlediyse her zaman en yüksek öncelik
        if BoatMemory.ManualLocked then
            if refPart and BoatMemory.RelativeOffset then
                local mcf = refPart.CFrame:ToWorldSpace(BoatMemory.RelativeOffset)
                BoatMemory.DepositCFrame = mcf
                return mcf
            elseif BoatMemory.DepositCFrame then
                return BoatMemory.DepositCFrame
            end
        end

        -- 2) Teknedeki / tekneye bağlı Spawn Point
        local spawnPart = findBoatSpawnPart(BoatMemory.BoatModel)
        if spawnPart and spawnPart:IsDescendantOf(Workspace) then
            local scf = getStandingCFrameOnPad(spawnPart, BoatMemory.BoatModel)
            if scf then
                BoatMemory.DepositCFrame = scf
                return scf
            end
        end

        -- 3) Yakalanan respawn konumu / öğrenilen kıç / dokunmalı parça / iç kıç adayları
        local candidates = getBoatDepositTargetCandidates(BoatMemory.BoatModel, refPart)
        if #candidates > 0 then
            BoatMemory.DepositCFrame = candidates[1].CF
            return candidates[1].CF
        end

        return BoatMemory.ManualLocked and BoatMemory.DepositCFrame or nil
    end

    function State.BoatEngine.VerifyBoat(forceRescan)
        if BoatMemory.DepositPrompt and (not BoatMemory.DepositPrompt:IsDescendantOf(Workspace) or isBlockedBoatPrompt(BoatMemory.DepositPrompt)) then
            BoatMemory.DepositPrompt = nil
        end
        if BoatMemory.DepositTouchPart and not BoatMemory.DepositTouchPart:IsDescendantOf(Workspace) then
            BoatMemory.DepositTouchPart = nil
        end
        if BoatMemory.BoatModel and not BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            BoatMemory.BoatModel = nil
        end
        if BoatMemory.RefPart and not BoatMemory.RefPart:IsDescendantOf(Workspace) then
            BoatMemory.RefPart = nil
        end
        if BoatMemory.DepositPart and not BoatMemory.DepositPart:IsDescendantOf(Workspace) then
            BoatMemory.DepositPart = nil
        end
        if BoatMemory.SpawnPart then
            local bcf = BoatMemory.BoatModel and getTargetCFrame(BoatMemory.BoatModel) or nil
            if not isSpawnPartValidForBoat(BoatMemory.SpawnPart, BoatMemory.BoatModel, bcf and bcf.Position or nil) then
                BoatMemory.SpawnPart = nil
            end
        end

        local liveCF = State.BoatEngine.GetLiveDepositCFrame()
        if (not liveCF) or forceRescan then
            State.BoatEngine.ScanBoat(true)
            liveCF = State.BoatEngine.GetLiveDepositCFrame()
        end

        if not liveCF then
            BoatMemory.Verified = false
            safeUpdateUIBoat("Bulunamadı (Bin / Kaydet)")
            return false, { Valid = false, Reason = "Boat veya Spawn Point bulunamadı" }
        end

        if BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            local p, t = scanBoatInteractablesOnModel(BoatMemory.BoatModel)
            if p then BoatMemory.DepositPrompt = p end
            if t then BoatMemory.DepositTouchPart = t end
            findBoatSpawnPart(BoatMemory.BoatModel)
        end

        local _, rootPart = getCharacterParts()
        local dist = rootPart and math.floor((rootPart.Position - liveCF.Position).Magnitude) or -1
        local hasSpawn = (BoatMemory.SpawnPart ~= nil) or (BoatMemory.CapturedSpawnOffset ~= nil) or (BoatMemory.CapturedSpawnCF ~= nil)
        local hasInteract = (BoatMemory.DepositPrompt ~= nil) or (BoatMemory.DepositTouchPart ~= nil)
        local isDynamic = (BoatMemory.RefPart ~= nil) or (BoatMemory.BoatModel ~= nil) or (BoatMemory.SpawnPart ~= nil)

        BoatMemory.Verified = true
        BoatMemory.VerifiedAt = os.clock()

        local tag
        if BoatMemory.ManualLocked then
            tag = "Kıç Kilitli"
        elseif hasSpawn then
            tag = "Boat (Spawn Kilitli)"
        elseif hasInteract then
            tag = "Boat+Deposit"
        else
            tag = "Boat Hazır"
        end

        if dist >= 0 then
            safeUpdateUIBoat(string.format("%s (%dm)", tag, dist))
        else
            safeUpdateUIBoat(tag)
        end

        return true, {
            Valid = true,
            CFrame = liveCF,
            Distance = dist,
            HasSpawn = hasSpawn,
            HasInteract = hasInteract,
            IsDynamic = isDynamic,
            ManualLocked = BoatMemory.ManualLocked == true,
            Source = BoatMemory.LastDetectSource,
        }
    end

    function State.BoatEngine.ScanBoat(forceMapScan)
        local underModel, underRef = detectBoatUnderPlayer(true)
        if underModel or underRef then
            if not BoatMemory.ManualLocked then
                bindBoatMemory(underModel, underRef, nil, false, "Boat")
            elseif underRef and (not BoatMemory.RefPart or not BoatMemory.RefPart:IsDescendantOf(Workspace)) then
                BoatMemory.BoatModel = underModel or BoatMemory.BoatModel
                BoatMemory.RefPart = underRef
                BoatMemory.DepositPart = underRef
                BoatMemory.Verified = true
                findBoatSpawnPart(BoatMemory.BoatModel)
            end
            return true
        end

        if not forceMapScan and State.BoatEngine.GetLiveDepositCFrame() then
            BoatMemory.Verified = true
            return true
        end

        local now = os.clock()
        if not forceMapScan and (now - lastMapScanAt) < 7 then
            return false
        end
        lastMapScanAt = now

        local _, rootPart = getCharacterParts()
        local playerPos = rootPart and rootPart.Position or Vector3.zero
        local descendants = Workspace:GetDescendants()

        local bestModel, bestRef, bestPrompt = nil, nil, nil
        local bestScore = -1
        local bestDist = math.huge

        for i = 1, #descendants do
            if i % 450 == 0 then
                task.wait()
                if State.SessionToken ~= watcherSessionToken then return false end
            end
            local obj = descendants[i]
            if obj and obj.Parent and not isPlayerCharacterDescendant(obj) then
                if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
                    local okDep, depScore = isStrictDepositEvidencePrompt(obj, false)
                    if okDep then
                        local cf = getTargetCFrame(obj)
                        if cf then
                            local dist = (cf.Position - playerPos).Magnitude
                            local onBoat = isInstanceOnKnownBoat(obj)
                            local score = depScore + (onBoat and 35 or 0)
                            if score > bestScore or (score == bestScore and dist < bestDist) then
                                bestScore = score
                                bestDist = dist
                                bestPrompt = obj
                                local anchorPart = resolvePromptAnchorPart(obj)
                                bestModel = findBoatModelFromPart(anchorPart or obj.Parent, false)
                                bestRef = pickBoatReferencePart(bestModel, anchorPart)
                            end
                        end
                    end
                elseif obj:IsA("Model") and not isOversizedOrMapModel(obj) then
                    local lowName = string.lower(obj.Name)
                    local isExactBoat = (lowName == "boat")
                    if isExactBoat or hasKeyword(lowName, BOAT_KEYWORDS, false) or matchesKeyword(lowName, CONFIG.BoatNames) then
                        local ref = pickBoatReferencePart(obj, nil)
                        if ref then
                            local hasSeat = obj:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil
                            local score = (isExactBoat and 140 or 80) + (hasSeat and 35 or 0)
                            local dist = (ref.Position - playerPos).Magnitude
                            if score > bestScore or (score == bestScore and dist < bestDist) then
                                bestScore = score
                                bestDist = dist
                                bestPrompt = nil
                                bestModel = obj
                                bestRef = ref
                            end
                        end
                    end
                elseif obj:IsA("VehicleSeat") then
                    local model = findBoatModelFromPart(obj, false)
                    local isExactBoat = model and string.lower(model.Name) == "boat"
                    local isNamedBoat = (model and (hasKeyword(model.Name, BOAT_KEYWORDS, false) or matchesKeyword(model.Name, CONFIG.BoatNames)))
                        or hasKeyword(obj.Name, BOAT_KEYWORDS, false)
                    local score = isExactBoat and 135 or (isNamedBoat and 100 or 55)
                    local dist = (obj.Position - playerPos).Magnitude
                    if score > bestScore or (score == bestScore and dist < bestDist) then
                        bestScore = score
                        bestDist = dist
                        bestPrompt = nil
                        bestModel = model
                        bestRef = obj
                    end
                end
            end
        end

        if bestPrompt or bestRef or bestModel then
            if bestPrompt then BoatMemory.DepositPrompt = bestPrompt end
            bindBoatMemory(bestModel, bestRef, nil, false, bestModel and bestModel.Name or "Boat")
            return true
        end

        -- Tekne modeli bulunamasa bile tekneye ait RespawnLocation / SpawnLocation varsa yakala
        local fallbackSpawn = findBoatSpawnPart(nil)
        if fallbackSpawn then
            BoatMemory.Verified = true
            safeUpdateUIBoat("Spawn Point Hazır")
            return true
        end

        BoatMemory.Verified = false
        safeUpdateUIBoat("Bulunamadı (Bin / Kaydet)")
        return false
    end

    function State.BoatEngine.SealManualPoint()
        local _, rootPart = getCharacterParts()
        if not rootPart then
            safeUpdateUIStatus("Karakter hazır değil, tekne kaydedilemedi.")
            return false
        end

        local model, refPart = detectBoatUnderPlayer(false)

        if not refPart then
            local parts = getNearbyPartsSafe(rootPart.Position, 30)
            local bestDist = math.huge
            for _, part in ipairs(parts) do
                if part and part.Parent and not isPlayerCharacterDescendant(part) then
                    local m = findBoatModelFromPart(part, false)
                    if part:IsA("VehicleSeat") or m or hasKeyword(part.Name, BOAT_KEYWORDS, false) then
                        local d = (part.Position - rootPart.Position).Magnitude
                        if d < bestDist then
                            bestDist = d
                            model = m
                            refPart = pickBoatReferencePart(model, part)
                        end
                    end
                end
            end
        end

        if BoatMemory.SpawnPart and BoatMemory.SpawnPart:IsDescendantOf(Workspace) then
            if (BoatMemory.SpawnPart.Position - rootPart.Position).Magnitude > 35 then
                BoatMemory.SpawnPart = nil
            end
        end

        bindBoatMemory(model, refPart, rootPart.CFrame, true, "Kıç Kilit")
        BoatMemory.CapturedSpawnCF = rootPart.CFrame
        if refPart and refPart:IsDescendantOf(Workspace) then
            BoatMemory.CapturedSpawnOffset = refPart.CFrame:ToObjectSpace(rootPart.CFrame)
        end

        safeUpdateUIStatus("Tam Deposit/Spawn konumu tekneye dinamik kilitlendi!")
        return true
    end

    local function findActiveDepositEvidencePrompt(searchCenter, radius)
        local bestInst = nil
        local bestScore = -1
        local bestDist = math.huge
        local seen = {}

        local function consider(inst)
            if not inst or seen[inst] or not inst.Parent then return end
            seen[inst] = true
            local okDep, score = isStrictDepositEvidencePrompt(inst, true)
            if not okDep then return end

            local cf = getTargetCFrame(inst)
            if not cf then return end
            local dist = searchCenter and (cf.Position - searchCenter).Magnitude or 0
            if radius and dist > radius then return end

            if score > bestScore or (score == bestScore and dist < bestDist) then
                bestScore = score
                bestDist = dist
                bestInst = inst
            end
        end

        if BoatMemory.DepositPrompt and BoatMemory.DepositPrompt:IsDescendantOf(Workspace) then
            consider(BoatMemory.DepositPrompt)
        end

        if BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            for _, desc in ipairs(BoatMemory.BoatModel:GetDescendants()) do
                if desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
                    consider(desc)
                end
            end
        end

        if searchCenter then
            for _, part in ipairs(getNearbyPartsSafe(searchCenter, radius or 28)) do
                if part and part.Parent and not isPlayerCharacterDescendant(part) then
                    collectPartInteractives(part, function(child)
                        if child:IsA("ProximityPrompt") or child:IsA("ClickDetector") then
                            consider(child)
                        end
                    end)
                end
            end
        end

        return bestInst
    end

    local function waitForDepositEvidenceAtStern(timeoutSec, checkAliveFn)
        local deadline = os.clock() + (timeoutSec or 0.75)
        while os.clock() < deadline do
            if checkAliveFn and not checkAliveFn() then return nil end
            local _, rp = getCharacterParts()
            if not rp then return nil end
            local found = findActiveDepositEvidencePrompt(rp.Position, 26)
            if found then return found end
            task.wait(0.06)
        end
        local _, rp = getCharacterParts()
        return rp and findActiveDepositEvidencePrompt(rp.Position, 26) or nil
    end

    -- Yatay sapmasız (Vector3.zero) tam Spawn/Deposit noktasına iniş
    function State.BoatEngine.GoToBoat(checkAliveFn)
        local valid, info = State.BoatEngine.VerifyBoat(false)
        if not valid then
            safeUpdateUIStatus("Boat & Spawn Point aranıyor...")
            valid, info = State.BoatEngine.VerifyBoat(true)
        end
        if not valid or not info or not info.CFrame then
            safeUpdateUIStatus("Boat bulunamadı! Tekneye binin veya 'Tekne Kaydet'e basın.")
            return false, nil
        end

        local _, rootPart, humanoid = getCharacterParts()
        if not rootPart then
            safeUpdateUIStatus("Karakter hazır değil, tekneye gidilemedi.")
            return false, nil
        end

        unseatCharacter(humanoid, rootPart)
        requestStreamAt(info.CFrame.Position)
        safeUpdateUIStatus(info.HasSpawn and "Tekne Spawn (Deposit) noktasına gidiliyor..." or "Tekne kıç güvertesine gidiliyor...")

        -- Vector3.zero ile CONFIG.OffsetDistance yatay kayması tamamen devre dışı bırakılır
        local arrived = moveToCFrame(info.CFrame, Vector3.zero, checkAliveFn)
        if not arrived then
            return false, nil
        end

        -- Hareket sırasında tekne sürüklendiyse son canlı Spawn konumuna nokta atışı hizala
        local liveAfter = State.BoatEngine.GetLiveDepositCFrame()
        local _, rpAfter = getCharacterParts()
        if liveAfter and rpAfter and (rpAfter.Position - liveAfter.Position).Magnitude > 3.5 then
            if (not checkAliveFn) or checkAliveFn() then
                arrived = moveToCFrame(liveAfter, Vector3.zero, checkAliveFn)
            end
        end

        -- İniş sonrası tekne merkezine doğru hizalan
        local _, rpFinal = getCharacterParts()
        if rpFinal and BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            local bcf = getTargetCFrame(BoatMemory.BoatModel)
            if bcf then
                pcall(function()
                    rpFinal.CFrame = getSafeLookCFrame(rpFinal.Position, bcf.Position)
                    rpFinal.AssemblyLinearVelocity = Vector3.zero
                end)
            end
        end

        State.BoatEngine.VerifyBoat(false)
        return arrived, State.BoatEngine.GetLiveDepositCFrame() or info.CFrame
    end

    local function triggerDepositEvidencePrompt(inst, checkAliveFn)
        if not isStrictDepositEvidencePrompt(inst, true) then
            return false
        end

        local _, rootPart, humanoid = getCharacterParts()
        if not rootPart then return false end
        unseatCharacter(humanoid, rootPart)
        if checkAliveFn and not checkAliveFn() then return false end

        -- Zaten 10 stud menzil içindeysek pozisyonu bozma (dışarı taşmayı engeller)
        local cf = getTargetCFrame(inst)
        if cf and (rootPart.Position - cf.Position).Magnitude > 10 then
            moveToCFrame(cf, Vector3.new(0, 1.0, 0), checkAliveFn)
            task.wait(0.14)
        elseif cf then
            pcall(function()
                rootPart.CFrame = getSafeLookCFrame(rootPart.Position, cf.Position)
            end)
        end

        if checkAliveFn and not checkAliveFn() then return false end
        if not isStrictDepositEvidencePrompt(inst, true) then return false end

        if inst:IsA("ProximityPrompt") then
            local origLOS, origDist
            pcall(function()
                origLOS = inst.RequiresLineOfSight
                origDist = inst.MaxActivationDistance
                inst.RequiresLineOfSight = false
                inst.MaxActivationDistance = math.max(tonumber(origDist) or 10, 20)
            end)

            local fired = false
            local attempted = false
            local c1
            pcall(function()
                c1 = inst.Triggered:Connect(function(plr)
                    if not LocalPlayer or plr == LocalPlayer then fired = true end
                end)
            end)

            if typeof(fireproximityprompt) == "function" then
                attempted = true
                pcall(fireproximityprompt, inst)
                task.wait(0.28)
            end

            if not fired and inst.Parent and inst.Enabled and ((not checkAliveFn) or checkAliveFn()) then
                local hold = tonumber(inst.HoldDuration) or 0
                attempted = true
                pcall(function() inst:InputHoldBegin() end)
                task.wait(math.max(hold + 0.22, 0.25))
                pcall(function() inst:InputHoldEnd() end)
                task.wait(0.22)
            end

            if c1 then
                pcall(function() c1:Disconnect() end)
            end
            pcall(function()
                if inst and inst.Parent then
                    if origLOS ~= nil then inst.RequiresLineOfSight = origLOS end
                    if origDist ~= nil then inst.MaxActivationDistance = origDist end
                end
            end)
            return fired or attempted
        elseif inst:IsA("ClickDetector") then
            if typeof(fireclickdetector) == "function" then
                pcall(fireclickdetector, inst)
                task.wait(0.25)
                return true
            end
        end
        return false
    end

    function State.BoatEngine.DepositAtBoat(fromAutoLoop)
        if isDepositing then return false, "Teslimat zaten sürüyor" end
        isDepositing = true

        local ok, result, reason = pcall(function()
            local checkAlive = function()
                if fromAutoLoop then
                    return genv.AutoDetective == true and State.SessionToken == watcherSessionToken
                end
                return State.SessionToken == watcherSessionToken
            end

            local startCount = tonumber(select(1, syncBackpackGuiCounter())) or tonumber(State.CurrentCollected) or 0
            local arrived = State.BoatEngine.GoToBoat(checkAlive)
            if not arrived then return false, "Tekneye ulaşılamadı" end

            local _, rootPart, humanoid = getCharacterParts()
            if not rootPart then return false, "Karakter hazır değil" end
            unseatCharacter(humanoid, rootPart)

            -- 1) İndirilen Spawn Point / kıç noktasında "Deposit Evidence" bekle
            safeUpdateUIStatus("Tekne Spawn noktasında 'Deposit Evidence' bekleniyor...")
            local depositPrompt = waitForDepositEvidenceAtStern(0.75, checkAlive)

            -- 2) Henüz çıkmadıysa öncelikli güverte adaylarına (taşmadan) hizalan
            if not depositPrompt then
                local candidates = getBoatDepositTargetCandidates(BoatMemory.BoatModel, BoatMemory.RefPart or BoatMemory.DepositPart)
                for idx = 1, #candidates do
                    if not checkAlive() then return false, "İşlem durduruldu" end
                    local item = candidates[idx]
                    local _, rpCur, humCur = getCharacterParts()
                    if not rpCur then return false, "Karakter hazır değil" end
                    unseatCharacter(humCur, rpCur)

                    if (rpCur.Position - item.CF.Position).Magnitude > 1.8 then
                        safeUpdateUIStatus(string.format("Deposit noktasına hizalanıyor: %s (%d/%d)", item.Label, idx, #candidates))
                        moveToCFrame(item.CF, Vector3.zero, checkAlive)
                    end

                    depositPrompt = waitForDepositEvidenceAtStern(0.70, checkAlive)
                    if depositPrompt then
                        break
                    end
                end
            end

            if not depositPrompt then
                safeUpdateUIStatus("'Deposit Evidence' çıkmadı! O noktadayken 'Tekne Kaydet'e basın.")
                return false, "Deposit Evidence bulunamadı"
            end

            -- Başarılı konumu tekneye göre kalıcı öğren
            BoatMemory.DepositPrompt = depositPrompt
            local _, rpFound = getCharacterParts()
            if rpFound and BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace) then
                BoatMemory.LearnedSternOffset = BoatMemory.RefPart.CFrame:ToObjectSpace(rpFound.CFrame)
            end

            -- 3) Yalnızca doğrulanmış "Deposit Evidence" etkileşimini tetikle
            local anyTriggered = false
            for _ = 1, 3 do
                if not checkAlive() then break end
                if not isStrictDepositEvidencePrompt(depositPrompt, true) then
                    depositPrompt = waitForDepositEvidenceAtStern(0.45, checkAlive)
                    if not depositPrompt then break end
                end

                safeUpdateUIStatus("Tekneye 'Deposit Evidence' teslim ediliyor...")
                if triggerDepositEvidencePrompt(depositPrompt, checkAlive) then
                    anyTriggered = true
                end

                task.wait(0.28)
                local curCount = tonumber(select(1, syncBackpackGuiCounter())) or 0
                if startCount > 0 and (curCount < startCount or curCount == 0) then
                    break
                end
            end

            local finalCount = tonumber(select(1, syncBackpackGuiCounter())) or 0
            if finalCount < startCount or (startCount > 0 and finalCount == 0) then
                if finalCount == 0 then
                    table.clear(State.CountedEvidenceObjects)
                    State.VerifiedCollected = 0
                end
                safeUpdateUIStatus("Kanıtlar tekneye 'Deposit Evidence' ile teslim edildi!")
                return true, "Teslim edildi"
            elseif anyTriggered then
                if select(1, State.EvidenceCounter.GetGuiCount()) == nil then
                    State.EvidenceCounter.Reset()
                end
                safeUpdateUIStatus("'Deposit Evidence' tetiklendi.")
                return true, "Tetiklendi"
            else
                safeUpdateUIStatus("'Deposit Evidence' tetiklenemedi.")
                return false, "Tetiklenemedi"
            end
        end)

        isDepositing = false
        if not ok then
            warn("[BoatEngine] Hata:", result)
            safeUpdateUIStatus("Tekne teslimat hatası: " .. tostring(result))
            return false, result
        end
        return result == true, reason
    end

    -- Arka planda düşük maliyetli tekne & spawn izleyici
    task.spawn(function()
        task.wait(0.6)
        if not State.BoatWatcherActive or State.SessionToken ~= watcherSessionToken then
            return
        end
        pcall(function() State.BoatEngine.VerifyBoat(true) end)
        while State.BoatWatcherActive and State.SessionToken == watcherSessionToken do
            if typeof(ScreenGui) == "Instance" and not ScreenGui.Parent then
                break
            end
            pcall(function()
                if not isDepositing and not State.CooldownRefreshing then
                    State.BoatEngine.ScanBoat(false)
                end
            end)
            task.wait(2.0)
        end
    end)
end

-- ==========================================
-- 5. DETECTIVE AI ÇEKİRDEK, DECAY, SPATIAL DIFFUSION, UCB1 & JSON v3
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

    local aiSessionToken = State.SessionToken

    local function isFiniteNumber(n)
        return type(n) == "number" and n == n and math.abs(n) < math.huge
    end

    local function round3(n)
        local num = tonumber(n)
        if not isFiniteNumber(num) then return 0 end
        return math.floor(num * 1000 + 0.5) / 1000
    end

    local function vecToTable(v)
        if typeof(v) ~= "Vector3" then return nil end
        if not (isFiniteNumber(v.X) and isFiniteNumber(v.Y) and isFiniteNumber(v.Z)) then
            return nil
        end
        return { x = round3(v.X), y = round3(v.Y), z = round3(v.Z) }
    end

    local function tableToVec(t)
        if type(t) ~= "table" then return nil end
        if isFiniteNumber(t.x) and isFiniteNumber(t.y) and isFiniteNumber(t.z) then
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

    function DetectiveAI.MoveToZone(zone, customOffset, checkAliveFn)
        if not zone or not zone.Position then return false end
        local arrived = moveToCFrame(CFrame.new(zone.Position), customOffset or Vector3.new(0, 1.5, 0), checkAliveFn)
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
        if typeof(pos) ~= "Vector3" then
            return string.format("%s_0_0_0", string.lower(tostring(name or "zone")))
        end
        local gx = math.floor(pos.X / 12 + 0.5)
        local gy = math.floor(pos.Y / 12 + 0.5)
        local gz = math.floor(pos.Z / 12 + 0.5)
        return string.format("%s_%d_%d_%d", string.lower(tostring(name or "zone")), gx, gy, gz)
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
            safeUpdateAITelemetry()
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
                local seenKeys = { [zA.Key] = true }
                for j = 1, count do
                    if i ~= j then
                        local zB = zones[j]
                        if zB and zB.Key and zB.Position and not seenKeys[zB.Key] then
                            local delta = zB.Position - zA.Position
                            local vert = math.abs(delta.Y)
                            if vert <= maxVert then
                                local horiz = Vector2.new(delta.X, delta.Z).Magnitude
                                local effDist = horiz + (vert * vertWeight)
                                if effDist <= radius then
                                    local w = math.exp(-(effDist * effDist) / twoSigmaSq)
                                    if w >= minWeight then
                                        seenKeys[zB.Key] = true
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
            local selfStat = DetectiveAI.ApplyZoneDecay(sourceZone.Key, now)
            if selfStat then
                local cooled = (tonumber(selfStat.SpatialHeat) or 0) * SPATIAL_CONFIG.MissSelfCoolFactor
                selfStat.SpatialHeat = cooled >= 0.005 and cooled or 0
                selfStat.LastUpdated = now
            end

            if neighbors then
                for _, edge in ipairs(neighbors) do
                    if edge.Key and State.AI.ZoneStats[edge.Key] then
                        local nStat = DetectiveAI.ApplyZoneDecay(edge.Key, now)
                        if nStat and (tonumber(nStat.SpatialHeat) or 0) > 0 then
                            local updated = nStat.SpatialHeat - (SPATIAL_CONFIG.MissNeighborCoolRate * edge.Weight)
                            nStat.SpatialHeat = updated >= 0.005 and updated or 0
                            nStat.LastUpdated = now
                        end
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
        local rawUpdated = tonumber(stat.LastUpdated)
        local lastUpdated = isFiniteNumber(rawUpdated) and math.min(rawUpdated, now) or now
        local dt = math.max(0, now - lastUpdated)

        if dt < DECAY_CONFIG.MinDeltaSeconds then
            stat.LastUpdated = lastUpdated
            return stat
        end

        local profile = DetectiveAI.GetActiveProfile()
        local factor = 0.5 ^ (dt / profile.HalfLifeSeconds)
        local heatHalfLife = math.max(45, profile.HalfLifeSeconds * SPATIAL_CONFIG.HeatHalfLifeRatio)
        local heatFactor = 0.5 ^ (dt / heatHalfLife)

        local oldVisits = isFiniteNumber(tonumber(stat.Visits)) and tonumber(stat.Visits) or 0
        stat.Visits = oldVisits * factor
        stat.Hits = (isFiniteNumber(tonumber(stat.Hits)) and tonumber(stat.Hits) or 0) * factor
        stat.Misses = (isFiniteNumber(tonumber(stat.Misses)) and tonumber(stat.Misses) or 0) * factor
        stat.TotalFound = (isFiniteNumber(tonumber(stat.TotalFound)) and tonumber(stat.TotalFound) or 0) * factor
        stat.SpatialHeat = (isFiniteNumber(tonumber(stat.SpatialHeat)) and tonumber(stat.SpatialHeat) or 0) * heatFactor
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
        local mult = isFiniteNumber(extraMultiplier) and math.clamp(extraMultiplier, 0.05, 1.0) or 1.0
        local hMult = isFiniteNumber(heatMultiplier) and math.clamp(heatMultiplier, 0.05, 1.0) or mult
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
        if not isFiniteNumber(rawVal) then
            if rawVal ~= nil then
                bucket[key] = nil
            end
            return nil
        end

        local tsBucket = State.AI.FeatureTimestamps[bucketName]
        if not tsBucket then
            tsBucket = {}
            State.AI.FeatureTimestamps[bucketName] = tsBucket
        end

        local now = nowUnix or os.time()
        local rawUpdated = tonumber(tsBucket[key])
        local lastUpdated = isFiniteNumber(rawUpdated) and math.min(rawUpdated, now) or now
        local dt = math.max(0, now - lastUpdated)

        if dt < DECAY_CONFIG.MinDeltaSeconds then
            tsBucket[key] = lastUpdated
            return math.clamp(rawVal, 0.05, 1.0)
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
        table.clear(State.CountedEvidenceObjects)
        table.clear(State.TempBlacklist)
        table.clear(State.AI.LiveAlerts)
        table.clear(State.AI.FailCounts)

        if not keepZoneHeatmap then
            State.AI.TotalVisits = 0
            table.clear(State.AI.ZoneStats)
        else
            for _, stat in pairs(State.AI.ZoneStats) do
                if type(stat) == "table" then
                    stat.LastVisited = 0
                end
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
                if isFiniteNumber(val) then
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
                local visits = isFiniteNumber(tonumber(stat.Visits)) and math.max(0, tonumber(stat.Visits)) or 0
                local hits = isFiniteNumber(tonumber(stat.Hits)) and math.max(0, tonumber(stat.Hits)) or 0
                local misses = isFiniteNumber(tonumber(stat.Misses)) and math.max(0, tonumber(stat.Misses)) or 0
                local totalFound = isFiniteNumber(tonumber(stat.TotalFound)) and math.max(0, tonumber(stat.TotalFound)) or 0
                local heat = isFiniteNumber(tonumber(stat.SpatialHeat))
                    and math.clamp(tonumber(stat.SpatialHeat), 0, SPATIAL_CONFIG.MaxSpatialHeat)
                    or 0
                table.insert(entries, {
                    key = key,
                    weight = (hits * 3) + visits + (heat * 1.5),
                    data = {
                        Visits = round3(visits),
                        Hits = round3(hits),
                        Misses = round3(misses),
                        TotalFound = round3(totalFound),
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
        local cm = type(State.CooldownMemory) == "table" and State.CooldownMemory or {}
        local out = {
            DormsDoorPos = cm.DormsDoorCF and vecToTable(cm.DormsDoorCF.Position) or nil,
            DormsEntryDir = vecToTable(cm.DormsEntryDir),
            ElevatorPanelOffset = vecToTable(cm.ElevatorPanelOffset),
            LearnedStages = {},
        }
        for stageKey, list in pairs(cm.LearnedStages or {}) do
            if type(list) == "table" and #list > 0 then
                local arr = {}
                for _, item in ipairs(list) do
                    if type(item) == "table" then
                        table.insert(arr, {
                            StandPos = vecToTable(item.StandPos),
                            StandOffset = vecToTable(item.StandOffset),
                            FacingDir = vecToTable(item.FacingDir),
                            Confidence = round3(item.Confidence or 0.5),
                            Success = math.floor(tonumber(item.Success) or 0),
                            Fail = math.floor(tonumber(item.Fail) or 0),
                            UpdatedAt = math.floor(tonumber(item.UpdatedAt) or os.time()),
                        })
                    end
                end
                if #arr > 0 then
                    out.LearnedStages[stageKey] = arr
                end
            end
        end
        return out
    end

    local function deserializeCooldownSpatial(tbl)
        if type(tbl) ~= "table" then return end
        State.CooldownMemory = type(State.CooldownMemory) == "table" and State.CooldownMemory or {}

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
                        if type(item) == "table" then
                            local sp = tableToVec(item.StandPos)
                            local so = tableToVec(item.StandOffset)
                            if sp or so then
                                local conf = tonumber(item.Confidence)
                                table.insert(restored, {
                                    StandPos = sp,
                                    StandOffset = so,
                                    FacingDir = tableToVec(item.FacingDir),
                                    Confidence = isFiniteNumber(conf) and math.clamp(conf, 0.05, 1.0) or 0.55,
                                    Success = math.max(0, math.floor(tonumber(item.Success) or 0)),
                                    Fail = math.max(0, math.floor(tonumber(item.Fail) or 0)),
                                    UpdatedAt = math.floor(tonumber(item.UpdatedAt) or os.time()),
                                })
                            end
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

        local now = os.time()
        local rawSavedAt = tonumber(data.SavedAt)
        local savedAt = isFiniteNumber(rawSavedAt) and math.min(math.floor(rawSavedAt), now) or now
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
                if type(dstTsBucket) ~= "table" then
                    dstTsBucket = {}
                    State.AI.FeatureTimestamps[bucketName] = dstTsBucket
                end

                if type(srcBucket) == "table" and type(dstBucket) == "table" then
                    for key, val in pairs(srcBucket) do
                        if type(key) == "string" and isFiniteNumber(val) then
                            local rawTs = tonumber(srcTsBucket[key])
                            dstBucket[key] = math.clamp(val, 0.05, 1.0)
                            dstTsBucket[key] = isFiniteNumber(rawTs) and math.min(math.floor(rawTs), now) or savedAt
                        end
                    end
                end
            end
        end

        if type(data.Heatmap) == "table" and type(data.Heatmap.ZoneStats) == "table" then
            for zoneKey, stat in pairs(data.Heatmap.ZoneStats) do
                if type(zoneKey) == "string" and type(stat) == "table" then
                    local rawLU = tonumber(stat.LastUpdated)
                    State.AI.ZoneStats[zoneKey] = {
                        Visits = isFiniteNumber(tonumber(stat.Visits)) and math.max(0, tonumber(stat.Visits)) or 0,
                        Hits = isFiniteNumber(tonumber(stat.Hits)) and math.max(0, tonumber(stat.Hits)) or 0,
                        Misses = isFiniteNumber(tonumber(stat.Misses)) and math.max(0, tonumber(stat.Misses)) or 0,
                        TotalFound = isFiniteNumber(tonumber(stat.TotalFound)) and math.max(0, tonumber(stat.TotalFound)) or 0,
                        Density = math.max(1, math.floor(tonumber(stat.Density) or 1)),
                        SpatialHeat = isFiniteNumber(tonumber(stat.SpatialHeat))
                            and math.clamp(tonumber(stat.SpatialHeat), 0, SPATIAL_CONFIG.MaxSpatialHeat)
                            or 0,
                        LastVisited = 0,
                        LastUpdated = isFiniteNumber(rawLU) and math.min(math.floor(rawLU), now) or savedAt,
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
        safeUpdateAITelemetry()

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
        local ok, written = pcall(adapter.Write, jsonStr)
        if ok and written == true then
            State.AI.SaveDirty = false
            State.AI.LastSaveTime = os.clock()
            return true, "Kaydedildi"
        end
        return false, ok and "Yazma başarısız" or tostring(written)
    end

    function DetectiveAI.RequestSave()
        State.AI.SaveDirty = true
        if State.AI.SaveScheduled then return end
        State.AI.SaveScheduled = true

        task.delay(PERSIST_CONFIG.AutoSaveDebounce, function()
            if State.SessionToken ~= aiSessionToken then
                State.AI.SaveScheduled = false
                return
            end
            if State.AI.LastSaveTime > 0 then
                local elapsed = os.clock() - State.AI.LastSaveTime
                if elapsed < PERSIST_CONFIG.MinSaveInterval then
                    task.wait(PERSIST_CONFIG.MinSaveInterval - elapsed)
                end
            end
            State.AI.SaveScheduled = false
            if State.SessionToken ~= aiSessionToken then return end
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
        local okRead, rawJson = pcall(adapter.Read)
        if not okRead or not rawJson then return false, "Önceki oturum kaydı yok" end
        local ok, msg = DetectiveAI.DeserializeMemory(rawJson)
        if ok then safeUpdateUIStatus("AI Hafıza: " .. msg) end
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
        if DetectiveAI.IsTempBlacklisted(rootObj)
            or DetectiveAI.IsTempBlacklisted(anchorPart)
            or State.CollectedCache[rootObj] then
            return -500, "Kara liste/Toplanmış"
        end

        if promptObj and safeIsDepositPrompt(promptObj, false) then
            return -999, "Tekne/Teslimat filtresi"
        end

        local isPrompt = promptObj and promptObj:IsA("ProximityPrompt")
        local rLower = string.lower(rootObj.Name)
        local aLower = string.lower(anchorPart.Name)
        local objTxt = isPrompt and string.lower(promptObj.ObjectText or "") or ""
        local actTxt = isPrompt and string.lower(promptObj.ActionText or "") or ""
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

        local rLearned = State.LearnedEvidenceNames[rLower] == true
        local aLearned = State.LearnedEvidenceNames[aLower] == true
        if rLearned or aLearned then
            local conf = 0
            if rLearned then
                conf = math.max(conf, DetectiveAI.GetFeatureConfidence("Name", rLower, 0.75))
            end
            if aLearned then
                conf = math.max(conf, DetectiveAI.GetFeatureConfidence("Name", aLower, 0.75))
            end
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
            if zone and zone.Key and zone.Position then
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
                if State.SessionToken ~= aiSessionToken then return end
                if not desc or not desc.Parent or isPlayerCharacterDescendant(desc) then return end
                State.AI.InteractiveRegistry[desc] = true

                if (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) and safeIsDepositPrompt(desc, false) then
                    return
                end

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
            if State.AI.LiveAlerts[desc] then
                State.AI.LiveAlerts[desc] = nil
            end
        end)
    end

    function DetectiveAI.EnsureInteractiveRegistry()
        if not State.AI.WatcherConn or not State.AI.WatcherRemoveConn then
            DetectiveAI.StartLiveWatcher()
        end

        if not State.AI.RegistryPrimed then
            State.AI.RegistryPrimed = true
            for _, desc in ipairs(Workspace:GetDescendants()) do
                if isInteractableClass(desc) and not isPlayerCharacterDescendant(desc) then
                    State.AI.InteractiveRegistry[desc] = true
                end
            end
        end
    end

    function DetectiveAI.RecordInteractionOutcome(evInfo, success, _reason)
        if not evInfo or not evInfo.Object then return end
        local rootObj = evInfo.Object
        local anchorPart = evInfo.AnchorPart
        local interact = evInfo.Interact
        local isPrompt = interact and interact:IsA("ProximityPrompt")

        if success then
            State.CollectedCache[rootObj] = true
            State.TempBlacklist[rootObj] = nil
            State.AI.FailCounts[rootObj] = nil
            State.AI.LiveAlerts[rootObj] = nil

            local rLower = string.lower(rootObj.Name)
            local aLower = anchorPart and string.lower(anchorPart.Name) or ""

            if not isGenericObjectName(rLower) and #rLower >= 2 then
                State.LearnedEvidenceNames[rLower] = true
                DetectiveAI.ReinforceFeature("Name", rLower, 0.22)
            end
            if anchorPart and not isGenericObjectName(aLower) and #aLower >= 2 then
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
                if #objTxt >= 3 and not isGenericObjectName(objTxt) and not matchesKeyword(objTxt, CONFIG.PromptBlacklist) then
                    State.LearnedPromptTexts[objTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", objTxt, 0.22)
                end
                if #actTxt >= 4 and actTxt ~= "interact" and actTxt ~= "use" and not matchesKeyword(actTxt, CONFIG.PromptBlacklist) then
                    State.LearnedPromptTexts[actTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", actTxt, 0.15)
                end
            end

            if evInfo.CFrame then
                local pos = evInfo.CFrame.Position
                local maxDist = AI_CONFIG.ZoneMergeRadius * 1.5
                local closestZone = nil
                local closestDist = maxDist
                for _, zone in ipairs(State.PatrolZones) do
                    if zone and zone.Position then
                        local d = (zone.Position - pos).Magnitude
                        if d <= closestDist then
                            closestDist = d
                            closestZone = zone
                        end
                    end
                end
                if closestZone then
                    DetectiveAI.RecordZoneVisit(closestZone, 1)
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
        if not targetPos or not refPos then return -math.huge end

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

        return ((tonumber(aiScore) or 0) * 0.85) + distScore + priorityBonus + liveBonus - holdPenalty
    end

    function DetectiveAI.Cleanup()
        State.BoatWatcherActive = false
        if State.AI.WatcherConn then
            pcall(function() State.AI.WatcherConn:Disconnect() end)
            State.AI.WatcherConn = nil
        end
        if State.AI.WatcherRemoveConn then
            pcall(function() State.AI.WatcherRemoveConn:Disconnect() end)
            State.AI.WatcherRemoveConn = nil
        end
        if type(State.CharConns) == "table" then
            for i = #State.CharConns, 1, -1 do
                pcall(function() State.CharConns[i]:Disconnect() end)
                State.CharConns[i] = nil
            end
        end
        for i = #RuntimeCache.CharConns, 1, -1 do
            pcall(function() RuntimeCache.CharConns[i]:Disconnect() end)
            RuntimeCache.CharConns[i] = nil
        end
        if State.AI.SaveDirty then
            pcall(DetectiveAI.FlushSave)
        end
    end
end

-- ==========================================
-- 6. BİRLEŞİK COOLDOWN MEKÂNSAL AI MOTORU (V5.1)
-- (Tek motor: 360° Raycast + LOS + Kabin Sınırı + Pekiştirmeli Öğrenme)
-- ==========================================
do
    local cooldownSessionToken = State.SessionToken
    local lastBtnClickAt = 0

    if type(State.CooldownTempConns) == "table" then
        for i = #State.CooldownTempConns, 1, -1 do
            pcall(function() State.CooldownTempConns[i]:Disconnect() end)
            State.CooldownTempConns[i] = nil
        end
    end
    State.CooldownTempConns = {}
    local activeTempConns = State.CooldownTempConns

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
        LocalProbeRadius = 22,
        MaxCabinRadius = 6.2,
        StandRings = { 2.8, 4.3 },
        StandAngles = 8,
        MaxLearnedPerStage = 6,
        SpotMergeDist = 2.0,
        PromptAppearTimeout = 1.6,
        SpotWaitSeconds = 0.72,
        DoorOpenWait = 1.45,
        ElevatorRideMaxWait = 6.0,
        ElevatorStabilizeMaxWait = 3.0,
        ElevatorPostMoveDoorWait = 1.4,
        ElevatorStaticDoorWait = 2.5,
        ForwardWalkDistance = 10,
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

    local function untrackTempConn(conn)
        if not conn then return end
        pcall(function() conn:Disconnect() end)
        local idx = table.find(activeTempConns, conn)
        if idx then
            table.remove(activeTempConns, idx)
        end
    end

    local function isTokenAlive(token)
        return State.SessionToken == cooldownSessionToken
            and State.CooldownRefreshing == true
            and State.CooldownToken == token
    end

    local function setCooldownButtonUI(running)
        if type(UI) == "table" and UI.CooldownBtn and UI.CooldownBtn.Parent then
            if running then
                UI.CooldownBtn.Text = "Cooldown Durdur"
                UI.CooldownBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
            else
                UI.CooldownBtn.Text = "Cooldown Tazele (AI)"
                UI.CooldownBtn.BackgroundColor3 = Color3.fromRGB(130, 78, 205)
            end
        end
        safeUpdateFloatingIndicator()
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
        if not lowerText or lowerText == "" or not keywords or #keywords == 0 then return false end
        for _, kw in ipairs(keywords) do
            if type(kw) == "string" and #kw > 0 and string.find(lowerText, kw, 1, true) then
                return true
            end
        end
        return false
    end

    local function isInteractableEnabled(inst)
        if not inst or not inst.Parent or not inst:IsDescendantOf(Workspace) then return false end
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
        if parent:IsA("Attachment") and parent.Parent then parent = parent.Parent end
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
        pcall(function() rp.RespectCanCollide = true end)
        return rp
    end

    local function getStageMemory(stageKey)
        State.CooldownMemory = type(State.CooldownMemory) == "table" and State.CooldownMemory or {}
        State.CooldownMemory.LearnedStages = type(State.CooldownMemory.LearnedStages) == "table"
            and State.CooldownMemory.LearnedStages
            or {}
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

        table.sort(list, function(a, b) return (a.Confidence or 0) > (b.Confidence or 0) end)
        while #list > CD_CONFIG.MaxLearnedPerStage do
            table.remove(list)
        end

        if success then
            DetectiveAI.RequestSave()
            safeUpdateAITelemetry()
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
            if p and p.Parent and p.CanCollide and not isPlayerCharacterDescendant(p) then
                return false
            end
        end
        return true
    end

    local function evaluateStandCandidate(stageKey, rawPos, targetPos, targetObj, playerOriginPos, cabinFenceCenter)
        if cabinFenceCenter then
            local flatDist = Vector2.new(rawPos.X - cabinFenceCenter.X, rawPos.Z - cabinFenceCenter.Z).Magnitude
            if flatDist > CD_CONFIG.MaxCabinRadius then
                return nil
            end
        end

        local rayParams = makeExcludeRayParams(nil)
        local floorHit = Workspace:Raycast(rawPos + Vector3.new(0, 2.2, 0), Vector3.new(0, -10.0, 0), rayParams)
        if not floorHit then return nil end

        local standPos = Vector3.new(rawPos.X, floorHit.Position.Y + 3.0, rawPos.Z)
        if math.abs(standPos.Y - targetPos.Y) > 8.0 then
            return nil
        end
        if not isBodySpaceClear(standPos) then return nil end

        local score = 20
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

        score += losClear and 48 or -55

        if playerOriginPos then
            local fromOrigin = standPos - playerOriginPos
            local origDist = fromOrigin.Magnitude
            if origDist > 0.5 and origDist <= 28 then
                local reachHit = Workspace:Raycast(playerOriginPos + Vector3.new(0, 1.0, 0), fromOrigin, rayParams)
                score += reachHit and -18 or 24
            end
            score -= math.min(origDist * 0.65, 16)
        end

        local horizDist = Vector2.new(standPos.X - targetPos.X, standPos.Z - targetPos.Z).Magnitude
        if horizDist >= 2.3 and horizDist <= 4.8 then
            score += 14
        elseif horizDist < 1.8 then
            score -= 15
        end

        score += getLearnedBiasForPoint(stageKey, standPos, targetPos)

        return {
            StandPos = standPos,
            LookAt = targetPos,
            Score = score,
            LOSClear = losClear,
        }
    end

    local function buildSmartStandPoints(stageKey, targetCF, targetObj, playerOriginPos, cabinFenceCenter)
        if not targetCF then return {} end
        local targetPos = targetCF.Position
        local candidates = {}
        local seen = {}

        local function pushCandidate(rawPos, extraBonus)
            for _, s in ipairs(seen) do
                if (s - rawPos).Magnitude < 1.5 then return end
            end
            table.insert(seen, rawPos)

            local eval = evaluateStandCandidate(stageKey, rawPos, targetPos, targetObj, playerOriginPos, cabinFenceCenter)
            if eval then
                eval.Score += (extraBonus or 0)
                table.insert(candidates, eval)
            end
        end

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

        local angleStep = (math.pi * 2) / CD_CONFIG.StandAngles
        for _, r in ipairs(CD_CONFIG.StandRings) do
            for i = 0, CD_CONFIG.StandAngles - 1 do
                local ang = i * angleStep
                local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
                pushCandidate(targetPos + (dir * r), 0)
            end
        end

        table.sort(candidates, function(a, b) return a.Score > b.Score end)
        return candidates
    end

    local function cdMoveAndFace(standPos, lookAtPos, token)
        if not standPos or not isTokenAlive(token) then return false end
        local ok = moveToCFrame(CFrame.new(standPos), Vector3.zero, function()
            return isTokenAlive(token)
        end)
        restoreCharacterCollision()
        if ok and isTokenAlive(token) then
            local _, rootPart = getCharacterParts()
            if rootPart and rootPart.Parent and lookAtPos then
                pcall(function()
                    rootPart.CFrame = getSafeLookCFrame(rootPart.Position, lookAtPos)
                end)
            end
        end
        return ok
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
            if inst and inst.Parent then inspectInteractive(inst) end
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
                if newlyAdded or not isTokenAlive(token) or not isInteractableEnabled(desc) then return end
                if isPlayerCharacterDescendant(desc) then return end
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
            if newlyAdded and newlyAdded.Interact and isInteractableEnabled(newlyAdded.Interact) then
                found = newlyAdded
                break
            end
            local _, rp = getCharacterParts()
            if not rp then break end
            found = findActivePromptNear(rp.Position, CD_CONFIG.PromptDetectRadius, includeKeywords, excludeKeywords)
            if found then break end
            task.wait(0.06)
        end

        untrackTempConn(conn)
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
            if obj and obj.Parent and (obj:IsA("Model") or obj:IsA("BasePart")) and not isPlayerCharacterDescendant(obj) then
                local lowerName = string.lower(obj.Name)
                if textHasAny(lowerName, CD_CONFIG.MapElevatorKeywords) then
                    local cf = getTargetCFrame(obj)
                    if cf then table.insert(elevatorCandidates, { CF = cf, Obj = obj }) end
                elseif textHasAny(lowerName, CD_CONFIG.MapDormsKeywords) then
                    local cf = getTargetCFrame(obj)
                    if cf then table.insert(dormsPositions, cf.Position) end
                end
            end
        end

        if not isTokenAlive(token) then return nil, nil end

        if #elevatorCandidates > 0 then
            local best, bestMetric = nil, math.huge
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
            if best then return best.CF, best.Obj end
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
            return CFrame.new(bestPos), nil
        end

        return nil, nil
    end

    local function acquirePromptWithSpatialAI(stageKey, stepText, includeKeywords, excludeKeywords, preferredCF, preferredObj, probeKeywords, token, cabinFenceCenter)
        if not isTokenAlive(token) then return nil end

        local found = waitForPromptToAppear(includeKeywords, excludeKeywords, 0.35, token)
        if found then
            local _, rp = getCharacterParts()
            if rp then recordStageSpotOutcome(stageKey, rp.Position, found.CFrame.Position, true) end
            return found
        end

        local _, rootPart = getCharacterParts()
        if not rootPart or not isTokenAlive(token) then return nil end
        local originPos = rootPart.Position

        if preferredCF then
            local spots = buildSmartStandPoints(stageKey, preferredCF, preferredObj, originPos, cabinFenceCenter)
            local maxTries = math.min(#spots, 4)

            if maxTries == 0 then
                table.insert(spots, { StandPos = preferredCF.Position + Vector3.new(0, 1.5, 0), LookAt = preferredCF.Position })
                maxTries = 1
            end

            for i = 1, maxTries do
                if not isTokenAlive(token) then return nil end
                local spot = spots[i]
                safeUpdateUIStatus(string.format("%s (AI açı %d/%d)", stepText, i, maxTries))
                if not cdMoveAndFace(spot.StandPos, spot.LookAt, token) then
                    if not isTokenAlive(token) then return nil end
                    recordStageSpotOutcome(stageKey, spot.StandPos, preferredCF.Position, false)
                    continue
                end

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

        local _, curRP = getCharacterParts()
        if not curRP or not isTokenAlive(token) then return nil end
        local searchCenter = cabinFenceCenter or (preferredCF and preferredCF.Position) or curRP.Position
        local probeRad = cabinFenceCenter and 10 or CD_CONFIG.LocalProbeRadius
        local probeTargets = collectProbeTargets(searchCenter, probeRad, probeKeywords)
        local maxProbes = math.min(#probeTargets, 5)

        for pIdx = 1, maxProbes do
            if not isTokenAlive(token) then return nil end
            local target = probeTargets[pIdx]
            local spots = buildSmartStandPoints(stageKey, target.CF, target.Obj, curRP.Position, cabinFenceCenter)
            local triesForProbe = math.min(#spots, 2)

            for sIdx = 1, triesForProbe do
                if not isTokenAlive(token) then return nil end
                local spot = spots[sIdx]
                safeUpdateUIStatus(string.format("%s (AI tarama %d/%d)", stepText, pIdx, maxProbes))
                if not cdMoveAndFace(spot.StandPos, spot.LookAt, token) then
                    if not isTokenAlive(token) then return nil end
                    recordStageSpotOutcome(stageKey, spot.StandPos, target.CF.Position, false)
                    continue
                end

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

    local function triggerElevatorInteract(stageKey, entry, token, cabinFenceCenter)
        if not entry or not entry.Interact or not isInteractableEnabled(entry.Interact) or not isTokenAlive(token) then
            return false
        end

        local _, rootPart = getCharacterParts()
        if not rootPart then return false end

        local interact = entry.Interact
        local cf = getTargetCFrame(interact) or entry.CFrame

        if cf and (rootPart.Position - cf.Position).Magnitude > 6.5 then
            local spots = buildSmartStandPoints(stageKey, cf, entry.Anchor, rootPart.Position, cabinFenceCenter)
            local standPos = (#spots > 0) and spots[1].StandPos or (cf.Position + Vector3.new(0, 1.2, 0))
            if not cdMoveAndFace(standPos, cf.Position, token) then return false end
            if not waitInterruptible(0.15, token) then return false end
        elseif cf then
            pcall(function()
                rootPart.CFrame = getSafeLookCFrame(rootPart.Position, cf.Position)
            end)
        end

        if not isTokenAlive(token) or not isInteractableEnabled(interact) then
            return false
        end

        if interact:IsA("ProximityPrompt") then
            local origLOS, origMaxDist
            pcall(function()
                origLOS = interact.RequiresLineOfSight
                origMaxDist = interact.MaxActivationDistance
                interact.RequiresLineOfSight = false
                interact.MaxActivationDistance = math.max(tonumber(origMaxDist) or 10, 16)
            end)

            local triggered = false
            local attempted = false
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

            local holdDur = tonumber(interact.HoldDuration) or 0
            if typeof(fireproximityprompt) == "function" then
                attempted = true
                pcall(fireproximityprompt, interact)
                waitInterruptible(0.25, token)
            end

            if not triggered and interact.Parent and interact.Enabled and isTokenAlive(token) then
                attempted = true
                pcall(function() interact:InputHoldBegin() end)
                waitInterruptible(math.max(holdDur + 0.18, 0.22), token)
                pcall(function() interact:InputHoldEnd() end)
                waitInterruptible(0.2, token)
            end

            for _, c in ipairs(localConns) do
                untrackTempConn(c)
            end
            pcall(function()
                if interact and interact.Parent then
                    if origLOS ~= nil then interact.RequiresLineOfSight = origLOS end
                    if origMaxDist ~= nil then interact.MaxActivationDistance = origMaxDist end
                end
            end)

            return isTokenAlive(token) and (triggered or attempted)
        elseif interact:IsA("ClickDetector") then
            if typeof(fireclickdetector) == "function" then
                pcall(fireclickdetector, interact)
                return waitInterruptible(0.25, token)
            end
            return false
        end

        return false
    end

    local function findWidestOpenDoorwayDirection(originPos, preferredDir)
        local rayParams = makeExcludeRayParams(nil)
        local rayOrigin = originPos + Vector3.new(0, 0.6, 0)
        local rayCount = 16
        local step = (math.pi * 2) / rayCount
        local clearances, dirs = {}, {}

        for i = 1, rayCount do
            local ang = (i - 1) * step
            local d = Vector3.new(math.cos(ang), 0, math.sin(ang))
            dirs[i] = d
            local hit = Workspace:Raycast(rayOrigin, d * 24, rayParams)
            local dist = hit and hit.Distance or 24

            local aheadPos = originPos + (d * math.min(dist * 0.6, 7))
            local floorCheck = Workspace:Raycast(aheadPos + Vector3.new(0, 2.5, 0), Vector3.new(0, -8, 0), rayParams)
            if not floorCheck then dist *= 0.25 end
            clearances[i] = dist
        end

        local bestScore = -math.huge
        local bestDir = preferredDir and flatDir(preferredDir) or Vector3.new(0, 0, -1)
        local prefUnit = preferredDir and flatDir(preferredDir) or nil

        for i = 1, rayCount do
            local prevIdx = (i == 1) and rayCount or (i - 1)
            local nextIdx = (i == rayCount) and 1 or (i + 1)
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
        if not rootPart or not humanoid or not isTokenAlive(token) then return nil end

        unseatCharacter(humanoid, rootPart)
        if not isTokenAlive(token) or not rootPart.Parent or humanoid.Health <= 0 then return nil end

        local dir = flatDir(direction, rootPart.CFrame.LookVector)
        local startPos = rootPart.Position
        local goalPos = startPos + (dir * distance)

        State.IsMovingOrInteracting = false
        restoreCharacterCollision()

        if humanoid.Health > 0 then
            humanoid:MoveTo(goalPos)
            local deadline = os.clock() + 2.4
            while os.clock() < deadline do
                if not isTokenAlive(token) then
                    pcall(function() humanoid:MoveTo(rootPart.Position) end)
                    return nil
                end
                if not rootPart.Parent or humanoid.Health <= 0 then return nil end
                local flatRem = Vector2.new(goalPos.X - rootPart.Position.X, goalPos.Z - rootPart.Position.Z).Magnitude
                if flatRem <= 2.2 then break end
                task.wait(0.06)
            end
        end

        if isTokenAlive(token) and rootPart.Parent and humanoid.Parent and humanoid.Health > 0 then
            local moved = (rootPart.Position - startPos).Magnitude
            if moved < (distance * 0.45) then
                local rayParams = makeExcludeRayParams(nil)
                local hit = Workspace:Raycast(rootPart.Position + Vector3.new(0, 0.5, 0), dir * distance, rayParams)
                local safeDist = hit and math.max(hit.Distance - 2.0, 2.0) or distance
                local safeGoal = rootPart.Position + (dir * math.min(safeDist, distance))
                cdMoveAndFace(safeGoal + Vector3.new(0, 0.5, 0), safeGoal + (dir * 2), token)
            end
            return rootPart.Parent and rootPart.Position or nil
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
            local maxStableDeadline = stableSince + CD_CONFIG.ElevatorStabilizeMaxWait
            local _, rp = getCharacterParts()
            local lastPos = rp and rp.Position or startPos
            while (os.clock() - stableSince) < 0.45 and os.clock() < maxStableDeadline do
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
        State.CooldownMemory = type(State.CooldownMemory) == "table" and State.CooldownMemory or {}
        State.CooldownMemory.LearnedStages = {}
        State.CooldownMemory.ElevatorPanelOffset = nil
        DetectiveAI.RequestSave()
        safeUpdateAITelemetry()
        safeUpdateUIStatus("Asansör AI öğrenim hafızası sıfırlandı.")
    end

    function State.CooldownEngine.SaveCurrentElevatorPoint()
        local _, rootPart = getCharacterParts()
        if not rootPart then
            safeUpdateUIStatus("Karakter hazır değil, asansör kaydedilemedi.")
            return false
        end

        State.CooldownMemory = type(State.CooldownMemory) == "table" and State.CooldownMemory or {}
        State.CooldownMemory.DormsDoorCF = rootPart.CFrame
        State.CooldownMemory.DormsEntryDir = flatDir(rootPart.CFrame.LookVector)
        State.CooldownMemory.ElevatorPanelOffset = nil
        recordStageSpotOutcome("DormsDoor", rootPart.Position, rootPart.Position + (State.CooldownMemory.DormsEntryDir * 3.2), true)
        safeUpdateUIStatus("Dorms asansör noktası AI hafızasına kaydedildi!")
        return true
    end

    function State.CooldownEngine.Stop(reasonText)
        State.CooldownToken = (State.CooldownToken or 0) + 1
        State.CooldownRefreshing = false
        State.IsMovingOrInteracting = false
        setCooldownButtonUI(false)

        if reasonText then safeUpdateUIStatus(reasonText) end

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

        if State.PatrolEngine and typeof(State.PatrolEngine.Stop) == "function" then
            pcall(State.PatrolEngine.Stop, nil)
        end

        if DetectiveAI and typeof(DetectiveAI.EnsureInteractiveRegistry) == "function" then
            pcall(DetectiveAI.EnsureInteractiveRegistry)
        end

        State.CooldownToken = (State.CooldownToken or 0) + 1
        local myToken = State.CooldownToken
        State.CooldownRefreshing = true
        setCooldownButtonUI(true)
        safeUpdateUIStatus("Cooldown AI [1/6]: Çevre taranıyor...")

        State.CooldownThread = task.spawn(function()
            local ok, err = pcall(function()
                local _, rootPart = getCharacterParts()
                if not rootPart then
                    State.CooldownEngine.Stop("Karakter bulunamadı, işlem iptal edildi.")
                    return
                end

                local dormsAnchorCF, dormsAnchorObj = findDormsElevatorAnchor(myToken)
                if not isTokenAlive(myToken) then return end

                if dormsAnchorCF and (rootPart.Position - dormsAnchorCF.Position).Magnitude > 20 then
                    safeUpdateUIStatus("Cooldown AI [1/6]: Asansör bölgesine gidiliyor...")
                    local approachSpots = buildSmartStandPoints("DormsDoor", dormsAnchorCF, dormsAnchorObj, rootPart.Position, nil)
                    local destPos = (#approachSpots > 0) and approachSpots[1].StandPos or (dormsAnchorCF.Position + Vector3.new(0, 1.5, 0))
                    if not cdMoveAndFace(destPos, dormsAnchorCF.Position, myToken) then
                        if not isTokenAlive(myToken) then return end
                    end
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
                    myToken,
                    nil
                )
                if not isTokenAlive(myToken) then return end

                local dormsDoorPos = nil
                if dormsDoorPrompt then
                    dormsDoorPos = dormsDoorPrompt.CFrame.Position
                    State.CooldownMemory.DormsDoorCF = dormsDoorPrompt.CFrame
                    safeUpdateUIStatus("Cooldown AI [1/6]: Kapı açılıyor...")
                    triggerElevatorInteract("DormsDoor", dormsDoorPrompt, myToken, nil)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                else
                    local alreadyLobby = waitForPromptToAppear(CD_CONFIG.LobbyKeywords, nil, 0.5, myToken)
                    if not alreadyLobby then
                        State.CooldownEngine.Stop("Open Door bulunamadı! Kapıda 'Asansör Kaydet'e basın.")
                        return
                    end
                    local _, rpFresh = getCharacterParts()
                    if not rpFresh then
                        State.CooldownEngine.Stop("Karakter bulunamadı, işlem iptal edildi.")
                        return
                    end
                    dormsDoorPos = rpFresh.Position
                end

                safeUpdateUIStatus("Cooldown AI [2/6]: Kabine giriliyor (Lobby)...")
                local _, rp2 = getCharacterParts()
                if not rp2 or not isTokenAlive(myToken) then return end

                local entryDir = State.CooldownMemory.DormsEntryDir
                    or findWidestOpenDoorwayDirection(rp2.Position, dormsDoorPos and flatDir(dormsDoorPos - rp2.Position) or rp2.CFrame.LookVector)
                local cabinGuessPos = (State.CooldownMemory.ElevatorPanelOffset and dormsDoorPos)
                    and (dormsDoorPos + State.CooldownMemory.ElevatorPanelOffset)
                    or ((dormsDoorPos or rp2.Position) + (entryDir * 4.8))

                local lobbyPrompt = acquirePromptWithSpatialAI(
                    "LobbyPanel",
                    "Cooldown AI [2/6]: Lobby paneli",
                    CD_CONFIG.LobbyKeywords,
                    nil,
                    CFrame.new(cabinGuessPos),
                    nil,
                    CD_CONFIG.PanelProbeKeywords,
                    myToken,
                    cabinGuessPos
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

                safeUpdateUIStatus("Cooldown AI [2/6]: Lobby seçildi, geçiş bekleniyor...")
                if not triggerElevatorInteract("LobbyPanel", lobbyPrompt, myToken, cabinGuessPos) then
                    if isTokenAlive(myToken) then
                        State.CooldownEngine.Stop("'Lobby' paneli tetiklenemedi.")
                    end
                    return
                end
                if not waitForElevatorRideAndAutoOpen(preLobbyPos, myToken) then return end

                local _, rpLobbyInside = getCharacterParts()
                if not rpLobbyInside or not isTokenAlive(myToken) then return end
                local lobbyCabinPos = rpLobbyInside.Position
                local lobbyExitDir = findWidestOpenDoorwayDirection(lobbyCabinPos, nil)

                safeUpdateUIStatus("Cooldown AI [3/6]: Lobby'ye çıkılıyor...")
                local lobbyOutsidePos = stepForwardSmooth(lobbyExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                safeUpdateUIStatus("Cooldown AI [3/6]: 1 saniye bekleniyor...")
                if not waitInterruptible(CD_CONFIG.LobbyWaitSeconds, myToken) then return end

                safeUpdateUIStatus("Cooldown AI [4/6]: Dönüş kapısına yaklaşılıyor...")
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
                    myToken,
                    nil
                )
                if not isTokenAlive(myToken) then return end

                if lobbyReturnDoorPrompt then
                    safeUpdateUIStatus("Cooldown AI [4/6]: Dönüş kapısı açılıyor...")
                    triggerElevatorInteract("LobbyReturnDoor", lobbyReturnDoorPrompt, myToken, nil)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                end

                safeUpdateUIStatus("Cooldown AI [5/6]: Kabine giriliyor (Facility)...")
                local facilityPrompt = acquirePromptWithSpatialAI(
                    "FacilityPanel",
                    "Cooldown AI [5/6]: Facility paneli",
                    CD_CONFIG.FacilityKeywords,
                    nil,
                    CFrame.new(lobbyCabinPos),
                    nil,
                    CD_CONFIG.PanelProbeKeywords,
                    myToken,
                    lobbyCabinPos
                )
                if not isTokenAlive(myToken) then return end

                if not facilityPrompt then
                    State.CooldownEngine.Stop("Asansör içinde 'Facility' etkileşimi bulunamadı.")
                    return
                end

                local _, rpBeforeFacility = getCharacterParts()
                local preFacilityPos = rpBeforeFacility and rpBeforeFacility.Position or facilityPrompt.CFrame.Position

                safeUpdateUIStatus("Cooldown AI [5/6]: Facility seçildi, dönüş bekleniyor...")
                if not triggerElevatorInteract("FacilityPanel", facilityPrompt, myToken, lobbyCabinPos) then
                    if isTokenAlive(myToken) then
                        State.CooldownEngine.Stop("'Facility' paneli tetiklenemedi.")
                    end
                    return
                end
                if not waitForElevatorRideAndAutoOpen(preFacilityPos, myToken) then return end

                local _, rpBackInside = getCharacterParts()
                if not rpBackInside or not isTokenAlive(myToken) then return end
                local backExitDir = findWidestOpenDoorwayDirection(
                    rpBackInside.Position,
                    State.CooldownMemory.DormsEntryDir and (-State.CooldownMemory.DormsEntryDir) or nil
                )

                safeUpdateUIStatus("Cooldown AI [6/6]: Eski konuma çıkılıyor...")
                stepForwardSmooth(backExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                safeUpdateUIStatus("Cooldown AI [6/6]: Tamamlanıyor...")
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
-- 7. BÖLGESEL DEVRİYE HARİTALAMA (ZEMİN HİZALI) & AI ÖĞRENME
-- ==========================================
local function buildPatrolZones()
    if State.AI.IsBuildingZones then return end
    State.AI.IsBuildingZones = true

    local buildSessionToken = CURRENT_SESSION_TOKEN

    local ok, err = pcall(function()
        DetectiveAI.PruneExpiredAlerts()
        DetectiveAI.StartLiveWatcher()

        local builtZones = {}
        local usedZoneKeys = {}
        local mergeRadiusSq = AI_CONFIG.ZoneMergeRadius * AI_CONFIG.ZoneMergeRadius
        local pendingPrompts = {}
        local structuralFloors = {}

        local function isOnBoatModel(inst)
            return BoatMemory
                and BoatMemory.BoatModel
                and BoatMemory.BoatModel.Parent
                and inst:IsDescendantOf(BoatMemory.BoatModel)
        end

        local function addOrMergeZone(name, pos, isCustom, sourceObj)
            if typeof(pos) ~= "Vector3" then return nil end
            local walkablePos = isCustom and pos or (getWalkableFloorPosition(pos, sourceObj) or pos)

            for _, existing in ipairs(builtZones) do
                local delta = existing.Position - walkablePos
                local horizSq = (delta.X * delta.X) + (delta.Z * delta.Z)
                if math.abs(delta.Y) <= 9 and horizSq < mergeRadiusSq then
                    existing.Density = (existing.Density or 1) + 1
                    return existing
                end
            end

            local baseKey = DetectiveAI.MakeZoneKey(name, walkablePos)
            local key = baseKey
            local suffix = 2
            while usedZoneKeys[key] do
                key = baseKey .. "_" .. tostring(suffix)
                suffix += 1
            end
            usedZoneKeys[key] = true

            DetectiveAI.GetOrCreateZoneStat(key)

            local zoneEntry = {
                Key = key,
                Name = name,
                Position = walkablePos,
                IsCustom = isCustom == true,
                Density = 1,
            }
            table.insert(builtZones, zoneEntry)
            return zoneEntry
        end

        for _, cz in ipairs(State.CustomZones) do
            if cz and cz.Position then
                addOrMergeZone(cz.Name or "ÖzelBölge", cz.Position, true, nil)
            end
        end

        local descendants = Workspace:GetDescendants()
        local sliceStart = os.clock()

        for i = 1, #descendants do
            if i % AI_CONFIG.ScanBatchYield == 0 and (os.clock() - sliceStart) > AI_CONFIG.MaxFrameBudget then
                task.wait()
                if State.SessionToken ~= buildSessionToken then return end
                sliceStart = os.clock()
            end

            local obj = descendants[i]
            if obj and obj.Parent and not isPlayerCharacterDescendant(obj) then
                if isInteractableClass(obj) then
                    State.AI.InteractiveRegistry[obj] = true
                    if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
                        table.insert(pendingPrompts, obj)
                    end
                elseif (obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Folder")) and not isOnBoatModel(obj) then
                    local objName = obj.Name
                    if matchesKeyword(objName, CONFIG.RoomZoneKeywords) and not matchesKeyword(objName, CONFIG.BoatNames) then
                        local isSingleSmallProp = (obj:IsA("BasePart") and obj.Size.Magnitude < 10)
                            or (obj:IsA("Model") and not isRoomOrMapContainer(obj))
                        if not isSingleSmallProp then
                            local cf = getTargetCFrame(obj)
                            if cf then
                                addOrMergeZone(objName, cf.Position, false, obj)
                            end
                        end
                    elseif obj:IsA("BasePart")
                        and obj ~= Workspace.Terrain
                        and obj.CanCollide
                        and obj.Transparency < 0.9
                        and math.abs(obj.CFrame.UpVector.Y) >= 0.85 then
                        -- Yedek yatay yapısal zemin adayları (oda isimleri standart dışıysa devriye boş kalmaz)
                        local s = obj.Size
                        if s.X >= 14 and s.Z >= 14 and s.Y <= 6 and not matchesKeyword(objName, CONFIG.BoatNames) then
                            table.insert(structuralFloors, obj)
                        end
                    end
                end
            end
        end

        if State.SessionToken ~= buildSessionToken then return end
        State.AI.RegistryPrimed = true

        for _, promptObj in ipairs(pendingPrompts) do
            if promptObj and promptObj.Parent and not isOnBoatModel(promptObj) and not safeIsDepositPrompt(promptObj, false) then
                local rootTarget, anchorPart = resolveEvidenceRoot(promptObj)
                if rootTarget and anchorPart and not isOnBoatModel(rootTarget) then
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
                            addOrMergeZone("Bölge_" .. rootTarget.Name, cf.Position, false, rootTarget)
                        end
                    end
                end
            end
        end

        -- Yeterli oda/prompt noktası çıkmadıysa büyük yürünebilir zeminlerden devriye ağı oluştur
        if #builtZones < 3 and #structuralFloors > 0 then
            for i = 1, math.min(#structuralFloors, 40) do
                local fp = structuralFloors[i]
                if fp and fp.Parent then
                    local topPos = (fp.CFrame * CFrame.new(0, (fp.Size.Y * 0.5) + 1.0, 0)).Position
                    addOrMergeZone("Alan_" .. fp.Name, topPos, false, fp)
                end
            end
        end

        if State.SessionToken ~= buildSessionToken then return end

        table.clear(State.PatrolZones)
        for i = 1, #builtZones do
            local zone = builtZones[i]
            State.PatrolZones[i] = zone
            local stat = DetectiveAI.GetOrCreateZoneStat(zone.Key)
            stat.Density = zone.Density
        end
        State.CurrentZoneIndex = 1

        State.AI.ZoneGraphVersion = (State.AI.ZoneGraphVersion or 0) + 1
        DetectiveAI.RebuildZoneNeighbors()

        local boatOk = safeVerifyBoat(false)
        local boatTag = "Tekne: Taranıyor"
        if BoatMemory and BoatMemory.ManualLocked then
            boatTag = "Tekne: Kayıtlı"
        elseif boatOk then
            boatTag = "Tekne: Doğrulandı"
        end

        safeUpdateUIZone(string.format("%d Oda (AI Aktif) | %s", #State.PatrolZones, boatTag))
        safeUpdateAITelemetry()
    end)

    State.AI.IsBuildingZones = false
    if not ok then
        warn("[DetectiveAI] buildPatrolZones hatası:", err)
    end
end

local function learnNearbyEvidences()
    local _, rootPart = getCharacterParts()
    if not rootPart then return end

    local camera = Workspace.CurrentCamera
    local camLook = camera and camera.CFrame.LookVector or rootPart.CFrame.LookVector

    local nearbyParts = getNearbyPartsSafe(rootPart.Position, AI_CONFIG.LearnRadius)
    if #nearbyParts == 0 then
        safeUpdateUIStatus("30 stud yakında öğrenilecek nesne bulunamadı.")
        return
    end

    local candidates = {}
    local seenRoots = {}
    local inspectedModels = {}

    local function getInteractivePriority(desc)
        if desc:IsA("ProximityPrompt") then return 3 end
        if desc:IsA("ClickDetector") then return 2 end
        return 1
    end

    local function evaluateInteractive(desc)
        if not isInteractableClass(desc) then return end
        if isPlayerCharacterDescendant(desc) then return end
        if (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) and safeIsDepositPrompt(desc, false) then
            return
        end

        local rootObj, anchorPart = resolveEvidenceRoot(desc)
        if not rootObj or not anchorPart then return end
        if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat") then return end

        local cf = getTargetCFrame(anchorPart) or getTargetCFrame(rootObj)
        if not cf then return end

        local offset = cf.Position - rootPart.Position
        local dist = offset.Magnitude
        if dist > AI_CONFIG.LearnRadius then return end

        local isPrompt = desc:IsA("ProximityPrompt")
        local promptStr = isPrompt and ((desc.ObjectText or "") .. " " .. (desc.ActionText or "")) or ""
        local combined = string.lower(rootObj.Name .. " " .. anchorPart.Name .. " " .. promptStr)

        if matchesKeyword(combined, CONFIG.BoatNames) then return end

        local dir = dist > 0.01 and (offset / dist) or camLook
        local lookDot = camLook:Dot(dir)

        local isSoftTrap = matchesKeyword(combined, AI_CONFIG.SoftTrapKeywords)
        if isSoftTrap and not (dist <= 5 and lookDot >= 0.85) then return end

        local prio = getInteractivePriority(desc)
        local disabledPenalty = (isPrompt and not desc.Enabled) and 15 or 0
        local gazeBonus = lookDot > 0.45 and (lookDot * 9) or 0
        local rankMetric = dist - gazeBonus + disabledPenalty

        local existing = seenRoots[rootObj]
        if existing then
            if prio > existing.Priority or (prio == existing.Priority and rankMetric < existing.RankMetric) then
                existing.Anchor = anchorPart
                existing.Prompt = isPrompt and desc or existing.Prompt
                existing.Position = cf.Position
                existing.Distance = dist
                existing.LookDot = lookDot
                existing.RankMetric = rankMetric
                existing.Priority = prio
            end
            return
        end

        local entry = {
            Root = rootObj,
            Anchor = anchorPart,
            Prompt = isPrompt and desc or nil,
            Position = cf.Position,
            Distance = dist,
            LookDot = lookDot,
            RankMetric = rankMetric,
            Priority = prio,
        }
        seenRoots[rootObj] = entry
        table.insert(candidates, entry)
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
        safeUpdateUIStatus("30 stud yakında öğrenilecek geçerli kanıt bulunamadı.")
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
            State.TempBlacklist[item.Anchor] = nil
            State.CollectedCache[item.Root] = nil
            State.CollectedCache[item.Anchor] = nil
            State.CountedEvidenceObjects[item.Root] = nil
            State.AI.FailCounts[item.Root] = nil
            State.AI.FailCounts[item.Anchor] = nil

            if not isGenericObjectName(rLower) and #rLower >= 2 then
                State.LearnedEvidenceNames[rLower] = true
                DetectiveAI.ReinforceFeature("Name", rLower, 0.30)
            end
            if not isGenericObjectName(aLower) and #aLower >= 2 then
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
                if #objTxt >= 3 and not isGenericObjectName(objTxt) and not matchesKeyword(objTxt, CONFIG.PromptBlacklist) then
                    State.LearnedPromptTexts[objTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", objTxt, 0.30)
                end
                if #actTxt >= 4 and actTxt ~= "interact" and actTxt ~= "use" and not matchesKeyword(actTxt, CONFIG.PromptBlacklist) then
                    State.LearnedPromptTexts[actTxt] = true
                    DetectiveAI.ReinforceFeature("Prompt", actTxt, 0.20)
                end
            end

            local closestZone = nil
            local closestDist = AI_CONFIG.ZoneMergeRadius * 1.5
            for _, zone in ipairs(State.PatrolZones) do
                if zone and zone.Position then
                    local d = (zone.Position - item.Position).Magnitude
                    if d <= closestDist then
                        closestDist = d
                        closestZone = zone
                    end
                end
            end
            if closestZone then
                DetectiveAI.RecordZoneVisit(closestZone, 1)
            end

            table.insert(learnedNamesList, item.Root.Name)
        end
    end

    safeUpdateAITelemetry()
    safeUpdateUIStatus(string.format("AI Öğrendi: %s (Mesh: %d)", table.concat(learnedNamesList, ", "), meshCount))
end

-- ==========================================
-- 8. KANIT DEĞERLENDİRME, HİBRİT TARAMA VE SIKI DOĞRULAMALI TOPLAMA
-- ==========================================
local function evaluateEvidenceCandidate(interactObj)
    if not interactObj or not interactObj:IsDescendantOf(Workspace) then return nil, nil end
    if not isInteractableClass(interactObj) or isPlayerCharacterDescendant(interactObj) then
        return nil, nil
    end

    if interactObj:IsA("ProximityPrompt") then
        if not interactObj.Enabled or safeIsDepositPrompt(interactObj, false) then
            return nil, nil
        end
    elseif interactObj:IsA("ClickDetector") then
        if interactObj.MaxActivationDistance <= 0 or safeIsDepositPrompt(interactObj, false) then
            return nil, nil
        end
    end

    local rootTarget, anchorPart = resolveEvidenceRoot(interactObj)
    if not rootTarget or not anchorPart then return nil, nil end
    if not rootTarget:IsDescendantOf(Workspace) or not anchorPart:IsDescendantOf(Workspace) then
        return nil, nil
    end

    local isTouch = interactObj:IsA("TouchTransmitter")
    if isTouch and anchorPart:IsA("BasePart") and not anchorPart.CanTouch then
        return nil, nil
    end

    if DetectiveAI.IsTempBlacklisted(rootTarget)
        or DetectiveAI.IsTempBlacklisted(anchorPart)
        or State.CollectedCache[rootTarget]
        or State.CollectedCache[anchorPart] then
        return nil, nil
    end

    if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat")
        or rootTarget:IsA("Seat") or rootTarget:IsA("VehicleSeat") then
        return nil, nil
    end

    if not isPartOrModelVisible(rootTarget, interactObj) then return nil, nil end

    local isPrompt = interactObj:IsA("ProximityPrompt")
    local promptText = isPrompt
        and ((interactObj.ObjectText or "") .. " " .. (interactObj.ActionText or "") .. " " .. interactObj.Name)
        or interactObj.Name

    local propNames = string.lower(anchorPart.Name .. " " .. rootTarget.Name)
    local lowerPrompt = string.lower(promptText)

    local isWhitelisted = State.ForceWhitelistObjects[rootTarget] or State.ForceWhitelistObjects[anchorPart]
    if not isWhitelisted then
        if BoatMemory and BoatMemory.BoatModel and BoatMemory.BoatModel.Parent then
            if rootTarget:IsDescendantOf(BoatMemory.BoatModel) or anchorPart:IsDescendantOf(BoatMemory.BoatModel) then
                return nil, nil
            end
        end
        if matchesKeyword(propNames, CONFIG.BoatNames) or matchesKeyword(lowerPrompt, CONFIG.BoatNames) then
            return nil, nil
        end
    end

    local aiScore, aiReason = DetectiveAI.ScoreCandidate(rootTarget, anchorPart, isPrompt and interactObj or nil)
    if aiScore <= -200 then return nil, nil end

    if isWhitelisted then
        return rootTarget, anchorPart, 1, math.max(aiScore, 95), (aiReason ~= "" and aiReason or "ManuelWhitelist")
    end

    if matchesKeyword(lowerPrompt, CONFIG.PromptBlacklist) then
        return nil, nil
    end

    if matchesLearnedSignature(rootTarget, anchorPart, promptText) then
        if not matchesKeyword(propNames, CONFIG.NonEvidencePropBlacklist) then
            return rootTarget, anchorPart, 1, math.max(aiScore, 90), (aiReason ~= "" and aiReason or "Öğrenilmişİmza")
        end
    end

    if matchesKeyword(propNames, CONFIG.NonEvidencePropBlacklist)
        or matchesKeyword(lowerPrompt, CONFIG.NonEvidencePropBlacklist) then
        return nil, nil
    end

    if isTouch and not isReasonableEvidenceSize(rootTarget) then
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

    local _, rootPart = getCharacterParts()
    local refPos = centerPos or (rootPart and rootPart.Position) or Vector3.zero

    local results = {}
    local seenIndexByRoot = {}
    local candidateInteractives = {}
    local addedInteractive = {}

    local function getInteractRank(inst)
        if inst:IsA("ProximityPrompt") then return 3 end
        if inst:IsA("ClickDetector") then return 2 end
        return 1
    end

    local function queueInteractive(inst)
        if inst and inst:IsDescendantOf(Workspace) and not addedInteractive[inst] and isInteractableClass(inst) then
            if not isPlayerCharacterDescendant(inst) then
                addedInteractive[inst] = true
                State.AI.InteractiveRegistry[inst] = true
                table.insert(candidateInteractives, inst)
            end
        end
    end

    local function scanSpatialAround(pos, radius)
        local nearbyParts = getNearbyPartsSafe(pos, radius)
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
    end

    for obj, alert in pairs(State.AI.LiveAlerts) do
        if obj and obj:IsDescendantOf(Workspace) and alert then
            if alert.Prompt and alert.Prompt:IsDescendantOf(Workspace) then
                queueInteractive(alert.Prompt)
            elseif alert.Anchor and alert.Anchor:IsDescendantOf(Workspace) then
                collectPartInteractives(alert.Anchor, queueInteractive)
            end
        else
            State.AI.LiveAlerts[obj] = nil
        end
    end

    if centerPos and maxRadius and maxRadius <= SCAN_CONFIG.LocalSpatialThreshold then
        scanSpatialAround(centerPos, maxRadius)
    else
        -- Global taramada hem InteractiveRegistry hem de oyuncunun yakın çevresi taranır (StreamingEnabled koruması)
        for inst in pairs(State.AI.InteractiveRegistry) do
            if inst and inst:IsDescendantOf(Workspace) then
                queueInteractive(inst)
            else
                State.AI.InteractiveRegistry[inst] = nil
            end
        end
        if rootPart then
            scanSpatialAround(rootPart.Position, 95)
        end
    end

    local maxRadiusSq = (maxRadius and maxRadius > 0) and (maxRadius * maxRadius) or nil

    for _, desc in ipairs(candidateInteractives) do
        local rootTarget, anchorPart, priority, aiScore, aiReason = evaluateEvidenceCandidate(desc)
        if rootTarget and anchorPart then
            local cf = getTargetCFrame(anchorPart) or getTargetCFrame(rootTarget)
            if cf then
                local inBounds = true
                if centerPos and maxRadiusSq then
                    local d = cf.Position - centerPos
                    inBounds = d:Dot(d) <= maxRadiusSq
                end

                if inBounds then
                    local isLive = State.AI.LiveAlerts[rootTarget] ~= nil
                    local utility = DetectiveAI.ComputeTargetUtility(
                        aiScore or 40, priority or 2, cf.Position, refPos, desc, isLive
                    )
                    local entry = {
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
                        InteractRank = getInteractRank(desc),
                    }

                    local existingIdx = seenIndexByRoot[rootTarget]
                    if existingIdx then
                        local prev = results[existingIdx]
                        if entry.InteractRank > prev.InteractRank
                            or (entry.InteractRank == prev.InteractRank and entry.UtilityScore > prev.UtilityScore) then
                            results[existingIdx] = entry
                        end
                    else
                        table.insert(results, entry)
                        seenIndexByRoot[rootTarget] = #results
                    end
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
    local character, rootPart = getCharacterParts()
    if not rootPart or not evInfo or not evInfo.Object or not evInfo.Object:IsDescendantOf(Workspace) then
        return false, "InvalidTarget"
    end

    local interact = evInfo.Interact
    if not interact or not interact:IsDescendantOf(Workspace) then
        return false, "NoInteract"
    end

    -- Etkileşim başlamadan önce hedefin hâlâ aktif olduğunu doğrula (önceden alınmış hedeflerde sahte başarıyı önler)
    if interact:IsA("ProximityPrompt") and not interact.Enabled then
        return false, "TargetUnavailable"
    elseif interact:IsA("ClickDetector") and interact.MaxActivationDistance <= 0 then
        return false, "TargetUnavailable"
    elseif interact:IsA("TouchTransmitter") then
        local ap = evInfo.AnchorPart
        if not ap or not ap:IsA("BasePart") or not ap:IsDescendantOf(Workspace) or not ap.CanTouch then
            return false, "TargetUnavailable"
        end
    end

    if not isPartOrModelVisible(evInfo.Object, interact) then
        return false, "TargetUnavailable"
    end

    local backpack = LocalPlayer and LocalPlayer:FindFirstChildOfClass("Backpack")

    local function countTotalTools()
        local total = 0
        if backpack and backpack.Parent then
            for _, c in ipairs(backpack:GetChildren()) do
                if c:IsA("Tool") then total += 1 end
            end
        end
        local curChar = LocalPlayer and LocalPlayer.Character or character
        if curChar and curChar.Parent then
            for _, c in ipairs(curChar:GetChildren()) do
                if c:IsA("Tool") then total += 1 end
            end
        end
        return total
    end

    local prevGuiCount = getBackpackGuiCount()
    local prevTotalTools = countTotalTools()

    local promptFired = false
    local verified = false
    local verifyReason = nil
    local connections = {}
    local origLOS, origMaxDist

    local function markVerified(reason)
        if not verified then
            verified = true
            verifyReason = reason
        end
    end

    local function cleanupResources()
        for i = #connections, 1, -1 do
            pcall(function() connections[i]:Disconnect() end)
            connections[i] = nil
        end
        if interact and interact.Parent and interact:IsA("ProximityPrompt") then
            pcall(function()
                if origLOS ~= nil then interact.RequiresLineOfSight = origLOS end
                if origMaxDist ~= nil then interact.MaxActivationDistance = origMaxDist end
            end)
        end
    end

    local okExec, execErr = pcall(function()
        table.insert(connections, evInfo.Object.AncestryChanged:Connect(function(_, newParent)
            if not newParent or not evInfo.Object:IsDescendantOf(Workspace) then
                markVerified("ObjectRemoved")
            end
        end))
        table.insert(connections, interact.AncestryChanged:Connect(function(_, newParent)
            if not newParent or not interact:IsDescendantOf(Workspace) then
                markVerified("InteractRemoved")
            end
        end))
        if interact:IsA("ProximityPrompt") then
            -- Triggered tek başına doğrulama DEĞİLDİR; yalnızca etkileşimin ateşlendiğini bildirir
            table.insert(connections, interact.Triggered:Connect(function(triggerPlayer)
                if not LocalPlayer or triggerPlayer == LocalPlayer then
                    promptFired = true
                end
            end))
            table.insert(connections, interact:GetPropertyChangedSignal("Enabled"):Connect(function()
                if not interact.Enabled then markVerified("PromptDisabled") end
            end))
        end
        if backpack then
            table.insert(connections, backpack.ChildAdded:Connect(function(child)
                if child:IsA("Tool") and countTotalTools() > prevTotalTools then
                    markVerified("BackpackItemAdded")
                end
            end))
        end
        if character then
            table.insert(connections, character.ChildAdded:Connect(function(child)
                if child:IsA("Tool") and countTotalTools() > prevTotalTools then
                    markVerified("CharToolAdded")
                end
            end))
        end

        local function checkVerifiedNow()
            local newGuiCount = getBackpackGuiCount()
            if prevGuiCount ~= nil and newGuiCount ~= nil and newGuiCount > prevGuiCount then
                markVerified("GuiCountIncreased")
                return true
            end
            if verified then return true end
            if countTotalTools() > prevTotalTools then
                markVerified("ToolCountIncreased")
                return true
            end
            if not interact:IsDescendantOf(Workspace) or (interact:IsA("ProximityPrompt") and not interact.Enabled) then
                markVerified("InteractGoneOrDisabled")
                return true
            end
            if not evInfo.Object:IsDescendantOf(Workspace) or not isPartOrModelVisible(evInfo.Object, interact) then
                markVerified("ObjectGoneOrHidden")
                return true
            end
            return false
        end

        local function waitForVerification(maxWait)
            local deadline = os.clock() + maxWait
            while os.clock() < deadline do
                if checkVerifiedNow() then return true end
                if not rootPart.Parent then break end
                task.wait(SCAN_CONFIG.VerifyPollStep)
            end
            return checkVerifiedNow()
        end

        if interact:IsA("ProximityPrompt") and interact:IsDescendantOf(Workspace) and interact.Enabled then
            local holdTime = tonumber(interact.HoldDuration) or 0

            pcall(function()
                origLOS = interact.RequiresLineOfSight
                origMaxDist = interact.MaxActivationDistance
                interact.RequiresLineOfSight = false
                interact.MaxActivationDistance = math.max(tonumber(origMaxDist) or 10, 18)
            end)

            local hasFirePrompt = typeof(fireproximityprompt) == "function"
            local stats = State.AI.TriggerStats
            local fireRate = stats.FireSuccess / (stats.FireSuccess + stats.FireFail + 1)
            local holdRate = stats.HoldSuccess / (stats.HoldSuccess + stats.HoldFail + 1)
            local preferFireFirst = hasFirePrompt and (fireRate >= holdRate - 0.15)

            local function tryFirePrompt()
                if not hasFirePrompt or not interact:IsDescendantOf(Workspace) or not interact.Enabled then
                    return false
                end
                promptFired = false
                pcall(function() fireproximityprompt(interact) end)
                if waitForVerification(SCAN_CONFIG.PrimaryTriggerWait) then
                    stats.FireSuccess += 1
                    return true
                end
                if promptFired and waitForVerification(0.28) then
                    stats.FireSuccess += 1
                    return true
                end
                stats.FireFail += 1
                return false
            end

            local function tryHoldPrompt()
                if not interact:IsDescendantOf(Workspace) or not interact.Enabled then
                    return false
                end
                pcall(function() interact:InputHoldBegin() end)
                local holdWait = holdTime > 0 and (holdTime + 0.16) or 0.15
                local earlyOk = waitForVerification(holdWait)
                pcall(function() interact:InputHoldEnd() end)
                if earlyOk or waitForVerification(0.28) then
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

        elseif interact:IsA("ClickDetector") and interact:IsDescendantOf(Workspace) then
            pcall(function()
                if typeof(fireclickdetector) == "function" then
                    fireclickdetector(interact)
                end
            end)
            waitForVerification(SCAN_CONFIG.VerifyMaxWait)

        elseif interact:IsA("TouchTransmitter") and evInfo.AnchorPart and evInfo.AnchorPart:IsA("BasePart") then
            if typeof(firetouchinterest) == "function" then
                pcall(function()
                    if rootPart.Parent and evInfo.AnchorPart:IsDescendantOf(Workspace) then
                        firetouchinterest(rootPart, evInfo.AnchorPart, 0)
                        task.wait(0.08)
                        if rootPart.Parent and evInfo.AnchorPart:IsDescendantOf(Workspace) then
                            firetouchinterest(rootPart, evInfo.AnchorPart, 1)
                        end
                    end
                end)
            else
                local savedCF = rootPart.CFrame
                pcall(function()
                    if rootPart.Parent and evInfo.AnchorPart:IsDescendantOf(Workspace) then
                        rootPart.CFrame = CFrame.new(evInfo.AnchorPart.Position + Vector3.new(0, 1.5, 0))
                        task.wait(0.12)
                        if rootPart and rootPart.Parent then rootPart.CFrame = savedCF end
                    end
                end)
            end
            waitForVerification(SCAN_CONFIG.VerifyMaxWait)
        end

        if not verified then
            waitForVerification(0.18)
        end

        -- Eğer HUD sayacı varsa ve nesne yok oldu ama HUD artmadıysa kısa bir replikasyon payı bekle
        if verified and prevGuiCount ~= nil and verifyReason ~= "GuiCountIncreased" then
            local waitEnd = os.clock() + 0.25
            while os.clock() < waitEnd do
                local gNow = getBackpackGuiCount()
                if gNow ~= nil and gNow > prevGuiCount then
                    verifyReason = "GuiCountIncreased"
                    break
                end
                task.wait(0.04)
            end
        end
    end)

    cleanupResources()
    if not okExec then
        warn("[EvidenceVerify] Hata:", execErr)
    end
    DetectiveAI.RecordInteractionOutcome(evInfo, verified, verifyReason)
    return verified, verifyReason
end

-- ==========================================
-- 9. KİLİTLENMEZ & HATA KORUMALI ANA DEVRİYE MOTORU
-- ==========================================
do
    local lastPatrolToggleAt = 0

    local function setPatrolButtonUI(running)
        if type(UI) == "table" and UI.ToggleBtn and UI.ToggleBtn.Parent then
            if running then
                UI.ToggleBtn.Text = "DEVRİYEYİ DURDUR"
                UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
            else
                UI.ToggleBtn.Text = "DEVRİYE VE TOPLAMAYI BAŞLAT"
                UI.ToggleBtn.BackgroundColor3 = Color3.fromRGB(44, 168, 96)
            end
        end
        safeUpdateFloatingIndicator()
    end

    local function isPatrolAlive(myToken)
        return genv.AutoDetective == true
            and State.PatrolToken == myToken
            and State.SessionToken == CURRENT_SESSION_TOKEN
    end

    local function collectSingleEvidence(targetEv, myToken)
        if not targetEv or not targetEv.Object or not targetEv.Object:IsDescendantOf(Workspace) then
            return false
        end
        if not targetEv.Interact or not targetEv.Interact:IsDescendantOf(Workspace) then
            return false
        end
        if not isPatrolAlive(myToken) then return false end

        local targetCF = getTargetCFrame(targetEv.AnchorPart) or getTargetCFrame(targetEv.Object) or targetEv.CFrame
        if not targetCF then return false end
        targetEv.CFrame = targetCF

        safeUpdateUIStatus("Kanıt alınıyor: " .. targetEv.Object.Name)
        local arrived = moveToCFrame(targetCF, nil, function()
            return isPatrolAlive(myToken)
        end)
        if not isPatrolAlive(myToken) then return false end

        if not arrived then
            DetectiveAI.RecordInteractionOutcome(targetEv, false, "MoveFailed")
            return false
        end

        if not targetEv.Object:IsDescendantOf(Workspace) or not targetEv.Interact:IsDescendantOf(Workspace) then
            return false
        end

        task.wait(0.12)
        if not isPatrolAlive(myToken) then return false end

        local collected = false
        local verifyReason = nil
        local retries = math.max(tonumber(CONFIG.RetryInteractCount) or 3, 1)

        for _ = 1, retries do
            if not isPatrolAlive(myToken) then break end
            if not targetEv.Object:IsDescendantOf(Workspace) or not targetEv.Interact:IsDescendantOf(Workspace) then
                break
            end

            local okVerify, reason = triggerAndVerifyEvidence(targetEv)
            if okVerify then
                collected = true
                verifyReason = reason
                break
            end
            if reason == "InvalidTarget" or reason == "NoInteract" or reason == "TargetUnavailable" then
                break
            end
            task.wait(0.12)
        end

        State.IsMovingOrInteracting = false

        if collected then
            local newCount, targetMax = State.EvidenceCounter.RegisterVerified(targetEv.Object, verifyReason)
            safeUpdateUIStatus(string.format("Doğrulandı (%d/%d): %s", newCount, targetMax or CONFIG.TargetEvidenceCount, targetEv.Object.Name))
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

        if reasonText then safeUpdateUIStatus(reasonText) end

        local oldThread = State.PatrolThread
        State.PatrolThread = nil
        if oldThread and oldThread ~= coroutine.running() then
            pcall(task.cancel, oldThread)
        end
    end

    function State.PatrolEngine.Start()
        if State.CooldownRefreshing and State.CooldownEngine and typeof(State.CooldownEngine.Stop) == "function" then
            pcall(State.CooldownEngine.Stop, nil)
        end

        RuntimeCache.ActiveMoveToken += 1
        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end

        local oldThread = State.PatrolThread
        State.PatrolThread = nil
        if oldThread and oldThread ~= coroutine.running() then
            pcall(task.cancel, oldThread)
        end

        State.PatrolToken = (State.PatrolToken or 0) + 1
        local myToken = State.PatrolToken
        genv.AutoDetective = true
        State.LoopRunning = true
        State.IsMovingOrInteracting = false
        setPatrolButtonUI(true)
        safeUpdateUIStatus("Devriye başlatılıyor...")

        State.PatrolThread = task.spawn(function()
            local consecutiveErrors = 0
            local consecutiveDepositFails = 0

            while isPatrolAlive(myToken) do
                local okTick, tickErr = pcall(function()
                    local _, rootPart = getCharacterParts()
                    if not rootPart then
                        safeUpdateUIStatus("Karakter bekleniyor...")
                        task.wait(0.5)
                        return
                    end

                    local currentCount, targetCount = syncBackpackGuiCounter()
                    local curNum = tonumber(currentCount) or 0
                    local targetNum = math.max(tonumber(targetCount) or tonumber(CONFIG.TargetEvidenceCount) or 5, 1)

                    if curNum >= targetNum then
                        safeUpdateUIStatus("Hedef kanıt tamamlandı, tekneye teslim ediliyor...")
                        local deposited = safeDepositEvidenceAtBoat(true)
                        if deposited then
                            consecutiveDepositFails = 0
                            task.wait(0.8)
                        else
                            consecutiveDepositFails += 1
                            task.wait(math.min(1.2 * consecutiveDepositFails, 5.0))
                        end
                        return
                    end
                    consecutiveDepositFails = 0

                    -- 1) Öncelikli aktif kanıt kontrolü (global + yakın çevre)
                    local activeList = scanForActiveEvidences(nil, nil)
                    if #activeList > 0 then
                        collectSingleEvidence(activeList[1], myToken)
                        task.wait(0.18)
                        return
                    end

                    -- 2) Oda listesi boşsa oluştur
                    if #State.PatrolZones == 0 then
                        if State.AI.IsBuildingZones then
                            safeUpdateUIStatus("Oda taraması tamamlanıyor...")
                            task.wait(0.3)
                            return
                        else
                            buildPatrolZones()
                        end
                    end

                    -- 3) AI UCB1 + Isı Yayılımı ile sıradaki odaya devriye
                    if #State.PatrolZones > 0 then
                        local liveBoatCF = (State.BoatEngine and typeof(State.BoatEngine.GetLiveDepositCFrame) == "function")
                            and State.BoatEngine.GetLiveDepositCFrame()
                            or nil
                        local boatPos = liveBoatCF and liveBoatCF.Position or nil
                        local zone = DetectiveAI.SelectNextPatrolZone(
                            rootPart.Position,
                            boatPos,
                            DetectiveAI.GetInventoryFillRatio()
                        )

                        if not zone then
                            local idx = tonumber(State.CurrentZoneIndex) or 1
                            if idx < 1 or idx > #State.PatrolZones then
                                idx = 1
                            end
                            zone = State.PatrolZones[idx]
                            State.CurrentZoneIndex = idx + 1
                        end

                        if not zone then
                            task.wait(0.3)
                            return
                        end

                        safeUpdateUIZone(string.format("AI Devriye: %s (%d oda)", zone.Name, #State.PatrolZones))
                        safeUpdateUIStatus("Oda taranıyor: " .. zone.Name)

                        local arrived = DetectiveAI.MoveToZone(zone, nil, function()
                            return isPatrolAlive(myToken)
                        end)
                        State.IsMovingOrInteracting = false
                        if not isPatrolAlive(myToken) then return end

                        if arrived then
                            task.wait(0.38)
                            if not isPatrolAlive(myToken) then return end

                            local zoneStat = DetectiveAI.GetOrCreateZoneStat(zone.Key)
                            local prevLastVisited = zoneStat.LastVisited
                            local roomEvidences = scanForActiveEvidences(zone.Position, CONFIG.ZoneScanRadius or 65)
                            local collectedInZone = 0

                            for _, ev in ipairs(roomEvidences) do
                                if not isPatrolAlive(myToken) then break end
                                local cNow, cTarget = syncBackpackGuiCounter()
                                if (tonumber(cNow) or 0) >= math.max(tonumber(cTarget) or tonumber(CONFIG.TargetEvidenceCount) or 5, 1) then
                                    break
                                end
                                if ev and ev.Object and ev.Object:IsDescendantOf(Workspace) then
                                    safeUpdateUIStatus("Odada kanıt bulundu: " .. ev.Object.Name)
                                    if collectSingleEvidence(ev, myToken) then
                                        collectedInZone += 1
                                    end
                                    task.wait(0.14)
                                end
                            end

                            -- RecordInteractionOutcome bu odayı zaten güncellemediyse gerçek sonuçla tek sefer kaydet
                            if isPatrolAlive(myToken) and zoneStat.LastVisited == prevLastVisited then
                                DetectiveAI.RecordZoneVisit(zone, collectedInZone)
                            end
                        end
                    else
                        State.IsMovingOrInteracting = false
                        safeUpdateUIStatus("Kanıt ve oda bekleniyor...")
                        task.wait(0.6)
                    end
                end)

                if not okTick then
                    consecutiveErrors += 1
                    warn("[PatrolLoop] Kurtarılan hata:", tickErr)
                    State.IsMovingOrInteracting = false
                    restoreCharacterCollision()
                    safeUpdateUIStatus("Hata toparlandı, devam ediliyor...")
                    task.wait(math.min(0.4 * consecutiveErrors, 2.0))
                else
                    consecutiveErrors = 0
                    task.wait(0.14)
                end
            end

            if State.PatrolToken == myToken and State.SessionToken == CURRENT_SESSION_TOKEN then
                State.LoopRunning = false
                State.PatrolThread = nil
                State.IsMovingOrInteracting = false
                restoreCharacterCollision()
                if State.ActiveTween then
                    pcall(function() State.ActiveTween:Cancel() end)
                    State.ActiveTween = nil
                end
                setPatrolButtonUI(false)
                safeUpdateUIStatus("Durduruldu.")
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
-- 10. GLOBAL UYUMLULUK BAĞLANTILARI VE OTURUM AÇILIŞI
-- ==========================================
isDepositPrompt = State.BoatEngine.IsDepositPrompt
scanAndMemorizeBoatDeposit = State.BoatEngine.ScanBoat
verifyBoatDeposit = State.BoatEngine.VerifyBoat
goToBoat = State.BoatEngine.GoToBoat
depositEvidenceAtBoat = State.BoatEngine.DepositAtBoat
sealManualBoatDepositPoint = State.BoatEngine.SealManualPoint

genv.isDepositPrompt = isDepositPrompt
genv.scanAndMemorizeBoatDeposit = scanAndMemorizeBoatDeposit
genv.verifyBoatDeposit = verifyBoatDeposit
genv.goToBoat = goToBoat
genv.depositEvidenceAtBoat = depositEvidenceAtBoat
genv.sealManualBoatDepositPoint = sealManualBoatDepositPoint
genv.syncBackpackGuiCounter = syncBackpackGuiCounter
_G.syncBackpackGuiCounter = syncBackpackGuiCounter

task.spawn(function()
    if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
    pcall(DetectiveAI.LoadMemoryFromStorage)
    if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
    pcall(syncBackpackGuiCounter)
    if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
    pcall(buildPatrolZones)
end)

-- ==========================================
-- 11. MOBİL UYUMLU ARAYÜZ (GUI) OLUŞTURMA (V7 - SEKMELİ & ÇEKİRDEK UYUMLU)
-- ==========================================
if genv.SGX_ActiveScreenGui and genv.SGX_ActiveScreenGui.Parent then
    pcall(function() genv.SGX_ActiveScreenGui:Destroy() end)
end

UI = {}
State.UI = UI

local UIState = {
    ZoneText = "Taranıyor...",
    BoatText = "Taranıyor...",
    CounterSource = "Doğrulanan",
    ActiveTab = "Main",
    CloseArmedUntil = 0,
}

local uiSessionToken = CURRENT_SESSION_TOKEN

ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SGX_DetectiveV370_" .. tostring(math.random(1000, 9999))
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
UI.ScreenGui = ScreenGui
genv.SGX_ActiveScreenGui = ScreenGui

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
            local lp = LocalPlayer or Players.LocalPlayer
            gui.Parent = lp:WaitForChild("PlayerGui")
        end
    end

    mountGui(ScreenGui)
end

do
    local PANEL_BASE_W = 312
    local PANEL_BASE_H = 314

    local function getGuiAreaSize()
        if ScreenGui and ScreenGui.AbsoluteSize.X > 0 and ScreenGui.AbsoluteSize.Y > 0 then
            return ScreenGui.AbsoluteSize
        end
        local cam = Workspace.CurrentCamera
        if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
            return cam.ViewportSize
        end
        return Vector2.new(800, 400)
    end

    local function clampObjectToScreen(guiObj, desiredX, desiredY, pad)
        local margin = pad or 6
        local area = getGuiAreaSize()
        local w = guiObj.AbsoluteSize.X > 0 and guiObj.AbsoluteSize.X or guiObj.Size.X.Offset
        local h = guiObj.AbsoluteSize.Y > 0 and guiObj.AbsoluteSize.Y or guiObj.Size.Y.Offset
        local maxX = math.max(margin, area.X - w - margin)
        local maxY = math.max(margin, area.Y - h - margin)
        local cx = math.clamp(desiredX, margin, maxX)
        local cy = math.clamp(desiredY, margin, maxY)
        guiObj.Position = UDim2.fromOffset(math.floor(cx + 0.5), math.floor(cy + 0.5))
    end

    -- Başparmak dostu yüzen aç/kapat butonu + canlı sayaç rozeti
    local FloatingBtn = Instance.new("TextButton")
    FloatingBtn.Name = "SGX_FloatBtn"
    FloatingBtn.Size = UDim2.fromOffset(52, 52)
    FloatingBtn.Position = UDim2.new(0, 12, 0.5, -26)
    FloatingBtn.BackgroundColor3 = Color3.fromRGB(22, 24, 32)
    FloatingBtn.Text = ""
    FloatingBtn.AutoButtonColor = false
    FloatingBtn.Active = true
    FloatingBtn.ZIndex = 20
    FloatingBtn.Parent = ScreenGui
    Instance.new("UICorner", FloatingBtn).CornerRadius = UDim.new(1, 0)

    local FloatStroke = Instance.new("UIStroke")
    FloatStroke.Color = Color3.fromRGB(235, 64, 90)
    FloatStroke.Thickness = 2
    FloatStroke.Parent = FloatingBtn

    local FloatTitle = Instance.new("TextLabel")
    FloatTitle.Size = UDim2.new(1, 0, 0, 20)
    FloatTitle.Position = UDim2.new(0, 0, 0, 8)
    FloatTitle.BackgroundTransparency = 1
    FloatTitle.Text = "SGX"
    FloatTitle.TextColor3 = Color3.fromRGB(235, 64, 90)
    FloatTitle.Font = Enum.Font.GothamBold
    FloatTitle.TextSize = 13
    FloatTitle.ZIndex = 21
    FloatTitle.Parent = FloatingBtn

    local FloatBadge = Instance.new("TextLabel")
    FloatBadge.Size = UDim2.new(1, -6, 0, 14)
    FloatBadge.Position = UDim2.new(0, 3, 0, 29)
    FloatBadge.BackgroundTransparency = 1
    FloatBadge.Text = string.format("%d/%d", State.CurrentCollected or 0, CONFIG.TargetEvidenceCount or 5)
    FloatBadge.TextColor3 = Color3.fromRGB(255, 208, 95)
    FloatBadge.Font = Enum.Font.GothamBold
    FloatBadge.TextSize = 10
    FloatBadge.ZIndex = 21
    FloatBadge.Parent = FloatingBtn

    UI.FloatingBtn = FloatingBtn
    UI.FloatStroke = FloatStroke
    UI.FloatTitle = FloatTitle
    UI.FloatBadge = FloatBadge

    -- Ana Mobil Panel
    local MainFrame = Instance.new("Frame")
    MainFrame.Name = "SGX_MainFrame"
    MainFrame.Size = UDim2.fromOffset(PANEL_BASE_W, PANEL_BASE_H)
    MainFrame.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
    MainFrame.BorderSizePixel = 0
    MainFrame.Active = true
    MainFrame.Visible = true
    MainFrame.Parent = ScreenGui
    Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 12)

    local MainStroke = Instance.new("UIStroke")
    MainStroke.Color = Color3.fromRGB(235, 64, 90)
    MainStroke.Thickness = 1.6
    MainStroke.Parent = MainFrame

    local MainScale = Instance.new("UIScale")
    MainScale.Scale = 1
    MainScale.Parent = MainFrame

    UI.MainFrame = MainFrame
    UI.MainScale = MainScale

    local function updateResponsiveLayout(recenter)
        if not MainFrame or not MainFrame.Parent then return end
        local area = getGuiAreaSize()
        local scaleX = (area.X - 16) / PANEL_BASE_W
        local scaleY = (area.Y - 16) / PANEL_BASE_H
        MainScale.Scale = math.clamp(math.min(scaleX, scaleY, 1.0), 0.72, 1.0)

        local scaledW = PANEL_BASE_W * MainScale.Scale
        local scaledH = PANEL_BASE_H * MainScale.Scale

        if recenter then
            local cx = math.max(8, (area.X - scaledW) * 0.5)
            local cy = math.max(8, (area.Y - scaledH) * 0.5)
            MainFrame.Position = UDim2.fromOffset(math.floor(cx + 0.5), math.floor(cy + 0.5))
        else
            local localPos = MainFrame.AbsolutePosition - ScreenGui.AbsolutePosition
            clampObjectToScreen(MainFrame, localPos.X, localPos.Y, 6)
        end

        if FloatingBtn and FloatingBtn.Parent then
            local fLocal = FloatingBtn.AbsolutePosition - ScreenGui.AbsolutePosition
            clampObjectToScreen(FloatingBtn, fLocal.X, fLocal.Y, 6)
        end
    end

    -- Ortak mobil + masaüstü dokunmatik sürükleme yöneticisi (sıfır bağlantı sızıntısı)
    local function attachDragBehavior(handle, targetObj, dragThreshold, onTap)
        local active = false
        local moved = false
        local activeInput = nil
        local startInputPos = Vector2.zero
        local startLocalPos = Vector2.zero

        table.insert(State.Connections, handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                active = true
                moved = false
                activeInput = input
                startInputPos = Vector2.new(input.Position.X, input.Position.Y)
                local abs = targetObj.AbsolutePosition - ScreenGui.AbsolutePosition
                startLocalPos = Vector2.new(abs.X, abs.Y)
            end
        end))

        table.insert(State.Connections, UserInputService.InputChanged:Connect(function(input)
            if not active or not activeInput then return end
            local isSameTouch = (input == activeInput)
            local isMouseMove = (activeInput.UserInputType == Enum.UserInputType.MouseButton1
                and input.UserInputType == Enum.UserInputType.MouseMovement)
            if not (isSameTouch or isMouseMove) then return end

            local curPos = Vector2.new(input.Position.X, input.Position.Y)
            local delta = curPos - startInputPos
            if not moved and delta.Magnitude >= (dragThreshold or 8) then
                moved = true
            end
            if moved then
                clampObjectToScreen(targetObj, startLocalPos.X + delta.X, startLocalPos.Y + delta.Y, 6)
            end
        end))

        table.insert(State.Connections, UserInputService.InputEnded:Connect(function(input)
            if not active or input ~= activeInput then return end
            active = false
            activeInput = nil
            if not moved and typeof(onTap) == "function" then
                onTap()
            end
        end))
    end

    attachDragBehavior(FloatingBtn, FloatingBtn, 10, function()
        MainFrame.Visible = not MainFrame.Visible
        if MainFrame.Visible then
            updateResponsiveLayout(false)
        end
    end)

    -- Üst Başlık Çubuğu (38px, kolay tutma ve büyük butonlar)
    local TopBar = Instance.new("Frame")
    TopBar.Size = UDim2.new(1, 0, 0, 38)
    TopBar.BackgroundColor3 = Color3.fromRGB(26, 29, 38)
    TopBar.BorderSizePixel = 0
    TopBar.Active = true
    TopBar.Parent = MainFrame
    Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 12)

    local TopBarMask = Instance.new("Frame")
    TopBarMask.Size = UDim2.new(1, 0, 0, 10)
    TopBarMask.Position = UDim2.new(0, 0, 1, -10)
    TopBarMask.BackgroundColor3 = Color3.fromRGB(26, 29, 38)
    TopBarMask.BorderSizePixel = 0
    TopBarMask.Parent = TopBar

    local TitleLabel = Instance.new("TextLabel")
    TitleLabel.Size = UDim2.new(1, -88, 1, 0)
    TitleLabel.Position = UDim2.new(0, 12, 0, 0)
    TitleLabel.BackgroundTransparency = 1
    TitleLabel.Text = "SGX Dedektif V3.7"
    TitleLabel.TextColor3 = Color3.fromRGB(248, 250, 255)
    TitleLabel.Font = Enum.Font.GothamBold
    TitleLabel.TextSize = 13
    TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
    TitleLabel.TextTruncate = Enum.TextTruncate.AtEnd
    TitleLabel.Parent = TopBar

    local MinBtn = Instance.new("TextButton")
    MinBtn.Size = UDim2.fromOffset(30, 28)
    MinBtn.Position = UDim2.new(1, -72, 0, 5)
    MinBtn.BackgroundColor3 = Color3.fromRGB(54, 108, 192)
    MinBtn.Text = "—"
    MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    MinBtn.Font = Enum.Font.GothamBold
    MinBtn.TextSize = 14
    MinBtn.Parent = TopBar
    Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 7)
    UI.MinBtn = MinBtn

    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Size = UDim2.fromOffset(30, 28)
    CloseBtn.Position = UDim2.new(1, -36, 0, 5)
    CloseBtn.BackgroundColor3 = Color3.fromRGB(200, 52, 72)
    CloseBtn.Text = "X"
    CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    CloseBtn.Font = Enum.Font.GothamBold
    CloseBtn.TextSize = 13
    CloseBtn.Parent = TopBar
    Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 7)
    UI.CloseBtn = CloseBtn

    attachDragBehavior(TopBar, MainFrame, 4, nil)

    -- Sabit Kompakt Özet Kartı (Durum + Kanıt Sayacı + Bölge/Tekne)
    local StatusBox = Instance.new("Frame")
    StatusBox.Size = UDim2.new(1, -20, 0, 62)
    StatusBox.Position = UDim2.new(0, 10, 0, 44)
    StatusBox.BackgroundColor3 = Color3.fromRGB(24, 27, 36)
    StatusBox.BorderSizePixel = 0
    StatusBox.Parent = MainFrame
    Instance.new("UICorner", StatusBox).CornerRadius = UDim.new(0, 9)

    local CounterLabel = Instance.new("TextLabel")
    CounterLabel.Size = UDim2.new(1, -14, 0, 20)
    CounterLabel.Position = UDim2.new(0, 8, 0, 4)
    CounterLabel.BackgroundTransparency = 1
    CounterLabel.Text = string.format("Kanıt: %d / %d (Doğrulanan)", State.CurrentCollected or 0, CONFIG.TargetEvidenceCount or 5)
    CounterLabel.TextColor3 = Color3.fromRGB(255, 208, 90)
    CounterLabel.Font = Enum.Font.GothamBold
    CounterLabel.TextSize = 12
    CounterLabel.TextXAlignment = Enum.TextXAlignment.Left
    CounterLabel.TextTruncate = Enum.TextTruncate.AtEnd
    CounterLabel.Parent = StatusBox
    UI.CounterLabel = CounterLabel

    local StatusLabel = Instance.new("TextLabel")
    StatusLabel.Size = UDim2.new(1, -14, 0, 18)
    StatusLabel.Position = UDim2.new(0, 8, 0, 24)
    StatusLabel.BackgroundTransparency = 1
    StatusLabel.Text = "Durum: Hazır"
    StatusLabel.TextColor3 = Color3.fromRGB(208, 218, 235)
    StatusLabel.Font = Enum.Font.GothamMedium
    StatusLabel.TextSize = 11
    StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
    StatusLabel.TextTruncate = Enum.TextTruncate.AtEnd
    StatusLabel.Parent = StatusBox
    UI.StatusLabel = StatusLabel

    local ZoneLabel = Instance.new("TextLabel")
    ZoneLabel.Size = UDim2.new(1, -14, 0, 16)
    ZoneLabel.Position = UDim2.new(0, 8, 0, 43)
    ZoneLabel.BackgroundTransparency = 1
    ZoneLabel.Text = "Bölge: Taranıyor... | Tekne: Taranıyor..."
    ZoneLabel.TextColor3 = Color3.fromRGB(130, 200, 255)
    ZoneLabel.Font = Enum.Font.Gotham
    ZoneLabel.TextSize = 10
    ZoneLabel.TextXAlignment = Enum.TextXAlignment.Left
    ZoneLabel.TextTruncate = Enum.TextTruncate.AtEnd
    ZoneLabel.Parent = StatusBox
    UI.ZoneLabel = ZoneLabel

    -- 3 Büyük Dokunmatik Sekme Çubuğu
    local TabBar = Instance.new("Frame")
    TabBar.Size = UDim2.new(1, -20, 0, 32)
    TabBar.Position = UDim2.new(0, 10, 0, 112)
    TabBar.BackgroundColor3 = Color3.fromRGB(22, 25, 34)
    TabBar.BorderSizePixel = 0
    TabBar.Parent = MainFrame
    Instance.new("UICorner", TabBar).CornerRadius = UDim.new(0, 9)

    local tabLayout = Instance.new("UIListLayout")
    tabLayout.FillDirection = Enum.FillDirection.Horizontal
    tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    tabLayout.Padding = UDim.new(0, 4)
    tabLayout.Parent = TabBar

    local tabPad = Instance.new("UIPadding")
    tabPad.PaddingLeft = UDim.new(0, 4)
    tabPad.PaddingRight = UDim.new(0, 4)
    tabPad.Parent = TabBar

    -- Kaydırılabilir İçerik Kapsayıcısı (küçük telefonlarda taşma korumalı)
    local ContentHost = Instance.new("Frame")
    ContentHost.Size = UDim2.new(1, -20, 1, -158)
    ContentHost.Position = UDim2.new(0, 10, 0, 150)
    ContentHost.BackgroundTransparency = 1
    ContentHost.ClipsDescendants = true
    ContentHost.Parent = MainFrame

    local TabButtons = {}
    local TabPages = {}

    local function createTabPage(key, label)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(1 / 3, -3, 0, 26)
        btn.BackgroundColor3 = Color3.fromRGB(32, 36, 48)
        btn.Text = label
        btn.TextColor3 = Color3.fromRGB(185, 195, 215)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 11
        btn.AutoButtonColor = false
        btn.Parent = TabBar
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

        local page = Instance.new("ScrollingFrame")
        page.Name = "Page_" .. key
        page.Size = UDim2.new(1, 0, 1, 0)
        page.CanvasSize = UDim2.new(0, 0, 0, 0)
        page.AutomaticCanvasSize = Enum.AutomaticSize.Y
        page.ScrollBarThickness = 3
        page.ScrollBarImageColor3 = Color3.fromRGB(95, 105, 130)
        page.BackgroundTransparency = 1
        page.BorderSizePixel = 0
        page.Visible = false
        page.Parent = ContentHost

        local pageLayout = Instance.new("UIListLayout")
        pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
        pageLayout.Padding = UDim.new(0, 8)
        pageLayout.Parent = page

        TabButtons[key] = btn
        TabPages[key] = page
        return btn, page
    end

    local function selectTab(key)
        UIState.ActiveTab = key
        for k, page in pairs(TabPages) do
            local isSel = (k == key)
            page.Visible = isSel
            local btn = TabButtons[k]
            if btn then
                btn.BackgroundColor3 = isSel
                    and Color3.fromRGB(235, 64, 90)
                    or Color3.fromRGB(30, 34, 46)
                btn.TextColor3 = isSel
                    and Color3.fromRGB(255, 255, 255)
                    or Color3.fromRGB(175, 185, 205)
            end
        end
    end

    local tabBtnMain, pageMain = createTabPage("Main", "Ana")
    local tabBtnBoat, pageBoat = createTabPage("Boat", "Tekne")
    local tabBtnSettings, pageSettings = createTabPage("Settings", "Ayarlar")
    UI.TabButtons = TabButtons
    UI.TabPages = TabPages

    table.insert(State.Connections, tabBtnMain.MouseButton1Click:Connect(function() selectTab("Main") end))
    table.insert(State.Connections, tabBtnBoat.MouseButton1Click:Connect(function() selectTab("Boat") end))
    table.insert(State.Connections, tabBtnSettings.MouseButton1Click:Connect(function() selectTab("Settings") end))

    local function makeRow(parent, height, order)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, height)
        row.BackgroundTransparency = 1
        row.LayoutOrder = order
        row.Parent = parent
        return row
    end

    local function makeBtn(props)
        local btn = Instance.new("TextButton")
        btn.Size = props.Size
        btn.Position = props.Position or UDim2.new(0, 0, 0, 0)
        btn.LayoutOrder = props.LayoutOrder or 0
        btn.BackgroundColor3 = props.Color
        btn.Text = props.Text
        btn.TextColor3 = props.TextColor or Color3.fromRGB(255, 255, 255)
        btn.Font = props.Font or Enum.Font.GothamBold
        btn.TextSize = props.TextSize or 12
        btn.TextWrapped = true
        btn.AutoButtonColor = true
        btn.Parent = props.Parent
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, props.Radius or 9)
        return btn
    end

    -- ==========================================
    -- SEKME 1: ANA (Sık Kullanılan Büyük Butonlar)
    -- ==========================================
    UI.ToggleBtn = makeBtn({
        Parent = pageMain,
        LayoutOrder = 1,
        Size = UDim2.new(1, 0, 0, 44),
        Color = Color3.fromRGB(44, 168, 96),
        Text = "DEVRİYE VE TOPLAMAYI BAŞLAT",
        TextSize = 13,
        Radius = 10,
    })

    local mainRow2 = makeRow(pageMain, 42, 2)
    UI.GoBoatBtn = makeBtn({
        Parent = mainRow2,
        Size = UDim2.new(0.5, -4, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Color = Color3.fromRGB(54, 114, 202),
        Text = "Tekneye Teslim Et",
        TextSize = 11,
    })

    UI.CooldownBtn = makeBtn({
        Parent = mainRow2,
        Size = UDim2.new(0.5, -4, 1, 0),
        Position = UDim2.new(0.5, 4, 0, 0),
        Color = Color3.fromRGB(130, 78, 205),
        Text = "Cooldown Tazele (AI)",
        TextSize = 11,
    })

    UI.LearnBtn = makeBtn({
        Parent = pageMain,
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 38),
        Color = Color3.fromRGB(172, 98, 46),
        Text = "Yakındaki Kanıtı Öğren (AI)",
        TextSize = 12,
    })

    -- ==========================================
    -- SEKME 2: TEKNE & SAYAÇ YÖNETİMİ
    -- ==========================================
    local boatRow1 = makeRow(pageBoat, 40, 1)
    UI.GoToBoatOnlyBtn = makeBtn({
        Parent = boatRow1,
        Size = UDim2.new(0.5, -4, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Color = Color3.fromRGB(48, 102, 175),
        Text = "Tekneye Git",
        TextSize = 12,
    })

    UI.VerifyBoatBtn = makeBtn({
        Parent = boatRow1,
        Size = UDim2.new(0.5, -4, 1, 0),
        Position = UDim2.new(0.5, 4, 0, 0),
        Color = Color3.fromRGB(40, 130, 165),
        Text = "Tekneyi Doğrula",
        TextSize = 12,
    })

    UI.SaveBoatBtn = makeBtn({
        Parent = pageBoat,
        LayoutOrder = 2,
        Size = UDim2.new(1, 0, 0, 40),
        Color = Color3.fromRGB(32, 138, 145),
        Text = "Tekne / Deposit Konumu Kaydet",
        TextSize = 12,
    })

    local boatRow3 = makeRow(pageBoat, 38, 3)
    UI.MinusBtn = makeBtn({
        Parent = boatRow3,
        Size = UDim2.new(0.24, -4, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Color = Color3.fromRGB(52, 57, 72),
        Text = "-1",
        TextSize = 13,
    })

    UI.PlusBtn = makeBtn({
        Parent = boatRow3,
        Size = UDim2.new(0.24, -4, 1, 0),
        Position = UDim2.new(0.24, 2, 0, 0),
        Color = Color3.fromRGB(52, 57, 72),
        Text = "+1",
        TextSize = 13,
    })

    UI.SyncCountBtn = makeBtn({
        Parent = boatRow3,
        Size = UDim2.new(0.52, -4, 1, 0),
        Position = UDim2.new(0.48, 4, 0, 0),
        Color = Color3.fromRGB(70, 78, 98),
        Text = "Sayacı Eşitle (HUD)",
        TextSize = 11,
    })

    -- ==========================================
    -- SEKME 3: AYARLAR, BÖLGE & AI TELEMETRİ
    -- ==========================================
    local setRow1 = makeRow(pageSettings, 38, 1)
    UI.ModeBtn = makeBtn({
        Parent = setRow1,
        Size = UDim2.new(0.58, -4, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Color = Color3.fromRGB(44, 49, 63),
        Text = (CONFIG.MovementMode == "Teleport") and "Mod: Teleport" or "Mod: Tween (Akıcı)",
        TextColor3 = Color3.fromRGB(230, 235, 245),
        Font = Enum.Font.GothamMedium,
        TextSize = 11,
    })

    UI.NoclipBtn = makeBtn({
        Parent = setRow1,
        Size = UDim2.new(0.42, -4, 1, 0),
        Position = UDim2.new(0.58, 4, 0, 0),
        Color = CONFIG.NoclipOnMove and Color3.fromRGB(46, 145, 95) or Color3.fromRGB(120, 55, 65),
        Text = CONFIG.NoclipOnMove and "Noclip: AÇIK" or "Noclip: KAPALI",
        TextSize = 11,
    })

    local setRow2 = makeRow(pageSettings, 38, 2)
    UI.AddZoneBtn = makeBtn({
        Parent = setRow2,
        Size = UDim2.new(0.5, -4, 1, 0),
        Position = UDim2.new(0, 0, 0, 0),
        Color = Color3.fromRGB(55, 110, 175),
        Text = "+ Bölge Ekle",
        TextSize = 11,
    })

    UI.SaveElevatorBtn = makeBtn({
        Parent = setRow2,
        Size = UDim2.new(0.5, -4, 1, 0),
        Position = UDim2.new(0.5, 4, 0, 0),
        Color = Color3.fromRGB(84, 66, 128),
        Text = "Asansör Kaydet",
        TextSize = 11,
    })

    UI.RebuildZonesBtn = makeBtn({
        Parent = pageSettings,
        LayoutOrder = 3,
        Size = UDim2.new(1, 0, 0, 36),
        Color = Color3.fromRGB(65, 55, 85),
        Text = "Odaları ve Tekneyi Yeniden Tara",
        TextColor3 = Color3.fromRGB(235, 235, 245),
        Font = Enum.Font.GothamMedium,
        TextSize = 11,
    })

    local TelemetryLabel = Instance.new("TextLabel")
    TelemetryLabel.Size = UDim2.new(1, 0, 0, 22)
    TelemetryLabel.LayoutOrder = 4
    TelemetryLabel.BackgroundColor3 = Color3.fromRGB(24, 27, 36)
    TelemetryLabel.Text = "AI: Auto | 0 İmza | 0 Oda | Asansör: 0"
    TelemetryLabel.TextColor3 = Color3.fromRGB(150, 162, 188)
    TelemetryLabel.Font = Enum.Font.Gotham
    TelemetryLabel.TextSize = 10
    TelemetryLabel.TextTruncate = Enum.TextTruncate.AtEnd
    TelemetryLabel.Parent = pageSettings
    Instance.new("UICorner", TelemetryLabel).CornerRadius = UDim.new(0, 7)
    UI.TelemetryLabel = TelemetryLabel

    selectTab("Main")
    task.defer(function()
        updateResponsiveLayout(true)
    end)

    -- Ekran döndürme / boyut değişiminde mobil ölçeği ve konumu koru
    local camConn = nil
    local function bindViewportResize()
        if camConn then
            pcall(function() camConn:Disconnect() end)
            camConn = nil
        end
        local cam = Workspace.CurrentCamera
        if cam then
            camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
                updateResponsiveLayout(false)
            end)
            table.insert(State.Connections, camConn)
        end
    end

    bindViewportResize()
    table.insert(State.Connections, Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindViewportResize))
end

-- ==========================================
-- 12. GLOBAL UI GÜNCELLEME FONKSİYONLARI
-- (Çekirdek motor tarafından doğrudan çağrılır)
-- ==========================================
local function countDictKeys(tbl)
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(tbl) do n += 1 end
    return n
end

function updateUIStatus(text)
    if type(UI) == "table" and UI.StatusLabel and UI.StatusLabel.Parent then
        UI.StatusLabel.Text = "Durum: " .. tostring(text)
    end
end

function updateUIZone(text)
    if text ~= nil then
        local clean = tostring(text)
        -- Çekirdekten "| Tekne: ..." eki geldiyse çift yazımı önle
        local stripped = string.match(clean, "^(.-)%s*|%s*Tekne:")
        UIState.ZoneText = stripped or clean
    end
    if type(UI) == "table" and UI.ZoneLabel and UI.ZoneLabel.Parent then
        UI.ZoneLabel.Text = "Bölge: " .. UIState.ZoneText .. " | Tekne: " .. UIState.BoatText
    end
end

function updateUIBoat(text)
    if text ~= nil then
        UIState.BoatText = tostring(text)
    end
    if type(UI) == "table" and UI.ZoneLabel and UI.ZoneLabel.Parent then
        UI.ZoneLabel.Text = "Bölge: " .. UIState.ZoneText .. " | Tekne: " .. UIState.BoatText
    end
end

function updateUICounter(count, sourceTag)
    local val = math.max(0, math.floor(tonumber(count) or 0))
    State.CurrentCollected = val
    if sourceTag then
        UIState.CounterSource = tostring(sourceTag)
    end
    local target = tonumber(CONFIG.TargetEvidenceCount) or 5
    if type(UI) == "table" and UI.CounterLabel and UI.CounterLabel.Parent then
        UI.CounterLabel.Text = string.format(
            "Kanıt: %d / %d (%s)",
            val, target, UIState.CounterSource
        )
    end
    if type(UI) == "table" and UI.FloatBadge and UI.FloatBadge.Parent then
        UI.FloatBadge.Text = string.format("%d/%d", val, target)
    end
end

function updateAITelemetry()
    if not (type(UI) == "table" and UI.TelemetryLabel and UI.TelemetryLabel.Parent) then return end
    local profileName = "Auto"
    if State.AI and State.AI.Engine and typeof(State.AI.Engine.GetActiveProfile) == "function" then
        local ok, _, activeName = pcall(State.AI.Engine.GetActiveProfile)
        if ok and activeName then profileName = activeName end
    end
    local sigCount = countDictKeys(State.LearnedEvidenceNames)
        + countDictKeys(State.LearnedMeshIds)
        + countDictKeys(State.LearnedPromptTexts)
    local zoneCount = #(State.PatrolZones or {})
    local cdStages = countDictKeys(State.CooldownMemory and State.CooldownMemory.LearnedStages)
    UI.TelemetryLabel.Text = string.format(
        "AI: %s | %d İmza | %d Oda | Asansör: %d",
        profileName, sigCount, zoneCount, cdStages
    )
end

function updateFloatingIndicator()
    if not (type(UI) == "table" and UI.FloatingBtn and UI.FloatingBtn.Parent) then return end
    local accent
    if State.CooldownRefreshing then
        accent = Color3.fromRGB(155, 95, 235)
    elseif genv.AutoDetective or State.LoopRunning then
        accent = Color3.fromRGB(48, 195, 110)
    else
        accent = Color3.fromRGB(235, 64, 90)
    end
    if UI.FloatTitle and UI.FloatTitle.Parent then
        UI.FloatTitle.TextColor3 = accent
    end
    if UI.FloatStroke and UI.FloatStroke.Parent then
        UI.FloatStroke.Color = accent
    end
end

-- ==========================================
-- 13. BUTON BAĞLANTILARI VE TEMİZLİK (V7)
-- ==========================================
genv.DetectiveCleanup = function()
    State.SessionToken = (State.SessionToken or 0) + 1
    State.BoatWatcherActive = false

    if State.PatrolEngine and typeof(State.PatrolEngine.Stop) == "function" then
        pcall(State.PatrolEngine.Stop, nil)
    else
        genv.AutoDetective = false
        State.LoopRunning = false
    end

    if State.CooldownEngine and typeof(State.CooldownEngine.Stop) == "function" then
        pcall(State.CooldownEngine.Stop, nil)
    end

    if State.AI and State.AI.Engine and typeof(State.AI.Engine.Cleanup) == "function" then
        pcall(State.AI.Engine.Cleanup)
    end

    State.IsMovingOrInteracting = false
    if State.ActiveTween then
        pcall(function() State.ActiveTween:Cancel() end)
        State.ActiveTween = nil
    end
    pcall(restoreCharacterCollision)

    if type(State.Connections) == "table" then
        for k, conn in pairs(State.Connections) do
            pcall(function() conn:Disconnect() end)
            State.Connections[k] = nil
        end
    end

    if type(State.CharConns) == "table" then
        for i = #State.CharConns, 1, -1 do
            pcall(function() State.CharConns[i]:Disconnect() end)
            State.CharConns[i] = nil
        end
    end

    if ScreenGui and ScreenGui.Parent then
        pcall(function() ScreenGui:Destroy() end)
    end
    if genv.SGX_ActiveScreenGui == ScreenGui then
        genv.SGX_ActiveScreenGui = nil
    end
    State.UI = nil
end

table.insert(State.Connections, UI.MinBtn.MouseButton1Click:Connect(function()
    UI.MainFrame.Visible = false
end))

-- Mobilde yanlışlıkla kapatmayı önleyen 2 dokunuşlu X onayı
table.insert(State.Connections, UI.CloseBtn.MouseButton1Click:Connect(function()
    local now = os.clock()
    if now <= UIState.CloseArmedUntil then
        genv.DetectiveCleanup()
        return
    end
    UIState.CloseArmedUntil = now + 2.5
    UI.CloseBtn.Text = "?"
    UI.CloseBtn.BackgroundColor3 = Color3.fromRGB(235, 130, 40)
    updateUIStatus("Kapatmak için X (?) butonuna tekrar dokunun.")
    task.delay(2.5, function()
        if State.SessionToken == uiSessionToken and os.clock() >= UIState.CloseArmedUntil then
            if UI and UI.CloseBtn and UI.CloseBtn.Parent then
                UI.CloseBtn.Text = "X"
                UI.CloseBtn.BackgroundColor3 = Color3.fromRGB(200, 52, 72)
            end
        end
    end)
end))

table.insert(State.Connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and input.KeyCode == Enum.KeyCode.RightControl then
        if UI and UI.MainFrame and UI.MainFrame.Parent then
            UI.MainFrame.Visible = not UI.MainFrame.Visible
        end
    end
end))

-- Ana Devriye & Toplama Butonu (doğrudan PatrolEngine'e bağlı)
table.insert(State.Connections, UI.ToggleBtn.MouseButton1Click:Connect(function()
    if State.PatrolEngine and typeof(State.PatrolEngine.Toggle) == "function" then
        local ok, err = pcall(State.PatrolEngine.Toggle)
        if not ok then
            warn("[ToggleBtn] Hata:", err)
            updateUIStatus("Devriye hatası: " .. tostring(err))
        end
    else
        updateUIStatus("PatrolEngine hazır değil!")
    end
end))

-- Hareket Modu & Noclip
table.insert(State.Connections, UI.ModeBtn.MouseButton1Click:Connect(function()
    if CONFIG.MovementMode == "Tween" then
        CONFIG.MovementMode = "Teleport"
        UI.ModeBtn.Text = "Mod: Teleport"
    else
        CONFIG.MovementMode = "Tween"
        UI.ModeBtn.Text = "Mod: Tween (Akıcı)"
    end
end))

table.insert(State.Connections, UI.NoclipBtn.MouseButton1Click:Connect(function()
    CONFIG.NoclipOnMove = not CONFIG.NoclipOnMove
    if not CONFIG.NoclipOnMove then
        pcall(restoreCharacterCollision)
    end
    UI.NoclipBtn.Text = CONFIG.NoclipOnMove and "Noclip: AÇIK" or "Noclip: KAPALI"
    UI.NoclipBtn.BackgroundColor3 = CONFIG.NoclipOnMove
        and Color3.fromRGB(46, 145, 95)
        or Color3.fromRGB(120, 55, 65)
end))

-- Özel Bölge Ekleme (AI grafiği ve istatistikleriyle senkron)
table.insert(State.Connections, UI.AddZoneBtn.MouseButton1Click:Connect(function()
    local getParts = State.Shared and State.Shared.GetCharParts
    local _, rootPart = (typeof(getParts) == "function") and getParts() or nil
    if not rootPart then
        updateUIStatus("Karakter hazır değil, bölge eklenemedi.")
        return
    end

    local zoneName = "ÖzelBölge #" .. tostring(#State.CustomZones + 1)
    local engine = State.AI and State.AI.Engine
    local zoneKey = (engine and typeof(engine.MakeZoneKey) == "function")
        and engine.MakeZoneKey(zoneName, rootPart.Position)
        or ("custom_" .. tostring(#State.CustomZones + 1))

    local newZone = {
        Key = zoneKey,
        Name = zoneName,
        Position = rootPart.Position,
        IsCustom = true,
        Density = 1,
    }

    table.insert(State.CustomZones, newZone)
    table.insert(State.PatrolZones, 1, newZone)
    State.CurrentZoneIndex = 1

    if engine then
        if typeof(engine.GetOrCreateZoneStat) == "function" then
            pcall(engine.GetOrCreateZoneStat, zoneKey)
        end
        State.AI.ZoneGraphVersion = (State.AI.ZoneGraphVersion or 0) + 1
        if typeof(engine.RebuildZoneNeighbors) == "function" then
            pcall(engine.RebuildZoneNeighbors)
        end
    end

    updateUIZone(string.format("%s eklendi (%d oda)", zoneName, #State.PatrolZones))
    updateAITelemetry()
    updateUIStatus("Bulunduğunuz konum devriye rotasına eklendi!")
end))

-- Yakındaki Kanıtı Öğren
table.insert(State.Connections, UI.LearnBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        local ok, err = pcall(learnNearbyEvidences)
        if not ok then
            warn("[LearnBtn] Hata:", err)
            updateUIStatus("Öğrenme hatası: " .. tostring(err))
        else
            updateAITelemetry()
        end
    end)
end))

-- Doğrulanmış Sayaç Butonları (-1 / +1 / HUD Eşitle)
table.insert(State.Connections, UI.MinusBtn.MouseButton1Click:Connect(function()
    local nextVal = math.max(0, (State.CurrentCollected or 0) - 1)
    State.VerifiedCollected = nextVal
    updateUICounter(nextVal, "Manuel")
end))

table.insert(State.Connections, UI.PlusBtn.MouseButton1Click:Connect(function()
    local nextVal = (State.CurrentCollected or 0) + 1
    State.VerifiedCollected = nextVal
    updateUICounter(nextVal, "Manuel")
    if nextVal >= (CONFIG.TargetEvidenceCount or 5) then
        task.spawn(function()
            safeDepositEvidenceAtBoat(false)
        end)
    end
end))

table.insert(State.Connections, UI.SyncCountBtn.MouseButton1Click:Connect(function()
    if not (State.EvidenceCounter and typeof(State.EvidenceCounter.Sync) == "function") then
        updateUIStatus("Sayaç motoru hazır değil.")
        return
    end
    local ok, cur, maxVal, src = pcall(State.EvidenceCounter.Sync)
    if not ok then
        updateUIStatus("Sayaç eşitleme hatası.")
        return
    end
    local srcLabel = (src == "HUD" and "HUD")
        or (src == "Stat" and "Stat")
        or "Doğrulanan"
    updateUICounter(cur, srcLabel)
    updateUIStatus(string.format("Sayaç eşitlendi: %d / %d (%s)", cur or 0, maxVal or CONFIG.TargetEvidenceCount, srcLabel))
end))

-- Tekne Butonları: Teslim Et / Doğrula / Sadece Git / Kaydet
table.insert(State.Connections, UI.GoBoatBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        safeDepositEvidenceAtBoat(false)
    end)
end))

table.insert(State.Connections, UI.VerifyBoatBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        updateUIStatus("Tekne doğrulanıyor...")
        local valid, info = safeVerifyBoat(true)
        if valid and type(info) == "table" then
            local interactTag = info.HasInteract and "Teslimat noktası aktif" or "Konum hazır"
            local distTag = (info.Distance and info.Distance >= 0) and (tostring(info.Distance) .. "m") or "?"
            updateUIStatus(string.format("Tekne doğrulandı (%s, %s)", distTag, interactTag))
        else
            updateUIStatus("Tekne doğrulanamadı! Tekneye binin veya konum kaydedin.")
        end
    end)
end))

table.insert(State.Connections, UI.GoToBoatOnlyBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        local arrived = safeGoToBoat(nil)
        if arrived then
            updateUIStatus("Tekneye ulaşıldı.")
        else
            updateUIStatus("Tekneye gidilemedi.")
        end
    end)
end))

table.insert(State.Connections, UI.SaveBoatBtn.MouseButton1Click:Connect(function()
    safeSealManualBoatDepositPoint()
end))

-- Oda / Bölge & Tekne Yeniden Tarama (UI thread'ini kilitlemez)
table.insert(State.Connections, UI.RebuildZonesBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        updateUIStatus("Odalar ve tekne yeniden taranıyor...")
        if not BoatMemory.ManualLocked then
            BoatMemory.BoatModel = nil
            BoatMemory.RefPart = nil
            BoatMemory.DepositPrompt = nil
            BoatMemory.DepositPart = nil
            BoatMemory.DepositTouchPart = nil
            BoatMemory.DepositCFrame = nil
            BoatMemory.RelativeOffset = nil
            BoatMemory.SpawnPart = nil
            BoatMemory.SpawnRelativeOffset = nil
            BoatMemory.Verified = false
            updateUIBoat("Taranıyor...")
        end

        table.clear(State.TempBlacklist)
        table.clear(State.CollectedCache)
        State.CurrentZoneIndex = 1

        pcall(buildPatrolZones)
        local boatValid = safeVerifyBoat(true)

        if BoatMemory.ManualLocked then
            updateUIStatus(string.format("%d oda tarandı (Kayıtlı tekne korundu).", #State.PatrolZones))
        elseif boatValid then
            updateUIStatus(string.format("%d oda tarandı ve tekne doğrulandı!", #State.PatrolZones))
        else
            updateUIStatus(string.format("%d oda tarandı (Tekne henüz bulunamadı).", #State.PatrolZones))
        end
        updateAITelemetry()
    end)
end))

-- Cooldown & Asansör Kaydet
table.insert(State.Connections, UI.CooldownBtn.MouseButton1Click:Connect(function()
    if not (State.CooldownEngine and typeof(State.CooldownEngine.Start) == "function") then
        updateUIStatus("CooldownEngine hazır değil.")
        return
    end
    local ok, err = pcall(State.CooldownEngine.Start)
    if not ok then
        warn("[CooldownBtn] Hata:", err)
        if typeof(State.CooldownEngine.Stop) == "function" then
            pcall(State.CooldownEngine.Stop, "Buton hatası: " .. tostring(err))
        end
    end
end))

table.insert(State.Connections, UI.SaveElevatorBtn.MouseButton1Click:Connect(function()
    if State.CooldownEngine and typeof(State.CooldownEngine.SaveCurrentElevatorPoint) == "function" then
        pcall(State.CooldownEngine.SaveCurrentElevatorPoint)
        updateAITelemetry()
    else
        updateUIStatus("CooldownEngine hazır değil.")
    end
end))

-- Açılış Senkronizasyonu (GUI kurulduğu anda güncel durumu yansıt, Bölüm 10 ile çakışmaz)
task.spawn(function()
    if State.SessionToken ~= uiSessionToken or not ScreenGui or not ScreenGui.Parent then return end

    if State.EvidenceCounter and typeof(State.EvidenceCounter.Sync) == "function" then
        local ok, cur, _, src = pcall(State.EvidenceCounter.Sync)
        if ok then
            updateUICounter(cur, (src == "HUD" and "HUD") or (src == "Stat" and "Stat") or "Doğrulanan")
        end
    end

    if State.SessionToken ~= uiSessionToken then return end
    safeVerifyBoat(false)

    if #State.PatrolZones == 0 and not State.AI.IsBuildingZones then
        pcall(buildPatrolZones)
    elseif #State.PatrolZones > 0 then
        updateUIZone(string.format("%d Oda (AI Aktif)", #State.PatrolZones))
    end

    updateAITelemetry()
    updateFloatingIndicator()
end)
