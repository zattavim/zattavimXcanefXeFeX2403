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
-- ARAYÜZ (GUI) OLUŞTURMA
-- ==========================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SGX_DetectiveV362_" .. tostring(math.random(1000, 9999))
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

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
    local okCore = pcall(function()
        gui.Parent = CoreGui
    end)
    if not okCore then
        gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end
end

mountGui(ScreenGui)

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
TitleLabel.Text = "SQUID GAME X | Dedektif V3.6.2"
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
StatusLabel.Parent = StatusBox

local ZoneLabel = Instance.new("TextLabel")
ZoneLabel.Size = UDim2.new(1, -16, 0, 20)
ZoneLabel.Position = UDim2.new(0, 8, 0, 26)
ZoneLabel.BackgroundTransparency = 1
ZoneLabel.Text = "Bölge: Taranıyor... | Tekne: Taranıyor..."
ZoneLabel.TextColor3 = Color3.fromRGB(130, 200, 255)
ZoneLabel.Font = Enum.Font.Gotham
ZoneLabel.TextSize = 11
ZoneLabel.TextXAlignment = Enum.TextXAlignment.Left
ZoneLabel.Parent = StatusBox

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

local function updateUIStatus(text)
    if StatusLabel and StatusLabel.Parent then
        StatusLabel.Text = "Durum: " .. text
    end
end

local function updateUIZone(text)
    if ZoneLabel and ZoneLabel.Parent then
        ZoneLabel.Text = "Bölge: " .. text
    end
end

local function updateUICounter(count)
    State.CurrentCollected = count
    if CounterLabel and CounterLabel.Parent then
        CounterLabel.Text = string.format("Doğrulanmış Kanıt: %d / %d", State.CurrentCollected, CONFIG.TargetEvidenceCount)
    end
end

local ToggleBtn = Instance.new("TextButton")
ToggleBtn.Size = UDim2.new(1, -24, 0, 36)
ToggleBtn.Position = UDim2.new(0, 12, 0, 126)
ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
ToggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ToggleBtn.Font = Enum.Font.GothamBold
ToggleBtn.TextSize = 12
ToggleBtn.Parent = MainFrame
Instance.new("UICorner", ToggleBtn).CornerRadius = UDim.new(0, 8)

local ModeBtn = Instance.new("TextButton")
ModeBtn.Size = UDim2.new(0.62, -16, 0, 32)
ModeBtn.Position = UDim2.new(0, 12, 0, 168)
ModeBtn.BackgroundColor3 = Color3.fromRGB(45, 50, 64)
ModeBtn.Text = "Hareket: Tween (Akıcı)"
ModeBtn.TextColor3 = Color3.fromRGB(230, 235, 245)
ModeBtn.Font = Enum.Font.GothamMedium
ModeBtn.TextSize = 11
ModeBtn.Parent = MainFrame
Instance.new("UICorner", ModeBtn).CornerRadius = UDim.new(0, 8)

local NoclipBtn = Instance.new("TextButton")
NoclipBtn.Size = UDim2.new(0.38, -14, 0, 32)
NoclipBtn.Position = UDim2.new(0.62, 2, 0, 168)
NoclipBtn.BackgroundColor3 = Color3.fromRGB(46, 145, 95)
NoclipBtn.Text = "Noclip: AÇIK"
NoclipBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
NoclipBtn.Font = Enum.Font.GothamBold
NoclipBtn.TextSize = 11
NoclipBtn.Parent = MainFrame
Instance.new("UICorner", NoclipBtn).CornerRadius = UDim.new(0, 8)

local AddZoneBtn = Instance.new("TextButton")
AddZoneBtn.Size = UDim2.new(0.5, -15, 0, 32)
AddZoneBtn.Position = UDim2.new(0, 12, 0, 206)
AddZoneBtn.BackgroundColor3 = Color3.fromRGB(55, 110, 175)
AddZoneBtn.Text = "+ Burayı Bölge Ekle"
AddZoneBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AddZoneBtn.Font = Enum.Font.GothamBold
AddZoneBtn.TextSize = 11
AddZoneBtn.Parent = MainFrame
Instance.new("UICorner", AddZoneBtn).CornerRadius = UDim.new(0, 6)

local LearnBtn = Instance.new("TextButton")
LearnBtn.Size = UDim2.new(0.5, -15, 0, 32)
LearnBtn.Position = UDim2.new(0.5, 3, 0, 206)
LearnBtn.BackgroundColor3 = Color3.fromRGB(165, 95, 45)
LearnBtn.Text = "Yakındaki Kanıtı Öğren"
LearnBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
LearnBtn.Font = Enum.Font.GothamBold
LearnBtn.TextSize = 11
LearnBtn.Parent = MainFrame
Instance.new("UICorner", LearnBtn).CornerRadius = UDim.new(0, 6)

local MinusBtn = Instance.new("TextButton")
MinusBtn.Size = UDim2.new(0, 38, 0, 32)
MinusBtn.Position = UDim2.new(0, 12, 0, 244)
MinusBtn.BackgroundColor3 = Color3.fromRGB(52, 57, 72)
MinusBtn.Text = "-1"
MinusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinusBtn.Font = Enum.Font.GothamBold
MinusBtn.TextSize = 12
MinusBtn.Parent = MainFrame
Instance.new("UICorner", MinusBtn).CornerRadius = UDim.new(0, 6)

local PlusBtn = Instance.new("TextButton")
PlusBtn.Size = UDim2.new(0, 38, 0, 32)
PlusBtn.Position = UDim2.new(0, 56, 0, 244)
PlusBtn.BackgroundColor3 = Color3.fromRGB(52, 57, 72)
PlusBtn.Text = "+1"
PlusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
PlusBtn.Font = Enum.Font.GothamBold
PlusBtn.TextSize = 12
PlusBtn.Parent = MainFrame
Instance.new("UICorner", PlusBtn).CornerRadius = UDim.new(0, 6)

local GoBoatBtn = Instance.new("TextButton")
GoBoatBtn.Size = UDim2.new(1, -112, 0, 32)
GoBoatBtn.Position = UDim2.new(0, 100, 0, 244)
GoBoatBtn.BackgroundColor3 = Color3.fromRGB(60, 115, 200)
GoBoatBtn.Text = "Tekneye Şimdi Teslim Et"
GoBoatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
GoBoatBtn.Font = Enum.Font.GothamBold
GoBoatBtn.TextSize = 11
GoBoatBtn.Parent = MainFrame
Instance.new("UICorner", GoBoatBtn).CornerRadius = UDim.new(0, 6)

local SaveBoatBtn = Instance.new("TextButton")
SaveBoatBtn.Size = UDim2.new(1, -24, 0, 30)
SaveBoatBtn.Position = UDim2.new(0, 12, 0, 282)
SaveBoatBtn.BackgroundColor3 = Color3.fromRGB(32, 138, 150)
SaveBoatBtn.Text = "Tekne / Deposit Konumu Kaydet"
SaveBoatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SaveBoatBtn.Font = Enum.Font.GothamBold
SaveBoatBtn.TextSize = 11
SaveBoatBtn.Parent = MainFrame
Instance.new("UICorner", SaveBoatBtn).CornerRadius = UDim.new(0, 6)

local RebuildZonesBtn = Instance.new("TextButton")
RebuildZonesBtn.Size = UDim2.new(1, -24, 0, 30)
RebuildZonesBtn.Position = UDim2.new(0, 12, 0, 318)
RebuildZonesBtn.BackgroundColor3 = Color3.fromRGB(65, 55, 85)
RebuildZonesBtn.Text = "Oda / Bölge Listesini Yeniden Tara"
RebuildZonesBtn.TextColor3 = Color3.fromRGB(235, 235, 245)
RebuildZonesBtn.Font = Enum.Font.GothamMedium
RebuildZonesBtn.TextSize = 11
RebuildZonesBtn.Parent = MainFrame
Instance.new("UICorner", RebuildZonesBtn).CornerRadius = UDim.new(0, 6)

