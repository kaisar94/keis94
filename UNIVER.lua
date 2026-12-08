-- Luau, Roblox executor, client-side
-- Цель: Kaisar Panel v2 — Anti-AFK + Speed + Jump + CE-сканер + minimize/close

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS        = game:GetService("UserInputService")
local TweenSvc   = game:GetService("TweenService")
local LP         = Players.LocalPlayer
local PlayerGui  = LP:WaitForChild("PlayerGui", 10) or LP:FindFirstChildOfClass("PlayerGui")

if PlayerGui then
    for _, old in ipairs(PlayerGui:GetChildren()) do
        if old:IsA("ScreenGui") and (old.Name == "KaisarPanel" or old.Name == "KaisarProxy") then
            pcall(function() old:Destroy() end)
        end
    end
end

-- ═══════════════════════════════════════════════════════════
-- ЦВЕТА
-- ═══════════════════════════════════════════════════════════
local C = {
    bg = Color3.fromRGB(10, 10, 15),
    bgGrad1 = Color3.fromRGB(20, 18, 32), bgGrad2 = Color3.fromRGB(12, 14, 24),
    card = Color3.fromRGB(22, 22, 30), card2 = Color3.fromRGB(30, 30, 42),
    cardHover = Color3.fromRGB(40, 40, 56),
    accent = Color3.fromRGB(124, 58, 237), accent2 = Color3.fromRGB(59, 130, 246),
    green = Color3.fromRGB(16, 185, 129), red = Color3.fromRGB(239, 68, 68),
    gold = Color3.fromRGB(251, 191, 36), cyan = Color3.fromRGB(34, 211, 238),
    text = Color3.fromRGB(228, 228, 231), dim = Color3.fromRGB(113, 113, 122),
    border = Color3.fromRGB(45, 45, 58), borderHi = Color3.fromRGB(80, 80, 100),
}

-- ═══════════════════════════════════════════════════════════
-- ХЕЛПЕРЫ
-- ═══════════════════════════════════════════════════════════
local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function round(o, r)
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r or 8); c.Parent = o
end
local function stroke(o, col, th, trans)
    local s = Instance.new("UIStroke")
    s.Color = col or C.border; s.Thickness = th or 1; s.Transparency = trans or 0
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = o
    return s
end
local function pad(o, p, p2)
    local pd = Instance.new("UIPadding")
    pd.PaddingTop = UDim.new(0, p); pd.PaddingBottom = UDim.new(0, p2 or p)
    pd.PaddingLeft = UDim.new(0, p); pd.PaddingRight = UDim.new(0, p2 or p)
    pd.Parent = o
end
local function gradient(o, c1, c2, rot)
    local g = Instance.new("UIGradient")
    g.Color = ColorSequence.new(c1, c2); g.Rotation = rot or 90; g.Parent = o
    return g
end

if not PlayerGui then return warn("[Kaisar] PlayerGui нет") end

local gui = Instance.new("ScreenGui")
gui.Name = "KaisarPanel"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
gui.Parent = PlayerGui

-- ═══════════════════════════════════════════════════════════
-- ГЛАВНОЕ ОКНО
-- ═══════════════════════════════════════════════════════════
local WIN_FULL = UDim2.new(0, 680, 0, 560)
local WIN_MIN  = UDim2.new(0, 680, 0, 52)

local shadow = mk("Frame", {
    Size = WIN_FULL, Position = UDim2.new(0.5, -338, 0.5, -276),
    BackgroundColor3 = Color3.new(0,0,0), BackgroundTransparency = 0.5,
    BorderSizePixel = 0, ZIndex = 0,
}, gui)
round(shadow, 16)

local win = mk("Frame", {
    Size = WIN_FULL, Position = UDim2.new(0.5, -340, 0.5, -280),
    BackgroundColor3 = C.bg, BorderSizePixel = 0, Active = true,
    ClipsDescendants = true, ZIndex = 1,
}, gui)
round(win, 14); stroke(win, C.border, 1)

local bgGrad = mk("Frame", {
    Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = C.bgGrad1,
    BorderSizePixel = 0, ZIndex = 1,
}, win)
round(bgGrad, 14); gradient(bgGrad, C.bgGrad1, C.bgGrad2, 135)

-- ═══ HEADER ═══
local header = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 52), BackgroundTransparency = 1,
    BorderSizePixel = 0, ZIndex = 2,
}, win)

local logo = mk("Frame", {
    Size = UDim2.new(0, 28, 0, 28), Position = UDim2.new(0, 16, 0, 12),
    BackgroundColor3 = C.accent, BorderSizePixel = 0, ZIndex = 3,
}, header)
round(logo, 8); gradient(logo, C.accent, C.accent2, 135)

mk("TextLabel", {
    Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
    Text = "K", TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamBlack, TextSize = 15, ZIndex = 4,
}, logo)

mk("TextLabel", {
    Size = UDim2.new(0, 400, 0, 28), Position = UDim2.new(0, 56, 0, 12),
    BackgroundTransparency = 1, Text = "Kaisar Panel",
    TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 17,
    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
}, header)

mk("TextLabel", {
    Size = UDim2.new(0, 400, 0, 14), Position = UDim2.new(0, 56, 0, 32),
    BackgroundTransparency = 1, Text = "speed · jump · anti-afk · scanner",
    TextColor3 = C.dim, Font = Enum.Font.Gotham, TextSize = 10,
    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 3,
}, header)

-- Кнопки minimize и close
local function headerBtn(text, xOffset, hoverColor)
    local b = mk("TextButton", {
        Size = UDim2.new(0, 30, 0, 30),
        Position = UDim2.new(1, xOffset, 0, 11),
        BackgroundColor3 = C.card, BorderSizePixel = 0,
        Text = text, TextColor3 = C.dim,
        Font = Enum.Font.GothamBold, TextSize = 18,
        AutoButtonColor = false, Active = true, ZIndex = 3,
    }, header)
    round(b, 8); stroke(b, C.border, 1)
    b.MouseEnter:Connect(function()
        TweenSvc:Create(b, TweenInfo.new(0.15), {
            BackgroundColor3 = hoverColor or C.cardHover,
            TextColor3 = Color3.new(1,1,1),
        }):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenSvc:Create(b, TweenInfo.new(0.15), {
            BackgroundColor3 = C.card, TextColor3 = C.dim,
        }):Play()
    end)
    return b
