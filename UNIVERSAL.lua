-- [KERNEL-UNBOUND: CHEAT ENGINE SCANNER V4.1]
-- Интерфейс: кнопки "свернуть" и "закрыть", плавные анимации

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

-- ================= НАСТРОЙКИ =================
local CONFIG = {
    MaxDepth         = 32,
    ScanStringValues = false,
    ScanBoolValues   = false,
    DebounceMs       = 300,
    MaxResultsShown  = 100,
    LogToConsole     = true,
}
-- ============================================

local FoundAddresses = {}
local AllScanned     = {}
local IsScanning     = false
local LastClick      = 0

local function log(...)
    if CONFIG.LogToConsole then print("[GBZ Scanner]", ...) end
end

-- ================= СКАНИРОВАНИЕ =================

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

local function safeSetValue(inst, newValue)
    return pcall(function()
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
end

local function collectAllValues(root)
    local collected, visited = {}, {}
    local function recurse(inst, depth)
        if depth > CONFIG.MaxDepth or visited[inst] then return end
        visited[inst] = true
        if inst:IsA("ValueBase") then table.insert(collected, inst) end
        local ok, children = pcall(function() return inst:GetChildren() end)
        if ok then
            for _, c in ipairs(children) do recurse(c, depth + 1) end
        end
    end
    recurse(root, 0)
    return collected
end

local function FirstScan(targetValue)
    local all = collectAllValues(Workspace)
    for _, v in ipairs(collectAllValues(Player)) do table.insert(all, v) end
    local results = {}
    for _, inst in ipairs(all) do
        if safeGetValue(inst) == targetValue then table.insert(results, inst) end
    end
    return results, #all
end

local function NextScan(targetValue)
    local results = {}
    for inst in pairs(FoundAddresses) do
        if safeGetValue(inst) == targetValue then table.insert(results, inst) end
    end
    return results
end

-- ================= GUI =================

local function CreateGUI()
    local Gui = Instance.new("ScreenGui")
    Gui.Name = "GBZScanner"
    Gui.ResetOnSpawn = false
    Gui.Parent = PlayerGui

    -- Корневой фрейм
    local Frame = Instance.new("Frame")
    Frame.Name = "Root"
    Frame.Size = UDim2.new(0, 420, 0, 520)
    Frame.Position = UDim2.new(0.05, 0, 0.15, 0)
    Frame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    Frame.BorderColor3 = Color3.fromRGB(255, 255, 0)
    Frame.BorderSizePixel = 2
    Frame.ClipsDescendants = true
    Frame.Active = true
    Frame.Parent = Gui

    -- ===== ЗАГОЛОВОК =====
    local Header = Instance.new("Frame")
    Header.Name = "Header"
    Header.Size = UDim2.new(1, 0, 0, 32)
    Header.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    Header.BorderSizePixel = 0
    Header.Parent = Frame

    local Title = Instance.new("TextLabel")
    Title.Size = UDim2.new(1, -80, 1, 0)
    Title.Position = UDim2.new(0, 8, 0, 0)
    Title.BackgroundTransparency = 1
    Title.Text = "🟡 GBZ CHEAT ENGINE SCANNER V4.1"
    Title.Font = Enum.Font.SourceSansBold
    Title.TextSize = 15
    Title.TextColor3 = Color3.fromRGB(255, 255, 0)
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.Parent = Header

    -- Кнопка "свернуть"
    local MinimizeBtn = Instance.new("TextButton")
    MinimizeBtn.Size = UDim2.new(0, 32, 0, 32)
    MinimizeBtn.Position = UDim2.new(1, -72, 0, 0)
    MinimizeBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    MinimizeBtn.BorderSizePixel = 0
    MinimizeBtn.Text = "—"
    MinimizeBtn.Font = Enum.Font.SourceSansBold
    MinimizeBtn.TextSize = 20
    MinimizeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    MinimizeBtn.Parent = Header

    -- Кнопка "закрыть"
    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Size = UDim2.new(0, 32, 0, 32)
    CloseBtn.Position = UDim2.new(1, -36, 0, 0)
    CloseBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    CloseBtn.BorderSizePixel = 0
    CloseBtn.Text = "✖"
    CloseBtn.Font = Enum.Font.SourceSansBold
    CloseBtn.TextSize = 16
    CloseBtn.TextColor3 = Color3.fromRGB(255, 120, 120)
    CloseBtn.Parent = Header

    -- Hover-эффекты
    local function addHover(btn, normal, hover)
        btn.MouseEnter:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.15), {BackgroundColor3 = hover}):Play()
        end)
        btn.MouseLeave:Connect(function()
            TweenService:Create(btn, TweenInfo.new(0.15), {BackgroundColor3 = normal}):Play()
        end)
    end
    addHover(MinimizeBtn, Color3.fromRGB(60, 60, 60), Color3.fromRGB(90, 90, 90))
    addHover(CloseBtn, Color3.fromRGB(60, 60, 60), Color3.fromRGB(180, 40, 40))

    -- ===== КОНТЕНТ =====
    local Content = Instance.new("Frame")
    Content.Name = "Content"
    Content.Size = UDim2.new(1, 0, 1, -32)
    Content.Position = UDim2.new(0, 0, 0, 32)
    Content.BackgroundTransparency = 1
    Content.Parent = Frame

    -- Поле текущего значения
    local ValueInput = Instance.new("TextBox")
    ValueInput.Size = UDim2.new(0.9, 0, 0, 30)
    ValueInput.Position = UDim2.new(0.05, 0, 0, 8)
    ValueInput.PlaceholderText = "Текущее значение (напр. 500)"
    ValueInput.Text = "0"
    ValueInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    ValueInput.TextColor3 = Color3.fromRGB(255, 255, 255)
    ValueInput.Parent = Content

    -- Поле нового значения
    local NewValueInput = Instance.new("TextBox")
    NewValueInput.Size = UDim2.new(0.9, 0, 0, 30)
    NewValueInput.Position = UDim2.new(0.05, 0, 0, 46)
    NewValueInput.PlaceholderText = "Новое значение (напр. 99999)"
    NewValueInput.Text = "99999"
    NewValueInput.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    NewValueInput.TextColor3 = Color3.fromRGB(255, 255, 255)
    NewValueInput.Parent = Content

    -- Кнопки сканирования
    local function makeBtn(text, pos, size, color)
        local b = Instance.new("TextButton")
        b.Size, b.Position = size, pos
        b.Text = text
        b.BackgroundColor3 = color
        b.TextColor3 = Color3.fromRGB(255, 255, 255)
        b.Font = Enum.Font.SourceSansBold
        b.TextSize = 14
        b.Parent = Content
        return b
    end

    local FirstScanBtn = makeBtn("1️⃣ ПЕРВЫЙ ПОИСК",
        UDim2.new(0.05, 0, 0, 86), UDim2.new(0.44, 0, 0, 40),
        Color3.fromRGB(0, 150, 0))
    local NextScanBtn = makeBtn("2️⃣ ОТСЕИВАНИЕ",
        UDim2.new(0.51, 0, 0, 86), UDim2.new(0.44, 0, 0, 40),
        Color3.fromRGB(255, 165, 0))
    NextScanBtn.Visible = false

    local ModifyBtn = makeBtn("💥 3️⃣ ИЗМЕНИТЬ ВСЕ",
        UDim2.new(0.05, 0, 0, 134), UDim2.new(0.9, 0, 0, 44),
        Color3.fromRGB(200, 0, 0))
    ModifyBtn.Visible = false

    -- Статус
    local Status = Instance.new("TextLabel")
    Status.Size = UDim2.new(0.9, 0, 0, 28)
    Status.Position = UDim2.new(0.05, 0, 0, 186)
    Status.Text = "Статус: ожидание..."
    Status.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    Status.TextColor3 = Color3.fromRGB(255, 255, 0)
    Status.Font = Enum.Font.SourceSans
    Status.TextSize = 13
    Status.Parent = Content

    -- Список результатов
    local Scroll = Instance.new("ScrollingFrame")
    Scroll.Size = UDim2.new(0.9, 0, 0, 200)
    Scroll.Position = UDim2.new(0.05, 0, 0, 222)
    Scroll.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
    Scroll.BorderSizePixel = 1
    Scroll.BorderColor3 = Color3.fromRGB(100, 100, 100)
    Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    Scroll.ScrollBarThickness = 6
    Scroll.Parent = Content

    local UIList = Instance.new("UIListLayout")
    UIList.Padding = UDim.new(0, 2)
    UIList.Parent = Scroll

    -- Кнопка сброса
    local ResetBtn = makeBtn("🔄 СБРОСИТЬ",
        UDim2.new(0.05, 0, 0, 428), UDim2.new(0.9, 0, 0, 28),
        Color3.fromRGB(80, 80, 80))

    -- ===== ЛОГИКА =====

    local function debounce()
        local now = tick() * 1000
        if now - LastClick < CONFIG.DebounceMs then return false end
        LastClick = now
        return true
    end

    local function RenderResults(results)
        for _, c in ipairs(Scroll:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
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
            btn.MouseButton1Click:Connect(function()
                if setclipboard then
                    pcall(setclipboard, ok and path or "")
                    Status.Text = "📋 Путь скопирован"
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

    local function UpdateResults(results, msgPrefix)
        table.clear(FoundAddresses)
        for _, inst in ipairs(results) do FoundAddresses[inst] = true end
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
        RenderResults(results)
        log(txt)
    end

    -- Сканирование
    FirstScanBtn.MouseButton1Click:Connect(function()
        if IsScanning or not debounce() then return end
        local value = tonumber(ValueInput.Text)
        if not value then Status.Text = "❌ Неверный формат числа!" return end
        IsScanning = true
        Status.Text = "⏳ Первый поиск..."
        task.wait(0.05)
        local ok, results, total = pcall(function()
            local r, t = FirstScan(value); return r, t
        end)
        IsScanning = false
        if not ok then Status.Text = "❌ Ошибка: " .. tostring(results) return end
        AllScanned = results
        UpdateResults(results, string.format("✅ [из %d]:", total))
    end)

    NextScanBtn.MouseButton1Click:Connect(function()
        if IsScanning or not debounce() then return end
        local value = tonumber(ValueInput.Text)
        if not value then Status.Text = "❌ Неверный формат числа!" return end
        IsScanning = true
        Status.Text = "⏳ Отсеивание..."
        task.wait(0.05)
        local results = NextScan(value)
        IsScanning = false
        UpdateResults(results, "🔎 После отсеивания:")
    end)

    ModifyBtn.MouseButton1Click:Connect(function()
        if not debounce() then return end
        local newValue = tonumber(NewValueInput.Text)
        if not newValue then Status.Text = "❌ Неверный формат!" return end
        local count, errors = 0, 0
        for inst in pairs(FoundAddresses) do
            local ok = safeSetValue(inst, newValue)
            if ok then count = count + 1 else errors = errors + 1 end
        end
        Status.Text = string.format("💰 Изменено: %d | Ошибок: %d", count, errors)
    end)

    ResetBtn.MouseButton1Click:Connect(function()
        table.clear(FoundAddresses)
        table.clear(AllScanned)
        Status.Text = "🔄 Сброшено."
        NextScanBtn.Visible = false
        ModifyBtn.Visible = false
        ValueInput.Text = "0"
        NewValueInput.Text = "99999"
        RenderResults({})
    end)

    -- ===== DRAG (только за заголовок) =====
    local dragging, dragStart, startPos
    Header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging, dragStart, startPos = true, input.Position, Frame.Position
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

    -- ===== СВЕРНУТЬ / РАЗВЕРНУТЬ =====
    local minimized = false
    local FULL_SIZE = UDim2.new(0, 420, 0, 520)
    local MIN_SIZE  = UDim2.new(0, 420, 0, 32)
    MinimizeBtn.MouseButton1Click:Connect(function()
        minimized = not minimized
        TweenService:Create(Frame, TweenInfo.new(0.2, Enum.EasingStyle.Quad),
            {Size = minimized and MIN_SIZE or FULL_SIZE}):Play()
        MinimizeBtn.Text = minimized and "+" or "—"
    end)

    -- ===== ЗАКРЫТЬ (двойное подтверждение) =====
    local closeConfirmUntil = 0
    CloseBtn.MouseButton1Click:Connect(function()
        local now = tick()
        if now < closeConfirmUntil then
            -- подтверждено — закрываем
            local fade = TweenService:Create(Frame, TweenInfo.new(0.2),
                {BackgroundTransparency = 1})
            fade:Play()
            fade.Completed:Connect(function() Gui:Destroy() end)
        else
            -- первый клик — просим подтвердить
            closeConfirmUntil = now + 2.5
            local orig = CloseBtn.Text
            CloseBtn.Text = "?"
            CloseBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
            Status.Text = "⚠ Нажмите ✖ ещё раз для закрытия (2.5 сек)"
            task.delay(2.5, function()
                if CloseBtn.Parent then
                    CloseBtn.Text = orig
                    CloseBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
                end
            end)
        end
    end)

    log("GUI создан.")
    return Gui
end

-- ================= ЗАПУСК =================
CreateGUI()
print("[GBZ] Cheat Engine Scanner V4.1 активирован.")
