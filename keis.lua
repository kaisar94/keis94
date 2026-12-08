-- [KERNEL-UNBOUND: CHEAT ENGINE SCANNER V5.0]
-- Улучшения: история, фильтры, горячие клавиши, чистка соединений, подсветка изменённых

local Players      = game:GetService("Players")
local Workspace    = game:GetService("Workspace")
local UIS          = game:GetService("UserInputService")
local RunService   = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Player    = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

-- ================= НАСТРОЙКИ =================
local CONFIG = {
    MaxDepth        = 32,
    DebounceMs      = 300,
    MaxResultsShown = 100,
    LogToConsole    = true,
    YieldEvery      = 500,  -- task.wait каждые N объектов
    ScanTypes = {           -- какие типы сканировать
        Number = true,
        Int    = true,
        String = false,
        Bool   = false,
    },
}
-- ============================================

-- ================= СОСТОЯНИЕ =================
local FoundAddresses = {}     -- [instance] = true
local AllScanned     = {}
local History        = {}     -- стек предыдущих результатов
local IsScanning     = false
local LastClick      = 0
local ModifiedSet    = {}     -- [instance] = true (для подсветки)
local Connections    = {}     -- все RBXScriptConnection для очистки
local Gui            = nil

local function log(...)
    if CONFIG.LogToConsole then print("[GBZ Scanner]", ...) end
end

local function nowMs()
    return DateTime.now().UnixTimestampMillis
end

local function track(conn)
    table.insert(Connections, conn)
    return conn
end

local function cleanup()
    for _, c in ipairs(Connections) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(Connections)
end

-- ================= СКАНИРОВАНИЕ =================

local function typeEnabled(inst)
    if inst:IsA("NumberValue") then return CONFIG.ScanTypes.Number end
    if inst:IsA("IntValue")    then return CONFIG.ScanTypes.Int end
    if inst:IsA("StringValue") then return CONFIG.ScanTypes.String end
    if inst:IsA("BoolValue")   then return CONFIG.ScanTypes.Bool end
    return false
end

local function safeGetValue(inst)
    if not typeEnabled(inst) then return nil end
    local ok, val = pcall(function()
        if inst:IsA("NumberValue") or inst:IsA("IntValue") then
            return inst.Value
        elseif inst:IsA("StringValue") then
            return tonumber(inst.Value)
        elseif inst:IsA("BoolValue") then
            return inst.Value and 1 or 0
        end
    end)
    return ok and val or nil
end

local function safeSetValue(inst, newValue)
    return pcall(function()
        if inst:IsA("NumberValue") then
            inst.Value = newValue
        elseif inst:IsA("IntValue") then
            inst.Value = math.floor(newValue)
        elseif inst:IsA("StringValue") then
            inst.Value = tostring(newValue)
        elseif inst:IsA("BoolValue") then
            inst.Value = newValue ~= 0
        end
    end)
end

local function collectAllValues(root, onProgress)
    local collected, visited = {}, {}
    local count = 0
    local function recurse(inst, depth)
        if depth > CONFIG.MaxDepth or visited[inst] then return end
        visited[inst] = true
        count = count + 1
        if count % CONFIG.YieldEvery == 0 then
            if onProgress then onProgress(count) end
            RunService.Heartbeat:Wait()
        end
        if inst:IsA("ValueBase") and typeEnabled(inst) then
            table.insert(collected, inst)
        end
        local ok, children = pcall(function() return inst:GetChildren() end)
        if ok then
            for _, c in ipairs(children) do recurse(c, depth + 1) end
        end
    end
    recurse(root, 0)
    return collected
end