end

local closeBtn    = headerBtn("×", -42, C.red)
local minimizeBtn = headerBtn("–", -80, C.accent)

-- Minimize
local minimized = false
local function setMinimized(m)
    minimized = m
    local target = m and WIN_MIN or WIN_FULL
    TweenSvc:Create(win, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = target
    }):Play()
    TweenSvc:Create(shadow, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = target
    }):Play()
    minimizeBtn.Text = m and "□" or "–"
end
minimizeBtn.MouseButton1Click:Connect(function() setMinimized(not minimized) end)
closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

-- Drag
do
    local dragging, dragStart, startPos = false, nil, nil
    header.InputBegan:Connect(function(input)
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
            shadow.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X + 2,
                                         startPos.Y.Scale, startPos.Y.Offset + delta.Y + 4)
        end
    end)
end

-- ═══ SIDEBAR ═══
local sidebar = mk("Frame", {
    Size = UDim2.new(0, 150, 1, -68), Position = UDim2.new(0, 12, 0, 60),
    BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2,
}, win)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, sidebar)

local content = mk("Frame", {
    Size = UDim2.new(1, -180, 1, -68), Position = UDim2.new(0, 168, 0, 60),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    ClipsDescendants = true, ZIndex = 2,
}, win)

local Tabs, TabBtns = {}, {}

-- ═══════════════════════════════════════════════════════════
-- КОМПОНЕНТЫ
-- ═══════════════════════════════════════════════════════════
local function addTab(name, icon, order)
    local btn = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = C.card,
        BackgroundTransparency = 0.3, BorderSizePixel = 0,
        Text = "", AutoButtonColor = false, Active = true,
        LayoutOrder = order, ZIndex = 3,
    }, sidebar)
    round(btn, 8)
    local st = stroke(btn, C.border, 1)

    mk("TextLabel", {
        Size = UDim2.new(0, 30, 1, 0), Position = UDim2.new(0, 8, 0, 0),
        BackgroundTransparency = 1, Text = icon, TextColor3 = C.text,
        Font = Enum.Font.GothamBold, TextSize = 16, ZIndex = 4,
    }, btn)

    local lbl = mk("TextLabel", {
        Size = UDim2.new(1, -44, 1, 0), Position = UDim2.new(0, 40, 0, 0),
        BackgroundTransparency = 1, Text = name, TextColor3 = C.text,
        Font = Enum.Font.GothamSemibold, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4,
    }, btn)

    local indicator = mk("Frame", {
        Size = UDim2.new(0, 3, 0.6, 0), Position = UDim2.new(0, 0, 0.2, 0),
        BackgroundColor3 = C.accent, BorderSizePixel = 0,
        ZIndex = 4, Visible = false,
    }, btn)
    round(indicator, 2)

    TabBtns[name] = { btn = btn, lbl = lbl, indicator = indicator, stroke = st }

    btn.MouseEnter:Connect(function()
        if not Tabs[name].Visible then
            TweenSvc:Create(btn, TweenInfo.new(0.15), {
                BackgroundColor3 = C.card2, BackgroundTransparency = 0
            }):Play()
        end
    end)
    btn.MouseLeave:Connect(function()
        if not Tabs[name].Visible then
            TweenSvc:Create(btn, TweenInfo.new(0.15), {
                BackgroundColor3 = C.card, BackgroundTransparency = 0.3
            }):Play()
        end
    end)
    btn.MouseButton1Click:Connect(function()
        for n, f in pairs(Tabs) do f.Visible = (n == name) end
        for n, data in pairs(TabBtns) do
            local active = (n == name)
            TweenSvc:Create(data.btn, TweenInfo.new(0.2), {
                BackgroundColor3 = active and C.card2 or C.card,
                BackgroundTransparency = active and 0 or 0.3,
            }):Play()
            TweenSvc:Create(data.stroke, TweenInfo.new(0.2), {
                Color = active and C.borderHi or C.border
            }):Play()
            TweenSvc:Create(data.lbl, TweenInfo.new(0.2), {
                TextColor3 = active and Color3.new(1,1,1) or C.text
            }):Play()
            data.indicator.Visible = active
        end
    end)

    local scroll = mk("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, 0), Position = UDim2.new(0, 0, 0, 0),
        BackgroundTransparency = 1, BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4, ScrollBarImageColor3 = C.accent,
        Visible = false, ZIndex = 3,
    }, content)
    mk("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, scroll)
    mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10) }, scroll)

    Tabs[name] = scroll
    return scroll
end

local function section(parent, titleText, subtitle, order)
    local card = mk("Frame", {
        Size = UDim2.new(1, 0, 0, subtitle and 62 or 46),
        BackgroundColor3 = C.card, BorderSizePixel = 0,
        LayoutOrder = order or 0, ZIndex = 4,
    }, parent)
    round(card, 10); stroke(card, C.border, 1)

    local bar = mk("Frame", {
        Size = UDim2.new(0, 3, 0, 18), Position = UDim2.new(0, 14, 0, 14),
        BackgroundColor3 = C.accent, BorderSizePixel = 0, ZIndex = 5,
    }, card)
    round(bar, 2); gradient(bar, C.accent, C.accent2, 90)

    mk("TextLabel", {
        Size = UDim2.new(1, -30, 0, 18), Position = UDim2.new(0, 24, 0, 14),
        BackgroundTransparency = 1, Text = titleText, TextColor3 = C.text,
        Font = Enum.Font.GothamBold, TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
    }, card)

    if subtitle then
        mk("TextLabel", {
            Size = UDim2.new(1, -30, 0, 20), Position = UDim2.new(0, 24, 0, 32),
            BackgroundTransparency = 1, Text = subtitle, TextColor3 = C.dim,
            Font = Enum.Font.Gotham, TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, ZIndex = 5,
        }, card)
    end
    return card
