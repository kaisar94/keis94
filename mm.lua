-- Luau, Roblox executor, client-side
-- Цель: Kaisar Proxy — RemoteEvent MITM с fallback-цепочкой хуков
-- Хук-цепочка: hookmetamethod → hookfunction → rawset __namecall → ручной режим

local Players = game:GetService("Players")
local UIS     = game:GetService("UserInputService")
local HS      = game:GetService("HttpService")
local RS      = game:GetService("ReplicatedStorage")
local LP      = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui", 10) or LP:FindFirstChildOfClass("PlayerGui")

-- Чистим старые копии
if PlayerGui then
    for _, old in ipairs(PlayerGui:GetChildren()) do
        if old:IsA("ScreenGui") and old.Name == "KaisarProxy" then
            pcall(function() old:Destroy() end)
        end
    end
end

-- ═══════════════════════════════════════════════════════════
-- LOG
-- ═══════════════════════════════════════════════════════════
local LogLines = {}
local LogLabel
local function Log(msg)
    local line = ("[%s] %s"):format(os.date("%H:%M:%S"), tostring(msg))
    table.insert(LogLines, 1, line)
    if #LogLines > 200 then table.remove(LogLines) end
    if LogLabel then
        local from = math.max(1, #LogLines - 8)
        LogLabel.Text = table.concat(LogLines, "\n", from)
    end
    print("[Kaisar] "..line)
end

-- ═══════════════════════════════════════════════════════════
-- UI TOOLKIT
-- ═══════════════════════════════════════════════════════════
local C = {
    bg = Color3.fromRGB(16,16,20), bg2 = Color3.fromRGB(24,24,30),
    bg3 = Color3.fromRGB(34,34,44), bg4 = Color3.fromRGB(44,44,56),
    accent = Color3.fromRGB(90,170,255), green = Color3.fromRGB(110,200,120),
    red = Color3.fromRGB(220,90,90), gold = Color3.fromRGB(240,200,90),
    text = Color3.fromRGB(230,230,240), dim = Color3.fromRGB(150,150,170),
    border = Color3.fromRGB(60,60,80),
}

local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function round(o, r)
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 6); c.Parent = o
end
local function stroke(o, col, th)
    local s = Instance.new("UIStroke"); s.Color = col or C.border; s.Thickness = th or 1; s.Parent = o
end
local function pad(o, p)
    local pd = Instance.new("UIPadding")
    pd.PaddingTop = UDim.new(0, p); pd.PaddingBottom = UDim.new(0, p)
    pd.PaddingLeft = UDim.new(0, p); pd.PaddingRight = UDim.new(0, p)
    pd.Parent = o
end

if not PlayerGui then
    warn("[Kaisar] PlayerGui не найден")
    return
end

local gui = Instance.new("ScreenGui")
gui.Name = "KaisarProxy"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
gui.Parent = PlayerGui

local win = mk("Frame", {
    Size = UDim2.new(0, 980, 0, 640),
    Position = UDim2.new(0.5, -490, 0.5, -320),
    BackgroundColor3 = C.bg, BorderSizePixel = 0,
    Active = true, ZIndex = 1,
}, gui)
round(win, 10); stroke(win, C.border, 1)

local title = mk("TextLabel", {
    Size = UDim2.new(1, -90, 0, 36), Position = UDim2.new(0, 14, 0, 0),
    BackgroundTransparency = 1,
    Text = "Kaisar Proxy — RemoteEvent MITM",
    TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 16,
    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2,
}, win)