local CooldownBtn = Instance.new("TextButton")
CooldownBtn.Size = UDim2.new(0.64, -15, 0, 30)
CooldownBtn.Position = UDim2.new(0, 12, 0, 354)
CooldownBtn.BackgroundColor3 = Color3.fromRGB(130, 75, 195)
CooldownBtn.Text = "Cooldown Tazele"
CooldownBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CooldownBtn.Font = Enum.Font.GothamBold
CooldownBtn.TextSize = 11
CooldownBtn.Parent = MainFrame
Instance.new("UICorner", CooldownBtn).CornerRadius = UDim.new(0, 6)

local SaveElevatorBtn = Instance.new("TextButton")
SaveElevatorBtn.Size = UDim2.new(0.36, -15, 0, 30)
SaveElevatorBtn.Position = UDim2.new(0.64, 3, 0, 354)
SaveElevatorBtn.BackgroundColor3 = Color3.fromRGB(78, 62, 118)
SaveElevatorBtn.Text = "Asansör Kaydet"
SaveElevatorBtn.TextColor3 = Color3.fromRGB(235, 235, 245)
SaveElevatorBtn.Font = Enum.Font.GothamBold
SaveElevatorBtn.TextSize = 10
SaveElevatorBtn.Parent = MainFrame
Instance.new("UICorner", SaveElevatorBtn).CornerRadius = UDim.new(0, 6)

local FooterLabel = Instance.new("TextLabel")
FooterLabel.Size = UDim2.new(1, -24, 0, 20)
FooterLabel.Position = UDim2.new(0, 12, 0, 390)
FooterLabel.BackgroundTransparency = 1
FooterLabel.Text = "SGX İkonuyla veya [RightCtrl] ile Gizle/Aç"
FooterLabel.TextColor3 = Color3.fromRGB(120, 130, 145)
FooterLabel.Font = Enum.Font.Gotham
FooterLabel.TextSize = 11
FooterLabel.Parent = MainFrame

-- ==========================================
-- COOLDOWN TAZELE MOTORU (YAKLAŞMA TABANLI ASANSÖR AKIŞI)
-- (do..end bloğu üst düzey local limitini korur)
-- ==========================================
State.CooldownRefreshing = false
State.CooldownToken = State.CooldownToken or 0
State.CooldownMemory = State.CooldownMemory or {
    DormsDoorCF = nil,
    DormsEntryDir = nil,
    ElevatorPanelOffset = nil,
}
State.CooldownEngine = State.CooldownEngine or {}