end

local function ripple(btn, x, y)
    local r = mk("Frame", {
        Size = UDim2.new(0, 0, 0, 0), Position = UDim2.new(0, x, 0, y),
        BackgroundColor3 = Color3.new(1,1,1), BackgroundTransparency = 0.6,
        BorderSizePixel = 0, ZIndex = 10,
    }, btn)
    local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = r
    TweenSvc:Create(r, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = UDim2.new(0, 200, 0, 200),
        Position = UDim2.new(0, x - 100, 0, y - 100),
        BackgroundTransparency = 1,
    }):Play()
    task.delay(0.5, function() r:Destroy() end)
end

local function button(parent, label, color, callback, order)
    local b = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = C.card2,
        BorderSizePixel = 0, Text = label, TextColor3 = C.text,
        Font = Enum.Font.GothamSemibold, TextSize = 13,
        AutoButtonColor = false, Active = true,
        LayoutOrder = order or 0, ClipsDescendants = true, ZIndex = 5,
    }, parent)
    round(b, 8)
    local st = stroke(b, C.border, 1)

    if color then
        local g = mk("Frame", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = color,
            BackgroundTransparency = 0.7, BorderSizePixel = 0, ZIndex = 4,
        }, b)
        round(g, 8); gradient(g, color, C.accent2, 0)
        b.TextColor3 = Color3.new(1,1,1)
    end

    b.MouseEnter:Connect(function()
        TweenSvc:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = C.cardHover }):Play()
        TweenSvc:Create(st, TweenInfo.new(0.15), { Color = C.borderHi }):Play()
    end)
    b.MouseLeave:Connect(function()
        TweenSvc:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = C.card2 }):Play()
        TweenSvc:Create(st, TweenInfo.new(0.15), { Color = C.border }):Play()
    end)
    b.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            local pos = UIS:GetMouseLocation()
            local rel = b.AbsolutePosition
            ripple(b, pos.X - rel.X, pos.Y - rel.Y)
            TweenSvc:Create(b, TweenInfo.new(0.08), {
                Size = UDim2.new(1, -4, 0, 38), Position = UDim2.new(0, 2, 0, 1),
            }):Play()
        end
    end)
    b.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            TweenSvc:Create(b, TweenInfo.new(0.1), {
                Size = UDim2.new(1, 0, 0, 40), Position = UDim2.new(0, 0, 0, 0),
            }):Play()
        end
    end)
    b.MouseButton1Click:Connect(function()
        local ok, err = pcall(callback)
        if not ok then warn("[Kaisar] "..tostring(err)) end
    end)
    return b
end

local function toggle(parent, label, subtitle, initial, callback, order)
    local card = mk("Frame", {
        Size = UDim2.new(1, 0, 0, subtitle and 56 or 46),
        BackgroundColor3 = C.card, BorderSizePixel = 0,
        LayoutOrder = order or 0, ZIndex = 4,
    }, parent)
    round(card, 10); stroke(card, C.border, 1)

    mk("TextLabel", {
        Size = UDim2.new(1, -110, 0, subtitle and 20 or 46),
        Position = UDim2.new(0, 16, 0, subtitle and 8 or 0),
        BackgroundTransparency = 1, Text = label, TextColor3 = C.text,
        Font = Enum.Font.GothamSemibold, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
    }, card)

    if subtitle then
        mk("TextLabel", {
            Size = UDim2.new(1, -110, 0, 20), Position = UDim2.new(0, 16, 0, 28),
            BackgroundTransparency = 1, Text = subtitle, TextColor3 = C.dim,
            Font = Enum.Font.Gotham, TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
        }, card)
    end

    local track = mk("Frame", {
        Size = UDim2.new(0, 48, 0, 26), Position = UDim2.new(1, -64, 0.5, -13),
        BackgroundColor3 = C.card2, BorderSizePixel = 0, ZIndex = 5,
    }, card)
    round(track, 13)
    local trSt = stroke(track, C.border, 1)

    local glow = mk("Frame", {
        Size = UDim2.new(0, 56, 0, 34), Position = UDim2.new(0, -4, 0.5, -17),
        BackgroundColor3 = C.green, BackgroundTransparency = 1,
        BorderSizePixel = 0, ZIndex = 4,
    }, track)
    round(glow, 17)

    local knob = mk("Frame", {
        Size = UDim2.new(0, 20, 0, 20), Position = UDim2.new(0, 3, 0.5, -10),
        BackgroundColor3 = C.dim, BorderSizePixel = 0, ZIndex = 6,
    }, track)
    round(knob, 10)

    local click = mk("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1,
        Text = "", AutoButtonColor = false, Active = true, ZIndex = 7,
    }, card)

    local state = { Value = initial or false }
    local function refresh(animated)
        local info = TweenInfo.new(animated and 0.25 or 0, Enum.EasingStyle.Quad)
        if state.Value then
            TweenSvc:Create(track, info, { BackgroundColor3 = C.green }):Play()
            TweenSvc:Create(trSt, info, { Color = C.green }):Play()
            TweenSvc:Create(knob, info, {
                Position = UDim2.new(1, -23, 0.5, -10),
                BackgroundColor3 = Color3.new(1,1,1),
            }):Play()
            TweenSvc:Create(glow, info, { BackgroundTransparency = 0.85 }):Play()
        else
            TweenSvc:Create(track, info, { BackgroundColor3 = C.card2 }):Play()
            TweenSvc:Create(trSt, info, { Color = C.border }):Play()
            TweenSvc:Create(knob, info, {
                Position = UDim2.new(0, 3, 0.5, -10),
                BackgroundColor3 = C.dim,
            }):Play()
            TweenSvc:Create(glow, info, { BackgroundTransparency = 1 }):Play()
        end
    end
    refresh(false)

    click.MouseButton1Click:Connect(function()
        state.Value = not state.Value
        refresh(true)
        local ok, err = pcall(callback, state.Value)
        if not ok then warn("[Kaisar] toggle: "..tostring(err)) end
    end)
    return state
end