local closeBtn = mk("TextButton", {
    Size = UDim2.new(0, 30, 0, 28), Position = UDim2.new(1, -38, 0, 4),
    BackgroundColor3 = C.red, BorderSizePixel = 0,
    Text = "×", TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamBold, TextSize = 18,
    AutoButtonColor = true, ZIndex = 3,
}, win)
round(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

-- Drag
do
    local dragging, dragStart, startPos = false, nil, nil
    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true; dragStart = input.Position; startPos = win.Position
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = input.Position - dragStart
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X,
                                     startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

-- ═══════════════════════════════════════════════════════════
-- TOOLBAR
-- ═══════════════════════════════════════════════════════════
local toolbar = mk("Frame", {
    Size = UDim2.new(1, -16, 0, 38), Position = UDim2.new(0, 8, 0, 38),
    BackgroundColor3 = C.bg2, BorderSizePixel = 0, Active = true, ZIndex = 2,
}, win)
round(toolbar, 6); stroke(toolbar, C.border, 1)

local function toolbarBtn(label, color, xPos)
    local b = mk("TextButton", {
        Size = UDim2.new(0, 88, 0, 28),
        Position = UDim2.new(0, xPos, 0.5, -14),
        BackgroundColor3 = color or C.bg3, BorderSizePixel = 0,
        Text = label, TextColor3 = C.text,
        Font = Enum.Font.GothamMedium, TextSize = 12,
        AutoButtonColor = true, Active = true, ZIndex = 3,
    }, toolbar)
    round(b, 4); stroke(b, C.border, 1)
    return b
end

local startBtn  = toolbarBtn("▶ START",  C.green, 5)
local pauseBtn  = toolbarBtn("⏸ PAUSE",  C.gold,  97)
local clearBtn  = toolbarBtn("🗑 CLEAR",  C.bg3,   189)
local scanBtn   = toolbarBtn("📋 SCAN",   C.accent,281)
local testBtn   = toolbarBtn("✔ TEST",    C.bg4,   373)

local statusIndicator = mk("TextLabel", {
    Size = UDim2.new(0, 220, 0, 28), Position = UDim2.new(1, -225, 0.5, -14),
    BackgroundTransparency = 1, Text = "⚪ STOPPED",
    TextColor3 = C.dim, Font = Enum.Font.GothamBold, TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3,
}, toolbar)

local hookStatusLabel = mk("TextLabel", {
    Size = UDim2.new(0, 220, 0, 28), Position = UDim2.new(1, -225, 0.5, -14),
    BackgroundTransparency = 1, Text = "⚪ STOPPED",
    TextColor3 = C.dim, Font = Enum.Font.GothamBold, TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3,
}, toolbar)
hookStatusLabel.Parent = nil -- убран

-- Поиск
local searchRow = mk("Frame", {
    Size = UDim2.new(1, -16, 0, 28), Position = UDim2.new(0, 8, 0, 80),
    BackgroundColor3 = C.bg3, BorderSizePixel = 0, ZIndex = 2,
}, win)
round(searchRow, 4); stroke(searchRow, C.border, 1); pad(searchRow, 4)

local searchBox = mk("TextBox", {
    Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Text = "", PlaceholderText = "🔍 Фильтр по имени ремоута...",
    PlaceholderColor3 = C.dim, TextColor3 = C.text,
    Font = Enum.Font.Gotham, TextSize = 12,
    ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
}, searchRow)

-- ═══════════════════════════════════════════════════════════
-- ПАНЕЛИ
-- ═══════════════════════════════════════════════════════════
local HAS_AUTOSIZE = pcall(function() return Enum.AutomaticSize.Y end)

local leftPanel = mk("Frame", {
    Size = UDim2.new(0, 360, 0, 320), Position = UDim2.new(0, 8, 0, 112),
    BackgroundColor3 = C.bg2, BorderSizePixel = 0, ZIndex = 2,
}, win)
round(leftPanel, 6); stroke(leftPanel, C.border, 1)

local leftHeader = mk("TextLabel", {
    Size = UDim2.new(1, -12, 0, 22), Position = UDim2.new(0, 6, 0, 4),
    BackgroundTransparency = 1, Text = "Запросы (0)",
    TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
}, leftPanel)

local requestScroll = mk("ScrollingFrame", {
    Size = UDim2.new(1, -8, 1, -32), Position = UDim2.new(0, 4, 0, 28),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ScrollBarThickness = 4, ScrollBarImageColor3 = C.accent, ZIndex = 2,
}, leftPanel)
if HAS_AUTOSIZE then
    pcall(function() requestScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
end
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, requestScroll)

local rightPanel = mk("Frame", {
    Size = UDim2.new(1, -384, 0, 320), Position = UDim2.new(0, 372, 0, 112),
    BackgroundColor3 = C.bg2, BorderSizePixel = 0, ZIndex = 2,
}, win)
round(rightPanel, 6); stroke(rightPanel, C.border, 1)

local detailScroll = mk("ScrollingFrame", {
    Size = UDim2.new(1, -12, 1, -12), Position = UDim2.new(0, 6, 0, 6),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ScrollBarThickness = 4, ScrollBarImageColor3 = C.accent, ZIndex = 2,
}, rightPanel)
if HAS_AUTOSIZE then
    pcall(function() detailScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y end)
end
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, detailScroll)

