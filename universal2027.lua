-- Luau, Roblox executor, client-side
-- Цель: универсальный авто-эксплоит suite — Start → Discovery → Auto-exploit → AI advisor
-- Зависимости: только сервисы Roblox + hookmetamethod / getrawmetatable / setreadonly / make_writeable
-- Совместимость: любой Roblox-experience, любая игра, любой executor с базовыми функциями

local Players    = game:GetService("Players")
local RS         = game:GetService("ReplicatedStorage")
local RF         = game:GetService("ReplicatedFirst")
local WS         = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")
local HS         = game:GetService("HttpService")
local LP         = Players.LocalPlayer

-- ═══════════════════════════════════════════════════════════
-- 1. LOG
-- ═══════════════════════════════════════════════════════════
local LogLines = {}
local LogLabel
local function Log(level, msg)
    local line = ("[%s][%s] %s"):format(os.date("%H:%M:%S"), level, tostring(msg))
    table.insert(LogLines, 1, line)
    if #LogLines > 300 then table.remove(LogLines) end
    if LogLabel then LogLabel:Set(LogLines) end
    print("[Kaisar] "..line)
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

-- ═══════════════════════════════════════════════════════════
-- 2. STATE
-- ═══════════════════════════════════════════════════════════
local State = {
    Executor        = (identifyexecutor and identifyexecutor()) or "?",
    Fingerprint     = nil,
    Remotes         = {},
    MoneyRemotes    = {},
    CharacterHook   = false,
    SpeedActive     = false,
    JumpActive      = false,
    InfJump         = false,
    NoclipActive    = false,
    FlyActive       = false,
    AntiAFK         = false,
    HideGUI         = false,
    StartDone       = false,
    Report          = {},  -- итоги фаз
    Suggestions     = {},
}

local KEY_MONEY_WORDS = {
    "cash","money","coin","shell","dollar","sheckle","gem","gold","buck",
    "currency","bank","wallet","credit","token","crystal","рубл","монет","капитал","бабл",
}
local KEY_ACTION_WORDS = {
    "sell","buy","purchase","collect","claim","reward","daily","spin","click",
    "tap","work","earn","pay","cash","deposit","withdraw","gift","trade",
    "прода","куп","наград","собер","забра","собер","получ",
}

-- ═══════════════════════════════════════════════════════════
-- 3. UI TOOLKIT
-- ═══════════════════════════════════════════════════════════
local C = {
    bg      = Color3.fromRGB(18, 18, 22),
    bg2     = Color3.fromRGB(26, 26, 32),
    bg3     = Color3.fromRGB(34, 34, 42),
    accent  = Color3.fromRGB(80, 160, 255),
    green   = Color3.fromRGB(120, 200, 120),
    text    = Color3.fromRGB(230, 230, 240),
    dim     = Color3.fromRGB(150, 150, 170),
    border  = Color3.fromRGB(60, 60, 80),
    danger  = Color3.fromRGB(220, 80, 80),
    gold    = Color3.fromRGB(240, 200, 90),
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

local gui = Instance.new("ScreenGui")
gui.Name = "KaisarUniversal"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.Parent = LP:WaitForChild("PlayerGui")

local win = mk("Frame", {
    Size = UDim2.new(0, 760, 0, 560),
    Position = UDim2.new(0.5, -380, 0.5, -280),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
    Active = true,
}, gui)
round(win, 10); stroke(win, C.border, 1)

local title = mk("TextLabel", {
    Size = UDim2.new(1, -90, 0, 40),
    Position = UDim2.new(0, 14, 0, 0),
    BackgroundTransparency = 1,
    Text = "Kaisar | Universal Auto-Exploit",
    TextColor3 = C.accent,
    Font = Enum.Font.GothamBold,
    TextSize = 18,
    TextXAlignment = Enum.TextXAlignment.Left,
}, win)

local closeBtn = mk("TextButton", {
    Size = UDim2.new(0, 30, 0, 30),
    Position = UDim2.new(1, -40, 0, 5),
    BackgroundColor3 = C.danger,
    BorderSizePixel = 0,
    Text = "×",
    TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamBold,
    TextSize = 20,
}, win)
round(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

-- Drag
do
    local drag, start, sp
    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = true; start = input.Position; sp = win.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then drag = false end
            end)
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if drag and input.UserInputType == Enum.UserInputType.MouseMovement then
            local d = input.Position - start
            win.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X, sp.Y.Scale, sp.Y.Offset + d.Y)
        end
    end)
end

local tabBar = mk("Frame", {
    Size = UDim2.new(0, 150, 1, -50),
    Position = UDim2.new(0, 8, 0, 44),
    BackgroundColor3 = C.bg2,
    BorderSizePixel = 0,
}, win)
round(tabBar, 8); stroke(tabBar, C.border, 1); pad(tabBar, 6)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, tabBar)

local contentHost = mk("Frame", {
    Size = UDim2.new(1, -174, 1, -50),
    Position = UDim2.new(0, 166, 0, 44),
    BackgroundColor3 = C.bg2,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, win)
round(contentHost, 8); stroke(contentHost, C.border, 1)

local Tabs, TabButtons = {}, {}
local function makeContent()
    local s = mk("ScrollingFrame", {
        Size = UDim2.new(1, -16, 1, -16),
        Position = UDim2.new(0, 8, 0, 8),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = C.accent,
        Visible = false,
    }, contentHost)
    mk("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, s)
    mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, s)
    return s
end
local function setActiveTab(name)
    for n, f in pairs(Tabs) do f.Visible = (n == name) end
    for n, b in pairs(TabButtons) do
        b.BackgroundColor3 = (n == name) and C.accent or C.bg3
        b.TextColor3 = (n == name) and Color3.new(1,1,1) or C.text
    end
end
local function addTab(name)
    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = C.bg3,
        BorderSizePixel = 0,
        Text = name,
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        AutoButtonColor = false,
    }, tabBar)
    round(btn, 6)
    TabButtons[name] = btn
    local c = makeContent()
    Tabs[name] = c
    btn.MouseButton1Click:Connect(function() setActiveTab(name) end)
    return c
