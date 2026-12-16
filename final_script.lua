-- ============================================================================
-- SGX Detective — Otomatik Paketlenmiş Tek Dosya Script (scripts/build.sh)
-- Kaynak Dosyalar (9 modül):
--   00_config_state.lua
--   01_helpers.lua
--   02a_evidence_scanner.lua
--   02b_boat_engine.lua
--   02c_ai_engine.lua
--   02d_cooldown_ai.lua
--   02e_patrol_zones.lua
--   03_ui.lua
--   04_bootstrap.lua
-- ============================================================================

-- ============================================================================
-- [MODULE: 00_config_state.lua]
-- ============================================================================
-- ==========================================
-- 00. BAŞLATMA, SERVİSLER, CONFIG VE MERKEZİ STATE
-- (Tek Dosya Birleştirme: Tüm üst düzey local değişkenler burada toplanır)
-- ==========================================
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local genv = (typeof(getgenv) == "function" and getgenv()) or {}
local Services = {}
local Config = {}
local State = {}
local BoatMemory = {}
local Connections = {}
local RuntimeCache = {}
local Constants = {}
local Helpers = {}
local Core = {}
local UI = {}
local CURRENT_SESSION_TOKEN = 1

do
    -- 1) Önceki oturumdan kalan tüm motor, bağlantı ve arayüzü temizle
    if typeof(genv.DetectiveCleanup) == "function" then
        pcall(genv.DetectiveCleanup)
    end

    local prevState = (type(genv.State) == "table" and genv.State) or nil

    local prevSessionToken = 0
    local prevPatrolToken = 0
    local prevCooldownToken = 0

    if type(prevState) == "table" then
        prevSessionToken = tonumber(prevState.SessionToken) or 0
        prevPatrolToken = tonumber(prevState.PatrolToken) or 0
        prevCooldownToken = tonumber(prevState.CooldownToken) or 0

        -- DetectiveCleanup çalışmadıysa veya yarım kaldıysa eski oturum kaynaklarını zorla durdur
        prevState.SessionToken = prevSessionToken + 1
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

        if type(prevState.ActiveTempConns) == "table" then
            for k, entry in pairs(prevState.ActiveTempConns) do
                local conn = (type(entry) == "table" and entry.Conn) or entry
                if conn and typeof(conn) ~= "table" then
                    pcall(function() conn:Disconnect() end)
                elseif typeof(k) ~= "number" and typeof(k) ~= "string" then
                    pcall(function() k:Disconnect() end)
                end
                prevState.ActiveTempConns[k] = nil
            end
        end

        if prevState.CooldownHeldPrompt and prevState.CooldownHeldPrompt.Parent then
            pcall(function() prevState.CooldownHeldPrompt:InputHoldEnd() end)
        end
        prevState.CooldownHeldPrompt = nil

        if type(prevState.ActivePromptRestores) == "table" then
            for prompt, entry in pairs(prevState.ActivePromptRestores) do
                if type(entry) == "table" then
                    local targetPrompt = entry.Prompt or prompt
                    if targetPrompt and targetPrompt.Parent then
                        pcall(function()
                            if entry.OrigLOS ~= nil then targetPrompt.RequiresLineOfSight = entry.OrigLOS end
                            if entry.OrigMaxDist ~= nil then targetPrompt.MaxActivationDistance = entry.OrigMaxDist end
                        end)
                    end
                end
                prevState.ActivePromptRestores[prompt] = nil
            end
        end

        if type(prevState.AI) == "table" then
            prevState.AI.IsBuildingZones = false
            prevState.AI.ZoneBuildOwnerThread = nil
            prevState.AI.IsRebuildingZones = false
            prevState.AI.RebuildOwnerThread = nil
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

        if prevState.BoatWatcherThread and prevState.BoatWatcherThread ~= curThread then
            pcall(task.cancel, prevState.BoatWatcherThread)
        end
        prevState.BoatWatcherThread = nil

        if prevState.BootstrapThread and prevState.BootstrapThread ~= curThread then
            pcall(task.cancel, prevState.BootstrapThread)
        end
        prevState.BootstrapThread = nil
    end

    if genv.SGX_ActiveScreenGui and genv.SGX_ActiveScreenGui.Parent then
        pcall(function() genv.SGX_ActiveScreenGui:Destroy() end)
    end
    genv.SGX_ActiveScreenGui = nil

    CURRENT_SESSION_TOKEN = prevSessionToken + 1

    -- 2) Servisleri güvenli şekilde al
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

    Services.Players = getService("Players", false)
    Services.Workspace = getService("Workspace", false)
    Services.TweenService = getService("TweenService", false)
    Services.RunService = getService("RunService", false)
    Services.UserInputService = getService("UserInputService", false)
    Services.VirtualUser = getService("VirtualUser", true)
    Services.HttpService = getService("HttpService", false)
    Services.ReplicatedStorage = getService("ReplicatedStorage", false)
    Services.CoreGui = getService("CoreGui", true)

    local localPlayer = Services.Players and Services.Players.LocalPlayer or nil
    while Services.Players and not localPlayer do
        Services.Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
        localPlayer = Services.Players.LocalPlayer
    end
    Services.LocalPlayer = localPlayer

    local function makeWeakKeyTable()
        return setmetatable({}, { __mode = "k" })
    end
    Helpers.MakeWeakKeyTable = makeWeakKeyTable

    -- 3) Ayarlar (Config) - Bölüm 0 aktif değerleri + Dengeli-Sıkı doğrulama anahtarları
    genv.AutoDetective = false

    local defaultConfig = {
        -- Hedef ve hareket ayarları
        TargetEvidenceCount = 8,
        MovementMode = "Tween", -- "Tween" | "Teleport"
        TweenSpeed = 75,
        ZoneScanRadius = 95,
        MaxUnknownPropSize = 6.5,
        RetryInteractCount = 3,
        NoclipOnMove = true,
        OffsetDistance = Vector3.new(0, 1.2, 1.2),

        -- Faz 2 Dengeli-Sıkı doğrulama ve öğrenme koruma ayarları
        StrictCounterVerification = true,
        CounterReplicationGrace = 0.35,
        PickupFallbackMinAIScore = 0,
        PickupFallbackMaxSize = 4.5,
        LearnFromFallbackWithoutCounter = false,
        FalsePositiveBackoffSeconds = 45,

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
        BoatDebugLog = true,
        BoatSeatSafeRadius = 4.2,
        BoatPromptApproachMargin = 1.5,
    }

    for k, v in pairs(defaultConfig) do
        Config[k] = v
    end

    genv.CONFIG = Config

    -- 4) Merkezi Durum (State)
    State.SessionToken = CURRENT_SESSION_TOKEN
    State.Connections = Connections
    State.CharConns = {}
    State.CooldownTempConns = {}
    State.ActiveTempConns = {}
    State.ActivePromptRestores = {}
    State.PatrolZones = {}
    State.CustomZones = {}

    -- Kanıt öğrenme ve doğrulama önbellekleri
    State.LearnedEvidenceNames = {}
    State.LearnedMeshIds = {}
    State.LearnedPromptTexts = {}
    State.ForceWhitelistObjects = makeWeakKeyTable()
    State.TempBlacklist = makeWeakKeyTable()
    State.CollectedCache = makeWeakKeyTable()
    State.CountedEvidenceObjects = makeWeakKeyTable()

    -- Sayaç ve devriye durumu
    State.CurrentCollected = 0
    State.VerifiedCollected = 0
    State.CounterSource = "Internal"
    State.CurrentZoneIndex = 1
    State.LoopRunning = false
    State.PatrolToken = prevPatrolToken + 1
    State.PatrolThread = nil
    State.IsMovingOrInteracting = false
    State.WasNoclipping = false
    State.ActiveTween = nil

    -- Cooldown durumu
    State.CooldownRefreshing = false
    State.CooldownToken = prevCooldownToken + 1
    State.CooldownThread = nil
    State.CooldownHeldPrompt = nil
    State.CooldownMemory = {
        DormsDoorCF = nil,
        DormsEntryDir = nil,
        ElevatorPanelOffset = nil,
        LearnedStages = {},
    }

    -- Alt motor ve UI konteynerleri (tek seferde ortak referansla oluşturulur)
    Core.EvidenceCounter = {}
    Core.Boat = {}
    Core.AI = {}
    Core.Cooldown = {}
    Core.Patrol = {}

    State.Shared = {}
    State.BoatEngine = Core.Boat
    State.EvidenceCounter = Core.EvidenceCounter
    State.PatrolEngine = Core.Patrol
    State.CooldownEngine = Core.Cooldown
    State.BoatWatcherActive = true
    State.BoatWatcherThread = nil
    State.BootstrapThread = nil
    State.UI = UI

    -- Detective AI çekirdek durumu
    State.AI = {
        Engine = Core.AI,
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
        ZoneBuildOwnerThread = nil,
        IsRebuildingZones = false,
        RebuildOwnerThread = nil,
        LastGlobalDecay = os.time(),
        SessionStartTime = os.time(),
        MatchProfile = "Auto",
        SaveDirty = false,
        SaveScheduled = false,
        LastSaveTime = 0,
        StorageAdapter = nil,
        FalsePositiveCount = 0,
        TriggerStats = {
            FireSuccess = 1,
            FireFail = 0,
            HoldSuccess = 1,
            HoldFail = 0,
        },
    }

    genv.State = State

    -- 5) Tekne Hafızası
    BoatMemory.BoatModel = nil
    BoatMemory.RefPart = nil
    BoatMemory.DepositPrompt = nil
    BoatMemory.DepositPart = nil
    BoatMemory.DepositTouchPart = nil
    BoatMemory.DepositCFrame = nil
    BoatMemory.RelativeOffset = nil
    BoatMemory.SpawnPart = nil
    BoatMemory.SpawnRelativeOffset = nil
    BoatMemory.CapturedSpawnCF = nil
    BoatMemory.CapturedSpawnOffset = nil
    BoatMemory.LearnedSternOffset = nil
    BoatMemory.Verified = false
    BoatMemory.VerifiedAt = 0
    BoatMemory.ManualLocked = false
    BoatMemory.LastDetectSource = nil
    BoatMemory.DepositPromptPos = nil
    BoatMemory.DepositPromptRelativeOffset = nil
    BoatMemory.LastDebugTrace = nil

    genv.BoatMemory = BoatMemory

    -- 6) Çalışma Zamanı Önbelleği (Weak key tabloları)
    RuntimeCache.CompiledKeywords = makeWeakKeyTable()
    RuntimeCache.MeshIds = makeWeakKeyTable()
    RuntimeCache.SavedCollision = makeWeakKeyTable()
    RuntimeCache.CharParts = {}
    RuntimeCache.CharConns = {}
    RuntimeCache.CounterLabel = nil
    RuntimeCache.CounterLabelScore = -1
    RuntimeCache.CounterLabelStrong = false
    RuntimeCache.LastGuiScanAt = 0
    RuntimeCache.LastWeakUpgradeAt = 0
    RuntimeCache.CounterValueObj = nil
    RuntimeCache.ActiveMoveToken = 0

    -- 7) Sabitler
    Constants.AI_CONFIG = {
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

    Constants.SCAN_CONFIG = {
        LocalSpatialThreshold = 160,
        VerifyMaxWait = 0.65,
        VerifyPollStep = 0.03,
        PrimaryTriggerWait = 0.35,
        VerticalWeight = 2.4,
        MinAIScoreForAccept = 32,
        BackoffSteps = { 8, 25, 90 },
    }

    Constants.MAP_CONTAINER_KEYWORDS = {
        "map", "building", "level", "rooms", "interior", "exterior",
        "facility", "island", "floor", "wall", "room", "dorm", "dorms",
    }

    Constants.PICKUP_ACTION_KEYWORDS = {
        "collect", "take", "pick up", "pickup", "grab", "search", "inspect",
        "investigate", "examine", "gather", "claim", "evidence", "clue",
        "topla", "al", "incele", "kanıt", "kanit", "ipucu",
    }

    Constants.GENERIC_DELIVERY_BOAT_NAMES = {
        deliverzone = true,
        dropoff = true,
    }
end

-- ============================================================================
-- [MODULE: 01_helpers.lua]
-- ============================================================================
-- ==========================================
-- 01. YARDIMCILAR, KARAKTER/NOCLIP VE BİRLEŞİK HAREKET MOTORU
-- ==========================================
do
    local Players = Services.Players
    local Workspace = Services.Workspace
    local TweenService = Services.TweenService
    local RunService = Services.RunService
    local VirtualUser = Services.VirtualUser

    local function getLocalPlayer()
        local lp = Services.LocalPlayer or (Players and Players.LocalPlayer)
        if lp and not Services.LocalPlayer then
            Services.LocalPlayer = lp
        end
        return lp
    end

    -- ==========================================
    -- GÜVENLİ UI KÖPRÜLERİ
    -- ==========================================
    function Helpers.SafeUIStatus(msg)
        if UI and typeof(UI.UpdateStatus) == "function" then
            pcall(UI.UpdateStatus, msg)
        end
    end

    function Helpers.SafeUIBoat(msg)
        if UI and typeof(UI.UpdateBoat) == "function" then
            pcall(UI.UpdateBoat, msg)
        end
    end

    function Helpers.SafeUICounter(val, sourceTag)
        local num = math.max(0, math.floor(tonumber(val) or 0))
        State.CurrentCollected = num
        if UI and typeof(UI.UpdateCounter) == "function" then
            pcall(UI.UpdateCounter, num, sourceTag or State.CounterSource)
        end
    end

    function Helpers.SafeUIZone(msg)
        if UI and typeof(UI.UpdateZone) == "function" then
            pcall(UI.UpdateZone, msg)
        end
    end

    function Helpers.SafeUITelemetry()
        if UI and typeof(UI.UpdateAITelemetry) == "function" then
            pcall(UI.UpdateAITelemetry)
        end
    end

    function Helpers.SafeUIFloating()
        if UI and typeof(UI.UpdateFloatingIndicator) == "function" then
            pcall(UI.UpdateFloatingIndicator)
        end
    end

    function Helpers.SafeUIPatrolState(running)
        if UI and typeof(UI.SetPatrolRunning) == "function" then
            pcall(UI.SetPatrolRunning, running == true)
        end
        Helpers.SafeUIFloating()
    end

    function Helpers.SafeUICooldownState(running)
        if UI and typeof(UI.SetCooldownRunning) == "function" then
            pcall(UI.SetCooldownRunning, running == true)
        end
        Helpers.SafeUIFloating()
    end

    -- ==========================================
    -- GÜVENLİ TEKNE MOTORU SARMALAYICILARI
    -- ==========================================
    function Helpers.SafeIsDepositPrompt(prompt, strict)
        local boat = Core.Boat or State.BoatEngine
        if boat and typeof(boat.IsDepositPrompt) == "function" then
            local ok, res = pcall(boat.IsDepositPrompt, prompt, strict)
            if ok then return res == true end
        end
        return false
    end

    function Helpers.SafeScanBoat(forceMapScan)
        local boat = Core.Boat or State.BoatEngine
        if boat and typeof(boat.ScanBoat) == "function" then
            local ok, res = pcall(boat.ScanBoat, forceMapScan == true)
            if ok then return res end
        end
        return false
    end

    function Helpers.SafeVerifyBoat(forceRescan)
        local boat = Core.Boat or State.BoatEngine
        if boat and typeof(boat.VerifyBoat) == "function" then
            local ok, valid, info = pcall(boat.VerifyBoat, forceRescan)
            if ok then return valid == true, info end
        end
        return false, "BoatEngine hazır değil"
    end

    function Helpers.SafeGoToBoat(checkAliveFn)
        local boat = Core.Boat or State.BoatEngine
        if boat and typeof(boat.GoToBoat) == "function" then
            local ok, arrived, cf = pcall(boat.GoToBoat, checkAliveFn)
            if ok then return arrived == true, cf end
        end
        return false, nil
    end

    function Helpers.SafeDepositAtBoat(fromAutoLoop)
        local boat = Core.Boat or State.BoatEngine
        if boat and typeof(boat.DepositAtBoat) == "function" then
            local ok, res, extra = pcall(boat.DepositAtBoat, fromAutoLoop == true)
            if not ok then
                warn("[DepositBoat] Hata:", res)
                return false, res
            end
            return res == true, extra
        end
        return false, "BoatEngine.DepositAtBoat tanımlı değil"
    end

    function Helpers.SafeSealManualBoatPoint()
        local boat = Core.Boat or State.BoatEngine
        if boat and typeof(boat.SealManualPoint) == "function" then
            local ok, res = pcall(boat.SealManualPoint)
            if not ok then
                warn("[SaveBoat] Hata:", res)
                return false
            end
            return res == true
        end
        return false
    end

    -- ==========================================
    -- THREAD SAHİPLİKLİ GEÇİCİ BAĞLANTI VE PROMPT GERİ YÜKLEME TAKİBİ
    -- (task.cancel durumunda dahi sıfır sızıntı ve prompt özelliği kurtarma)
    -- ==========================================
    function Helpers.TrackTempConn(conn, ownerThread)
        if not conn then return nil end
        if type(State.ActiveTempConns) ~= "table" then
            State.ActiveTempConns = {}
        end
        State.ActiveTempConns[conn] = {
            Conn = conn,
            Owner = ownerThread or coroutine.running(),
        }
        return conn
    end

    function Helpers.UntrackTempConn(conn)
        if not conn then return end
        if type(State.ActiveTempConns) == "table" then
            State.ActiveTempConns[conn] = nil
        end
        pcall(function() conn:Disconnect() end)
    end

    function Helpers.TrackPromptRestore(prompt, origLOS, origMaxDist, ownerThread)
        if not prompt then return end
        if type(State.ActivePromptRestores) ~= "table" then
            State.ActivePromptRestores = {}
        end
        local existing = State.ActivePromptRestores[prompt]
        if existing then
            existing.Owner = ownerThread or coroutine.running()
            return
        end
        State.ActivePromptRestores[prompt] = {
            Prompt = prompt,
            OrigLOS = origLOS,
            OrigMaxDist = origMaxDist,
            Owner = ownerThread or coroutine.running(),
        }
    end

    function Helpers.RestoreTrackedPrompt(prompt)
        if not prompt then return end
        local entry = type(State.ActivePromptRestores) == "table" and State.ActivePromptRestores[prompt] or nil
        if type(State.ActivePromptRestores) == "table" then
            State.ActivePromptRestores[prompt] = nil
        end
        if entry then
            local targetPrompt = entry.Prompt or prompt
            if targetPrompt and targetPrompt.Parent then
                if targetPrompt:IsA("ProximityPrompt") then
                    pcall(function() targetPrompt:InputHoldEnd() end)
                end
                pcall(function()
                    if entry.OrigLOS ~= nil then targetPrompt.RequiresLineOfSight = entry.OrigLOS end
                    if entry.OrigMaxDist ~= nil then targetPrompt.MaxActivationDistance = entry.OrigMaxDist end
                end)
            end
        end
    end

    function Helpers.CleanupOwnerResources(targetThread)
        if type(State.ActiveTempConns) == "table" then
            for key, entry in pairs(State.ActiveTempConns) do
                local conn = (type(entry) == "table" and entry.Conn) or key
                local owner = (type(entry) == "table" and entry.Owner) or nil
                if targetThread == nil or owner == targetThread then
                    State.ActiveTempConns[key] = nil
                    if conn then
                        pcall(function() conn:Disconnect() end)
                    end
                end
            end
        end

        if type(State.ActivePromptRestores) == "table" then
            for prompt, entry in pairs(State.ActivePromptRestores) do
                if type(entry) == "table" and (targetThread == nil or entry.Owner == targetThread) then
                    State.ActivePromptRestores[prompt] = nil
                    local targetPrompt = entry.Prompt or prompt
                    if targetPrompt and targetPrompt.Parent then
                        if targetPrompt:IsA("ProximityPrompt") then
                            pcall(function() targetPrompt:InputHoldEnd() end)
                        end
                        pcall(function()
                            if entry.OrigLOS ~= nil then targetPrompt.RequiresLineOfSight = entry.OrigLOS end
                            if entry.OrigMaxDist ~= nil then targetPrompt.MaxActivationDistance = entry.OrigMaxDist end
                        end)
                    end
                end
            end
        end
    end

    -- ==========================================
    -- KARAKTER, ÇARPIŞMA VE NOCLIP YARDIMCILARI
    -- ==========================================
    function Helpers.RebuildCharacterPartsCache(character)
        table.clear(RuntimeCache.CharParts)
        table.clear(RuntimeCache.SavedCollision)
        if not character then return end

        for _, desc in ipairs(character:GetDescendants()) do
            if desc:IsA("BasePart") then
                table.insert(RuntimeCache.CharParts, desc)
            end
        end
    end

    function Helpers.RestoreCharacterCollision()
        local lp = getLocalPlayer()
        local character = lp and lp.Character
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

    function Helpers.DisconnectCharListeners()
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

    function Helpers.BindCharacterListeners(character)
        Helpers.DisconnectCharListeners()
        State.CharConns = {}

        Helpers.RebuildCharacterPartsCache(character)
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

    function Helpers.GetCharacterParts()
        local lp = getLocalPlayer()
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

    function Helpers.ForceClearSeatState(humanoid, rootPart)
        if not humanoid then return false end
        local seatPart = humanoid.SeatPart
        if not (humanoid.Sit or seatPart) then
            return false
        end
        pcall(function()
            if seatPart and seatPart.Parent then
                for _, child in ipairs(seatPart:GetChildren()) do
                    if child.Name == "SeatWeld" and (child:IsA("Weld") or child:IsA("WeldConstraint") or child:IsA("JointInstance")) then
                        pcall(function() child:Destroy() end)
                    end
                end
            end
            local char = humanoid.Parent
            if char and char.Parent then
                for _, desc in ipairs(char:GetDescendants()) do
                    if desc.Name == "SeatWeld" and (desc:IsA("Weld") or desc:IsA("WeldConstraint") or desc:IsA("JointInstance")) then
                        pcall(function() desc:Destroy() end)
                    end
                end
            end
            humanoid.Sit = false
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end)
        if rootPart and rootPart.Parent then
            pcall(function()
                rootPart.AssemblyLinearVelocity = Vector3.zero
                rootPart.AssemblyAngularVelocity = Vector3.zero
            end)
        end
        return true
    end

    function Helpers.UnseatCharacter(humanoid, rootPart)
        if humanoid and (humanoid.Sit or humanoid.SeatPart) then
            Helpers.ForceClearSeatState(humanoid, rootPart)
            task.wait(0.14)
            if humanoid.Parent and (humanoid.Sit or humanoid.SeatPart) then
                Helpers.ForceClearSeatState(humanoid, rootPart)
            end
            if rootPart and rootPart.Parent then
                pcall(function()
                    rootPart.CFrame = rootPart.CFrame + Vector3.new(0, 2.2, 0)
                    rootPart.AssemblyLinearVelocity = Vector3.zero
                    rootPart.AssemblyAngularVelocity = Vector3.zero
                end)
            end
            task.wait(0.08)
        end
    end

    -- ==========================================
    -- KELİME EŞLEME, GEOMETRİ VE TARAMA YARDIMCILARI
    -- ==========================================
    function Helpers.IsWordByte(byteVal)
        if not byteVal then return false end
        return (byteVal >= 48 and byteVal <= 57)
            or (byteVal >= 65 and byteVal <= 90)
            or (byteVal >= 97 and byteVal <= 122)
            or byteVal == 95
            or byteVal >= 128
    end

    function Helpers.MatchesKeyword(text, keywordList)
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
                    if not Helpers.IsWordByte(prevByte) and not Helpers.IsWordByte(nextByte) then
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

    function Helpers.IsGenericObjectName(name)
        if not name or name == "" then return true end
        local lower = string.lower(tostring(name))
        local generic = Config.GenericObjectNames
        if type(generic) ~= "table" then return false end
        if generic[lower] == true then return true end
        for _, v in ipairs(generic) do
            if type(v) == "string" and string.lower(v) == lower then
                return true
            end
        end
        return false
    end

    function Helpers.GetSafeLookCFrame(fromPos, targetPos)
        if not targetPos then return CFrame.new(fromPos) end
        local flatTarget = Vector3.new(targetPos.X, fromPos.Y, targetPos.Z)
        if (flatTarget - fromPos).Magnitude < 0.05 then
            return CFrame.new(fromPos)
        end
        return CFrame.lookAt(fromPos, flatTarget)
    end

    function Helpers.IsPlayerCharacterDescendant(obj)
        local current = obj
        while current and current ~= Workspace do
            if current:IsA("Model") and Players and Players:GetPlayerFromCharacter(current) then
                return true
            end
            current = current.Parent
        end
        return false
    end

    function Helpers.IsRoomOrMapContainer(model)
        if not model or not model:IsA("Model") then return true end
        if model == Workspace or (Players and Players:GetPlayerFromCharacter(model)) then return true end

        local ok, size = pcall(function() return model:GetExtentsSize() end)
        if ok and size and (size.X > 14 or size.Y > 14 or size.Z > 14) then
            return true
        end

        local lowerName = string.lower(model.Name)
        local maxSmall = tonumber(Config.MaxUnknownPropSize) or 6.5
        local isSmallProp = ok and size and size.X <= maxSmall and size.Y <= maxSmall and size.Z <= maxSmall
        local hasEvidenceName = Helpers.MatchesKeyword(lowerName, Config.EvidenceNames)

        if Helpers.MatchesKeyword(lowerName, Constants.MAP_CONTAINER_KEYWORDS)
            or Helpers.MatchesKeyword(lowerName, Config.RoomZoneKeywords) then
            if not (isSmallProp and hasEvidenceName) then
                return true
            end
        end

        return false
    end

    function Helpers.IsReasonableEvidenceSize(obj, customMaxSize)
        if not obj or obj == Workspace then return false end
        local maxDim = tonumber(customMaxSize) or tonumber(Config.MaxUnknownPropSize) or 6.5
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

    function Helpers.ResolveEvidenceRoot(interactObj)
        local parent = interactObj and interactObj.Parent
        if not parent or parent == Workspace then return nil, nil end
        if parent:IsA("Attachment") and parent.Parent then
            parent = parent.Parent
            if parent == Workspace then return nil, nil end
        end
        local parentModel = parent:FindFirstAncestorOfClass("Model")
        if parentModel and not Helpers.IsRoomOrMapContainer(parentModel) then
            if Helpers.IsReasonableEvidenceSize(parentModel) then
                return parentModel, parent
            end
        end
        return parent, parent
    end

    function Helpers.GetTargetCFrame(instance)
        if not instance or not instance.Parent or instance == Workspace then return nil end

        if instance:IsA("BasePart") then
            return instance.CFrame
        elseif instance:IsA("Attachment") then
            return instance.WorldCFrame
        elseif instance:IsA("ProximityPrompt") or instance:IsA("ClickDetector") or instance:IsA("TouchTransmitter") then
            return Helpers.GetTargetCFrame(instance.Parent)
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
                    local childCF = Helpers.GetTargetCFrame(child)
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

    function Helpers.GetWalkableFloorPosition(rawPos, fallbackObj)
        if not rawPos then return nil end
        local lp = getLocalPlayer()
        local character = lp and lp.Character
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = character and { character } or {}
        rp.IgnoreWater = true
        pcall(function() rp.RespectCanCollide = true end)

        local hit = Workspace:Raycast(rawPos + Vector3.new(0, 6, 0), Vector3.new(0, -28, 0), rp)
        if hit and hit.Position then
            return Vector3.new(rawPos.X, hit.Position.Y + 3.0, rawPos.Z)
        end

        if fallbackObj and fallbackObj:IsA("Model") and fallbackObj ~= Workspace then
            local ok, cf, size = pcall(function() return fallbackObj:GetBoundingBox() end)
            if ok and cf and size then
                local floorY = cf.Position.Y - (size.Y * 0.5) + 3.0
                return Vector3.new(cf.Position.X, floorY, cf.Position.Z)
            end
        end

        return rawPos
    end

    local function isVisualElementVisible(inst)
        if not inst or not inst.Parent then return false end
        if inst:IsA("Decal") or inst:IsA("Texture") then
            return inst.Transparency < 0.95
        elseif inst:IsA("BillboardGui") or inst:IsA("SurfaceGui") then
            return inst.Enabled ~= false
        end
        return false
    end

    local function isBasePartVisible(part)
        if not part or not part.Parent then return false end
        if part.Transparency < 0.95 then
            return true
        end
        for _, desc in ipairs(part:GetDescendants()) do
            if isVisualElementVisible(desc) then
                return true
            end
        end
        return false
    end

    function Helpers.IsPartOrModelVisible(obj, _interactObj)
        if not obj or not obj.Parent then return false end
        if obj:IsA("Attachment") then
            return Helpers.IsPartOrModelVisible(obj.Parent, _interactObj)
        elseif obj:IsA("BasePart") then
            return isBasePartVisible(obj)
        elseif obj:IsA("Model") then
            for _, child in ipairs(obj:GetDescendants()) do
                if child:IsA("BasePart") then
                    if child.Transparency < 0.95 then
                        return true
                    end
                elseif isVisualElementVisible(child) then
                    return true
                end
            end
            return false
        end
        return true
    end

    function Helpers.CollectMeshIds(rootObj)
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

    function Helpers.MatchesLearnedSignature(rootObj, anchorPart, promptText)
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

        for _, mId in ipairs(Helpers.CollectMeshIds(rootObj)) do
            if State.LearnedMeshIds[mId] then
                return true
            end
        end

        return false
    end

    function Helpers.RequestStreamAt(pos)
        pcall(function()
            local lp = getLocalPlayer()
            if lp and typeof(lp.RequestStreamAroundAsync) == "function" then
                task.spawn(function()
                    pcall(function()
                        lp:RequestStreamAroundAsync(pos, 3)
                    end)
                end)
            end
        end)
    end

    function Helpers.RequestStreamAtSync(pos, timeoutSec)
        if typeof(pos) ~= "Vector3" then return false end
        local lp = getLocalPlayer()
        if not lp or typeof(lp.RequestStreamAroundAsync) ~= "function" then
            return false
        end

        local limit = math.clamp(tonumber(timeoutSec) or 1.2, 0.15, 3.0)
        local done = false
        task.spawn(function()
            pcall(function()
                lp:RequestStreamAroundAsync(pos, limit)
            end)
            done = true
        end)

        local deadline = os.clock() + limit
        while not done and os.clock() < deadline do
            task.wait(0.05)
        end
        return done
    end

    function Helpers.IsInteractableClass(inst)
        return inst
            and (inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector") or inst:IsA("TouchTransmitter"))
    end

    function Helpers.CollectPartInteractives(part, callback)
        if not part or not part.Parent then return end
        for _, child in ipairs(part:GetChildren()) do
            if Helpers.IsInteractableClass(child) then
                callback(child)
            elseif child:IsA("Attachment") then
                for _, sub in ipairs(child:GetChildren()) do
                    if Helpers.IsInteractableClass(sub) then
                        callback(sub)
                    end
                end
            end
        end
    end

    function Helpers.GetNearbyPartsSafe(centerPos, radius)
        local lp = getLocalPlayer()
        local character = lp and lp.Character
        local overlapParams = OverlapParams.new()
        overlapParams.FilterType = Enum.RaycastFilterType.Exclude
        overlapParams.FilterDescendantsInstances = character and { character } or {}

        local ok, parts = pcall(function()
            return Workspace:GetPartBoundsInRadius(centerPos, radius, overlapParams)
        end)
        return (ok and parts) and parts or {}
    end

    -- ==========================================
    -- TEK BİRLEŞİK, TAKILMA KORUMALI HAREKET MOTORU
    -- ==========================================
    function Helpers.MoveToCFrame(targetCF, customOffset, checkAliveFn, options)
        if not targetCF then return false end
        if checkAliveFn and not checkAliveFn() then return false end

        local _, rootPart, humanoid = Helpers.GetCharacterParts()
        if not rootPart or not humanoid then return false end

        Helpers.UnseatCharacter(humanoid, rootPart)
        if checkAliveFn and not checkAliveFn() then return false end
        if not rootPart.Parent or not humanoid.Parent or humanoid.Health <= 0 then return false end

        Helpers.RequestStreamAt(targetCF.Position)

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
                Helpers.UntrackTempConn(activeConn)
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
            local opt = (type(options) == "table") and options or nil
            local offset = customOffset or Config.OffsetDistance or Vector3.new(0, 1.2, 1.2)
            local goalPos = targetCF.Position + offset
            local keepRot = (opt ~= nil and opt.KeepTargetRotation == true) or (customOffset == Vector3.zero)
            local goalCF
            if keepRot then
                goalCF = CFrame.new(goalPos) * (targetCF - targetCF.Position)
            else
                goalCF = Helpers.GetSafeLookCFrame(goalPos, targetCF.Position)
            end
            local skipCloseThresh = (opt ~= nil and tonumber(opt.SkipCloseThreshold)) or 2.2
            local precisionSnap = (opt ~= nil and opt.PrecisionSnap == true)
            local snapThreshold = precisionSnap and (tonumber(opt.SnapThreshold) or 1.2) or 4.5
            local arrivalTol = precisionSnap and (tonumber(opt.ArrivalTolerance) or 3.5) or 9
            local teleportTol = precisionSnap and arrivalTol or 8
            local dist = (rootPart.Position - goalPos).Magnitude

            if dist < skipCloseThresh then
                if keepRot then
                    rootPart.CFrame = CFrame.new(rootPart.Position) * (targetCF - targetCF.Position)
                else
                    rootPart.CFrame = Helpers.GetSafeLookCFrame(rootPart.Position, targetCF.Position)
                end
                rootPart.AssemblyLinearVelocity = Vector3.zero
                return rootPart.Parent ~= nil
                    and humanoid.Parent ~= nil
                    and humanoid.Health > 0
                    and ((not checkAliveFn) or checkAliveFn())
            end

            if Config.MovementMode == "Teleport" then
                rootPart.CFrame = goalCF
                rootPart.AssemblyLinearVelocity = Vector3.zero
                task.wait(0.12)
                return rootPart.Parent ~= nil
                    and humanoid.Parent ~= nil
                    and humanoid.Health > 0
                    and (rootPart.Position - goalPos).Magnitude < teleportTol
                    and ((not checkAliveFn) or checkAliveFn())
            end

            local speed = math.max(tonumber(Config.TweenSpeed) or tonumber(Config.MoveSpeed) or 75, 15)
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
            activeConn = Helpers.TrackTempConn(tween.Completed:Connect(function()
                completed = true
            end))

            local startTime = os.clock()
            local lastProgressPos = rootPart.Position
            local lastProgressTime = startTime
            local seatClearRefreshCount = 0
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

                if humanoid.Sit or humanoid.SeatPart then
                    if Helpers.ForceClearSeatState(humanoid, rootPart) and seatClearRefreshCount < 2 then
                        seatClearRefreshCount += 1
                        lastProgressPos = rootPart.Position
                        lastProgressTime = os.clock()
                    end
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
                Helpers.UntrackTempConn(activeConn)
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

            if humanoid.Sit or humanoid.SeatPart then
                Helpers.ForceClearSeatState(humanoid, rootPart)
                task.wait(0.05)
            end

            local remaining = (rootPart.Position - goalPos).Magnitude
            if remaining > snapThreshold and remaining < 20 then
                if humanoid.Sit or humanoid.SeatPart then
                    Helpers.ForceClearSeatState(humanoid, rootPart)
                    task.wait(0.04)
                end
                rootPart.CFrame = goalCF
                rootPart.AssemblyLinearVelocity = Vector3.zero
                task.wait(0.08)
            end

            return rootPart.Parent ~= nil
                and humanoid.Parent ~= nil
                and humanoid.Health > 0
                and (rootPart.Position - goalPos).Magnitude < arrivalTol
        end)

        releaseMoveState()
        return okMove and arrived == true
    end

    -- ==========================================
    -- State.Shared KÖPRÜLERİ VE DİNLEYİCİLER
    -- ==========================================
    State.Shared.GetCharParts = Helpers.GetCharacterParts
    State.Shared.IsPlayerDescendant = Helpers.IsPlayerCharacterDescendant
    State.Shared.GetTargetCFrame = function(inst) return Helpers.GetTargetCFrame(inst) end
    State.Shared.UnseatIfNeeded = function()
        local _, rp, hum = Helpers.GetCharacterParts()
        Helpers.UnseatCharacter(hum, rp)
    end
    State.Shared.MoveTo = Helpers.MoveToCFrame

    Helpers.DisconnectCharListeners()
    local lp = getLocalPlayer()

    if lp then
        table.insert(Connections, lp.Idled:Connect(function()
            if VirtualUser then
                pcall(function()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton2(Vector2.zero)
                end)
            end
        end))

        if lp.Character then
            Helpers.BindCharacterListeners(lp.Character)
        end

        table.insert(Connections, lp.CharacterAdded:Connect(function(newChar)
            RuntimeCache.ActiveMoveToken += 1
            if State.ActiveTween then
                pcall(function() State.ActiveTween:Cancel() end)
                State.ActiveTween = nil
            end
            State.IsMovingOrInteracting = false
            State.WasNoclipping = false
            RuntimeCache.CounterLabel = nil
            RuntimeCache.CounterLabelScore = -1
            RuntimeCache.CounterLabelStrong = false
            RuntimeCache.LastGuiScanAt = 0
            RuntimeCache.LastWeakUpgradeAt = 0
            RuntimeCache.CounterValueObj = nil

            Helpers.BindCharacterListeners(newChar)

            local ai = Core.AI or (State.AI and State.AI.Engine)
            if ai and typeof(ai.ResetRoundMemory) == "function" then
                pcall(ai.ResetRoundMemory, true)
            end
        end))
    end

    table.insert(Connections, RunService.Stepped:Connect(function()
        local curLp = getLocalPlayer()
        local character = curLp and curLp.Character
        if State.IsMovingOrInteracting and Config.NoclipOnMove and character then
            State.WasNoclipping = true

            local root = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
            if root then
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end

            if #RuntimeCache.CharParts == 0 then
                Helpers.RebuildCharacterPartsCache(character)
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
            Helpers.RestoreCharacterCollision()
        end
    end))
end

-- ============================================================================
-- [MODULE: 02a_evidence_scanner.lua]
-- ============================================================================
-- ==========================================
-- 02. ÇEKİRDEK MOTORLAR (SAYAÇ, TEKNE, DETECTIVE AI, COOLDOWN, DEVRİYE)
-- ==========================================
Core.EvidenceCounter = Core.EvidenceCounter or {}
State.EvidenceCounter = Core.EvidenceCounter

Core.Boat = Core.Boat or {}
State.BoatEngine = Core.Boat

Core.AI = Core.AI or {}
State.AI.Engine = Core.AI

Core.Cooldown = Core.Cooldown or {}
State.CooldownEngine = Core.Cooldown

Core.Patrol = Core.Patrol or {}
State.PatrolEngine = Core.Patrol

-- ==========================================
-- 3. DOĞRULANMIŞ KANIT SAYMA ARACI (HUD + STAT + VERİFİYE SAYACI)
-- ==========================================
do
    local Players = Services.Players

    local EVIDENCE_HUD_KEYWORDS = {
        "evidence", "clue", "kanıt", "kanit", "ipucu", "bag", "backpack",
        "detective", "collect", "collected", "case", "dossier", "intel", "topla",
    }
    local STRICT_EVIDENCE_TARGET_KEYWORDS = {
        "evidence", "clue", "kanıt", "kanit", "ipucu",
        "detective", "collect", "collected", "case", "dossier", "intel", "topla",
    }
    local REJECT_HUD_KEYWORDS = {
        "health", "hp", "stamina", "energy", "ammo", "clip", "mag", "player",
        "alive", "survivor", "time", "timer", "round", "wave", "level", "xp",
        "exp", "fps", "ping", "money", "cash", "coin", "won", "robux", "guard",
    }

    local function getLocalPlayer()
        return Services.LocalPlayer or (Players and Players.LocalPlayer)
    end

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

    local function isOwnGuiDescendant(inst)
        if not inst then return false end
        local ownGui = (type(UI) == "table" and UI.ScreenGui)
            or (type(genv) == "table" and genv.SGX_ActiveScreenGui)
            or nil
        if ownGui and (inst == ownGui or inst:IsDescendantOf(ownGui)) then
            return true
        end
        local sg = inst:FindFirstAncestorOfClass("ScreenGui")
        if sg and string.sub(sg.Name, 1, 13) == "SGX_Detective" then
            return true
        end
        return false
    end

    local function scoreAndParseCounterLabel(lbl)
        if not lbl or not lbl.Parent or isOwnGuiDescendant(lbl) or not isGuiActuallyVisible(lbl) then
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
        if Helpers.MatchesKeyword(ctx, REJECT_HUD_KEYWORDS) and not Helpers.MatchesKeyword(ctx, EVIDENCE_HUD_KEYWORDS) then
            return nil, nil, -1
        end

        local target = tonumber(Config.TargetEvidenceCount) or 8
        local hasEvWord = Helpers.MatchesKeyword(ctx, EVIDENCE_HUD_KEYWORDS)
        local isStrictEvTarget = hasEvWord and Helpers.MatchesKeyword(ctx, STRICT_EVIDENCE_TARGET_KEYWORDS)

        if not hasEvWord and max ~= target then
            return nil, nil, -1, false, false
        end

        local score = 10
        if hasEvWord then score += 50 end
        if max == target then score += 25 end
        if lbl.TextTransparency < 0.8 then score += 5 end

        return cur, max, score, hasEvWord, isStrictEvTarget
    end

    local function readPlayerStatCounter(allowFullScan)
        local lp = getLocalPlayer()
        if not lp then return nil end

        if RuntimeCache.CounterValueObj and RuntimeCache.CounterValueObj:IsDescendantOf(lp) then
            local v = tonumber(RuntimeCache.CounterValueObj.Value)
            if v and math.abs(v) < math.huge then
                return math.max(0, math.floor(v))
            end
        end
        RuntimeCache.CounterValueObj = nil

        local okAttrs, attrs = pcall(function() return lp:GetAttributes() end)
        if okAttrs and type(attrs) == "table" then
            for k, v in pairs(attrs) do
                if type(v) == "number" and math.abs(v) < math.huge
                    and Helpers.MatchesKeyword(k, EVIDENCE_HUD_KEYWORDS)
                    and not Helpers.MatchesKeyword(k, REJECT_HUD_KEYWORDS) then
                    return math.max(0, math.floor(v))
                end
            end
        end

        if allowFullScan == false then
            return nil
        end

        local function tryStatValue(inst)
            if inst:IsA("IntValue") or inst:IsA("NumberValue") then
                if Helpers.MatchesKeyword(inst.Name, EVIDENCE_HUD_KEYWORDS)
                    and not Helpers.MatchesKeyword(inst.Name, REJECT_HUD_KEYWORDS) then
                    local v = tonumber(inst.Value)
                    if v and math.abs(v) < math.huge then
                        RuntimeCache.CounterValueObj = inst
                        return math.max(0, math.floor(v))
                    end
                end
            end
            return nil
        end

        for _, child in ipairs(lp:GetChildren()) do
            if not (child:IsA("PlayerGui") or child:IsA("PlayerScripts") or child.Name == "PlayerGui" or child.Name == "PlayerScripts") then
                local directVal = tryStatValue(child)
                if directVal ~= nil then
                    return directVal
                end
                for _, desc in ipairs(child:GetDescendants()) do
                    local descVal = tryStatValue(desc)
                    if descVal ~= nil then
                        return descVal
                    end
                end
            end
        end

        return nil
    end

    local function applyDetectedHudTarget(source, detectedMax, isStrictEvidenceHud)
        if source == "HUD" and isStrictEvidenceHud == true and detectedMax and detectedMax >= 1 and detectedMax <= 20 then
            if detectedMax ~= Config.TargetEvidenceCount then
                Config.TargetEvidenceCount = detectedMax
            end
        end
    end

    local function formatSourceLabel(source)
        if source == "HUD" then return "HUD" end
        if source == "Stat" then return "Stat" end
        if source == "VerifiedInternal" then return "Doğrulanan" end
        return "Internal"
    end

    function Core.EvidenceCounter.GetGuiCount()
        local now = os.clock()

        if RuntimeCache.CounterLabel then
            if isOwnGuiDescendant(RuntimeCache.CounterLabel) then
                RuntimeCache.CounterLabel = nil
                RuntimeCache.CounterLabelScore = -1
                RuntimeCache.CounterLabelStrong = false
            else
                local cCur, cMax, cScore, _, cStrict = scoreAndParseCounterLabel(RuntimeCache.CounterLabel)
                if cCur ~= nil and cScore > 0 then
                    RuntimeCache.CounterLabelScore = cScore
                    RuntimeCache.CounterLabelStrong = cStrict == true

                    if cScore < 60 and (now - (RuntimeCache.LastWeakUpgradeAt or 0)) >= 2.5 then
                        RuntimeCache.LastWeakUpgradeAt = now
                        RuntimeCache.LastGuiScanAt = now
                        local lpUp = getLocalPlayer()
                        local pGuiUp = lpUp and lpUp:FindFirstChildOfClass("PlayerGui")
                        if pGuiUp then
                            local upLbl, upCur, upMax, upScore, upStrict = nil, nil, nil, cScore, false
                            for _, desc in ipairs(pGuiUp:GetDescendants()) do
                                if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and not isOwnGuiDescendant(desc) then
                                    local cur, max, score, hasEv, isStrict = scoreAndParseCounterLabel(desc)
                                    if cur ~= nil and hasEv and score > upScore then
                                        upScore = score
                                        upLbl = desc
                                        upCur = cur
                                        upMax = max
                                        upStrict = isStrict == true
                                    end
                                end
                            end
                            if upLbl then
                                RuntimeCache.CounterLabel = upLbl
                                RuntimeCache.CounterLabelScore = upScore
                                RuntimeCache.CounterLabelStrong = upStrict
                                return upCur, upMax, "HUD"
                            end
                        end
                    end

                    return cCur, cMax, "HUD"
                end
                RuntimeCache.CounterLabel = nil
                RuntimeCache.CounterLabelScore = -1
                RuntimeCache.CounterLabelStrong = false
            end
        end

        local fastStat = readPlayerStatCounter(false)

        local canFullScan = (now - (RuntimeCache.LastGuiScanAt or 0)) >= 0.75
        if canFullScan then
            RuntimeCache.LastGuiScanAt = now
            local lp = getLocalPlayer()
            local pGui = lp and lp:FindFirstChildOfClass("PlayerGui")
            if pGui then
                local bestLbl, bestCur, bestMax, bestScore, bestStrict = nil, nil, nil, -1, false
                for _, desc in ipairs(pGui:GetDescendants()) do
                    if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and not isOwnGuiDescendant(desc) then
                        local cur, max, score, _, isStrict = scoreAndParseCounterLabel(desc)
                        if cur ~= nil and score > bestScore then
                            bestScore = score
                            bestLbl = desc
                            bestCur = cur
                            bestMax = max
                            bestStrict = isStrict == true
                        end
                    end
                end
                if bestLbl then
                    RuntimeCache.CounterLabel = bestLbl
                    RuntimeCache.CounterLabelScore = bestScore
                    RuntimeCache.CounterLabelStrong = bestStrict
                    if bestScore < 60 then
                        RuntimeCache.LastWeakUpgradeAt = now
                    end
                    return bestCur, bestMax, "HUD"
                end
            end

            if fastStat ~= nil then
                return fastStat, tonumber(Config.TargetEvidenceCount) or 8, "Stat"
            end

            local fullStat = readPlayerStatCounter(true)
            if fullStat ~= nil then
                return fullStat, tonumber(Config.TargetEvidenceCount) or 8, "Stat"
            end

            return nil, nil, nil
        end

        if fastStat ~= nil then
            return fastStat, tonumber(Config.TargetEvidenceCount) or 8, "Stat"
        end

        return nil, nil, nil
    end

    function Core.EvidenceCounter.Sync()
        local realCount, detectedMax, source = Core.EvidenceCounter.GetGuiCount()
        if realCount ~= nil then
            applyDetectedHudTarget(source, detectedMax, RuntimeCache.CounterLabelStrong == true)
            State.VerifiedCollected = realCount
            State.CounterSource = source
            Helpers.SafeUICounter(realCount, formatSourceLabel(source))
            return realCount, detectedMax or Config.TargetEvidenceCount, source
        end

        State.CounterSource = "Internal"
        Helpers.SafeUICounter(State.VerifiedCollected or State.CurrentCollected or 0, "Doğrulanan")
        return State.CurrentCollected, Config.TargetEvidenceCount, "Internal"
    end

    function Core.EvidenceCounter.RegisterVerified(rootObj, _reason)
        if rootObj and State.CountedEvidenceObjects[rootObj] then
            return Core.EvidenceCounter.Sync()
        end
        if rootObj then
            State.CountedEvidenceObjects[rootObj] = true
        end

        local realCount, detectedMax, source = Core.EvidenceCounter.GetGuiCount()
        if realCount ~= nil then
            applyDetectedHudTarget(source, detectedMax, RuntimeCache.CounterLabelStrong == true)
            State.VerifiedCollected = realCount
            State.CounterSource = source
            Helpers.SafeUICounter(realCount, formatSourceLabel(source))
            return realCount, detectedMax or Config.TargetEvidenceCount, source
        end

        State.VerifiedCollected = (State.VerifiedCollected or 0) + 1
        State.CounterSource = "VerifiedInternal"
        Helpers.SafeUICounter(State.VerifiedCollected, "Doğrulanan")
        return State.VerifiedCollected, Config.TargetEvidenceCount, "VerifiedInternal"
    end

    function Core.EvidenceCounter.Reset()
        table.clear(State.CountedEvidenceObjects)
        State.VerifiedCollected = 0
        Helpers.SafeUICounter(0, formatSourceLabel(State.CounterSource))
    end
end

-- ==========================================
-- 8. KANIT DEĞERLENDİRME, HİBRİT TARAMA VE DENGELİ-SIKI DOĞRULAMA
-- ==========================================
do
    local Players = Services.Players
    local Workspace = Services.Workspace
    local AI_CONFIG = Constants.AI_CONFIG
    local SCAN_CONFIG = Constants.SCAN_CONFIG

    local function getLocalPlayer()
        return Services.LocalPlayer or (Players and Players.LocalPlayer)
    end

    function Core.EvaluateEvidenceCandidate(interactObj)
        if not interactObj or not interactObj:IsDescendantOf(Workspace) then return nil, nil end
        if not Helpers.IsInteractableClass(interactObj) or Helpers.IsPlayerCharacterDescendant(interactObj) then
            return nil, nil
        end

        if interactObj:IsA("ProximityPrompt") then
            if not interactObj.Enabled or Helpers.SafeIsDepositPrompt(interactObj, false) then
                return nil, nil
            end
        elseif interactObj:IsA("ClickDetector") then
            if typeof(fireclickdetector) ~= "function"
                or interactObj.MaxActivationDistance <= 0
                or Helpers.SafeIsDepositPrompt(interactObj, false) then
                return nil, nil
            end
        end

        local rootTarget, anchorPart = Helpers.ResolveEvidenceRoot(interactObj)
        if not rootTarget or not anchorPart then return nil, nil end
        if not rootTarget:IsDescendantOf(Workspace) or not anchorPart:IsDescendantOf(Workspace) then
            return nil, nil
        end

        local isTouch = interactObj:IsA("TouchTransmitter")
        if isTouch and anchorPart:IsA("BasePart") and not anchorPart.CanTouch then
            return nil, nil
        end

        if Core.AI.IsTempBlacklisted(rootTarget)
            or Core.AI.IsTempBlacklisted(anchorPart)
            or State.CollectedCache[rootTarget]
            or State.CollectedCache[anchorPart] then
            return nil, nil
        end

        if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat")
            or rootTarget:IsA("Seat") or rootTarget:IsA("VehicleSeat") then
            return nil, nil
        end

        if not Helpers.IsPartOrModelVisible(rootTarget, interactObj) then return nil, nil end

        local isPrompt = interactObj:IsA("ProximityPrompt")
        local promptText = tostring(interactObj.Name or "")
        if isPrompt then
            promptText = tostring(interactObj.ObjectText or "") .. " " .. tostring(interactObj.ActionText or "") .. " " .. promptText
        end

        local propNames = string.lower(anchorPart.Name .. " " .. rootTarget.Name)
        local lowerPrompt = string.lower(promptText)

        local isWhitelisted = State.ForceWhitelistObjects[rootTarget] or State.ForceWhitelistObjects[anchorPart]
        if not isWhitelisted then
            if BoatMemory and BoatMemory.BoatModel and BoatMemory.BoatModel.Parent then
                if rootTarget:IsDescendantOf(BoatMemory.BoatModel) or anchorPart:IsDescendantOf(BoatMemory.BoatModel) then
                    return nil, nil
                end
            end
            if Helpers.MatchesKeyword(propNames, Config.BoatNames) or Helpers.MatchesKeyword(lowerPrompt, Config.BoatNames) then
                return nil, nil
            end
        end

        local aiScore, aiReason = Core.AI.ScoreCandidate(rootTarget, anchorPart, isPrompt and interactObj or nil)
        if aiScore <= -200 then return nil, nil end

        if isWhitelisted then
            return rootTarget, anchorPart, 1, math.max(aiScore, 95), (aiReason ~= "" and aiReason or "ManuelWhitelist")
        end

        if Helpers.MatchesKeyword(lowerPrompt, Config.PromptBlacklist) then
            return nil, nil
        end

        if Helpers.MatchesLearnedSignature(rootTarget, anchorPart, promptText) then
            if not Helpers.MatchesKeyword(propNames, Config.NonEvidencePropBlacklist) then
                return rootTarget, anchorPart, 1, math.max(aiScore, 90), (aiReason ~= "" and aiReason or "Öğrenilmişİmza")
            end
        end

        if Helpers.MatchesKeyword(propNames, Config.NonEvidencePropBlacklist)
            or Helpers.MatchesKeyword(lowerPrompt, Config.NonEvidencePropBlacklist) then
            return nil, nil
        end

        if isTouch and not Helpers.IsReasonableEvidenceSize(rootTarget) then
            return nil, nil
        end

        if Helpers.MatchesKeyword(propNames, Config.EvidenceNames)
            or Helpers.MatchesKeyword(lowerPrompt, Config.EvidencePromptKeywords) then
            return rootTarget, anchorPart, 1, math.max(aiScore + 55, 72), "ConfigAnahtar"
        end

        if aiScore >= SCAN_CONFIG.MinAIScoreForAccept and Helpers.IsReasonableEvidenceSize(rootTarget) then
            local prio = aiScore >= 60 and 1 or 2
            return rootTarget, anchorPart, prio, aiScore, aiReason
        end

        -- Faz 2 Dengeli-Sıkı: PICKUP_ACTION_KEYWORDS fallback sıkılaştırması
        local minFallbackScore = tonumber(Config.PickupFallbackMinAIScore) or 0
        local maxFallbackSize = tonumber(Config.PickupFallbackMaxSize) or 4.5
        if Helpers.MatchesKeyword(lowerPrompt, Constants.PICKUP_ACTION_KEYWORDS)
            and aiScore >= minFallbackScore
            and Helpers.IsReasonableEvidenceSize(rootTarget, maxFallbackSize)
            and not Helpers.MatchesKeyword(propNames .. " " .. lowerPrompt, AI_CONFIG.SoftTrapKeywords) then
            return rootTarget, anchorPart, 2, math.max(aiScore + 30, 35), "ToplamaFiili"
        end

        return nil, nil
    end

    function Core.ScanForActiveEvidences(centerPos, maxRadius)
        Core.AI.EnsureInteractiveRegistry()
        Core.AI.PruneExpiredAlerts()

        local _, rootPart = Helpers.GetCharacterParts()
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
            if inst and inst:IsDescendantOf(Workspace) and not addedInteractive[inst] and Helpers.IsInteractableClass(inst) then
                if not Helpers.IsPlayerCharacterDescendant(inst) then
                    addedInteractive[inst] = true
                    State.AI.InteractiveRegistry[inst] = true
                    table.insert(candidateInteractives, inst)
                end
            end
        end

        local function scanSpatialAround(pos, radius)
            local nearbyParts = Helpers.GetNearbyPartsSafe(pos, radius)
            local inspectedModels = {}
            for _, part in ipairs(nearbyParts) do
                if part and part.Parent and not Helpers.IsPlayerCharacterDescendant(part) then
                    Helpers.CollectPartInteractives(part, queueInteractive)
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
                    Helpers.CollectPartInteractives(alert.Anchor, queueInteractive)
                end
            else
                State.AI.LiveAlerts[obj] = nil
            end
        end

        for inst in pairs(State.AI.InteractiveRegistry) do
            if inst and inst:IsDescendantOf(Workspace) then
                queueInteractive(inst)
            else
                State.AI.InteractiveRegistry[inst] = nil
            end
        end

        if centerPos and maxRadius and maxRadius <= SCAN_CONFIG.LocalSpatialThreshold then
            scanSpatialAround(centerPos, maxRadius)
        elseif rootPart then
            scanSpatialAround(rootPart.Position, 95)
        end

        local maxRadiusSq = (maxRadius and maxRadius > 0) and (maxRadius * maxRadius) or nil

        for _, desc in ipairs(candidateInteractives) do
            local rootTarget, anchorPart, priority, aiScore, aiReason = Core.EvaluateEvidenceCandidate(desc)
            if rootTarget and anchorPart then
                local cf = Helpers.GetTargetCFrame(anchorPart) or Helpers.GetTargetCFrame(rootTarget)
                if cf then
                    local inBounds = true
                    if centerPos and maxRadiusSq then
                        local d = cf.Position - centerPos
                        inBounds = d:Dot(d) <= maxRadiusSq
                    end

                    if inBounds then
                        local isLive = State.AI.LiveAlerts[rootTarget] ~= nil
                        local utility = Core.AI.ComputeTargetUtility(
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

    function Core.TriggerAndVerifyEvidence(evInfo)
        local character, rootPart = Helpers.GetCharacterParts()
        if not rootPart or not evInfo or not evInfo.Object or not evInfo.Object:IsDescendantOf(Workspace) then
            return false, "InvalidTarget"
        end

        local interact = evInfo.Interact
        if not interact or not interact:IsDescendantOf(Workspace) then
            return false, "NoInteract"
        end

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

        if not Helpers.IsPartOrModelVisible(evInfo.Object, interact) then
            return false, "TargetUnavailable"
        end

        local lp = getLocalPlayer()
        local backpack = lp and lp:FindFirstChildOfClass("Backpack")

        local function countTotalTools()
            local total = 0
            local curLp = getLocalPlayer()
            local curBackpack = curLp and curLp:FindFirstChildOfClass("Backpack")
            if curBackpack and curBackpack.Parent then
                for _, c in ipairs(curBackpack:GetChildren()) do
                    if c:IsA("Tool") then total += 1 end
                end
            end
            local curChar = curLp and curLp.Character
            if curChar and curChar.Parent then
                for _, c in ipairs(curChar:GetChildren()) do
                    if c:IsA("Tool") then total += 1 end
                end
            end
            return total
        end

        local prevGuiCount = Core.EvidenceCounter.GetGuiCount()
        local prevTotalTools = countTotalTools()
        local strictCounterMode = (Config.StrictCounterVerification ~= false) and (prevGuiCount ~= nil)

        local promptFired = false
        local hardVerified = false
        local hardReason = nil
        local worldChanged = false
        local worldReason = nil

        local verified = false
        local verifyReason = nil
        local allowFeatureLearning = false
        local isFalsePositiveRemoval = false

        local tempConns = {}
        local origLOS, origMaxDist

        local function markHardVerified(reason)
            if not hardVerified then
                hardVerified = true
                hardReason = reason
            end
        end

        local function markWorldChanged(reason)
            if not worldChanged then
                worldChanged = true
                worldReason = reason
            end
        end

        local function cleanupResources()
            for i = #tempConns, 1, -1 do
                Helpers.UntrackTempConn(tempConns[i])
                tempConns[i] = nil
            end
            if interact and interact:IsA("ProximityPrompt") then
                Helpers.RestoreTrackedPrompt(interact)
            end
        end

        local okExec, execErr = pcall(function()
            table.insert(tempConns, Helpers.TrackTempConn(evInfo.Object.AncestryChanged:Connect(function(_, newParent)
                if not newParent or not evInfo.Object:IsDescendantOf(Workspace) then
                    markWorldChanged("ObjectRemoved")
                end
            end)))
            table.insert(tempConns, Helpers.TrackTempConn(interact.AncestryChanged:Connect(function(_, newParent)
                if not newParent or not interact:IsDescendantOf(Workspace) then
                    markWorldChanged("InteractRemoved")
                end
            end)))
            if interact:IsA("ProximityPrompt") then
                table.insert(tempConns, Helpers.TrackTempConn(interact.Triggered:Connect(function(triggerPlayer)
                    if not lp or triggerPlayer == lp then
                        promptFired = true
                    end
                end)))
                table.insert(tempConns, Helpers.TrackTempConn(interact:GetPropertyChangedSignal("Enabled"):Connect(function()
                    if not interact.Enabled then markWorldChanged("PromptDisabled") end
                end)))
            end
            if not strictCounterMode then
                if backpack then
                    table.insert(tempConns, Helpers.TrackTempConn(backpack.ChildAdded:Connect(function(child)
                        if child:IsA("Tool") and countTotalTools() > prevTotalTools then
                            markHardVerified("BackpackItemAdded")
                        end
                    end)))
                end
                if character then
                    table.insert(tempConns, Helpers.TrackTempConn(character.ChildAdded:Connect(function(child)
                        if child:IsA("Tool") and countTotalTools() > prevTotalTools then
                            markHardVerified("CharToolAdded")
                        end
                    end)))
                end
            end

            local function checkHardVerifiedNow()
                if prevGuiCount ~= nil then
                    local newGuiCount = Core.EvidenceCounter.GetGuiCount()
                    if newGuiCount ~= nil and newGuiCount > prevGuiCount then
                        markHardVerified("GuiCountIncreased")
                        return true
                    end
                end
                if hardVerified then return true end
                if (not strictCounterMode) and countTotalTools() > prevTotalTools then
                    markHardVerified("ToolCountIncreased")
                    return true
                end
                return false
            end

            local function checkAnyChangeNow()
                if checkHardVerifiedNow() then return true end
                if worldChanged then return true end
                if not interact:IsDescendantOf(Workspace) or (interact:IsA("ProximityPrompt") and not interact.Enabled) then
                    markWorldChanged("InteractGoneOrDisabled")
                    return true
                end
                if not evInfo.Object:IsDescendantOf(Workspace) or not Helpers.IsPartOrModelVisible(evInfo.Object, interact) then
                    markWorldChanged("ObjectGoneOrHidden")
                    return true
                end
                return false
            end

            local function waitForVerification(maxWait)
                local deadline = os.clock() + maxWait
                while os.clock() < deadline do
                    if checkAnyChangeNow() then return true end
                    if not rootPart.Parent then break end
                    task.wait(SCAN_CONFIG.VerifyPollStep)
                end
                return checkAnyChangeNow()
            end

            if interact:IsA("ProximityPrompt") and interact:IsDescendantOf(Workspace) and interact.Enabled then
                local holdTime = tonumber(interact.HoldDuration) or 0

                pcall(function()
                    origLOS = interact.RequiresLineOfSight
                    origMaxDist = interact.MaxActivationDistance
                    Helpers.TrackPromptRestore(interact, origLOS, origMaxDist)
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

            if not (hardVerified or worldChanged) then
                waitForVerification(0.18)
            end

            -- Faz 2 Dengeli-Sıkı İki Seviyeli Doğrulama Kararı
            if strictCounterMode then
                if checkHardVerifiedNow() then
                    verified = true
                    verifyReason = hardReason
                    allowFeatureLearning = true
                elseif worldChanged then
                    local graceSec = math.max(tonumber(Config.CounterReplicationGrace) or 0.35, 0.05)
                    local graceEnd = os.clock() + graceSec
                    while os.clock() < graceEnd do
                        if checkHardVerifiedNow() then
                            break
                        end
                        task.wait(0.04)
                    end
                    if hardVerified then
                        verified = true
                        verifyReason = hardReason
                        allowFeatureLearning = true
                    else
                        verified = false
                        verifyReason = "RemovedWithoutCounterIncrease"
                        allowFeatureLearning = false
                        isFalsePositiveRemoval = true
                    end
                else
                    verified = false
                    verifyReason = nil
                    allowFeatureLearning = false
                end
            else
                if checkHardVerifiedNow() then
                    verified = true
                    verifyReason = hardReason
                    allowFeatureLearning = true
                elseif worldChanged then
                    verified = true
                    verifyReason = worldReason
                    if prevGuiCount == nil
                        and evInfo.AIReason == "ToplamaFiili"
                        and Config.LearnFromFallbackWithoutCounter == false then
                        allowFeatureLearning = false
                    else
                        allowFeatureLearning = true
                    end

                    -- HUD aktif ama StrictCounterVerification kapalıysa kısa replikasyon payı kontrolü
                    if prevGuiCount ~= nil then
                        local waitEnd = os.clock() + 0.25
                        while os.clock() < waitEnd do
                            if checkHardVerifiedNow() then
                                verifyReason = hardReason
                                break
                            end
                            task.wait(0.04)
                        end
                    end
                else
                    verified = false
                    verifyReason = nil
                    allowFeatureLearning = false
                end
            end
        end)

        cleanupResources()
        if not okExec then
            warn("[EvidenceVerify] Hata:", execErr)
        end
        Core.AI.RecordInteractionOutcome(evInfo, verified, verifyReason, {
            AllowFeatureLearning = allowFeatureLearning,
            FalsePositiveRemoval = isFalsePositiveRemoval,
        })
        return verified, verifyReason
    end
end

-- ============================================================================
-- [MODULE: 02b_boat_engine.lua]
-- ============================================================================
-- ==========================================
-- 4. TEKNE DOĞRULAMA, SPAWN POINT HEDEFLEME VE TESLİMAT MOTORU (V8)
-- ==========================================
do
    local Players = Services.Players
    local Workspace = Services.Workspace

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
    local LETTER_BOUNDARY_KEYWORDS = {
        ship = true,
        raft = true,
    }
    local GENERIC_DELIVERY_NAMES = Constants.GENERIC_DELIVERY_BOAT_NAMES or {
        deliverzone = true,
        dropoff = true,
    }

    local isDepositing = false
    local depositOwnerThread = nil
    local isGoingToBoat = false
    local goToBoatOwnerThread = nil
    local lastMapScanAt = 0
    local lastSpawnWorkspaceScanAt = 0
    local watcherSessionToken = State.SessionToken

    function Core.Boat.ReleaseDepositLock(targetThread)
        if targetThread == nil or depositOwnerThread == targetThread then
            isDepositing = false
            depositOwnerThread = nil
        end
        if targetThread == nil or goToBoatOwnerThread == targetThread then
            isGoingToBoat = false
            goToBoatOwnerThread = nil
        end
    end

    local function getLocalPlayer()
        return Services.LocalPlayer or (Players and Players.LocalPlayer)
    end

    local function matchesSingleKeyword(low, lowLen, lkw, useWordBoundaryForShort)
        if LETTER_BOUNDARY_KEYWORDS[lkw] then
            return string.find(low, "%f[%a]" .. lkw .. "%f[%A]") ~= nil
        end
        local needsBoundary = useWordBoundaryForShort
            and (WORD_BOUNDARY_KEYWORDS[lkw] or (utf8.len(lkw) or #lkw) <= 3)
        if needsBoundary then
            local searchPos = 1
            while searchPos <= lowLen do
                local s, e = string.find(low, lkw, searchPos, true)
                if not s then break end
                local prevByte = s > 1 and string.byte(low, s - 1) or nil
                local nextByte = e < lowLen and string.byte(low, e + 1) or nil
                if not Helpers.IsWordByte(prevByte) and not Helpers.IsWordByte(nextByte) then
                    return true
                end
                searchPos = e + 1
            end
            return false
        end
        return string.find(low, lkw, 1, true) ~= nil
    end

    local function hasKeyword(str, list, useWordBoundaryForShort)
        if not str or str == "" or type(list) ~= "table" then return false end
        local low = string.lower(tostring(str))
        local lowLen = #low
        for _, kw in ipairs(list) do
            if type(kw) == "string" and #kw > 0 then
                local lkw = string.lower(kw)
                if matchesSingleKeyword(low, lowLen, lkw, useWordBoundaryForShort) then
                    return true
                end
            end
        end
        return false
    end

    local function classifyBoatName(str)
        if not str or str == "" then return nil end
        local low = string.lower(tostring(str))
        local lowLen = #low
        if low == "boat" then
            return "exact"
        end
        if hasKeyword(low, BOAT_KEYWORDS, false) then
            return "boat"
        end
        local matchedDelivery = false
        if type(Config.BoatNames) == "table" then
            for _, kw in ipairs(Config.BoatNames) do
                if type(kw) == "string" and #kw > 0 then
                    local lkw = string.lower(kw)
                    if matchesSingleKeyword(low, lowLen, lkw, false) then
                        if GENERIC_DELIVERY_NAMES[lkw] then
                            matchedDelivery = true
                        else
                            return "boat"
                        end
                    end
                end
            end
        end
        return matchedDelivery and "delivery" or nil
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
        if not p then return nil end
        if p:IsA("BasePart") then
            return p
        elseif p:IsA("Model") then
            if p.PrimaryPart and p.PrimaryPart:IsA("BasePart") then
                return p.PrimaryPart
            end
            return p:FindFirstChildWhichIsA("BasePart", true)
        end
        return nil
    end

    local function getPromptWorldPosition(inst)
        if not inst or not inst.Parent then return nil end
        local p = inst.Parent
        if p:IsA("Attachment") then
            local okPos, wp = pcall(function() return p.WorldPosition end)
            if okPos and typeof(wp) == "Vector3" then
                return wp
            end
            if p.Parent and p.Parent:IsA("BasePart") then
                return p.Parent.Position
            end
        elseif p:IsA("BasePart") then
            return p.Position
        elseif p:IsA("Model") then
            local okCF, mcf = pcall(Helpers.GetTargetCFrame, p)
            if okCF and mcf then
                return mcf.Position
            end
        end
        local okFallback, cf = pcall(Helpers.GetTargetCFrame, inst)
        if okFallback and cf then
            return cf.Position
        end
        return nil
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
        if type(Config.BoatBlockedKeywords) == "table" and Helpers.MatchesKeyword(combined, Config.BoatBlockedKeywords) then
            return true
        end
        return false
    end

    local function isOversizedOrMapModel(model)
        if not model or model == Workspace or not model:IsA("Model") then return true end
        local lowName = string.lower(model.Name)
        if lowName ~= "boat" then
            if Helpers.MatchesKeyword(lowName, Constants.MAP_CONTAINER_KEYWORDS)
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
        local bestDeliveryBoat = nil
        local outermostGeneric = nil
        local depth = 0

        while cur and cur ~= Workspace and depth < 12 do
            depth += 1
            if cur:IsA("Model") and not (Players and Players:GetPlayerFromCharacter(cur)) then
                if not isOversizedOrMapModel(cur) then
                    local lowName = string.lower(cur.Name)
                    local nameKind = classifyBoatName(lowName)
                    local isSeatSubmodel = string.find(lowName, "seat", 1, true) ~= nil
                    local hasSeatOrPrompt = (cur:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil)
                        or (BoatMemory.DepositPrompt ~= nil
                            and BoatMemory.DepositPrompt.Parent ~= nil
                            and BoatMemory.DepositPrompt:IsDescendantOf(cur))

                    if (nameKind == "exact" or nameKind == "boat") and not isSeatSubmodel then
                        bestNamedBoat = cur
                    end
                    if hasSeatOrPrompt and not isSeatSubmodel then
                        bestSeatBoat = cur
                    end
                    if nameKind == "delivery" and not isSeatSubmodel then
                        bestDeliveryBoat = cur
                    end
                    if allowGenericFallback and not isSeatSubmodel then
                        outermostGeneric = cur
                    end
                end
            end
            cur = cur.Parent
        end

        if bestSeatBoat and bestNamedBoat and bestNamedBoat:IsDescendantOf(bestSeatBoat) then
            return bestSeatBoat
        end
        return bestNamedBoat or bestSeatBoat or bestDeliveryBoat or (allowGenericFallback and outermostGeneric or nil)
    end

    local function isInstanceOnKnownBoat(inst)
        if not inst or not inst.Parent then return false end
        if BoatMemory.BoatModel and BoatMemory.BoatModel.Parent and inst:IsDescendantOf(BoatMemory.BoatModel) then
            return true
        end
        local m = findBoatModelFromPart(inst, false)
        return m ~= nil
    end

    local function isStrictDepositEvidencePrompt(inst, requireEnabled)
        if not inst or not inst.Parent or not inst:IsDescendantOf(Workspace) then return false, 0 end
        if not (inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector")) then return false, 0 end
        if requireEnabled then
            if inst:IsA("ProximityPrompt") and not inst.Enabled then return false, 0 end
            if inst:IsA("ClickDetector") and inst.MaxActivationDistance <= 0 then return false, 0 end
        end

        local txt = promptText(inst)
        if hasKeyword(txt, EXACT_DEPOSIT_KEYWORDS, false) then
            return true, 250
        end

        local directParent = inst.Parent
        if directParent:IsA("Seat") or directParent:IsA("VehicleSeat") then
            return false, 0
        end
        if directParent:IsA("Attachment") and directParent.Parent
            and (directParent.Parent:IsA("Seat") or directParent.Parent:IsA("VehicleSeat")) then
            return false, 0
        end
        if isBlockedBoatPrompt(inst) then return false, 0 end

        local pName = string.lower(directParent.Name or "")
        local anchorPart = resolvePromptAnchorPart(inst)
        local anchorName = (anchorPart and anchorPart ~= directParent) and string.lower(anchorPart.Name or "") or ""
        local combined = txt .. " " .. pName .. (anchorName ~= "" and (" " .. anchorName) or "")

        if hasKeyword(combined, EXACT_DEPOSIT_KEYWORDS, false) then
            return true, 250
        end
        if hasKeyword(combined, STRICT_DEPOSIT_KEYWORDS, false) then
            return true, 120
        end
        if type(Config.DepositKeywords) == "table" and Helpers.MatchesKeyword(combined, Config.DepositKeywords) then
            return true, 110
        end
        return false, 0
    end

    function Core.Boat.IsDepositPrompt(prompt, strict)
        if not prompt or not prompt.Parent then return false end
        if not (prompt:IsA("ProximityPrompt") or prompt:IsA("ClickDetector")) then return false end
        local okDeposit = isStrictDepositEvidencePrompt(prompt, false)
        if okDeposit then
            return true
        end
        if not strict and isBlockedBoatPrompt(prompt) and isInstanceOnKnownBoat(prompt) then
            return true
        end
        return false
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

    local function buildExcludeCharactersList()
        local list = {}
        if Players then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr and plr.Character then
                    table.insert(list, plr.Character)
                end
            end
        end
        local lp = getLocalPlayer()
        if lp and lp.Character and not table.find(list, lp.Character) then
            table.insert(list, lp.Character)
        end
        return list
    end

    local function getDeckFloorY(x, z, refY, boatModel)
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = buildExcludeCharactersList()
        rp.IgnoreWater = true
        pcall(function() rp.RespectCanCollide = true end)

        local hit = Workspace:Raycast(Vector3.new(x, refY + 6.0, z), Vector3.new(0, -16, 0), rp)
        if hit and hit.Instance and hit.Position.Y > (refY + 3.5) then
            local lowHit = Workspace:Raycast(Vector3.new(x, refY + 2.2, z), Vector3.new(0, -12, 0), rp)
            if lowHit and lowHit.Instance then
                hit = lowHit
            end
        end

        if hit and hit.Instance and hit.Instance ~= Workspace.Terrain then
            local hitOnBoat = (boatModel ~= nil and boatModel:IsDescendantOf(Workspace) and hit.Instance:IsDescendantOf(boatModel))
                or (findBoatModelFromPart(hit.Instance, false) ~= nil)
            return hit.Position.Y + 3.0, hitOnBoat
        end
        return refY, false
    end

    local function collectBoatSeats(model, boatPos)
        local seats = {}
        local seen = {}

        local function pushSeat(s)
            if s and s.Parent and (s:IsA("Seat") or s:IsA("VehicleSeat")) and not seen[s] then
                seen[s] = true
                table.insert(seats, s)
            end
        end

        if model and model:IsDescendantOf(Workspace) then
            for _, desc in ipairs(model:GetDescendants()) do
                if desc:IsA("Seat") or desc:IsA("VehicleSeat") then
                    pushSeat(desc)
                end
            end
        end

        local center = boatPos
        if not center and model and model:IsDescendantOf(Workspace) then
            local mcf = Helpers.GetTargetCFrame(model)
            center = mcf and mcf.Position or nil
        end
        if center then
            for _, part in ipairs(Helpers.GetNearbyPartsSafe(center, 22)) do
                if part and part.Parent and (part:IsA("Seat") or part:IsA("VehicleSeat")) then
                    pushSeat(part)
                end
            end
        end

        return seats
    end

    local function getMinSeatDistance(pos, seats)
        if not pos or type(seats) ~= "table" or #seats == 0 then
            return math.huge, nil
        end
        local minDist = math.huge
        local nearestSeat = nil
        for _, seat in ipairs(seats) do
            if seat and seat.Parent then
                local d = (pos - seat.Position).Magnitude
                if d < minDist then
                    minDist = d
                    nearestSeat = seat
                end
            end
        end
        return minDist, nearestSeat
    end

    local function getBoatRearDirection(model, refPart)
        if model and model:IsDescendantOf(Workspace) then
            local vs = model:FindFirstChildWhichIsA("VehicleSeat", true)
            if vs then
                return -flatDir(vs.CFrame.LookVector)
            end
            if model.PrimaryPart then
                return -flatDir(model.PrimaryPart.CFrame.LookVector)
            end
        end
        if refPart and refPart:IsDescendantOf(Workspace) then
            return -flatDir(refPart.CFrame.LookVector)
        end
        return Vector3.new(0, 0, -1)
    end

    local function computeSafeStandingCFrameForPrompt(prompt, boatModel, boatSeats, boatRearDir)
        local promptPos = getPromptWorldPosition(prompt)
        if not promptPos then return nil, nil end

        local origMaxDist = 8
        if prompt:IsA("ProximityPrompt") or prompt:IsA("ClickDetector") then
            origMaxDist = math.max(tonumber(prompt.MaxActivationDistance) or 8, 4)
        end

        local seatSafeRadius = tonumber(Config.BoatSeatSafeRadius) or 4.2
        local margin = tonumber(Config.BoatPromptApproachMargin) or 1.5
        local maxAllowedDist = math.clamp(origMaxDist - margin, 2.2, math.min(origMaxDist * 0.85, 7.5))
        local seats = boatSeats or collectBoatSeats(boatModel, promptPos)

        local rearDir = flatDir(boatRearDir or getBoatRearDirection(boatModel, BoatMemory.RefPart))
        local rightDir = Vector3.new(-rearDir.Z, 0, rearDir.X)
        local _, nearSeatAtPrompt = getMinSeatDistance(promptPos, seats)
        local awaySeatDir = nearSeatAtPrompt and flatDir(promptPos - nearSeatAtPrompt.Position, rearDir) or rearDir

        local dirs = {
            rearDir,
            awaySeatDir,
            rightDir,
            -rightDir,
            flatDir(rearDir + rightDir),
            flatDir(rearDir - rightDir),
            -rearDir,
            flatDir(-rearDir + rightDir),
            flatDir(-rearDir - rightDir),
        }

        local bestPos = nil
        local bestScore = -math.huge
        local bestPromptDist = math.huge
        local bestMinSeatDist = 0
        local bestOnBoat = false

        local function evaluateCandidate(cx, cz)
            local deckY, onBoat = getDeckFloorY(cx, cz, promptPos.Y, boatModel)
            local candPos = Vector3.new(cx, deckY, cz)
            local pDist = (candPos - promptPos).Magnitude
            local sDist = select(1, getMinSeatDistance(candPos, seats))

            local score = 0
            if pDist <= maxAllowedDist then
                score += 120
            elseif pDist <= origMaxDist then
                score += 40
            else
                score -= 200
            end

            if sDist >= seatSafeRadius then
                score += 100
            else
                score -= (150 - (sDist * 20))
            end

            if onBoat then
                score += 80
            end

            score -= (pDist * 6)
            score += math.min(sDist, 10) * 3

            local dy = math.abs(candPos.Y - promptPos.Y)
            if dy > 4.5 then
                score -= (dy - 4.5) * 15
            end

            if score > bestScore then
                bestScore = score
                bestPos = candPos
                bestPromptDist = pDist
                bestMinSeatDist = sDist
                bestOnBoat = onBoat
            end
        end

        evaluateCandidate(promptPos.X, promptPos.Z)
        for _, ringDist in ipairs({ 1.5, 2.5, 3.5, 4.5 }) do
            for _, dir in ipairs(dirs) do
                evaluateCandidate(promptPos.X + (dir.X * ringDist), promptPos.Z + (dir.Z * ringDist))
            end
        end

        if not bestPos then return nil, nil end

        local standCF = Helpers.GetSafeLookCFrame(bestPos, promptPos)
        local meta = {
            PromptPos = promptPos,
            PromptDist = bestPromptDist,
            MinSeatDist = bestMinSeatDist,
            MaxAllowedDist = maxAllowedDist,
            OrigMaxDist = origMaxDist,
            OnBoat = bestOnBoat,
        }
        return standCF, meta
    end

    local function getStandingCFrameOnPad(padPart, boatModel)
        if not padPart or not padPart:IsDescendantOf(Workspace) then return nil end
        local rawTopPos = padPart.Position + Vector3.new(0, (padPart.Size.Y * 0.5) + 3.0, 0)
        local deckY, onBoat = getDeckFloorY(rawTopPos.X, rawTopPos.Z, padPart.Position.Y, boatModel)
        local finalY = (onBoat and math.abs(deckY - rawTopPos.Y) <= 5.0) and deckY or rawTopPos.Y
        local topWorldPos = Vector3.new(rawTopPos.X, finalY, rawTopPos.Z)
        if boatModel and boatModel:IsDescendantOf(Workspace) then
            local refCF = Helpers.GetTargetCFrame(boatModel)
            if refCF then
                return Helpers.GetSafeLookCFrame(topWorldPos, refCF.Position)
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
        local lowName = string.lower(part.Name)
        local hasBoatOrDepositName = string.find(lowName, "boat", 1, true) ~= nil
            or string.find(lowName, "tekne", 1, true) ~= nil
            or string.find(lowName, "detective", 1, true) ~= nil
            or hasKeyword(lowName, STRICT_DEPOSIT_KEYWORDS, false)
        if not hasBoatOrDepositName then
            return false
        end
        if boatPos then
            return (part.Position - boatPos).Magnitude <= 16
        end
        return true
    end

    local function findBoatSpawnPart(boatModel, allowWorkspaceFallback)
        local lp = getLocalPlayer()
        local boatCF = boatModel and boatModel:IsDescendantOf(Workspace) and Helpers.GetTargetCFrame(boatModel) or nil
        local boatPos = boatCF and boatCF.Position or nil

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

            local inBoat = (boatModel ~= nil and boatModel:IsDescendantOf(Workspace) and part:IsDescendantOf(boatModel))
            local score = baseScore
            local dist = boatPos and (part.Position - boatPos).Magnitude or 0

            if inBoat then
                score += 240
            elseif boatPos and dist <= 16 then
                score += 45
            end

            if part:IsA("SpawnLocation") then
                score += inBoat and 60 or 35
                if lp and not part.Neutral and lp.TeamColor == part.TeamColor then
                    score += inBoat and 50 or 25
                end
            end

            local lowName = string.lower(part.Name)
            if string.find(lowName, "boat", 1, true)
                or string.find(lowName, "tekne", 1, true)
                or string.find(lowName, "detective", 1, true) then
                score += inBoat and 45 or 30
            end
            if hasKeyword(lowName, SPAWN_PART_KEYWORDS, false) then
                score += inBoat and 25 or 15
            end

            if not inBoat then
                score = math.min(score, 240)
            end

            if score > bestScore or (score == bestScore and dist < bestDist) then
                bestScore = score
                bestDist = dist
                bestPart = part
            end
        end

        local respawnLoc = lp and lp.RespawnLocation
        if respawnLoc and respawnLoc:IsA("BasePart") and respawnLoc:IsDescendantOf(Workspace) then
            local respawnInBoat = boatModel and boatModel:IsDescendantOf(Workspace) and respawnLoc:IsDescendantOf(boatModel)
            evaluateSpawnCandidate(respawnLoc, respawnInBoat and 220 or 120)
        end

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

        if boatPos then
            for _, part in ipairs(Helpers.GetNearbyPartsSafe(boatPos, 16)) do
                if part and part.Parent and part:IsA("SpawnLocation") then
                    evaluateSpawnCandidate(part, 150)
                end
            end
        end

        if not bestPart and allowWorkspaceFallback == true then
            local now = os.clock()
            if lastSpawnWorkspaceScanAt == 0 or (now - lastSpawnWorkspaceScanAt) >= 15 then
                lastSpawnWorkspaceScanAt = now
                local descendants = Workspace:GetDescendants()
                for i = 1, #descendants do
                    if i % 450 == 0 then
                        task.wait()
                        if State.SessionToken ~= watcherSessionToken then return nil end
                    end
                    local desc = descendants[i]
                    if desc and desc.Parent and desc:IsA("SpawnLocation") then
                        local dist = boatPos and (desc.Position - boatPos).Magnitude or math.huge
                        local lowName = string.lower(desc.Name)
                        local nameMatch = hasKeyword(lowName, BOAT_KEYWORDS, false)
                            or string.find(lowName, "detective", 1, true) ~= nil
                            or hasKeyword(lowName, STRICT_DEPOSIT_KEYWORDS, false)
                        if nameMatch and ((not boatPos) or dist <= 16) then
                            evaluateSpawnCandidate(desc, 120)
                        end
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

    local function captureSpawnPositionIfOnBoat(character)
        if not character or State.SessionToken ~= watcherSessionToken then return end
        local rootPart = character:WaitForChild("HumanoidRootPart", 3)
        if not rootPart or not rootPart.Parent or State.SessionToken ~= watcherSessionToken then return end
        task.wait(0.2)
        if not rootPart.Parent or State.SessionToken ~= watcherSessionToken then return end
        local lp = getLocalPlayer()
        if lp and lp.Character ~= character then return end

        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if humanoid and (humanoid.Sit or humanoid.SeatPart) then return end

        local spawnCF = rootPart.CFrame

        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = buildExcludeCharactersList()
        rp.IgnoreWater = true
        pcall(function() rp.RespectCanCollide = true end)

        local hit = Workspace:Raycast(spawnCF.Position + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), rp)
        if not hit or not hit.Instance or hit.Instance == Workspace.Terrain then return end

        local hitModel = findBoatModelFromPart(hit.Instance, false)
        if not hitModel and BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            if hit.Instance:IsDescendantOf(BoatMemory.BoatModel) then
                hitModel = BoatMemory.BoatModel
            end
        end
        if not hitModel then return end

        local seats = collectBoatSeats(hitModel, spawnCF.Position)
        local minSeatDist = select(1, getMinSeatDistance(spawnCF.Position, seats))
        if minSeatDist < 3.8 then return end

        BoatMemory.CapturedSpawnCF = spawnCF
        if BoatMemory.ManualLocked then
            if BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace) then
                BoatMemory.CapturedSpawnOffset = BoatMemory.RefPart.CFrame:ToObjectSpace(spawnCF)
            end
            return
        end

        if hitModel:IsDescendantOf(Workspace) then
            BoatMemory.BoatModel = hitModel
            local existingRef = BoatMemory.RefPart
            local ref = (existingRef and existingRef:IsDescendantOf(Workspace) and existingRef:IsDescendantOf(hitModel))
                and existingRef
                or pickBoatReferencePart(hitModel, hit.Instance)
            if ref and ref:IsDescendantOf(Workspace) then
                BoatMemory.RefPart = ref
                BoatMemory.DepositPart = ref
                BoatMemory.CapturedSpawnOffset = ref.CFrame:ToObjectSpace(spawnCF)
            end
        end
        Helpers.SafeUIBoat("Boat (Spawn Yakalandı)")
    end

    do
        local lp = getLocalPlayer()
        if lp then
            table.insert(Connections, lp.CharacterAdded:Connect(function(newChar)
                task.spawn(captureSpawnPositionIfOnBoat, newChar)
            end))
            if lp.Character then
                task.spawn(captureSpawnPositionIfOnBoat, lp.Character)
            end
        end
    end

    local function findDepositEvidencePrompt(searchCenter, radius, requireEnabled)
        local bestInst = nil
        local bestScore = -1
        local bestDist = math.huge
        local seen = {}

        local function consider(inst)
            if not inst or seen[inst] or not inst.Parent then return end
            seen[inst] = true
            local okDep, score = isStrictDepositEvidencePrompt(inst, requireEnabled == true)
            if not okDep then return end

            local pos = getPromptWorldPosition(inst)
            if not pos then return end
            local dist = searchCenter and (pos - searchCenter).Magnitude or 0
            if searchCenter and radius and dist > radius then return end

            if score > bestScore or (score == bestScore and dist < bestDist) then
                bestScore = score
                bestDist = dist
                bestInst = inst
            end
        end

        -- (1) BoatMemory.DepositPrompt
        if BoatMemory.DepositPrompt and BoatMemory.DepositPrompt:IsDescendantOf(Workspace) then
            consider(BoatMemory.DepositPrompt)
        end

        -- (2) BoatMemory.BoatModel:GetDescendants()
        if BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            for _, desc in ipairs(BoatMemory.BoatModel:GetDescendants()) do
                if desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
                    consider(desc)
                end
            end
        end

        -- (3) Core.AI.EnsureInteractiveRegistry + State.AI.InteractiveRegistry
        if Core.AI and typeof(Core.AI.EnsureInteractiveRegistry) == "function" then
            pcall(Core.AI.EnsureInteractiveRegistry)
        end
        if State.AI and type(State.AI.InteractiveRegistry) == "table" then
            for inst in pairs(State.AI.InteractiveRegistry) do
                if inst and inst.Parent and (inst:IsA("ProximityPrompt") or inst:IsA("ClickDetector")) then
                    consider(inst)
                end
            end
        end

        -- (4) Helpers.GetNearbyPartsSafe
        if searchCenter then
            for _, part in ipairs(Helpers.GetNearbyPartsSafe(searchCenter, radius or 30)) do
                if part and part.Parent and not Helpers.IsPlayerCharacterDescendant(part) then
                    Helpers.CollectPartInteractives(part, function(child)
                        if child:IsA("ProximityPrompt") or child:IsA("ClickDetector") then
                            consider(child)
                        end
                    end)
                end
            end
        end

        return bestInst, bestDist, bestScore
    end

    local function getBoatDepositTargetCandidates(model, refPart, prefoundSpawnPart, spawnAlreadyChecked)
        local candidates = {}
        local boatCF = model and model:IsDescendantOf(Workspace) and Helpers.GetTargetCFrame(model) or nil
        local boatPos = boatCF and boatCF.Position or (refPart and refPart:IsDescendantOf(Workspace) and refPart.Position or nil)
        local seatSafeRadius = tonumber(Config.BoatSeatSafeRadius) or 4.2

        local boatSeats = collectBoatSeats(model, boatPos)
        local boatRearDir = getBoatRearDirection(model, refPart)

        local function isClearOfSeats(pos)
            local minDist, nearSeat = getMinSeatDistance(pos, boatSeats)
            return minDist >= seatSafeRadius, nearSeat
        end

        local function adjustAwayFromSeats(cf)
            if not cf or #boatSeats == 0 then return cf end
            local clear, nearSeat = isClearOfSeats(cf.Position)
            if clear then return cf end

            local shiftDir = boatRearDir or flatDir(cf.Position - nearSeat.Position)
            local rightDir = Vector3.new(-shiftDir.Z, 0, shiftDir.X)
            local awayDir = flatDir(cf.Position - nearSeat.Position, shiftDir)
            local altDirs = {
                shiftDir,
                awayDir,
                rightDir,
                -rightDir,
                flatDir(shiftDir + rightDir),
                flatDir(shiftDir - rightDir),
            }
            local steps = { seatSafeRadius + 0.3, seatSafeRadius + 1.5, seatSafeRadius + 2.8 }

            local fallbackCF = nil
            for _, dir in ipairs(altDirs) do
                for _, step in ipairs(steps) do
                    local rawPos = nearSeat.Position + (dir * step)
                    local deckY, onBoat = getDeckFloorY(rawPos.X, rawPos.Z, cf.Position.Y, model)
                    local candPos = Vector3.new(rawPos.X, deckY, rawPos.Z)
                    if isClearOfSeats(candPos) then
                        local candCF = CFrame.new(candPos) * (cf - cf.Position)
                        if onBoat then
                            return candCF
                        elseif not fallbackCF then
                            fallbackCF = candCF
                        end
                    end
                end
            end

            return fallbackCF
        end

        local function pushUnique(cf, label)
            if not cf then return end
            cf = adjustAwayFromSeats(cf)
            if not cf then return end
            for _, existing in ipairs(candidates) do
                if (existing.CF.Position - cf.Position).Magnitude < 1.2 then
                    return
                end
            end
            table.insert(candidates, { CF = cf, Label = label })
        end

        -- 1. ManualLocked
        if BoatMemory.ManualLocked then
            if refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.RelativeOffset then
                pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.RelativeOffset), "ManuelKilit")
            elseif BoatMemory.DepositCFrame then
                pushUnique(BoatMemory.DepositCFrame, "ManuelKonum")
            end
        end

        -- 2. Canlı DepositPrompt (computeSafeStandingCFrameForPrompt)
        local livePrompt = nil
        if BoatMemory.DepositPrompt and isStrictDepositEvidencePrompt(BoatMemory.DepositPrompt, false) then
            livePrompt = BoatMemory.DepositPrompt
        elseif boatPos then
            livePrompt = findDepositEvidencePrompt(boatPos, 35, false)
        end
        if livePrompt then
            local promptStandCF, promptMeta = computeSafeStandingCFrameForPrompt(livePrompt, model, boatSeats, boatRearDir)
            if promptStandCF then
                BoatMemory.DepositPrompt = livePrompt
                BoatMemory.DepositPromptPos = promptMeta and promptMeta.PromptPos or getPromptWorldPosition(livePrompt)
                if refPart and refPart:IsDescendantOf(Workspace)
                    and promptMeta and promptMeta.MinSeatDist >= seatSafeRadius then
                    BoatMemory.DepositPromptRelativeOffset = refPart.CFrame:ToObjectSpace(promptStandCF)
                end
                pushUnique(promptStandCF, "CanlıPrompt")
            end
        end

        -- 3. BoatMemory.DepositPromptRelativeOffset
        if refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.DepositPromptRelativeOffset then
            pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.DepositPromptRelativeOffset), "PromptOfset")
        end

        -- 4. Tekne içi SpawnPart / SpawnRelativeOffset (koltuk korumalı)
        local spawnPart = prefoundSpawnPart
        if not spawnAlreadyChecked then
            spawnPart = findBoatSpawnPart(model, false)
        end
        if spawnPart and spawnPart:IsDescendantOf(Workspace) then
            pushUnique(getStandingCFrameOnPad(spawnPart, model), "SpawnPoint")
        elseif refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.SpawnRelativeOffset then
            pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.SpawnRelativeOffset), "SpawnOfset")
        end

        -- 5. LearnedSternOffset
        if refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.LearnedSternOffset then
            pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.LearnedSternOffset), "ÖğrenilenKıç")
        end

        -- 6. CapturedSpawnOffset / CapturedSpawnCF
        if refPart and refPart:IsDescendantOf(Workspace) and BoatMemory.CapturedSpawnOffset then
            pushUnique(refPart.CFrame:ToWorldSpace(BoatMemory.CapturedSpawnOffset), "RespawnOfset")
        elseif BoatMemory.CapturedSpawnCF then
            if (not boatPos) or (BoatMemory.CapturedSpawnCF.Position - boatPos).Magnitude <= 70 then
                pushUnique(BoatMemory.CapturedSpawnCF, "RespawnKonum")
            end
        end

        -- 7. DepositTouchPart
        if BoatMemory.DepositTouchPart and BoatMemory.DepositTouchPart:IsDescendantOf(Workspace) then
            pushUnique(getStandingCFrameOnPad(BoatMemory.DepositTouchPart, model), "TouchTeslim")
        end

        -- 8. Güverte raycast'lı kıç adayları (Kıçİç1/2/3, koltuksuz)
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

                local refDeckY = vs and (vs.Position.Y + 1.8)
                    or (refPart and (refPart.Position.Y + 2.0))
                    or (bbCF.Position.Y + math.min(bbSize.Y * 0.18, 2.2))

                local centerFlat = Vector3.new(bbCF.Position.X, refDeckY, bbCF.Position.Z)
                local rearDir = -fwd

                local sternSpecs = {
                    { Dist = math.max(halfLen - 5.2, 1.5), Label = "Kıçİç1" },
                    { Dist = math.max(halfLen - 3.6, 2.0), Label = "Kıçİç2" },
                    { Dist = math.max(halfLen - 2.2, 2.4), Label = "Kıçİç3" },
                }

                for _, spec in ipairs(sternSpecs) do
                    local rawPos = centerFlat + (rearDir * spec.Dist)
                    local deckY = getDeckFloorY(rawPos.X, rawPos.Z, refDeckY, model)
                    local sternPos = Vector3.new(rawPos.X, deckY, rawPos.Z)
                    pushUnique(Helpers.GetSafeLookCFrame(sternPos, centerFlat), spec.Label)
                end
            end
        end

        -- 9. RefKıç fallback
        if #candidates == 0 then
            if refPart and refPart:IsDescendantOf(Workspace) then
                local rearDir = -flatDir(refPart.CFrame.LookVector)
                local rawPos = refPart.Position + (rearDir * 5.0) + Vector3.new(0, 2.2, 0)
                local deckY = getDeckFloorY(rawPos.X, rawPos.Z, refPart.Position.Y + 2.0, model)
                pushUnique(Helpers.GetSafeLookCFrame(Vector3.new(rawPos.X, deckY, rawPos.Z), refPart.Position), "RefKıç")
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
        local character, rootPart, humanoid = Helpers.GetCharacterParts()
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
            BoatMemory.BoatModel = nil
            BoatMemory.RefPart = nil
            BoatMemory.DepositPart = nil
            BoatMemory.RelativeOffset = nil
            BoatMemory.DepositCFrame = standCF
        end

        if model and model.Parent then
            local prompt, touchPart = scanBoatInteractablesOnModel(model)
            if prompt then BoatMemory.DepositPrompt = prompt end
            if touchPart then BoatMemory.DepositTouchPart = touchPart end
            findBoatSpawnPart(model, false)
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
            Helpers.SafeUIBoat(hasLiveRef and "Doğrulandı (Kilitli)" or "Kayıtlı (Sabit)")
        elseif BoatMemory.SpawnPart and BoatMemory.SpawnPart:IsDescendantOf(Workspace) then
            Helpers.SafeUIBoat("Boat (Spawn Hazır)")
        elseif BoatMemory.Verified then
            Helpers.SafeUIBoat("Doğrulandı (" .. tostring(BoatMemory.LastDetectSource) .. ")")
        else
            Helpers.SafeUIBoat("Doğrulanamadı")
        end
    end

    function Core.Boat.GetLiveDepositCFrame(allowWorkspaceFallback)
        local refPart = (BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace))
            and BoatMemory.RefPart
            or ((BoatMemory.DepositPart and BoatMemory.DepositPart:IsDescendantOf(Workspace)) and BoatMemory.DepositPart or nil)

        local spawnPart = findBoatSpawnPart(BoatMemory.BoatModel, allowWorkspaceFallback == true)
        local candidates = getBoatDepositTargetCandidates(BoatMemory.BoatModel, refPart, spawnPart, true)
        if #candidates > 0 then
            BoatMemory.DepositCFrame = candidates[1].CF
            return candidates[1].CF, candidates[1].Label
        end

        if BoatMemory.ManualLocked and BoatMemory.DepositCFrame then
            return BoatMemory.DepositCFrame, "ManuelKonum"
        end
        return nil, nil
    end

    function Core.Boat.VerifyBoat(forceRescan)
        if BoatMemory.DepositPrompt and not isStrictDepositEvidencePrompt(BoatMemory.DepositPrompt, false) then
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
            local bcf = BoatMemory.BoatModel and Helpers.GetTargetCFrame(BoatMemory.BoatModel) or nil
            if not isSpawnPartValidForBoat(BoatMemory.SpawnPart, BoatMemory.BoatModel, bcf and bcf.Position or nil) then
                BoatMemory.SpawnPart = nil
            end
        end

        local liveCF, liveLabel = Core.Boat.GetLiveDepositCFrame(false)
        if (not liveCF) or forceRescan then
            Core.Boat.ScanBoat(true)
            liveCF, liveLabel = Core.Boat.GetLiveDepositCFrame(forceRescan == true)
        end

        if not liveCF then
            BoatMemory.Verified = false
            Helpers.SafeUIBoat("Bulunamadı (Bin / Kaydet)")
            return false, { Valid = false, Reason = "Boat veya Spawn Point bulunamadı" }
        end

        if BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            local p, t = scanBoatInteractablesOnModel(BoatMemory.BoatModel)
            if p then BoatMemory.DepositPrompt = p end
            if t then BoatMemory.DepositTouchPart = t end
            findBoatSpawnPart(BoatMemory.BoatModel, false)
        end

        local _, rootPart = Helpers.GetCharacterParts()
        local dist = rootPart and math.floor((rootPart.Position - liveCF.Position).Magnitude) or -1
        local hasSpawn = (BoatMemory.SpawnPart ~= nil) or (BoatMemory.CapturedSpawnOffset ~= nil) or (BoatMemory.CapturedSpawnCF ~= nil)
        local hasInteract = (BoatMemory.DepositPrompt ~= nil) or (BoatMemory.DepositTouchPart ~= nil)
        local isDynamic = (BoatMemory.RefPart ~= nil) or (BoatMemory.BoatModel ~= nil) or (BoatMemory.SpawnPart ~= nil)

        BoatMemory.Verified = true
        BoatMemory.VerifiedAt = os.clock()

        local tag
        if BoatMemory.ManualLocked then
            tag = "Kıç Kilitli"
        elseif hasInteract then
            tag = "Boat+Deposit"
        elseif hasSpawn then
            tag = "Boat (Spawn Kilitli)"
        else
            tag = "Boat Hazır"
        end

        if dist >= 0 then
            Helpers.SafeUIBoat(string.format("%s (%dm)", tag, dist))
        else
            Helpers.SafeUIBoat(tag)
        end

        return true, {
            Valid = true,
            CFrame = liveCF,
            TargetLabel = liveLabel,
            Distance = dist,
            HasSpawn = hasSpawn,
            HasInteract = hasInteract,
            IsDynamic = isDynamic,
            ManualLocked = BoatMemory.ManualLocked == true,
            Source = BoatMemory.LastDetectSource,
        }
    end

    function Core.Boat.ScanBoat(forceMapScan)
        local underModel, underRef = detectBoatUnderPlayer(true)
        if underModel or underRef then
            if not BoatMemory.ManualLocked then
                bindBoatMemory(underModel, underRef, nil, false, "Boat")
            else
                if not BoatMemory.BoatModel and underModel and underModel:IsDescendantOf(Workspace) then
                    BoatMemory.BoatModel = underModel
                end
                if BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
                    local p, t = scanBoatInteractablesOnModel(BoatMemory.BoatModel)
                    if p then BoatMemory.DepositPrompt = p end
                    if t then BoatMemory.DepositTouchPart = t end
                    findBoatSpawnPart(BoatMemory.BoatModel, false)
                end
                BoatMemory.Verified = true
            end
            return true
        end

        if not forceMapScan and Core.Boat.GetLiveDepositCFrame(false) then
            BoatMemory.Verified = true
            return true
        end

        local now = os.clock()
        if not forceMapScan and (now - lastMapScanAt) < 7 then
            return false
        end
        lastMapScanAt = now

        local _, rootPart = Helpers.GetCharacterParts()
        local playerPos = rootPart and rootPart.Position or Vector3.zero
        local knownBoatPos = nil
        if BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
            local kcf = Helpers.GetTargetCFrame(BoatMemory.BoatModel)
            knownBoatPos = kcf and kcf.Position or nil
        elseif BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace) then
            knownBoatPos = BoatMemory.RefPart.Position
        elseif BoatMemory.CapturedSpawnCF then
            knownBoatPos = BoatMemory.CapturedSpawnCF.Position
        end

        local descendants = Workspace:GetDescendants()

        local bestModel, bestRef, bestPrompt = nil, nil, nil
        local bestScore = -1
        local bestDist = math.huge
        local bestOffBoat = nil

        for i = 1, #descendants do
            if i % 450 == 0 then
                task.wait()
                if State.SessionToken ~= watcherSessionToken then return false end
            end
            local obj = descendants[i]
            if obj and obj.Parent and not Helpers.IsPlayerCharacterDescendant(obj) then
                if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
                    local okDep, depScore = isStrictDepositEvidencePrompt(obj, false)
                    if okDep then
                        local cf = Helpers.GetTargetCFrame(obj)
                        if cf then
                            local dist = (cf.Position - playerPos).Magnitude
                            local onBoat = isInstanceOnKnownBoat(obj)
                            if onBoat then
                                local score = depScore + 50
                                if score > bestScore or (score == bestScore and dist < bestDist) then
                                    bestScore = score
                                    bestDist = dist
                                    bestPrompt = obj
                                    local anchorPart = resolvePromptAnchorPart(obj)
                                    bestModel = findBoatModelFromPart(anchorPart or obj.Parent, false)
                                    bestRef = pickBoatReferencePart(bestModel, anchorPart)
                                end
                            else
                                local offScore = (depScore >= 200) and 90 or 75
                                if (not bestOffBoat)
                                    or offScore > bestOffBoat.Score
                                    or (offScore == bestOffBoat.Score and dist < bestOffBoat.Dist) then
                                    local anchorPart = resolvePromptAnchorPart(obj)
                                    bestOffBoat = {
                                        Prompt = obj,
                                        Anchor = anchorPart,
                                        Pos = cf.Position,
                                        Score = offScore,
                                        Dist = dist,
                                    }
                                end
                            end
                        end
                    end
                elseif obj:IsA("Model") and not isOversizedOrMapModel(obj) then
                    local lowName = string.lower(obj.Name)
                    local nameKind = classifyBoatName(lowName)
                    if nameKind ~= nil then
                        local ref = pickBoatReferencePart(obj, nil)
                        if ref then
                            local hasSeat = obj:FindFirstChildWhichIsA("VehicleSeat", true) ~= nil
                            local score
                            if nameKind == "exact" then
                                score = 150 + (hasSeat and 35 or 0)
                            elseif nameKind == "boat" then
                                score = 105 + (hasSeat and 35 or 0)
                            else
                                score = 55 + (hasSeat and 15 or 0)
                            end
                            local dist = (ref.Position - playerPos).Magnitude
                            if score > bestScore or (score == bestScore and dist < bestDist) then
                                bestScore = score
                                bestDist = dist
                                bestModel = obj
                                bestRef = ref
                            end
                        end
                    end
                elseif obj:IsA("VehicleSeat") then
                    local model = findBoatModelFromPart(obj, false)
                    local modelKind = model and classifyBoatName(model.Name) or nil
                    local seatKind = classifyBoatName(obj.Name)
                    local score
                    if modelKind == "exact" then
                        score = 145
                    elseif modelKind == "boat" or seatKind == "boat" or seatKind == "exact" then
                        score = 115
                    else
                        score = 30
                    end
                    local dist = (obj.Position - playerPos).Magnitude
                    if score > bestScore or (score == bestScore and dist < bestDist) then
                        bestScore = score
                        bestDist = dist
                        bestModel = model
                        bestRef = obj
                    end
                end
            end
        end

        if bestOffBoat then
            local foundBoatPos = (bestRef and bestRef:IsDescendantOf(Workspace) and bestRef.Position)
                or (bestModel and bestModel:IsDescendantOf(Workspace) and (Helpers.GetTargetCFrame(bestModel) and Helpers.GetTargetCFrame(bestModel).Position))
                or knownBoatPos
            if bestScore >= 105 then
                -- Gerçek tekne adayı bulundu; tekne dışı prompt yalnızca tekneye makul mesafedeyse prompt olarak bağla
                if not bestPrompt and foundBoatPos and (bestOffBoat.Pos - foundBoatPos).Magnitude <= 45 then
                    bestPrompt = bestOffBoat.Prompt
                end
            else
                -- Gerçek tekne modeli bulunamadıysa onBoat == false prompt'u mesafe kontrollü fallback olarak değerlendir
                local withinKnownRange = (not foundBoatPos) or ((bestOffBoat.Pos - foundBoatPos).Magnitude <= 85)
                if withinKnownRange and bestOffBoat.Score > bestScore then
                    bestScore = bestOffBoat.Score
                    bestPrompt = bestOffBoat.Prompt
                    bestModel = findBoatModelFromPart(bestOffBoat.Anchor or bestOffBoat.Prompt.Parent, false)
                    bestRef = pickBoatReferencePart(bestModel, bestOffBoat.Anchor)
                end
            end
        end

        if bestPrompt or bestRef or bestModel then
            if bestPrompt then BoatMemory.DepositPrompt = bestPrompt end
            if BoatMemory.ManualLocked then
                if not BoatMemory.BoatModel and bestModel and bestModel:IsDescendantOf(Workspace) then
                    BoatMemory.BoatModel = bestModel
                end
                if BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) then
                    local p, t = scanBoatInteractablesOnModel(BoatMemory.BoatModel)
                    if p then BoatMemory.DepositPrompt = p end
                    if t then BoatMemory.DepositTouchPart = t end
                end
                BoatMemory.Verified = true
                return true
            end
            bindBoatMemory(bestModel, bestRef, nil, false, bestModel and bestModel.Name or "Boat")
            return true
        end

        local fallbackSpawn = findBoatSpawnPart(nil, forceMapScan == true)
        if fallbackSpawn then
            BoatMemory.Verified = true
            Helpers.SafeUIBoat("Spawn Point Hazır")
            return true
        end

        BoatMemory.Verified = false
        Helpers.SafeUIBoat("Bulunamadı (Bin / Kaydet)")
        return false
    end

    function Core.Boat.SealManualPoint()
        local _, rootPart, humanoid = Helpers.GetCharacterParts()
        if not rootPart or not humanoid then
            Helpers.SafeUIStatus("Karakter hazır değil, tekne kaydedilemedi.")
            return false
        end

        if humanoid.Sit or humanoid.SeatPart then
            Helpers.UnseatCharacter(humanoid, rootPart)
            _, rootPart, humanoid = Helpers.GetCharacterParts()
            if not rootPart or not humanoid then
                Helpers.SafeUIStatus("Karakter hazır değil, tekne kaydedilemedi.")
                return false
            end
            if humanoid.Sit or humanoid.SeatPart then
                Helpers.SafeUIStatus("Koltuktan kalkılamadı! Önce koltuktan inip tekrar 'Tekne Kaydet'e basın.")
                return false
            end
        end

        local model, refPart = detectBoatUnderPlayer(true)

        if not refPart then
            local parts = Helpers.GetNearbyPartsSafe(rootPart.Position, 30)
            local bestDist = math.huge
            for _, part in ipairs(parts) do
                if part and part.Parent and not Helpers.IsPlayerCharacterDescendant(part) then
                    local m = findBoatModelFromPart(part, false)
                    local partKind = classifyBoatName(part.Name)
                    if part:IsA("VehicleSeat") or m or partKind == "boat" or partKind == "exact" then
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

        if not refPart then
            BoatMemory.BoatModel = nil
            BoatMemory.RefPart = nil
            BoatMemory.DepositPart = nil
            BoatMemory.RelativeOffset = nil
            BoatMemory.CapturedSpawnOffset = nil
            BoatMemory.SpawnRelativeOffset = nil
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

        Helpers.SafeUIStatus("Tam Deposit/Spawn konumu tekneye dinamik kilitlendi!")
        return true
    end

    local function fmtVec(v)
        if typeof(v) ~= "Vector3" then return "nil" end
        return string.format("(%.1f,%.1f,%.1f)", v.X, v.Y, v.Z)
    end

    local function fmtNum(n)
        if type(n) ~= "number" or n ~= n or n == math.huge then return "inf" end
        return string.format("%.2f", n)
    end

    local function recordBoatDebug(trace)
        if type(trace) ~= "table" then return end
        trace.Timestamp = os.clock()
        BoatMemory.LastDebugTrace = trace
        if Config.BoatDebugLog ~= false then
            local targetPos = (typeof(trace.TargetCF) == "CFrame") and trace.TargetCF.Position or trace.TargetPos
            local line = string.format(
                "[BoatDebug] Stage=%s | Label=%s | Target=%s | PromptDist=%s | MinSeatDist=%s | MaxDist=%s | Enabled=%s | Hold=%s | Method=%s | Count=%s->%s | Outcome=%s",
                tostring(trace.Stage or "-"),
                tostring(trace.Label or "-"),
                fmtVec(targetPos),
                fmtNum(trace.PromptDist),
                fmtNum(trace.MinSeatDist),
                fmtNum(trace.PromptMaxDist),
                tostring(trace.PromptEnabled),
                fmtNum(trace.HoldDuration),
                tostring(trace.Method or "-"),
                tostring(trace.StartCount ~= nil and trace.StartCount or "-"),
                tostring(trace.FinalCount ~= nil and trace.FinalCount or "-"),
                tostring(trace.Outcome or "-")
            )
            pcall(print, line)
        end
    end

    function Core.Boat.GetLastDebugTrace()
        return BoatMemory.LastDebugTrace
    end

    local function gatherPromptDebugMetrics(prompt, charPos, boatModel)
        local pDist = nil
        local pMax = nil
        local pEnabled = nil
        local pHold = nil
        local minSeat = nil

        if prompt and prompt.Parent then
            local pPos = getPromptWorldPosition(prompt)
            if pPos and charPos then
                pDist = (charPos - pPos).Magnitude
            end
            if prompt:IsA("ProximityPrompt") then
                pMax = tonumber(prompt.MaxActivationDistance)
                pEnabled = prompt.Enabled
                pHold = tonumber(prompt.HoldDuration)
            elseif prompt:IsA("ClickDetector") then
                pMax = tonumber(prompt.MaxActivationDistance)
                pEnabled = (pMax or 0) > 0
                pHold = 0
            end
        end

        if charPos then
            local seats = collectBoatSeats(boatModel, charPos)
            minSeat = select(1, getMinSeatDistance(charPos, seats))
        end

        return pDist, minSeat, pMax, pEnabled, pHold
    end

    local function waitForDepositEvidenceAtStern(maxWait, checkAliveFn)
        local deadline = os.clock() + (tonumber(maxWait) or 2.0)
        local approachedInactivePrompt = nil

        while os.clock() < deadline do
            if checkAliveFn and not checkAliveFn() then return nil end
            local _, rp = Helpers.GetCharacterParts()
            if not rp then return nil end

            local activeFound = findDepositEvidencePrompt(rp.Position, 30, true)
            if activeFound then
                return activeFound
            end

            local inactiveFound = findDepositEvidencePrompt(rp.Position, 35, false)
            if inactiveFound and inactiveFound ~= approachedInactivePrompt then
                approachedInactivePrompt = inactiveFound
                local boatModel = BoatMemory.BoatModel or findBoatModelFromPart(resolvePromptAnchorPart(inactiveFound) or inactiveFound.Parent, false)
                local seats = collectBoatSeats(boatModel, rp.Position)
                local rearDir = getBoatRearDirection(boatModel, BoatMemory.RefPart)
                local standCF = computeSafeStandingCFrameForPrompt(inactiveFound, boatModel, seats, rearDir)

                if standCF and (rp.Position - standCF.Position).Magnitude > 1.5 then
                    Helpers.MoveToCFrame(standCF, Vector3.zero, checkAliveFn, {
                        PrecisionSnap = true,
                        KeepTargetRotation = true,
                        SkipCloseThreshold = 0.8,
                        SnapThreshold = 0.9,
                        ArrivalTolerance = 2.0,
                    })
                    local _, rpAfter, humAfter = Helpers.GetCharacterParts()
                    if rpAfter then
                        Helpers.UnseatCharacter(humAfter, rpAfter)
                    end
                end

                local enableDeadline = os.clock() + 1.5
                while os.clock() < enableDeadline do
                    if checkAliveFn and not checkAliveFn() then return nil end
                    if isStrictDepositEvidencePrompt(inactiveFound, true) then
                        return inactiveFound
                    end
                    local _, rpPoll = Helpers.GetCharacterParts()
                    if rpPoll then
                        local otherActive = findDepositEvidencePrompt(rpPoll.Position, 30, true)
                        if otherActive then
                            return otherActive
                        end
                    end
                    task.wait(0.08)
                end
            end

            task.wait(0.08)
        end

        local _, rpFinal = Helpers.GetCharacterParts()
        return rpFinal and findDepositEvidencePrompt(rpFinal.Position, 30, true) or nil
    end

    function Core.Boat.GoToBoat(checkAliveFn, fromDeposit)
        local myThread = coroutine.running()
        local function effectiveAliveFn()
            if State.SessionToken ~= watcherSessionToken then return false end
            if checkAliveFn and not checkAliveFn() then return false end
            return true
        end

        if not effectiveAliveFn() then
            return false, nil
        end

        if isGoingToBoat and goToBoatOwnerThread ~= myThread then
            Helpers.SafeUIStatus("Tekneye gidiş zaten sürüyor...")
            return false, nil
        end

        if fromDeposit ~= true then
            if checkAliveFn == nil then
                if genv.AutoDetective or State.LoopRunning then
                    if Core.Patrol and typeof(Core.Patrol.Stop) == "function" then
                        pcall(Core.Patrol.Stop, nil)
                    end
                end
                if State.CooldownRefreshing then
                    if Core.Cooldown and typeof(Core.Cooldown.Stop) == "function" then
                        pcall(Core.Cooldown.Stop, nil)
                    end
                end
            end
        end

        local acquiredGoLock = false
        if not isGoingToBoat then
            isGoingToBoat = true
            goToBoatOwnerThread = myThread
            acquiredGoLock = true
        end

        local okGo, resArrived, resCF = pcall(function()
            if not effectiveAliveFn() then return false, nil end
            local valid, info = Core.Boat.VerifyBoat(false)
            if not effectiveAliveFn() then return false, nil end
            if not valid then
                Helpers.SafeUIStatus("Boat & Spawn Point aranıyor...")
                valid, info = Core.Boat.VerifyBoat(true)
                if not effectiveAliveFn() then return false, nil end
            end
            if not valid or not info or not info.CFrame then
                Helpers.SafeUIStatus("Boat bulunamadı! Tekneye binin veya 'Tekne Kaydet'e basın.")
                recordBoatDebug({
                    Stage = "GoToBoat",
                    Label = "None",
                    Method = "VerifyBoat",
                    Outcome = "BoatNotFound",
                })
                return false, nil
            end

            local _, rootPart, humanoid = Helpers.GetCharacterParts()
            if not rootPart then
                Helpers.SafeUIStatus("Karakter hazır değil, tekneye gidilemedi.")
                return false, nil
            end

            local targetCF = info.CFrame
            local targetLabel = info.TargetLabel or (info.HasInteract and "CanlıPrompt" or (info.HasSpawn and "SpawnPoint" or "KıçGüverte"))

            -- Aşama 1: Kıç Yaklaşım
            Helpers.UnseatCharacter(humanoid, rootPart)
            if not effectiveAliveFn() then return false, nil end
            Helpers.RequestStreamAt(targetCF.Position)
            Helpers.SafeUIStatus(info.HasInteract and "Tekne 'Deposit Evidence' noktasına gidiliyor..." or "Tekne kıç güvertesine gidiliyor...")

            local arrived = Helpers.MoveToCFrame(targetCF, Vector3.zero, effectiveAliveFn, {
                PrecisionSnap = true,
                KeepTargetRotation = true,
                ArrivalTolerance = 4.0,
            })
            if not arrived or not effectiveAliveFn() then
                local _, rpFail = Helpers.GetCharacterParts()
                local pDistF, minSeatF, pMaxF, pEnF, pHoldF = gatherPromptDebugMetrics(BoatMemory.DepositPrompt, rpFail and rpFail.Position or nil, BoatMemory.BoatModel)
                recordBoatDebug({
                    Stage = "GoToBoat:Stage1",
                    Label = targetLabel,
                    TargetCF = targetCF,
                    PromptDist = pDistF,
                    MinSeatDist = minSeatF,
                    PromptMaxDist = pMaxF,
                    PromptEnabled = pEnF,
                    HoldDuration = pHoldF,
                    Method = "MoveToCFrame",
                    Outcome = "Stage1Failed",
                })
                return false, nil
            end

            -- Aşama 2: Stream & Prompt Re-Align
            local _, rpStage2, humStage2 = Helpers.GetCharacterParts()
            if not rpStage2 then return false, nil end
            Helpers.UnseatCharacter(humStage2, rpStage2)

            local livePrompt = findDepositEvidencePrompt(rpStage2.Position, 35, false)
            if not livePrompt then
                Helpers.RequestStreamAtSync(targetCF.Position, 1.0)
                task.wait(0.20)
                if not effectiveAliveFn() then return false, nil end
                _, rpStage2 = Helpers.GetCharacterParts()
                if not rpStage2 then return false, nil end
                livePrompt = findDepositEvidencePrompt(rpStage2.Position, 35, false)
            end

            if not livePrompt then
                local liveAfter = Core.Boat.GetLiveDepositCFrame(false)
                if liveAfter and (rpStage2.Position - liveAfter.Position).Magnitude > 3.5 then
                    Helpers.MoveToCFrame(liveAfter, Vector3.zero, effectiveAliveFn, {
                        PrecisionSnap = true,
                        KeepTargetRotation = true,
                        ArrivalTolerance = 3.5,
                    })
                    _, rpStage2 = Helpers.GetCharacterParts()
                    if rpStage2 then
                        livePrompt = findDepositEvidencePrompt(rpStage2.Position, 35, false)
                    end
                    targetCF = liveAfter
                end
            end

            if livePrompt and rpStage2 and effectiveAliveFn() then
                local seatSafeRadius = tonumber(Config.BoatSeatSafeRadius) or 4.2
                local boatModel = BoatMemory.BoatModel or findBoatModelFromPart(resolvePromptAnchorPart(livePrompt) or livePrompt.Parent, false)
                local seats = collectBoatSeats(boatModel, rpStage2.Position)
                local rearDir = getBoatRearDirection(boatModel, BoatMemory.RefPart)
                local promptStandCF, promptMeta = computeSafeStandingCFrameForPrompt(livePrompt, boatModel, seats, rearDir)

                BoatMemory.DepositPrompt = livePrompt
                BoatMemory.DepositPromptPos = (promptMeta and promptMeta.PromptPos) or getPromptWorldPosition(livePrompt)
                if promptStandCF and BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace)
                    and promptMeta and promptMeta.MinSeatDist >= seatSafeRadius then
                    BoatMemory.DepositPromptRelativeOffset = BoatMemory.RefPart.CFrame:ToObjectSpace(promptStandCF)
                end

                if promptStandCF and promptMeta then
                    local distToStand = (rpStage2.Position - promptStandCF.Position).Magnitude
                    local curPromptDist = (rpStage2.Position - promptMeta.PromptPos).Magnitude
                    if distToStand > 1.8 or curPromptDist > promptMeta.MaxAllowedDist then
                        Helpers.SafeUIStatus("Tekne 'Deposit Evidence' hizalanıyor...")
                        Helpers.MoveToCFrame(promptStandCF, Vector3.zero, effectiveAliveFn, {
                            PrecisionSnap = true,
                            KeepTargetRotation = true,
                            SkipCloseThreshold = 0.8,
                            SnapThreshold = 0.9,
                            ArrivalTolerance = 2.0,
                        })
                        targetCF = promptStandCF
                        targetLabel = "PromptReAlign"
                    end
                end
            end

            if not effectiveAliveFn() then return false, nil end

            local _, rpFinal, humFinal = Helpers.GetCharacterParts()
            if not rpFinal then return false, nil end
            Helpers.UnseatCharacter(humFinal, rpFinal)
            if not rpFinal.Parent then return false, nil end
            local lookTargetPos = (livePrompt and getPromptWorldPosition(livePrompt))
                or (BoatMemory.BoatModel and BoatMemory.BoatModel:IsDescendantOf(Workspace) and (Helpers.GetTargetCFrame(BoatMemory.BoatModel) and Helpers.GetTargetCFrame(BoatMemory.BoatModel).Position))
            if lookTargetPos then
                pcall(function()
                    rpFinal.CFrame = Helpers.GetSafeLookCFrame(rpFinal.Position, lookTargetPos)
                    rpFinal.AssemblyLinearVelocity = Vector3.zero
                end)
            end

            if not effectiveAliveFn() then return false, nil end

            local pDist, minSeat, pMax, pEn, pHold = gatherPromptDebugMetrics(
                livePrompt or BoatMemory.DepositPrompt,
                rpFinal and rpFinal.Position or nil,
                BoatMemory.BoatModel
            )
            recordBoatDebug({
                Stage = "GoToBoat",
                Label = targetLabel,
                TargetCF = targetCF,
                PromptDist = pDist,
                MinSeatDist = minSeat,
                PromptMaxDist = pMax,
                PromptEnabled = pEn,
                HoldDuration = pHold,
                Method = livePrompt and "TwoStage+PromptAlign" or "TwoStage",
                Outcome = "Arrived",
            })

            Core.Boat.VerifyBoat(false)
            return arrived, targetCF or Core.Boat.GetLiveDepositCFrame(false) or info.CFrame
        end)

        if acquiredGoLock and goToBoatOwnerThread == myThread then
            isGoingToBoat = false
            goToBoatOwnerThread = nil
        end

        if not okGo then
            warn("[GoToBoat] Hata:", resArrived)
            return false, nil
        end
        return resArrived == true, resCF
    end

    local function triggerDepositEvidencePrompt(inst, checkAliveFn, startCount)
        if not isStrictDepositEvidencePrompt(inst, true) then
            return false, "PromptInvalid"
        end

        local startNum = tonumber(startCount) or 0
        local _, rootPart, humanoid = Helpers.GetCharacterParts()
        if not rootPart then return false, "NoCharacter" end
        Helpers.UnseatCharacter(humanoid, rootPart)
        if checkAliveFn and not checkAliveFn() then return false, "Aborted" end

        local rawOrigMaxDist = nil
        local origMaxDist = 8
        local origLOS = nil
        local hold = 0
        if inst:IsA("ProximityPrompt") then
            pcall(function()
                origLOS = inst.RequiresLineOfSight
                rawOrigMaxDist = inst.MaxActivationDistance
                origMaxDist = math.max(tonumber(rawOrigMaxDist) or 8, 4)
                hold = math.max(tonumber(inst.HoldDuration) or 0, 0)
            end)
        elseif inst:IsA("ClickDetector") then
            pcall(function()
                rawOrigMaxDist = inst.MaxActivationDistance
                origMaxDist = math.max(tonumber(rawOrigMaxDist) or 8, 4)
            end)
        end

        local promptPos = getPromptWorldPosition(inst)
        if not promptPos then return false, "NoPromptPos" end

        local margin = tonumber(Config.BoatPromptApproachMargin) or 1.5
        local safeRange = math.clamp(origMaxDist - margin, 2.2, math.min(origMaxDist * 0.85, 7.5))
        local promptDist = (rootPart.Position - promptPos).Magnitude

        if promptDist > safeRange then
            local boatModel = BoatMemory.BoatModel or findBoatModelFromPart(resolvePromptAnchorPart(inst) or inst.Parent, false)
            local seats = collectBoatSeats(boatModel, promptPos)
            local rearDir = getBoatRearDirection(boatModel, BoatMemory.RefPart)
            local standCF = computeSafeStandingCFrameForPrompt(inst, boatModel, seats, rearDir)
            if standCF then
                Helpers.MoveToCFrame(standCF, Vector3.zero, checkAliveFn, {
                    PrecisionSnap = true,
                    KeepTargetRotation = true,
                    SkipCloseThreshold = 0.8,
                    SnapThreshold = 0.9,
                    ArrivalTolerance = 2.0,
                })
            end

            _, rootPart, humanoid = Helpers.GetCharacterParts()
            if not rootPart then return false, "NoCharacterAfterApproach" end
            Helpers.UnseatCharacter(humanoid, rootPart)
            if checkAliveFn and not checkAliveFn() then return false, "Aborted" end

            promptPos = getPromptWorldPosition(inst) or promptPos
            promptDist = (rootPart.Position - promptPos).Magnitude

            if promptDist > (origMaxDist + 0.5) then
                local pDistLog, minSeatLog, pMaxLog, pEnLog, pHoldLog = gatherPromptDebugMetrics(inst, rootPart.Position, boatModel)
                recordBoatDebug({
                    Stage = "TriggerPrompt",
                    Label = "ApproachCheck",
                    TargetPos = promptPos,
                    PromptDist = pDistLog or promptDist,
                    MinSeatDist = minSeatLog,
                    PromptMaxDist = pMaxLog or origMaxDist,
                    PromptEnabled = pEnLog,
                    HoldDuration = pHoldLog or hold,
                    Method = "None",
                    StartCount = startNum,
                    Outcome = "OutOfRange",
                })
                return false, "OutOfRange"
            end
        end

        pcall(function()
            rootPart.CFrame = Helpers.GetSafeLookCFrame(rootPart.Position, promptPos)
            rootPart.AssemblyLinearVelocity = Vector3.zero
        end)

        if checkAliveFn and not checkAliveFn() then return false, "Aborted" end
        if not isStrictDepositEvidencePrompt(inst, true) then return false, "PromptDisabled" end

        local lp = getLocalPlayer()
        local counterDropped = false
        local function checkCounterDropped()
            if startNum <= 0 then return false end
            local cNow = tonumber(select(1, Core.EvidenceCounter.Sync())) or startNum
            if cNow < startNum then
                counterDropped = true
                return true
            end
            return false
        end

        if inst:IsA("ProximityPrompt") then
            pcall(function()
                Helpers.TrackPromptRestore(inst, origLOS, rawOrigMaxDist)
                inst.RequiresLineOfSight = false
                inst.MaxActivationDistance = math.max(origMaxDist, promptDist + 1.5)
            end)

            local fired = false
            local triedTrigger = false
            local methodUsed = "None"
            local c1 = nil
            pcall(function()
                c1 = Helpers.TrackTempConn(inst.Triggered:Connect(function(plr)
                    if not lp or plr == lp then fired = true end
                end))
            end)

            -- Yöntem 1: fireproximityprompt (erken çıkışlı bekleme)
            if typeof(fireproximityprompt) == "function" then
                methodUsed = "fireproximityprompt"
                triedTrigger = true
                pcall(fireproximityprompt, inst)
                local waitLimit = math.clamp(hold + 0.45, 0.35, 2.2)
                local waitDeadline = os.clock() + waitLimit
                while os.clock() < waitDeadline do
                    if fired or (not inst.Parent) or (not inst.Enabled) or checkCounterDropped() then
                        break
                    end
                    if checkAliveFn and not checkAliveFn() then
                        break
                    end
                    task.wait(0.05)
                end
            end

            local promptConsumed = triedTrigger and ((not inst.Parent) or (not inst.Enabled))

            -- Yöntem 2: InputHoldBegin / InputHoldEnd (yalnızca Yöntem 1 doğrulanmadıysa)
            if not (fired or promptConsumed or counterDropped)
                and inst.Parent and inst.Enabled
                and ((not checkAliveFn) or checkAliveFn()) then
                methodUsed = (methodUsed == "None") and "InputHold" or (methodUsed .. "+InputHold")
                triedTrigger = true
                pcall(function() inst:InputHoldBegin() end)
                local holdWait = math.max(hold + 0.25, 0.30)
                local holdDeadline = os.clock() + holdWait
                while os.clock() < holdDeadline do
                    if fired or (not inst.Parent) or (not inst.Enabled) or checkCounterDropped() then
                        break
                    end
                    if checkAliveFn and not checkAliveFn() then
                        break
                    end
                    task.wait(0.05)
                end
                pcall(function() inst:InputHoldEnd() end)

                if not (fired or counterDropped) and inst.Parent and inst.Enabled then
                    local settleDeadline = os.clock() + 0.20
                    while os.clock() < settleDeadline do
                        if fired or (not inst.Parent) or (not inst.Enabled) or checkCounterDropped() then
                            break
                        end
                        if checkAliveFn and not checkAliveFn() then
                            break
                        end
                        task.wait(0.05)
                    end
                end
                promptConsumed = triedTrigger and ((not inst.Parent) or (not inst.Enabled))
            end

            if c1 then
                Helpers.UntrackTempConn(c1)
                c1 = nil
            end
            Helpers.RestoreTrackedPrompt(inst)
            return (fired or promptConsumed or counterDropped), methodUsed
        elseif inst:IsA("ClickDetector") then
            if typeof(fireclickdetector) == "function" then
                local okClick = pcall(fireclickdetector, inst)
                if okClick then
                    local clickDeadline = os.clock() + 0.35
                    while os.clock() < clickDeadline do
                        if (not inst.Parent) or inst.MaxActivationDistance <= 0 or checkCounterDropped() then
                            break
                        end
                        if checkAliveFn and not checkAliveFn() then
                            break
                        end
                        task.wait(0.05)
                    end
                    local consumed = (not inst.Parent) or inst.MaxActivationDistance <= 0
                    return (counterDropped or consumed or startNum <= 0), "fireclickdetector"
                end
            end
        end
        return false, "Unsupported"
    end

    function Core.Boat.DepositAtBoat(fromAutoLoop)
        if isDepositing or isGoingToBoat then return false, "Tekne işlemi zaten sürüyor" end

        if fromAutoLoop ~= true then
            if genv.AutoDetective or State.LoopRunning then
                if Core.Patrol and typeof(Core.Patrol.Stop) == "function" then
                    pcall(Core.Patrol.Stop, nil)
                end
            end
            if State.CooldownRefreshing then
                if Core.Cooldown and typeof(Core.Cooldown.Stop) == "function" then
                    pcall(Core.Cooldown.Stop, nil)
                end
            end
        end

        local myThread = coroutine.running()
        isDepositing = true
        depositOwnerThread = myThread

        local ok, result, reason = pcall(function()
            local checkAlive = function()
                if fromAutoLoop then
                    return genv.AutoDetective == true and State.SessionToken == watcherSessionToken
                end
                return State.SessionToken == watcherSessionToken
            end

            local startCount = tonumber(select(1, Core.EvidenceCounter.Sync())) or tonumber(State.CurrentCollected) or 0
            local arrived, goCF = Core.Boat.GoToBoat(checkAlive, true)
            if not arrived then
                recordBoatDebug({
                    Stage = "DepositAtBoat",
                    Label = "GoToBoat",
                    Method = "GoToBoat",
                    StartCount = startCount,
                    FinalCount = tonumber(select(1, Core.EvidenceCounter.Sync())) or startCount,
                    Outcome = "Fail:GoToBoat",
                })
                return false, "Tekneye ulaşılamadı"
            end

            local depositPhaseStart = os.clock()
            local maxTotalSeconds = 12.0
            local seatSafeRadius = tonumber(Config.BoatSeatSafeRadius) or 4.2

            local _, rootPart, humanoid = Helpers.GetCharacterParts()
            if not rootPart then return false, "Karakter hazır değil" end
            Helpers.UnseatCharacter(humanoid, rootPart)

            local function tryTouchDepositAndCheck(rpCur)
                local touchPart = BoatMemory.DepositTouchPart
                if touchPart and touchPart:IsDescendantOf(Workspace) and rpCur and rpCur.Parent then
                    if typeof(firetouchinterest) == "function" then
                        pcall(function()
                            firetouchinterest(rpCur, touchPart, 0)
                            task.wait(0.08)
                            if rpCur.Parent and touchPart:IsDescendantOf(Workspace) then
                                firetouchinterest(rpCur, touchPart, 1)
                            end
                        end)
                        task.wait(0.14)
                    end
                end
                local curCount = tonumber(select(1, Core.EvidenceCounter.Sync())) or 0
                if startCount > 0 and (curCount < startCount or curCount == 0) then
                    if curCount == 0 then
                        table.clear(State.CountedEvidenceObjects)
                        State.VerifiedCollected = 0
                    end
                    recordBoatDebug({
                        Stage = "DepositAtBoat",
                        Label = "TouchTeslim",
                        TargetCF = goCF,
                        Method = "firetouchinterest",
                        StartCount = startCount,
                        FinalCount = curCount,
                        Outcome = "Success:Touch",
                    })
                    Helpers.SafeUIStatus("Kanıtlar tekneye temas (Touch) ile teslim edildi!")
                    return true
                end
                return false
            end

            if tryTouchDepositAndCheck(rootPart) then
                return true, "Touch ile teslim edildi"
            end
            if not checkAlive() then return false, "İşlem durduruldu" end

            Helpers.SafeUIStatus("Tekne kıçında 'Deposit Evidence' bekleniyor...")
            local depositPrompt = waitForDepositEvidenceAtStern(2.0, checkAlive)

            if not depositPrompt then
                local candidates = getBoatDepositTargetCandidates(BoatMemory.BoatModel, BoatMemory.RefPart or BoatMemory.DepositPart, nil, false)
                for idx = 1, #candidates do
                    if not checkAlive() or (os.clock() - depositPhaseStart) >= maxTotalSeconds then
                        break
                    end
                    local item = candidates[idx]
                    local _, rpCur, humCur = Helpers.GetCharacterParts()
                    if not rpCur then return false, "Karakter hazır değil" end
                    Helpers.UnseatCharacter(humCur, rpCur)

                    if (rpCur.Position - item.CF.Position).Magnitude > 1.8 then
                        Helpers.SafeUIStatus(string.format("Deposit noktasına hizalanıyor: %s (%d/%d)", item.Label, idx, #candidates))
                        Helpers.MoveToCFrame(item.CF, Vector3.zero, checkAlive, {
                            PrecisionSnap = true,
                            KeepTargetRotation = true,
                            ArrivalTolerance = 3.0,
                        })
                    end

                    local _, rpAfterMove = Helpers.GetCharacterParts()
                    if rpAfterMove and tryTouchDepositAndCheck(rpAfterMove) then
                        return true, "Touch ile teslim edildi"
                    end
                    if not checkAlive() then return false, "İşlem durduruldu" end

                    depositPrompt = waitForDepositEvidenceAtStern(1.1, checkAlive)
                    if depositPrompt then
                        break
                    end
                end
            end

            if not depositPrompt then
                local _, rpMiss = Helpers.GetCharacterParts()
                local pDistM, minSeatM, pMaxM, pEnM, pHoldM = gatherPromptDebugMetrics(BoatMemory.DepositPrompt, rpMiss and rpMiss.Position or nil, BoatMemory.BoatModel)
                recordBoatDebug({
                    Stage = "DepositAtBoat",
                    Label = "NotFound",
                    TargetCF = goCF,
                    PromptDist = pDistM,
                    MinSeatDist = minSeatM,
                    PromptMaxDist = pMaxM,
                    PromptEnabled = pEnM,
                    HoldDuration = pHoldM,
                    Method = "WaitStern",
                    StartCount = startCount,
                    FinalCount = tonumber(select(1, Core.EvidenceCounter.Sync())) or startCount,
                    Outcome = "Fail:PromptNotFound",
                })
                Helpers.SafeUIStatus("'Deposit Evidence' çıkmadı! O noktadayken 'Tekne Kaydet'e basın.")
                return false, "Deposit Evidence bulunamadı"
            end

            BoatMemory.DepositPrompt = depositPrompt
            local foundPromptPos = getPromptWorldPosition(depositPrompt)
            if foundPromptPos then
                BoatMemory.DepositPromptPos = foundPromptPos
            end

            local _, rpFound = Helpers.GetCharacterParts()
            if rpFound and foundPromptPos and BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace) then
                local origPromptMax = 8
                if depositPrompt:IsA("ProximityPrompt") or depositPrompt:IsA("ClickDetector") then
                    origPromptMax = math.max(tonumber(depositPrompt.MaxActivationDistance) or 8, 4)
                end
                local seatsAtFound = collectBoatSeats(BoatMemory.BoatModel, rpFound.Position)
                local minSeatAtFound = select(1, getMinSeatDistance(rpFound.Position, seatsAtFound))
                if (rpFound.Position - foundPromptPos).Magnitude <= origPromptMax and minSeatAtFound >= seatSafeRadius then
                    local relOff = BoatMemory.RefPart.CFrame:ToObjectSpace(rpFound.CFrame)
                    BoatMemory.LearnedSternOffset = relOff
                    BoatMemory.DepositPromptRelativeOffset = relOff
                end
            end

            local anyTriggered = false
            local lastMethod = "None"
            local maxRetries = 3

            for _ = 1, maxRetries do
                if not checkAlive() or (os.clock() - depositPhaseStart) >= maxTotalSeconds then
                    break
                end
                if not isStrictDepositEvidencePrompt(depositPrompt, true) then
                    depositPrompt = waitForDepositEvidenceAtStern(0.8, checkAlive)
                    if not depositPrompt then break end
                end

                Helpers.SafeUIStatus("Tekneye 'Deposit Evidence' teslim ediliyor...")
                local trigOk, usedMethod = triggerDepositEvidencePrompt(depositPrompt, checkAlive, startCount)
                if usedMethod then
                    lastMethod = usedMethod
                end
                if trigOk then
                    anyTriggered = true
                end

                -- Replikasyon bekleme penceresi (0.65s, 0.05s poll)
                local repDeadline = os.clock() + 0.65
                local dropped = false
                while os.clock() < repDeadline do
                    if not checkAlive() then break end
                    local curCount = tonumber(select(1, Core.EvidenceCounter.Sync())) or 0
                    if startCount > 0 and curCount < startCount then
                        dropped = true
                        break
                    end
                    task.wait(0.05)
                end
                if dropped then
                    break
                end
            end

            local finalCount = tonumber(select(1, Core.EvidenceCounter.Sync())) or 0
            local hasHudCounter = (select(1, Core.EvidenceCounter.GetGuiCount()) ~= nil)
            local _, rpEnd = Helpers.GetCharacterParts()
            local pDistE, minSeatE, pMaxE, pEnE, pHoldE = gatherPromptDebugMetrics(depositPrompt, rpEnd and rpEnd.Position or nil, BoatMemory.BoatModel)

            -- K-01 Sayaç Doğrulama Kısıtı: HUD aktif + startCount > 0 iken tek kesin başarı finalCount < startCount
            if startCount > 0 and finalCount < startCount then
                if finalCount == 0 then
                    table.clear(State.CountedEvidenceObjects)
                    State.VerifiedCollected = 0
                end
                if rpEnd and BoatMemory.RefPart and BoatMemory.RefPart:IsDescendantOf(Workspace) then
                    local livePPos = depositPrompt and getPromptWorldPosition(depositPrompt) or BoatMemory.DepositPromptPos
                    local origPMax = (depositPrompt and (depositPrompt:IsA("ProximityPrompt") or depositPrompt:IsA("ClickDetector")))
                        and math.max(tonumber(depositPrompt.MaxActivationDistance) or 8, 4)
                        or 8
                    if livePPos and (rpEnd.Position - livePPos).Magnitude <= origPMax and (minSeatE or math.huge) >= seatSafeRadius then
                        local learnedRel = BoatMemory.RefPart.CFrame:ToObjectSpace(rpEnd.CFrame)
                        BoatMemory.LearnedSternOffset = learnedRel
                        BoatMemory.DepositPromptRelativeOffset = learnedRel
                    end
                end
                recordBoatDebug({
                    Stage = "DepositAtBoat",
                    Label = "DepositEvidence",
                    TargetCF = goCF,
                    PromptDist = pDistE,
                    MinSeatDist = minSeatE,
                    PromptMaxDist = pMaxE,
                    PromptEnabled = pEnE,
                    HoldDuration = pHoldE,
                    Method = lastMethod,
                    StartCount = startCount,
                    FinalCount = finalCount,
                    Outcome = "Success:CounterDropped",
                })
                Helpers.SafeUIStatus("Kanıtlar tekneye 'Deposit Evidence' ile teslim edildi!")
                return true, "Teslim edildi"
            elseif hasHudCounter and startCount > 0 then
                recordBoatDebug({
                    Stage = "DepositAtBoat",
                    Label = "DepositEvidence",
                    TargetCF = goCF,
                    PromptDist = pDistE,
                    MinSeatDist = minSeatE,
                    PromptMaxDist = pMaxE,
                    PromptEnabled = pEnE,
                    HoldDuration = pHoldE,
                    Method = lastMethod,
                    StartCount = startCount,
                    FinalCount = finalCount,
                    Outcome = "Fail:CounterNotDropped",
                })
                Helpers.SafeUIStatus("Tekne teslimatı doğrulanamadı (sayaç düşmedi).")
                return false, "Sayaç düşmedi"
            elseif anyTriggered then
                if not hasHudCounter then
                    Core.EvidenceCounter.Reset()
                end
                recordBoatDebug({
                    Stage = "DepositAtBoat",
                    Label = "DepositEvidence",
                    TargetCF = goCF,
                    PromptDist = pDistE,
                    MinSeatDist = minSeatE,
                    PromptMaxDist = pMaxE,
                    PromptEnabled = pEnE,
                    HoldDuration = pHoldE,
                    Method = lastMethod,
                    StartCount = startCount,
                    FinalCount = finalCount,
                    Outcome = "Success:TriggeredNoHud",
                })
                Helpers.SafeUIStatus("'Deposit Evidence' tetiklendi.")
                return true, "Tetiklendi"
            else
                recordBoatDebug({
                    Stage = "DepositAtBoat",
                    Label = "DepositEvidence",
                    TargetCF = goCF,
                    PromptDist = pDistE,
                    MinSeatDist = minSeatE,
                    PromptMaxDist = pMaxE,
                    PromptEnabled = pEnE,
                    HoldDuration = pHoldE,
                    Method = lastMethod,
                    StartCount = startCount,
                    FinalCount = finalCount,
                    Outcome = "Fail:NotTriggered",
                })
                Helpers.SafeUIStatus("'Deposit Evidence' tetiklenemedi.")
                return false, "Tetiklenemedi"
            end
        end)

        if depositOwnerThread == myThread then
            isDepositing = false
            depositOwnerThread = nil
        end
        if not ok then
            warn("[BoatEngine] Hata:", result)
            Helpers.SafeUIStatus("Tekne teslimat hatası: " .. tostring(result))
            return false, result
        end
        return result == true, reason
    end

    -- Arka planda düşük maliyetli tekne & spawn izleyici (Bootstrap tarafından başlatılır)
    function Core.Boat.StartWatcher()
        if State.BoatWatcherThread then
            if State.BoatWatcherThread ~= coroutine.running() then
                pcall(task.cancel, State.BoatWatcherThread)
            end
            State.BoatWatcherThread = nil
        end
        State.BoatWatcherActive = true
        State.BoatWatcherThread = task.spawn(function()
            task.wait(2.5)
            while State.BoatWatcherActive and State.SessionToken == watcherSessionToken do
                pcall(function()
                    if not isDepositing and not isGoingToBoat and not State.CooldownRefreshing then
                        Core.Boat.ScanBoat(false)
                    end
                end)
                task.wait(2.0)
            end
            if State.BoatWatcherThread == coroutine.running() then
                State.BoatWatcherThread = nil
            end
        end)
        return State.BoatWatcherThread
    end
end

-- ============================================================================
-- [MODULE: 02c_ai_engine.lua]
-- ============================================================================
-- ==========================================
-- 5. DETECTIVE AI ÇEKİRDEK, DECAY, SPATIAL DIFFUSION, UCB1 & JSON v3
-- ==========================================
do
    local Workspace = Services.Workspace
    local HttpService = Services.HttpService
    local ReplicatedStorage = Services.ReplicatedStorage
    local AI_CONFIG = Constants.AI_CONFIG
    local SCAN_CONFIG = Constants.SCAN_CONFIG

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
    Core.AI.SpatialConfig = SPATIAL_CONFIG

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
        local profile = Core.AI.GetActiveProfile()
        local bMult = DECAY_CONFIG.FeatureBucketMult[bucketName] or 1.0
        return math.max(300, profile.HalfLifeSeconds * profile.FeatureHalfLifeMult * bMult)
    end

    function Core.AI.GetInventoryFillRatio()
        local target = math.max(tonumber(Config.TargetEvidenceCount) or 1, 1)
        local count = Core.EvidenceCounter.GetGuiCount() or tonumber(State.CurrentCollected) or 0
        return math.clamp(count / target, 0, 1)
    end

    function Core.AI.MoveToZone(zone, customOffset, checkAliveFn)
        if not zone or not zone.Position then return false end
        local arrived = Helpers.MoveToCFrame(CFrame.new(zone.Position), customOffset or Vector3.new(0, 1.5, 0), checkAliveFn)
        if not arrived and State.SessionToken == aiSessionToken and (not checkAliveFn or checkAliveFn()) then
            local _, _, humNow = Helpers.GetCharacterParts()
            if humNow and humNow.Parent and humNow.Health > 0 then
                Core.AI.RecordZoneVisit(zone, 0)
            end
        end
        return arrived
    end

    function Core.AI.IsTempBlacklisted(obj)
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

    function Core.AI.MakeZoneKey(name, pos)
        if typeof(pos) ~= "Vector3" then
            return string.format("%s_0_0_0", string.lower(tostring(name or "zone")))
        end
        local gx = math.floor(pos.X / 12 + 0.5)
        local gy = math.floor(pos.Y / 12 + 0.5)
        local gz = math.floor(pos.Z / 12 + 0.5)
        return string.format("%s_%d_%d_%d", string.lower(tostring(name or "zone")), gx, gy, gz)
    end

    function Core.AI.BuildVisualSignature(part)
        if not part or not part:IsA("BasePart") then return nil end
        local mag = part.Size.Magnitude
        local sizeBucket = mag < 1.5 and "XS"
            or (mag < 4 and "S")
            or (mag < 9 and "M")
            or "L"
        return string.format("%s|%s|%s", part.ClassName, part.Material.Name, sizeBucket)
    end

    function Core.AI.PruneExpiredAlerts()
        local now = os.clock()
        for obj, alert in pairs(State.AI.LiveAlerts) do
            if not obj or not obj.Parent or not alert or (now - (alert.DetectedAt or 0)) > AI_CONFIG.LiveAlertTTL then
                State.AI.LiveAlerts[obj] = nil
            end
        end
    end

    function Core.AI.GetActiveProfile()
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

    function Core.AI.SetMatchProfile(profileName)
        if profileName == "Auto" or MATCH_PROFILES[profileName] then
            State.AI.MatchProfile = profileName
            Helpers.SafeUITelemetry()
            return true
        end
        return false
    end

    function Core.AI.RebuildZoneNeighbors()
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

    function Core.AI.EnsureZoneNeighbors()
        if not SPATIAL_CONFIG.Enabled then return end
        if State.AI.BuiltGraphVersion ~= State.AI.ZoneGraphVersion
            or (#State.PatrolZones > 1 and next(State.AI.ZoneNeighbors) == nil) then
            Core.AI.RebuildZoneNeighbors()
        end
    end

    function Core.AI.DiffuseHeatFromZone(sourceZone, foundCount)
        if not SPATIAL_CONFIG.Enabled or not sourceZone or not sourceZone.Key then return end
        Core.AI.EnsureZoneNeighbors()

        local neighbors = State.AI.ZoneNeighbors[sourceZone.Key]
        local now = os.time()
        local isHit = (foundCount or 0) > 0

        if isHit then
            local impulse = math.min(foundCount, 3) * SPATIAL_CONFIG.HitHeatGain
            if neighbors then
                for _, edge in ipairs(neighbors) do
                    local nKey = edge.Key
                    if nKey then
                        Core.AI.ApplyZoneDecay(nKey, now)
                        local nStat = Core.AI.GetOrCreateZoneStat(nKey)
                        local currentHeat = tonumber(nStat.SpatialHeat) or 0
                        nStat.SpatialHeat = math.clamp(currentHeat + (impulse * edge.Weight), 0, SPATIAL_CONFIG.MaxSpatialHeat)
                        nStat.LastUpdated = now
                    end
                end
            end
        else
            local selfStat = Core.AI.ApplyZoneDecay(sourceZone.Key, now)
            if selfStat then
                local cooled = (tonumber(selfStat.SpatialHeat) or 0) * SPATIAL_CONFIG.MissSelfCoolFactor
                selfStat.SpatialHeat = cooled >= 0.005 and cooled or 0
                selfStat.LastUpdated = now
            end

            if neighbors then
                for _, edge in ipairs(neighbors) do
                    if edge.Key and State.AI.ZoneStats[edge.Key] then
                        local nStat = Core.AI.ApplyZoneDecay(edge.Key, now)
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

    function Core.AI.ComputeZoneSpatialBonus(zone)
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

    function Core.AI.GetOrCreateZoneStat(zoneKey)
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

    function Core.AI.ApplyZoneDecay(zoneKey, nowUnix)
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

        local profile = Core.AI.GetActiveProfile()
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

    function Core.AI.DecayAllZones(extraMultiplier, heatMultiplier)
        local now = os.time()
        local mult = isFiniteNumber(extraMultiplier) and math.clamp(extraMultiplier, 0.05, 1.0) or 1.0
        local hMult = isFiniteNumber(heatMultiplier) and math.clamp(heatMultiplier, 0.05, 1.0) or mult
        local newTotalVisits = 0
        local prunedCount = 0

        for zoneKey, _ in pairs(State.AI.ZoneStats) do
            local stat = Core.AI.ApplyZoneDecay(zoneKey, now)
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

    function Core.AI.ApplyFeatureDecay(bucketName, key, nowUnix)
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

    function Core.AI.GetFeatureConfidence(bucketName, key, fallback)
        if not key or key == "" then return fallback end
        local val = Core.AI.ApplyFeatureDecay(bucketName, key)
        return val ~= nil and val or fallback
    end

    function Core.AI.DecayAllFeatures()
        local now = os.time()
        local pruned = 0
        for _, bucketName in ipairs({ "Mesh", "Name", "Prompt", "Visual" }) do
            local bucket = State.AI.FeatureConfidence[bucketName]
            if type(bucket) == "table" then
                for key, _ in pairs(bucket) do
                    if Core.AI.ApplyFeatureDecay(bucketName, key, now) == nil then
                        pruned += 1
                    end
                end
            end
        end
        return pruned
    end

    function Core.AI.ApplyRoundDecay()
        local profile = Core.AI.GetActiveProfile()
        local prunedZones, totalVisits = Core.AI.DecayAllZones(profile.RoundDecayFactor, SPATIAL_CONFIG.RoundHeatDecayFactor)
        local prunedFeatures = Core.AI.DecayAllFeatures()
        return prunedZones, totalVisits, prunedFeatures
    end

    function Core.AI.ResetRoundMemory(keepZoneHeatmap)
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
            Core.AI.ApplyRoundDecay()
        end
    end

    local function getDefaultFileAdapter()
        if typeof(isfile) ~= "function"
            or typeof(readfile) ~= "function"
            or typeof(writefile) ~= "function" then
            return nil
        end
        local filePath = "DetectiveAI_v3_" .. tostring(game.PlaceId) .. ".json"
        return {
            Read = function()
                local okExists, exists = pcall(isfile, filePath)
                if not okExists or not exists then
                    return nil
                end
                local okRead, content = pcall(readfile, filePath)
                if okRead and type(content) == "string" and #content > 0 then
                    return content
                end
                return nil
            end,
            Write = function(jsonStr)
                if type(jsonStr) ~= "string" then return false end
                local okWrite = pcall(writefile, filePath, jsonStr)
                return okWrite == true
            end,
        }
    end

    local function getDefaultRemoteAdapter()
        local remote = ReplicatedStorage and ReplicatedStorage:FindFirstChild(PERSIST_CONFIG.RemoteName)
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
        return State.AI.StorageAdapter or getDefaultFileAdapter() or getDefaultRemoteAdapter()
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
                local val = Core.AI.ApplyFeatureDecay(bucketName, key, now)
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
                and Helpers.GetSafeLookCFrame(doorPos, doorPos + entryDir)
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
            local stageCount = 0
            for stageKey, arr in pairs(tbl.LearnedStages) do
                if stageCount >= 16 then break end
                if type(stageKey) == "string" and #stageKey > 0 and type(arr) == "table" then
                    local restored = {}
                    for _, item in ipairs(arr) do
                        if #restored >= 6 then break end
                        if type(item) == "table" then
                            local sp = tableToVec(item.StandPos)
                            local so = tableToVec(item.StandOffset)
                            if sp or so then
                                local conf = tonumber(item.Confidence)
                                local rawSucc = tonumber(item.Success)
                                local rawFail = tonumber(item.Fail)
                                local rawUpd = tonumber(item.UpdatedAt)
                                table.insert(restored, {
                                    StandPos = sp,
                                    StandOffset = so,
                                    FacingDir = tableToVec(item.FacingDir),
                                    Confidence = isFiniteNumber(conf) and math.clamp(conf, 0.05, 1.0) or 0.55,
                                    Success = isFiniteNumber(rawSucc) and math.max(0, math.floor(rawSucc)) or 0,
                                    Fail = isFiniteNumber(rawFail) and math.max(0, math.floor(rawFail)) or 0,
                                    UpdatedAt = isFiniteNumber(rawUpd) and math.floor(rawUpd) or os.time(),
                                })
                            end
                        end
                    end
                    State.CooldownMemory.LearnedStages[stageKey] = restored
                    stageCount += 1
                end
            end
        end
    end

    function Core.AI.SetStorageAdapter(adapter)
        State.AI.StorageAdapter = adapter
    end

    function Core.AI.ExportMemoryTable()
        Core.AI.DecayAllZones()
        Core.AI.DecayAllFeatures()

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

    function Core.AI.SerializeMemory()
        local payload = Core.AI.ExportMemoryTable()
        local ok, encoded = pcall(HttpService.JSONEncode, HttpService, payload)
        if not ok then
            warn("[DetectiveAI] JSONEncode hatası:", encoded)
            return nil
        end
        return encoded
    end

    function Core.AI.ImportMemoryTable(data)
        if type(data) ~= "table" then return false, "Geçersiz veri formatı" end
        if data.SchemaVersion and data.SchemaVersion ~= 1 and data.SchemaVersion ~= 2 and data.SchemaVersion ~= PERSIST_CONFIG.SchemaVersion then
            return false, "Uyumsuz şema sürümü"
        end
        if data.PlaceId ~= nil and tonumber(data.PlaceId) ~= game.PlaceId then
            return false, "Farklı PlaceId"
        end

        local now = os.time()
        local rawSavedAt = tonumber(data.SavedAt)
        local savedAt = isFiniteNumber(rawSavedAt) and math.min(math.floor(rawSavedAt), now) or now
        local loadedSignatures, loadedZones = 0, 0

        if type(data.MatchProfile) == "string" then
            Core.AI.SetMatchProfile(data.MatchProfile)
        end

        if type(data.Learned) == "table" then
            local function loadSet(srcArray, dstSet)
                if type(srcArray) ~= "table" then return end
                local added = 0
                for _, item in ipairs(srcArray) do
                    if added >= PERSIST_CONFIG.MaxFeaturesPerBucket then break end
                    if type(item) == "string" and #item > 0 and #item <= 128 then
                        dstSet[item] = true
                        added += 1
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
                    local loadedInBucket = 0
                    for key, val in pairs(srcBucket) do
                        if loadedInBucket >= PERSIST_CONFIG.MaxFeaturesPerBucket then break end
                        local numVal = tonumber(val)
                        if type(key) == "string" and #key > 0 and isFiniteNumber(numVal) then
                            local rawTs = tonumber(srcTsBucket[key])
                            dstBucket[key] = math.clamp(numVal, 0.05, 1.0)
                            dstTsBucket[key] = isFiniteNumber(rawTs) and math.min(math.floor(rawTs), now) or savedAt
                            loadedInBucket += 1
                        end
                    end
                end
            end
        end

        if type(data.Heatmap) == "table" and type(data.Heatmap.ZoneStats) == "table" then
            for zoneKey, stat in pairs(data.Heatmap.ZoneStats) do
                if loadedZones >= PERSIST_CONFIG.MaxZones then break end
                if type(zoneKey) == "string" and #zoneKey > 0 and type(stat) == "table" then
                    local rawLU = tonumber(stat.LastUpdated)
                    local rawDensity = tonumber(stat.Density)
                    local rawVisits = tonumber(stat.Visits)
                    local rawHits = tonumber(stat.Hits)
                    local rawMisses = tonumber(stat.Misses)
                    local rawFound = tonumber(stat.TotalFound)
                    local rawHeat = tonumber(stat.SpatialHeat)
                    State.AI.ZoneStats[zoneKey] = {
                        Visits = isFiniteNumber(rawVisits) and math.max(0, rawVisits) or 0,
                        Hits = isFiniteNumber(rawHits) and math.max(0, rawHits) or 0,
                        Misses = isFiniteNumber(rawMisses) and math.max(0, rawMisses) or 0,
                        TotalFound = isFiniteNumber(rawFound) and math.max(0, rawFound) or 0,
                        Density = isFiniteNumber(rawDensity) and math.max(1, math.floor(rawDensity)) or 1,
                        SpatialHeat = isFiniteNumber(rawHeat)
                            and math.clamp(rawHeat, 0, SPATIAL_CONFIG.MaxSpatialHeat)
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

        local prunedZones = Core.AI.DecayAllZones()
        local prunedFeatures = Core.AI.DecayAllFeatures()
        Helpers.SafeUITelemetry()

        return true, string.format(
            "%d imza, %d oda yüklendi (%d/%d budandı)",
            loadedSignatures, loadedZones, prunedZones, prunedFeatures
        )
    end

    function Core.AI.DeserializeMemory(rawJson)
        if type(rawJson) ~= "string" or #rawJson < 2 then return false, "Boş JSON" end
        local ok, decoded = pcall(HttpService.JSONDecode, HttpService, rawJson)
        if not ok then
            warn("[DetectiveAI] JSONDecode hatası:", decoded)
            return false, "Bozuk JSON"
        end
        return Core.AI.ImportMemoryTable(decoded)
    end

    function Core.AI.FlushSave()
        local adapter = resolveAdapter()
        if not adapter or type(adapter.Write) ~= "function" then
            return false, "Depolama adaptörü bulunamadı"
        end
        local jsonStr = Core.AI.SerializeMemory()
        if not jsonStr then return false, "JSON üretilemedi" end
        local ok, written = pcall(adapter.Write, jsonStr)
        if ok and written == true then
            State.AI.SaveDirty = false
            State.AI.LastSaveTime = os.clock()
            return true, "Kaydedildi"
        end
        return false, ok and "Yazma başarısız" or tostring(written)
    end

    function Core.AI.RequestSave()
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
                Core.AI.FlushSave()
            end
        end)
    end

    function Core.AI.LoadMemoryFromStorage()
        local adapter = resolveAdapter()
        if not adapter or type(adapter.Read) ~= "function" then
            return false, "Depolama adaptörü yok"
        end
        local okRead, rawJson = pcall(adapter.Read)
        if not okRead or not rawJson then return false, "Önceki oturum kaydı yok" end
        local ok, msg = Core.AI.DeserializeMemory(rawJson)
        if ok then Helpers.SafeUIStatus("AI Hafıza: " .. msg) end
        return ok, msg
    end

    function Core.AI.ReinforceFeature(bucketName, key, delta)
        if not key or key == "" then return end
        local bucket = State.AI.FeatureConfidence[bucketName]
        if not bucket then return end
        local tsBucket = State.AI.FeatureTimestamps[bucketName]
        if not tsBucket then
            tsBucket = {}
            State.AI.FeatureTimestamps[bucketName] = tsBucket
        end

        local baseline = DECAY_CONFIG.FeatureBaseline[bucketName] or 0.35
        local current = Core.AI.ApplyFeatureDecay(bucketName, key) or baseline
        bucket[key] = math.clamp(current + (delta or 0.25), 0.05, 1.0)
        tsBucket[key] = os.time()
        Core.AI.RequestSave()
    end

    function Core.AI.RecordZoneVisit(zone, foundCount)
        if not zone or not zone.Key then return end
        Core.AI.ApplyZoneDecay(zone.Key)
        local stat = Core.AI.GetOrCreateZoneStat(zone.Key)

        State.AI.TotalVisits = (tonumber(State.AI.TotalVisits) or 0) + 1
        stat.Visits += 1
        stat.LastVisited = os.clock()
        stat.LastUpdated = os.time()

        local found = foundCount or 0
        if found > 0 then
            stat.Hits += 1
            stat.TotalFound += found
            Core.AI.DiffuseHeatFromZone(zone, found)
            Core.AI.RequestSave()
        else
            stat.Misses += 1
            Core.AI.DiffuseHeatFromZone(zone, 0)
            if math.floor(State.AI.TotalVisits) % 5 == 0 then
                Core.AI.RequestSave()
            end
        end
    end

    function Core.AI.ScoreCandidate(rootObj, anchorPart, promptObj)
        if not rootObj or not anchorPart then return -999, "Geçersiz nesne" end
        if Core.AI.IsTempBlacklisted(rootObj)
            or Core.AI.IsTempBlacklisted(anchorPart)
            or State.CollectedCache[rootObj] then
            return -500, "Kara liste/Toplanmış"
        end

        if promptObj and Helpers.SafeIsDepositPrompt(promptObj, false) then
            return -999, "Tekne/Teslimat filtresi"
        end

        local isPrompt = promptObj and promptObj:IsA("ProximityPrompt")
        local rLower = string.lower(rootObj.Name)
        local aLower = string.lower(anchorPart.Name)
        local objTxt = isPrompt and string.lower(promptObj.ObjectText or "") or ""
        local actTxt = isPrompt and string.lower(promptObj.ActionText or "") or ""
        local combined = string.format("%s %s %s %s", rLower, aLower, objTxt, actTxt)

        if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat") or Helpers.MatchesKeyword(combined, Config.BoatNames) then
            return -999, "Tekne/Koltuk filtresi"
        end
        if State.ForceWhitelistObjects[rootObj] or State.ForceWhitelistObjects[anchorPart] then
            return 100, "Manuel Whitelist"
        end

        local score = 0
        local strongSignalCount = 0
        local reasons = {}

        for _, mId in ipairs(Helpers.CollectMeshIds(rootObj) or {}) do
            if State.LearnedMeshIds[mId] then
                local conf = Core.AI.GetFeatureConfidence("Mesh", mId, 0.85)
                score += math.floor(45 * conf)
                strongSignalCount += 1
                table.insert(reasons, "Mesh")
                break
            end
        end

        if #objTxt >= 3 and State.LearnedPromptTexts[objTxt] then
            local conf = Core.AI.GetFeatureConfidence("Prompt", objTxt, 0.80)
            score += math.floor(32 * conf)
            strongSignalCount += 1
            table.insert(reasons, "PromptObj")
        elseif #actTxt >= 4 and State.LearnedPromptTexts[actTxt] then
            local conf = Core.AI.GetFeatureConfidence("Prompt", actTxt, 0.70)
            score += math.floor(24 * conf)
            strongSignalCount += 1
            table.insert(reasons, "PromptAct")
        end

        local rLearned = State.LearnedEvidenceNames[rLower] == true
        local aLearned = State.LearnedEvidenceNames[aLower] == true
        if rLearned or aLearned then
            local conf = 0
            if rLearned then
                conf = math.max(conf, Core.AI.GetFeatureConfidence("Name", rLower, 0.75))
            end
            if aLearned then
                conf = math.max(conf, Core.AI.GetFeatureConfidence("Name", aLower, 0.75))
            end
            score += math.floor(26 * conf)
            strongSignalCount += 1
            table.insert(reasons, "İsim")
        end

        local visSig = Core.AI.BuildVisualSignature(anchorPart)
        if visSig then
            local visConf = Core.AI.GetFeatureConfidence("Visual", visSig, nil)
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

        if Helpers.MatchesKeyword(combined, Config.PromptBlacklist)
            or Helpers.MatchesKeyword(rLower .. " " .. aLower, Config.NonEvidencePropBlacklist) then
            score -= 70
            table.insert(reasons, "Blacklist(-)")
        end

        if Helpers.MatchesKeyword(combined, AI_CONFIG.SoftTrapKeywords) then
            score -= 40
            table.insert(reasons, "Tuzak(-)")
        end

        return score, table.concat(reasons, "+")
    end

    function Core.AI.SelectNextPatrolZone(currentPos, boatPos, inventoryFillRatio)
        if #State.PatrolZones == 0 then return nil, 0 end

        if (os.time() - (State.AI.LastGlobalDecay or 0)) >= DECAY_CONFIG.BatchInterval then
            Core.AI.DecayAllZones()
            Core.AI.DecayAllFeatures()
        end

        Core.AI.EnsureZoneNeighbors()

        local profile = Core.AI.GetActiveProfile()
        local now = os.clock()
        local totalVisits = math.max(tonumber(State.AI.TotalVisits) or 0, 1)
        local fill = math.clamp(inventoryFillRatio or 0, 0, 1)

        local bestZone = nil
        local bestScore = -math.huge

        for _, zone in ipairs(State.PatrolZones) do
            if zone and zone.Key and zone.Position then
                local stat = Core.AI.GetOrCreateZoneStat(zone.Key)
                local hitRate = (stat.Hits + 1) / (stat.Visits + 2)
                local ucbBonus = profile.ExplorationC * math.sqrt(math.log(totalVisits + 2) / (stat.Visits + 1))

                local elapsed = stat.LastVisited > 0 and (now - stat.LastVisited) or (profile.StalenessWindow * 1.3)
                local stalenessBonus = math.min(elapsed / profile.StalenessWindow, 1.0) * 0.45
                local densityBonus = math.min((zone.Density or 1) * 0.06, 0.35)
                local customBonus = zone.IsCustom and 0.25 or 0
                local spatialBonus = Core.AI.ComputeZoneSpatialBonus(zone)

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

    function Core.AI.StartLiveWatcher()
        if State.AI.WatcherConn then
            pcall(function() State.AI.WatcherConn:Disconnect() end)
            State.AI.WatcherConn = nil
        end
        if State.AI.WatcherRemoveConn then
            pcall(function() State.AI.WatcherRemoveConn:Disconnect() end)
            State.AI.WatcherRemoveConn = nil
        end

        State.AI.WatcherConn = Workspace.DescendantAdded:Connect(function(desc)
            if not Helpers.IsInteractableClass(desc) then return end

            task.defer(function()
                if State.SessionToken ~= aiSessionToken then return end
                if not desc or not desc.Parent or Helpers.IsPlayerCharacterDescendant(desc) then return end
                State.AI.InteractiveRegistry[desc] = true

                if (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) and Helpers.SafeIsDepositPrompt(desc, false) then
                    return
                end

                local rootObj, anchorPart = Helpers.ResolveEvidenceRoot(desc)
                if not rootObj or not anchorPart then return end

                local promptObj = desc:IsA("ProximityPrompt") and desc or nil
                local score, reason = Core.AI.ScoreCandidate(rootObj, anchorPart, promptObj)
                if score >= AI_CONFIG.AlertScoreThreshold then
                    local cf = Helpers.GetTargetCFrame(anchorPart) or Helpers.GetTargetCFrame(rootObj)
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

    function Core.AI.EnsureInteractiveRegistry()
        if not State.AI.WatcherConn or not State.AI.WatcherRemoveConn then
            Core.AI.StartLiveWatcher()
        end

        if not State.AI.RegistryPrimed then
            State.AI.RegistryPrimed = true
            local descendants = Workspace:GetDescendants()
            local sliceStart = os.clock()
            for i = 1, #descendants do
                if i % AI_CONFIG.ScanBatchYield == 0 and (os.clock() - sliceStart) > AI_CONFIG.MaxFrameBudget then
                    task.wait()
                    if State.SessionToken ~= aiSessionToken then return end
                    sliceStart = os.clock()
                end
                local desc = descendants[i]
                if desc and desc.Parent and Helpers.IsInteractableClass(desc) and not Helpers.IsPlayerCharacterDescendant(desc) then
                    State.AI.InteractiveRegistry[desc] = true
                end
            end
        end
    end

    function Core.AI.RecordInteractionOutcome(evInfo, success, _reason, meta)
        if not evInfo or not evInfo.Object then return end
        local rootObj = evInfo.Object
        local anchorPart = evInfo.AnchorPart
        local interact = evInfo.Interact
        local isPrompt = interact and interact:IsA("ProximityPrompt")
        local metaTbl = type(meta) == "table" and meta or nil

        if success then
            State.CollectedCache[rootObj] = true
            State.TempBlacklist[rootObj] = nil
            State.AI.FailCounts[rootObj] = nil
            State.AI.LiveAlerts[rootObj] = nil

            local allowFeatureLearning = (not metaTbl) or (metaTbl.AllowFeatureLearning ~= false)
            if allowFeatureLearning then
                local rLower = string.lower(rootObj.Name)
                local aLower = anchorPart and string.lower(anchorPart.Name) or ""

                if not Helpers.IsGenericObjectName(rLower) and #rLower >= 2 then
                    State.LearnedEvidenceNames[rLower] = true
                    Core.AI.ReinforceFeature("Name", rLower, 0.22)
                end
                if anchorPart and not Helpers.IsGenericObjectName(aLower) and #aLower >= 2 then
                    State.LearnedEvidenceNames[aLower] = true
                    Core.AI.ReinforceFeature("Name", aLower, 0.18)
                end

                for _, mId in ipairs(Helpers.CollectMeshIds(rootObj) or {}) do
                    State.LearnedMeshIds[mId] = true
                    Core.AI.ReinforceFeature("Mesh", mId, 0.25)
                end

                if anchorPart then
                    local visSig = Core.AI.BuildVisualSignature(anchorPart)
                    if visSig then
                        Core.AI.ReinforceFeature("Visual", visSig, 0.15)
                    end
                end

                if isPrompt then
                    local objTxt = string.lower(interact.ObjectText or "")
                    local actTxt = string.lower(interact.ActionText or "")
                    if #objTxt >= 3 and not Helpers.IsGenericObjectName(objTxt) and not Helpers.MatchesKeyword(objTxt, Config.PromptBlacklist) then
                        State.LearnedPromptTexts[objTxt] = true
                        Core.AI.ReinforceFeature("Prompt", objTxt, 0.22)
                    end
                    if #actTxt >= 4 and actTxt ~= "interact" and actTxt ~= "use" and not Helpers.MatchesKeyword(actTxt, Config.PromptBlacklist) then
                        State.LearnedPromptTexts[actTxt] = true
                        Core.AI.ReinforceFeature("Prompt", actTxt, 0.15)
                    end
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
                    Core.AI.RecordZoneVisit(closestZone, 1)
                end
            end
        elseif metaTbl and metaTbl.FalsePositiveRemoval == true then
            State.AI.FalsePositiveCount = (tonumber(State.AI.FalsePositiveCount) or 0) + 1
            State.TempBlacklist[rootObj] = os.clock() + (tonumber(Config.FalsePositiveBackoffSeconds) or 45)
            State.AI.LiveAlerts[rootObj] = nil

            local isWhitelisted = State.ForceWhitelistObjects[rootObj]
                or (anchorPart and State.ForceWhitelistObjects[anchorPart])
            if not isWhitelisted then
                local rLower = string.lower(rootObj.Name)
                if not State.LearnedEvidenceNames[rLower] and State.AI.FeatureConfidence.Name[rLower] then
                    Core.AI.ReinforceFeature("Name", rLower, -0.15)
                end
                if anchorPart then
                    local aLower = string.lower(anchorPart.Name)
                    if not State.LearnedEvidenceNames[aLower] and State.AI.FeatureConfidence.Name[aLower] then
                        Core.AI.ReinforceFeature("Name", aLower, -0.12)
                    end
                    local visSig = Core.AI.BuildVisualSignature(anchorPart)
                    if visSig and State.AI.FeatureConfidence.Visual[visSig] then
                        Core.AI.ReinforceFeature("Visual", visSig, -0.10)
                    end
                end
                if isPrompt then
                    local objTxt = string.lower(interact.ObjectText or "")
                    if not State.LearnedPromptTexts[objTxt] and State.AI.FeatureConfidence.Prompt[objTxt] then
                        Core.AI.ReinforceFeature("Prompt", objTxt, -0.15)
                    end
                end
            end
            Helpers.SafeUITelemetry()
        else
            local fails = (State.AI.FailCounts[rootObj] or 0) + 1
            State.AI.FailCounts[rootObj] = fails
            local stepIndex = math.min(fails, #SCAN_CONFIG.BackoffSteps)
            State.TempBlacklist[rootObj] = os.clock() + SCAN_CONFIG.BackoffSteps[stepIndex]

            if fails >= 2 and not State.ForceWhitelistObjects[rootObj] then
                local rLower = string.lower(rootObj.Name)
                if State.AI.FeatureConfidence.Name[rLower] then
                    Core.AI.ReinforceFeature("Name", rLower, -0.20)
                end
                if isPrompt then
                    local objTxt = string.lower(interact.ObjectText or "")
                    if State.AI.FeatureConfidence.Prompt[objTxt] then
                        Core.AI.ReinforceFeature("Prompt", objTxt, -0.20)
                    end
                end
            end
        end
    end

    function Core.AI.ComputeTargetUtility(aiScore, priority, targetPos, refPos, interactObj, isLiveAlert)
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

    function Core.AI.Cleanup(skipSave)
        State.BoatWatcherActive = false
        if State.AI.WatcherConn then
            pcall(function() State.AI.WatcherConn:Disconnect() end)
            State.AI.WatcherConn = nil
        end
        if State.AI.WatcherRemoveConn then
            pcall(function() State.AI.WatcherRemoveConn:Disconnect() end)
            State.AI.WatcherRemoveConn = nil
        end
        Helpers.DisconnectCharListeners()
        if skipSave ~= true and State.AI.SaveDirty then
            task.spawn(function()
                pcall(Core.AI.FlushSave)
            end)
        end
    end
end

-- ============================================================================
-- [MODULE: 02d_cooldown_ai.lua]
-- ============================================================================
-- ==========================================
-- 6. BİRLEŞİK COOLDOWN MEKÂNSAL AI MOTORU (V5.1)
-- (360° Raycast + LOS + Kabin Sınırı + Pekiştirmeli Öğrenme)
-- ==========================================
do
    local Players = Services.Players
    local Workspace = Services.Workspace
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

    local function getLocalPlayer()
        return Services.LocalPlayer or (Players and Players.LocalPlayer)
    end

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
        local cf = Helpers.GetTargetCFrame(inst) or Helpers.GetTargetCFrame(parent)
        return parent, cf
    end

    local function makeExcludeRayParams(extraList)
        local filter = {}
        local seen = {}
        local function addInst(inst)
            if inst and not seen[inst] then
                seen[inst] = true
                table.insert(filter, inst)
            end
        end

        local character = Helpers.GetCharacterParts()
        addInst(character)
        if Players then
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr and plr.Character then
                    addInst(plr.Character)
                end
            end
        end
        if extraList then
            for _, inst in ipairs(extraList) do
                addInst(inst)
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
            Core.AI.RequestSave()
            Helpers.SafeUITelemetry()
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
        local character = Helpers.GetCharacterParts()
        local op = OverlapParams.new()
        op.FilterType = Enum.RaycastFilterType.Exclude
        op.FilterDescendantsInstances = character and { character } or {}

        local boxCF = CFrame.new(standPos + Vector3.new(0, 0.5, 0))
        local ok, parts = pcall(function()
            return Workspace:GetPartBoundsInBox(boxCF, Vector3.new(2.0, 3.4, 2.0), op)
        end)
        if not ok or not parts then return true end

        for _, p in ipairs(parts) do
            if p and p.Parent and p.CanCollide and not Helpers.IsPlayerCharacterDescendant(p) then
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
        local downStartY = rawPos.Y + 2.2
        local ceilingHit = Workspace:Raycast(rawPos, Vector3.new(0, 4.5, 0), rayParams)
        if ceilingHit and ceilingHit.Position then
            downStartY = math.min(downStartY, ceilingHit.Position.Y - 0.35)
        end
        local floorHit = Workspace:Raycast(Vector3.new(rawPos.X, downStartY, rawPos.Z), Vector3.new(0, -10.0, 0), rayParams)
        if not floorHit then return nil end

        local standPos = Vector3.new(rawPos.X, floorHit.Position.Y + 3.0, rawPos.Z)
        if math.abs(standPos.Y - targetPos.Y) > 8.0 or standPos.Y > (targetPos.Y + 3.0) then
            return nil
        end
        if not isBodySpaceClear(standPos) then return nil end

        local score = 20
        local eyePos = standPos + Vector3.new(0, 1.4, 0)
        local toTarget = targetPos - eyePos
        local losClear = false
        if toTarget.Magnitude > 0.2 then
            local losHit = Workspace:Raycast(eyePos, toTarget, rayParams)
            if not losHit
                or (targetObj and (losHit.Instance == targetObj or losHit.Instance:IsDescendantOf(targetObj)))
                or (losHit.Position - targetPos).Magnitude <= 1.8 then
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
        local ok = Helpers.MoveToCFrame(CFrame.new(standPos), Vector3.zero, function()
            return isTokenAlive(token)
        end)
        Helpers.RestoreCharacterCollision()
        if ok and isTokenAlive(token) then
            local _, rootPart = Helpers.GetCharacterParts()
            if rootPart and rootPart.Parent and lookAtPos then
                pcall(function()
                    rootPart.CFrame = Helpers.GetSafeLookCFrame(rootPart.Position, lookAtPos)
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
            if Helpers.IsPlayerCharacterDescendant(inst) then return end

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

        for _, part in ipairs(Helpers.GetNearbyPartsSafe(centerPos, radius)) do
            if part and part.Parent and not Helpers.IsPlayerCharacterDescendant(part) then
                Helpers.CollectPartInteractives(part, inspectInteractive)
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
        local _, rootPart = Helpers.GetCharacterParts()
        if not rootPart or not isTokenAlive(token) then return nil end

        local instantHit = findActivePromptNear(rootPart.Position, CD_CONFIG.PromptDetectRadius, includeKeywords, excludeKeywords)
        if instantHit then return instantHit end

        local newlyAdded = nil
        local conn = trackTempConn(Workspace.DescendantAdded:Connect(function(desc)
            if newlyAdded or not isTokenAlive(token) then return end
            if not (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) then return end
            task.defer(function()
                if newlyAdded or not isTokenAlive(token) or not isInteractableEnabled(desc) then return end
                if Helpers.IsPlayerCharacterDescendant(desc) then return end
                local _, rp = Helpers.GetCharacterParts()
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
        local lastFallbackScan = os.clock()
        local found = nil
        while os.clock() < deadline do
            if not isTokenAlive(token) then break end
            if newlyAdded and newlyAdded.Interact and isInteractableEnabled(newlyAdded.Interact) then
                found = newlyAdded
                break
            end
            local _, rp = Helpers.GetCharacterParts()
            if not rp then break end
            local now = os.clock()
            if (now - lastFallbackScan) >= 0.16 then
                lastFallbackScan = now
                found = findActivePromptNear(rp.Position, CD_CONFIG.PromptDetectRadius, includeKeywords, excludeKeywords)
                if found then break end
            end
            task.wait(0.06)
        end

        untrackTempConn(conn)
        return found
    end

    local function collectProbeTargets(centerPos, radius, nameKeywords)
        local nearbyParts = Helpers.GetNearbyPartsSafe(centerPos, radius)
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
            if part and part.Parent and not Helpers.IsPlayerCharacterDescendant(part) then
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

        local _, rootPart = Helpers.GetCharacterParts()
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
            if obj and obj.Parent and (obj:IsA("Model") or obj:IsA("BasePart")) and not Helpers.IsPlayerCharacterDescendant(obj) then
                local lowerName = string.lower(obj.Name)
                if textHasAny(lowerName, CD_CONFIG.MapElevatorKeywords) then
                    local cf = Helpers.GetTargetCFrame(obj)
                    if cf then table.insert(elevatorCandidates, { CF = cf, Obj = obj }) end
                elseif textHasAny(lowerName, CD_CONFIG.MapDormsKeywords) then
                    local cf = Helpers.GetTargetCFrame(obj)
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
            local _, rp = Helpers.GetCharacterParts()
            if rp then recordStageSpotOutcome(stageKey, rp.Position, found.CFrame.Position, true) end
            return found
        end

        local _, rootPart = Helpers.GetCharacterParts()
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
                Helpers.SafeUIStatus(string.format("%s (AI açı %d/%d)", stepText, i, maxTries))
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

        local _, curRP = Helpers.GetCharacterParts()
        if not curRP or not isTokenAlive(token) then return nil end
        local searchCenter = cabinFenceCenter or (preferredCF and preferredCF.Position) or curRP.Position
        local probeRad = cabinFenceCenter and 10 or CD_CONFIG.LocalProbeRadius
        local probeTargets = collectProbeTargets(searchCenter, probeRad, probeKeywords)
        local maxProbes = math.min(#probeTargets, 5)

        for pIdx = 1, maxProbes do
            if not isTokenAlive(token) then return nil end
            local _, probeRP = Helpers.GetCharacterParts()
            if not probeRP then return nil end
            local target = probeTargets[pIdx]
            local spots = buildSmartStandPoints(stageKey, target.CF, target.Obj, probeRP.Position, cabinFenceCenter)
            local triesForProbe = math.min(#spots, 2)

            for sIdx = 1, triesForProbe do
                if not isTokenAlive(token) then return nil end
                local spot = spots[sIdx]
                Helpers.SafeUIStatus(string.format("%s (AI tarama %d/%d)", stepText, pIdx, maxProbes))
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

        local _, rootPart = Helpers.GetCharacterParts()
        if not rootPart then return false end

        local interact = entry.Interact
        local cf = Helpers.GetTargetCFrame(interact) or entry.CFrame

        if cf and (rootPart.Position - cf.Position).Magnitude > 6.5 then
            local spots = buildSmartStandPoints(stageKey, cf, entry.Anchor, rootPart.Position, cabinFenceCenter)
            local standPos = (#spots > 0) and spots[1].StandPos or (cf.Position + Vector3.new(0, 1.2, 0))
            if not cdMoveAndFace(standPos, cf.Position, token) then return false end
            if not waitInterruptible(0.15, token) then return false end
        elseif cf then
            pcall(function()
                rootPart.CFrame = Helpers.GetSafeLookCFrame(rootPart.Position, cf.Position)
            end)
        end

        if not isTokenAlive(token) or not isInteractableEnabled(interact) then
            return false
        end

        local lp = getLocalPlayer()
        if interact:IsA("ProximityPrompt") then
            local origLOS, origMaxDist
            pcall(function()
                origLOS = interact.RequiresLineOfSight
                origMaxDist = interact.MaxActivationDistance
                Helpers.TrackPromptRestore(interact, origLOS, origMaxDist)
                interact.RequiresLineOfSight = false
                interact.MaxActivationDistance = math.max(tonumber(origMaxDist) or 10, 16)
            end)

            local triggered = false
            local localConns = {}
            pcall(function()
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

            local holdDur = tonumber(interact.HoldDuration) or 0
            if typeof(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, interact)
                waitInterruptible(0.25, token)
            end

            if not triggered and interact.Parent and interact.Enabled and isTokenAlive(token) then
                State.CooldownHeldPrompt = interact
                pcall(function() interact:InputHoldBegin() end)
                waitInterruptible(math.max(holdDur + 0.18, 0.22), token)
                pcall(function() interact:InputHoldEnd() end)
                if State.CooldownHeldPrompt == interact then
                    State.CooldownHeldPrompt = nil
                end
                waitInterruptible(0.2, token)
            end

            for _, c in ipairs(localConns) do
                untrackTempConn(c)
            end
            Helpers.RestoreTrackedPrompt(interact)

            return isTokenAlive(token) and (triggered or (not interact.Parent) or (not interact.Enabled))
        elseif interact:IsA("ClickDetector") then
            if typeof(fireclickdetector) == "function" then
                local okClick = pcall(fireclickdetector, interact)
                if not okClick then return false end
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
        local _, rootPart, humanoid = Helpers.GetCharacterParts()
        if not rootPart or not humanoid or not isTokenAlive(token) then return nil end

        Helpers.UnseatCharacter(humanoid, rootPart)
        if not isTokenAlive(token) or not rootPart.Parent or humanoid.Health <= 0 then return nil end

        local dir = flatDir(direction, rootPart.CFrame.LookVector)
        local startPos = rootPart.Position
        local goalPos = startPos + (dir * distance)

        State.IsMovingOrInteracting = false
        Helpers.RestoreCharacterCollision()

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
                local safeDist = hit and math.max(hit.Distance - 2.0, 0) or distance
                if safeDist < 1.0 then
                    return false
                end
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
            local _, rootPart = Helpers.GetCharacterParts()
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
            local _, rp = Helpers.GetCharacterParts()
            local lastPos = rp and rp.Position or startPos
            while (os.clock() - stableSince) < 0.45 and os.clock() < maxStableDeadline do
                if not isTokenAlive(token) then return false end
                local _, curRp = Helpers.GetCharacterParts()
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

    function Core.Cooldown.ResetLearnedMemory()
        State.CooldownMemory = type(State.CooldownMemory) == "table" and State.CooldownMemory or {}
        State.CooldownMemory.LearnedStages = {}
        State.CooldownMemory.ElevatorPanelOffset = nil
        Core.AI.RequestSave()
        Helpers.SafeUITelemetry()
        Helpers.SafeUIStatus("Asansör AI öğrenim hafızası sıfırlandı.")
    end

    function Core.Cooldown.SaveCurrentElevatorPoint()
        local _, rootPart = Helpers.GetCharacterParts()
        if not rootPart then
            Helpers.SafeUIStatus("Karakter hazır değil, asansör kaydedilemedi.")
            return false
        end

        State.CooldownMemory = type(State.CooldownMemory) == "table" and State.CooldownMemory or {}
        State.CooldownMemory.DormsDoorCF = rootPart.CFrame
        State.CooldownMemory.DormsEntryDir = flatDir(rootPart.CFrame.LookVector)
        State.CooldownMemory.ElevatorPanelOffset = nil
        recordStageSpotOutcome("DormsDoor", rootPart.Position, rootPart.Position + (State.CooldownMemory.DormsEntryDir * 3.2), true)
        Helpers.SafeUIStatus("Dorms asansör noktası AI hafızasına kaydedildi!")
        return true
    end

    function Core.Cooldown.Stop(reasonText)
        State.CooldownToken = (State.CooldownToken or 0) + 1
        State.CooldownRefreshing = false
        State.IsMovingOrInteracting = false
        Helpers.SafeUICooldownState(false)

        if reasonText then Helpers.SafeUIStatus(reasonText) end

        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end

        clearTempConns()

        local heldPrompt = State.CooldownHeldPrompt
        State.CooldownHeldPrompt = nil
        if heldPrompt and heldPrompt.Parent then
            pcall(function() heldPrompt:InputHoldEnd() end)
        end

        local _, rootPart, humanoid = Helpers.GetCharacterParts()
        if humanoid and rootPart and rootPart.Parent then
            pcall(function() humanoid:MoveTo(rootPart.Position) end)
        end

        Helpers.RestoreCharacterCollision()

        local threadToCancel = State.CooldownThread
        State.CooldownThread = nil
        if threadToCancel and threadToCancel ~= coroutine.running() then
            pcall(task.cancel, threadToCancel)
        end
        if threadToCancel then
            Helpers.CleanupOwnerResources(threadToCancel)
            if Core.Boat and typeof(Core.Boat.ReleaseDepositLock) == "function" then
                Core.Boat.ReleaseDepositLock(threadToCancel)
            end
            if typeof(Core.ReleaseZoneBuildLock) == "function" then
                Core.ReleaseZoneBuildLock(threadToCancel)
            end
        end
    end

    function Core.Cooldown.Start()
        local now = os.clock()
        if (now - lastBtnClickAt) < 0.28 then return end
        lastBtnClickAt = now

        if State.CooldownRefreshing then
            Core.Cooldown.Stop("Cooldown tazeleme durduruldu.")
            return
        end

        if Core.Patrol and typeof(Core.Patrol.Stop) == "function" then
            pcall(Core.Patrol.Stop, nil)
        end

        State.CooldownToken = (State.CooldownToken or 0) + 1
        local myToken = State.CooldownToken
        State.CooldownRefreshing = true
        Helpers.SafeUICooldownState(true)
        Helpers.SafeUIStatus("Cooldown AI [1/6]: Çevre taranıyor...")

        State.CooldownThread = task.spawn(function()
            local ok, err = pcall(function()
                if Core.AI and typeof(Core.AI.EnsureInteractiveRegistry) == "function" then
                    pcall(Core.AI.EnsureInteractiveRegistry)
                end
                if not isTokenAlive(myToken) then return end

                local _, rootPart = Helpers.GetCharacterParts()
                if not rootPart then
                    Core.Cooldown.Stop("Karakter bulunamadı, işlem iptal edildi.")
                    return
                end

                local dormsAnchorCF, dormsAnchorObj = findDormsElevatorAnchor(myToken)
                if not isTokenAlive(myToken) then return end

                _, rootPart = Helpers.GetCharacterParts()
                if not rootPart then
                    Core.Cooldown.Stop("Karakter kayboldu veya asansör geçişi kesildi.")
                    return
                end

                if dormsAnchorCF and (rootPart.Position - dormsAnchorCF.Position).Magnitude > 20 then
                    Helpers.SafeUIStatus("Cooldown AI [1/6]: Asansör bölgesine gidiliyor...")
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
                    Helpers.SafeUIStatus("Cooldown AI [1/6]: Kapı açılıyor...")
                    local doorOpened = triggerElevatorInteract("DormsDoor", dormsDoorPrompt, myToken, nil)
                    if not doorOpened and isTokenAlive(myToken) then
                        Helpers.SafeUIStatus("Cooldown AI [1/6]: Kapı tekrar deneniyor...")
                        if not waitInterruptible(0.25, myToken) then return end
                        local retryDoor = waitForPromptToAppear(CD_CONFIG.DoorOpenKeywords, CD_CONFIG.DoorRejectKeywords, 0.6, myToken)
                        if retryDoor then
                            doorOpened = triggerElevatorInteract("DormsDoor", retryDoor, myToken, nil)
                        end
                    end
                    if not isTokenAlive(myToken) then return end
                    if not doorOpened then
                        local alreadyLobby = waitForPromptToAppear(CD_CONFIG.LobbyKeywords, nil, 0.5, myToken)
                        if not alreadyLobby then
                            Core.Cooldown.Stop("Dorms kapısı açılamadı (etkileşim doğrulanmadı).")
                            return
                        end
                    end
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                else
                    local alreadyLobby = waitForPromptToAppear(CD_CONFIG.LobbyKeywords, nil, 0.5, myToken)
                    if not alreadyLobby then
                        Core.Cooldown.Stop("Open Door bulunamadı! Kapıda 'Asansör Kaydet'e basın.")
                        return
                    end
                    local _, rpFresh = Helpers.GetCharacterParts()
                    if not rpFresh then
                        Core.Cooldown.Stop("Karakter bulunamadı, işlem iptal edildi.")
                        return
                    end
                    dormsDoorPos = rpFresh.Position
                end

                Helpers.SafeUIStatus("Cooldown AI [2/6]: Kabine giriliyor (Lobby)...")
                local _, rp2 = Helpers.GetCharacterParts()
                if not rp2 then
                    if isTokenAlive(myToken) then
                        Core.Cooldown.Stop("Karakter kayboldu veya asansör geçişi kesildi.")
                    end
                    return
                end
                if not isTokenAlive(myToken) then return end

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
                    Core.Cooldown.Stop("Asansör içinde 'Lobby' etkileşimi bulunamadı.")
                    return
                end

                if dormsDoorPos then
                    State.CooldownMemory.ElevatorPanelOffset = lobbyPrompt.CFrame.Position - dormsDoorPos
                    Core.AI.RequestSave()
                end

                local _, rpBeforeLobby = Helpers.GetCharacterParts()
                local preLobbyPos = rpBeforeLobby and rpBeforeLobby.Position or lobbyPrompt.CFrame.Position

                Helpers.SafeUIStatus("Cooldown AI [2/6]: Lobby seçildi, geçiş bekleniyor...")
                if not triggerElevatorInteract("LobbyPanel", lobbyPrompt, myToken, cabinGuessPos) then
                    if isTokenAlive(myToken) then
                        Core.Cooldown.Stop("'Lobby' paneli tetiklenemedi.")
                    end
                    return
                end
                if not waitForElevatorRideAndAutoOpen(preLobbyPos, myToken) then
                    if isTokenAlive(myToken) then
                        Core.Cooldown.Stop("Karakter kayboldu veya asansör geçişi kesildi.")
                    end
                    return
                end

                local _, rpLobbyInside = Helpers.GetCharacterParts()
                if not rpLobbyInside then
                    if isTokenAlive(myToken) then
                        Core.Cooldown.Stop("Karakter kayboldu veya asansör geçişi kesildi.")
                    end
                    return
                end
                if not isTokenAlive(myToken) then return end
                local lobbyCabinPos = rpLobbyInside.Position
                local lobbyExitDir = findWidestOpenDoorwayDirection(lobbyCabinPos, nil)

                Helpers.SafeUIStatus("Cooldown AI [3/6]: Lobby'ye çıkılıyor...")
                local lobbyOutsidePos = stepForwardSmooth(lobbyExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                Helpers.SafeUIStatus("Cooldown AI [3/6]: 1 saniye bekleniyor...")
                if not waitInterruptible(CD_CONFIG.LobbyWaitSeconds, myToken) then return end

                Helpers.SafeUIStatus("Cooldown AI [4/6]: Dönüş kapısına yaklaşılıyor...")
                local returnDir = lobbyOutsidePos and flatDir(lobbyOutsidePos - lobbyCabinPos, lobbyExitDir) or lobbyExitDir
                local returnDoorCF = Helpers.GetSafeLookCFrame(lobbyCabinPos + (returnDir * 4.5), lobbyCabinPos)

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
                    Helpers.SafeUIStatus("Cooldown AI [4/6]: Dönüş kapısı açılıyor...")
                    local returnDoorOpened = triggerElevatorInteract("LobbyReturnDoor", lobbyReturnDoorPrompt, myToken, nil)
                    if not returnDoorOpened and isTokenAlive(myToken) then
                        Helpers.SafeUIStatus("Cooldown AI [4/6]: Dönüş kapısı tekrar deneniyor...")
                        if not waitInterruptible(0.25, myToken) then return end
                        local retryReturnDoor = waitForPromptToAppear(CD_CONFIG.DoorOpenKeywords, CD_CONFIG.DoorRejectKeywords, 0.6, myToken)
                        if retryReturnDoor then
                            returnDoorOpened = triggerElevatorInteract("LobbyReturnDoor", retryReturnDoor, myToken, nil)
                        end
                    end
                    if not isTokenAlive(myToken) then return end
                    if not returnDoorOpened then
                        local alreadyFacility = waitForPromptToAppear(CD_CONFIG.FacilityKeywords, nil, 0.5, myToken)
                        if not alreadyFacility then
                            Core.Cooldown.Stop("Dönüş kapısı açılamadı (etkileşim doğrulanmadı).")
                            return
                        end
                    end
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                end

                Helpers.SafeUIStatus("Cooldown AI [5/6]: Kabine giriliyor (Facility)...")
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
                    Core.Cooldown.Stop("Asansör içinde 'Facility' etkileşimi bulunamadı.")
                    return
                end

                local _, rpBeforeFacility = Helpers.GetCharacterParts()
                local preFacilityPos = rpBeforeFacility and rpBeforeFacility.Position or facilityPrompt.CFrame.Position

                Helpers.SafeUIStatus("Cooldown AI [5/6]: Facility seçildi, dönüş bekleniyor...")
                if not triggerElevatorInteract("FacilityPanel", facilityPrompt, myToken, lobbyCabinPos) then
                    if isTokenAlive(myToken) then
                        Core.Cooldown.Stop("'Facility' paneli tetiklenemedi.")
                    end
                    return
                end
                if not waitForElevatorRideAndAutoOpen(preFacilityPos, myToken) then
                    if isTokenAlive(myToken) then
                        Core.Cooldown.Stop("Karakter kayboldu veya asansör geçişi kesildi.")
                    end
                    return
                end

                local _, rpBackInside = Helpers.GetCharacterParts()
                if not rpBackInside then
                    if isTokenAlive(myToken) then
                        Core.Cooldown.Stop("Karakter kayboldu veya asansör geçişi kesildi.")
                    end
                    return
                end
                if not isTokenAlive(myToken) then return end
                local backExitDir = findWidestOpenDoorwayDirection(
                    rpBackInside.Position,
                    State.CooldownMemory.DormsEntryDir and (-State.CooldownMemory.DormsEntryDir) or nil
                )

                Helpers.SafeUIStatus("Cooldown AI [6/6]: Eski konuma çıkılıyor...")
                stepForwardSmooth(backExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                Helpers.SafeUIStatus("Cooldown AI [6/6]: Tamamlanıyor...")
                if not waitInterruptible(CD_CONFIG.ReturnWaitSeconds, myToken) then return end

                Core.Cooldown.Stop("Cooldown AI ile başarıyla tazelendi.")
            end)

            if not ok then
                warn("[CooldownTazele] Hata:", err)
                Core.Cooldown.Stop("Cooldown hatası: " .. tostring(err))
            elseif isTokenAlive(myToken) then
                Core.Cooldown.Stop("Cooldown tazeleme tamamlandı.")
            end
        end)
    end
end

-- ============================================================================
-- [MODULE: 02e_patrol_zones.lua]
-- ============================================================================
-- ==========================================
-- 7. BÖLGESEL DEVRİYE HARİTALAMA (ZEMİN HİZALI), AI ÖĞRENME & TARAMA
-- ==========================================
do
    local Workspace = Services.Workspace
    local AI_CONFIG = Constants.AI_CONFIG

    function Core.ReleaseZoneBuildLock(targetThread)
        if targetThread == nil or State.AI.ZoneBuildOwnerThread == targetThread then
            State.AI.IsBuildingZones = false
            State.AI.ZoneBuildOwnerThread = nil
        end
        if targetThread == nil or State.AI.RebuildOwnerThread == targetThread then
            State.AI.IsRebuildingZones = false
            State.AI.RebuildOwnerThread = nil
        end
    end

    function Core.BuildPatrolZones()
        if State.AI.IsBuildingZones then return end
        local myThread = coroutine.running()
        State.AI.IsBuildingZones = true
        State.AI.ZoneBuildOwnerThread = myThread

        local buildSessionToken = CURRENT_SESSION_TOKEN

        local ok, err = pcall(function()
            Core.AI.PruneExpiredAlerts()
            Core.AI.StartLiveWatcher()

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
                local walkablePos = isCustom and pos or (Helpers.GetWalkableFloorPosition(pos, sourceObj) or pos)

                for _, existing in ipairs(builtZones) do
                    local delta = existing.Position - walkablePos
                    local horizSq = (delta.X * delta.X) + (delta.Z * delta.Z)
                    if math.abs(delta.Y) <= 9 and horizSq < mergeRadiusSq then
                        existing.Density = (existing.Density or 1) + 1
                        return existing
                    end
                end

                local baseKey = Core.AI.MakeZoneKey(name, walkablePos)
                local key = baseKey
                local suffix = 2
                while usedZoneKeys[key] do
                    key = baseKey .. "_" .. tostring(suffix)
                    suffix += 1
                end
                usedZoneKeys[key] = true

                Core.AI.GetOrCreateZoneStat(key)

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
                if obj and obj.Parent and not Helpers.IsPlayerCharacterDescendant(obj) then
                    if Helpers.IsInteractableClass(obj) then
                        State.AI.InteractiveRegistry[obj] = true
                        if obj:IsA("ProximityPrompt") or obj:IsA("ClickDetector") then
                            table.insert(pendingPrompts, obj)
                        end
                    elseif (obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Folder")) and not isOnBoatModel(obj) then
                        local objName = obj.Name
                        if Helpers.MatchesKeyword(objName, Config.RoomZoneKeywords) and not Helpers.MatchesKeyword(objName, Config.BoatNames) then
                            local isSingleSmallProp = (obj:IsA("BasePart") and obj.Size.Magnitude < 10)
                                or (obj:IsA("Model") and not Helpers.IsRoomOrMapContainer(obj))
                            if not isSingleSmallProp then
                                local cf = Helpers.GetTargetCFrame(obj)
                                if cf then
                                    addOrMergeZone(objName, cf.Position, false, obj)
                                end
                            end
                        elseif obj:IsA("BasePart")
                            and obj ~= Workspace.Terrain
                            and obj.CanCollide
                            and obj.Transparency < 0.9
                            and math.abs(obj.CFrame.UpVector.Y) >= 0.85 then
                            local s = obj.Size
                            if s.X >= 14 and s.Z >= 14 and s.Y <= 6 and not Helpers.MatchesKeyword(objName, Config.BoatNames) then
                                table.insert(structuralFloors, obj)
                            end
                        end
                    end
                end
            end

            if State.SessionToken ~= buildSessionToken then return end
            State.AI.RegistryPrimed = true

            sliceStart = os.clock()
            for idx, promptObj in ipairs(pendingPrompts) do
                if idx % 40 == 0 and (os.clock() - sliceStart) > AI_CONFIG.MaxFrameBudget then
                    task.wait()
                    if State.SessionToken ~= buildSessionToken then return end
                    sliceStart = os.clock()
                end
                if promptObj and promptObj.Parent and not isOnBoatModel(promptObj) and not Helpers.SafeIsDepositPrompt(promptObj, false) then
                    local rootTarget, anchorPart = Helpers.ResolveEvidenceRoot(promptObj)
                    if rootTarget and anchorPart and not isOnBoatModel(rootTarget) then
                        local propNames = string.lower(anchorPart.Name .. " " .. rootTarget.Name)
                        local promptTxt = promptObj:IsA("ProximityPrompt")
                            and string.lower((promptObj.ObjectText or "") .. " " .. (promptObj.ActionText or "") .. " " .. promptObj.Name)
                            or string.lower(promptObj.Name)
                        local combinedText = promptTxt .. " " .. propNames

                        if not Helpers.MatchesKeyword(combinedText, Config.PromptBlacklist)
                            and not Helpers.MatchesKeyword(propNames, Config.NonEvidencePropBlacklist)
                            and not Helpers.MatchesKeyword(propNames, Config.BoatNames) then
                            local cf = Helpers.GetTargetCFrame(anchorPart)
                            if cf then
                                addOrMergeZone("Bölge_" .. rootTarget.Name, cf.Position, false, rootTarget)
                            end
                        end
                    end
                end
            end

            if State.SessionToken ~= buildSessionToken then return end

            if #builtZones < 3 and #structuralFloors > 0 then
                sliceStart = os.clock()
                for i = 1, math.min(#structuralFloors, 40) do
                    if i % 20 == 0 and (os.clock() - sliceStart) > AI_CONFIG.MaxFrameBudget then
                        task.wait()
                        if State.SessionToken ~= buildSessionToken then return end
                        sliceStart = os.clock()
                    end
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
                local stat = Core.AI.GetOrCreateZoneStat(zone.Key)
                stat.Density = zone.Density
            end
            State.CurrentZoneIndex = 1

            State.AI.ZoneGraphVersion = (State.AI.ZoneGraphVersion or 0) + 1
            Core.AI.RebuildZoneNeighbors()

            local boatOk = Helpers.SafeVerifyBoat(false)
            local boatTag = "Tekne: Taranıyor"
            if BoatMemory and BoatMemory.ManualLocked then
                boatTag = "Tekne: Kayıtlı"
            elseif boatOk then
                boatTag = "Tekne: Doğrulandı"
            end

            Helpers.SafeUIZone(string.format("%d Oda (AI Aktif) | %s", #State.PatrolZones, boatTag))
            Helpers.SafeUITelemetry()
        end)

        if State.AI.ZoneBuildOwnerThread == myThread then
            State.AI.IsBuildingZones = false
            State.AI.ZoneBuildOwnerThread = nil
        end
        if not ok then
            warn("[DetectiveAI] BuildPatrolZones hatası:", err)
        end
    end

    function Core.LearnNearbyEvidences()
        local _, rootPart = Helpers.GetCharacterParts()
        if not rootPart then return end

        local camera = Workspace.CurrentCamera
        local camLook = camera and camera.CFrame.LookVector or rootPart.CFrame.LookVector

        local nearbyParts = Helpers.GetNearbyPartsSafe(rootPart.Position, AI_CONFIG.LearnRadius)
        if #nearbyParts == 0 then
            Helpers.SafeUIStatus("30 stud yakında öğrenilecek nesne bulunamadı.")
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
            if not Helpers.IsInteractableClass(desc) then return end
            if Helpers.IsPlayerCharacterDescendant(desc) then return end
            if (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) and Helpers.SafeIsDepositPrompt(desc, false) then
                return
            end

            local rootObj, anchorPart = Helpers.ResolveEvidenceRoot(desc)
            if not rootObj or not anchorPart then return end
            if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat") then return end

            local cf = Helpers.GetTargetCFrame(anchorPart) or Helpers.GetTargetCFrame(rootObj)
            if not cf then return end

            local offset = cf.Position - rootPart.Position
            local dist = offset.Magnitude
            if dist > AI_CONFIG.LearnRadius then return end

            local isPrompt = desc:IsA("ProximityPrompt")
            local promptStr = isPrompt and ((desc.ObjectText or "") .. " " .. (desc.ActionText or "")) or ""
            local combined = string.lower(rootObj.Name .. " " .. anchorPart.Name .. " " .. promptStr)

            if Helpers.MatchesKeyword(combined, Config.BoatNames) then return end

            local dir = dist > 0.01 and (offset / dist) or camLook
            local lookDot = camLook:Dot(dir)

            local isSoftTrap = Helpers.MatchesKeyword(combined, AI_CONFIG.SoftTrapKeywords)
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
            if part and part.Parent and not Helpers.IsPlayerCharacterDescendant(part) then
                Helpers.CollectPartInteractives(part, evaluateInteractive)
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
            Helpers.SafeUIStatus("30 stud yakında öğrenilecek geçerli kanıt bulunamadı.")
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

                if not Helpers.IsGenericObjectName(rLower) and #rLower >= 2 then
                    State.LearnedEvidenceNames[rLower] = true
                    Core.AI.ReinforceFeature("Name", rLower, 0.30)
                end
                if not Helpers.IsGenericObjectName(aLower) and #aLower >= 2 then
                    State.LearnedEvidenceNames[aLower] = true
                    Core.AI.ReinforceFeature("Name", aLower, 0.25)
                end

                for _, mId in ipairs(Helpers.CollectMeshIds(item.Root) or {}) do
                    State.LearnedMeshIds[mId] = true
                    Core.AI.ReinforceFeature("Mesh", mId, 0.35)
                    meshCount += 1
                end

                local visSig = Core.AI.BuildVisualSignature(item.Anchor)
                if visSig then
                    Core.AI.ReinforceFeature("Visual", visSig, 0.20)
                end

                if item.Prompt then
                    local objTxt = string.lower(item.Prompt.ObjectText or "")
                    local actTxt = string.lower(item.Prompt.ActionText or "")
                    if #objTxt >= 3 and not Helpers.IsGenericObjectName(objTxt) and not Helpers.MatchesKeyword(objTxt, Config.PromptBlacklist) then
                        State.LearnedPromptTexts[objTxt] = true
                        Core.AI.ReinforceFeature("Prompt", objTxt, 0.30)
                    end
                    if #actTxt >= 4 and actTxt ~= "interact" and actTxt ~= "use" and not Helpers.MatchesKeyword(actTxt, Config.PromptBlacklist) then
                        State.LearnedPromptTexts[actTxt] = true
                        Core.AI.ReinforceFeature("Prompt", actTxt, 0.20)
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
                    Core.AI.RecordZoneVisit(closestZone, 1)
                end

                table.insert(learnedNamesList, item.Root.Name)
            end
        end

        Helpers.SafeUITelemetry()
        Helpers.SafeUIStatus(string.format("AI Öğrendi: %s (Mesh: %d)", table.concat(learnedNamesList, ", "), meshCount))
    end
end

-- ==========================================
-- 9. KİLİTLENMEZ & HATA KORUMALI ANA DEVRİYE MOTORU
-- ==========================================
do
    local Workspace = Services.Workspace
    local lastPatrolToggleAt = 0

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

        local targetCF = Helpers.GetTargetCFrame(targetEv.AnchorPart) or Helpers.GetTargetCFrame(targetEv.Object) or targetEv.CFrame
        if not targetCF then return false end
        targetEv.CFrame = targetCF

        Helpers.SafeUIStatus("Kanıt alınıyor: " .. targetEv.Object.Name)
        local arrived = Helpers.MoveToCFrame(targetCF, nil, function()
            return isPatrolAlive(myToken)
        end)
        if not isPatrolAlive(myToken) then return false end

        if not arrived then
            local _, _, humNow = Helpers.GetCharacterParts()
            if humNow and humNow.Parent and humNow.Health > 0 then
                Core.AI.RecordInteractionOutcome(targetEv, false, "MoveFailed")
            end
            return false
        end

        if not targetEv.Object:IsDescendantOf(Workspace) or not targetEv.Interact:IsDescendantOf(Workspace) then
            return false
        end

        task.wait(0.12)
        if not isPatrolAlive(myToken) then return false end

        local collected = false
        local verifyReason = nil
        local lastFailReason = nil
        local retries = math.max(tonumber(Config.RetryInteractCount) or 3, 1)

        for _ = 1, retries do
            if not isPatrolAlive(myToken) then break end
            if not targetEv.Object:IsDescendantOf(Workspace) or not targetEv.Interact:IsDescendantOf(Workspace) then
                break
            end

            local okVerify, reason = Core.TriggerAndVerifyEvidence(targetEv)
            if okVerify then
                collected = true
                verifyReason = reason
                break
            end
            lastFailReason = reason
            if reason == "InvalidTarget"
                or reason == "NoInteract"
                or reason == "TargetUnavailable"
                or reason == "RemovedWithoutCounterIncrease" then
                break
            end
            task.wait(0.12)
        end

        State.IsMovingOrInteracting = false

        if collected then
            local newCount, targetMax = Core.EvidenceCounter.RegisterVerified(targetEv.Object, verifyReason)
            Helpers.SafeUIStatus(string.format("Doğrulandı (%d/%d): %s", newCount, targetMax or Config.TargetEvidenceCount, targetEv.Object.Name))
        elseif lastFailReason == "RemovedWithoutCounterIncrease" then
            Helpers.SafeUIStatus("Sahte hedef elendi (sayaç artmadı): " .. targetEv.Object.Name)
        end

        return collected
    end

    function Core.Patrol.Stop(reasonText)
        State.PatrolToken = (State.PatrolToken or 0) + 1
        genv.AutoDetective = false
        State.LoopRunning = false
        State.IsMovingOrInteracting = false
        RuntimeCache.ActiveMoveToken += 1

        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end

        Helpers.RestoreCharacterCollision()
        Helpers.SafeUIPatrolState(false)

        if reasonText then Helpers.SafeUIStatus(reasonText) end

        local oldThread = State.PatrolThread
        State.PatrolThread = nil
        if oldThread and oldThread ~= coroutine.running() then
            pcall(task.cancel, oldThread)
        end
        if oldThread then
            Helpers.CleanupOwnerResources(oldThread)
            if Core.Boat and typeof(Core.Boat.ReleaseDepositLock) == "function" then
                Core.Boat.ReleaseDepositLock(oldThread)
            end
            if typeof(Core.ReleaseZoneBuildLock) == "function" then
                Core.ReleaseZoneBuildLock(oldThread)
            end
        end
    end

    function Core.Patrol.Start()
        if State.CooldownRefreshing and Core.Cooldown and typeof(Core.Cooldown.Stop) == "function" then
            pcall(Core.Cooldown.Stop, nil)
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
        if oldThread then
            Helpers.CleanupOwnerResources(oldThread)
            if Core.Boat and typeof(Core.Boat.ReleaseDepositLock) == "function" then
                Core.Boat.ReleaseDepositLock(oldThread)
            end
            if typeof(Core.ReleaseZoneBuildLock) == "function" then
                Core.ReleaseZoneBuildLock(oldThread)
            end
        end

        State.PatrolToken = (State.PatrolToken or 0) + 1
        local myToken = State.PatrolToken
        genv.AutoDetective = true
        State.LoopRunning = true
        State.IsMovingOrInteracting = false
        Helpers.SafeUIPatrolState(true)
        Helpers.SafeUIStatus("Devriye başlatılıyor...")

        State.PatrolThread = task.spawn(function()
            local consecutiveErrors = 0
            local consecutiveDepositFails = 0

            while isPatrolAlive(myToken) do
                local okTick, tickErr = pcall(function()
                    local _, rootPart = Helpers.GetCharacterParts()
                    if not rootPart then
                        Helpers.SafeUIStatus("Karakter bekleniyor...")
                        task.wait(0.5)
                        return
                    end

                    local currentCount, targetCount = Core.EvidenceCounter.Sync()
                    local curNum = tonumber(currentCount) or 0
                    local targetNum = math.max(tonumber(targetCount) or tonumber(Config.TargetEvidenceCount) or 8, 1)

                    if curNum >= targetNum then
                        Helpers.SafeUIStatus("Hedef kanıt tamamlandı, tekneye teslim ediliyor...")
                        local deposited = Helpers.SafeDepositAtBoat(true)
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

                    local activeList = Core.ScanForActiveEvidences(nil, nil)
                    if #activeList > 0 then
                        collectSingleEvidence(activeList[1], myToken)
                        task.wait(0.18)
                        return
                    end

                    if #State.PatrolZones == 0 then
                        if State.AI.IsBuildingZones then
                            Helpers.SafeUIStatus("Oda taraması tamamlanıyor...")
                            task.wait(0.3)
                            return
                        else
                            Core.BuildPatrolZones()
                            if not isPatrolAlive(myToken) then return end
                            _, rootPart = Helpers.GetCharacterParts()
                            if not rootPart then
                                task.wait(0.3)
                                return
                            end
                        end
                    end

                    if #State.PatrolZones > 0 then
                        local liveBoatCF = (Core.Boat and typeof(Core.Boat.GetLiveDepositCFrame) == "function")
                            and Core.Boat.GetLiveDepositCFrame()
                            or nil
                        local boatPos = liveBoatCF and liveBoatCF.Position or nil
                        local zone = Core.AI.SelectNextPatrolZone(
                            rootPart.Position,
                            boatPos,
                            Core.AI.GetInventoryFillRatio()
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

                        Helpers.SafeUIZone(string.format("AI Devriye: %s (%d oda)", zone.Name, #State.PatrolZones))
                        Helpers.SafeUIStatus("Oda taranıyor: " .. zone.Name)

                        local arrived = Core.AI.MoveToZone(zone, nil, function()
                            return isPatrolAlive(myToken)
                        end)
                        State.IsMovingOrInteracting = false
                        if not isPatrolAlive(myToken) then return end

                        if arrived then
                            task.wait(0.38)
                            if not isPatrolAlive(myToken) then return end

                            local zoneStat = Core.AI.GetOrCreateZoneStat(zone.Key)
                            local prevLastVisited = zoneStat.LastVisited
                            local roomEvidences = Core.ScanForActiveEvidences(zone.Position, Config.ZoneScanRadius or 95)
                            local collectedInZone = 0

                            for _, ev in ipairs(roomEvidences) do
                                if not isPatrolAlive(myToken) then break end
                                local cNow, cTarget = Core.EvidenceCounter.Sync()
                                if (tonumber(cNow) or 0) >= math.max(tonumber(cTarget) or tonumber(Config.TargetEvidenceCount) or 8, 1) then
                                    break
                                end
                                if ev and ev.Object and ev.Object:IsDescendantOf(Workspace) then
                                    Helpers.SafeUIStatus("Odada kanıt bulundu: " .. ev.Object.Name)
                                    if collectSingleEvidence(ev, myToken) then
                                        collectedInZone += 1
                                    end
                                    task.wait(0.14)
                                end
                            end

                            if isPatrolAlive(myToken) and zoneStat.LastVisited == prevLastVisited then
                                local _, _, humZone = Helpers.GetCharacterParts()
                                if humZone and humZone.Parent and humZone.Health > 0 then
                                    Core.AI.RecordZoneVisit(zone, collectedInZone)
                                end
                            end
                        end
                    else
                        State.IsMovingOrInteracting = false
                        Helpers.SafeUIStatus("Kanıt ve oda bekleniyor...")
                        task.wait(0.6)
                    end
                end)

                if not okTick then
                    consecutiveErrors += 1
                    warn("[PatrolLoop] Kurtarılan hata:", tickErr)
                    State.IsMovingOrInteracting = false
                    Helpers.RestoreCharacterCollision()
                    Helpers.SafeUIStatus("Hata toparlandı, devam ediliyor...")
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
                Helpers.RestoreCharacterCollision()
                if State.ActiveTween then
                    pcall(function() State.ActiveTween:Cancel() end)
                    State.ActiveTween = nil
                end
                Helpers.SafeUIPatrolState(false)
                Helpers.SafeUIStatus("Durduruldu.")
            end
        end)
    end

    function Core.Patrol.Toggle()
        local now = os.clock()
        if (now - lastPatrolToggleAt) < 0.25 then return end
        lastPatrolToggleAt = now

        if genv.AutoDetective then
            Core.Patrol.Stop("Durduruldu.")
        else
            Core.Patrol.Start()
        end
    end
end

-- ==========================================
-- 10. UI TARAFININ ÇAĞIRACAĞI ÇEKİRDEK AKSİYON CALLBACK'LERİ
-- ==========================================
do
    local lastManualDepositTriggerAt = 0

    function Core.AddCustomZone()
        local _, rootPart = Helpers.GetCharacterParts()
        if not rootPart then
            Helpers.SafeUIStatus("Karakter hazır değil, bölge eklenemedi.")
            return false, nil
        end

        local zoneName = "ÖzelBölge #" .. tostring(#State.CustomZones + 1)
        local zoneKey = Core.AI.MakeZoneKey(zoneName, rootPart.Position)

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

        pcall(Core.AI.GetOrCreateZoneStat, zoneKey)
        State.AI.ZoneGraphVersion = (State.AI.ZoneGraphVersion or 0) + 1
        pcall(Core.AI.RebuildZoneNeighbors)

        Helpers.SafeUIZone(string.format("%s eklendi (%d oda)", zoneName, #State.PatrolZones))
        Helpers.SafeUITelemetry()
        Helpers.SafeUIStatus("Bulunduğunuz konum devriye rotasına eklendi!")
        return true, newZone
    end

    function Core.RebuildZonesAndBoat()
        if State.SessionToken ~= CURRENT_SESSION_TOKEN then
            return #State.PatrolZones, false
        end
        if State.AI.IsRebuildingZones or State.AI.IsBuildingZones then
            Helpers.SafeUIStatus("Yeniden tarama zaten sürüyor...")
            return #State.PatrolZones, BoatMemory.Verified == true
        end

        if genv.AutoDetective or State.LoopRunning then
            if Core.Patrol and typeof(Core.Patrol.Stop) == "function" then
                pcall(Core.Patrol.Stop, nil)
            end
        end
        if State.CooldownRefreshing then
            if Core.Cooldown and typeof(Core.Cooldown.Stop) == "function" then
                pcall(Core.Cooldown.Stop, nil)
            end
        end

        local myThread = coroutine.running()
        State.AI.IsRebuildingZones = true
        State.AI.RebuildOwnerThread = myThread

        local okRebuild, zoneCount, boatValid = pcall(function()
            if State.SessionToken ~= CURRENT_SESSION_TOKEN then
                return #State.PatrolZones, false
            end

            Helpers.SafeUIStatus("Odalar ve tekne yeniden taranıyor...")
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
                Helpers.SafeUIBoat("Taranıyor...")
            end

            table.clear(State.TempBlacklist)
            table.clear(State.CollectedCache)
            State.CurrentZoneIndex = 1

            if State.SessionToken ~= CURRENT_SESSION_TOKEN then
                return #State.PatrolZones, false
            end

            pcall(Core.BuildPatrolZones)

            if State.SessionToken ~= CURRENT_SESSION_TOKEN then
                return #State.PatrolZones, false
            end

            local validBoat = Helpers.SafeVerifyBoat(true)
            if State.SessionToken ~= CURRENT_SESSION_TOKEN then
                return #State.PatrolZones, false
            end

            if BoatMemory.ManualLocked then
                Helpers.SafeUIStatus(string.format("%d oda tarandı (Kayıtlı tekne korundu).", #State.PatrolZones))
            elseif validBoat then
                Helpers.SafeUIStatus(string.format("%d oda tarandı ve tekne doğrulandı!", #State.PatrolZones))
            else
                Helpers.SafeUIStatus(string.format("%d oda tarandı (Tekne henüz bulunamadı).", #State.PatrolZones))
            end
            Helpers.SafeUITelemetry()
            return #State.PatrolZones, validBoat
        end)

        if State.AI.RebuildOwnerThread == myThread then
            State.AI.IsRebuildingZones = false
            State.AI.RebuildOwnerThread = nil
        end

        if not okRebuild then
            warn("[RebuildZonesAndBoat] Hata:", zoneCount)
            Helpers.SafeUIStatus("Yeniden tarama hatası: " .. tostring(zoneCount))
            return #State.PatrolZones, false
        end
        return zoneCount, boatValid
    end

    function Core.AdjustManualCounter(delta)
        local step = math.floor(tonumber(delta) or 0)
        local nextVal = math.max(0, (tonumber(State.CurrentCollected) or 0) + step)
        State.VerifiedCollected = nextVal
        State.CounterSource = "Manuel"
        Helpers.SafeUICounter(nextVal, "Manuel")

        local target = tonumber(Config.TargetEvidenceCount) or 8
        if step > 0 and nextVal >= target then
            if genv.AutoDetective or State.CooldownRefreshing then
                return nextVal
            end
            local now = os.clock()
            if (now - lastManualDepositTriggerAt) < 0.4 then
                return nextVal
            end
            lastManualDepositTriggerAt = now
            task.spawn(function()
                if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
                Helpers.SafeDepositAtBoat(false)
            end)
        end
        return nextVal
    end

    function Core.SyncCounterFromUI()
        local ok, cur, maxVal, src = pcall(Core.EvidenceCounter.Sync)
        if not ok then
            Helpers.SafeUIStatus("Sayaç eşitleme hatası.")
            return nil, nil, nil
        end
        local srcLabel = (src == "HUD" and "HUD")
            or (src == "Stat" and "Stat")
            or "Doğrulanan"
        Helpers.SafeUICounter(cur, srcLabel)
        Helpers.SafeUIStatus(string.format(
            "Sayaç eşitlendi: %d / %d (%s)",
            cur or 0,
            maxVal or Config.TargetEvidenceCount,
            srcLabel
        ))
        return cur, maxVal, srcLabel
    end

    function Core.SetMovementMode(mode)
        if mode == "Teleport" or mode == "Tween" then
            Config.MovementMode = mode
        else
            Config.MovementMode = (Config.MovementMode == "Tween") and "Teleport" or "Tween"
        end
        return Config.MovementMode
    end

    function Core.SetNoclip(enabled)
        if type(enabled) == "boolean" then
            Config.NoclipOnMove = enabled
        else
            Config.NoclipOnMove = not Config.NoclipOnMove
        end
        if not Config.NoclipOnMove then
            pcall(Helpers.RestoreCharacterCollision)
        end
        return Config.NoclipOnMove
    end
end

-- ============================================================================
-- [MODULE: 03_ui.lua]
-- ============================================================================
-- ==========================================
-- 03_ui.lua — PC & MOBİL UYUMLU ARAYÜZ KATMANI (SGX V3.7)
-- ==========================================
-- Saf arayüz + olay bağlama katmanıdır.
-- Çekirdek oyun mantığı veya Workspace tarama döngüsü içermez;
-- yalnızca Config, State, Connections ve Core callback'leri ile iletişim kurar.
-- Açılışta UI.Mount() çağırmaz; başlatma 04_bootstrap.lua tarafından yapılır.

do
    local Players = (Services and Services.Players) or game:GetService("Players")
    local Workspace = (Services and Services.Workspace) or game:GetService("Workspace")
    local UserInputService = (Services and Services.UserInputService) or game:GetService("UserInputService")
    local TweenService = (Services and Services.TweenService) or game:GetService("TweenService")
    local CoreGuiService = (Services and Services.CoreGui) or nil

    local PANEL_BASE_W = 312
    local PANEL_BASE_H = 314
    local CLOSE_ARM_WINDOW = 2.5

    local COLORS = {
        Accent = Color3.fromRGB(235, 64, 90),
        PatrolActive = Color3.fromRGB(48, 195, 110),
        CooldownActive = Color3.fromRGB(155, 95, 235),
        PanelBg = Color3.fromRGB(16, 18, 24),
        FloatBg = Color3.fromRGB(22, 24, 32),
        TopBarBg = Color3.fromRGB(26, 29, 38),
        CardBg = Color3.fromRGB(24, 27, 36),
        TabBarBg = Color3.fromRGB(22, 25, 34),
        TabInactiveBg = Color3.fromRGB(30, 34, 46),
        TabInactiveText = Color3.fromRGB(175, 185, 205),
        TextPrimary = Color3.fromRGB(248, 250, 255),
        TextSecondary = Color3.fromRGB(208, 218, 235),
        TextMuted = Color3.fromRGB(150, 162, 188),
        TextGold = Color3.fromRGB(255, 208, 90),
        TextCyan = Color3.fromRGB(130, 200, 255),
        BtnStart = Color3.fromRGB(44, 168, 96),
        BtnStop = Color3.fromRGB(205, 55, 75),
        BtnCooldown = Color3.fromRGB(130, 78, 205),
        BtnClose = Color3.fromRGB(200, 52, 72),
        BtnCloseArmed = Color3.fromRGB(235, 130, 40),
        BtnNoclipOn = Color3.fromRGB(46, 145, 95),
        BtnNoclipOff = Color3.fromRGB(120, 55, 65),
    }

    local TWEEN_FAST = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

    local UIState = {
        StatusText = "Hazır",
        ZoneText = "Taranıyor...",
        BoatText = "Taranıyor...",
        CounterSource = "Doğrulanan",
        ActiveTab = "Main",
        CloseArmedUntil = 0,
        CloseArmSeq = 0,
        MountToken = 0,
        UIConnections = {},
        ViewportConn = nil,
        BusyActions = {},
        ActiveTweens = setmetatable({}, { __mode = "k" }),
    }

    local UI_ELEMENT_KEYS = {
        "ScreenGui",
        "FloatingBtn",
        "FloatStroke",
        "FloatTitle",
        "FloatBadge",
        "MainFrame",
        "MainStroke",
        "MainScale",
        "TopBar",
        "MinBtn",
        "CloseBtn",
        "StatusBox",
        "CounterLabel",
        "StatusLabel",
        "ZoneLabel",
        "TabBar",
        "TabButtons",
        "TabPages",
        "ToggleBtn",
        "GoBoatBtn",
        "CooldownBtn",
        "LearnBtn",
        "GoToBoatOnlyBtn",
        "VerifyBoatBtn",
        "SaveBoatBtn",
        "MinusBtn",
        "PlusBtn",
        "SyncCountBtn",
        "ModeBtn",
        "NoclipBtn",
        "AddZoneBtn",
        "SaveElevatorBtn",
        "RebuildZonesBtn",
        "TelemetryLabel",
    }

    local function getConnectionsTable()
        if type(Connections) == "table" then
            return Connections
        end
        if type(State) == "table" and type(State.Connections) == "table" then
            return State.Connections
        end
        return nil
    end

    local function registerConnection(conn)
        if not conn then
            return nil
        end
        table.insert(UIState.UIConnections, conn)
        local sharedConns = getConnectionsTable()
        if sharedConns then
            table.insert(sharedConns, conn)
        end
        return conn
    end

    local function removeConnectionFromShared(conn)
        local sharedConns = getConnectionsTable()
        if not sharedConns then
            return
        end
        for i = #sharedConns, 1, -1 do
            if sharedConns[i] == conn then
                table.remove(sharedConns, i)
            end
        end
    end

    local function disconnectUIConnections()
        for i = #UIState.UIConnections, 1, -1 do
            local conn = UIState.UIConnections[i]
            UIState.UIConnections[i] = nil
            if conn then
                pcall(function()
                    conn:Disconnect()
                end)
                removeConnectionFromShared(conn)
            end
        end
        UIState.ViewportConn = nil
    end

    local function countDictKeys(tbl)
        if type(tbl) ~= "table" then
            return 0
        end
        local n = 0
        for _ in pairs(tbl) do
            n += 1
        end
        return n
    end

    local function cancelTrackedTween(instance)
        local prev = UIState.ActiveTweens[instance]
        if prev then
            UIState.ActiveTweens[instance] = nil
            pcall(function()
                prev:Cancel()
            end)
            pcall(function()
                prev:Destroy()
            end)
        end
    end

    local function cancelAllActiveTweens()
        for inst, tw in pairs(UIState.ActiveTweens) do
            UIState.ActiveTweens[inst] = nil
            if tw then
                pcall(function()
                    tw:Cancel()
                end)
                pcall(function()
                    tw:Destroy()
                end)
            end
        end
    end

    local function tweenProps(instance, props)
        if not instance or not instance.Parent then
            return
        end
        cancelTrackedTween(instance)
        if TweenService then
            local ok, tw = pcall(function()
                local created = TweenService:Create(instance, TWEEN_FAST, props)
                UIState.ActiveTweens[instance] = created
                created:Play()
                return created
            end)
            if ok and tw then
                return
            end
            UIState.ActiveTweens[instance] = nil
        end
        for prop, val in pairs(props) do
            pcall(function()
                instance[prop] = val
            end)
        end
    end

    local function cleanupContainerGuis(container, excludeGui)
        if not container then
            return
        end
        pcall(function()
            for _, child in ipairs(container:GetChildren()) do
                if child ~= excludeGui
                    and child:IsA("ScreenGui")
                    and string.match(child.Name, "^SGX_DetectiveV370_") then
                    pcall(function()
                        child:Destroy()
                    end)
                end
            end
        end)
    end

    local function cleanupOrphanedScreenGuis(excludeGui)
        if typeof(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and hui then
                cleanupContainerGuis(hui, excludeGui)
            end
        end

        local okCore, cg = pcall(function()
            return CoreGuiService or game:GetService("CoreGui")
        end)
        if okCore and cg then
            cleanupContainerGuis(cg, excludeGui)
        end

        local lp = Players and Players.LocalPlayer
        if lp then
            local pg = lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui")
            if pg then
                cleanupContainerGuis(pg, excludeGui)
            end
        end
    end

    local function mountGuiSafely(gui)
        if typeof(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and hui then
                local parentOk = pcall(function()
                    gui.Parent = hui
                end)
                if parentOk and gui.Parent then
                    return true
                end
            end
        end

        if typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then
            pcall(syn.protect_gui, gui)
        end

        local okCore = pcall(function()
            local cg = CoreGuiService or game:GetService("CoreGui")
            gui.Parent = cg
        end)
        if okCore and gui.Parent then
            return true
        end

        local okPlayerGui = pcall(function()
            local lp = Players.LocalPlayer
            if lp then
                gui.Parent = lp:WaitForChild("PlayerGui", 5)
            end
        end)
        return okPlayerGui and gui.Parent ~= nil
    end

    local function getGuiAreaSize()
        local sg = UI.ScreenGui
        if sg and sg.Parent and sg.AbsoluteSize.X > 0 and sg.AbsoluteSize.Y > 0 then
            return sg.AbsoluteSize
        end
        local cam = Workspace.CurrentCamera
        if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
            return cam.ViewportSize
        end
        return Vector2.new(800, 400)
    end

    local function clampObjectToScreen(guiObj, desiredX, desiredY, pad, overrideW, overrideH)
        if not guiObj or not guiObj.Parent then
            return
        end
        local margin = pad or 6
        local area = getGuiAreaSize()
        local w = (overrideW and overrideW > 0) and overrideW
            or ((guiObj.AbsoluteSize.X > 0) and guiObj.AbsoluteSize.X or guiObj.Size.X.Offset)
        local h = (overrideH and overrideH > 0) and overrideH
            or ((guiObj.AbsoluteSize.Y > 0) and guiObj.AbsoluteSize.Y or guiObj.Size.Y.Offset)
        local maxX = math.max(margin, area.X - w - margin)
        local maxY = math.max(margin, area.Y - h - margin)
        local cx = math.clamp(desiredX, margin, maxX)
        local cy = math.clamp(desiredY, margin, maxY)
        guiObj.Position = UDim2.fromOffset(math.floor(cx + 0.5), math.floor(cy + 0.5))
    end

    local function updateResponsiveLayout(recenter)
        local sg = UI.ScreenGui
        local mainFrame = UI.MainFrame
        local mainScale = UI.MainScale
        if not sg or not sg.Parent or not mainFrame or not mainFrame.Parent or not mainScale then
            return
        end

        local area = getGuiAreaSize()
        local scaleX = (area.X - 16) / PANEL_BASE_W
        local scaleY = (area.Y - 16) / PANEL_BASE_H
        mainScale.Scale = math.clamp(math.min(scaleX, scaleY, 1.0), 0.72, 1.0)

        local scaledW = PANEL_BASE_W * mainScale.Scale
        local scaledH = PANEL_BASE_H * mainScale.Scale
        local hasValidSgArea = (sg.AbsoluteSize.X > 0 and sg.AbsoluteSize.Y > 0)

        if recenter then
            local cx = math.max(8, (area.X - scaledW) * 0.5)
            local cy = math.max(8, (area.Y - scaledH) * 0.5)
            clampObjectToScreen(mainFrame, cx, cy, 6, scaledW, scaledH)
        elseif hasValidSgArea then
            local localPos = mainFrame.AbsolutePosition - sg.AbsolutePosition
            clampObjectToScreen(mainFrame, localPos.X, localPos.Y, 6, scaledW, scaledH)
        else
            local curPos = mainFrame.Position
            clampObjectToScreen(mainFrame, curPos.X.Offset, curPos.Y.Offset, 6, scaledW, scaledH)
        end

        local floatBtn = UI.FloatingBtn
        if floatBtn and floatBtn.Parent then
            if recenter then
                if hasValidSgArea then
                    clampObjectToScreen(floatBtn, 12, area.Y * 0.5 - 26, 6, 52, 52)
                else
                    floatBtn.Position = UDim2.new(0, 12, 0.5, -26)
                end
            elseif hasValidSgArea then
                local fLocal = floatBtn.AbsolutePosition - sg.AbsolutePosition
                clampObjectToScreen(floatBtn, fLocal.X, fLocal.Y, 6, 52, 52)
            end
        end
    end

    local function attachDragBehavior(handle, targetObj, dragThreshold, onTap)
        local active = false
        local moved = false
        local activeInput = nil
        local startInputPos = Vector2.zero
        local startLocalPos = Vector2.zero

        local function resetDragState()
            active = false
            moved = false
            activeInput = nil
        end

        registerConnection(handle.InputBegan:Connect(function(input)
            if active or not targetObj or not targetObj.Parent or not targetObj.Visible
                or not UI.ScreenGui or not UI.ScreenGui.Parent then
                return
            end
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                active = true
                moved = false
                activeInput = input
                startInputPos = Vector2.new(input.Position.X, input.Position.Y)
                local abs = targetObj.AbsolutePosition - UI.ScreenGui.AbsolutePosition
                startLocalPos = Vector2.new(abs.X, abs.Y)
            end
        end))

        registerConnection(UserInputService.InputChanged:Connect(function(input)
            if not active or not activeInput then
                return
            end
            if not targetObj or not targetObj.Parent or not targetObj.Visible then
                resetDragState()
                return
            end

            local isSameTouch = (input == activeInput)
            local isMouseMove = (activeInput.UserInputType == Enum.UserInputType.MouseButton1
                and input.UserInputType == Enum.UserInputType.MouseMovement)
            if not (isSameTouch or isMouseMove) then
                return
            end

            local curPos = Vector2.new(input.Position.X, input.Position.Y)
            local delta = curPos - startInputPos
            if not moved and delta.Magnitude >= (dragThreshold or 8) then
                moved = true
            end
            if moved then
                clampObjectToScreen(targetObj, startLocalPos.X + delta.X, startLocalPos.Y + delta.Y, 6)
            end
        end))

        registerConnection(UserInputService.InputEnded:Connect(function(input)
            if not active or input ~= activeInput then
                return
            end
            local wasMoved = moved
            resetDragState()
            if not wasMoved
                and input.UserInputState ~= Enum.UserInputState.Cancel
                and typeof(onTap) == "function" then
                pcall(onTap)
            end
        end))

        registerConnection(UserInputService.WindowFocusReleased:Connect(function()
            if active then
                resetDragState()
            end
        end))
    end

    local function updateModeButtonVisual(mode)
        if not (UI.ModeBtn and UI.ModeBtn.Parent) then
            return
        end
        local currentMode = mode or (Config and Config.MovementMode) or "Tween"
        UI.ModeBtn.Text = (currentMode == "Teleport") and "Mod: Teleport" or "Mod: Tween (Akıcı)"
    end

    local function updateNoclipButtonVisual(enabled)
        if not (UI.NoclipBtn and UI.NoclipBtn.Parent) then
            return
        end
        local isOn
        if enabled ~= nil then
            isOn = (enabled == true)
        else
            isOn = (Config and Config.NoclipOnMove == true)
        end
        UI.NoclipBtn.Text = isOn and "Noclip: AÇIK" or "Noclip: KAPALI"
        tweenProps(UI.NoclipBtn, {
            BackgroundColor3 = isOn and COLORS.BtnNoclipOn or COLORS.BtnNoclipOff,
        })
    end

    local function isActionCurrent(mountToken, sessionToken)
        if UIState.MountToken ~= mountToken then
            return false
        end
        if State and State.SessionToken ~= sessionToken then
            return false
        end
        return true
    end

    local function runGuardedAction(actionKey, fn)
        if UIState.BusyActions[actionKey] then
            return false
        end
        local actionToken = {}
        UIState.BusyActions[actionKey] = actionToken
        local mountToken = UIState.MountToken
        local sessionToken = (State and State.SessionToken) or CURRENT_SESSION_TOKEN

        task.spawn(function()
            local ok, err = pcall(fn, mountToken, sessionToken)
            if UIState.BusyActions[actionKey] == actionToken then
                UIState.BusyActions[actionKey] = nil
            end
            if not ok then
                warn("[" .. tostring(actionKey) .. "] Beklenmeyen hata:", err)
                if isActionCurrent(mountToken, sessionToken) then
                    UI.UpdateStatus("İşlem hatası: " .. tostring(err))
                end
            end
        end)
        return true
    end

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

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, props.Radius or 9)
        corner.Parent = btn
        return btn
    end

    -- ==========================================
    -- KAMUSAL UI GÜNCELLEME METOTLARI
    -- ==========================================
    function UI.UpdateStatus(text)
        if text ~= nil then
            UIState.StatusText = tostring(text)
        end
        if UI.StatusLabel and UI.StatusLabel.Parent then
            UI.StatusLabel.Text = "Durum: " .. UIState.StatusText
        end
    end

    function UI.UpdateZone(text)
        if text ~= nil then
            local clean = tostring(text)
            local stripped = string.match(clean, "^(.-)%s*|%s*Tekne:")
            UIState.ZoneText = stripped or clean
        end
        if UI.ZoneLabel and UI.ZoneLabel.Parent then
            UI.ZoneLabel.Text = "Bölge: " .. UIState.ZoneText .. " | Tekne: " .. UIState.BoatText
        end
    end

    function UI.UpdateBoat(text)
        if text ~= nil then
            UIState.BoatText = tostring(text)
        end
        if UI.ZoneLabel and UI.ZoneLabel.Parent then
            UI.ZoneLabel.Text = "Bölge: " .. UIState.ZoneText .. " | Tekne: " .. UIState.BoatText
        end
    end

    function UI.UpdateCounter(count, sourceTag)
        local rawCount = (count ~= nil) and count or (State and State.CurrentCollected) or 0
        local val = math.max(0, math.floor(tonumber(rawCount) or 0))
        if sourceTag ~= nil then
            UIState.CounterSource = tostring(sourceTag)
        end
        local target = tonumber(Config and Config.TargetEvidenceCount) or 8

        if UI.CounterLabel and UI.CounterLabel.Parent then
            UI.CounterLabel.Text = string.format(
                "Kanıt: %d / %d (%s)",
                val, target, UIState.CounterSource
            )
        end
        if UI.FloatBadge and UI.FloatBadge.Parent then
            UI.FloatBadge.Text = string.format("%d/%d", val, target)
        end
    end

    function UI.UpdateAITelemetry()
        if not (UI.TelemetryLabel and UI.TelemetryLabel.Parent) then
            return
        end

        local profileName = "Auto"
        local getProfileFn = (Core and Core.AI and typeof(Core.AI.GetActiveProfile) == "function" and Core.AI.GetActiveProfile)
            or (State and State.AI and State.AI.Engine and typeof(State.AI.Engine.GetActiveProfile) == "function" and State.AI.Engine.GetActiveProfile)
            or nil
        if getProfileFn then
            local ok, _, activeName = pcall(getProfileFn)
            if ok and activeName then
                profileName = tostring(activeName)
            end
        end

        local sigCount = countDictKeys(State and State.LearnedEvidenceNames)
            + countDictKeys(State and State.LearnedMeshIds)
            + countDictKeys(State and State.LearnedPromptTexts)
        local zoneCount = #(State and State.PatrolZones or {})
        local cdStages = countDictKeys(State and State.CooldownMemory and State.CooldownMemory.LearnedStages)
        local fpCount = math.max(0, math.floor(tonumber(State and State.AI and State.AI.FalsePositiveCount) or 0))

        local text = string.format(
            "AI: %s | %d İmza | %d Oda | Asansör: %d",
            profileName, sigCount, zoneCount, cdStages
        )
        if fpCount > 0 then
            text = text .. " | FP:" .. tostring(fpCount)
        end
        UI.TelemetryLabel.Text = text
    end

    function UI.UpdateFloatingIndicator()
        if not (UI.FloatingBtn and UI.FloatingBtn.Parent) then
            return
        end

        local accent = COLORS.Accent
        if State and State.CooldownRefreshing then
            accent = COLORS.CooldownActive
        elseif (type(genv) == "table" and genv.AutoDetective) or (State and State.LoopRunning) then
            accent = COLORS.PatrolActive
        end

        if UI.FloatTitle and UI.FloatTitle.Parent then
            tweenProps(UI.FloatTitle, { TextColor3 = accent })
        end
        if UI.FloatStroke and UI.FloatStroke.Parent then
            tweenProps(UI.FloatStroke, { Color = accent })
        end
    end

    function UI.SetPatrolRunning(running, skipFloatUpdate)
        local isRunning = (running == true)
        if UI.ToggleBtn and UI.ToggleBtn.Parent then
            UI.ToggleBtn.Text = isRunning and "DEVRİYEYİ DURDUR" or "DEVRİYE VE TOPLAMAYI BAŞLAT"
            tweenProps(UI.ToggleBtn, {
                BackgroundColor3 = isRunning and COLORS.BtnStop or COLORS.BtnStart,
            })
        end
        if not skipFloatUpdate then
            UI.UpdateFloatingIndicator()
        end
    end

    function UI.SetCooldownRunning(running, skipFloatUpdate)
        local isRunning = (running == true)
        if UI.CooldownBtn and UI.CooldownBtn.Parent then
            UI.CooldownBtn.Text = isRunning and "Cooldown Durdur" or "Cooldown Tazele (AI)"
            tweenProps(UI.CooldownBtn, {
                BackgroundColor3 = isRunning and COLORS.BtnStop or COLORS.BtnCooldown,
            })
        end
        if not skipFloatUpdate then
            UI.UpdateFloatingIndicator()
        end
    end

    function UI.RefreshAll()
        UI.UpdateStatus(UIState.StatusText)
        UI.UpdateCounter(State and State.CurrentCollected or 0, nil)
        UI.UpdateZone(nil)
        UI.UpdateAITelemetry()
        updateModeButtonVisual(Config and Config.MovementMode)
        updateNoclipButtonVisual(Config and Config.NoclipOnMove)
        UI.SetPatrolRunning((type(genv) == "table" and genv.AutoDetective == true) or (State and State.LoopRunning == true), true)
        UI.SetCooldownRunning(State and State.CooldownRefreshing == true, true)
        UI.UpdateFloatingIndicator()
    end

    function UI.Destroy()
        UIState.MountToken += 1
        UIState.CloseArmedUntil = 0
        UIState.CloseArmSeq += 1
        table.clear(UIState.BusyActions)
        disconnectUIConnections()
        cancelAllActiveTweens()

        local currentGui = UI.ScreenGui
        if currentGui then
            pcall(function()
                currentGui:Destroy()
            end)
        end

        if type(genv) == "table" and genv.SGX_ActiveScreenGui then
            if genv.SGX_ActiveScreenGui == currentGui or not genv.SGX_ActiveScreenGui.Parent then
                genv.SGX_ActiveScreenGui = nil
            end
        end

        cleanupOrphanedScreenGuis(nil)

        for _, key in ipairs(UI_ELEMENT_KEYS) do
            UI[key] = nil
        end
    end

    function UI.Mount()
        -- Önceki oturum veya çifte mount kalıntılarını temizle
        UI.Destroy()
        if type(genv) == "table" and genv.SGX_ActiveScreenGui then
            pcall(function()
                genv.SGX_ActiveScreenGui:Destroy()
            end)
            genv.SGX_ActiveScreenGui = nil
        end
        cleanupOrphanedScreenGuis(nil)

        UIState.MountToken += 1
        local activeMountToken = UIState.MountToken
        local activeSessionToken = (State and State.SessionToken) or CURRENT_SESSION_TOKEN

        local screenGui = Instance.new("ScreenGui")
        screenGui.Name = "SGX_DetectiveV370_" .. tostring(math.random(1000, 9999))
        screenGui.ResetOnSpawn = false
        screenGui.IgnoreGuiInset = false
        screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        screenGui.DisplayOrder = 100

        UI.ScreenGui = screenGui
        if type(State) == "table" then
            State.UI = UI
        end
        if type(genv) == "table" then
            genv.SGX_ActiveScreenGui = screenGui
        end

        local mounted = mountGuiSafely(screenGui)
        if not mounted
            or UIState.MountToken ~= activeMountToken
            or (State and State.SessionToken ~= activeSessionToken) then
            pcall(function()
                screenGui:Destroy()
            end)
            if UI.ScreenGui == screenGui then
                UI.ScreenGui = nil
            end
            if type(genv) == "table" and genv.SGX_ActiveScreenGui == screenGui then
                genv.SGX_ActiveScreenGui = nil
            end
            return nil
        end

        -- ==========================================
        -- YÜZEN AÇ/KAPA BUTONU (52x52, MOBİL BAŞPARMAK DOSTU)
        -- ==========================================
        local FloatingBtn = Instance.new("TextButton")
        FloatingBtn.Name = "SGX_FloatBtn"
        FloatingBtn.Size = UDim2.fromOffset(52, 52)
        FloatingBtn.Position = UDim2.new(0, 12, 0.5, -26)
        FloatingBtn.BackgroundColor3 = COLORS.FloatBg
        FloatingBtn.Text = ""
        FloatingBtn.AutoButtonColor = false
        FloatingBtn.Active = true
        FloatingBtn.ZIndex = 20
        FloatingBtn.Parent = screenGui

        local floatCorner = Instance.new("UICorner")
        floatCorner.CornerRadius = UDim.new(1, 0)
        floatCorner.Parent = FloatingBtn

        local FloatStroke = Instance.new("UIStroke")
        FloatStroke.Color = COLORS.Accent
        FloatStroke.Thickness = 2
        FloatStroke.Parent = FloatingBtn

        local FloatTitle = Instance.new("TextLabel")
        FloatTitle.Size = UDim2.new(1, 0, 0, 20)
        FloatTitle.Position = UDim2.new(0, 0, 0, 8)
        FloatTitle.BackgroundTransparency = 1
        FloatTitle.Text = "SGX"
        FloatTitle.TextColor3 = COLORS.Accent
        FloatTitle.Font = Enum.Font.GothamBold
        FloatTitle.TextSize = 13
        FloatTitle.ZIndex = 21
        FloatTitle.Parent = FloatingBtn

        local FloatBadge = Instance.new("TextLabel")
        FloatBadge.Size = UDim2.new(1, -6, 0, 14)
        FloatBadge.Position = UDim2.new(0, 3, 0, 29)
        FloatBadge.BackgroundTransparency = 1
        FloatBadge.Text = string.format(
            "%d/%d",
            (State and State.CurrentCollected) or 0,
            tonumber(Config and Config.TargetEvidenceCount) or 8
        )
        FloatBadge.TextColor3 = Color3.fromRGB(255, 208, 95)
        FloatBadge.Font = Enum.Font.GothamBold
        FloatBadge.TextSize = 10
        FloatBadge.ZIndex = 21
        FloatBadge.Parent = FloatingBtn

        UI.FloatingBtn = FloatingBtn
        UI.FloatStroke = FloatStroke
        UI.FloatTitle = FloatTitle
        UI.FloatBadge = FloatBadge

        -- ==========================================
        -- ANA KOMPAKT PANEL (312x314 + RESPONSIVE UIScale)
        -- ==========================================
        local MainFrame = Instance.new("Frame")
        MainFrame.Name = "SGX_MainFrame"
        MainFrame.Size = UDim2.fromOffset(PANEL_BASE_W, PANEL_BASE_H)
        MainFrame.Position = UDim2.new(0.5, -math.floor(PANEL_BASE_W * 0.5), 0.5, -math.floor(PANEL_BASE_H * 0.5))
        MainFrame.BackgroundColor3 = COLORS.PanelBg
        MainFrame.BorderSizePixel = 0
        MainFrame.Active = true
        MainFrame.Visible = true
        MainFrame.Parent = screenGui

        local mainCorner = Instance.new("UICorner")
        mainCorner.CornerRadius = UDim.new(0, 12)
        mainCorner.Parent = MainFrame

        local MainStroke = Instance.new("UIStroke")
        MainStroke.Color = COLORS.Accent
        MainStroke.Thickness = 1.6
        MainStroke.Parent = MainFrame

        local MainScale = Instance.new("UIScale")
        MainScale.Scale = 1
        MainScale.Parent = MainFrame

        UI.MainFrame = MainFrame
        UI.MainStroke = MainStroke
        UI.MainScale = MainScale

        attachDragBehavior(FloatingBtn, FloatingBtn, 10, function()
            if not (UI.MainFrame and UI.MainFrame.Parent) then
                return
            end
            UI.MainFrame.Visible = not UI.MainFrame.Visible
            if UI.MainFrame.Visible then
                updateResponsiveLayout(false)
            end
        end)

        -- ==========================================
        -- ÜST BAŞLIK ÇUBUĞU (SÜRÜKLENEBİLİR, 38px)
        -- ==========================================
        local TopBar = Instance.new("Frame")
        TopBar.Size = UDim2.new(1, 0, 0, 38)
        TopBar.BackgroundColor3 = COLORS.TopBarBg
        TopBar.BorderSizePixel = 0
        TopBar.Active = true
        TopBar.Parent = MainFrame
        UI.TopBar = TopBar

        local topCorner = Instance.new("UICorner")
        topCorner.CornerRadius = UDim.new(0, 12)
        topCorner.Parent = TopBar

        local TopBarMask = Instance.new("Frame")
        TopBarMask.Size = UDim2.new(1, 0, 0, 10)
        TopBarMask.Position = UDim2.new(0, 0, 1, -10)
        TopBarMask.BackgroundColor3 = COLORS.TopBarBg
        TopBarMask.BorderSizePixel = 0
        TopBarMask.Parent = TopBar

        local TopBarDragArea = Instance.new("Frame")
        TopBarDragArea.Name = "TopBarDragArea"
        TopBarDragArea.Size = UDim2.new(1, -78, 1, 0)
        TopBarDragArea.Position = UDim2.new(0, 0, 0, 0)
        TopBarDragArea.BackgroundTransparency = 1
        TopBarDragArea.Active = true
        TopBarDragArea.Parent = TopBar

        local TitleLabel = Instance.new("TextLabel")
        TitleLabel.Size = UDim2.new(1, -14, 1, 0)
        TitleLabel.Position = UDim2.new(0, 12, 0, 0)
        TitleLabel.BackgroundTransparency = 1
        TitleLabel.Text = "SGX Dedektif V3.7"
        TitleLabel.TextColor3 = COLORS.TextPrimary
        TitleLabel.Font = Enum.Font.GothamBold
        TitleLabel.TextSize = 13
        TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
        TitleLabel.TextTruncate = Enum.TextTruncate.AtEnd
        TitleLabel.Parent = TopBarDragArea

        local MinBtn = Instance.new("TextButton")
        MinBtn.Size = UDim2.fromOffset(30, 28)
        MinBtn.Position = UDim2.new(1, -72, 0, 5)
        MinBtn.BackgroundColor3 = Color3.fromRGB(54, 108, 192)
        MinBtn.Text = "—"
        MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        MinBtn.Font = Enum.Font.GothamBold
        MinBtn.TextSize = 14
        MinBtn.Parent = TopBar
        local minCorner = Instance.new("UICorner")
        minCorner.CornerRadius = UDim.new(0, 7)
        minCorner.Parent = MinBtn
        UI.MinBtn = MinBtn

        local CloseBtn = Instance.new("TextButton")
        CloseBtn.Size = UDim2.fromOffset(30, 28)
        CloseBtn.Position = UDim2.new(1, -36, 0, 5)
        CloseBtn.BackgroundColor3 = COLORS.BtnClose
        CloseBtn.Text = "X"
        CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        CloseBtn.Font = Enum.Font.GothamBold
        CloseBtn.TextSize = 13
        CloseBtn.Parent = TopBar
        local closeCorner = Instance.new("UICorner")
        closeCorner.CornerRadius = UDim.new(0, 7)
        closeCorner.Parent = CloseBtn
        UI.CloseBtn = CloseBtn

        attachDragBehavior(TopBarDragArea, MainFrame, 7, nil)

        -- ==========================================
        -- SABİT DURUM VE SAYAÇ ÖZET KARTI
        -- ==========================================
        local StatusBox = Instance.new("Frame")
        StatusBox.Size = UDim2.new(1, -20, 0, 62)
        StatusBox.Position = UDim2.new(0, 10, 0, 44)
        StatusBox.BackgroundColor3 = COLORS.CardBg
        StatusBox.BorderSizePixel = 0
        StatusBox.Parent = MainFrame
        UI.StatusBox = StatusBox

        local statusCorner = Instance.new("UICorner")
        statusCorner.CornerRadius = UDim.new(0, 9)
        statusCorner.Parent = StatusBox

        local CounterLabel = Instance.new("TextLabel")
        CounterLabel.Size = UDim2.new(1, -14, 0, 20)
        CounterLabel.Position = UDim2.new(0, 8, 0, 4)
        CounterLabel.BackgroundTransparency = 1
        CounterLabel.Text = string.format(
            "Kanıt: %d / %d (%s)",
            (State and State.CurrentCollected) or 0,
            tonumber(Config and Config.TargetEvidenceCount) or 8,
            UIState.CounterSource
        )
        CounterLabel.TextColor3 = COLORS.TextGold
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
        StatusLabel.Text = "Durum: " .. UIState.StatusText
        StatusLabel.TextColor3 = COLORS.TextSecondary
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
        ZoneLabel.Text = "Bölge: " .. UIState.ZoneText .. " | Tekne: " .. UIState.BoatText
        ZoneLabel.TextColor3 = COLORS.TextCyan
        ZoneLabel.Font = Enum.Font.Gotham
        ZoneLabel.TextSize = 10
        ZoneLabel.TextXAlignment = Enum.TextXAlignment.Left
        ZoneLabel.TextTruncate = Enum.TextTruncate.AtEnd
        ZoneLabel.Parent = StatusBox
        UI.ZoneLabel = ZoneLabel

        -- ==========================================
        -- 3 DOKUNMATİK SEKME ÇUBUĞU (Ana / Tekne / Ayarlar)
        -- ==========================================
        local TabBar = Instance.new("Frame")
        TabBar.Size = UDim2.new(1, -20, 0, 32)
        TabBar.Position = UDim2.new(0, 10, 0, 112)
        TabBar.BackgroundColor3 = COLORS.TabBarBg
        TabBar.BorderSizePixel = 0
        TabBar.Parent = MainFrame
        UI.TabBar = TabBar

        local tabBarCorner = Instance.new("UICorner")
        tabBarCorner.CornerRadius = UDim.new(0, 9)
        tabBarCorner.Parent = TabBar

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
            btn.BackgroundColor3 = COLORS.TabInactiveBg
            btn.Text = label
            btn.TextColor3 = COLORS.TabInactiveText
            btn.Font = Enum.Font.GothamBold
            btn.TextSize = 11
            btn.AutoButtonColor = false
            btn.Parent = TabBar

            local btnCorner = Instance.new("UICorner")
            btnCorner.CornerRadius = UDim.new(0, 7)
            btnCorner.Parent = btn

            local page = Instance.new("ScrollingFrame")
            page.Name = "Page_" .. key
            page.Size = UDim2.new(1, 0, 1, 0)
            page.CanvasSize = UDim2.new(0, 0, 0, 0)
            page.AutomaticCanvasSize = Enum.AutomaticSize.Y
            page.ScrollingDirection = Enum.ScrollingDirection.Y
            page.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
            page.ScrollBarThickness = 3
            page.ScrollBarImageColor3 = Color3.fromRGB(95, 105, 130)
            page.BackgroundTransparency = 1
            page.BorderSizePixel = 0
            page.Visible = false
            page.Parent = ContentHost

            local pagePad = Instance.new("UIPadding")
            pagePad.PaddingRight = UDim.new(0, 4)
            pagePad.Parent = page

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
                if btn and btn.Parent then
                    tweenProps(btn, {
                        BackgroundColor3 = isSel and COLORS.Accent or COLORS.TabInactiveBg,
                        TextColor3 = isSel and Color3.fromRGB(255, 255, 255) or COLORS.TabInactiveText,
                    })
                end
            end
        end

        local tabBtnMain, pageMain = createTabPage("Main", "Ana")
        local tabBtnBoat, pageBoat = createTabPage("Boat", "Tekne")
        local tabBtnSettings, pageSettings = createTabPage("Settings", "Ayarlar")
        UI.TabButtons = TabButtons
        UI.TabPages = TabPages

        registerConnection(tabBtnMain.MouseButton1Click:Connect(function()
            selectTab("Main")
        end))
        registerConnection(tabBtnBoat.MouseButton1Click:Connect(function()
            selectTab("Boat")
        end))
        registerConnection(tabBtnSettings.MouseButton1Click:Connect(function()
            selectTab("Settings")
        end))

        -- ==========================================
        -- SEKME 1: ANA
        -- ==========================================
        UI.ToggleBtn = makeBtn({
            Parent = pageMain,
            LayoutOrder = 1,
            Size = UDim2.new(1, 0, 0, 44),
            Color = COLORS.BtnStart,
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
            Color = COLORS.BtnCooldown,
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
        -- SEKME 2: TEKNE & SAYAÇ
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
        local setRow1 = makeRow(pageSettings, 36, 1)
        UI.ModeBtn = makeBtn({
            Parent = setRow1,
            Size = UDim2.new(0.58, -4, 1, 0),
            Position = UDim2.new(0, 0, 0, 0),
            Color = Color3.fromRGB(44, 49, 63),
            Text = ((Config and Config.MovementMode) == "Teleport") and "Mod: Teleport" or "Mod: Tween (Akıcı)",
            TextColor3 = Color3.fromRGB(230, 235, 245),
            Font = Enum.Font.GothamMedium,
            TextSize = 11,
        })

        UI.NoclipBtn = makeBtn({
            Parent = setRow1,
            Size = UDim2.new(0.42, -4, 1, 0),
            Position = UDim2.new(0.58, 4, 0, 0),
            Color = (Config and Config.NoclipOnMove) and COLORS.BtnNoclipOn or COLORS.BtnNoclipOff,
            Text = (Config and Config.NoclipOnMove) and "Noclip: AÇIK" or "Noclip: KAPALI",
            TextSize = 11,
        })

        local setRow2 = makeRow(pageSettings, 36, 2)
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
        TelemetryLabel.BackgroundColor3 = COLORS.CardBg
        TelemetryLabel.Text = "AI: Auto | 0 İmza | 0 Oda | Asansör: 0"
        TelemetryLabel.TextColor3 = COLORS.TextMuted
        TelemetryLabel.Font = Enum.Font.Gotham
        TelemetryLabel.TextSize = 10
        TelemetryLabel.TextTruncate = Enum.TextTruncate.AtEnd
        TelemetryLabel.Parent = pageSettings

        local teleCorner = Instance.new("UICorner")
        teleCorner.CornerRadius = UDim.new(0, 7)
        teleCorner.Parent = TelemetryLabel
        UI.TelemetryLabel = TelemetryLabel

        -- ==========================================
        -- BUTON OLAY BAĞLANTILARI (SAF Core.* ÇAĞRILARI)
        -- ==========================================
        registerConnection(MinBtn.MouseButton1Click:Connect(function()
            if UI.MainFrame and UI.MainFrame.Parent then
                UI.MainFrame.Visible = false
            end
        end))

        -- Mobilde yanlışlıkla kapatmayı önleyen 2 dokunuşlu X onayı (2.5sn pencere)
        registerConnection(CloseBtn.MouseButton1Click:Connect(function()
            local now = os.clock()
            if now <= UIState.CloseArmedUntil then
                UIState.CloseArmedUntil = 0
                UIState.CloseArmSeq += 1
                if Core and typeof(Core.Cleanup) == "function" then
                    pcall(Core.Cleanup)
                elseif type(genv) == "table" and typeof(genv.DetectiveCleanup) == "function" then
                    pcall(genv.DetectiveCleanup)
                else
                    pcall(UI.Destroy)
                end
                return
            end

            UIState.CloseArmSeq += 1
            local seq = UIState.CloseArmSeq
            UIState.CloseArmedUntil = now + CLOSE_ARM_WINDOW
            CloseBtn.Text = "?"
            tweenProps(CloseBtn, { BackgroundColor3 = COLORS.BtnCloseArmed })
            UI.UpdateStatus("Kapatmak için X (?) butonuna tekrar dokunun.")

            task.delay(CLOSE_ARM_WINDOW, function()
                if UIState.MountToken ~= activeMountToken then
                    return
                end
                if State and State.SessionToken ~= activeSessionToken then
                    return
                end
                if UIState.CloseArmSeq == seq then
                    UIState.CloseArmedUntil = 0
                    if UI.CloseBtn and UI.CloseBtn.Parent then
                        UI.CloseBtn.Text = "X"
                        tweenProps(UI.CloseBtn, { BackgroundColor3 = COLORS.BtnClose })
                    end
                end
            end)
        end))

        -- PC Kısayolu: RightControl ile paneli gizle/göster (arka plan görevleri etkilenmez)
        registerConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
            if not gameProcessed and input.KeyCode == Enum.KeyCode.RightControl then
                if UI.MainFrame and UI.MainFrame.Parent then
                    UI.MainFrame.Visible = not UI.MainFrame.Visible
                    if UI.MainFrame.Visible then
                        updateResponsiveLayout(false)
                    end
                end
            end
        end))

        -- Sekme 1: Ana
        registerConnection(UI.ToggleBtn.MouseButton1Click:Connect(function()
            if Core and Core.Patrol and typeof(Core.Patrol.Toggle) == "function" then
                local ok, err = pcall(Core.Patrol.Toggle)
                if not ok then
                    warn("[ToggleBtn] Hata:", err)
                    UI.UpdateStatus("Devriye hatası: " .. tostring(err))
                end
            else
                UI.UpdateStatus("PatrolEngine hazır değil!")
            end
        end))

        registerConnection(UI.GoBoatBtn.MouseButton1Click:Connect(function()
            runGuardedAction("GoBoat", function(mountToken, sessionToken)
                if Core and Core.Boat and typeof(Core.Boat.DepositAtBoat) == "function" then
                    local ok, err = pcall(Core.Boat.DepositAtBoat, false)
                    if not ok then
                        warn("[GoBoatBtn] Hata:", err)
                        if isActionCurrent(mountToken, sessionToken) then
                            UI.UpdateStatus("Teslimat hatası: " .. tostring(err))
                        end
                    end
                elseif isActionCurrent(mountToken, sessionToken) then
                    UI.UpdateStatus("Tekne motoru hazır değil.")
                end
            end)
        end))

        registerConnection(UI.CooldownBtn.MouseButton1Click:Connect(function()
            if not (Core and Core.Cooldown and typeof(Core.Cooldown.Start) == "function") then
                UI.UpdateStatus("CooldownEngine hazır değil.")
                return
            end
            local ok, err = pcall(Core.Cooldown.Start)
            if not ok then
                warn("[CooldownBtn] Hata:", err)
                if typeof(Core.Cooldown.Stop) == "function" then
                    pcall(Core.Cooldown.Stop, "Buton hatası: " .. tostring(err))
                else
                    UI.UpdateStatus("Cooldown hatası: " .. tostring(err))
                end
            end
        end))

        registerConnection(UI.LearnBtn.MouseButton1Click:Connect(function()
            runGuardedAction("LearnNearby", function(mountToken, sessionToken)
                if not (Core and typeof(Core.LearnNearbyEvidences) == "function") then
                    if isActionCurrent(mountToken, sessionToken) then
                        UI.UpdateStatus("Öğrenme motoru hazır değil.")
                    end
                    return
                end
                local ok, err = pcall(Core.LearnNearbyEvidences)
                if not isActionCurrent(mountToken, sessionToken) then
                    return
                end
                if not ok then
                    warn("[LearnBtn] Hata:", err)
                    UI.UpdateStatus("Öğrenme hatası: " .. tostring(err))
                else
                    UI.UpdateAITelemetry()
                end
            end)
        end))

        -- Sekme 2: Tekne & Sayaç
        registerConnection(UI.GoToBoatOnlyBtn.MouseButton1Click:Connect(function()
            runGuardedAction("GoToBoatOnly", function(mountToken, sessionToken)
                if not (Core and Core.Boat and typeof(Core.Boat.GoToBoat) == "function") then
                    if isActionCurrent(mountToken, sessionToken) then
                        UI.UpdateStatus("Tekne motoru hazır değil.")
                    end
                    return
                end
                local ok, arrived = pcall(Core.Boat.GoToBoat, nil)
                if not isActionCurrent(mountToken, sessionToken) then
                    return
                end
                if not ok then
                    warn("[GoToBoatOnlyBtn] Hata:", arrived)
                    UI.UpdateStatus("Tekneye gitme hatası: " .. tostring(arrived))
                elseif arrived then
                    UI.UpdateStatus("Tekneye ulaşıldı.")
                else
                    UI.UpdateStatus("Tekneye gidilemedi.")
                end
            end)
        end))

        registerConnection(UI.VerifyBoatBtn.MouseButton1Click:Connect(function()
            runGuardedAction("VerifyBoat", function(mountToken, sessionToken)
                if not (Core and Core.Boat and typeof(Core.Boat.VerifyBoat) == "function") then
                    if isActionCurrent(mountToken, sessionToken) then
                        UI.UpdateStatus("Tekne motoru hazır değil.")
                    end
                    return
                end
                UI.UpdateStatus("Tekne doğrulanıyor...")
                local ok, valid, info = pcall(Core.Boat.VerifyBoat, true)
                if not isActionCurrent(mountToken, sessionToken) then
                    return
                end
                if not ok then
                    warn("[VerifyBoatBtn] Hata:", valid)
                    UI.UpdateStatus("Tekne doğrulama hatası: " .. tostring(valid))
                elseif valid and type(info) == "table" then
                    local interactTag = info.HasInteract and "Teslimat noktası aktif" or "Konum hazır"
                    local distTag = (info.Distance and info.Distance >= 0) and (tostring(info.Distance) .. "m") or "?"
                    UI.UpdateStatus(string.format("Tekne doğrulandı (%s, %s)", distTag, interactTag))
                elseif valid then
                    UI.UpdateStatus("Tekne doğrulandı.")
                else
                    UI.UpdateStatus("Tekne doğrulanamadı! Tekneye binin veya konum kaydedin.")
                end
            end)
        end))

        registerConnection(UI.SaveBoatBtn.MouseButton1Click:Connect(function()
            if Core and Core.Boat and typeof(Core.Boat.SealManualPoint) == "function" then
                local ok, err = pcall(Core.Boat.SealManualPoint)
                if not ok then
                    warn("[SaveBoatBtn] Hata:", err)
                    UI.UpdateStatus("Konum kaydetme hatası: " .. tostring(err))
                end
            else
                UI.UpdateStatus("Tekne motoru hazır değil.")
            end
        end))

        registerConnection(UI.MinusBtn.MouseButton1Click:Connect(function()
            if Core and typeof(Core.AdjustManualCounter) == "function" then
                local ok, err = pcall(Core.AdjustManualCounter, -1)
                if not ok then
                    warn("[MinusBtn] Hata:", err)
                    UI.UpdateStatus("Sayaç hatası: " .. tostring(err))
                end
            else
                UI.UpdateStatus("Sayaç motoru hazır değil.")
            end
        end))

        registerConnection(UI.PlusBtn.MouseButton1Click:Connect(function()
            if Core and typeof(Core.AdjustManualCounter) == "function" then
                local ok, err = pcall(Core.AdjustManualCounter, 1)
                if not ok then
                    warn("[PlusBtn] Hata:", err)
                    UI.UpdateStatus("Sayaç hatası: " .. tostring(err))
                end
            else
                UI.UpdateStatus("Sayaç motoru hazır değil.")
            end
        end))

        registerConnection(UI.SyncCountBtn.MouseButton1Click:Connect(function()
            if Core and typeof(Core.SyncCounterFromUI) == "function" then
                local ok, err = pcall(Core.SyncCounterFromUI)
                if not ok then
                    warn("[SyncCountBtn] Hata:", err)
                    UI.UpdateStatus("Sayaç eşitleme hatası.")
                end
            else
                UI.UpdateStatus("Sayaç motoru hazır değil.")
            end
        end))

        -- Sekme 3: Ayarlar, Bölge & AI Telemetri
        registerConnection(UI.ModeBtn.MouseButton1Click:Connect(function()
            if not (Core and typeof(Core.SetMovementMode) == "function") then
                UI.UpdateStatus("Hareket modu işlevi hazır değil.")
                return
            end
            local nextMode = ((Config and Config.MovementMode) == "Tween") and "Teleport" or "Tween"
            local ok, applied = pcall(Core.SetMovementMode, nextMode)
            if not ok then
                warn("[ModeBtn] Hata:", applied)
                UI.UpdateStatus("Mod değiştirme hatası: " .. tostring(applied))
            else
                updateModeButtonVisual(applied or (Config and Config.MovementMode) or nextMode)
            end
        end))

        registerConnection(UI.NoclipBtn.MouseButton1Click:Connect(function()
            if not (Core and typeof(Core.SetNoclip) == "function") then
                UI.UpdateStatus("Noclip işlevi hazır değil.")
                return
            end
            local nextNoclip = not (Config and Config.NoclipOnMove)
            local ok, applied = pcall(Core.SetNoclip, nextNoclip)
            if not ok then
                warn("[NoclipBtn] Hata:", applied)
                UI.UpdateStatus("Noclip değiştirme hatası: " .. tostring(applied))
            else
                local resolved
                if applied ~= nil then
                    resolved = (applied == true)
                else
                    resolved = (Config and Config.NoclipOnMove == true)
                end
                updateNoclipButtonVisual(resolved)
            end
        end))

        registerConnection(UI.AddZoneBtn.MouseButton1Click:Connect(function()
            if not (Core and typeof(Core.AddCustomZone) == "function") then
                UI.UpdateStatus("Bölge ekleme işlevi hazır değil.")
                return
            end
            local ok, err = pcall(Core.AddCustomZone)
            if not ok then
                warn("[AddZoneBtn] Hata:", err)
                UI.UpdateStatus("Bölge ekleme hatası: " .. tostring(err))
            else
                UI.UpdateAITelemetry()
            end
        end))

        registerConnection(UI.SaveElevatorBtn.MouseButton1Click:Connect(function()
            if not (Core and Core.Cooldown and typeof(Core.Cooldown.SaveCurrentElevatorPoint) == "function") then
                UI.UpdateStatus("CooldownEngine hazır değil.")
                return
            end
            local ok, err = pcall(Core.Cooldown.SaveCurrentElevatorPoint)
            if not ok then
                warn("[SaveElevatorBtn] Hata:", err)
                UI.UpdateStatus("Asansör kaydetme hatası: " .. tostring(err))
            else
                UI.UpdateAITelemetry()
            end
        end))

        registerConnection(UI.RebuildZonesBtn.MouseButton1Click:Connect(function()
            runGuardedAction("RebuildZones", function(mountToken, sessionToken)
                if not (Core and typeof(Core.RebuildZonesAndBoat) == "function") then
                    if isActionCurrent(mountToken, sessionToken) then
                        UI.UpdateStatus("Yeniden tarama işlevi hazır değil.")
                    end
                    return
                end
                local ok, err = pcall(Core.RebuildZonesAndBoat)
                if not isActionCurrent(mountToken, sessionToken) then
                    return
                end
                if not ok then
                    warn("[RebuildZonesBtn] Hata:", err)
                    UI.UpdateStatus("Yeniden tarama hatası: " .. tostring(err))
                else
                    UI.UpdateAITelemetry()
                end
            end)
        end))

        -- ==========================================
        -- EKRAN BOYUTU / DÖNDÜRME DİNLEYİCİSİ (RESPONSIVE)
        -- ==========================================
        local hasLaidOutOnce = (screenGui.AbsoluteSize.X > 0 and screenGui.AbsoluteSize.Y > 0)

        local function scheduleResponsiveClamp()
            updateResponsiveLayout(false)
            task.defer(function()
                if UIState.MountToken == activeMountToken and UI.MainFrame and UI.MainFrame.Parent then
                    updateResponsiveLayout(false)
                end
            end)
        end

        local function bindViewportResize()
            if UIState.ViewportConn then
                local oldConn = UIState.ViewportConn
                UIState.ViewportConn = nil
                pcall(function()
                    oldConn:Disconnect()
                end)
                removeConnectionFromShared(oldConn)
                for i = #UIState.UIConnections, 1, -1 do
                    if UIState.UIConnections[i] == oldConn then
                        table.remove(UIState.UIConnections, i)
                    end
                end
            end

            local cam = Workspace.CurrentCamera
            if cam then
                UIState.ViewportConn = registerConnection(cam:GetPropertyChangedSignal("ViewportSize"):Connect(scheduleResponsiveClamp))
            end
        end

        bindViewportResize()
        registerConnection(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindViewportResize))
        registerConnection(screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
            if not hasLaidOutOnce and screenGui.AbsoluteSize.X > 0 and screenGui.AbsoluteSize.Y > 0 then
                hasLaidOutOnce = true
                updateResponsiveLayout(true)
            else
                updateResponsiveLayout(false)
            end
        end))

        selectTab(UIState.ActiveTab or "Main")
        UI.RefreshAll()
        updateResponsiveLayout(true)

        task.defer(function()
            if UIState.MountToken == activeMountToken and UI.MainFrame and UI.MainFrame.Parent then
                if screenGui.AbsoluteSize.X > 0 and screenGui.AbsoluteSize.Y > 0 then
                    hasLaidOutOnce = true
                end
                updateResponsiveLayout(true)
            end
        end)

        return screenGui
    end
end


-- ============================================================================
-- [MODULE: 04_bootstrap.lua]
-- ============================================================================
-- ==========================================
-- 04. TEMİZLİK, GLOBAL UYUMLULUK KÖPRÜLERİ VE OTURUM BAŞLATMA
-- ==========================================
do
    local cleanedUp = false

    local function disconnectAll(tbl)
        if type(tbl) ~= "table" then return end
        for k, conn in pairs(tbl) do
            pcall(function() conn:Disconnect() end)
            tbl[k] = nil
        end
    end

    function Core.Cleanup()
        if cleanedUp then return end
        cleanedUp = true

        local curThread = coroutine.running()
        local shouldFlushSave = State.AI and State.AI.SaveDirty == true

        State.SessionToken = (tonumber(State.SessionToken) or 0) + 1
        State.BoatWatcherActive = false
        RuntimeCache.ActiveMoveToken = (RuntimeCache.ActiveMoveToken or 0) + 1

        if Core.Patrol and typeof(Core.Patrol.Stop) == "function" then
            pcall(Core.Patrol.Stop, nil)
        else
            genv.AutoDetective = false
            State.LoopRunning = false
        end

        if Core.Cooldown and typeof(Core.Cooldown.Stop) == "function" then
            pcall(Core.Cooldown.Stop, nil)
        end

        local boatThread = State.BoatWatcherThread
        State.BoatWatcherThread = nil
        if boatThread and boatThread ~= curThread then
            pcall(task.cancel, boatThread)
        end

        local bootThread = State.BootstrapThread
        State.BootstrapThread = nil
        if bootThread and bootThread ~= curThread then
            pcall(task.cancel, bootThread)
        end

        if Core.AI and typeof(Core.AI.Cleanup) == "function" then
            pcall(Core.AI.Cleanup, true)
        end

        State.IsMovingOrInteracting = false
        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end

        if Helpers and typeof(Helpers.CleanupOwnerResources) == "function" then
            pcall(Helpers.CleanupOwnerResources, nil)
        end

        if Core.Boat and typeof(Core.Boat.ReleaseDepositLock) == "function" then
            pcall(Core.Boat.ReleaseDepositLock, nil)
        end

        if typeof(Core.ReleaseZoneBuildLock) == "function" then
            pcall(Core.ReleaseZoneBuildLock, nil)
        end

        if Helpers and typeof(Helpers.RestoreCharacterCollision) == "function" then
            pcall(Helpers.RestoreCharacterCollision)
        end

        disconnectAll(Connections)
        disconnectAll(State.CharConns)
        disconnectAll(State.CooldownTempConns)
        disconnectAll(RuntimeCache.CharConns)

        if UI and typeof(UI.Destroy) == "function" then
            pcall(UI.Destroy)
        end

        if genv.SGX_ActiveScreenGui and genv.SGX_ActiveScreenGui.Parent then
            pcall(function() genv.SGX_ActiveScreenGui:Destroy() end)
        end
        genv.SGX_ActiveScreenGui = nil
        State.UI = nil

        if genv.Core == Core then
            genv.Core = nil
            genv.DetectiveCleanup = nil
            genv.isDepositPrompt = nil
            genv.scanAndMemorizeBoatDeposit = nil
            genv.verifyBoatDeposit = nil
            genv.goToBoat = nil
            genv.depositEvidenceAtBoat = nil
            genv.sealManualBoatDepositPoint = nil
            genv.syncBackpackGuiCounter = nil
        end

        if shouldFlushSave and Core.AI and typeof(Core.AI.FlushSave) == "function" then
            task.spawn(function()
                pcall(Core.AI.FlushSave)
            end)
        end
    end

    genv.DetectiveCleanup = Core.Cleanup
    genv.Core = Core

    -- Geriye dönük uyumluluk için genv köprüleri (nil korumalı)
    if Core.Boat then
        genv.isDepositPrompt = Core.Boat.IsDepositPrompt
        genv.scanAndMemorizeBoatDeposit = Core.Boat.ScanBoat
        genv.verifyBoatDeposit = Core.Boat.VerifyBoat
        genv.goToBoat = Core.Boat.GoToBoat
        genv.depositEvidenceAtBoat = Core.Boat.DepositAtBoat
        genv.sealManualBoatDepositPoint = Core.Boat.SealManualPoint
    end
    if Core.EvidenceCounter then
        genv.syncBackpackGuiCounter = Core.EvidenceCounter.Sync
    end

    function Core.Bootstrap()
        if UI and typeof(UI.Mount) == "function" then
            local okMount, mountErr = pcall(UI.Mount)
            if not okMount then
                warn("[Bootstrap] UI.Mount hatası:", mountErr)
            end
        end

        if Core.Boat and typeof(Core.Boat.StartWatcher) == "function" then
            pcall(Core.Boat.StartWatcher)
        end

        State.BootstrapThread = task.spawn(function()
            if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end

            if Core.AI and typeof(Core.AI.LoadMemoryFromStorage) == "function" then
                local memLoaded = false
                task.spawn(function()
                    if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
                    pcall(Core.AI.LoadMemoryFromStorage)
                    memLoaded = true
                end)
                local memDeadline = os.clock() + 0.5
                while not memLoaded and os.clock() < memDeadline and State.SessionToken == CURRENT_SESSION_TOKEN do
                    task.wait(0.05)
                end
            end

            if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
            if Core.EvidenceCounter and typeof(Core.EvidenceCounter.Sync) == "function" then
                pcall(Core.EvidenceCounter.Sync)
            end

            if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
            if Core.Boat and typeof(Core.Boat.VerifyBoat) == "function" then
                pcall(Core.Boat.VerifyBoat, false)
            end

            if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
            if typeof(Core.BuildPatrolZones) == "function" then
                pcall(Core.BuildPatrolZones)
            end

            if State.SessionToken ~= CURRENT_SESSION_TOKEN then return end
            if UI and typeof(UI.RefreshAll) == "function" then
                pcall(UI.RefreshAll)
            else
                Helpers.SafeUITelemetry()
                Helpers.SafeUIFloating()
            end

            if State.BootstrapThread == coroutine.running() then
                State.BootstrapThread = nil
            end
        end)
    end
end

Core.Bootstrap()