local logPanel = mk("Frame", {
    Size = UDim2.new(1, -16, 0, 88), Position = UDim2.new(0, 8, 1, -96),
    BackgroundColor3 = C.bg2, BorderSizePixel = 0, ZIndex = 2,
}, win)
round(logPanel, 6); stroke(logPanel, C.border, 1); pad(logPanel, 4)

LogLabel = mk("TextLabel", {
    Size = UDim2.new(1, -8, 1, -8), Position = UDim2.new(0, 4, 0, 4),
    BackgroundTransparency = 1, Text = "Лог: готов",
    TextColor3 = C.dim, Font = Enum.Font.Code, TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextWrapped = true, ZIndex = 3,
}, logPanel)

-- ═══════════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════════
local State = {
    Capturing = false, Replaying = false,
    Requests = {}, SelectedId = nil, Selected = nil,
    Filter = "", BlockRules = {}, NextId = 1,
    HookOK = false, HookMethod = "none",
    BulkCount = 1000, BulkDelay = 0.05,
    AllRemotes = {},
}

local refreshRequestList, selectRequest, rebuildDetail, refreshBlockList

-- ═══════════════════════════════════════════════════════════
-- SERIALIZE
-- ═══════════════════════════════════════════════════════════
local function serialize(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "string"  then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if v == nil then return "nil" end
    if typeof and typeof(v) == "Instance" then
        return "<"..v.Name.." ("..v.ClassName..")>"
    end
    if t == "table" then
        if depth > 2 then return "{...}" end
        local p = {}
        for k, val in pairs(v) do
            table.insert(p, ("%s=%s"):format(tostring(k), serialize(val, depth+1)))
        end
        return "{"..table.concat(p, ",").."}"
    end
    if t == "EnumItem" then return tostring(v) end
    return "<"..t..">"
end

local function argsToString(args)
    local p = {}
    for i = 1, #args do p[i] = serialize(args[i]) end
    return table.concat(p, ", ")
end

-- ═══════════════════════════════════════════════════════════
-- ХУК-ЦЕПОЧКА
-- ═══════════════════════════════════════════════════════════
local function captureHandler(self, m, args, callOriginal)
    if State.Replaying or not State.Capturing then
        return callOriginal()
    end
    local okN, fullPath = pcall(function() return self:GetFullName() end)
    local name = self.Name
    local id = State.NextId
    State.NextId += 1
    table.insert(State.Requests, {
        id = id, name = name, path = okN and fullPath or "?",
        method = m, remote = self, args = args, time = os.date("%H:%M:%S"),
        type = (m == "FireServer") and "RemoteEvent" or "RemoteFunction",
    })
    if #State.Requests > 1000 then table.remove(State.Requests, 1) end
    Log(("→ %s(%s)"):format(name, argsToString(args)))
    task.spawn(function() pcall(refreshRequestList) end)
    if State.BlockRules[name] then
        Log("🚫 BLOCKED: "..name)
        return
    end
    return callOriginal()
end

local function tryHookMetamethod()
    if type(hookmetamethod) ~= "function" then return false end
    local ok = pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            local m = getnamecallmethod and getnamecallmethod() or ""
            if m == "FireServer" or m == "InvokeServer" then
                return captureHandler(self, m, {...}, function() return old(self, ...) end)
            end
            return old(self, ...)
        end)
    end)
    return ok
