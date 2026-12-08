-- Luau, Roblox executor, client-side
-- Цель: Grow a Space Garden — автономный suite (Recon → Analyze → Exploit) с собственным GUI
-- Зависимости: только стандартные сервисы Roblox (Instance.new, hookmetamethod, writefile опционально)
-- Никаких внешних библиотек (Rayfield не используется)

local Players    = game:GetService("Players")
local RS         = game:GetService("ReplicatedStorage")
local RF         = game:GetService("ReplicatedFirst")
local WS         = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")
local LP         = Players.LocalPlayer

-- ═══════════════════════════════════════════════════════════
-- LOG
-- ═══════════════════════════════════════════════════════════
local LogLines = {}
local LogLabel
local function Log(level, msg)
    local line = ("[%s][%s] %s"):format(os.date("%H:%M:%S"), level, tostring(msg))
    table.insert(LogLines, 1, line)
    if #LogLines > 250 then table.remove(LogLines) end
    if LogLabel then
        local top = math.min(#LogLines, 60)
        LogLabel.Text = table.concat(LogLines, "\n", 1, top)
    end
    print("[Kaisar] " .. line)
end
local Info  = function(m) Log("OK",   m) end
local WarnL = function(m) Log("WARN", m) end
local Err   = function(m) Log("ERR",  m) end

local function Try(fn, label)
    local ok, res = pcall(fn)
    if ok then return res end
    Err((label or "call").." -> "..tostring(res))
    return nil
end

local function serialize(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "string"  then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if v == nil then return "nil" end
    if typeof and typeof(v) == "Instance" then
        return "<"..v:GetFullName().." ("..v.ClassName..")>"
    end
    if t == "table" then
        if depth > 3 then return "{...}" end
        local p = {}
        for k, val in pairs(v) do
            table.insert(p, ("[%s]=%s"):format(serialize(k, depth+1), serialize(val, depth+1)))
        end
        return "{"..table.concat(p, ", ").."}"
    end
    return "<"..t..">"
end

-- ═══════════════════════════════════════════════════════════
-- STATE
-- ═══════════════════════════════════════════════════════════
local State = {
    Executor   = (identifyexecutor and identifyexecutor()) or "?",
    AllRemotes = {},
    KeyRemotes = {},
    Captured   = {},
    Capturing  = false,
}

local KEY_REMOTE_NAMES = {
    "SeedPackGiverEvent","Sell_Item","Sell_Inventory","Plant_RE",
    "BuyPetEgg","BuySeedStock","BuyGearStock","Harvest_RE","Water_RE",
}

-- ═══════════════════════════════════════════════════════════
-- UI TOOLKIT
-- ═══════════════════════════════════════════════════════════
local COLORS = {
    bg        = Color3.fromRGB(18, 18, 22),
    bg2       = Color3.fromRGB(26, 26, 32),
    bg3       = Color3.fromRGB(34, 34, 42),
    accent    = Color3.fromRGB(80, 160, 255),
    accent2   = Color3.fromRGB(120, 200, 120),
    text      = Color3.fromRGB(230, 230, 240),
    textDim   = Color3.fromRGB(150, 150, 170),
    border    = Color3.fromRGB(60, 60, 80),
    danger    = Color3.fromRGB(220, 80, 80),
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
    local s = Instance.new("UIStroke")
    s.Color = col or COLORS.border; s.Thickness = th or 1; s.Parent = o
end
local function pad(o, p)
    local pd = Instance.new("UIPadding")
    pd.PaddingTop = UDim.new(0, p); pd.PaddingBottom = UDim.new(0, p)
    pd.PaddingLeft = UDim.new(0, p); pd.PaddingRight = UDim.new(0, p)
    pd.Parent = o
end

-- Главный ScreenGui
local gui = Instance.new("ScreenGui")
gui.Name = "KaisarUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.Parent = LP:WaitForChild("PlayerGui")

-- Главное окно
local win = mk("Frame", {
    Size = UDim2.new(0, 680, 0, 480),
    Position = UDim2.new(0.5, -340, 0.5, -240),
    BackgroundColor3 = COLORS.bg,
    BorderSizePixel = 0,
    Active = true,
}, gui)
round(win, 10); stroke(win, COLORS.border, 1)

-- Заголовок
local title = mk("TextLabel", {
    Size = UDim2.new(1, -90, 0, 40),
    Position = UDim2.new(0, 14, 0, 0),
    BackgroundTransparency = 1,
    Text = "Kaisar | Space Garden Suite",
    TextColor3 = COLORS.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 18,
    TextXAlignment = Enum.TextXAlignment.Left,
}, win)

-- Кнопка закрытия
local close = mk("TextButton", {
    Size = UDim2.new(0, 30, 0, 30),
    Position = UDim2.new(1, -40, 0, 5),
    BackgroundColor3 = COLORS.danger,
    BorderSizePixel = 0,
    Text = "×",
    TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamBold,
    TextSize = 20,
    AutoButtonColor = true,
}, win)
round(close, 6)
close.MouseButton1Click:Connect(function() gui:Destroy() end)

-- Перетаскивание окна
do
    local drag, start, startPos
    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = true
            start = input.Position
            startPos = win.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then drag = false end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if drag and input.UserInputType == Enum.UserInputType.MouseMovement then
            local d = input.Position - start
            win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

-- Табы (левая панель)
local tabBar = mk("Frame", {
    Size = UDim2.new(0, 140, 1, -50),
    Position = UDim2.new(0, 8, 0, 44),
    BackgroundColor3 = COLORS.bg2,
    BorderSizePixel = 0,
}, win)
round(tabBar, 8); stroke(tabBar, COLORS.border, 1); pad(tabBar, 6)

local tabList = mk("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 4),
}, tabBar)

-- Контент (правая панель)
local contentHost = mk("Frame", {
    Size = UDim2.new(1, -164, 1, -50),
    Position = UDim2.new(0, 156, 0, 44),
    BackgroundColor3 = COLORS.bg2,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, win)
round(contentHost, 8); stroke(contentHost, COLORS.border, 1)

-- Хранилище табов
local Tabs = {}   -- name -> ScrollingFrame (контент)
local TabButtons = {}
local activeTab = nil

local function makeTabContent()
    local s = mk("ScrollingFrame", {
        Size = UDim2.new(1, -16, 1, -16),
        Position = UDim2.new(0, 8, 0, 8),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = COLORS.accent,
        Visible = false,
    }, contentHost)
    mk("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, s)
    mk("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 6),
        HorizontalAlignment = Enum.HorizontalAlignment.Left,
    }, s)
    return s
end

local function setActiveTab(name)
    for n, f in pairs(Tabs) do f.Visible = (n == name) end
    for n, b in pairs(TabButtons) do
        b.BackgroundColor3 = (n == name) and COLORS.accent or COLORS.bg3
        b.TextColor3 = (n == name) and Color3.new(1,1,1) or COLORS.text
    end
    activeTab = name
end

local function addTab(name)
    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
        Text = name,
        TextColor3 = COLORS.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        AutoButtonColor = false,
    }, tabBar)
    round(btn, 6)
    TabButtons[name] = btn
    local content = makeTabContent()
    Tabs[name] = content
    btn.MouseButton1Click:Connect(function() setActiveTab(name) end)
    return content, btn
end

-- ─────────────────────────── WIDGETS ───────────────────────────

local function section(parent, text)
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6)
    mk("TextLabel", {
        Size = UDim2.new(1, -12, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Text = text,
        TextColor3 = COLORS.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    return f
end

local function button(parent, label, callback)
    local b = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 32),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
        Text = label,
        TextColor3 = COLORS.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        AutoButtonColor = true,
    }, parent)
    round(b, 6); stroke(b, COLORS.border, 1)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(callback)
        if not ok then Err(label..": "..tostring(err)) end
    end)
    return b
