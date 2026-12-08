-- Luau, Roblox executor, client-side
-- Цель: Grow a Space Garden — отказоустойчивый разведчик с прогрессом, статусами и полным логом
-- Зависимости: Rayfield, executor (hookmetamethod, writefile — опционально)
-- Выход: kaisar_report.txt (дамп + статусы + лог ошибок)

local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RF = game:GetService("ReplicatedFirst")
local WS = game:GetService("Workspace")
local LP = Players.LocalPlayer

-- =========================================================
-- ЛОГ (память + файл)
-- =========================================================
local LogLines = {}
local LogBox, StatusBox
local ErrorCount = 0

local function Log(level, msg)
    local stamp = os.date("%H:%M:%S")
    local line = ("[%s][%s] %s"):format(stamp, level, tostring(msg))
    table.insert(LogLines, 1, line)
    if #LogLines > 200 then table.remove(LogLines) end
    if LogBox then pcall(function() LogBox:Set(LogLines) end) end
    print("[Kaisar] " .. line)
end

local function Info(m)  Log("OK",    m) end
local function WarnL(m) Log("WARN",  m) end
local function Err(m)   ErrorCount += 1; Log("ERR", m) end

-- =========================================================
-- БЕЗОПАСНЫЙ ВЫЗОВ
-- =========================================================
local function Try(fn, errLabel)
    local ok, res = pcall(fn)
    if ok then return res end
    Err(("%s -> %s"):format(errLabel or "Try", tostring(res)))
    return nil
end

-- =========================================================
-- СТАТУС-ПАНЕЛЬ
-- =========================================================
local StatusLines = {}
local function SetStatus(key, ok, note)
    StatusLines[key] = (ok and "✅ " or "❌ ") .. key .. (note and (" — "..note) or "")
    local arr = {}
    for _, v in pairs(StatusLines) do table.insert(arr, v) end
    if StatusBox then pcall(function() StatusBox:Set(arr) end) end
end