end

local function tryHookFunction()
    if type(hookfunction) ~= "function" then return false end
    if typeof ~= "function" then return false end
    local ok = pcall(function()
        local mt = getrawmetatable(game)
        local old
        old = hookfunction(mt.__namecall, function(self, ...)
            local m = getnamecallmethod and getnamecallmethod() or ""
            if m == "FireServer" or m == "InvokeServer" then
                return captureHandler(self, m, {...}, function() return old(self, ...) end)
            end
            return old(self, ...)
        end)
    end)
    return ok
end

local function tryRawSet()
    if type(getrawmetatable) ~= "function" then return false end
    if type(setreadonly) ~= "function" then return false end
    local ok = pcall(function()
        local mt = getrawmetatable(game)
        setreadonly(mt, false)
        local old = mt.__namecall
        mt.__namecall = newcclosure(function(self, ...)
            local m = getnamecallmethod and getnamecallmethod() or ""
            if m == "FireServer" or m == "InvokeServer" then
                return captureHandler(self, m, {...}, function() return old(self, ...) end)
            end
            return old(self, ...)
        end)
        setreadonly(mt, true)
    end)
    return ok
end

local function installHook()
    if State.HookOK then return true end

    if tryHookMetamethod() then
        State.HookOK = true; State.HookMethod = "hookmetamethod"
        Log("Hook: hookmetamethod ✓"); return true
    end
    Log("hookmetamethod недоступен — пробую hookfunction...")

    if tryHookFunction() then
        State.HookOK = true; State.HookMethod = "hookfunction"
        Log("Hook: hookfunction ✓"); return true
    end
    Log("hookfunction недоступен — пробую rawset __namecall...")

    if tryRawSet() then
        State.HookOK = true; State.HookMethod = "rawset"
        Log("Hook: rawset __namecall ✓"); return true
    end

    Log("ERR: ни один метод хука не сработал.")
    Log("→ Авто-захват недоступен. Жми 📋 SCAN — увидишь все ремоуты, потом выбирай вручную.")
    return false
end

-- ═══════════════════════════════════════════════════════════
-- SCAN REMOTES (ручной режим без хука)
-- ═══════════════════════════════════════════════════════════
local function scanAllRemotes()
    State.AllRemotes = {}
    local roots = {RS, LP, game:GetService("Workspace"), game:GetService("ReplicatedFirst")}
    for _, root in ipairs(roots) do
        if root then
            local ok, desc = pcall(function() return root:GetDescendants() end)
            if ok and desc then
                for _, obj in ipairs(desc) do
                    if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                        table.insert(State.AllRemotes, {
                            obj = obj, name = obj.Name,
                            class = obj.ClassName,
                            path = obj:GetFullName(),
                        })
                    end
                end
            end
        end
    end
    Log(("Найдено ремоутов: %d"):format(#State.AllRemotes))
    return State.AllRemotes
end

-- ═══════════════════════════════════════════════════════════
-- REQUEST LIST
-- ═══════════════════════════════════════════════════════════
local requestItems = {}

local function matchesFilter(entry)
    if State.Filter == "" then return true end
    return string.find(string.lower(entry.name), string.lower(State.Filter), 1, true) ~= nil
end

refreshRequestList = function()
    local visibleCount = 0
    for _, entry in ipairs(State.Requests) do
        if matchesFilter(entry) then visibleCount += 1 end
    end
    leftHeader.Text = ("Запросы (%d / %d)"):format(visibleCount, #State.Requests)

    for _, entry in ipairs(State.Requests) do
        if matchesFilter(entry) then
            if not requestItems[entry.id] then
                local btn = mk("TextButton", {
                    Size = UDim2.new(1, 0, 0, 22),
                    BackgroundColor3 = C.bg3, BorderSizePixel = 0,
                    Text = ("[%s] %s"):format(entry.time, entry.name),
                    TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    AutoButtonColor = true, Active = true, ZIndex = 3,
                }, requestScroll)
                round(btn, 3); pad(btn, 4)
                requestItems[entry.id] = btn
                btn.MouseButton1Click:Connect(function()
                    pcall(function() selectRequest(entry.id) end)
                end)
            end
            requestItems[entry.id].Visible = true
            requestItems[entry.id].BackgroundColor3 = (State.SelectedId == entry.id) and C.accent or C.bg3
        elseif requestItems[entry.id] then
            requestItems[entry.id].Visible = false
        end
    end

    if not HAS_AUTOSIZE then
        local totalH = 0
        for _, c in ipairs(requestScroll:GetChildren()) do
            if c:IsA("TextButton") and c.Visible then
                totalH = totalH + c.Size.Y.Offset + 2
            end
        end
        requestScroll.CanvasSize = UDim2.new(0, 0, 0, totalH + 10)
    end
end

-- ═══════════════════════════════════════════════════════════
-- DETAIL PANEL
-- ═══════════════════════════════════════════════════════════
local function clearChildren(parent)
    for _, c in ipairs(parent:GetChildren()) do
        if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
            c:Destroy()
        end
    end
end

local function detailRow(parent, label, value, color)
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 22),
        BackgroundColor3 = C.bg3, BorderSizePixel = 0, ZIndex = 3,
    }, parent)
    round(f, 4); stroke(f, C.border, 1); pad(f, 4)
    mk("TextLabel", {
        Size = UDim2.new(0, 110, 1, 0), BackgroundTransparency = 1,
        Text = label, TextColor3 = C.dim,
        Font = Enum.Font.GothamMedium, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
    }, f)
    if #value > 55 then value = value:sub(1, 52).."..." end
    mk("TextLabel", {
        Size = UDim2.new(1, -110, 1, 0), Position = UDim2.new(0, 110, 0, 0),
        BackgroundTransparency = 1, Text = value, TextColor3 = color or C.text,
        Font = Enum.Font.Code, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
    }, f)
