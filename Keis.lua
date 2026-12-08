-- Luau, Roblox executor, client-side
-- Цель: Grow a Space Garden — автономный exploit-suite (Recon → Analyze → Exploit)
-- Зависимости: Rayfield, executor с hookmetamethod / writefile (опционально)
-- ВНИМАНИЕ: серверная валидация Space Garden реальна. Тестируй на твинке.

local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Players     = game:GetService("Players")
local RS          = game:GetService("ReplicatedStorage")
local RF          = game:GetService("ReplicatedFirst")
local WS          = game:GetService("Workspace")
local RunService  = game:GetService("RunService")
local LP          = Players.LocalPlayer

-- ═══════════════════════════════════════════════════════════
-- SECTION 1: ИНФРАСТРУКТУРА
-- ═══════════════════════════════════════════════════════════

local LogLines = {}
local LogBox, StatusBox, ProgressLabel

local function Log(level, msg)
    local line = ("[%s][%s] %s"):format(os.date("%H:%M:%S"), level, tostring(msg))
    table.insert(LogLines, 1, line)
    if #LogLines > 300 then table.remove(LogLines) end
    if LogBox then pcall(function() LogBox:Set(LogLines) end) end
    print("[Kaisar] " .. line)
end
local function Info(m)  Log("OK",   m) end
local function WarnL(m) Log("WARN", m) end
local function Err(m)   Log("ERR",  m) end

local function Try(fn, label)
    local ok, res = pcall(fn)
    if ok then return res end
    Err((label or "call") .. " -> " .. tostring(res))
    return nil
end