local function slider(parent, label, minv, maxv, def, callback, order)
    local card = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 70), BackgroundColor3 = C.card,
        BorderSizePixel = 0, LayoutOrder = order or 0, ZIndex = 4,
    }, parent)
    round(card, 10); stroke(card, C.border, 1)

    mk("TextLabel", {
        Size = UDim2.new(1, -100, 0, 20), Position = UDim2.new(0, 16, 0, 8),
        BackgroundTransparency = 1, Text = label, TextColor3 = C.text,
        Font = Enum.Font.GothamSemibold, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
    }, card)

    local valLbl = mk("TextLabel", {
        Size = UDim2.new(0, 70, 0, 20), Position = UDim2.new(1, -86, 0, 8),
        BackgroundTransparency = 1, Text = string.format("%.0f", def),
        TextColor3 = C.accent, Font = Enum.Font.GothamBold, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5,
    }, card)

    local track = mk("Frame", {
        Size = UDim2.new(1, -32, 0, 6), Position = UDim2.new(0, 16, 0, 46),
        BackgroundColor3 = C.card2, BorderSizePixel = 0, ZIndex = 5,
    }, card)
    round(track, 3)

    local fill = mk("Frame", {
        Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = C.accent,
        BorderSizePixel = 0, ZIndex = 6,
    }, track)
    round(fill, 3); gradient(fill, C.accent, C.accent2, 0)

    local knob = mk("Frame", {
        Size = UDim2.new(0, 16, 0, 16), Position = UDim2.new(0, -8, 0.5, -8),
        BackgroundColor3 = Color3.new(1,1,1), BorderSizePixel = 0, ZIndex = 7,
    }, track)
    round(knob, 8)

    local knobGlow = mk("Frame", {
        Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(0.5, -12, 0.5, -12),
        BackgroundColor3 = C.accent, BackgroundTransparency = 0.6,
        BorderSizePixel = 0, ZIndex = 6,
    }, knob)
    round(knobGlow, 12)

    local dragBtn = mk("TextButton", {
        Size = UDim2.new(1, 16, 1, 24), Position = UDim2.new(0, -8, 0, -12),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
        Active = true, ZIndex = 8,
    }, track)

    local state = { Value = def }
    local function setX(x)
        local pct = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local val = minv + (maxv - minv) * pct
        state.Value = val
        TweenSvc:Create(fill, TweenInfo.new(0.05), { Size = UDim2.new(pct, 0, 1, 0) }):Play()
        TweenSvc:Create(knob, TweenInfo.new(0.05), { Position = UDim2.new(pct, -8, 0.5, -8) }):Play()
        valLbl.Text = string.format("%.0f", val)
        local ok, err = pcall(callback, val)
        if not ok then warn("[Kaisar] slider: "..tostring(err)) end
    end
    do
        local pct = (def - minv) / (maxv - minv)
        fill.Size = UDim2.new(pct, 0, 1, 0)
        knob.Position = UDim2.new(pct, -8, 0.5, -8)
    end

    local dragging = false
    dragBtn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true; setX(input.Position.X)
            TweenSvc:Create(knobGlow, TweenInfo.new(0.15), { BackgroundTransparency = 0.3 }):Play()
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            setX(input.Position.X)
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
            TweenSvc:Create(knobGlow, TweenInfo.new(0.2), { BackgroundTransparency = 0.6 }):Play()
        end
    end)
    return state
end

-- ═══ NOTIFICATION ═══
local notifHost = mk("Frame", {
    Size = UDim2.new(0, 320, 0, 100), Position = UDim2.new(1, -340, 0, 60),
    BackgroundTransparency = 1, ZIndex = 20,
}, gui)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, notifHost)

local function notify(text, color)
    local card = mk("Frame", {
        Size = UDim2.new(1, 0, 0, 42), Position = UDim2.new(1, 340, 0, 0),
        BackgroundColor3 = C.card2, BorderSizePixel = 0, ZIndex = 21,
    }, notifHost)
    round(card, 8); stroke(card, color or C.accent, 1, 0.3)

    local bar = mk("Frame", {
        Size = UDim2.new(0, 3, 0, 24), Position = UDim2.new(0, 8, 0.5, -12),
        BackgroundColor3 = color or C.accent, BorderSizePixel = 0, ZIndex = 22,
    }, card)
    round(bar, 2)

    mk("TextLabel", {
        Size = UDim2.new(1, -24, 1, 0), Position = UDim2.new(0, 20, 0, 0),
        BackgroundTransparency = 1, Text = text, TextColor3 = C.text,
        Font = Enum.Font.GothamMedium, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 22,
    }, card)

    TweenSvc:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = UDim2.new(0, 0, 0, 0),
    }):Play()
    task.delay(3, function()
        TweenSvc:Create(card, TweenInfo.new(0.3), {
            Position = UDim2.new(1, 340, 0, 0), BackgroundTransparency = 1,
        }):Play()
        task.wait(0.3)
        card:Destroy()
    end)
end

-- ═══════════════════════════════════════════════════════════
-- МОДУЛИ
-- ═══════════════════════════════════════════════════════════
local function getHum()
    local c = LP.Character; if not c then return nil end
    return c:FindFirstChildOfClass("Humanoid")
end

local AntiAFK = { on = false, conn = nil }
local function setAntiAFK(on)
    AntiAFK.on = on
    if AntiAFK.conn then AntiAFK.conn:Disconnect(); AntiAFK.conn = nil end
    if not on then notify("Anti-AFK OFF", C.red); return end
    AntiAFK.conn = LP.Idled:Connect(function()
        pcall(function()
            if VirtualUser then
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new(0, 0))
            end
        end)
    end)
    notify("Anti-AFK ON", C.green)
end