end

local function argEditor(parent, arg, idx, onChange)
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundColor3 = C.bg4, BorderSizePixel = 0, ZIndex = 3,
    }, parent)
    round(f, 4); stroke(f, C.border, 1); pad(f, 4)
    mk("TextLabel", {
        Size = UDim2.new(0, 32, 1, 0), BackgroundTransparency = 1,
        Text = "["..tostring(idx).."]", TextColor3 = C.accent,
        Font = Enum.Font.GothamBold, TextSize = 11, ZIndex = 4,
    }, f)
    local t = type(arg)
    if t == "number" or t == "string" or t == "boolean" then
        local tb = mk("TextBox", {
            Size = UDim2.new(1, -40, 1, 0), Position = UDim2.new(0, 36, 0, 0),
            BackgroundColor3 = C.bg2, BorderSizePixel = 0,
            Text = tostring(arg), TextColor3 = C.text,
            Font = Enum.Font.Code, TextSize = 11,
            ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
        }, f)
        round(tb, 3); stroke(tb, C.border, 1); pad(tb, 3)
        tb.FocusLost:Connect(function()
            local newText = tb.Text
            local newVal
            if t == "number" then newVal = tonumber(newText) or arg
            elseif t == "boolean" then newVal = newText:lower() == "true"
            else newVal = newText end
            onChange(idx, newVal)
        end)
    else
        mk("TextLabel", {
            Size = UDim2.new(1, -40, 1, 0), Position = UDim2.new(0, 36, 0, 0),
            BackgroundTransparency = 1, Text = serialize(arg).."  (readonly)",
            TextColor3 = C.dim, Font = Enum.Font.Code, TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
        }, f)
    end
end

local function smallButton(parent, label, color, callback)
    local b = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = color or C.bg4, BorderSizePixel = 0,
        Text = label, TextColor3 = C.text,
        Font = Enum.Font.GothamMedium, TextSize = 12,
        AutoButtonColor = true, Active = true, ZIndex = 4,
    }, parent)
    round(b, 4); stroke(b, C.border, 1)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(callback)
        if not ok then Log("ERR: "..tostring(err)) end
    end)
    return b
end