end

local function toggle(parent, label, initial, callback)
    local state = { Value = initial or false }
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, COLORS.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(1, -60, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = COLORS.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local sw = mk("Frame", {
        Size = UDim2.new(0, 44, 0, 20),
        Position = UDim2.new(1, -54, 0.5, -10),
        BackgroundColor3 = COLORS.bg2,
        BorderSizePixel = 0,
    }, f)
    round(sw, 10); stroke(sw, COLORS.border, 1)
    local kn = mk("Frame", {
        Size = UDim2.new(0, 16, 0, 16),
        Position = UDim2.new(0, 2, 0.5, -8),
        BackgroundColor3 = COLORS.textDim,
        BorderSizePixel = 0,
    }, sw)
    round(kn, 8)

    local click = mk("TextButton", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
    }, f)

    local function refresh()
        if state.Value then
            sw.BackgroundColor3 = COLORS.accent2
            kn.Position = UDim2.new(1, -18, 0.5, -8)
            kn.BackgroundColor3 = Color3.new(1,1,1)
        else
            sw.BackgroundColor3 = COLORS.bg2
            kn.Position = UDim2.new(0, 2, 0.5, -8)
            kn.BackgroundColor3 = COLORS.textDim
        end
    end

    click.MouseButton1Click:Connect(function()
        state.Value = not state.Value
        refresh()
        local ok, err = pcall(callback, state.Value)
        if not ok then Err(label..": "..tostring(err)) end
    end)
    refresh()
    return state