local function FirstScan(targetValue, onProgress)
    local all = collectAllValues(Workspace, onProgress)
    local roots = { PlayerGui, Player:FindFirstChild("Backpack") }
    for _, r in ipairs(roots) do
        if r then
            for _, v in ipairs(collectAllValues(r, onProgress)) do
                table.insert(all, v)
            end
        end
    end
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
    Gui = Instance.new("ScreenGui")
    Gui.Name = "GBZScanner"
    Gui.ResetOnSpawn = false
    Gui.IgnoreGuiInset = true
    Gui.Parent = PlayerGui

    -- Корневой фрейм
    local Frame = Instance.new("Frame")
    Frame.Name = "Root"
    Frame.Size = UDim2.new(0, 440, 0, 600)
    Frame.Position = UDim2.new(0.05, 0, 0.1, 0)
    Frame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    Frame.BorderColor3 = Color3.fromRGB(255, 255, 0)
    Frame.BorderSizePixel = 2
    Frame.ClipsDescendants = true
    Frame.Active = true
    Frame.Parent = Gui

    -- ===== ЗАГОЛОВОК =====
    local Header = Instance.new("Frame")
    Header.Size = UDim2.new(1, 0, 0, 34)
    Header.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    Header.BorderSizePixel = 0
    Header.Parent = Frame

    local Title = Instance.new("TextLabel")
    Title.Size = UDim2.new(1, -110, 1, 0)
    Title.Position = UDim2.new(0, 8, 0, 0)
    Title.BackgroundTransparency = 1
    Title.Text = "🟡 GBZ CHEAT ENGINE SCANNER V5.0"
    Title.Font = Enum.Font.SourceSansBold
    Title.TextSize = 15
    Title.TextColor3 = Color3.fromRGB(255, 255, 0)
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.Parent = Header

    local function makeHeaderBtn(text, offsetX, hoverColor)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 32, 0, 34)
        b.Position = UDim2.new(1, offsetX, 0, 0)
        b.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
        b.BorderSizePixel = 0
        b.Text = text
        b.Font = Enum.Font.SourceSansBold
        b.TextSize = 16
        b.TextColor3 = Color3.fromRGB(255, 255, 255)
        b.Parent = Header
        track(b.MouseEnter:Connect(function()
            TweenService:Create(b, TweenInfo.new(0.15),
                {BackgroundColor3 = hoverColor}):Play()
        end))
        track(b.MouseLeave:Connect(function()
            TweenService:Create(b, TweenInfo.new(0.15),
                {BackgroundColor3 = Color3.fromRGB(60, 60, 60)}):Play()
        end))
        return b
    end

    local MinimizeBtn = makeHeaderBtn("—", -72, Color3.fromRGB(90, 90, 90))
    local CloseBtn    = makeHeaderBtn("✖", -36, Color3.fromRGB(180, 40, 40))
    CloseBtn.TextColor3 = Color3.fromRGB(255, 120, 120)

    -- ===== КОНТЕНТ =====
    local Content = Instance.new("Frame")
    Content.Size = UDim2.new(1, 0, 1, -34)
    Content.Position = UDim2.new(0, 0, 0, 34)
    Content.BackgroundTransparency = 1
    Content.Parent = Frame

    local function makeInput(placeholder, default, y)
        local t = Instance.new("TextBox")
        t.Size = UDim2.new(0.9, 0, 0, 30)
        t.Position = UDim2.new(0.05, 0, 0, y)
        t.PlaceholderText = placeholder
        t.Text = default
        t.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
        t.TextColor3 = Color3.fromRGB(255, 255, 255)
        t.Parent = Content
        return t
    end

    local ValueInput    = makeInput("Текущее значение (напр. 500)", "0", 8)
    local NewValueInput = makeInput("Новое значение (напр. 99999)", "99999", 46)

    -- Фильтры типов
    local FilterFrame = Instance.new("Frame")
    FilterFrame.Size = UDim2.new(0.9, 0, 0, 24)
    FilterFrame.Position = UDim2.new(0.05, 0, 0, 82)
    FilterFrame.BackgroundTransparency = 1
    FilterFrame.Parent = Content

    local FilterLayout = Instance.new("UIListLayout")
    FilterLayout.FillDirection = Enum.FillDirection.Horizontal
    FilterLayout.Padding = UDim.new(0, 8)
    FilterLayout.Parent = FilterFrame

    local function makeCheckbox(label, key)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 80, 1, 0)
        b.BackgroundColor3 = CONFIG.ScanTypes[key]
            and Color3.fromRGB(0, 120, 0) or Color3.fromRGB(60, 60, 60)
        b.Text = (CONFIG.ScanTypes[key] and "☑ " or "☐ ") .. label
        b.TextColor3 = Color3.fromRGB(255, 255, 255)
        b.Font = Enum.Font.SourceSans
        b.TextSize = 12
        b.Parent = FilterFrame
        track(b.MouseButton1Click:Connect(function()
            CONFIG.ScanTypes[key] = not CONFIG.ScanTypes[key]
            b.Text = (CONFIG.ScanTypes[key] and "☑ " or "☐ ") .. label
            b.BackgroundColor3 = CONFIG.ScanTypes[key]
                and Color3.fromRGB(0, 120, 0) or Color3.fromRGB(60, 60, 60)
        end))
        return b
    end

    makeCheckbox("Number", "Number")
    makeCheckbox("Int",    "Int")
    makeCheckbox("String", "String")
    makeCheckbox("Bool",   "Bool")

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
        UDim2.new(0.05, 0, 0, 114), UDim2.new(0.44, 0, 0, 40),
        Color3.fromRGB(0, 150, 0))
    local NextScanBtn = makeBtn("2️⃣ ОТСЕИВАНИЕ",
        UDim2.new(0.51, 0, 0, 114), UDim2.new(0.44, 0, 0, 40),
        Color3.fromRGB(255, 165, 0))
    NextScanBtn.Visible = false

    local UndoBtn = makeBtn("↶ НАЗАД",
        UDim2.new(0.05, 0, 0, 160), UDim2.new(0.2, 0, 0, 30),
        Color3.fromRGB(80, 80, 80))
    UndoBtn.Visible = false

    local ModifyBtn = makeBtn("💥 3️⃣ ИЗМЕНИТЬ ВСЕ",
        UDim2.new(0.27, 0, 0, 160), UDim2.new(0.68, 0, 0, 30),
        Color3.fromRGB(200, 0, 0))
    ModifyBtn.Visible = false

    -- Статус
    local Status = Instance.new("TextLabel")
    Status.Size = UDim2.new(0.9, 0, 0, 26)
    Status.Position = UDim2.new(0.05, 0, 0, 196)
    Status.Text = "Статус: ожидание..."
    Status.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    Status.TextColor3 = Color3.fromRGB(255, 255, 0)
    Status.Font = Enum.Font.SourceSans
    Status.TextSize = 12
    Status.TextWrapped = true
    Status.Parent = Content

    -- Список результатов
    local Scroll = Instance.new("ScrollingFrame")
    Scroll.Size = UDim2.new(0.9, 0, 0, 290)
    Scroll.Position = UDim2.new(0.05, 0, 0, 228)
    Scroll.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
    Scroll.BorderSizePixel = 1
    Scroll.BorderColor3 = Color3.fromRGB(100, 100, 100)
    Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    Scroll.ScrollBarThickness = 6
    Scroll.Parent = Content

    local UIList = Instance.new("UIListLayout")
    UIList.Padding = UDim.new(0, 2)
    UIList.Parent = Scroll

    local ResetBtn = makeBtn("🔄 СБРОСИТЬ",
        UDim2.new(0.05, 0, 0, 526), UDim2.new(0.9, 0, 0, 28),
        Color3.fromRGB(80, 80, 80))

    -- ===== ЛОГИКА =====

    local function debounce()
        local now = nowMs()
        if now - LastClick < CONFIG.DebounceMs then return false end
        LastClick = now
        return true
    end

    local function RenderResults(results)
        local toRemove = {}
        for _, c in ipairs(Scroll:GetChildren()) do
            if c:IsA("TextButton") or c:IsA("TextLabel") then
                table.insert(toRemove, c)
            end
        end
        for _, c in ipairs(toRemove) do c:Destroy() end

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
            btn.BackgroundColor3 = ModifiedSet[inst]
                and Color3.fromRGB(0, 80, 0) or Color3.fromRGB(30, 30, 30)
            btn.TextColor3 = Color3.fromRGB(220, 220, 220)
            btn.TextSize = 11
            btn.Font = Enum.Font.Code
            btn.TextXAlignment = Enum.TextXAlignment.Left
            local ok, path = pcall(function() return inst:GetFullName() end)
            local val = safeGetValue(inst)
            btn.Text = string.format("  [%s] %s", tostring(val), ok and path or "?")
            btn.Parent = Scroll

            track(btn.MouseButton1Click:Connect(function()
                if setclipboard then
                    -- Shift + клик = путь, обычный = значение
                    local isShift = UIS:IsKeyDown(Enum.KeyCode.LeftShift)
                    local text = isShift and (ok and path or "?") or tostring(val)
                    pcall(setclipboard, text)
                    Status.Text = "📋 Скопировано: " .. (isShift and "путь" or "значение")
                end
            end))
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
        -- сохраняем предыдущее состояние в историю
        if next(FoundAddresses) then
            local snap = {}
            for inst in pairs(FoundAddresses) do snap[inst] = true end
            table.insert(History, snap)
            if #History > 20 then table.remove(History, 1) end
            UndoBtn.Visible = true
        end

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
    track(FirstScanBtn.MouseButton1Click:Connect(function()
        if IsScanning or not debounce() then return end
        local value = tonumber(ValueInput.Text)
        if not value then Status.Text = "❌ Неверный формат числа!" return end
        IsScanning = true
        Status.Text = "⏳ Первый поиск..."
        RunService.Heartbeat:Wait()

        local ok, results, total = pcall(function()
            local r, t = FirstScan(value, function(n)
                Status.Text = string.format("⏳ Сканировано: %d...", n)
            end)
            return r, t
        end)

        IsScanning = false
        if not ok then Status.Text = "❌ Ошибка: " .. tostring(results) return end
        AllScanned = results
        UpdateResults(results, string.format("✅ [из %d]:", total))
    end))

    track(NextScanBtn.MouseButton1Click:Connect(function()
        if IsScanning or not debounce() then return end
        local value = tonumber(ValueInput.Text)
        if not value then Status.Text = "❌ Неверный формат числа!" return end
        IsScanning = true
        Status.Text = "⏳ Отсеивание..."
        RunService.Heartbeat:Wait()
        local results = NextScan(value)
        IsScanning = false
        UpdateResults(results, "🔎 После отсеивания:")
    end))

    track(ModifyBtn.MouseButton1Click:Connect(function()
        if not debounce() then return end
        local newValue = tonumber(NewValueInput.Text)
        if not newValue then Status.Text = "❌ Неверный формат!" return end
        local count, errors = 0, 0
        table.clear(ModifiedSet)
        for inst in pairs(FoundAddresses) do
            local ok = safeSetValue(inst, newValue)
            if ok then
                count = count + 1
                ModifiedSet[inst] = true
            else
                errors = errors + 1
            end
        end
        Status.Text = string.format("💰 Изменено: %d | Ошибок: %d", count, errors)
        local snap = {}
        for inst in pairs(FoundAddresses) do snap[inst] = true end
        local arr = {}
        for inst in pairs(FoundAddresses) do table.insert(arr, inst) end
        RenderResults(arr)
    end))

    track(UndoBtn.MouseButton1Click:Connect(function()
        if #History == 0 then return end
        local prev = table.remove(History)
        table.clear(FoundAddresses)
        local arr = {}
        for inst in pairs(prev) do
            FoundAddresses[inst] = true
            table.insert(arr, inst)
        end
        UpdateResults(arr, "↶ Возврат к предыдущему:")
        UndoBtn.Visible = #History > 0
    end))

    track(ResetBtn.MouseButton1Click:Connect(function()
        table.clear(FoundAddresses)
        table.clear(AllScanned)
        table.clear(History)
        table.clear(ModifiedSet)
        Status.Text = "🔄 Сброшено."
        NextScanBtn.Visible = false
        ModifyBtn.Visible = false
        UndoBtn.Visible = false
        ValueInput.Text = "0"
        NewValueInput.Text = "99999"
        RenderResults({})
    end))

    -- ===== DRAG (только заголовок) =====
    local dragging, dragStart, startPos
    track(Header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging, dragStart, startPos = true, input.Position, Frame.Position
        end
    end))
    track(Header.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end))
    track(UIS.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = input.Position - dragStart
            Frame.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end))

    -- ===== СВЕРНУТЬ / РАЗВЕРНУТЬ =====
    local minimized = false
    local FULL_SIZE = UDim2.new(0, 440, 0, 600)
    local MIN_SIZE  = UDim2.new(0, 440, 0, 34)
    track(MinimizeBtn.MouseButton1Click:Connect(function()
        minimized = not minimized
        TweenService:Create(Frame, TweenInfo.new(0.2, Enum.EasingStyle.Quad),
            {Size = minimized and MIN_SIZE or FULL_SIZE}):Play()
        MinimizeBtn.Text = minimized and "+" or "—"
    end))

    -- ===== ЗАКРЫТЬ (двойное подтверждение) =====
    local closeConfirmUntil = 0
    local closing = false
    track(CloseBtn.MouseButton1Click:Connect(function()
        if closing then return end
        local now = os.clock()
        if now < closeConfirmUntil then
            closing = true
            CloseBtn.Text = "..."
            local fade = TweenService:Create(Frame, TweenInfo.new(0.2),
                {BackgroundTransparency = 1})
            fade:Play()
            fade.Completed:Connect(function()
                cleanup()
                Gui:Destroy()
                log("GUI закрыт.")
            end)
        else
            closeConfirmUntil = now + 2.5
            CloseBtn.Text = "?"
            CloseBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
            Status.Text = "⚠ Нажмите ✖ ещё раз для закрытия"
            task.delay(2.5, function()
                if CloseBtn.Parent and not closing then
                    CloseBtn.Text = "✖"
                    CloseBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
                end
            end)
        end
    end))

    -- ===== ГОРЯЧИЕ КЛАВИШИ =====
    track(UIS.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == Enum.KeyCode.Delete then
            cleanup()
            Gui:Destroy()
            log("GUI закрыт (Delete).")
        elseif input.KeyCode == Enum.KeyCode.RightControl then
            minimized = not minimized
            TweenService:Create(Frame, TweenInfo.new(0.2, Enum.EasingStyle.Quad),
                {Size = minimized and MIN_SIZE or FULL_SIZE}):Play()
            MinimizeBtn.Text = minimized and "+" or "—"
        end
    end))

    log("GUI создан.")
end

-- ================= ЗАПУСК =================
CreateGUI()
print("[GBZ] Cheat Engine Scanner V5.0 активирован.")