-- Ручной FireServer через форму аргументов (когда хука нет)
local function manualFireDialog()
    local entry = State.Selected
    if not entry then Log("ERR: сначала выбери ремоут в 📋 SCAN или запрос слева"); return end
    Log("Ручной режим: буду слать аргументы из полей выше ×"..State.BulkCount)

    task.spawn(function()
        State.Replaying = true
        local ok, fail = 0, 0
        for i = 1, State.BulkCount do
            local good = pcall(function()
                if entry.method == "FireServer" or entry.method == nil then
                    if entry.remote then
                        entry.remote:FireServer(table.unpack(entry.args or {}))
                    end
                else
                    if entry.remote then
                        entry.remote:InvokeServer(table.unpack(entry.args or {}))
                    end
                end
            end)
            if good then ok += 1 else fail += 1 end
            if State.BulkDelay > 0 then task.wait(State.BulkDelay) end
            if i % 50 == 0 then Log(("↻ %d/%d..."):format(i, State.BulkCount)) end
        end
        State.Replaying = false
        Log(("↻ Готово: %d ок, %d fail"):format(ok, fail))
    end)
end

rebuildDetail = function()
    clearChildren(detailScroll)
    local entry = State.Selected
    if not entry then
        mk("TextLabel", {
            Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1,
            Text = "← Выбери запрос слева или жми 📋 SCAN",
            TextColor3 = C.dim, Font = Enum.Font.GothamMedium, TextSize = 14, ZIndex = 3,
        }, detailScroll)
        return
    end

    detailRow(detailScroll, "ID:",    tostring(entry.id or "?"))
    detailRow(detailScroll, "Имя:",   entry.name, C.accent)
    detailRow(detailScroll, "Метод:", entry.method or "FireServer")
    detailRow(detailScroll, "Тип:",   entry.type or entry.class or "?")
    detailRow(detailScroll, "Путь:",  entry.path or "?")
    detailRow(detailScroll, "Время:", entry.time or "—")

    local argCount = #(entry.args or {})
    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1,
        Text = ("Аргументы (%d):"):format(argCount),
        TextColor3 = C.gold, Font = Enum.Font.GothamBold, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
    }, detailScroll)

    entry.args = entry.args or {}
    for i = 1, argCount do
        argEditor(detailScroll, entry.args[i], i, function(idx, val)
            entry.args[idx] = val
            Log(("✏ arg[%d] = %s"):format(idx, serialize(val)))
        end)
    end

    -- Добавить аргумент
    smallButton(detailScroll, "➕ Добавить аргумент (number)", C.bg3, function()
        table.insert(entry.args, 1)
        rebuildDetail()
        Log("Аргумент добавлен, всего: "..#entry.args)
    end)

    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1,
        Text = "Действия:", TextColor3 = C.gold,
        Font = Enum.Font.GothamBold, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
    }, detailScroll)

    smallButton(detailScroll, "▶ Replay × 1", C.green, function()
        if State.Replaying then return end
        task.spawn(function()
            State.Replaying = true
            local ok, err = pcall(function()
                if entry.remote then
                    if (entry.method or "FireServer") == "FireServer" then
                        entry.remote:FireServer(table.unpack(entry.args))
                    else
                        entry.remote:InvokeServer(table.unpack(entry.args))
                    end
                end
            end)
            State.Replaying = false
            if ok then Log(("↻ Replayed %s(%s)"):format(entry.name, argsToString(entry.args)))
            else Log("ERR replay: "..tostring(err)) end
        end)
    end)

    smallButton(detailScroll, ("▶ Fire × %d (Bulk)"):format(State.BulkCount), C.accent, manualFireDialog)

    smallButton(detailScroll, "🚫 Добавить в BLOCK", C.red, function()
        State.BlockRules[entry.name] = true
        Log("🚫 Block: "..entry.name)
        refreshBlockList()
    end)

    smallButton(detailScroll, "🗑 Удалить", nil, function()
        for i, e in ipairs(State.Requests) do
            if e.id == entry.id then table.remove(State.Requests, i); break end
        end
        State.Selected = nil; State.SelectedId = nil
        rebuildDetail(); refreshRequestList()
    end)
