-- [KERNEL-UNBOUND: CHEAT ENGINE SCANNER V4.0]
-- Улучшенная версия: исправлены баги, добавлен drag, debounce, список результатов

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

-- ================= НАСТРОЙКИ =================
local CONFIG = {
    MaxDepth        = 32,
    ScanStringValues = false,  -- true = сканировать StringValue (парсит число)
    ScanBoolValues   = false,  -- true = сканировать BoolValue
    DebounceMs       = 300,
    MaxResultsShown  = 100,    -- сколько строк показывать в списке
    LogToConsole     = true,
}
-- ============================================

local FoundAddresses = {}   -- [instance] = true (активные)
local AllScanned     = {}   -- массив всех найденных при первом скане
local IsScanning     = false
local LastClick      = 0

local function log(...)
    if CONFIG.LogToConsole then
        print("[GBZ Scanner]", ...)
    end
end

-- ================= СКАНИРОВАНИЕ =================

-- Безопасное чтение значения
local function safeGetValue(inst)
    local ok, val = pcall(function()
        if inst:IsA("NumberValue") or inst:IsA("IntValue") then
            return inst.Value
        elseif inst:IsA("StringValue") and CONFIG.ScanStringValues then
            return tonumber(inst.Value)
        elseif inst:IsA("BoolValue") and CONFIG.ScanBoolValues then
            return inst.Value and 1 or 0
        end
    end)
    if ok then return val end
    return nil
end

-- Безопасная запись значения
local function safeSetValue(inst, newValue)
    local ok, err = pcall(function()
        if inst:IsA("NumberValue") then
            inst.Value = newValue
        elseif inst:IsA("IntValue") then
            inst.Value = math.floor(newValue)
        elseif inst:IsA("StringValue") and CONFIG.ScanStringValues then
            inst.Value = tostring(newValue)
        elseif inst:IsA("BoolValue") and CONFIG.ScanBoolValues then
            inst.Value = newValue ~= 0
        end
    end)
    return ok, err
end

-- Рекурсивный сбор всех Value-объектов
local function collectAllValues(root)
    local collected = {}
    local visited = {}
    local function recurse(inst, depth)
        if depth > CONFIG.MaxDepth then return end
        if visited[inst] then return end
        visited[inst] = true

        if inst:IsA("ValueBase") then
            table.insert(collected, inst)
        end

        local ok, children = pcall(function() return inst:GetChildren() end)
        if ok then
            for _, child in ipairs(children) do
                recurse(child, depth + 1)
            end
        end
    end
    recurse(root, 0)
    return collected
end

-- Первый скан: собрать все Value, отфильтровать по значению
local function FirstScan(targetValue)
    local all = collectAllValues(Workspace)
    local playerValues = collectAllValues(Player)
    for _, v in ipairs(playerValues) do
        table.insert(all, v)
    end

    local results = {}
    for _, inst in ipairs(all) do
        if safeGetValue(inst) == targetValue then
            table.insert(results, inst)
        end
    end
    return results, #all
end

-- Повторный скан: только по уже найденным
local function NextScan(targetValue)
    local results = {}
    for inst, _ in pairs(FoundAddresses) do
        if safeGetValue(inst) == targetValue then
            table.insert(results, inst)
        end
    end
    return results
end

-- ================= GUI =================