end

local function slider(parent, label, minv, maxv, def, callback)
    local state = { Value = def }
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, COLORS.border, 1)

    local lbl = mk("TextLabel", {
        Size = UDim2.new(1, -12, 0, 18),
        Position = UDim2.new(0, 10, 0, 4),
        BackgroundTransparency = 1,
        Text = label..": "..tostring(def),
        TextColor3 = COLORS.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)

    local track = mk("Frame", {
        Size = UDim2.new(1, -20, 0, 4),
        Position = UDim2.new(0, 10, 0, 30),
        BackgroundColor3 = COLORS.bg2,
        BorderSizePixel = 0,
    }, f)
    round(track, 2)

    local fill = mk("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = COLORS.accent,
        BorderSizePixel = 0,
    }, track)
    round(fill, 2)

    local knob = mk("Frame", {
        Size = UDim2.new(0, 12, 0, 12),
        Position = UDim2.new(0, -6, 0.5, -6),
        BackgroundColor3 = COLORS.text,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, track)
    round(knob, 6)

    local dragBtn = mk("TextButton", {
        Size = UDim2.new(1, 20, 1, 20),
        Position = UDim2.new(0, -10, 0, -10),
        BackgroundTransparency = 1,
        Text = "",
    }, track)

    local function setFromX(x)
        local pct = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = minv + (maxv - minv) * pct
        state.Value = val
        fill.Size = UDim2.new(pct, 0, 1, 0)
        knob.Position = UDim2.new(pct, -6, 0.5, -6)
        lbl.Text = label..": "..string.format("%.2f", val)
        local ok, err = pcall(callback, val)
        if not ok then Err(label..": "..tostring(err)) end
    end

    -- инициализация
    do
        local pct = (def - minv) / (maxv - minv)
        fill.Size = UDim2.new(pct, 0, 1, 0)
        knob.Position = UDim2.new(pct, -6, 0.5, -6)
    end

    local dragging = false
    dragBtn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            setFromX(input.Position.X)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            setFromX(input.Position.X)
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    return state
end

local function input(parent, label, def, callback)
    local state = { Value = def or "" }
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, COLORS.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(0, 90, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = COLORS.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local tb = mk("TextBox", {
        Size = UDim2.new(1, -110, 0, 22),
        Position = UDim2.new(0, 100, 0.5, -11),
        BackgroundColor3 = COLORS.bg2,
        BorderSizePixel = 0,
        Text = def or "",
        TextColor3 = COLORS.text,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        ClearTextOnFocus = false,
        PlaceholderText = "...",
        PlaceholderColor3 = COLORS.textDim,
    }, f)
    round(tb, 4); stroke(tb, COLORS.border, 1)
    tb.FocusLost:Connect(function()
        state.Value = tb.Text
        local ok, err = pcall(callback, tb.Text)
        if not ok then Err(label..": "..tostring(err)) end
    end)
    return state
end

local function paragraph(parent, titleText, lines)
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 24 + 14 * (#lines + 1)),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, COLORS.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(1, -12, 0, 18),
        Position = UDim2.new(0, 10, 0, 4),
        BackgroundTransparency = 1,
        Text = titleText,
        TextColor3 = COLORS.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local body = mk("TextLabel", {
        Size = UDim2.new(1, -12, 1, -24),
        Position = UDim2.new(0, 10, 0, 22),
        BackgroundTransparency = 1,
        Text = table.concat(lines, "\n"),
        TextColor3 = COLORS.textDim,
        Font = Enum.Font.Code,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
    }, f)
    return {
        Set = function(self, newLines)
            body.Text = table.concat(newLines, "\n")
            f.Size = UDim2.new(1, 0, 0, 24 + 14 * (#newLines + 1))
        end
    }
end

local function progressLabel(parent)
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundColor3 = COLORS.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, COLORS.border, 1)
    local lbl = mk("TextLabel", {
        Size = UDim2.new(1, -12, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Text = "Готов",
        TextColor3 = COLORS.textDim,
        Font = Enum.Font.Code,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    return {
        Set = function(self, text)
            lbl.Text = text
        end
    }
end

-- ═══════════════════════════════════════════════════════════
-- RECON + ANALYSIS
-- ═══════════════════════════════════════════════════════════
local function scanAllRemotes()
    State.AllRemotes = {}
    for _, root in ipairs({RS, RF, WS, LP}) do
        if root then
            local d = Try(function() return root:GetDescendants() end, "GetDescendants")
            if d then
                for _, obj in ipairs(d) do
                    if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                        table.insert(State.AllRemotes, {
                            name = obj.Name, class = obj.ClassName,
                            path = obj:GetFullName(), obj = obj,
                        })
                    end
                end
            end
        end
    end
    Info(("Ремоутов: %d"):format(#State.AllRemotes))
end

local function checkKeyRemotes()
    State.KeyRemotes = {}
    local ge = Try(function() return RS:WaitForChild("GameEvents", 5) end, "WaitForChild")
    for _, name in ipairs(KEY_REMOTE_NAMES) do
        local found = nil
        if ge then found = ge:FindFirstChild(name) end
        if not found then
            for _, e in ipairs(State.AllRemotes) do
                if e.name == name then found = e.obj; break end
            end
        end
        State.KeyRemotes[name] = found or false
    end
    local ok_count = 0
    for _, v in pairs(State.KeyRemotes) do if v then ok_count += 1 end end
    Info(("Ключевые: %d/%d"):format(ok_count, #KEY_REMOTE_NAMES))
end

local function getHeldTool()
    local c = LP.Character
    if not c then return nil end
    for _, o in ipairs(c:GetChildren()) do
        if o:IsA("Tool") then return o end
    end
    return nil
end

local function getBackpack() return LP:FindFirstChildOfClass("Backpack") end
local function getHumanoid()
    local c = LP.Character; if not c then return nil end
    return c:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
    local c = LP.Character; if not c then return nil end
    return c:FindFirstChild("HumanoidRootPart")
end

-- ═══════════════════════════════════════════════════════════
-- CAPTURE
-- ═══════════════════════════════════════════════════════════
local CaptureInstalled = false

local function installCapture()
    if CaptureInstalled then return true end
    if type(hookmetamethod) ~= "function" then
        Err("hookmetamethod недоступен"); return false
    end
    local ok, err = pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            local m = getnamecallmethod()
            if State.Capturing and (m == "FireServer" or m == "InvokeServer") then
                local okName, name = pcall(function() return self:GetFullName() end)
                local args = { ... }
                table.insert(State.Captured, {
                    time = os.date("%H:%M:%S"),
                    method = m,
                    remote = okName and name or "?",
                    args = args,
                    remote_obj = self,
                    args_str = (function()
                        local p = {}
                        for i = 1, #args do p[i] = serialize(args[i]) end
                        return table.concat(p, ", ")
                    end)(),
                })
            end
            return old(self, ...)
        end)
    end)
    if ok then CaptureInstalled = true; Info("Перехват установлен"); return true
    else Err("hookmetamethod: "..tostring(err)); return false end
end

-- ═══════════════════════════════════════════════════════════
-- EXPLOIT MODULES
-- ═══════════════════════════════════════════════════════════

-- Speed
local Speed = { enabled = false, value = 32, conn = nil }
local function setSpeedHack(on, value)
    Speed.enabled = on
    if value then Speed.value = value end
    if Speed.conn then Speed.conn:Disconnect(); Speed.conn = nil end
    if not on then
        local h = getHumanoid(); if h then h.WalkSpeed = 16 end
        Info("Speed off"); return
    end
    Speed.conn = RunService.Heartbeat:Connect(function()
        local h = getHumanoid(); if h then h.WalkSpeed = Speed.value end
    end)
    Info("Speed on: "..Speed.value)
end

-- Jump
local Jump = { enabled = false, value = 100, conn = nil }
local function setJumpHack(on, value)
    Jump.enabled = on
    if value then Jump.value = value end
    if Jump.conn then Jump.conn:Disconnect(); Jump.conn = nil end
    if not on then
        local h = getHumanoid(); if h then h.JumpPower = 50; h.UseJumpPower = true end
        Info("Jump off"); return
    end
    Jump.conn = RunService.Heartbeat:Connect(function()
        local h = getHumanoid(); if h then h.UseJumpPower = true; h.JumpPower = Jump.value end
    end)
    Info("Jump on: "..Jump.value)
end

-- Noclip
local Noclip = { enabled = false, conn = nil }
local function setNoclip(on)
    Noclip.enabled = on
    if Noclip.conn then Noclip.conn:Disconnect(); Noclip.conn = nil end
    if not on then Info("Noclip off"); return end
    Noclip.conn = RunService.Stepped:Connect(function()
        local c = LP.Character; if not c then return end
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
        end
    end)
    Info("Noclip on")
end

-- Fly
local Fly = { enabled = false, conn = nil, speed = 60, bv = nil, bg = nil }
local function setFly(on)
    Fly.enabled = on
    local r = getRoot()
    if not r then WarnL("Fly: нет корня"); return end
    if Fly.conn then Fly.conn:Disconnect(); Fly.conn = nil end
    if Fly.bv then pcall(function() Fly.bv:Destroy() end); Fly.bv = nil end
    if Fly.bg then pcall(function() Fly.bg:Destroy() end); Fly.bg = nil end
    if not on then
        local h = getHumanoid(); if h then h.PlatformStand = false end
        Info("Fly off"); return
    end
    local h = getHumanoid(); if h then h.PlatformStand = true end
    Fly.bv = Instance.new("BodyVelocity")
    Fly.bv.Velocity = Vector3.zero
    Fly.bv.MaxForce = Vector3.new(1e6,1e6,1e6)
    Fly.bv.Parent = r
    Fly.bg = Instance.new("BodyGyro")
    Fly.bg.MaxTorque = Vector3.new(1e6,1e6,1e6)
    Fly.bg.CFrame = r.CFrame
    Fly.bg.Parent = r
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
        Fly.bv.Velocity = dir * Fly.speed
        Fly.bg.CFrame = cam.CFrame
    end)
    Info("Fly on")
end

-- Teleport
local function teleportTo(x, y, z)
    local r = getRoot(); if not r then WarnL("TP: нет корня"); return end
    r.CFrame = CFrame.new(x, y, z)
    Info(("TP -> (%.1f, %.1f, %.1f)"):format(x, y, z))
end
local function teleportToPlayer(name)
    local p = Players:FindFirstChild(name)
    if not p or not p.Character then WarnL("Нет игрока: "..name); return end
    local tr = p.Character:FindFirstChild("HumanoidRootPart")
    if not tr then WarnL("Нет корня у цели"); return end
    teleportTo(tr.Position.X, tr.Position.Y, tr.Position.Z)
end

-- Tool clone
local function toolCloneDupe()
    local held = getHeldTool()
    if not held then WarnL("Tool dupe: в руке пусто"); return end
    local bp = getBackpack()
    if not bp then WarnL("Backpack нет"); return end
    local ok, cl = pcall(function() return held:Clone() end)
    if not ok or not cl then Err("Clone: "..tostring(cl)); return end
    cl.Parent = bp
    Info("Клон -> Backpack: "..cl.Name)
end

-- Server dupe: SeedPackGiver
local function serverDupeSeed(n, delay)
    local r = State.KeyRemotes["SeedPackGiverEvent"]
    if not r then WarnL("SeedPackGiverEvent нет"); return end
    local held = getHeldTool()
    if not held then WarnL("В руке пусто"); return end
    Info(("Server dupe '%s' x%d @%.2fs"):format(held.Name, n, delay))
    task.spawn(function()
        for i = 1, n do
            pcall(function() r:FireServer("SubmitHeldPlant") end)
            task.wait(delay)
        end
        Info("Server dupe завершён: "..n)
    end)
end

-- Server dupe: double sell
local function serverDupeDoubleSell(delay)
    local r = State.KeyRemotes["Sell_Item"]
    if not r then WarnL("Sell_Item нет"); return end
    local held = getHeldTool()
    if not held then WarnL("В руке пусто"); return end
    pcall(function() r:FireServer(held) end)
    task.wait(delay or 0.03)
    pcall(function() r:FireServer(held) end)
    Info("Двойной Sell_Item отправлен")
end

-- AutoFarm (replay)
local AutoFarm = { enabled = false, delay = 0.3 }
local function startAutoFarm()
    AutoFarm.enabled = true
    task.spawn(function()
        while AutoFarm.enabled do
            pcall(function()
                for i = #State.Captured, 1, -1 do
                    local c = State.Captured[i]
                    local nm = string.lower(c.remote)
                    if string.find(nm, "sell", 1, true) and c.remote_obj then
                        local a = {}
                        for j = 1, #c.args do a[j] = c.args[j] end
                        c.remote_obj:FireServer(table.unpack(a))
                        break
                    end
                end
            end)
            task.wait(AutoFarm.delay)
        end
    end)
    Info("AutoFarm on")
end
local function stopAutoFarm() AutoFarm.enabled = false; Info("AutoFarm off") end

-- ═══════════════════════════════════════════════════════════
-- BUILD UI
-- ═══════════════════════════════════════════════════════════
local ReconTab, _ = addTab("Разведка")
local MoveTab,  _ = addTab("Движение")
local DupeTab,  _ = addTab("Дюп")
local FarmTab,  _ = addTab("Автофарм")
local CapTab,   _ = addTab("Захват")
local LogTab,   _ = addTab("Лог")

-- ─── RECON TAB ───
section(ReconTab, "Авто-анализ")
local progressUI = progressLabel(ReconTab)
button(ReconTab, "▶ АВТО-АНАЛИЗ (Recon + Analysis)", function()
    progressUI:Set("Скан ремоутов...")
    scanAllRemotes()
    progressUI:Set("Проверка ключевых...")
    checkKeyRemotes()
    progressUI:Set("Перехватчик...")
    installCapture()
    progressUI:Set(("Recon готов. Ремоутов: %d, ключевых: %d"):format(
        #State.AllRemotes,
        (function() local c=0 for _,v in pairs(State.KeyRemotes) do if v then c+=1 end end return c end)()
    ))
    Info("=== RECON ЗАВЕРШЁН ===")
end)

section(ReconTab, "Сканер ремоутов")
button(ReconTab, "▶ Вывести все ремоуты в лог", function()
    scanAllRemotes()
    for _, e in ipairs(State.AllRemotes) do
        Info(e.class.." | "..e.path)
    end
end)
button(ReconTab, "▶ Проверить ключевые Space Garden", function()
    checkKeyRemotes()
    for name, v in pairs(State.KeyRemotes) do
        if v then Info("✅ "..name.." ("..v.ClassName..")")
        else WarnL("❌ "..name.." отсутствует") end
    end
end)

-- ─── MOVEMENT TAB ───
section(MoveTab, "Speedhack")
local speedVal
speedVal = slider(MoveTab, "WalkSpeed", 16, 300, 32, function(v)
    if Speed.enabled then setSpeedHack(true, v) end
end)
toggle(MoveTab, "Speedhack", false, function(on) setSpeedHack(on, speedVal.Value) end)

section(MoveTab, "Jumphack")
local jumpVal
jumpVal = slider(MoveTab, "JumpPower", 50, 500, 100, function(v)
    if Jump.enabled then setJumpHack(true, v) end
end)
toggle(MoveTab, "Jumphack", false, function(on) setJumpHack(on, jumpVal.Value) end)

section(MoveTab, "Noclip / Fly")
toggle(MoveTab, "Noclip", false, function(on) setNoclip(on) end)
toggle(MoveTab, "Fly (WASD + Space/Ctrl)", false, function(on) setFly(on) end)

section(MoveTab, "Teleport")
local tx = input(MoveTab, "X", "0", function() end)
local ty = input(MoveTab, "Y", "0", function() end)
local tz = input(MoveTab, "Z", "0", function() end)
button(MoveTab, "▶ Телепорт на координаты", function()
    local x, y, z = tonumber(tx.Value), tonumber(ty.Value), tonumber(tz.Value)
    if not (x and y and z) then WarnL("Некорректные координаты"); return end
    teleportTo(x, y, z)
end)
local tpName = input(MoveTab, "Ник", "", function() end)
button(MoveTab, "▶ Телепорт к игроку", function() teleportToPlayer(tpName.Value) end)

-- ─── DUPE TAB ───
section(DupeTab, "Tool клон")
button(DupeTab, "▶ Дюпнуть экипированное (клон в Backpack)", toolCloneDupe)

section(DupeTab, "Серверный дюп — SeedPackGiver")
local seedN = slider(DupeTab, "Вызовов", 5, 200, 50, function() end)
local seedD = slider(DupeTab, "Задержка", 0.02, 0.5, 0.1, function() end)
button(DupeTab, "▶ Серверный дюп через SeedPackGiverEvent", function()
    serverDupeSeed(math.floor(seedN.Value), seedD.Value)
end)

section(DupeTab, "Серверный дюп — двойной Sell")
local sellD = slider(DupeTab, "Зазор", 0.01, 0.3, 0.03, function() end)
button(DupeTab, "▶ Двойной Sell_Item", function() serverDupeDoubleSell(sellD.Value) end)

-- ─── FARM TAB ───
section(FarmTab, "AutoFarm по захваченным шаблонам")
paragraph(FarmTab, "Как работает", {
    "1. Вкладка 'Захват' → Начать запись.",
    "2. Продай вручную один раз в игре.",
    "3. Вернись → Старт AutoFarm.",
    "Цикл повторяет твой Sell-вызов.",
})
local farmD = slider(FarmTab, "Цикл (сек)", 0.1, 3, 0.3, function() end)
button(FarmTab, "▶ Старт AutoFarm", function()
    if #State.Captured == 0 then WarnL("Нет захваченных вызовов"); return end
    AutoFarm.delay = farmD.Value
    startAutoFarm()
end)
button(FarmTab, "⏹ Стоп AutoFarm", stopAutoFarm)

-- ─── CAPTURE TAB ───
section(CapTab, "Захват Remote-вызовов")
button(CapTab, "🔴 Начать запись", function()
    if not installCapture() then return end
    State.Captured = {}
    State.Capturing = true
    Info("Запись включена")
end)
button(CapTab, "⏹ Остановить запись", function()
    State.Capturing = false
    Info(("Стоп. Захвачено: %d"):format(#State.Captured))
end)
button(CapTab, "🗑 Очистить", function()
    State.Captured = {}
    Info("Очищено")
end)
button(CapTab, "▶ Дамп захваченного в файл", function()
    if #State.Captured == 0 then WarnL("Пусто"); return end
    local lines = {}
    for _, c in ipairs(State.Captured) do
        table.insert(lines, ("[%s] %s :: %s(%s)"):format(c.time, c.method, c.remote, c.args_str))
    end
    local text = table.concat(lines, "\n")
    local ok = pcall(function() writefile("kaisar_captured.txt", text) end)
    if ok then Info("kaisar_captured.txt OK")
    else WarnL("writefile недоступен, вывод в консоль"); print(text) end
end)

-- ─── LOG TAB ───
section(LogTab, "Полный лог")
local logPara = paragraph(LogTab, "События", { "Ожидание..." })
LogLabel = logPara

-- Активируем первую вкладку
setActiveTab("Разведка")

-- ═══════════════════════════════════════════════════════════
-- START
-- ═══════════════════════════════════════════════════════════
Info("Suite v3 загружен | Executor: "..State.Executor)
Info("Авто-анализ через 1 сек...")
task.wait(1)
pcall(function()
    scanAllRemotes()
    checkKeyRemotes()
    installCapture()
    Info("=== RECON ЗАВЕРШЁН ===")
end)