end

selectRequest = function(id)
    State.SelectedId = id; State.Selected = nil
    for _, e in ipairs(State.Requests) do
        if e.id == id then State.Selected = e; break end
    end
    rebuildDetail(); refreshRequestList()
end

-- ═══════════════════════════════════════════════════════════
-- BULK HOST
-- ═══════════════════════════════════════════════════════════
local bulkHost = mk("Frame", {
    Size = UDim2.new(0, 360, 0, 90), Position = UDim2.new(0, 8, 0, 440),
    BackgroundColor3 = C.bg2, BorderSizePixel = 0, ZIndex = 2,
}, win)
round(bulkHost, 6); stroke(bulkHost, C.border, 1); pad(bulkHost, 6)

mk("TextLabel", {
    Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1,
    Text = "Bulk Replay", TextColor3 = C.accent,
    Font = Enum.Font.GothamBold, TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
}, bulkHost)

local function bulkInput(label, def, yPos)
    local row = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0, yPos),
        BackgroundColor3 = C.bg3, BorderSizePixel = 0, ZIndex = 3,
    }, bulkHost)
    round(row, 4); stroke(row, C.border, 1); pad(row, 3)
    mk("TextLabel", {
        Size = UDim2.new(0, 90, 1, 0), BackgroundTransparency = 1,
        Text = label, TextColor3 = C.dim,
        Font = Enum.Font.GothamMedium, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
    }, row)
    local tb = mk("TextBox", {
        Size = UDim2.new(1, -90, 1, 0), Position = UDim2.new(0, 90, 0, 0),
        BackgroundColor3 = C.bg2, BorderSizePixel = 0,
        Text = tostring(def), TextColor3 = C.text,
        Font = Enum.Font.Code, TextSize = 11,
        ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
    }, row)
    round(tb, 3); stroke(tb, C.border, 1); pad(tb, 3)
    return tb
end

local bulkCountBox = bulkInput("Count:", 1000, 22)
bulkCountBox.FocusLost:Connect(function()
    local n = tonumber(bulkCountBox.Text)
    if n and n > 0 then State.BulkCount = n; Log("Bulk count = "..n) end
end)

local bulkDelayBox = bulkInput("Delay:", 0.05, 52)
bulkDelayBox.FocusLost:Connect(function()
    local d = tonumber(bulkDelayBox.Text)
    if d and d >= 0 then State.BulkDelay = d; Log("Bulk delay = "..d) end
end)

-- ═══════════════════════════════════════════════════════════
-- BLOCK HOST
-- ═══════════════════════════════════════════════════════════
local blockHost = mk("Frame", {
    Size = UDim2.new(1, -384, 0, 90), Position = UDim2.new(0, 372, 0, 440),
    BackgroundColor3 = C.bg2, BorderSizePixel = 0, ZIndex = 2,
}, win)
round(blockHost, 6); stroke(blockHost, C.border, 1); pad(blockHost, 6)

mk("TextLabel", {
    Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1,
    Text = "Blocked Remotes", TextColor3 = C.red,
    Font = Enum.Font.GothamBold, TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
}, blockHost)

local blockScroll = mk("ScrollingFrame", {
    Size = UDim2.new(1, 0, 1, -24), Position = UDim2.new(0, 0, 0, 22),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ScrollBarThickness = 3, ScrollBarImageColor3 = C.red, ZIndex = 3,
}, blockHost)
mk("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 4),
    VerticalAlignment = Enum.VerticalAlignment.Top,
}, blockScroll)