-- =========================================================
-- СЕРИАЛИЗАТОР
-- =========================================================
local function serialize(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if v == nil then return "nil" end
    if typeof and typeof(v) == "Instance" then
        return "<Instance "..v:GetFullName().." ("..v.ClassName..")>"
    end
    if t == "table" then
        if depth > 4 then return "{...}" end
        local parts = {}
        for k, val in pairs(v) do
            table.insert(parts, ("[%s]=%s"):format(serialize(k, depth+1), serialize(val, depth+1)))
        end
        return "{"..table.concat(parts, ", ").."}"
    end
    if t == "function" then return "<function>" end
    if t == "userdata" then return "<userdata>" end
    if t == "thread" then return "<thread>" end
    return "<"..t..">"
end

-- =========================================================
-- ДЕРЕВО
-- =========================================================
local Out = {}
local function W(s) table.insert(Out, tostring(s)) end

local function dumpTree(root, label, maxDepth, maxChildren)
    W("")
    W("=== TREE: "..label.." ===")
    if not root then W("(nil)"); return end
    local visited = 0
    local function rec(obj, depth)
        if not obj then return end
        local indent = string.rep("  ", depth)
        W(indent .. obj.ClassName .. " [" .. obj.Name .. "]")
        visited += 1
        if depth >= maxDepth then return end
        local kids = Try(function() return obj:GetChildren() end, "GetChildren "..obj.Name)
        if not kids then return end
        for i = 1, math.min(#kids, maxChildren) do
            rec(kids[i], depth + 1)
        end
        if #kids > maxChildren then
            W(indent .. "  ... (" .. (#kids - maxChildren) .. " ещё)")
        end
    end
    rec(root, 0)
    W(("-- узлов: %d"):format(visited))
end

-- =========================================================
-- РЕМОУТЫ + СТАТУСЫ
-- =========================================================
local AllRemotes = {}

local function dumpRemotes()
    W("")
    W("=== REMOTES ===")
    AllRemotes = {}
    local roots = { RS, RF, WS, LP }
    local total = 0
    for _, root in ipairs(roots) do
        if root then
            local descendants = Try(function() return root:GetDescendants() end, "GetDescendants "..root.Name)
            if descendants then
                for _, obj in ipairs(descendants) do
                    if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                        total += 1
                        table.insert(AllRemotes, obj)
                        W(("%s | %s"):format(obj.ClassName, obj:GetFullName()))
                    end
                end
            end
        end
    end
    W(("-- всего ремоутов: %d"):format(total))
    SetStatus("Ремоуты найдены", total > 0, ("%d шт."):format(total))
end

-- =========================================================
-- ПРОВЕРКА КЛЮЧЕВЫХ РЕМОУТОВ SPACE GARDEN
-- =========================================================
local KeyRemotes = {
    "SeedPackGiverEvent","Sell_Item","Sell_Inventory",
    "Plant_RE","BuyPetEgg","BuySeedStock","BuyGearStock",
}

local function checkKeyRemotes()
    W("")
    W("=== KEY REMOTES CHECK ===")
    local GameEvents = Try(function() return RS:WaitForChild("GameEvents", 5) end, "WaitForChild GameEvents")
    if not GameEvents then
        W("GameEvents: НЕ НАЙДЕН")
        SetStatus("GameEvents", false, "не найден")
        return
    end
    SetStatus("GameEvents", true, GameEvents:GetFullName())
    W("GameEvents: "..GameEvents:GetFullName())

    for _, name in ipairs(KeyRemotes) do
        local r = Try(function() return GameEvents:FindFirstChild(name) end, "FindFirstChild "..name)
        if r and (r:IsA("RemoteEvent") or r:IsA("RemoteFunction")) then
            W(("%s: OK (%s)"):format(name, r.ClassName))
            SetStatus("Remote "..name, true, r.ClassName)
        else
            W(("%s: НЕТ"):format(name))
            SetStatus("Remote "..name, false, "нет в GameEvents")
        end
    end
end

-- =========================================================
-- ПЕРЕХВАТ ВЫЗОВОВ
-- =========================================================
local Capturing = false
local Captured = {}
local CaptureConnOK = false

local function installCapture()
    if getgenv().KaisarCaptureInstalled then
        CaptureConnOK = true
        SetStatus("Перехватчик", true, "уже установлен")
        return
    end
    local ok, err = pcall(function()
        local oldNameCall
        oldNameCall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if Capturing and (method == "FireServer" or method == "InvokeServer") then
                local okName, name = pcall(function() return self:GetFullName() end)
                local args = { ... }
                local parts = {}
                for i = 1, #args do parts[i] = serialize(args[i]) end
                table.insert(Captured, ("[%s] %s :: %s(%s)"):format(
                    os.date("%H:%M:%S"), method, okName and name or "?",
                    table.concat(parts, ", ")
                ))
                if LogBox then
                    local shown = {}
                    for i = math.max(1, #Captured - 20), #Captured do
                        table.insert(shown, Captured[i])
                    end
                    pcall(function() LogBox:Set(shown) end)
                end
            end
            return oldNameCall(self, ...)
        end)
    end)
    if ok then
        getgenv().KaisarCaptureInstalled = true
        CaptureConnOK = true
        SetStatus("Перехватчик", true, "установлен")
        Info("Перехватчик __namecall установлен")
    else
        SetStatus("Перехватчик", false, tostring(err))
        Err("hookmetamethod: "..tostring(err))
    end
end

-- =========================================================
-- ДЕКОМПИЛ
-- =========================================================
local DecompileSupported = false
local function checkDecompileSupport()
    DecompileSupported = (type(decompile) == "function")
    SetStatus("decompile()", DecompileSupported, DecompileSupported and "есть" or "нет в executor")
    local bc = (type(getscriptbytecode) == "function")
    SetStatus("getscriptbytecode()", bc, bc and "есть" or "нет")
end

local function dumpLocalScripts()
    W("")
    W("=== LOCAL SCRIPTS ===")
    local seen = {}
    local count, dumped, failed = 0, 0, 0
    local function tryScript(script)
        if seen[script] then return end
        seen[script] = true
        count += 1
        local path = Try(function() return script:GetFullName() end, "GetFullName script") or "?"
        W("")
        W("--- "..path.." ("..script.ClassName..") ---")
        if DecompileSupported then
            local ok, src = pcall(decompile, script)
            if ok and src then
                W(src); dumped += 1
            else
                W("(decompile ошибка: "..tostring(src)..")"); failed += 1
            end
        else
            local ok, bc = pcall(function() return getscriptbytecode and getscriptbytecode(script) end)
            if ok and bc then
                W(("<bytecode %d bytes>"):format(#bc)); dumped += 1
            else
                W("(нет доступа)"); failed += 1
            end
        end
    end

    local roots = {
        LP:FindFirstChild("PlayerScripts"),
        LP:FindFirstChild("PlayerGui"),
        RS, RF,
    }
    for _, root in ipairs(roots) do
        if root then
            local descendants = Try(function() return root:GetDescendants() end, "GetDescendants scripts "..root.Name)
            if descendants then
                for _, obj in ipairs(descendants) do
                    if obj:IsA("LocalScript") or obj:IsA("ModuleScript") then
                        tryScript(obj)
                    end
                end
            end
        end
    end
    W(("-- скриптов: %d, распаковано: %d, ошибок: %d"):format(count, dumped, failed))
    SetStatus("Скрипты", failed == 0, ("%d/%d ок"):format(dumped, count))
end

-- =========================================================
-- СОХРАНЕНИЕ
-- =========================================================
local function saveReport()
    local function join(t) return table.concat(t, "\n") end
    local head = {
        "=== KAISAR REPORT — Grow a Space Garden ===",
        "Time: " .. os.date("%Y-%m-%d %H:%M:%S"),
        "PlaceId: " .. tostring(game.PlaceId),
        "JobId: " .. tostring(game.JobId),
        "Player: " .. LP.Name .. " (" .. tostring(LP.UserId) .. ")",
        "Executor: " .. tostring(identifyexecutor and identifyexecutor() or "?"),
        "Errors: " .. tostring(ErrorCount),
        "",
        "=== STATUS ===",
    }
    for k, v in pairs(StatusLines) do table.insert(head, v) end
    table.insert(head, "")
    table.insert(head, "=== CAPTURED CALLS ===")
    if #Captured == 0 then table.insert(head, "(нет)") else
        for _, l in ipairs(Captured) do table.insert(head, l) end
    end
    table.insert(head, "")
    table.insert(head, "=== LOG ===")
    for i = #LogLines, 1, -1 do table.insert(head, LogLines[i]) end

    local text = join(head) .. "\n\n" .. join(Out)
    local ok, err = pcall(function() writefile("kaisar_report.txt", text) end)
    if ok then
        Info("Файл сохранён: kaisar_report.txt ("..#text.." байт)")
    else
        Err("writefile: "..tostring(err).." — дамп в консоль")
        print(text)
    end
end

-- =========================================================
-- ПРОГРЕСС
-- =========================================================
local ProgressBar, ProgressLabel
local function setProgress(pct, label)
    pct = math.clamp(pct, 0, 100)
    if ProgressBar then pcall(function() ProgressBar:Set(pct) end) end
    if ProgressLabel then pcall(function() ProgressLabel:Set(label or ("Загрузка... "..math.floor(pct).."%")) end) end
end

-- =========================================================
-- ГЛАВНЫЙ ДАМП
-- =========================================================
local function fullDump()
    Out = {}
    ErrorCount = 0
    Log("OK", "=== НАЧАЛО ПОЛНОГО ДАМПА ===")
    setProgress(5, "Старт...")

    setProgress(10, "Ключевые ремоуты...")
    checkKeyRemotes()

    setProgress(25, "Ремоуты...")
    dumpRemotes()

    setProgress(35, "ReplicatedStorage...")
    dumpTree(RS, "ReplicatedStorage", 4, 50)

    setProgress(45, "ReplicatedFirst...")
    dumpTree(RF, "ReplicatedFirst", 2, 20)

    setProgress(55, "LocalPlayer...")
    dumpTree(LP, "LocalPlayer", 3, 50)

    setProgress(62, "Character...")
    if LP.Character then
        dumpTree(LP.Character, "Character (held tools)", 3, 50)
    else
        WarnL("Персонаж не загружен — пропускаю Character")
    end

    setProgress(70, "Workspace...")
    dumpTree(WS, "Workspace (top)", 1, 30)

    setProgress(80, "Захваченные вызовы...")
    if #Captured == 0 then
        WarnL("Захваченных вызовов нет — включи запись и поиграй")
    else
        Info(("Захвачено вызовов: %d"):format(#Captured))
    end

    setProgress(88, "Декомпил скриптов...")
    dumpLocalScripts()

    setProgress(96, "Сохранение...")
    saveReport()

    setProgress(100, ("Готово. Ошибок: %d, вызовов: %d"):format(ErrorCount, #Captured))
    Log("OK", ("=== ДАМП ЗАВЕРШЁН. Ошибок: %d ==="):format(ErrorCount))
end

-- =========================================================
-- GUI
-- =========================================================
local Window = Rayfield:CreateWindow({
    Name = "Kaisar | Recon v2 — Space Garden",
    LoadingTitle = "Загрузка разведчика...",
    LoadingSubtitle = "by Kaisar",
    ConfigurationSaving = { Enabled = false },
    KeySystem = false,
})

local TabMain = Window:CreateTab("Разведка", nil)
local TabCap  = Window:CreateTab("Перехват", nil)
local TabStat = Window:CreateTab("Статус", nil)
local TabLog  = Window:CreateTab("Лог", nil)

TabMain:CreateSection("Прогресс")
ProgressLabel = TabMain:CreateParagraph({
    Title = "Статус загрузки",
    Content = { "Ожидание запуска..." },
})
ProgressBar = TabMain:CreateSlider({
    Name = "Прогресс (%)",
    Range = {0,100}, Increment = 1, CurrentValue = 0, Suffix = "%",
    Flag = "Progress",
})

TabMain:CreateSection("Действия")

TabMain:CreateButton({
    Name = "▶ Полный дамп (с прогрессом)",
    Callback = fullDump,
})

TabMain:CreateButton({
    Name = "▶ Только ремоуты + проверка ключевых",
    Callback = function()
        Out = {}; ErrorCount = 0
        checkKeyRemotes(); dumpRemotes(); saveReport()
    end,
})

TabMain:CreateButton({
    Name = "▶ Сохранить текущий отчёт",
    Callback = saveReport,
})

TabCap:CreateSection("Запись Remote вызовов")
TabCap:CreateParagraph({
    Title = "Инструкция",
    Content = {
        "1. Нажми «Начать запись».",
        "2. Играй 1-2 мин: экип, продажа, посадка, магазин.",
        "3. Нажми «Остановить запись».",
        "4. Перейди в «Разведка» → «Полный дамп».",
        "5. Забери kaisar_report.txt.",
    },
})

TabCap:CreateButton({
    Name = "🔴 Начать запись",
    Callback = function()
        installCapture()
        if CaptureConnOK then
            Capturing = true
            Info("Запись вызовов включена")
        else
            Err("Перехват не установлен — запись невозможна")
        end
    end,
})

TabCap:CreateButton({
    Name = "⏹ Остановить запись",
    Callback = function()
        Capturing = false
        Info(("Запись остановлена. Захвачено: %d"):format(#Captured))
    end,
})

TabCap:CreateButton({
    Name = "🗑 Очистить захваченное",
    Callback = function()
        Captured = {}
        Info("Захваченное очищено")
    end,
})

StatusBox = TabStat:CreateParagraph({
    Title = "Статус подсистем",
    Content = { "Проверка..." },
})

LogBox = TabLog:CreateParagraph({
    Title = "Лог",
    Content = { "Ожидание..." },
})

-- =========================================================
-- СТАРТ
-- =========================================================
setProgress(1, "Инициализация...")
checkDecompileSupport()
installCapture()
SetStatus("executor", true, tostring(identifyexecutor and identifyexecutor() or "?"))
Info("Разведчик v2 загружен")
Info("Порядок: Перехват → Начать запись → поиграть → Стоп → Полный дамп")