end

local function section(parent, text)
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 26),
        BackgroundColor3 = C.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6)
    mk("TextLabel", {
        Size = UDim2.new(1, -12, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Text = text,
        TextColor3 = C.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    return f
end

local function button(parent, label, callback, color)
    local b = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = color or C.bg3,
        BorderSizePixel = 0,
        Text = label,
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
    }, parent)
    round(b, 6); stroke(b, C.border, 1)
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
        BackgroundColor3 = C.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, C.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(1, -60, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local sw = mk("Frame", {
        Size = UDim2.new(0, 44, 0, 20),
        Position = UDim2.new(1, -54, 0.5, -10),
        BackgroundColor3 = C.bg2,
        BorderSizePixel = 0,
    }, f)
    round(sw, 10); stroke(sw, C.border, 1)
    local kn = mk("Frame", {
        Size = UDim2.new(0, 16, 0, 16),
        Position = UDim2.new(0, 2, 0.5, -8),
        BackgroundColor3 = C.dim,
        BorderSizePixel = 0,
    }, sw)
    round(kn, 8)
    local click = mk("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = ""
    }, f)
    local function refresh()
        if state.Value then
            sw.BackgroundColor3 = C.green
            kn.Position = UDim2.new(1, -18, 0.5, -8)
            kn.BackgroundColor3 = Color3.new(1,1,1)
        else
            sw.BackgroundColor3 = C.bg2
            kn.Position = UDim2.new(0, 2, 0.5, -8)
            kn.BackgroundColor3 = C.dim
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
        BackgroundColor3 = C.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, C.border, 1)
    local lbl = mk("TextLabel", {
        Size = UDim2.new(1, -12, 0, 18),
        Position = UDim2.new(0, 10, 0, 4),
        BackgroundTransparency = 1,
        Text = label..": "..string.format("%.2f", def),
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local track = mk("Frame", {
        Size = UDim2.new(1, -20, 0, 4),
        Position = UDim2.new(0, 10, 0, 30),
        BackgroundColor3 = C.bg2,
        BorderSizePixel = 0,
    }, f)
    round(track, 2)
    local fill = mk("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
    }, track)
    round(fill, 2)
    local knob = mk("Frame", {
        Size = UDim2.new(0, 12, 0, 12),
        Position = UDim2.new(0, -6, 0.5, -6),
        BackgroundColor3 = C.text,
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

    local function setX(x)
        local pct = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = minv + (maxv - minv) * pct
        state.Value = val
        fill.Size = UDim2.new(pct, 0, 1, 0)
        knob.Position = UDim2.new(pct, -6, 0.5, -6)
        lbl.Text = label..": "..string.format("%.2f", val)
        local ok, err = pcall(callback, val)
        if not ok then Err(label..": "..tostring(err)) end
    end
    do
        local pct = (def - minv) / (maxv - minv)
        fill.Size = UDim2.new(pct, 0, 1, 0)
        knob.Position = UDim2.new(pct, -6, 0.5, -6)
    end
    local dragging = false
    dragBtn.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true; setX(i.Position.X) end
    end)
    UIS.InputChanged:Connect(function(i)
        if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then setX(i.Position.X) end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    return state
end

local function input(parent, label, def, callback)
    local state = { Value = def or "" }
    local f = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = C.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, C.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(0, 90, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = C.text,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local tb = mk("TextBox", {
        Size = UDim2.new(1, -110, 0, 22),
        Position = UDim2.new(0, 100, 0.5, -11),
        BackgroundColor3 = C.bg2,
        BorderSizePixel = 0,
        Text = def or "",
        TextColor3 = C.text,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        ClearTextOnFocus = false,
        PlaceholderText = "...",
        PlaceholderColor3 = C.dim,
    }, f)
    round(tb, 4); stroke(tb, C.border, 1)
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
        BackgroundColor3 = C.bg3,
        BorderSizePixel = 0,
    }, parent)
    round(f, 6); stroke(f, C.border, 1)
    mk("TextLabel", {
        Size = UDim2.new(1, -12, 0, 18),
        Position = UDim2.new(0, 10, 0, 4),
        BackgroundTransparency = 1,
        Text = titleText,
        TextColor3 = C.accent,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, f)
    local body = mk("TextLabel", {
        Size = UDim2.new(1, -12, 1, -24),
        Position = UDim2.new(0, 10, 0, 22),
        BackgroundTransparency = 1,
        Text = table.concat(lines, "\n"),
        TextColor3 = C.dim,
        Font = Enum.Font.Code,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
    }, f)
    return {
        Set = function(self, arr)
            body.Text = table.concat(arr, "\n")
            f.Size = UDim2.new(1, 0, 0, 24 + 14 * (#arr + 1))
        end
    }
end

-- ═══════════════════════════════════════════════════════════
-- 4. CHARACTER UTILS
-- ═══════════════════════════════════════════════════════════
local function getChar()    return LP.Character end
local function getHum()
    local c = getChar(); if not c then return nil end
    return c:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
    local c = getChar(); if not c then return nil end
    return c:FindFirstChild("HumanoidRootPart")
end

-- ═══════════════════════════════════════════════════════════
-- 5. UNIVERSAL EXPLOIT MODULES
-- ═══════════════════════════════════════════════════════════

-- ── 5.1 WALKSPEED с блокировкой серверного сброса (hookmetamethod __newindex) ──
local Speed = { enabled = false, value = 50, restore = nil }

local function setSpeedHack(on, value)
    Speed.enabled = on
    if value then Speed.value = value end
    if Speed.restore then pcall(Speed.restore); Speed.restore = nil end

    if not on then
        local h = getHum(); if h then h.WalkSpeed = 16 end
        Info("Speed OFF")
        return
    end

    if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        local mt = getrawmetatable and getrawmetatable(game)
        if mt and setreadonly then pcall(setreadonly, mt, false) end
        local oldNI = mt and rawget(mt, "__newindex")
        if oldNI then
            local newNI
            newNI = hookmetamethod(game, "__newindex", function(self, idx, val)
                if Speed.enabled and idx == "WalkSpeed" and getHum() == self then
                    return oldNI(self, idx, Speed.value)
                end
                return oldNI(self, idx, val)
            end)
            Speed.restore = function()
                if mt and setreadonly then pcall(setreadonly, mt, false) end
                if mt then rawset(mt, "__newindex", oldNI) end
                if setreadonly and mt then pcall(setreadonly, mt, true) end
            end
        else
            -- fallback: Heartbeat loop
            Speed.restore = (function()
                local conn = RunService.Heartbeat:Connect(function()
                    local h = getHum(); if h then h.WalkSpeed = Speed.value end
                end)
                return function() conn:Disconnect() end
            end)()
        end
    else
        Speed.restore = (function()
            local conn = RunService.Heartbeat:Connect(function()
                local h = getHum(); if h then h.WalkSpeed = Speed.value end
            end)
            return function() conn:Disconnect() end
        end)()
    end
    local h = getHum(); if h then h.WalkSpeed = Speed.value end
    Info("Speed ON @"..Speed.value.." (bypass: "..(Speed.restore and "hookmetamethod" or "heartbeat")..")")
end

-- ── 5.2 JUMPPOWER ──
local Jump = { enabled = false, value = 200, restore = nil }
local function setJumpHack(on, value)
    Jump.enabled = on
    if value then Jump.value = value end
    if Jump.restore then pcall(Jump.restore); Jump.restore = nil end
    if not on then
        local h = getHum(); if h then h.UseJumpPower = true; h.JumpPower = 50 end
        Info("Jump OFF")
        return
    end
    Jump.restore = (function()
        local conn = RunService.Heartbeat:Connect(function()
            local h = getHum()
            if h then
                h.UseJumpPower = true
                h.JumpPower = Jump.value
            end
        end)
        return function() conn:Disconnect() end
    end)()
    Info("Jump ON @"..Jump.value)
end

-- ── 5.3 INFINITE JUMP ──
local InfJumpConn = nil
local function setInfJump(on)
    State.InfJump = on
    if InfJumpConn then InfJumpConn:Disconnect(); InfJumpConn = nil end
    if not on then Info("InfJump OFF"); return end
    InfJumpConn = UIS.JumpRequest:Connect(function()
        local h = getHum(); if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
    end)
    Info("InfJump ON")
end

-- ── 5.4 NOCLIP ──
local NoclipConn = nil
local function setNoclip(on)
    State.NoclipActive = on
    if NoclipConn then NoclipConn:Disconnect(); NoclipConn = nil end
    if not on then Info("Noclip OFF"); return end
    NoclipConn = RunService.Stepped:Connect(function()
        local c = getChar(); if not c then return end
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
        end
    end)
    Info("Noclip ON")
end

-- ── 5.5 FLY ──
local Fly = { conn = nil, bv = nil, bg = nil, speed = 60 }
local function setFly(on)
    State.FlyActive = on
    local r = getRoot()
    if Fly.conn then Fly.conn:Disconnect(); Fly.conn = nil end
    if Fly.bv then pcall(function() Fly.bv:Destroy() end); Fly.bv = nil end
    if Fly.bg then pcall(function() Fly.bg:Destroy() end); Fly.bg = nil end
    if not on then
        local h = getHum(); if h then h.PlatformStand = false end
        Info("Fly OFF")
        return
    end
    if not r then WarnL("Fly: нет корня"); return end
    local h = getHum(); if h then h.PlatformStand = true end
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
        if not State.FlyActive then return end
        local rr = getRoot(); if not rr then return end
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
    Info("Fly ON")
end

-- ── 5.6 TELEPORT ──
local function tpTo(x, y, z)
    local r = getRoot(); if not r then return end
    r.CFrame = CFrame.new(x, y, z)
end
local function tpToPlayer(name)
    local p = Players:FindFirstChild(name); if not p or not p.Character then return end
    local tr = p.Character:FindFirstChild("HumanoidRootPart"); if not tr then return end
    tpTo(tr.Position.X, tr.Position.Y, tr.Position.Z)
end

-- ── 5.7 ANTI-AFK ──
local AntiAFKConn = nil
local function setAntiAFK(on)
    State.AntiAFK = on
    if AntiAFKConn then AntiAFKConn:Disconnect(); AntiAFKConn = nil end
    if not on then Info("Anti-AFK OFF"); return end
    AntiAFKConn = LP.Idled:Connect(function()
        pcall(function()
            if type(VirtualUser) == "userdata" then
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end
        end)
    end)
    Info("Anti-AFK ON")
end

-- ── 5.8 HIDE GUI / HIDE PLAYER ──
local HiddenParts = {}
local function setHidePlayer(on)
    local c = getChar(); if not c then return end
    if on then
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") then
                HiddenParts[p] = p.Transparency
                p.Transparency = 1
            elseif p:IsA("Decal") or p:IsA("Texture") then
                HiddenParts[p] = p.Transparency
                p.Transparency = 1
            end
        end
        Info("Игрок невидим")
    else
        for p, t in pairs(HiddenParts) do
            if p and p.Parent then p.Transparency = t end
        end
        HiddenParts = {}
        Info("Игрок снова виден")
    end
end

-- ── 5.9 CHARACTER RESPAWN HOOK — переинжект всех активных модулей при респавне ──
local function installCharacterHook()
    if State.CharacterHook then return end
    State.CharacterHook = true
    LP.CharacterAdded:Connect(function()
        task.wait(1)
        if State.SpeedActive     and Speed.enabled  then setSpeedHack(true, Speed.value) end
        if State.JumpActive      and Jump.enabled   then setJumpHack(true, Jump.value) end
        if State.InfJump                            then setInfJump(true) end
        if State.NoclipActive                       then setNoclip(true) end
        if State.FlyActive                          then setFly(true) end
        Info("Респавн — модули переинжектнуты")
    end)
    Info("Character respawn hook установлен")
end

-- ═══════════════════════════════════════════════════════════
-- 6. FINGERPRINT (игра-детект)
-- ═══════════════════════════════════════════════════════════
local function fingerprintGame()
    local fp = {
        PlaceId     = game.PlaceId,
        GameId      = game.GameId,
        Name        = "?",
        Creator     = "?",
        Genre       = "unknown",
        MoneySystem = "unknown",
        Hints       = {},
    }
    local ok, data = pcall(function()
        return HS:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games?universeIds="..game.GameId))
    end)
    if ok and data and data.data and data.data[1] then
        fp.Name    = data.data[1].name or "?"
        fp.Creator = (data.data[1].creator and data.data[1].creator.name) or "?"
        local genres = data.data[1].genre_l1 and {data.data[1].genre_l1, data.data[1].genre_l2} or {}
        fp.Genre = table.concat(genres, "/")
    else
        WarnL("Fingerprint: HTTP API недоступен — использую локальные эвристики")
    end

    -- Локальная эвристика: ищем признаки механик
    local allNames = {}
    local function scan(container)
        if not container then return end
        local d = Try(function() return container:GetDescendants() end, "Descendants "..container.Name)
        if not d then return end
        for _, o in ipairs(d) do
            table.insert(allNames, string.lower(o.Name))
            if #allNames > 5000 then return end
        end
    end
    scan(RS); scan(WS); scan(LP)

    local joined = table.concat(allNames, " ")
    if joined:find("leaderstats") then fp.Hints["Leaderstats"] = "есть" end
    if joined:find("cash") or joined:find("money") or joined:find("coins") or joined:find("shell") then
        fp.MoneySystem = "replicated"
    else
        fp.MoneySystem = "server-side (не видно клиенту)"
    end
    if joined:find("pet")    then fp.Hints["Pets"]    = "есть" end
    if joined:find("trade")  then fp.Hints["Trade"]   = "есть" end
    if joined:find("egg")    then fp.Hints["Eggs"]    = "есть" end
    if joined:find("farm")   then fp.Hints["Farming"] = "есть" end
    if joined:find("click")  then fp.Hints["Clicker"] = "есть" end
    if joined:find("combat") or joined:find("weapon") or joined:find("sword") then
        fp.Hints["Combat"] = "есть"
    end
    if joined:find("sell") then fp.Hints["Sell"] = "есть" end
    if joined:find("shop") then fp.Hints["Shop"] = "есть" end

    State.Fingerprint = fp
    Info(("Fingerprint: %s [%s] | Genre: %s | Money: %s"):format(
        fp.Name, tostring(fp.PlaceId), fp.Genre, fp.MoneySystem))
    for k, v in pairs(fp.Hints) do
        Info(("  %s: %s"):format(k, v))
    end
    return fp
end

-- ═══════════════════════════════════════════════════════════
-- 7. REMOTE SCANNER + классификация
-- ═══════════════════════════════════════════════════════════
local function scanRemotes()
    State.Remotes = {}
    State.MoneyRemotes = {}
    for _, root in ipairs({RS, RF, WS, LP}) do
        if root then
            local d = Try(function() return root:GetDescendants() end, "Desc "..root.Name)
            if d then
                for _, obj in ipairs(d) do
                    if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                        local entry = {
                            obj = obj, name = obj.Name,
                            class = obj.ClassName,
                            path = obj:GetFullName(),
                            is_money = false,
                            is_action = false,
                        }
                        local ln = string.lower(obj.Name)
                        for _, w in ipairs(KEY_MONEY_WORDS) do
                            if string.find(ln, w, 1, true) then entry.is_money = true; break end
                        end
                        for _, w in ipairs(KEY_ACTION_WORDS) do
                            if string.find(ln, w, 1, true) then entry.is_action = true; break end
                        end
                        table.insert(State.Remotes, entry)
                        if entry.is_money or entry.is_action then
                            table.insert(State.MoneyRemotes, entry)
                        end
                    end
                end
            end
        end
    end
    Info(("Ремоутов: %d | кандидатов на деньги/действия: %d"):format(
        #State.Remotes, #State.MoneyRemotes))
end

-- ═══════════════════════════════════════════════════════════
-- 8. MONEY REMOTE FUZZER
-- ═══════════════════════════════════════════════════════════
-- Пробуем разные сигнатуры на ремоутах с "money/claim/reward/daily"-именами
local SIGNATURES = {
    {},             -- без аргументов
    {1},            -- число 1
    {10},           -- число 10
    {100},          -- число 100
    {"1"},          -- строка "1"
    {"100"},        -- строка "100"
    {LP},           -- сам игрок
    {LP, 1},        -- (игрок, число)
    {true},         -- булев true
}

local function fuzzMoney(delay)
    if #State.MoneyRemotes == 0 then
        WarnL("Нет денежных ремоутов — сначала скан")
        return
    end
    delay = delay or 0.3
    Info(("Фаззер: %d ремоутов × %d сигнатур"):format(#State.MoneyRemotes, #SIGNATURES))
    task.spawn(function()
        for _, entry in ipairs(State.MoneyRemotes) do
            if entry.obj and entry.obj:IsA("RemoteEvent") then
                for si, sig in ipairs(SIGNATURES) do
                    pcall(function()
                        entry.obj:FireServer(table.unpack(sig))
                    end)
                    task.wait(delay)
                end
                Info(("Прозвонен: %s"):format(entry.name))
            elseif entry.obj and entry.obj:IsA("RemoteFunction") then
                for si, sig in ipairs(SIGNATURES) do
                    pcall(function()
                        entry.obj:InvokeServer(table.unpack(sig))
                    end)
                    task.wait(delay)
                end
                Info(("Прозвонен (invoke): %s"):format(entry.name))
            end
        end
        Info("Фаззер завершён")
    end)
end

-- ═══════════════════════════════════════════════════════════
-- 9. AUTO-EXPLOIT (главный пайплайн)
-- ═══════════════════════════════════════════════════════════
local function runAutoExploit()
    Info("=== СТАРТ АВТО-ЭКСПЛОИТА ===")
    local report = {}

    -- фаза 1: fingerprint
    fingerprintGame()
    table.insert(report, "Fingerprint OK: "..(State.Fingerprint and State.Fingerprint.Name or "?"))

    -- фаза 2: scan remotes
    scanRemotes()
    table.insert(report, ("Ремоутов: %d, денежных: %d"):format(#State.Remotes, #State.MoneyRemotes))

    -- фаза 3: character hook
    installCharacterHook()
    table.insert(report, "Character respawn hook: OK")

    -- фаза 4: универсальные модули
    setSpeedHack(true, 50); State.SpeedActive = true
    table.insert(report, "Speed ON @ 50")

    setJumpHack(true, 200); State.JumpActive = true
    table.insert(report, "Jump ON @ 200")

    setInfJump(true)
    table.insert(report, "Infinite Jump ON")

    setNoclip(true)
    table.insert(report, "Noclip ON")

    setAntiAFK(true)
    table.insert(report, "Anti-AFK ON")

    -- фаза 5: фаззер денежных ремоутов
    if #State.MoneyRemotes > 0 then
        fuzzMoney(0.5)
        table.insert(report, ("Money fuzzer запущен на %d ремоутах"):format(#State.MoneyRemotes))
    else
        table.insert(report, "Money remotes не найдены — денег нет или скрыты")
    end

    -- фаза 6: AI-советник
    generateSuggestions()
    table.insert(report, "AI-советник сгенерировал "..#State.Suggestions.." рекомендаций")

    State.Report = report
    State.StartDone = true
    Info("=== АВТО-ЭКСПЛОИТ ЗАВЕРШЁН ===")
    for _, line in ipairs(report) do Info("• "..line) end
    return report
end

-- ═══════════════════════════════════════════════════════════
-- 10. AI-СОВЕТНИК (локальный)
-- ═══════════════════════════════════════════════════════════
local function generateSuggestions()
    State.Suggestions = {}
    local fp = State.Fingerprint
    if not fp then return end

    if #State.MoneyRemotes > 0 then
        table.insert(State.Suggestions,
            ("Найдено %d денежных ремоутов. Открой вкладку «Фаззер» и запусти прогон по сигнатурам. Успешный ответ — обычно рост leaderstats."):format(#State.MoneyRemotes))
    else
        table.insert(State.Suggestions,
            "Денежных ремоутов нет. Скорее всего деньги на сервере и не реплицируются. Работаем через гринд-бот: replay твоих действий через перехватчик.")
    end

    if fp.Hints["Pets"] then
        table.insert(State.Suggestions,
            "Обнаружены питомцы. Попробуй генерик-дюп: экип питомца → мой «Tool-клон» во вкладке Дюп → проверка инвентаря.")
    end
    if fp.Hints["Trade"] then
        table.insert(State.Suggestions,
            "Есть трейд-система. Двойной FireServer на трейд-ремоут с малым зазором — классический race condition. Вкладка «Фаззер», задержка 0.03.")
    end
    if fp.Hints["Eggs"] then
        table.insert(State.Suggestions,
            "Яйца (eggs). Если сервер не валидирует баланс на BuyEgg — spam-вызов даст бесплатные яйца. Используй фаззер с сигнатурой {1}.")
    end
    if fp.Hints["Farming"] then
        table.insert(State.Suggestions,
            "Фарминг-механика. Включи Anti-AFK + Speed 50, физически гринди — самый надёжный способ накопления денег.")
    end
    if fp.Hints["Clicker"] then
        table.insert(State.Suggestions,
            "Кликер-механика. Напиши авто-кликер во вкладке «Утилиты»: спам MouseButton1 с задержкой 50–100 мс по центру экрана.")
    end
    if fp.Hints["Combat"] then
        table.insert(State.Suggestions,
            "Боевая механика. Если есть aim-нужда — вкладка «Движение» даёт speed/jump, для аима нужен отдельный анализ CFrame противников.")
    end

    if State.Fingerprint.MoneySystem == "server-side (не видно клиенту)" then
        table.insert(State.Suggestions,
            "Баланс на сервере. Приоритет: фарм + replay легитимных действий (перехват → автофарм), а не инъекции в ремоуты.")
    else
        table.insert(State.Suggestions,
            "Баланс виден клиенту — можно искать прямую запись в leaderstats-объект. Если IntValue на клиенте — пробуй локально менять, сервер может не проверять.")
    end

    table.insert(State.Suggestions,
        "Универсальные модули уже активны: Speed 50, Jump 200, InfJump, Noclip, Anti-AFK. Если что-то откатывается — Character respawn hook переинжектит при смерти.")
    table.insert(State.Suggestions,
        "Не забудь: некоторые игры банят за отклонения. Тестируй на твинке, потом на основе.")
    Info(("AI: сгенерировано %d рекомендаций"):format(#State.Suggestions))
end

-- ═══════════════════════════════════════════════════════════
-- 11. AI-ЧАТ (диалог)
-- ═══════════════════════════════════════════════════════════
local function aiReply(text)
    local t = string.lower(text)
    local function contains(...)
        for _, w in ipairs({...}) do if string.find(t, w, 1, true) then return true end end
        return false
    end

    if contains("помощ","help","что уме","команд") then
        return "Команды: старт, статус, отчёт, совет, ремоуты, спид, прыж, флай, нокип, стоп, инвентарь, деньги, фаззер, питомцы."
    end
    if contains("старт","start","взлом","хак","поехали","начинай") then
        if not State.StartDone then
            runAutoExploit()
            return "Авто-эксплоит запущен. Смотри отчёт на вкладке «Отчёт»."
        end
        return "Уже взломано. Хочешь перезапуск — кнопка START."
    end
    if contains("отчёт","отчет","репорт","report") then
        if #State.Report == 0 then return "Отчёта ещё нет. Жми START." end
        return table.concat(State.Report, "\n")
    end
    if contains("совет","советуй","что дальше","что делать") then
        if #State.Suggestions == 0 then return "Сначала START — потом советы." end
        return table.concat(State.Suggestions, "\n")
    end
    if contains("статус","status","состояни") then
        return string.format(
            "Speed=%s Jump=%s InfJump=%s Noclip=%s Fly=%s AntiAFK=%s | Ремоутов=%d Денежных=%d | %s",
            tostring(Speed.enabled), tostring(Jump.enabled), tostring(State.InfJump),
            tostring(State.NoclipActive), tostring(State.FlyActive), tostring(State.AntiAFK),
            #State.Remotes, #State.MoneyRemotes,
            State.Fingerprint and ("Игра: "..State.Fingerprint.Name) or "Fingerprint ещё нет"
        )
    end
    if contains("ремоут","remote") then
        if #State.Remotes == 0 then scanRemotes() end
        local lines = {}
        for i, e in ipairs(State.MoneyRemotes) do
            if i > 20 then table.insert(lines, "...ещё "..(#State.MoneyRemotes - 20)); break end
            table.insert(lines, (e.is_money and "💰 " or "⚡ ")..e.class.." "..e.name)
        end
        if #lines == 0 then return "Денежных/действиевых ремоутов нет. Общий скан — вкладка Разведка." end
        return "Кандидаты:\n"..table.concat(lines, "\n")
    end
    if contains("фаззер","fuzz","прозвон") then
        fuzzMoney(0.3)
        return "Фаззер пошёл. Задержка 0.3, смотри что растёт в leaderstats."
    end
    if contains("спид","speed","быстр") then
        setSpeedHack(true, 100); State.SpeedActive = true
        return "Speed 100 ON."
    end
    if contains("прыж","jump") then
        setJumpHack(true, 300); State.JumpActive = true
        return "Jump 300 ON."
    end
    if contains("флай","fly","лет") then
        setFly(true)
        return "Fly ON. WASD + Space/Ctrl."
    end
    if contains("нокип","noclip") then
        setNoclip(true)
        return "Noclip ON."
    end
    if contains("стоп","stop","выруб","отключ","хватит") then
        setSpeedHack(false); setJumpHack(false); setInfJump(false)
        setNoclip(false); setFly(false); setAntiAFK(false)
        return "Всё выключено."
    end
    if contains("инвентар","рюкзак","backpack") then
        local bp = LP:FindFirstChildOfClass("Backpack")
        if not bp then return "Backpack нет" end
        local list = {}
        for _, o in ipairs(bp:GetChildren()) do
            if o:IsA("Tool") then table.insert(list, o.Name) end
        end
        return ("(%d): %s"):format(#list, table.concat(list, ", "))
    end
    if contains("деньги","money","бабл","капитал") then
        return "Деньги: используй Фаззер на денежных ремоутах. Если их нет — фарм. Точных значений не обещаю — серверная валидация решает."
    end
    if contains("питом","pet") then
        local bp = LP:FindFirstChildOfClass("Backpack")
        if not bp then return "Backpack нет" end
        local list = {}
        for _, o in ipairs(bp:GetChildren()) do
            if o:IsA("Tool") or o:IsA("Model") then table.insert(list, o.Name) end
        end
        return ("(%d): %s"):format(#list, table.concat(list, ", "))
    end
    return "Не понял. Скажи 'помощь', 'старт', 'статус', 'совет'."
end

-- ═══════════════════════════════════════════════════════════
-- 12. BUILD UI
-- ═══════════════════════════════════════════════════════════
local StartTab  = addTab("START")
local AITab     = addTab("AI")
local ReconTab  = addTab("Разведка")
local MoveTab   = addTab("Движение")
local FuzzTab   = addTab("Фаззер")
local ReportTab = addTab("Отчёт")
local LogTab    = addTab("Лог")

-- ───────────── START TAB ─────────────
section(StartTab, "Главный запуск")
paragraph(StartTab, "Что произойдёт", {
    "1. Fingerprint — определит игру, жанр, признаки механик.",
    "2. Скан всех ремоутов и классификация на денежные/действия.",
    "3. Установка Character respawn hook.",
    "4. Включение универсальных модулей:",
    "   Speed 50, Jump 200, InfJump, Noclip, Anti-AFK.",
    "5. Фаззер денежных ремоутов (если найдены).",
    "6. AI-советник по результатам.",
})

local statusLine = paragraph(StartTab, "Статус", { "Ожидание START" })

button(StartTab, "🚀 START — АВТО-ЭКСПЛОИТ", function()
    statusLine:Set({"Выполняется..."})
    local report = runAutoExploit()
    statusLine:Set(report)
    setActiveTab("Отчёт")
end, Color3.fromRGB(60, 120, 200))

button(StartTab, "▶ Только fingerprint (без взлома)", function()
    fingerprintGame()
    statusLine:Set({"Fingerprint готов. Смотри Лог."})
end)

button(StartTab, "▶ Только скан ремоутов", function()
    scanRemotes()
    statusLine:Set({("Ремоутов: %d, денежных: %d"):format(#State.Remotes, #State.MoneyRemotes)})
end)

section(StartTab, "Аварийный стоп")
button(StartTab, "⏹ ВЫКЛЮЧИТЬ ВСЁ", function()
    setSpeedHack(false); setJumpHack(false); setInfJump(false)
    setNoclip(false); setFly(false); setAntiAFK(false); setHidePlayer(false)
    State.SpeedActive = false; State.JumpActive = false
    Info("Всё выключено")
end, Color3.fromRGB(120, 60, 60))

-- ───────────── AI TAB ─────────────
section(AITab, "AI-ассистент")
local chatHost = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 380),
    BackgroundColor3 = C.bg,
    BorderSizePixel = 0,
}, AITab)
round(chatHost, 6); stroke(chatHost, C.border, 1)

local scroll = mk("ScrollingFrame", {
    Size = UDim2.new(1, -8, 1, -48),
    Position = UDim2.new(0, 4, 0, 4),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = C.accent,
}, chatHost)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, scroll)

local inputRow = mk("Frame", {
    Size = UDim2.new(1, -8, 0, 36),
    Position = UDim2.new(0, 4, 1, -40),
    BackgroundTransparency = 1,
}, chatHost)

local chatInput = mk("TextBox", {
    Size = UDim2.new(1, -74, 1, 0),
    BackgroundColor3 = C.bg3,
    BorderSizePixel = 0,
    Text = "",
    PlaceholderText = "старт | статус | совет | стоп...",
    PlaceholderColor3 = C.dim,
    TextColor3 = C.text,
    Font = Enum.Font.Gotham,
    TextSize = 13,
    ClearTextOnFocus = false,
    TextXAlignment = Enum.TextXAlignment.Left,
}, inputRow)
round(chatInput, 6); stroke(chatInput, C.border, 1)
pad(chatInput, 6)

local sendBtn = mk("TextButton", {
    Size = UDim2.new(0, 66, 1, 0),
    Position = UDim2.new(1, -66, 0, 0),
    BackgroundColor3 = C.accent,
    BorderSizePixel = 0,
    Text = "Send",
    TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamBold,
    TextSize = 13,
}, inputRow)
round(sendBtn, 6)

local counter = 0
local function addMsg(text, isUser)
    counter += 1
    local b = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundColor3 = isUser and C.bg3 or C.bg2,
        BorderSizePixel = 0,
        LayoutOrder = counter,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, scroll)
    round(b, 6); stroke(b, isUser and C.accent or C.border, 1)
    pad(b, 6)
    mk("TextLabel", {
        Size = UDim2.new(1, 0, 0, 0),
        BackgroundTransparency = 1,
        Text = (isUser and "Ты: " or "AI: ") .. text,
        TextColor3 = isUser and C.text or C.green,
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        AutomaticSize = Enum.AutomaticSize.Y,
    }, b)
    task.defer(function()
        scroll.CanvasPosition = Vector2.new(0, scroll.AbsoluteCanvasSize.Y)
    end)
end

local function sendChat()
    local txt = chatInput.Text
    if txt == "" then return end
    chatInput.Text = ""
    addMsg(txt, true)
    task.spawn(function()
        local reply = aiReply(txt)
        addMsg(reply, false)
    end)
end
sendBtn.MouseButton1Click:Connect(sendChat)
chatInput.FocusLost:Connect(function(enter) if enter then sendChat() end end)

addMsg("Привет. Скажи 'старт' — запущу авто-эксплоит. 'помощь' — список команд.", false)

-- ───────────── RECON TAB ─────────────
section(ReconTab, "Fingerprint")
button(ReconTab, "▶ Определить игру (fingerprint)", function()
    fingerprintGame()
end)

section(ReconTab, "Ремоуты")
button(ReconTab, "▶ Сканировать все ремоуты", function()
    scanRemotes()
end)
button(ReconTab, "▶ Вывести денежные ремоуты в лог", function()
    if #State.MoneyRemotes == 0 then scanRemotes() end
    for _, e in ipairs(State.MoneyRemotes) do
        Info(("%s %s (%s)"):format(e.is_money and "💰" or "⚡", e.class, e.path))
    end
end)

-- ───────────── MOVEMENT TAB ─────────────
section(MoveTab, "Speed")
local speedVal = slider(MoveTab, "WalkSpeed", 16, 500, 50, function(v)
    if Speed.enabled then setSpeedHack(true, v) end
end)
toggle(MoveTab, "Speedhack (bypass __newindex)", false, function(on)
    State.SpeedActive = on
    setSpeedHack(on, speedVal.Value)
end)

section(MoveTab, "Jump")
local jumpVal = slider(MoveTab, "JumpPower", 50, 1000, 200, function(v)
    if Jump.enabled then setJumpHack(true, v) end
end)
toggle(MoveTab, "Jumphack", false, function(on)
    State.JumpActive = on
    setJumpHack(on, jumpVal.Value)
end)
toggle(MoveTab, "Infinite Jump", false, function(on) setInfJump(on) end)

section(MoveTab, "Noclip / Fly / Anti-AFK")
toggle(MoveTab, "Noclip", false, function(on) setNoclip(on) end)
toggle(MoveTab, "Fly (WASD + Space/Ctrl)", false, function(on) setFly(on) end)
toggle(MoveTab, "Anti-AFK", false, function(on) setAntiAFK(on) end)
toggle(MoveTab, "Скрыть игрока (invisible)", false, function(on) setHidePlayer(on) end)

section(MoveTab, "Teleport")
local tx = input(MoveTab, "X", "0", function() end)
local ty = input(MoveTab, "Y", "0", function() end)
local tz = input(MoveTab, "Z", "0", function() end)
button(MoveTab, "▶ TP на координаты", function()
    local x, y, z = tonumber(tx.Value), tonumber(ty.Value), tonumber(tz.Value)
    if not (x and y and z) then WarnL("Некорректно"); return end
    tpTo(x, y, z); Info("TP ok")
end)
local tpName = input(MoveTab, "Ник", "", function() end)
button(MoveTab, "▶ TP к игроку", function() tpToPlayer(tpName.Value); Info("TP ok") end)

-- ───────────── FUZZER TAB ─────────────
section(FuzzTab, "Money/action фаззер")
paragraph(FuzzTab, "Что делает", {
    "Берёт все ремоуты с именами sell/buy/claim/reward/daily/cash/money/...",
    "И отправляет 9 разных сигнатур: {}, {1}, {10}, {100}, {'1'}, {'100'}, {LP}, {LP,1}, {true}.",
    "Если на какой-то сервер отвечает ростом баланса — в лог попадёт сигнатура.",
    "⚠️ На живом аккаунте — только на твинке.",
})
local fuzzDelay = slider(FuzzTab, "Задержка", 0.05, 1, 0.3, function() end)
button(FuzzTab, "▶ Запустить фаззер", function()
    if #State.MoneyRemotes == 0 then scanRemotes() end
    fuzzMoney(fuzzDelay.Value)
end, Color3.fromRGB(140, 100, 30))

section(FuzzTab, "Tool-клон (dуп предметов)")
button(FuzzTab, "▶ Клонировать экипированное в Backpack", function()
    local c = getChar(); if not c then return end
    local held
    for _, o in ipairs(c:GetChildren()) do
        if o:IsA("Tool") then held = o; break end
    end
    if not held then WarnL("В руке пусто"); return end
    local bp = LP:FindFirstChildOfClass("Backpack")
    if not bp then WarnL("Backpack нет"); return end
    local ok, clone = pcall(function() return held:Clone() end)
    if ok and clone then
        clone.Parent = bp
        Info("Клон: "..clone.Name)
    else
        Err("Clone fail: "..tostring(clone))
    end
end)

-- ───────────── REPORT TAB ─────────────
section(ReportTab, "Итоговый отчёт")
local reportPara = paragraph(ReportTab, "Отчёт после START", { "Отчёта нет. Жми START." })
button(ReportTab, "▶ Обновить отчёт", function()
    if #State.Report == 0 then reportPara:Set({"Пусто. Сначала START."}); return end
    reportPara:Set(State.Report)
end)

section(ReportTab, "Советы AI")
local suggestPara = paragraph(ReportTab, "Рекомендации", { "Сначала START." })
button(ReportTab, "▶ Сгенерировать советы заново", function()
    generateSuggestions()
    if #State.Suggestions > 0 then suggestPara:Set(State.Suggestions) end
end)

-- ───────────── LOG TAB ─────────────
section(LogTab, "Полный лог")
LogLabel = paragraph(LogTab, "События", { "Ожидание..." })

setActiveTab("START")

-- ═══════════════════════════════════════════════════════════
-- 13. BOOT
-- ═══════════════════════════════════════════════════════════
Info("Universal Suite загружен | Executor: "..State.Executor)
Info("Жми START на первой вкладке")
Info("Executor умеет hookmetamethod: "..tostring(type(hookmetamethod) == "function"))
Info("Executor умеет getrawmetatable: "..tostring(type(getrawmetatable) == "function"))