refreshBlockList = function()
    for _, c in ipairs(blockScroll:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    local xPos = 0
    for name, _ in pairs(State.BlockRules) do
        local chip = mk("TextButton", {
            Size = UDim2.new(0, #name * 8 + 40, 0, 22),
            Position = UDim2.new(0, xPos, 0, 0),
            BackgroundColor3 = C.bg4, BorderSizePixel = 0,
            Text = name.."  ×", TextColor3 = C.text,
            Font = Enum.Font.GothamMedium, TextSize = 11,
            AutoButtonColor = true, Active = true, ZIndex = 4,
        }, blockScroll)
        round(chip, 11); stroke(chip, C.red, 1)
        xPos = xPos + #name * 8 + 46
        chip.MouseButton1Click:Connect(function()
            State.BlockRules[name] = nil
            Log("Block removed: "..name)
            refreshBlockList()
        end)
    end
end

-- ═══════════════════════════════════════════════════════════
-- TOOLBAR ACTIONS
-- ═══════════════════════════════════════════════════════════
testBtn.MouseButton1Click:Connect(function()
    Log("✔ TEST: клики работают")
    Log("Hook метод: "..State.HookMethod)
end)

startBtn.MouseButton1Click:Connect(function()
    Log("START нажат")
    local ok, err = pcall(function()
        if not installHook() then
            Log("Hook не установлен — включён ручной режим")
            Log("Жми 📋 SCAN, выбирай ремоут в списке, потом Replay справа")
            State.Capturing = false
            statusIndicator.Text = "📋 MANUAL"
            statusIndicator.TextColor3 = C.gold
            return
        end
        State.Capturing = true
        statusIndicator.Text = "🔴 CAPTURING"
        statusIndicator.TextColor3 = C.red
        Log("Capture ON — жми действие в игре")
    end)
    if not ok then Log("ERR: "..tostring(err)) end
end)

pauseBtn.MouseButton1Click:Connect(function()
    Log("PAUSE нажат")
    local ok = pcall(function()
        State.Capturing = not State.Capturing
        if State.Capturing then
            statusIndicator.Text = "🔴 CAPTURING"
            statusIndicator.TextColor3 = C.red
            Log("Capture ON")
        else
            statusIndicator.Text = "⏸ PAUSED"
            statusIndicator.TextColor3 = C.gold
            Log("Capture PAUSED")
        end
    end)
    if not ok then Log("ERR pause") end
end)

clearBtn.MouseButton1Click:Connect(function()
    Log("CLEAR нажат")
    pcall(function()
        State.Requests = {}
        State.Selected = nil; State.SelectedId = nil
        for _, btn in pairs(requestItems) do btn:Destroy() end
        requestItems = {}
        refreshRequestList(); rebuildDetail()
        Log("Очищено")
    end)
end)

scanBtn.MouseButton1Click:Connect(function()
    Log("SCAN нажат — ищу все RemoteEvent/RemoteFunction")
    local ok, err = pcall(function()
        local remotes = scanAllRemotes()
        if #remotes == 0 then Log("Ремоутов не найдено"); return end

        -- Заливаем в State.Requests для просмотра
        State.Requests = {}
        requestItems = {}
        for i, r in ipairs(remotes) do
            local id = State.NextId
            State.NextId += 1
            table.insert(State.Requests, {
                id = id, name = r.name,
                path = r.path, method = "FireServer",
                type = r.class, remote = r.obj,
                args = {}, time = "scan",
            })
        end
        refreshRequestList()
        Log(("Добавлено в список: %d ремоутов"):format(#remotes))
        Log("Кликай любой — справа форма. Fire × N отправит с аргументами (пусто = без аргументов).")
    end)
    if not ok then Log("ERR SCAN: "..tostring(err)) end
end)

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
    State.Filter = searchBox.Text
    pcall(refreshRequestList)
end)

-- ═══════════════════════════════════════════════════════════
-- BOOT
-- ═══════════════════════════════════════════════════════════
pcall(refreshRequestList)
pcall(rebuildDetail)
pcall(refreshBlockList)

Log("Kaisar Proxy готов | Executor: "..tostring(identifyexecutor and identifyexecutor() or "?"))
Log("Доступные методы хука:")
Log("  hookmetamethod: "..tostring(type(hookmetamethod) == "function"))
Log("  hookfunction:   "..tostring(type(hookfunction) == "function"))
Log("  getrawmetatable: "..tostring(type(getrawmetatable) == "function"))
Log("  setreadonly:    "..tostring(type(setreadonly) == "function"))
Log("Порядок: START (или SCAN при отсутствии хука) → действие → Replay")