do
    local CD_CONFIG = {
        DoorOpenKeywords = { "open door" },
        DoorRejectKeywords = { "close door" },
        LobbyKeywords = { "lobby" },
        FacilityKeywords = { "facility" },
        DoorProbeKeywords = { "door", "button", "panel", "elevator", "lift", "switch", "keypad", "dorms", "station" },
        PanelProbeKeywords = { "lobby", "facility", "button", "panel", "elevator", "lift", "console", "screen", "keypad", "switch" },
        MapElevatorKeywords = { "elevator", "lift" },
        MapDormsKeywords = { "dorm", "dorms", "station" },

        PromptDetectRadius = 18,
        LocalProbeRadius = 26,
        ApproachOffset = Vector3.new(0, 0.5, 0),
        PromptAppearTimeout = 2.6,
        ProbeWaitPerPoint = 0.65,
        DoorOpenWait = 1.35,
        ElevatorRideMaxWait = 5.5,
        ElevatorPostMoveDoorWait = 1.4,
        ElevatorStaticDoorWait = 2.6,
        ForwardWalkDistance = 11,
        LobbyWaitSeconds = 1.0,
        ReturnWaitSeconds = 1.0,
    }

    local function setCooldownButtonUI(running)
        if not CooldownBtn or not CooldownBtn.Parent then return end
        if running then
            CooldownBtn.Text = "Cooldown Durdur..."
            CooldownBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
        else
            CooldownBtn.Text = "Cooldown Tazele"
            CooldownBtn.BackgroundColor3 = Color3.fromRGB(130, 75, 195)
        end
    end

    local function isTokenAlive(token)
        return State.CooldownRefreshing and State.CooldownToken == token
    end

    local function waitInterruptible(seconds, token)
        local deadline = os.clock() + seconds
        while os.clock() < deadline do
            if not isTokenAlive(token) then
                return false
            end
            task.wait(0.05)
        end
        return isTokenAlive(token)
    end

    local function flatDir(vec, fallback)
        local f = Vector3.new(vec.X, 0, vec.Z)
        if f.Magnitude > 0.01 then
            return f.Unit
        end
        if fallback then
            local fb = Vector3.new(fallback.X, 0, fallback.Z)
            if fb.Magnitude > 0.01 then
                return fb.Unit
            end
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

    -- Mevcut konumun etrafında aktif ve görünür hale gelmiş hedef etkileşimi arar
    local function findActivePromptNear(centerPos, radius, includeKeywords, excludeKeywords)
        local character = LocalPlayer and LocalPlayer.Character
        local overlapParams = OverlapParams.new()
        overlapParams.FilterType = Enum.RaycastFilterType.Exclude
        overlapParams.FilterDescendantsInstances = character and { character } or {}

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

        local nearbyParts = Workspace:GetPartBoundsInRadius(centerPos, radius, overlapParams)
        for _, part in ipairs(nearbyParts) do
            if part and part.Parent and not isPlayerCharacterDescendant(part) then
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

        if State.AI and State.AI.InteractiveRegistry then
            for inst in pairs(State.AI.InteractiveRegistry) do
                if inst and inst.Parent then
                    inspectInteractive(inst)
                end
            end
        end

        return best
    end

    -- ALTIN KURAL: Nesnenin dibine geldikten sonra etkileşimin ortaya çıkmasını aktif bekler
    local function waitForPromptToAppear(includeKeywords, excludeKeywords, timeoutSec, token)
        local _, rootPart = getCharacterParts()
        if not rootPart then return nil end

        local instantHit = findActivePromptNear(
            rootPart.Position,
            CD_CONFIG.PromptDetectRadius,
            includeKeywords,
            excludeKeywords
        )
        if instantHit then return instantHit end

        local newlyAdded = nil
        local conn = Workspace.DescendantAdded:Connect(function(desc)
            if newlyAdded then return end
            if not (desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector")) then return end
            task.defer(function()
                if newlyAdded or not desc.Parent or not isInteractableEnabled(desc) then return end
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
        end)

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

            found = findActivePromptNear(
                rp.Position,
                CD_CONFIG.PromptDetectRadius,
                includeKeywords,
                excludeKeywords
            )
            if found then break end
            task.wait(0.06)
        end

        pcall(function() conn:Disconnect() end)
        return found
    end

    -- Yakındaki düğme/kapı/panel parçalarını yaklaşıp tetiklemek üzere toplar
    local function collectProbePoints(centerPos, radius, nameKeywords)
        local character = LocalPlayer and LocalPlayer.Character
        local overlapParams = OverlapParams.new()
        overlapParams.FilterType = Enum.RaycastFilterType.Exclude
        overlapParams.FilterDescendantsInstances = character and { character } or {}

        local nearbyParts = Workspace:GetPartBoundsInRadius(centerPos, radius, overlapParams)
        local points = {}

        local function tryPush(pos, priority)
            for _, existing in ipairs(points) do
                if (existing.Pos - pos).Magnitude < 4.2 then
                    if priority > existing.Priority then
                        existing.Priority = priority
                        existing.Pos = pos
                    end
                    return
                end
            end
            table.insert(points, {
                Pos = pos,
                Priority = priority,
                Dist = (pos - centerPos).Magnitude,
            })
        end

        for _, part in ipairs(nearbyParts) do
            if part and part.Parent and not isPlayerCharacterDescendant(part) then
                local sizeMag = part.Size.Magnitude
                if sizeMag <= 24 then
                    local pName = string.lower(part.Name)
                    local parentName = part.Parent and string.lower(part.Parent.Name) or ""
                    local combined = pName .. " " .. parentName

                    if textHasAny(combined, nameKeywords) then
                        local prio = (sizeMag <= 6) and 3 or 2
                        tryPush(part.Position, prio)
                    elseif sizeMag <= 3.5 and (part:FindFirstChildWhichIsA("ProximityPrompt", true)
                        or part:FindFirstChildWhichIsA("ClickDetector", true)
                        or part:FindFirstChildWhichIsA("SurfaceGui", true)
                        or part:FindFirstChildWhichIsA("BillboardGui", true)) then
                        tryPush(part.Position, 2)
                    end
                end
            end
        end

        table.sort(points, function(a, b)
            if a.Priority ~= b.Priority then
                return a.Priority > b.Priority
            end
            return a.Dist < b.Dist
        end)

        return points
    end

    -- Haritada Dorms / Station asansörünü otomatik bulmaya çalışır (kayıt yoksa)
    local function findDormsElevatorAnchor()
        if State.CooldownMemory.DormsDoorCF then
            return State.CooldownMemory.DormsDoorCF
        end

        local _, rootPart = getCharacterParts()
        local playerPos = rootPart and rootPart.Position or Vector3.zero

        local dormsPositions = {}
        local elevatorCandidates = {}

        for _, obj in ipairs(Workspace:GetDescendants()) do
            if obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Folder") then
                local lowerName = string.lower(obj.Name)
                if textHasAny(lowerName, CD_CONFIG.MapDormsKeywords) then
                    local cf = getTargetCFrame(obj)
                    if cf then
                        table.insert(dormsPositions, cf.Position)
                    end
                elseif textHasAny(lowerName, CD_CONFIG.MapElevatorKeywords) then
                    local cf = getTargetCFrame(obj)
                    if cf then
                        table.insert(elevatorCandidates, cf)
                    end
                end
            end
        end

        if #elevatorCandidates > 0 then
            local bestCF = nil
            local bestMetric = math.huge
            for _, cf in ipairs(elevatorCandidates) do
                local metric = (cf.Position - playerPos).Magnitude
                if #dormsPositions > 0 then
                    local minDormDist = math.huge
                    for _, dPos in ipairs(dormsPositions) do
                        local d = (cf.Position - dPos).Magnitude
                        if d < minDormDist then
                            minDormDist = d
                        end
                    end
                    metric = minDormDist
                end
                if metric < bestMetric then
                    bestMetric = metric
                    bestCF = cf
                end
            end
            if bestCF then
                return bestCF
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
            return CFrame.new(bestPos)
        end

        return nil
    end

    -- Önce nesnenin dibine yaklaşır, etkileşim ortaya çıkınca yakalar
    local function approachAndAcquirePrompt(stepText, includeKeywords, excludeKeywords, preferredCF, probeKeywords, token)
        if not isTokenAlive(token) then return nil end

        local found = waitForPromptToAppear(includeKeywords, excludeKeywords, 0.35, token)
        if found then return found end

        if preferredCF then
            updateUIStatus(stepText .. " (nesneye yaklaşılıyor...)")
            moveToCFrame(preferredCF, CD_CONFIG.ApproachOffset)
            State.IsMovingOrInteracting = false
            found = waitForPromptToAppear(includeKeywords, excludeKeywords, CD_CONFIG.PromptAppearTimeout, token)
            if found then return found end
        end

        local _, rootPart = getCharacterParts()
        if not rootPart then return nil end

        local searchCenter = preferredCF and preferredCF.Position or rootPart.Position
        local probes = collectProbePoints(searchCenter, CD_CONFIG.LocalProbeRadius, probeKeywords)

        for i = 1, math.min(#probes, 8) do
            if not isTokenAlive(token) then return nil end
            local probe = probes[i]
            updateUIStatus(string.format("%s (yakın nokta %d/%d)", stepText, i, math.min(#probes, 8)))
            moveToCFrame(CFrame.new(probe.Pos), CD_CONFIG.ApproachOffset)
            State.IsMovingOrInteracting = false

            found = waitForPromptToAppear(includeKeywords, excludeKeywords, CD_CONFIG.ProbeWaitPerPoint, token)
            if found then
                return found
            end
        end

        return nil
    end

    -- Yaklaşılmış etkileşimi güvenilir biçimde tetikler
    local function triggerElevatorInteract(entry, token)
        if not entry or not entry.Interact or not entry.Interact.Parent or not isTokenAlive(token) then
            return false
        end

        local _, rootPart = getCharacterParts()
        if not rootPart then return false end

        local interact = entry.Interact
        local cf = getTargetCFrame(interact) or entry.CFrame
        if cf and (rootPart.Position - cf.Position).Magnitude > 4.8 then
            moveToCFrame(cf, CD_CONFIG.ApproachOffset)
            State.IsMovingOrInteracting = false
            if not waitInterruptible(0.15, token) then return false end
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
            local conns = {}
            pcall(function()
                table.insert(conns, interact.Triggered:Connect(function(plr)
                    if not LocalPlayer or plr == LocalPlayer then
                        triggered = true
                    end
                end))
                table.insert(conns, interact:GetPropertyChangedSignal("Enabled"):Connect(function()
                    if not interact.Enabled then
                        triggered = true
                    end
                end))
                table.insert(conns, interact.AncestryChanged:Connect(function(_, newParent)
                    if not newParent then
                        triggered = true
                    end
                end))
            end)

            local holdDur = interact.HoldDuration or 0

            if typeof(fireproximityprompt) == "function" then
                pcall(function()
                    fireproximityprompt(interact)
                end)
                waitInterruptible(0.25, token)
            end

            if not triggered and interact.Parent and interact.Enabled and isTokenAlive(token) then
                pcall(function()
                    interact:InputHoldBegin()
                end)
                waitInterruptible(math.max(holdDur + 0.18, 0.2), token)
                pcall(function()
                    interact:InputHoldEnd()
                end)
                waitInterruptible(0.2, token)
            end

            for _, c in ipairs(conns) do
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
            pcall(function()
                if typeof(fireclickdetector) == "function" then
                    fireclickdetector(interact)
                end
            end)
            waitInterruptible(0.25, token)
            return true
        end

        return false
    end

    -- Kapalı asansör duvarlarını raycast ile ayırt edip açık kapı yönünü bulur
    local function findOpenDoorwayDirection(originPos, preferredDir)
        local character = LocalPlayer and LocalPlayer.Character
        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.FilterDescendantsInstances = character and { character } or {}

        local rayOrigin = originPos + Vector3.new(0, 0.5, 0)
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
            local prefHit = Workspace:Raycast(rayOrigin, pref * 24, rayParams)
            local prefClear = prefHit and prefHit.Distance or 24
            if prefClear >= 10 then
                return pref
            end
        end

        local bestDir = preferredDir and flatDir(preferredDir) or Vector3.new(0, 0, -1)
        local bestClear = -1

        for _, d in ipairs(dirs) do
            local hit = Workspace:Raycast(rayOrigin, d * 24, rayParams)
            local clearDist = hit and hit.Distance or 24
            if clearDist > bestClear then
                bestClear = clearDist
                bestDir = d
            end
        end

        return bestDir
    end

    -- Doğal yürüyüşle ileri adım atar (gerekirse kısa hareketle tamamlar)
    local function stepForwardSmooth(direction, distance, token)
        local _, rootPart, humanoid = getCharacterParts()
        if not rootPart or not humanoid or not isTokenAlive(token) then return nil end

        local dir = flatDir(direction, rootPart.CFrame.LookVector)
        local startPos = rootPart.Position
        local goalPos = startPos + (dir * distance)

        State.IsMovingOrInteracting = false
        restoreCharacterCollision()

        humanoid:MoveTo(goalPos)
        local deadline = os.clock() + 2.4
        while os.clock() < deadline do
            if not isTokenAlive(token) then break end
            if not rootPart.Parent or humanoid.Health <= 0 then break end
            local flatRem = Vector2.new(goalPos.X - rootPart.Position.X, goalPos.Z - rootPart.Position.Z).Magnitude
            if flatRem <= 2.2 then
                break
            end
            task.wait(0.06)
        end

        if isTokenAlive(token) and rootPart.Parent then
            local moved = (rootPart.Position - startPos).Magnitude
            if moved < (distance * 0.45) then
                moveToCFrame(CFrame.new(goalPos), Vector3.new(0, 0.5, 0))
                State.IsMovingOrInteracting = false
            end
            return rootPart.Position
        end
        return nil
    end

    -- Asansör geçişi + otomatik kapı açılışını bekler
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
            -- Konum sabitlenene kadar kısa bekleme + kapı açılışı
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

    function State.CooldownEngine.SaveCurrentElevatorPoint()
        local _, rootPart = getCharacterParts()
        if not rootPart then
            updateUIStatus("Karakter hazır değil, asansör kaydedilemedi.")
            return false
        end

        State.CooldownMemory.DormsDoorCF = rootPart.CFrame
        State.CooldownMemory.DormsEntryDir = flatDir(rootPart.CFrame.LookVector)
        updateUIStatus("Dorms asansör kapı konumu kaydedildi!")
        return true
    end

    function State.CooldownEngine.Stop(reasonText)
        State.CooldownToken += 1
        State.CooldownRefreshing = false
        State.IsMovingOrInteracting = false
        restoreCharacterCollision()
        if State.ActiveTween then
            pcall(function() State.ActiveTween:Cancel() end)
            State.ActiveTween = nil
        end
        setCooldownButtonUI(false)
        if reasonText then
            updateUIStatus(reasonText)
        end
    end

    function State.CooldownEngine.Start()
        if State.CooldownRefreshing then
            State.CooldownEngine.Stop("Cooldown tazeleme durduruldu.")
            return
        end

        -- Devriye döngüsüyle çakışmayı önle
        if genv.AutoDetective then
            genv.AutoDetective = false
            ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
            ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
        end

        State.CooldownToken += 1
        local myToken = State.CooldownToken
        State.CooldownRefreshing = true
        setCooldownButtonUI(true)

        task.spawn(function()
            local ok, err = pcall(function()
                local _, rootPart = getCharacterParts()
                if not rootPart then
                    State.CooldownEngine.Stop("Karakter bulunamadı, işlem iptal edildi.")
                    return
                end

                -- 1) DORMS KAPISINA YAKLAŞ -> OPEN DOOR
                updateUIStatus("Cooldown [1/6]: Dorms kapısına yaklaşılıyor...")
                local dormsAnchor = findDormsElevatorAnchor()
                if dormsAnchor and (rootPart.Position - dormsAnchor.Position).Magnitude > 22 then
                    moveToCFrame(dormsAnchor, CD_CONFIG.ApproachOffset)
                    State.IsMovingOrInteracting = false
                    if not waitInterruptible(0.2, myToken) then return end
                end

                local dormsDoorPrompt = approachAndAcquirePrompt(
                    "Cooldown [1/6]: Open Door aranıyor",
                    CD_CONFIG.DoorOpenKeywords,
                    CD_CONFIG.DoorRejectKeywords,
                    dormsAnchor,
                    CD_CONFIG.DoorProbeKeywords,
                    myToken
                )

                if not isTokenAlive(myToken) then return end

                local dormsDoorPos = nil
                if dormsDoorPrompt then
                    dormsDoorPos = dormsDoorPrompt.CFrame.Position
                    State.CooldownMemory.DormsDoorCF = dormsDoorPrompt.CFrame
                    updateUIStatus("Cooldown [1/6]: Open Door tetikleniyor...")
                    triggerElevatorInteract(dormsDoorPrompt, myToken)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                else
                    -- Kapı zaten açıksa içeride doğrudan Lobby prompt'u olabilir; kontrol et
                    local alreadyLobby = waitForPromptToAppear(CD_CONFIG.LobbyKeywords, nil, 0.5, myToken)
                    if not alreadyLobby then
                        State.CooldownEngine.Stop("Open Door bulunamadı! Dorms kapısında 'Asansör Kaydet'e basın.")
                        return
                    end
                    dormsDoorPos = rootPart.Position
                end

                -- 2) ASANSÖR İÇİNE GİR -> LOBBY ETKİLEŞİMİ
                updateUIStatus("Cooldown [2/6]: Asansör içine giriliyor (Lobby)...")
                local _, rp2 = getCharacterParts()
                if not rp2 then return end

                local entryDir = State.CooldownMemory.DormsEntryDir or flatDir(rp2.CFrame.LookVector)
                local cabinGuessCF = nil
                if State.CooldownMemory.ElevatorPanelOffset and dormsDoorPos then
                    cabinGuessCF = CFrame.new(dormsDoorPos + State.CooldownMemory.ElevatorPanelOffset)
                else
                    cabinGuessCF = CFrame.new((dormsDoorPos or rp2.Position) + (entryDir * 7))
                end

                local lobbyPrompt = approachAndAcquirePrompt(
                    "Cooldown [2/6]: Lobby paneli aranıyor",
                    CD_CONFIG.LobbyKeywords,
                    nil,
                    cabinGuessCF,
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
                end

                local _, rpBeforeLobby = getCharacterParts()
                local preLobbyPos = rpBeforeLobby and rpBeforeLobby.Position or lobbyPrompt.CFrame.Position

                updateUIStatus("Cooldown [2/6]: Lobby seçildi, geçiş bekleniyor...")
                triggerElevatorInteract(lobbyPrompt, myToken)
                if not waitForElevatorRideAndAutoOpen(preLobbyPos, myToken) then return end

                -- 3) LOBBY TARAFINDA İLERİ GİT & 1 SANİYE BEKLE
                local _, rpLobbyInside = getCharacterParts()
                if not rpLobbyInside then return end
                local lobbyCabinPos = rpLobbyInside.Position
                local lobbyExitDir = findOpenDoorwayDirection(lobbyCabinPos, nil)

                updateUIStatus("Cooldown [3/6]: Lobby'de ileri gidiliyor...")
                local lobbyOutsidePos = stepForwardSmooth(lobbyExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                updateUIStatus("Cooldown [3/6]: 1 saniye bekleniyor...")
                if not waitInterruptible(CD_CONFIG.LobbyWaitSeconds, myToken) then return end

                -- 4) GERİ GEL -> OPEN DOOR
                updateUIStatus("Cooldown [4/6]: Kapıya geri dönülüyor...")
                local returnDoorPos = lobbyCabinPos + (lobbyExitDir * 4.5)
                if lobbyOutsidePos then
                    returnDoorPos = lobbyCabinPos + (flatDir(lobbyOutsidePos - lobbyCabinPos, lobbyExitDir) * 4.5)
                end

                local lobbyReturnDoorPrompt = approachAndAcquirePrompt(
                    "Cooldown [4/6]: Geri dönüş Open Door aranıyor",
                    CD_CONFIG.DoorOpenKeywords,
                    CD_CONFIG.DoorRejectKeywords,
                    CFrame.new(returnDoorPos),
                    CD_CONFIG.DoorProbeKeywords,
                    myToken
                )
                if not isTokenAlive(myToken) then return end

                if lobbyReturnDoorPrompt then
                    updateUIStatus("Cooldown [4/6]: Geri dönüş kapısı açılıyor...")
                    triggerElevatorInteract(lobbyReturnDoorPrompt, myToken)
                    if not waitInterruptible(CD_CONFIG.DoorOpenWait, myToken) then return end
                end

                -- 5) ASANSÖR İÇİNE GİR -> FACILITY ETKİLEŞİMİ
                updateUIStatus("Cooldown [5/6]: Asansöre giriliyor (Facility)...")
                local facilityPrompt = approachAndAcquirePrompt(
                    "Cooldown [5/6]: Facility paneli aranıyor",
                    CD_CONFIG.FacilityKeywords,
                    nil,
                    CFrame.new(lobbyCabinPos),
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

                updateUIStatus("Cooldown [5/6]: Facility seçildi, dönüş bekleniyor...")
                triggerElevatorInteract(facilityPrompt, myToken)
                if not waitForElevatorRideAndAutoOpen(preFacilityPos, myToken) then return end

                -- 6) ESKİ KONUMDA İLERİ GİT, BEKLE VE DÖNGÜYÜ DURDUR
                local _, rpBackInside = getCharacterParts()
                if not rpBackInside then return end
                local backExitDir = findOpenDoorwayDirection(
                    rpBackInside.Position,
                    State.CooldownMemory.DormsEntryDir and (-State.CooldownMemory.DormsEntryDir) or nil
                )

                updateUIStatus("Cooldown [6/6]: Eski konuma çıkılıyor...")
                stepForwardSmooth(backExitDir, CD_CONFIG.ForwardWalkDistance, myToken)
                if not isTokenAlive(myToken) then return end

                updateUIStatus("Cooldown [6/6]: Tamamlanıyor...")
                if not waitInterruptible(CD_CONFIG.ReturnWaitSeconds, myToken) then return end

                State.CooldownEngine.Stop("Cooldown tazelendi ve döngü durduruldu.")
            end)

            if not ok then
                warn("[CooldownTazele] Hata:", err)
                State.CooldownEngine.Stop("Cooldown hatası oluştu, durduruldu.")
            elseif isTokenAlive(myToken) then
                State.CooldownEngine.Stop("Cooldown tazeleme durduruldu.")
            end
        end)
    end
end

-- ==========================================
-- 1. SERVİSLER, BELLEK GÜVENLİĞİ & ORTAK AI KÖPRÜSÜ
-- ==========================================
local Players = Players or game:GetService("Players")
local RunService = RunService or game:GetService("RunService")
local TweenService = TweenService or game:GetService("TweenService")
local Workspace = Workspace or game:GetService("Workspace")
local VirtualUser = VirtualUser or game:GetService("VirtualUser")
local HttpService = HttpService or game:GetService("HttpService")
local ReplicatedStorage = ReplicatedStorage or game:GetService("ReplicatedStorage")
local LocalPlayer = LocalPlayer or Players.LocalPlayer

local function ensureWeakKeyTable(tbl)
    if type(tbl) ~= "table" then
        tbl = {}
    end
    if not getmetatable(tbl) then
        setmetatable(tbl, { __mode = "k" })
    end
    return tbl
end

-- Gerekli State ve AI tablolarını güvenli başlat
State.Connections = State.Connections or {}
State.PatrolZones = State.PatrolZones or {}
State.CustomZones = State.CustomZones or {}
State.LearnedEvidenceNames = State.LearnedEvidenceNames or {}
State.LearnedMeshIds = State.LearnedMeshIds or {}
State.LearnedPromptTexts = State.LearnedPromptTexts or {}
State.ForceWhitelistObjects = ensureWeakKeyTable(State.ForceWhitelistObjects)
State.TempBlacklist = ensureWeakKeyTable(State.TempBlacklist)
State.CollectedCache = ensureWeakKeyTable(State.CollectedCache)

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
State.AI.MatchProfile = State.AI.MatchProfile or "Auto" -- "Short" | "Medium" | "Long" | "Auto"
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

-- Tek tabloda toplanmış performans önbellekleri (Luau local limitini korur)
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

-- ==========================================
-- 2. KARAKTER PARÇA ÖNBELLEĞİ & ÇARPIŞMA YÖNETİMİ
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
                part.CanCollide = origCanCollide
            end
        end
        table.clear(RuntimeCache.SavedCollision)
    else
        for _, part in ipairs(RuntimeCache.CharParts) do
            if part and part.Parent then
                local n = part.Name
                if n == "HumanoidRootPart" or n == "UpperTorso" or n == "LowerTorso" or n == "Torso" or n == "Head" then
                    part.CanCollide = true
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
-- 3. YARDIMCI FONKSİYONLAR VE DOĞRULAMA
-- ==========================================
local function getCharacterParts()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return nil, nil, nil end
    local rootPart = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if rootPart and humanoid and humanoid.Health > 0 then
        return character, rootPart, humanoid
    end
    return nil, nil, nil
end

local function unseatCharacter(humanoid)
    if humanoid and humanoid.Sit then
        humanoid.Sit = false
        humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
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
    if cur and tonumber(max) == CONFIG.TargetEvidenceCount then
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

local function syncBackpackGuiCounter()
    local num = getBackpackGuiCount()
    if num and num ~= State.CurrentCollected then
        if typeof(updateUICounter) == "function" then
            updateUICounter(num)
        end
    end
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

    local offset = customOffset or CONFIG.OffsetDistance or Vector3.new(0, 2, 0)
    local goalPos = targetCF.Position + offset
    local goalCF = getSafeLookCFrame(goalPos, targetCF.Position)
    local dist = (rootPart.Position - goalPos).Magnitude

    if dist < 2.2 then
        rootPart.CFrame = getSafeLookCFrame(rootPart.Position, targetCF.Position)
        releaseMoveState()
        return true
    end

    if CONFIG.MovementMode == "Teleport" then
        rootPart.CFrame = goalCF
        task.wait(0.12)
        releaseMoveState()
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
        releaseMoveState()
        return false
    end

    local remaining = (rootPart.Position - goalPos).Magnitude
    if remaining > 4.5 and remaining < 18 then
        rootPart.CFrame = goalCF
        task.wait(0.08)
    end

    local arrived = (rootPart.Position - goalPos).Magnitude < 8
    releaseMoveState()
    return arrived
end

-- ==========================================
-- 5. DETECTIVE AI ÇEKİRDEK, DECAY, SPATIAL DIFFUSION, UCB1 & JSON v2
-- (do..end bloğu üst düzey local limitini korur)
-- ==========================================
do
    local MATCH_PROFILES = {
        Short = {
            HalfLifeSeconds = 360,     -- 6 dk
            RoundDecayFactor = 0.72,
            ExplorationC = 0.90,
            StalenessWindow = 45,
            RecentCooldown = 8,
            FeatureHalfLifeMult = 3.0,
        },
        Medium = {
            HalfLifeSeconds = 1200,    -- 20 dk
            RoundDecayFactor = 0.85,
            ExplorationC = 0.65,
            StalenessWindow = 90,
            RecentCooldown = 12,
            FeatureHalfLifeMult = 4.5,
        },
        Long = {
            HalfLifeSeconds = 2700,    -- 45 dk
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

    -- Komşu Odalara Isı Yayılımı (Spatial Diffusion) Ayarları
    local SPATIAL_CONFIG = {
        Enabled = true,
        DiffusionRadius = 95,          -- Isı yayılım menzili (stud)
        Sigma = 45,                    -- Gaussian yayılım genişliği
        VerticalWeight = 2.6,          -- Kat farkı mesafe çarpanı
        MaxVerticalDelta = 20,         -- Farklı katlara aşırı sıçramayı keser
        MaxNeighbors = 6,              -- Oda başına en fazla komşu sayısı
        MinEdgeWeight = 0.08,          -- Bundan zayıf komşuluk bağları elenir
        HitHeatGain = 0.75,            -- Kanıt bulunduğunda komşulara giden temel ısı
        MaxSpatialHeat = 2.5,          -- Tek bir odada birikebilecek maksimum ısı
        MissSelfCoolFactor = 0.35,     -- Boş çıkan odanın kendi ısısını soğutma çarpanı
        MissNeighborCoolRate = 0.12,   -- Boş çıkan odanın komşulara verdiği hafif soğuma
        HeatHalfLifeRatio = 0.35,      -- Profil yarı ömrüne göre ısının sönümlenme oranı
        RoundHeatDecayFactor = 0.50,   -- Tur yenilendiğinde yayılan ısının sönüm çarpanı
        DirectHeatWeight = 0.32,       -- Kısa vadeli yayılan ısının UCB1 skoru ağırlığı
        MaxDirectBonus = 0.45,         -- Kısa vadeli ısı bonusu tavanı
        PassivePullWeight = 0.45,      -- Komşuların geçmiş başarı oranından gelen pasif çekim
        MaxPassiveBonus = 0.25,        -- Pasif çekim bonusu tavanı
        MaxTotalBonus = 0.60,          -- Toplam Spatial Diffusion skor tavanı
    }
    DetectiveAI.SpatialConfig = SPATIAL_CONFIG

    local PERSIST_CONFIG = {
        SchemaVersion = 2,
        AutoSaveDebounce = 5,
        MinSaveInterval = 12,
        MaxZones = 150,
        MaxFeaturesPerBucket = 200,
        RemoteName = "DetectiveAI_MemorySync",
    }

    local function round3(n)
        return math.floor((tonumber(n) or 0) * 1000 + 0.5) / 1000
    end

    local function getFeatureHalfLife(bucketName)
        local profile = DetectiveAI.GetActiveProfile()
        local bMult = DECAY_CONFIG.FeatureBucketMult[bucketName] or 1.0
        return math.max(300, profile.HalfLifeSeconds * profile.FeatureHalfLifeMult * bMult)
    end

    -- Temel AI Yardımcıları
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

    -- Oyun Süresi Profilleri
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
            return true
        end
        return false
    end

    -- Komşu Odalar Grafı & Isı Yayılımı (Spatial Diffusion)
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
                    table.sort(list, function(a, b)
                        return a.Weight > b.Weight
                    end)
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
                        nStat.SpatialHeat = math.clamp(
                            currentHeat + (impulse * edge.Weight),
                            0,
                            SPATIAL_CONFIG.MaxSpatialHeat
                        )
                        nStat.LastUpdated = now
                    end
                end
            end
        else
            -- Boş çıkan odanın kendi birikmiş ısısını hızla soğut
            local selfStat = State.AI.ZoneStats[sourceZone.Key]
            if selfStat then
                local cooled = (tonumber(selfStat.SpatialHeat) or 0) * SPATIAL_CONFIG.MissSelfCoolFactor
                selfStat.SpatialHeat = cooled >= 0.005 and cooled or 0
            end

            -- Komşulara hafif soğuma sinyali yay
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
                passiveBonus = math.min(
                    (weightedPull / weightSum) * SPATIAL_CONFIG.PassivePullWeight,
                    SPATIAL_CONFIG.MaxPassiveBonus
                )
            end
        end

        return math.min(directBonus + passiveBonus, SPATIAL_CONFIG.MaxTotalBonus)
    end

    -- ZoneStats Yaşlandırma (Lazy + Batch)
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
            if not stat.LastUpdated then
                stat.LastUpdated = os.time()
            end
            if stat.SpatialHeat == nil then
                stat.SpatialHeat = 0
            end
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
        if stat.SpatialHeat < 0.005 then
            stat.SpatialHeat = 0
        end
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
        local mult = (type(extraMultiplier) == "number")
            and math.clamp(extraMultiplier, 0.05, 1.0)
            or 1.0
        local hMult = (type(heatMultiplier) == "number")
            and math.clamp(heatMultiplier, 0.05, 1.0)
            or mult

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
                    if stat.SpatialHeat < 0.005 then
                        stat.SpatialHeat = 0
                    end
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

    -- FeatureConfidence Yaşlandırma (Tabana Yakınsayan)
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
        local prunedZones, totalVisits = DetectiveAI.DecayAllZones(
            profile.RoundDecayFactor,
            SPATIAL_CONFIG.RoundHeatDecayFactor
        )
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

    -- JSON v2 Depolama Adaptörü ve Kayıt Akışı
    local function getDefaultRemoteAdapter()
        local remote = ReplicatedStorage:FindFirstChild(PERSIST_CONFIG.RemoteName)
        if not (remote and remote:IsA("RemoteFunction")) then
            return nil
        end

        return {
            Read = function()
                local ok, res = pcall(function()
                    return remote:InvokeServer("Load")
                end)
                return ok and res or nil
            end,
            Write = function(jsonStr)
                local ok, res = pcall(function()
                    return remote:InvokeServer("Save", jsonStr)
                end)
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

        table.sort(entries, function(a, b)
            return a.v > b.v
        end)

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

        table.sort(entries, function(a, b)
            return a.weight > b.weight
        end)

        local out = {}
        for i = 1, math.min(#entries, limit) do
            out[entries[i].key] = entries[i].data
        end
        return out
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
        if type(data) ~= "table" then
            return false, "Geçersiz veri formatı"
        end
        if data.SchemaVersion and data.SchemaVersion ~= 1 and data.SchemaVersion ~= PERSIST_CONFIG.SchemaVersion then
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

        local prunedZones = DetectiveAI.DecayAllZones()
        local prunedFeatures = DetectiveAI.DecayAllFeatures()

        return true, string.format(
            "%d imza, %d oda yüklendi (%d oda / %d özellik budandı)",
            loadedSignatures,
            loadedZones,
            prunedZones,
            prunedFeatures
        )
    end

    function DetectiveAI.DeserializeMemory(rawJson)
        if type(rawJson) ~= "string" or #rawJson < 2 then
            return false, "Boş JSON"
        end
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
        if not jsonStr then
            return false, "JSON üretilemedi"
        end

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
        if not rawJson then
            return false, "Önceki oturum kaydı yok"
        end

        local ok, msg = DetectiveAI.DeserializeMemory(rawJson)
        if ok and typeof(updateUIStatus) == "function" then
            updateUIStatus("AI Hafıza: " .. msg)
        end
        return ok, msg
    end

    -- Özellik Pekiştirme (Tek Noktadan Decay + Otomatik Kayıt)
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

    -- Oda Ziyaret Kaydı (Decay + Komşulara Isı Yayılımı + Otomatik Kayıt)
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

    -- Yaşlandırma Duyarlı Aday Skorlayıcı
    function DetectiveAI.ScoreCandidate(rootObj, anchorPart, promptObj)
        if not rootObj or not anchorPart then
            return -999, "Geçersiz nesne"
        end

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

    -- Dinamik Profilli & Isı Yayılımlı UCB1 Devriye Seçici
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

            local finalScore = (hitRate * 1.2)
                + ucbBonus
                + stalenessBonus
                + densityBonus
                + customBonus
                + spatialBonus
                + boatRouteBonus
                - distPenalty
                - recentCooldownPenalty

            if finalScore > bestScore then
                bestScore = finalScore
                bestZone = zone
            end
        end

        return bestZone, bestScore
    end

    -- Birleşik Canlı İzleyici
    function DetectiveAI.StartLiveWatcher()
        if State.AI.WatcherConn then
            State.AI.WatcherConn:Disconnect()
            State.AI.WatcherConn = nil
        end
        if State.AI.WatcherRemoveConn then
            State.AI.WatcherRemoveConn:Disconnect()
            State.AI.WatcherRemoveConn = nil
        end

        State.AI.WatcherConn = Workspace.DescendantAdded:Connect(function(desc)
            if not isInteractableClass(desc) then return end

            task.defer(function()
                if not desc or not desc.Parent or isPlayerCharacterDescendant(desc) then return end
                State.AI.InteractiveRegistry[desc] = true

                if desc:IsA("ProximityPrompt") and isDepositPrompt(desc, true) then return end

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

    -- Temiz Kapatma Yardımcıları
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
-- 6. PART 1: TEK GEÇİŞLİ ODA TARAMA & AI ÖĞRENME MOTORU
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

        -- Komşu odalar grafını güncelle (Spatial Diffusion)
        State.AI.ZoneGraphVersion = (State.AI.ZoneGraphVersion or 0) + 1
        DetectiveAI.RebuildZoneNeighbors()

        DetectiveAI.StartLiveWatcher()

        local boatInfo = scanAndMemorizeBoatDeposit()
        local boatTag = "Tekne: Taranıyor"
        if BoatMemory and BoatMemory.ManualLocked then
            boatTag = "Tekne: Kayıtlı"
        elseif boatInfo then
            boatTag = (BoatMemory and BoatMemory.Verified) and "Tekne: Doğrulandı" or "Tekne: Hazır"
        end

        if typeof(updateUIZone) == "function" then
            updateUIZone(string.format("%d Oda (AI Aktif) | %s", #State.PatrolZones, boatTag))
        end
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
        if typeof(updateUIStatus) == "function" then
            updateUIStatus("30 stud yakında öğrenilecek nesne bulunamadı.")
        end
        return
    end

    local candidates = {}
    local seenRoots = {}
    local inspectedModels = {}
    local genericNames = CONFIG.GenericObjectNames or {}

    local function evaluateInteractive(desc)
        if not isInteractableClass(desc) then return end
        if isPlayerCharacterDescendant(desc) then return end
        if desc:IsA("ProximityPrompt") and isDepositPrompt(desc, true) then return end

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

        if matchesKeyword(combined, CONFIG.BoatNames) then
            return
        end

        local dir = dist > 0.01 and (offset / dist) or camLook
        local lookDot = camLook:Dot(dir)

        local isSoftTrap = matchesKeyword(combined, AI_CONFIG.SoftTrapKeywords)
        if isSoftTrap and not (dist <= 5 and lookDot >= 0.85) then
            return
        end

        seenRoots[rootObj] = true

        local gazeBonus = lookDot > 0.45 and (lookDot * 9) or 0
        local rankMetric = dist - gazeBonus

        table.insert(candidates, {
            Root = rootObj,
            Anchor = anchorPart,
            Prompt = desc:IsA("ProximityPrompt") and desc or nil,
            Position = cf.Position,
            Distance = dist,
            LookDot = lookDot,
            RankMetric = rankMetric,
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
        if typeof(updateUIStatus) == "function" then
            updateUIStatus("30 stud yakında öğrenilecek geçerli kanıt bulunamadı.")
        end
        return
    end

    table.sort(candidates, function(a, b)
        return a.RankMetric < b.RankMetric
    end)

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

    if typeof(updateUIStatus) == "function" then
        updateUIStatus(string.format("AI Öğrendi: %s (Mesh: %d)", table.concat(learnedNamesList, ", "), meshCount))
    end
end

-- ==========================================
-- 7. PART 2: KANIT DEĞERLENDİRME, TARAMA VE TOPLAMA
-- ==========================================
local function evaluateEvidenceCandidate(interactObj)
    if not interactObj or not interactObj.Parent then
        return nil, nil
    end

    if interactObj:IsA("ProximityPrompt") then
        if not interactObj.Enabled or isDepositPrompt(interactObj, true) then
            return nil, nil
        end
    elseif interactObj:IsA("ClickDetector") then
        if interactObj.MaxActivationDistance <= 0 then
            return nil, nil
        end
    end

    local rootTarget, anchorPart = resolveEvidenceRoot(interactObj)
    if not rootTarget or not anchorPart then
        return nil, nil
    end

    if interactObj:IsA("TouchTransmitter") and anchorPart:IsA("BasePart") and not anchorPart.CanTouch then
        return nil, nil
    end

    if DetectiveAI.IsTempBlacklisted(rootTarget) or State.CollectedCache[rootTarget] then
        return nil, nil
    end

    if anchorPart:IsA("Seat") or anchorPart:IsA("VehicleSeat") then
        return nil, nil
    end

    if not isPartOrModelVisible(rootTarget, interactObj) then
        return nil, nil
    end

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
    if aiScore <= -200 then
        return nil, nil
    end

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
        local combinedScore = math.max(aiScore + 30, 35)
        return rootTarget, anchorPart, 2, combinedScore, "ToplamaFiili"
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
                        aiScore or 40,
                        priority or 2,
                        cf.Position,
                        refPos,
                        desc,
                        isLive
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
    if not interact or not interact.Parent then
        return false
    end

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
            if not newParent then
                markVerified("ObjectRemoved")
            end
        end))
        table.insert(connections, interact.AncestryChanged:Connect(function(_, newParent)
            if not newParent then
                markVerified("InteractRemoved")
            end
        end))
        if interact:IsA("ProximityPrompt") then
            table.insert(connections, interact.Triggered:Connect(function(triggerPlayer)
                if not LocalPlayer or triggerPlayer == LocalPlayer then
                    markVerified("PromptTriggered")
                end
            end))
            table.insert(connections, interact:GetPropertyChangedSignal("Enabled"):Connect(function()
                if not interact.Enabled then
                    markVerified("PromptDisabled")
                end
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
            if checkVerifiedNow() then
                return true
            end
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
            pcall(function()
                fireproximityprompt(interact)
            end)
            if waitForVerification(SCAN_CONFIG.PrimaryTriggerWait) then
                stats.FireSuccess += 1
                return true
            end
            stats.FireFail += 1
            return false
        end

        local function tryHoldPrompt()
            if not interact.Parent or not interact.Enabled then return false end
            pcall(function()
                interact:InputHoldBegin()
            end)

            local holdWait = holdTime > 0 and (holdTime + 0.14) or 0.12
            local earlyOk = waitForVerification(holdWait)

            pcall(function()
                interact:InputHoldEnd()
            end)

            if earlyOk or waitForVerification(0.22) then
                stats.HoldSuccess += 1
                return true
            end
            stats.HoldFail += 1
            return false
        end

        if preferFireFirst then
            if not tryFirePrompt() then
                tryHoldPrompt()
            end
        else
            if not tryHoldPrompt() then
                tryFirePrompt()
            end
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
                if rootPart and rootPart.Parent then
                    rootPart.CFrame = savedCF
                end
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
-- 8. OTURUM AÇILIŞI: TEK SEFERLİK AI HAFIZA YÜKLEME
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
-- BUTON BAĞLANTILARI
-- ==========================================
table.insert(State.Connections, MinBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = false
end))

table.insert(State.Connections, CloseBtn.MouseButton1Click:Connect(function()
    genv.AutoDetective = false
    if State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end
    State.IsMovingOrInteracting = false
    restoreCharacterCollision()
    if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
    ScreenGui:Destroy()
end))

table.insert(State.Connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and input.KeyCode == Enum.KeyCode.RightControl then
        MainFrame.Visible = not MainFrame.Visible
    end
end))

table.insert(State.Connections, GoBoatBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        depositEvidenceAtBoat()
    end)
end))

table.insert(State.Connections, SaveBoatBtn.MouseButton1Click:Connect(function()
    sealManualBoatDepositPoint()
end))

table.insert(State.Connections, MinusBtn.MouseButton1Click:Connect(function()
    updateUICounter(math.max(0, State.CurrentCollected - 1))
end))

table.insert(State.Connections, PlusBtn.MouseButton1Click:Connect(function()
    updateUICounter(State.CurrentCollected + 1)
    if State.CurrentCollected >= CONFIG.TargetEvidenceCount then
        task.spawn(function()
            depositEvidenceAtBoat()
        end)
    end
end))

table.insert(State.Connections, NoclipBtn.MouseButton1Click:Connect(function()
    CONFIG.NoclipOnMove = not CONFIG.NoclipOnMove
    if not CONFIG.NoclipOnMove then
        restoreCharacterCollision()
    end
    NoclipBtn.Text = CONFIG.NoclipOnMove and "Noclip: AÇIK" or "Noclip: KAPALI"
    NoclipBtn.BackgroundColor3 = CONFIG.NoclipOnMove and Color3.fromRGB(46, 145, 95) or Color3.fromRGB(120, 55, 65)
end))

table.insert(State.Connections, ModeBtn.MouseButton1Click:Connect(function()
    if CONFIG.MovementMode == "Tween" then
        CONFIG.MovementMode = "Teleport"
        ModeBtn.Text = "Hareket: Teleport"
    else
        CONFIG.MovementMode = "Tween"
        ModeBtn.Text = "Hareket: Tween (Akıcı)"
    end
end))

table.insert(State.Connections, AddZoneBtn.MouseButton1Click:Connect(function()
    local _, rootPart = getCharacterParts()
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

table.insert(State.Connections, LearnBtn.MouseButton1Click:Connect(function()
    learnNearbyEvidences()
end))

table.insert(State.Connections, RebuildZonesBtn.MouseButton1Click:Connect(function()
    if not BoatMemory.ManualLocked then
        BoatMemory.DepositPrompt = nil
        BoatMemory.DepositPart = nil
        BoatMemory.DepositTouchPart = nil
        BoatMemory.DepositCFrame = nil
        BoatMemory.RelativeOffset = nil
        BoatMemory.Verified = false
    end
    table.clear(State.TempBlacklist)
    table.clear(State.CollectedCache)
    State.CurrentZoneIndex = 1
    buildPatrolZones()
    if BoatMemory.ManualLocked then
        updateUIStatus("Odalar tarandı (Kayıtlı tekne noktası korundu).")
    else
        updateUIStatus("Oda listesi ve tekne hafızası yenilendi!")
    end
end))

table.insert(State.Connections, CooldownBtn.MouseButton1Click:Connect(function()
    State.CooldownEngine.Start()
end))

table.insert(State.Connections, SaveElevatorBtn.MouseButton1Click:Connect(function()
    State.CooldownEngine.SaveCurrentElevatorPoint()
end))

table.insert(State.Connections, ToggleBtn.MouseButton1Click:Connect(function()
    if State.CooldownRefreshing and State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end

    genv.AutoDetective = not genv.AutoDetective
    if genv.AutoDetective then
        ToggleBtn.Text = "DURDUR"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
        updateUIStatus("Çalışıyor...")
        if #State.PatrolZones == 0 then
            buildPatrolZones()
        end

        if not State.LoopRunning then
            State.LoopRunning = true
            task.spawn(function()
                while genv.AutoDetective do
                    syncBackpackGuiCounter()

                    if State.CurrentCollected >= CONFIG.TargetEvidenceCount then
                        depositEvidenceAtBoat()
                        task.wait(1)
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
                    task.wait(0.15)
                end

                State.LoopRunning = false
                State.IsMovingOrInteracting = false
                restoreCharacterCollision()
                if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
                ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
                ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
                updateUIStatus("Durduruldu.")
            end)
        end
    else
        State.IsMovingOrInteracting = false
        restoreCharacterCollision()
        if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
        ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
        updateUIStatus("Durduruldu.")
    end
end))

genv.DetectiveCleanup = function()
    genv.AutoDetective = false
    if State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end
    State.IsMovingOrInteracting = false
    restoreCharacterCollision()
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

- ==========================================
-- BUTON BAĞLANTILARI
-- ==========================================
table.insert(State.Connections, MinBtn.MouseButton1Click:Connect(function()
    MainFrame.Visible = false
end))

table.insert(State.Connections, CloseBtn.MouseButton1Click:Connect(function()
    genv.AutoDetective = false
    if State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end
    State.IsMovingOrInteracting = false
    restoreCharacterCollision()
    if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
    ScreenGui:Destroy()
end))

table.insert(State.Connections, UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if not gameProcessed and input.KeyCode == Enum.KeyCode.RightControl then
        MainFrame.Visible = not MainFrame.Visible
    end
end))

table.insert(State.Connections, GoBoatBtn.MouseButton1Click:Connect(function()
    task.spawn(function()
        depositEvidenceAtBoat()
    end)
end))

table.insert(State.Connections, SaveBoatBtn.MouseButton1Click:Connect(function()
    sealManualBoatDepositPoint()
end))

table.insert(State.Connections, MinusBtn.MouseButton1Click:Connect(function()
    updateUICounter(math.max(0, State.CurrentCollected - 1))
end))

table.insert(State.Connections, PlusBtn.MouseButton1Click:Connect(function()
    updateUICounter(State.CurrentCollected + 1)
    if State.CurrentCollected >= CONFIG.TargetEvidenceCount then
        task.spawn(function()
            depositEvidenceAtBoat()
        end)
    end
end))

table.insert(State.Connections, NoclipBtn.MouseButton1Click:Connect(function()
    CONFIG.NoclipOnMove = not CONFIG.NoclipOnMove
    if not CONFIG.NoclipOnMove then
        restoreCharacterCollision()
    end
    NoclipBtn.Text = CONFIG.NoclipOnMove and "Noclip: AÇIK" or "Noclip: KAPALI"
    NoclipBtn.BackgroundColor3 = CONFIG.NoclipOnMove and Color3.fromRGB(46, 145, 95) or Color3.fromRGB(120, 55, 65)
end))

table.insert(State.Connections, ModeBtn.MouseButton1Click:Connect(function()
    if CONFIG.MovementMode == "Tween" then
        CONFIG.MovementMode = "Teleport"
        ModeBtn.Text = "Hareket: Teleport"
    else
        CONFIG.MovementMode = "Tween"
        ModeBtn.Text = "Hareket: Tween (Akıcı)"
    end
end))

table.insert(State.Connections, AddZoneBtn.MouseButton1Click:Connect(function()
    local _, rootPart = getCharacterParts()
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

table.insert(State.Connections, LearnBtn.MouseButton1Click:Connect(function()
    learnNearbyEvidences()
end))

table.insert(State.Connections, RebuildZonesBtn.MouseButton1Click:Connect(function()
    if not BoatMemory.ManualLocked then
        BoatMemory.DepositPrompt = nil
        BoatMemory.DepositPart = nil
        BoatMemory.DepositTouchPart = nil
        BoatMemory.DepositCFrame = nil
        BoatMemory.RelativeOffset = nil
        BoatMemory.Verified = false
    end
    table.clear(State.TempBlacklist)
    table.clear(State.CollectedCache)
    State.CurrentZoneIndex = 1
    buildPatrolZones()
    if BoatMemory.ManualLocked then
        updateUIStatus("Odalar tarandı (Kayıtlı tekne noktası korundu).")
    else
        updateUIStatus("Oda listesi ve tekne hafızası yenilendi!")
    end
end))

table.insert(State.Connections, CooldownBtn.MouseButton1Click:Connect(function()
    State.CooldownEngine.Start()
end))

table.insert(State.Connections, SaveElevatorBtn.MouseButton1Click:Connect(function()
    State.CooldownEngine.SaveCurrentElevatorPoint()
end))

table.insert(State.Connections, ToggleBtn.MouseButton1Click:Connect(function()
    if State.CooldownRefreshing and State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end

    genv.AutoDetective = not genv.AutoDetective
    if genv.AutoDetective then
        ToggleBtn.Text = "DURDUR"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(205, 55, 75)
        updateUIStatus("Çalışıyor...")
        if #State.PatrolZones == 0 then
            buildPatrolZones()
        end

        if not State.LoopRunning then
            State.LoopRunning = true
            task.spawn(function()
                while genv.AutoDetective do
                    syncBackpackGuiCounter()

                    if State.CurrentCollected >= CONFIG.TargetEvidenceCount then
                        depositEvidenceAtBoat()
                        task.wait(1)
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
                    task.wait(0.15)
                end

                State.LoopRunning = false
                State.IsMovingOrInteracting = false
                restoreCharacterCollision()
                if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
                ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
                ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
                updateUIStatus("Durduruldu.")
            end)
        end
    else
        State.IsMovingOrInteracting = false
        restoreCharacterCollision()
        if State.ActiveTween then pcall(function() State.ActiveTween:Cancel() end) end
        ToggleBtn.Text = "BÖLGE DEVRİYESİ VE TOPLAMAYI BAŞLAT"
        ToggleBtn.BackgroundColor3 = Color3.fromRGB(46, 170, 95)
        updateUIStatus("Durduruldu.")
    end
end))

genv.DetectiveCleanup = function()
    genv.AutoDetective = false
    if State.CooldownEngine and State.CooldownEngine.Stop then
        State.CooldownEngine.Stop(nil)
    end
    State.IsMovingOrInteracting = false
    restoreCharacterCollision()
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