local function CreateGUI()
    local Gui = Instance.new("ScreenGui")
    Gui.Name = "GBZScanner"
    Gui.ResetOnSpawn = false
    Gui.Parent = PlayerGui

    local Frame = Instance.new("Frame")
    Frame.Size = UDim2.new(0, 420, 0, 520)
    Frame.Position = UDim2.new(0.05, 0, 0.15, 0)
    Frame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    Frame.BorderColor3 = Color3.fromRGB(255, 255, 0)
    Frame.BorderSizePixel = 2
    Frame.Active = true
    Frame.Parent = Gui

    -- Заголовок
    local Title = Instance.new("TextLabel")
    Title.Size = UDim2.new(1, 0, 0, 32)
    Title.Text = "🟡 GBZ CHEAT ENGINE SCANNER V4.0"
    Title.Font = Enum.Font.SourceSansBold
    Title.TextSize = 16
    Title.TextColor3 = Color3.fromRGB(255, 255, 0)
    Title.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    Title.Parent = Frame

    -- Drag через UserInputService (правильный способ)
    local dragging, dragStart, startPos
    Title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = input.Position
            startPos = Frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = input.Position - dragStart
            Frame.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)

    -- Поле текущего значения
    local ValueInput = Instance.new("TextBox")
    ValueInput.Size = UDim2.new(0.9, 0, 0, 30)
    ValueInput.Position = UDim2.new(0.05, 0, 0, 40)
    ValueInput.PlaceholderText = "Текущее значение (напр. 500)"
    ValueInput.Text = "0"
    ValueInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    ValueInput.TextColor3 = Color3.fromRGB(255, 255, 255)
    ValueInput.Parent = Frame

    -- Поле нового значения
    local NewValueInput = Instance.new("TextBox")
    NewValueInput.Size = UDim2.new(0.9, 0, 0, 30)
    NewValueInput.Position = UDim2.new(0.05, 0, 0, 78)
    NewValueInput.PlaceholderText = "Новое значение (напр. 99999)"
    NewValueInput.Text = "99999"
    NewValueInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    NewValueInput.TextColor3 = Color3.fromRGB(255, 255, 255)
    NewValueInput.Parent = Frame

    -- Кнопки
    local function makeBtn(text, pos, size, color)
        local b = Instance.new("TextButton")
        b.Size = size
        b.Position = pos
        b.Text = text
        b.BackgroundColor3 = color
        b.TextColor3 = Color3.fromRGB(255, 255, 255)
        b.Font = Enum.Font.SourceSansBold
        b.TextSize = 14
        b.Parent = Frame
        return b
    end

    local FirstScanBtn = makeBtn("1️⃣ ПЕРВЫЙ ПОИСК",
        UDim2.new(0.05, 0, 0, 118), UDim2.new(0.44, 0, 0, 40),
        Color3.fromRGB(0, 150, 0))
    local NextScanBtn = makeBtn("2️⃣ ОТСЕИВАНИЕ",
        UDim2.new(0.51, 0, 0, 118), UDim2.new(0.44, 0, 0, 40),
        Color3.fromRGB(255, 165, 0))
    NextScanBtn.Visible = false

    local ModifyBtn = makeBtn("💥 3️⃣ ИЗМЕНИТЬ ВСЕ",
        UDim2.new(0.05, 0, 0, 166), UDim2.new(0.9, 0, 0, 44),
        Color3.fromRGB(200, 0, 0))
    ModifyBtn.Visible = false

    local ResetBtn = makeBtn("🔄 СБРОСИТЬ",
        UDim2.new(0.05, 0, 0, 470), UDim2.new(0.9, 0, 0, 30),
        Color3.fromRGB(80, 80, 80))

    -- Статус
    local Status = Instance.new("TextLabel")
    Status.Size = UDim2.new(0.9, 0, 0, 28)
    Status.Position = UDim2.new(0.05, 0, 0, 218)
    Status.Text = "Статус: ожидание..."
    Status.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    Status.TextColor3 = Color3.fromRGB(255, 255, 0)
    Status.Font = Enum.Font.SourceSans
    Status.TextSize = 13
    Status.Parent = Frame

    -- Список результатов
    local Scroll = Instance.new("ScrollingFrame")
    Scroll.Size = UDim2.new(0.9, 0, 0, 216)
    Scroll.Position = UDim2.new(0.05, 0, 0, 248)
    Scroll.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
    Scroll.BorderSizePixel = 1
    Scroll.BorderColor3 = Color3.fromRGB(100, 100, 100)
    Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    Scroll.ScrollBarThickness = 6
    Scroll.Parent = Frame

    local UIList = Instance.new("UIListLayout")
    UIList.Padding = UDim.new(0, 2)
    UIList.Parent = Scroll

    -- ============ ЛОГИКА GUI ============

    local function debounce()
        local now = tick() * 1000
        if now - LastClick < CONFIG.DebounceMs then return false end
        LastClick = now
        return true
    end

    -- Отрисовать список
    local function RenderResults(results, currentTarget)
        -- очистить
        for _, c in ipairs(Scroll:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") then
                c:Destroy()
            end
        end

        local shown = 0
        for _, inst in ipairs(results) do
            if shown >= CONFIG.MaxResultsShown then
                local more = Instance.new("TextLabel")
                more.Size = UDim2.new(1, 0, 0, 20)
                more.Text = string.format("... и ещё %d", #results - shown)
                more.TextColor3 = Color3.fromRGB(180, 180, 180)
                more.TextSize = 12
                more.BackgroundTransparency = 1
                more.Parent = Scroll
                break
            end
            shown = shown + 1

            local btn = Instance.new("TextButton")
            btn.Size = UDim2.new(1, 0, 0, 22)
            btn.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
            btn.TextColor3 = Color3.fromRGB(220, 220, 220)
            btn.TextSize = 11
            btn.Font = Enum.Font.Code
            btn.TextXAlignment = Enum.TextXAlignment.Left

            local ok, path = pcall(function() return inst:GetFullName() end)
            local val = safeGetValue(inst)
            btn.Text = string.format("  [%s] %s", tostring(val), ok and path or "?")
            btn.Parent = Scroll

            -- клик — выделить объект в Explorer (если есть)
            btn.MouseButton1Click:Connect(function()
                if setclipboard then
                    pcall(setclipboard, ok and path or "")
                    Status.Text = "📋 Путь скопирован: " .. (ok and path or "?")
                end
            end)
        end

        Scroll.CanvasSize = UDim2.new(0, 0, 0, UIList.AbsoluteContentSize.Y + 4)
        if #results == 0 then
            local empty = Instance.new("TextLabel")
            empty.Size = UDim2.new(1, 0, 0, 40)
            empty.Text = "Ничего не найдено"
            empty.TextColor3 = Color3.fromRGB(150, 150, 150)
            empty.BackgroundTransparency = 1
            empty.Parent = Scroll
        end
    end

    -- Обновить состояние (список + кнопки + статус)
    local function UpdateResults(results, msgPrefix)
        table.clear(FoundAddresses)
        for _, inst in ipairs(results) do
            FoundAddresses[inst] = true
        end

        local count = #results
        local txt = string.format("%s Найдено: %d", msgPrefix or "✅", count)
        if count == 1 then
            txt = "🔥 " .. txt .. " (1 адрес — готов к изменению)"
            NextScanBtn.Visible = false
        else
            NextScanBtn.Visible = count > 1
        end
        ModifyBtn.Visible = count > 0
        Status.Text = txt

        RenderResults(results, ValueInput.Text)
        log(txt)
    end

    -- Кнопка: первый поиск
    FirstScanBtn.MouseButton1Click:Connect(function()
        if IsScanning or not debounce() then return end
        local value = tonumber(ValueInput.Text)
        if not value then
            Status.Text = "❌ Неверный формат числа!"
            return
        end

        IsScanning = true
        Status.Text = "⏳ Первый поиск..."
        task.wait(0.05)

        local ok, results, total = pcall(function()
            local r, t = FirstScan(value)
            return r, t
        end)

        IsScanning = false
        if not ok then
            Status.Text = "❌ Ошибка скана: " .. tostring(results)
            return
        end

        AllScanned = results
        UpdateResults(results, string.format("✅ [из %d] %s:", total, ""))
    end)

    -- Кнопка: отсеивание
    NextScanBtn.MouseButton1Click:Connect(function()
        if IsScanning or not debounce() then return end
        local value = tonumber(ValueInput.Text)
        if not value then
            Status.Text = "❌ Неверный формат числа!"
            return
        end

        IsScanning = true
        Status.Text = "⏳ Отсеивание..."
        task.wait(0.05)

        local results = NextScan(value)
        IsScanning = false

        UpdateResults(results, "🔎 После отсеивания:")
    end)

    -- Кнопка: изменить все
    ModifyBtn.MouseButton1Click:Connect(function()
        if not debounce() then return end
        local newValue = tonumber(NewValueInput.Text)
        if not newValue then
            Status.Text = "❌ Неверный формат нового числа!"
            return
        end

        local count, errors = 0, 0
        for inst, _ in pairs(FoundAddresses) do
            local ok = safeSetValue(inst, newValue)
            if ok then count = count + 1 else errors = errors + 1 end
        end

        Status.Text = string.format(
            "💰 Изменено: %d | Ошибок: %d | Новое значение: %s",
            count, errors, tostring(newValue)
        )
        log("Modify:", count, "errors:", errors)
    end)

    -- Кнопка: сброс
    ResetBtn.MouseButton1Click:Connect(function()
        table.clear(FoundAddresses)
        table.clear(AllScanned)
        Status.Text = "🔄 Сброшено. Начните заново."
        NextScanBtn.Visible = false
        ModifyBtn.Visible = false
        ValueInput.Text = "0"
        NewValueInput.Text = "99999"
        RenderResults({}, "0")
        log("Reset")
    end)

    log("GUI создан. Готов к работе.")
end

-- ================= ЗАПУСК =================
CreateGUI()
print("[GBZ] Cheat Engine Scanner V4.0 активирован.")