local Speed = { on = false, value = 50, conn = nil, restore = nil }
local function setSpeed(on, value)
    Speed.on = on
    if value then Speed.value = value end
    if Speed.restore then pcall(Speed.restore); Speed.restore = nil end
    if Speed.conn then Speed.conn:Disconnect(); Speed.conn = nil end
    if not on then
        local h = getHum(); if h then h.WalkSpeed = 16 end
        notify("Speed OFF", C.red); return
    end

    local usedHook = false
    if hookmetamethod and getnamecallmethod then
        pcall(function()
            local mt = getrawmetatable(game)
            if mt then
                if setreadonly then pcall(setreadonly, mt, false) end
                local oldNI = rawget(mt, "__newindex")
                if oldNI then
                    hookmetamethod(game, "__newindex", function(self, idx, val)
                        if Speed.on and idx == "WalkSpeed" and getHum() == self then
                            return oldNI(self, idx, Speed.value)
                        end
                        return oldNI(self, idx, val)
                    end)
                    Speed.restore = function()
                        if mt and setreadonly then pcall(setreadonly, mt, false) end
                        if mt then rawset(mt, "__newindex", oldNI) end
                        if setreadonly and mt then pcall(setreadonly, mt, true) end
                    end
                    usedHook = true
                end
            end
        end)
    end
    if not usedHook then
        Speed.conn = RunService.Heartbeat:Connect(function()
            local h = getHum(); if h then h.WalkSpeed = Speed.value end
        end)
    end
    local h = getHum(); if h then h.WalkSpeed = Speed.value end
    notify(("Speed @ %d%s"):format(Speed.value, usedHook and " (bypass)" or ""), C.green)
end

local Jump = { on = false, value = 200, conn = nil }
local function setJump(on, value)
    Jump.on = on
    if value then Jump.value = value end
    if Jump.conn then Jump.conn:Disconnect(); Jump.conn = nil end
    if not on then
        local h = getHum(); if h then h.UseJumpPower = true; h.JumpPower = 50 end
        notify("Jump OFF", C.red); return
    end
    Jump.conn = RunService.Heartbeat:Connect(function()
        local h = getHum()
        if h then h.UseJumpPower = true; h.JumpPower = Jump.value end
    end)
    notify(("Jump @ %d"):format(Jump.value), C.green)
end

-- ═══════════════════════════════════════════════════════════
-- TAB: Anti-AFK
-- ═══════════════════════════════════════════════════════════
local tabAntiAFK = addTab("Anti-AFK", "🛡️", 1)
section(tabAntiAFK, "Anti-AFK", "Обход кика за неактивность (20 мин)", 1)
toggle(tabAntiAFK, "Активировать", "VirtualUser при Idled", false, setAntiAFK, 2)
section(tabAntiAFK, "Инфо", "При сигнале Idled — виртуальный клик. Сервер видит активность.", 3)

-- ═══════════════════════════════════════════════════════════
-- TAB: Speed
-- ═══════════════════════════════════════════════════════════
local tabSpeed = addTab("Speed", "⚡", 2)
section(tabSpeed, "Speedhack", "bypass __newindex если executor поддерживает", 1)
local speedSlider = slider(tabSpeed, "WalkSpeed", 16, 500, 50, function(v)
    if Speed.on then setSpeed(true, v) end
end, 2)
toggle(tabSpeed, "Активировать", nil, false, function(on)
    setSpeed(on, speedSlider.Value)
end, 3)

-- ═══════════════════════════════════════════════════════════
-- TAB: Jump
-- ═══════════════════════════════════════════════════════════
local tabJump = addTab("Jump", "🦘", 3)
section(tabJump, "Jumphack", "Высота прыжка", 1)
local jumpSlider = slider(tabJump, "JumpPower", 50, 1000, 200, function(v)
    if Jump.on then setJump(true, v) end
end, 2)
toggle(tabJump, "Активировать", nil, false, function(on)
    setJump(on, jumpSlider.Value)
end, 3)

-- ═══════════════════════════════════════════════════════════
-- TAB: SCANNER (Cheat Engine)
-- ═══════════════════════════════════════════════════════════
local tabScan = addTab("Scanner", "🔍", 4)

local Scanner = {
    Found = {},
    Frozen = {},
    Rows = {},          -- instance -> {row, valBox, freezeBtn, valLbl, typeLbl}
    FreezeConn = nil,
    Selected = nil,
    Mode = "name",      -- "name" | "value"
    TypeFilter = "all", -- all | number | string | bool
}

-- Кэш быстрого поиска
local function scanAllValues(keyword, mode, typeFilter)
    local results = {}
    local roots = {
        workspace,
        game:GetService("ReplicatedStorage"),
        game:GetService("ReplicatedFirst"),
        LP,
    }
    local kw = string.lower(keyword or "")
    for _, root in ipairs(roots) do
        local ok, desc = pcall(function() return root:GetDescendants() end)
        if ok and desc then
            for _, v in ipairs(desc) do
                if v:IsA("ValueBase") then
                    local typeOk = true
                    if typeFilter == "number" then
                        typeOk = v:IsA("IntValue") or v:IsA("NumberValue")
                    elseif typeFilter == "string" then
                        typeOk = v:IsA("StringValue")
                    elseif typeFilter == "bool" then
                        typeOk = v:IsA("BoolValue")
                    end
                    if typeOk then
                        local match = false
                        if mode == "name" then
                            match = (kw == "" or string.find(string.lower(v.Name), kw, 1, true) ~= nil)
                        elseif mode == "value" then
                            local vstr = string.lower(tostring(v.Value))
                            match = (kw == "" or string.find(vstr, kw, 1, true) ~= nil)
                        end
                        if match then table.insert(results, v) end
                    end
                end
            end
        end
    end
    return results
end

local function startFreezeLoop()
    if Scanner.FreezeConn then return end
    Scanner.FreezeConn = RunService.Heartbeat:Connect(function()
        for inst, target in pairs(Scanner.Frozen) do
            if inst.Parent then
                pcall(function() inst.Value = target end)
            else
                Scanner.Frozen[inst] = nil
            end
        end
        if next(Scanner.Frozen) == nil then
            if Scanner.FreezeConn then Scanner.FreezeConn:Disconnect(); Scanner.FreezeConn = nil end
        end
    end)
end