local function serialize(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "string"  then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if v == nil then return "nil" end
    if typeof and typeof(v) == "Instance" then
        return "<Instance "..v:GetFullName().." ("..v.ClassName..")>"
    end
    if t == "table" then
        if depth > 3 then return "{...}" end
        local parts = {}
        for k, val in pairs(v) do
            table.insert(parts, ("[%s]=%s"):format(serialize(k, depth+1), serialize(val, depth+1)))
        end
        return "{"..table.concat(parts, ", ").."}"
    end
    if t == "function" then return "<fn>" end
    if t == "userdata" then return "<ud>" end
    return "<"..t..">"
end

-- ═══════════════════════════════════════════════════════════
-- SECTION 2: STATE + RECON
-- ═══════════════════════════════════════════════════════════

local State = {
    Executor    = (identifyexecutor and identifyexecutor()) or "?",
    GameEvents  = nil,
    AllRemotes  = {},   -- [{name, class, path, obj}]
    KeyRemotes  = {},   -- name → Instance | false
    Captured    = {},   -- лог живых FireServer
    Capturing   = false,
    Patterns    = {},   -- name -> {remote=..., args={...}} — шаблоны для replay
    ReconDone   = false,
}

local KEY_REMOTE_NAMES = {
    "SeedPackGiverEvent","Sell_Item","Sell_Inventory","Plant_RE",
    "BuyPetEgg","BuySeedStock","BuyGearStock","Harvest_RE","Water_RE",
}

local function scanAllRemotes()
    State.AllRemotes = {}
    for _, root in ipairs({RS, RF, WS, LP}) do
        if root then
            local descendants = Try(function() return root:GetDescendants() end, "GetDescendants "..root.Name)
            if descendants then
                for _, obj in ipairs(descendants) do
                    if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                        table.insert(State.AllRemotes, {
                            name = obj.Name,
                            class = obj.ClassName,
                            path = obj:GetFullName(),
                            obj = obj,
                        })
                    end
                end
            end
        end
    end
    Info(("Ремоутов найдено: %d"):format(#State.AllRemotes))
end

local function checkKeyRemotes()
    State.KeyRemotes = {}
    local ge = Try(function() return RS:WaitForChild("GameEvents", 5) end, "WaitForChild GameEvents")
    State.GameEvents = ge
    if not ge then
        WarnL("GameEvents не найден — ключевые ремоуты проверяются по всему RS")
    end
    for _, name in ipairs(KEY_REMOTE_NAMES) do
        local found = nil
        if ge then found = ge:FindFirstChild(name) end
        if not found then
            for _, entry in ipairs(State.AllRemotes) do
                if entry.name == name then found = entry.obj; break end
            end
        end
        State.KeyRemotes[name] = found or false
    end
    local ok_count = 0
    for _, v in pairs(State.KeyRemotes) do if v then ok_count += 1 end end
    Info(("Ключевых ремоутов: %d/%d"):format(ok_count, #KEY_REMOTE_NAMES))
end

local function getHeldTool()
    local char = LP.Character
    if not char then return nil end
    for _, obj in ipairs(char:GetChildren()) do
        if obj:IsA("Tool") then return obj end
    end
    return nil
end

local function getBackpack()
    return LP:FindFirstChildOfClass("Backpack")
end

local function getHumanoid()
    local char = LP.Character
    if not char then return nil end
    return char:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
    local char = LP.Character
    if not char then return nil end
    return char:FindFirstChild("HumanoidRootPart")
end

-- ═══════════════════════════════════════════════════════════
-- SECTION 3: ПЕРЕХВАТ ВЫЗОВОВ (для автопаттернов)
-- ═══════════════════════════════════════════════════════════

local CaptureInstalled = false

local function installCapture()
    if CaptureInstalled or getgenv().KaisarCapInstalled then
        CaptureInstalled = true
        return true
    end
    if type(hookmetamethod) ~= "function" then
        Err("hookmetamethod недоступен — перехват невозможен")
        return false
    end
    local ok, err = pcall(function()
        local oldNameCall
        oldNameCall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if State.Capturing and (method == "FireServer" or method == "InvokeServer") then
                local okName, name = pcall(function() return self:GetFullName() end)
                local args = { ... }
                local serialized = {}
                for i = 1, #args do serialized[i] = args[i] end

                table.insert(State.Captured, {
                    time = os.date("%H:%M:%S"),
                    method = method,
                    remote = okName and name or "?",
                    args = serialized,
                    args_str = (function()
                        local parts = {}
                        for i = 1, #serialized do parts[i] = serialize(serialized[i]) end
                        return table.concat(parts, ", ")
                    end)(),
                    remote_obj = self,
                })
                if LogBox and #State.Captured % 3 == 0 then
                    local shown = {}
                    local from = math.max(1, #State.Captured - 20)
                    for i = from, #State.Captured do
                        table.insert(shown, ("[%s] %s(%s)"):format(
                            State.Captured[i].time,
                            State.Captured[i].remote,
                            State.Captured[i].args_str
                        ))
                    end
                    pcall(function() LogBox:Set(shown) end)
                end
            end
            return oldNameCall(self, ...)
        end)
    end)
    if ok then
        CaptureInstalled = true
        getgenv().KaisarCapInstalled = true
        Info("Перехватчик установлен")
        return true
    else
        Err("hookmetamethod: "..tostring(err))
        return false
    end
end

-- ═══════════════════════════════════════════════════════════
-- SECTION 4: АНАЛИЗ
-- ═══════════════════════════════════════════════════════════

local Analysis = {
    SpeedHack     = true,
    JumpHack      = true,
    Noclip        = true,
    Fly           = true,
    Teleport      = true,
    ToolDupe      = false,
    ServerDupe    = false,
    AutoFarmReplay = false,
}

local function runAnalysis()
    Info("=== ФАЗА АНАЛИЗА ===")
    Analysis.ToolDupe   = (getHeldTool() ~= nil) or (getBackpack() ~= nil)
    Analysis.ServerDupe = State.KeyRemotes["SeedPackGiverEvent"] ~= false
                         or State.KeyRemotes["Sell_Item"] ~= false
    Analysis.AutoFarmReplay = (#State.Captured > 0)

    Info("SpeedHack / JumpHack / Noclip / Fly / Teleport: ВСЕГДА доступны")
    Info("ToolDupe: "..(Analysis.ToolDupe and "OK" or "нет Tool/Backpack"))
    Info("ServerDupe: "..(Analysis.ServerDupe and "OK" or "ключевые ремоуты не найдены"))
    Info("AutoFarmReplay: "..(Analysis.AutoFarmReplay and ("OK, шаблонов: "..#State.Captured) or "нет захваченных вызовов — поиграй с записью"))
    State.ReconDone = true
end

-- ═══════════════════════════════════════════════════════════
-- SECTION 5: МОДУЛИ ЭКСПЛОИТОВ
-- ═══════════════════════════════════════════════════════════

-- ─── 5.1 SPEED ───
local Speed = { enabled = false, value = 32, conn = nil }

local function setSpeedHack(on, value)
    Speed.enabled = on
    if value then Speed.value = value end
    if Speed.conn then Speed.conn:Disconnect(); Speed.conn = nil end
    if not on then
        local h = getHumanoid()
        if h then h.WalkSpeed = 16 end
        Info("Speedhack выключен")
        return
    end
    Speed.conn = RunService.Heartbeat:Connect(function()
        local h = getHumanoid()
        if h then h.WalkSpeed = Speed.value end
    end)
    Info("Speedhack включён @ "..Speed.value)
end

-- ─── 5.2 JUMP ───
local Jump = { enabled = false, value = 100, conn = nil }

local function setJumpHack(on, value)
    Jump.enabled = on
    if value then Jump.value = value end
    if Jump.conn then Jump.conn:Disconnect(); Jump.conn = nil end
    if not on then
        local h = getHumanoid()
        if h then h.JumpPower = 50; h.UseJumpPower = true end
        Info("Jumphack выключен")
        return
    end
    Jump.conn = RunService.Heartbeat:Connect(function()
        local h = getHumanoid()
        if h then h.UseJumpPower = true; h.JumpPower = Jump.value end
    end)
    Info("Jumphack включён @ "..Jump.value)
end

-- ─── 5.3 NOCLIP ───
local Noclip = { enabled = false, conn = nil }

local function setNoclip(on)
    Noclip.enabled = on
    if Noclip.conn then Noclip.conn:Disconnect(); Noclip.conn = nil end
    if not on then Info("Noclip выключен"); return end
    Noclip.conn = RunService.Stepped:Connect(function()
        local char = LP.Character
        if not char then return end
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
        end
    end)
    Info("Noclip включён")
end

-- ─── 5.4 FLY ───
local Fly = { enabled = false, conn = nil, speed = 60, bodyGyro = nil, bodyVel = nil }

local function setFly(on)
    Fly.enabled = on
    local root = getRoot()
    if not root then WarnL("Fly: нет HumanoidRootPart"); return end
    if Fly.conn then Fly.conn:Disconnect(); Fly.conn = nil end
    if Fly.bodyVel then pcall(function() Fly.bodyVel:Destroy() end); Fly.bodyVel = nil end
    if Fly.bodyGyro then pcall(function() Fly.bodyGyro:Destroy() end); Fly.bodyGyro = nil end

    if not on then
        local h = getHumanoid()
        if h then h.PlatformStand = false end
        Info("Fly выключен")
        return
    end

    local h = getHumanoid()
    if h then h.PlatformStand = true end

    Fly.bodyVel = Instance.new("BodyVelocity")
    Fly.bodyVel.Velocity = Vector3.zero
    Fly.bodyVel.MaxForce = Vector3.new(1e6, 1e6, 1e6)
    Fly.bodyVel.Parent = root

    Fly.bodyGyro = Instance.new("BodyGyro")
    Fly.bodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
    Fly.bodyGyro.CFrame = root.CFrame
    Fly.bodyGyro.Parent = root

    local UIS = game:GetService("UserInputService")
    local cam = workspace.CurrentCamera
    Fly.conn = RunService.RenderStepped:Connect(function()
        if not Fly.enabled then return end
        local dir = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) then dir += cam.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.S) then dir -= cam.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.yAxis end
        if dir.Magnitude > 0 then dir = dir.Unit end
        Fly.bodyVel.Velocity = dir * Fly.speed
        Fly.bodyGyro.CFrame = cam.CFrame
    end)
    Info("Fly включён (WASD + Space/Ctrl)")
end

-- ─── 5.5 TELEPORT ───
local function teleportTo(x, y, z)
    local root = getRoot()
    if not root then WarnL("Teleport: нет корня"); return end
    root.CFrame = CFrame.new(x, y, z)
    Info(("Teleport -> (%.1f, %.1f, %.1f)"):format(x, y, z))
end

local function teleportToPlayer(name)
    local plr = Players:FindFirstChild(name)
    if not plr or not plr.Character then WarnL("Игрок не найден: "..name); return end
    local tRoot = plr.Character:FindFirstChild("HumanoidRootPart")
    if not tRoot then WarnL("У цели нет корня"); return end
    teleportTo(tRoot.Position.X, tRoot.Position.Y, tRoot.Position.Z)
end

-- ─── 5.6 TOOL CLONE DUPE ───
local function toolCloneDupe()
    local held = getHeldTool()
    if not held then WarnL("Tool dupe: в руке пусто"); return end
    local bp = getBackpack()
    if not bp then WarnL("Backpack нет"); return end
    local ok, clone = pcall(function() return held:Clone() end)
    if not ok or not clone then Err("Clone: "..tostring(clone)); return end
    clone.Parent = bp
    Info("Tool клон -> Backpack: "..clone.Name)
end

-- ─── 5.7 SERVER DUPE (SeedPackGiver / Sell) ───
local function serverDupeSeed(iterations, delay)
    local remote = State.KeyRemotes["SeedPackGiverEvent"]
    if not remote then WarnL("SeedPackGiverEvent не найден"); return end
    local held = getHeldTool()
    if not held then WarnL("Server dupe: в руке пусто"); return end

    Info(("Серверный дюп '%s' x%d delay=%.2f"):format(held.Name, iterations, delay))
    task.spawn(function()
        for i = 1, iterations do
            pcall(function() remote:FireServer("SubmitHeldPlant") end)
            task.wait(delay)
        end
        Info("Серверный дюп завершён: "..iterations)
    end)
end

local function serverDupeDoubleSell(delay)
    local remote = State.KeyRemotes["Sell_Item"]
    if not remote then WarnL("Sell_Item не найден"); return end
    local held = getHeldTool()
    if not held then WarnL("Double sell: в руке пусто"); return end
    delay = delay or 0.03
    pcall(function() remote:FireServer(held) end)
    task.wait(delay)
    pcall(function() remote:FireServer(held) end)
    Info("Двойной Sell_Item отправлен")
end

-- ─── 5.8 AUTO-FARM (replay captured) ───
local AutoFarm = { enabled = false, loopThread = nil, delay = 0.3 }

local function getPatternByRemote(remote_substr)
    for i = #State.Captured, 1, -1 do
        local c = State.Captured[i]
        if string.find(string.lower(c.remote), string.lower(remote_substr), 1, true) then
            return c
        end
    end
    return nil
end

local function startAutoFarm()
    AutoFarm.enabled = true
    AutoFarm.loopThread = task.spawn(function()
        while AutoFarm.enabled do
            local ok, err = pcall(function()
                -- Пытаемся реплеить захваченные шаблоны продажи
                local sellPattern = getPatternByRemote("Sell_Inventory")
                                  or getPatternByRemote("Sell_Item")
                if sellPattern and sellPattern.remote_obj then
                    local args = {}
                    for i = 1, #sellPattern.args do args[i] = sellPattern.args[i] end
                    sellPattern.remote_obj:FireServer(table.unpack(args))
                end
            end)
            if not ok then WarnL("AutoFarm Sell: "..tostring(err)) end
            task.wait(AutoFarm.delay)
        end
    end)
    Info("AutoFarm включён (replay Sell_Inventory/Sell_Item)")
end

local function stopAutoFarm()
    AutoFarm.enabled = false
    Info("AutoFarm выключен")
end

-- ═══════════════════════════════════════════════════════════
-- SECTION 6: RECON-ФАЗА С ПРОГРЕССОМ
-- ═══════════════════════════════════════════════════════════

local function setProgress(pct, label)
    if ProgressLabel then
        pcall(function() ProgressLabel:Set(label or ("Прогресс: "..math.floor(pct).."%")) end)
    end
end

local function fullReconAndAnalyze()
    Info("=== НАЧАЛО RECON ===")
    setProgress(10, "Скан сервисов...")

    setProgress(25, "Скан ремоутов...")
    scanAllRemotes()

    setProgress(50, "Проверка ключевых...")
    checkKeyRemotes()

    setProgress(75, "Установка перехватчика...")
    installCapture()

    setProgress(90, "Анализ...")
    runAnalysis()

    setProgress(100, "Recon завершён")
    Info("=== RECON ЗАВЕРШЁН ===")
end

-- ═══════════════════════════════════════════════════════════
-- SECTION 7: GUI
-- ═══════════════════════════════════════════════════════════

local Window = Rayfield:CreateWindow({
    Name = "Kaisar | Space Garden Suite",
    LoadingTitle = "Загрузка...",
    LoadingSubtitle = "by Kaisar",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

local TabRecon  = Window:CreateTab("Разведка",  nil)
local TabMove   = Window:CreateTab("Движение",  nil)
local TabDupe   = Window:CreateTab("Дюп",       nil)
local TabFarm   = Window:CreateTab("Автофарм",  nil)
local TabCap    = Window:CreateTab("Захват",    nil)
local TabLog    = Window:CreateTab("Лог",       nil)

-- ─── Recon tab ───
ProgressLabel = TabRecon:CreateParagraph({
    Title = "Статус",
    Content = { "Нажми «Авто-анализ»" },
})

TabRecon:CreateButton({
    Name = "▶ АВТО-АНАЛИЗ (Recon + Analysis)",
    Callback = fullReconAndAnalyze,
})

TabRecon:CreateButton({
    Name = "▶ Сканировать ремоуты (список)",
    Callback = function()
        scanAllRemotes()
        for _, e in ipairs(State.AllRemotes) do
            Info(e.class.." | "..e.path)
        end
    end,
})

TabRecon:CreateButton({
    Name = "▶ Проверить ключевые ремоуты Space Garden",
    Callback = checkKeyRemotes,
})

-- ─── Movement tab ───
TabMove:CreateSection("Speed")
local speedValue = TabMove:CreateSlider({
    Name = "WalkSpeed", Range = {16, 300}, Increment = 1, CurrentValue = 32, Suffix = "", Flag = "ss",
})
TabMove:CreateToggle({
    Name = "Speedhack", CurrentValue = false, Flag = "spOn",
    Callback = function(on) setSpeedHack(on, speedValue.Value) end,
})

TabMove:CreateSection("Jump")
local jumpValue = TabMove:CreateSlider({
    Name = "JumpPower", Range = {50, 500}, Increment = 5, CurrentValue = 100, Suffix = "", Flag = "js",
})
TabMove:CreateToggle({
    Name = "Jumphack", CurrentValue = false, Flag = "jpOn",
    Callback = function(on) setJumpHack(on, jumpValue.Value) end,
})

TabMove:CreateSection("Noclip / Fly")
TabMove:CreateToggle({
    Name = "Noclip", CurrentValue = false, Flag = "noclip",
    Callback = function(on) setNoclip(on) end,
})
TabMove:CreateToggle({
    Name = "Fly (WASD + Space/Ctrl)", CurrentValue = false, Flag = "fly",
    Callback = function(on) setFly(on) end,
})

TabMove:CreateSection("Teleport")
local tpX = TabMove:CreateInput({ Name = "X", PlaceholderText = "0", CurrentValue = "0", RemoveTextAfterFocusLost = false })
local tpY = TabMove:CreateInput({ Name = "Y", PlaceholderText = "0", CurrentValue = "0", RemoveTextAfterFocusLost = false })
local tpZ = TabMove:CreateInput({ Name = "Z", PlaceholderText = "0", CurrentValue = "0", RemoveTextAfterFocusLost = false })
TabMove:CreateButton({
    Name = "▶ Телепорт на координаты",
    Callback = function()
        local x, y, z = tonumber(tpX.Value), tonumber(tpY.Value), tonumber(tpZ.Value)
        if not (x and y and z) then WarnL("Некорректные координаты"); return end
        teleportTo(x, y, z)
    end,
})
local tpPlayer = TabMove:CreateInput({ Name = "К игроку (ник)", PlaceholderText = "Username", CurrentValue = "", RemoveTextAfterFocusLost = false })
TabMove:CreateButton({
    Name = "▶ Телепорт к игроку",
    Callback = function() teleportToPlayer(tpPlayer.Value) end,
})

-- ─── Dupe tab ───
TabDupe:CreateSection("Tool клон")
TabDupe:CreateButton({
    Name = "▶ Дюпнуть экипированное (клон в Backpack)",
    Callback = toolCloneDupe,
})

TabDupe:CreateSection("Серверный дюп")
local seedIter = TabDupe:CreateSlider({
    Name = "SeedPackGiver xN", Range = {5, 200}, Increment = 5, CurrentValue = 50, Suffix = "", Flag = "seedIter",
})
local seedDelay = TabDupe:CreateSlider({
    Name = "Задержка (сек)", Range = {0.02, 0.5}, Increment = 0.01, CurrentValue = 0.1, Suffix = "s", Flag = "seedDelay",
})
TabDupe:CreateButton({
    Name = "▶ Серверный дюп через SeedPackGiverEvent",
    Callback = function() serverDupeSeed(seedIter.Value, seedDelay.Value) end,
})

local sellDelay = TabDupe:CreateSlider({
    Name = "Двойной Sell: зазор", Range = {0.01, 0.3}, Increment = 0.01, CurrentValue = 0.03, Suffix = "s", Flag = "sellDelay",
})
TabDupe:CreateButton({
    Name = "▶ Двойной Sell_Item",
    Callback = function() serverDupeDoubleSell(sellDelay.Value) end,
})

-- ─── Farm tab ───
TabFarm:CreateSection("AutoFarm (по захваченным шаблонам)")
TabFarm:CreateParagraph({
    Title = "Как работает",
    Content = {
        "1. Перейди во вкладку «Захват», включи запись.",
        "2. Продай вручную один раз что-нибудь в игре.",
        "3. Вернись сюда — AutoFarm будет повторять тот же вызов.",
    },
})
local farmDelay = TabFarm:CreateSlider({
    Name = "Цикл (сек)", Range = {0.1, 3}, Increment = 0.1, CurrentValue = 0.3, Suffix = "s", Flag = "farmDelay",
})
TabFarm:CreateButton({
    Name = "▶ Старт AutoFarm",
    Callback = function()
        AutoFarm.delay = farmDelay.Value
        if #State.Captured == 0 then WarnL("Нет захваченных вызовов — сначала поиграй с записью"); return end
        startAutoFarm()
    end,
})
TabFarm:CreateButton({
    Name = "⏹ Стоп AutoFarm",
    Callback = stopAutoFarm,
})

-- ─── Capture tab ───
TabCap:CreateSection("Захват Remote-вызовов")
TabCap:CreateButton({
    Name = "🔴 Начать запись",
    Callback = function()
        if not installCapture() then WarnL("Перехватчик не установлен"); return end
        State.Captured = {}
        State.Capturing = true
        Info("Запись включена — поиграй руками (экип/продажа/посадка)")
    end,
})
TabCap:CreateButton({
    Name = "⏹ Остановить запись",
    Callback = function()
        State.Capturing = false
        Info(("Запись остановлена. Захвачено: %d"):format(#State.Captured))
    end,
})
TabCap:CreateButton({
    Name = "🗑 Очистить",
    Callback = function() State.Captured = {}; Info("Очищено") end,
})
TabCap:CreateButton({
    Name = "▶ Дамп захваченного в файл",
    Callback = function()
        if #State.Captured == 0 then WarnL("Пусто"); return end
        local lines = {}
        for _, c in ipairs(State.Captured) do
            table.insert(lines, ("[%s] %s :: %s(%s)"):format(c.time, c.method, c.remote, c.args_str))
        end
        local text = table.concat(lines, "\n")
        local ok = pcall(function() writefile("kaisar_captured.txt", text) end)
        if ok then Info("kaisar_captured.txt сохранён ("..#text.." байт)")
        else WarnL("writefile недоступен — вывод в консоль"); print(text) end
    end,
})

-- ─── Log tab ───
LogBox = TabLog:CreateParagraph({
    Title = "Полный лог",
    Content = { "Ожидание..." },
})

-- ═══════════════════════════════════════════════════════════
-- SECTION 8: АВТО-СТАРТ
-- ═══════════════════════════════════════════════════════════

Info("Suite загружен. Executor: "..State.Executor)
Info("Жми «АВТО-АНАЛИЗ» на вкладке Разведка")

task.spawn(function()
    task.wait(1)
    fullReconAndAnalyze()
end)