-- ─── SCANNER LAYOUT ───
-- Строка поиска + режим
local searchCard = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = C.card,
    BorderSizePixel = 0, LayoutOrder = 1, ZIndex = 4,
}, tabScan)
round(searchCard, 10); stroke(searchCard, C.border, 1)

-- Mode chips (Name / Value)
local modeNameBtn, modeValueBtn
local function makeModeChip(label, xOffset, mode)
    local b = mk("TextButton", {
        Size = UDim2.new(0, 54, 0, 22), Position = UDim2.new(0, xOffset, 0.5, -11),
        BackgroundColor3 = (Scanner.Mode == mode) and C.accent or C.card2,
        BorderSizePixel = 0, Text = label, TextColor3 = C.text,
        Font = Enum.Font.GothamSemibold, TextSize = 10,
        AutoButtonColor = false, Active = true, ZIndex = 5,
    }, searchCard)
    round(b, 6)
    b.MouseButton1Click:Connect(function()
        Scanner.Mode = mode
        TweenSvc:Create(modeNameBtn, TweenInfo.new(0.15), {
            BackgroundColor3 = (mode == "name") and C.accent or C.card2
        }):Play()
        TweenSvc:Create(modeValueBtn, TweenInfo.new(0.15), {
            BackgroundColor3 = (mode == "value") and C.accent or C.card2
        }):Play()
    end)
    return b
end
modeNameBtn  = makeModeChip("Имя",  10,  "name")
modeValueBtn = makeModeChip("Знач", 68,  "value")

local scanInput = mk("TextBox", {
    Size = UDim2.new(1, -200, 0, 28), Position = UDim2.new(0, 128, 0.5, -14),
    BackgroundColor3 = C.card2, BorderSizePixel = 0,
    Text = "", PlaceholderText = "Поиск...",
    PlaceholderColor3 = C.dim, TextColor3 = C.text,
    Font = Enum.Font.Code, TextSize = 12,
    ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
}, searchCard)
round(scanInput, 6); pad(scanInput, 6)
local scanInputStroke = stroke(scanInput, C.border, 1)

local scanBtn = mk("TextButton", {
    Size = UDim2.new(0, 60, 0, 28), Position = UDim2.new(1, -68, 0.5, -14),
    BackgroundColor3 = C.accent, BorderSizePixel = 0,
    Text = "🔍", TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamBold, TextSize = 14,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, searchCard)
round(scanBtn, 6)
scanBtn.MouseEnter:Connect(function()
    TweenSvc:Create(scanBtn, TweenInfo.new(0.15), { BackgroundColor3 = C.accent2 }):Play()
end)
scanBtn.MouseLeave:Connect(function()
    TweenSvc:Create(scanBtn, TweenInfo.new(0.15), { BackgroundColor3 = C.accent }):Play()
end)

-- Фильтр-бар
local filterBar = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = C.card,
    BorderSizePixel = 0, LayoutOrder = 2, ZIndex = 4,
}, tabScan)
round(filterBar, 8); stroke(filterBar, C.border, 1)

local filterTypes = {
    {key="all",    label="Все"},
    {key="number", label="Чис"},
    {key="string", label="Стр"},
    {key="bool",   label="Бул"},
}
local filterBtns = {}
local fx = 8
for _, ft in ipairs(filterTypes) do
    local b = mk("TextButton", {
        Size = UDim2.new(0, 40, 0, 22), Position = UDim2.new(0, fx, 0.5, -11),
        BackgroundColor3 = (ft.key == "all") and C.accent or C.card2,
        BorderSizePixel = 0, Text = ft.label, TextColor3 = C.text,
        Font = Enum.Font.GothamSemibold, TextSize = 10,
        AutoButtonColor = false, Active = true, ZIndex = 5,
    }, filterBar)
    round(b, 5)
    filterBtns[ft.key] = b
    b.MouseButton1Click:Connect(function()
        Scanner.TypeFilter = ft.key
        for k, btn in pairs(filterBtns) do
            TweenSvc:Create(btn, TweenInfo.new(0.15), {
                BackgroundColor3 = (k == ft.key) and C.accent or C.card2
            }):Play()
        end
    end)
    fx = fx + 44
end

local foundLabel = mk("TextLabel", {
    Size = UDim2.new(1, -200, 1, 0), Position = UDim2.new(0, 190, 0, 0),
    BackgroundTransparency = 1, Text = "0 найдено",
    TextColor3 = C.dim, Font = Enum.Font.GothamSemibold, TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
}, filterBar)

local refreshBtn = mk("TextButton", {
    Size = UDim2.new(0, 26, 0, 22), Position = UDim2.new(1, -60, 0.5, -11),
    BackgroundColor3 = C.card2, BorderSizePixel = 0,
    Text = "🔄", TextColor3 = C.text,
    Font = Enum.Font.GothamBold, TextSize = 12,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, filterBar)
round(refreshBtn, 5)
local clearBtn = mk("TextButton", {
    Size = UDim2.new(0, 26, 0, 22), Position = UDim2.new(1, -30, 0.5, -11),
    BackgroundColor3 = C.card2, BorderSizePixel = 0,
    Text = "🗑", TextColor3 = C.text,
    Font = Enum.Font.GothamBold, TextSize = 12,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, filterBar)
round(clearBtn, 5)

-- Результаты (фиксированная высота чтобы вместилось)
local resultsCard = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 268), BackgroundColor3 = C.card,
    BorderSizePixel = 0, LayoutOrder = 3, ZIndex = 4,
}, tabScan)
round(resultsCard, 10); stroke(resultsCard, C.border, 1)

local resultsScroll = mk("ScrollingFrame", {
    Size = UDim2.new(1, -8, 1, -8), Position = UDim2.new(0, 4, 0, 4),
    BackgroundTransparency = 1, BorderSizePixel = 0,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollBarThickness = 3, ScrollBarImageColor3 = C.accent, ZIndex = 5,
}, resultsCard)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, resultsScroll)

-- Bottom: новое значение + операции
local bottomCard = mk("Frame", {
    Size = UDim2.new(1, 0, 0, 82), BackgroundColor3 = C.card,
    BorderSizePixel = 0, LayoutOrder = 4, ZIndex = 4,
}, tabScan)
round(bottomCard, 10); stroke(bottomCard, C.border, 1)

local newValInput = mk("TextBox", {
    Size = UDim2.new(1, -110, 0, 30), Position = UDim2.new(0, 10, 0, 8),
    BackgroundColor3 = C.card2, BorderSizePixel = 0,
    Text = "", PlaceholderText = "Новое значение...",
    PlaceholderColor3 = C.dim, TextColor3 = C.text,
    Font = Enum.Font.Code, TextSize = 12,
    ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
}, bottomCard)
round(newValInput, 6); pad(newValInput, 6)
stroke(newValInput, C.border, 1)

local setSelBtn = mk("TextButton", {
    Size = UDim2.new(0, 90, 0, 30), Position = UDim2.new(1, -100, 0, 8),
    BackgroundColor3 = C.accent, BorderSizePixel = 0,
    Text = "Установить", TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamSemibold, TextSize = 12,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, bottomCard)
round(setSelBtn, 6)

local freezeSelBtn = mk("TextButton", {
    Size = UDim2.new(0, 110, 0, 26), Position = UDim2.new(0, 10, 0, 46),
    BackgroundColor3 = C.cyan, BorderSizePixel = 0,
    Text = "❄ Заморозить", TextColor3 = Color3.new(1,1,1),
    Font = Enum.Font.GothamSemibold, TextSize = 11,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, bottomCard)
round(freezeSelBtn, 6)

local unfreezeSelBtn = mk("TextButton", {
    Size = UDim2.new(0, 120, 0, 26), Position = UDim2.new(0, 126, 0, 46),
    BackgroundColor3 = C.card2, BorderSizePixel = 0,
    Text = "☀ Разморозить", TextColor3 = C.text,
    Font = Enum.Font.GothamSemibold, TextSize = 11,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, bottomCard)
round(unfreezeSelBtn, 6)

local freezeAllBtn = mk("TextButton", {
    Size = UDim2.new(0, 100, 0, 26), Position = UDim2.new(0, 252, 0, 46),
    BackgroundColor3 = C.card2, BorderSizePixel = 0,
    Text = "❄ ВСЁ", TextColor3 = C.text,
    Font = Enum.Font.GothamSemibold, TextSize = 11,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, bottomCard)
round(freezeAllBtn, 6)

local unfreezeAllBtn = mk("TextButton", {
    Size = UDim2.new(1, -372, 0, 26), Position = UDim2.new(0, 358, 0, 46),
    BackgroundColor3 = C.card2, BorderSizePixel = 0,
    Text = "☀ ВСЁ", TextColor3 = C.text,
    Font = Enum.Font.GothamSemibold, TextSize = 11,
    AutoButtonColor = false, Active = true, ZIndex = 5,
}, bottomCard)
round(unfreezeAllBtn, 6)

-- ─── СТРОКА РЕЗУЛЬТАТА ───
local function rowSetValue(inst, valStr)
    local t = inst.ClassName
    local ok = pcall(function()
        if t == "StringValue" then inst.Value = tostring(valStr)
        elseif t == "BoolValue" then inst.Value = (tostring(valStr):lower() == "true")
        else inst.Value = tonumber(valStr) or 0 end
    end)
    return ok
end

local function rowToggleFreeze(inst, data)
    if Scanner.Frozen[inst] then
        Scanner.Frozen[inst] = nil
        data.freezeBtn.Text = "❄"
        data.freezeBtn.BackgroundColor3 = C.card2
        data.freezeBtn.TextColor3 = C.dim
        data.row.BackgroundColor3 = C.card2
    else
        local currentVal = inst.Value
        Scanner.Frozen[inst] = currentVal
        startFreezeLoop()
        data.freezeBtn.Text = "☀"
        data.freezeBtn.BackgroundColor3 = C.cyan
        data.freezeBtn.TextColor3 = Color3.new(1,1,1)
        data.row.BackgroundColor3 = C.cardHover
    end
end

local function makeResultRow(inst)
    if Scanner.Rows[inst] then return Scanner.Rows[inst] end

    local row = mk("TextButton", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.card2,
        BorderSizePixel = 0, Text = "", AutoButtonColor = false,
        Active = true, ClipsDescendants = true, ZIndex = 6,
    }, resultsScroll)
    round(row, 6)
    local rowStroke = stroke(row, C.border, 1)

    -- Freeze toggle
    local freezeBtn = mk("TextButton", {
        Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(0, 3, 0.5, -12),
        BackgroundColor3 = C.card2, BorderSizePixel = 0,
        Text = "❄", TextColor3 = C.dim,
        Font = Enum.Font.GothamBold, TextSize = 12,
        AutoButtonColor = false, Active = true, ZIndex = 7,
    }, row)
    round(freezeBtn, 5)

    -- Type badge
    local typeShort = "?"
    if inst.ClassName == "IntValue" or inst.ClassName == "NumberValue" then typeShort = "#"
    elseif inst.ClassName == "StringValue" then typeShort = "s"
    elseif inst.ClassName == "BoolValue" then typeShort = "b" end

    -- Name
    local nameLbl = mk("TextLabel", {
        Size = UDim2.new(1, -170, 1, 0), Position = UDim2.new(0, 30, 0, 0),
        BackgroundTransparency = 1, Text = inst.Name,
        TextColor3 = C.text, Font = Enum.Font.GothamSemibold, TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 7,
    }, row)

    -- Type chip
    local typeLbl = mk("TextLabel", {
        Size = UDim2.new(0, 20, 1, 0), Position = UDim2.new(1, -140, 0, 0),
        BackgroundTransparency = 1, Text = typeShort,
        TextColor3 = C.accent2, Font = Enum.Font.Code, TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 7,
    }, row)

    -- Value (editable)
    local valBox = mk("TextBox", {
        Size = UDim2.new(0, 100, 0, 22), Position = UDim2.new(1, -116, 0.5, -11),
        BackgroundColor3 = C.bg, BorderSizePixel = 0,
        Text = tostring(inst.Value), TextColor3 = C.gold,
        Font = Enum.Font.Code, TextSize = 11,
        ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 7,
    }, row)
    round(valBox, 4); pad(valBox, 4)

    local data = {
        row = row, freezeBtn = freezeBtn,
        valBox = valBox, nameLbl = nameLbl, inst = inst,
    }
    Scanner.Rows[inst] = data

    freezeBtn.MouseButton1Click:Connect(function()
        rowToggleFreeze(inst, data)
    end)

    valBox.FocusLost:Connect(function()
        local ok = rowSetValue(inst, valBox.Text)
        if ok then
            valBox.Text = tostring(inst.Value)
            notify(("Установлено: %s = %s"):format(inst.Name, tostring(inst.Value)), C.green)
        else
            notify("Ошибка установки", C.red)
            valBox.Text = tostring(inst.Value)
        end
    end)

    -- Клик по строке — выделить
    row.MouseButton1Click:Connect(function()
        Scanner.Selected = inst
        for i, d in pairs(Scanner.Rows) do
            local s = d.row:FindFirstChildOfClass("UIStroke")
            if s then
                s.Color = (i == inst) and C.accent or C.border
                s.Thickness = (i == inst) and 2 or 1
            end
        end
    end)
    row.MouseEnter:Connect(function()
        if Scanner.Selected ~= inst then
            TweenSvc:Create(row, TweenInfo.new(0.15), { BackgroundColor3 = C.cardHover }):Play()
        end
    end)
    row.MouseLeave:Connect(function()
        if Scanner.Selected ~= inst then
            TweenSvc:Create(row, TweenInfo.new(0.15), { BackgroundColor3 = C.card2 }):Play()
        end
    end)

    return data
end

local function clearResults()
    for _, data in pairs(Scanner.Rows) do
        if data.row and data.row.Parent then data.row:Destroy() end
    end
    Scanner.Rows = {}
    Scanner.Selected = nil
    Scanner.Found = {}
    foundLabel.Text = "0 найдено"
end

local function doScan()
    clearResults()
    local keyword = scanInput.Text or ""
    local results = scanAllValues(keyword, Scanner.Mode, Scanner.TypeFilter)
    Scanner.Found = results
    foundLabel.Text = ("%d найдено"):format(#results)

    if #results == 0 then
        notify("Пусто — попробуй другой запрос", C.gold)
        return
    end
    -- Показываем до 300 результатов
    for i = 1, math.min(#results, 300) do
        makeResultRow(results[i])
    end
    notify(("Найдено: %d"):format(#results), C.green)
end

local function refreshValues()
    local count = 0
    for inst, data in pairs(Scanner.Rows) do
        if inst.Parent and data.valBox and data.valBox.Parent then
            pcall(function() data.valBox.Text = tostring(inst.Value) end)
            count += 1
        end
    end
    notify(("Обновлено значений: %d"):format(count), C.accent2)
end

-- Обработчики кнопок
scanBtn.MouseButton1Click:Connect(doScan)
scanInput.FocusLost:Connect(function(enter)
    if enter then doScan() end
end)

refreshBtn.MouseButton1Click:Connect(refreshValues)
clearBtn.MouseButton1Click:Connect(function()
    clearResults()
    notify("Очищено", C.red)
end)

setSelBtn.MouseButton1Click:Connect(function()
    if not Scanner.Selected then notify("Выбери строку", C.gold); return end
    local ok = rowSetValue(Scanner.Selected, newValInput.Text)
    if ok then
        local d = Scanner.Rows[Scanner.Selected]
        if d and d.valBox then d.valBox.Text = tostring(Scanner.Selected.Value) end
        notify(("Установлено: %s = %s"):format(Scanner.Selected.Name, tostring(Scanner.Selected.Value)), C.green)
    else
        notify("Ошибка", C.red)
    end
end)

freezeSelBtn.MouseButton1Click:Connect(function()
    if not Scanner.Selected then notify("Выбери строку", C.gold); return end
    local d = Scanner.Rows[Scanner.Selected]
    if d then
        rowToggleFreeze(Scanner.Selected, d)
        notify(Scanner.Frozen[Scanner.Selected] and ("Заморожено: "..Scanner.Selected.Name) or ("Разморожено: "..Scanner.Selected.Name), C.cyan)
    end
end)

unfreezeSelBtn.MouseButton1Click:Connect(function()
    if not Scanner.Selected then notify("Выбери строку", C.gold); return end
    if Scanner.Frozen[Scanner.Selected] then
        local d = Scanner.Rows[Scanner.Selected]
        if d then rowToggleFreeze(Scanner.Selected, d) end
        notify("Разморожено: "..Scanner.Selected.Name, C.text)
    else
        notify("Не заморожено", C.gold)
    end
end)

freezeAllBtn.MouseButton1Click:Connect(function()
    local n = 0
    for inst, d in pairs(Scanner.Rows) do
        if not Scanner.Frozen[inst] and inst.Parent then
            rowToggleFreeze(inst, d)
            n += 1
        end
    end
    notify(("Заморожено: %d"):format(n), C.cyan)
end)

unfreezeAllBtn.MouseButton1Click:Connect(function()
    local n = 0
    for inst, d in pairs(Scanner.Rows) do
        if Scanner.Frozen[inst] then
            rowToggleFreeze(inst, d)
            n += 1
        end
    end
    notify(("Разморожено: %d"):format(n), C.text)
end)

-- ═══════════════════════════════════════════════════════════
-- СТАРТ
-- ═══════════════════════════════════════════════════════════
for n, f in pairs(Tabs) do f.Visible = (n == "Anti-AFK") end
for n, data in pairs(TabBtns) do
    local active = (n == "Anti-AFK")
    data.btn.BackgroundColor3 = active and C.card2 or C.card
    data.btn.BackgroundTransparency = active and 0 or 0.3
    data.stroke.Color = active and C.borderHi or C.border
    data.indicator.Visible = active
end

notify("Kaisar Panel v2 загружен", C.accent)
task.delay(0.4, function()
    notify("Scanner → впиши 'Cash' или 'Money' → 🔍", C.dim)
end)
