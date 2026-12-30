--[[
  RƯƠNG + CHÌA + BOSS - Blox Fruits (Sea 2 / Sea 3). Chạy file này là tự BẬT, tự chọn Hải quân.
  Script tự nhúng chính nó để chạy lại sau khi đổi server (cần executor có queue_on_teleport).
]]
local S = [=====[
--[[
  CHEST + KEY + BOSS - Blox Fruits (Sea 2 và Sea 3)
  Tự BẬT: nhặt hết rương -> có chìa thì triệu hồi boss và đánh -> nhặt tiếp
  -> hết rương thì đổi server, script tự chạy lại ở server mới.
  Sea 2: Fist of Darkness -> Darkbeard. Sea 3: God's Chalice -> rip_indra True Form.
]]

local env = (getgenv and getgenv()) or _G
if env.CKB_STOP then pcall(env.CKB_STOP) end
-- Bị nạp 2 lần cùng lúc (Auto Execute + đổi server) thì chỉ giữ bản mới nhất
env.CKB_GEN = (env.CKB_GEN or 0) + 1
local gen = env.CKB_GEN

repeat task.wait() until game:IsLoaded()

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VIM = game:GetService("VirtualInputManager")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local plr = Players.LocalPlayer
local V = Vector3.new

local CommF = RS:WaitForChild("Remotes"):WaitForChild("CommF_")
plr:WaitForChild("Data", 60)
-- Màn hình "Pick A Side" chưa có nhân vật: phải chọn Hải quân trước rồi mới chờ
while plr.Team == nil or not plr.Character do
    if plr.Team == nil then
        pcall(function() CommF:InvokeServer("SetTeam", "Marines") end)
    end
    task.wait(2)
end
if env.CKB_GEN ~= gen then return end

-- ===== Cài đặt =====
local SPEED = 250 -- tốc độ bay
local HOVER = 25 -- độ cao bay trên đầu boss
local MAX_SERVER_TIME = 900 -- ở 1 server tối đa bấy nhiêu giây rồi đổi (trừ lúc đang đánh boss)
local SCAN_WAIT = 1.5 -- đứng chờ rương hiện ra ở mỗi đảo (giây)

local SEAS = {
    [4442272183] = {name = "Darkbeard", key = "Fist of Darkness", altar = V(3779, 16, -3500)}, -- Sea 2
    [7449423635] = {name = "rip_indra True Form", key = "God's Chalice", altar = V(-5561, 314, -2663)}, -- Sea 3
}
local cfg = SEAS[game.PlaceId]

-- ===== Trạng thái (giữ lại khi đổi server) =====
local running = false
local hopping = false
local stats = env.CKB_STATS or {}
stats.chests = stats.chests or 0
stats.bosses = stats.bosses or 0
stats.hops = stats.hops or 0
local serverStart = tick()
local currentTween
local summonSince
local badChest = {} -- rương lỗi, bỏ qua tạm: [chest] = thời điểm hết hạn
local scanned = {} -- đảo đã quét ở server này

local visited, visitedList = {}, {}
local function markVisited(id)
    if id and id ~= "" and not visited[id] then
        visited[id] = true
        visitedList[#visitedList + 1] = id
        if #visitedList > 40 then visited[table.remove(visitedList, 1)] = nil end
    end
end
for _, id in ipairs(env.CKB_VISITED or {}) do markVisited(id) end
markVisited(game.JobId)

-- ===== Menu 1 nút =====
local function make(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function corner(o, r) make("UICorner", {CornerRadius = UDim.new(0, r)}, o) end

local guiParent = (gethui and gethui()) or plr:WaitForChild("PlayerGui")
local old = guiParent:FindFirstChild("CKBMenu")
if old then old:Destroy() end
local gui = make("ScreenGui", {Name = "CKBMenu", ResetOnSpawn = false}, guiParent)

local main = make("Frame", {
    Size = UDim2.new(0, 230, 0, 138), Position = UDim2.new(1, -240, 0, 30),
    BackgroundColor3 = Color3.fromRGB(25, 25, 35), BorderSizePixel = 0, Active = true,
}, gui)
corner(main, 10)

local title = make("TextLabel", {
    Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = Color3.fromRGB(40, 40, 60), BorderSizePixel = 0,
    Text = "  RƯƠNG + CHÌA + BOSS", TextXAlignment = Enum.TextXAlignment.Left,
    TextColor3 = Color3.fromRGB(255, 200, 90), Font = Enum.Font.GothamBlack, TextSize = 14, Active = true,
}, main)
corner(title, 10)
if not cfg then title.Text = "  MAP LẠ: " .. game.PlaceId end

local closeBtn = make("TextButton", {
    Size = UDim2.new(0, 26, 0, 26), Position = UDim2.new(1, -29, 0, 3),
    BackgroundColor3 = Color3.fromRGB(200, 60, 60), BorderSizePixel = 0,
    Text = "X", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 13,
}, main)
corner(closeBtn, 6)

local infoLabel = make("TextLabel", {
    Size = UDim2.new(1, -16, 0, 18), Position = UDim2.new(0, 8, 0, 38), BackgroundTransparency = 1,
    Text = "", TextColor3 = Color3.fromRGB(255, 220, 100), Font = Enum.Font.GothamBold, TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
}, main)

local statusLabel = make("TextLabel", {
    Size = UDim2.new(1, -16, 0, 32), Position = UDim2.new(0, 8, 0, 58), BackgroundTransparency = 1,
    Text = "", TextColor3 = Color3.fromRGB(170, 170, 190), Font = Enum.Font.GothamBold, TextSize = 12,
    TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
}, main)

local runBtn = make("TextButton", {
    Size = UDim2.new(1, -16, 0, 34), Position = UDim2.new(0, 8, 0, 96),
    BackgroundColor3 = Color3.fromRGB(170, 60, 60), BorderSizePixel = 0,
    Text = "TẮT", TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 15,
}, main)
corner(runBtn, 8)

local function say(t) statusLabel.Text = t end
local function refreshInfo()
    infoLabel.Text = ("Rương: %d | Boss: %d | Đổi server: %d"):format(stats.chests, stats.bosses, stats.hops)
end
refreshInfo()

-- Kéo menu bằng thanh tiêu đề
local conns = {}
local dragging, dragInput, dragStart, startPos
title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging, dragInput, dragStart, startPos = true, input, input.Position, main.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
table.insert(conns, UIS.InputChanged:Connect(function(input)
    if dragging and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local d = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end))

-- ===== Hàm phụ =====
local function getHRP()
    local c = plr.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function posOf(inst)
    if inst:IsA("BasePart") then return inst.Position end
    if inst:IsA("Model") then
        local ok, p = pcall(function() return inst:GetPivot().Position end)
        if ok then return p end
    end
    return nil
end

local function setFloat(on)
    local hrp = getHRP()
    if not hrp then return end
    local bv = hrp:FindFirstChild("CKBFloat")
    if on and not bv then
        bv = Instance.new("BodyVelocity")
        bv.Name = "CKBFloat"
        bv.MaxForce = V(1e9, 1e9, 1e9)
        bv.Velocity = V(0, 0, 0)
        bv.Parent = hrp
    elseif not on and bv then
        bv:Destroy()
    end
end

-- Nhân vật còn sống thì trả về hum, hrp; chết thì chờ hồi sinh. Chưa chọn team thì vào Marines.
local function alive()
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = getHRP()
    if not (hum and hrp) or hum.Health <= 0 then
        say("Đang chờ hồi sinh...")
        task.wait(1)
        return nil
    end
    if plr.Team == nil then
        say("Chọn team Marines...")
        pcall(function() CommF:InvokeServer("SetTeam", "Marines") end)
        task.wait(2)
        return nil
    end
    return hum, hrp
end

local function tweenTo(pos)
    local hrp = getHRP()
    if not hrp then return end
    local dist = (hrp.Position - pos).Magnitude
    if dist < 15 then hrp.CFrame = CFrame.new(pos) return end
    currentTween = TweenService:Create(hrp, TweenInfo.new(dist / SPEED, Enum.EasingStyle.Linear), {CFrame = CFrame.new(pos)})
    currentTween:Play()
    while running and hrp.Parent and currentTween.PlaybackState == Enum.PlaybackState.Playing do
        task.wait(0.1)
    end
    currentTween:Cancel()
end

local function hasTool(name)
    local char = plr.Character
    return plr.Backpack:FindFirstChild(name) ~= nil
        or (char ~= nil and char:FindFirstChild(name) ~= nil)
end

local function equipTool(name)
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    if char:FindFirstChild(name) then return true end
    local t = plr.Backpack:FindFirstChild(name)
    if t then
        hum:EquipTool(t)
        return true
    end
    return false
end

local function equipMelee()
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return false end
    local function isMelee(t)
        return t:IsA("Tool") and (t.ToolTip == "Melee" or t.Name == "Combat")
    end
    local cur = char:FindFirstChildOfClass("Tool")
    if cur and isMelee(cur) then return true end
    for _, t in ipairs(plr.Backpack:GetChildren()) do
        if isMelee(t) then
            hum:EquipTool(t)
            return true
        end
    end
    return false
end

-- Đánh thường (giả lập chạm giữa màn hình)
local function attack()
    local char = plr.Character
    local tool = char and char:FindFirstChildOfClass("Tool")
    if tool then pcall(function() tool:Activate() end) end
    local vp = workspace.CurrentCamera.ViewportSize
    local x, y = vp.X / 2, vp.Y / 2
    local ok = pcall(function()
        VIM:SendMouseButtonEvent(x, y, 0, true, game, 1)
        task.wait(0.05)
        VIM:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
    if not ok then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton1(Vector2.new(x, y))
        end)
    end
end

-- Đánh nhanh: báo thẳng cho server là đã đánh trúng boss
local function fastAttack(model)
    local mods = RS:FindFirstChild("Modules")
    local net = mods and mods:FindFirstChild("Net")
    local regAttack = net and net:FindFirstChild("RE/RegisterAttack")
    local regHit = net and net:FindFirstChild("RE/RegisterHit")
    local part = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
    if not (regAttack and regHit and part) then return false end
    pcall(function()
        regAttack:FireServer(0)
        regHit:FireServer(part, {{model, part}})
    end)
    return true
end

-- ===== Rương =====
-- Rương mới được gắn tag "_ChestTagged"; rương kiểu cũ tên Chest1/2/3 nằm trực tiếp trong workspace
local function nearestChest(hrp)
    local best, bestPos, bestDist
    local function consider(c)
        if badChest[c] and badChest[c] > tick() then return end
        local p = posOf(c)
        if not p then return end
        local d = (p - hrp.Position).Magnitude
        if not best or d < bestDist then best, bestPos, bestDist = c, p, d end
    end
    for _, c in ipairs(CollectionService:GetTagged("_ChestTagged")) do
        if c.Parent and c:FindFirstChild("TouchInterest") and not c:GetAttribute("IsDisabled") then
            consider(c)
        end
    end
    for _, c in ipairs(workspace:GetChildren()) do
        if c:IsA("BasePart") and c.Transparency < 1 and c.Name:match("^Chest%d$")
            and not c:GetAttribute("IsDisabled") then
            consider(c)
        end
    end
    return best, bestPos
end

local function collectChest(chest, pos)
    say("Nhặt " .. chest.Name .. "...")
    tweenTo(pos)
    if not running then return end
    local hrp = getHRP()
    if not (hrp and chest.Parent) then return end
    hrp.CFrame = CFrame.new(pos)
    if firetouchinterest then
        pcall(function()
            firetouchinterest(chest, hrp, 0)
            task.wait(0.05)
            firetouchinterest(chest, hrp, 1)
        end)
    end
    task.wait(0.3)
    if not chest.Parent or chest:GetAttribute("IsDisabled") then
        stats.chests = stats.chests + 1
        refreshInfo()
    else
        badChest[chest] = tick() + 10 -- nhặt không được thì bỏ qua một lúc
    end
end

-- Rương ở xa có thể chưa tải: bay qua từng đảo cho nó hiện ra. false = đã quét hết.
local function scanNext(hrp)
    local origin = workspace:FindFirstChild("_WorldOrigin")
    local locs = origin and origin:FindFirstChild("Locations")
    if not locs then return false end
    local best, bestPos, bestDist
    for _, c in ipairs(locs:GetChildren()) do
        if not scanned[c.Name] and not c.Name:match("^Island %d") then
            local p = posOf(c)
            if p then
                local d = (p - hrp.Position).Magnitude
                if not best or d < bestDist then best, bestPos, bestDist = c.Name, p, d end
            end
        end
    end
    if not best then return false end
    scanned[best] = true
    say("Quét đảo " .. best .. "...")
    tweenTo(bestPos + V(0, 30, 0))
    for _ = 1, math.max(1, math.floor(SCAN_WAIT / 0.25)) do
        local h = getHRP()
        if not running or not h or nearestChest(h) then break end
        task.wait(0.25)
    end
    return true
end

-- ===== Boss =====
local function findBoss()
    local folder = workspace:FindFirstChild("Enemies")
    if not (folder and cfg) then return nil end
    for _, m in ipairs(folder:GetChildren()) do
        if m.Name == cfg.name then
            local h = m:FindFirstChildOfClass("Humanoid")
            if h and h.Health > 0 and m:FindFirstChild("HumanoidRootPart") then return m end
        end
    end
    return nil
end

local function fightBoss(boss)
    summonSince = nil
    local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
    local bh = boss:FindFirstChildOfClass("Humanoid")
    local r = boss:FindFirstChild("HumanoidRootPart")
    if not (hum and bh and r) then return end
    say("Bay tới " .. cfg.name .. "...")
    tweenTo(r.Position + V(0, HOVER, 0))
    while running and boss.Parent and bh.Health > 0 and hum.Health > 0 do
        local br = boss:FindFirstChild("HumanoidRootPart")
        local hrp = getHRP()
        if not (br and hrp) then break end
        hrp.CFrame = CFrame.new(br.Position + V(0, HOVER, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
        local char = plr.Character
        if char and not char:FindFirstChild("HasBuso") then
            pcall(function() CommF:InvokeServer("Buso") end)
        end
        equipMelee()
        fastAttack(boss)
        attack()
        say(("Đánh %s (%d máu)"):format(cfg.name, math.floor(bh.Health)))
        task.wait(0.1)
    end
    if bh.Health <= 0 then
        stats.bosses = stats.bosses + 1
        refreshInfo()
        say("Đã hạ " .. cfg.name .. "!")
    end
end

-- Cầm chìa, đứng trên bàn thờ để triệu hồi boss
local serverHop
local function summon()
    summonSince = summonSince or tick()
    if tick() - summonSince > 60 then
        summonSince = nil
        serverHop("Triệu hồi không được")
        return
    end
    say("Triệu hồi " .. cfg.name .. "...")
    equipTool(cfg.key)
    tweenTo(cfg.altar)
    for _ = 1, 4 do
        if not running or findBoss() then return end
        local hrp = getHRP()
        if hrp then hrp.CFrame = CFrame.new(cfg.altar) end
        equipTool(cfg.key)
        task.wait(0.5)
    end
end

-- ===== Đổi server (tự chạy lại script ở server mới) =====
-- Chọn dấu ngoặc dài không đụng nội dung, để nhúng nguyên script vào chuỗi
local function longString(s)
    local n = 0
    while s:find("]" .. ("="):rep(n) .. "]", 1, true) do n = n + 1 end
    local eq = ("="):rep(n)
    return "[" .. eq .. "[" .. s .. "]" .. eq .. "]"
end

local queued = false -- chỉ xếp hàng 1 lần, tránh chạy trùng 2 bản
local function queueSelf()
    if queued then return end
    local queue = (syn and syn.queue_on_teleport) or queue_on_teleport or queueonteleport
        or (fluxus and fluxus.queue_on_teleport)
    local src = env.CKB_SRC
    if not (queue and src) then
        say("Executor thiếu queue_on_teleport: sau khi đổi server phải bấm chạy lại")
        task.wait(2)
        return
    end
    local ids = {}
    for _, id in ipairs(visitedList) do ids[#ids + 1] = ("%q"):format(id) end
    local code = "local E = (getgenv and getgenv()) or _G\n"
        .. "E.CKB_AUTORUN = " .. tostring(running) .. "\n"
        .. "E.CKB_VISITED = {" .. table.concat(ids, ",") .. "}\n"
        .. ("E.CKB_STATS = {chests = %d, bosses = %d, hops = %d}\n"):format(stats.chests, stats.bosses, stats.hops)
        .. "local S = " .. longString(src) .. "\n"
        .. "E.CKB_SRC = S\n"
        .. "loadstring(S)()"
    queued = pcall(queue, code)
end

-- Đổi server kiểu nào trong game (script tự đổi hay bấm tay) cũng nạp lại script
table.insert(conns, plr.OnTeleport:Connect(function(state)
    if state == Enum.TeleportState.Started then queueSelf() end
end))

local function pickServer()
    local ok, data = pcall(function()
        return HttpService:JSONDecode(game:HttpGet(
            "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"))
    end)
    if not ok or type(data) ~= "table" or type(data.data) ~= "table" then return nil end
    local pool = {}
    for _, s in ipairs(data.data) do
        if s.id ~= game.JobId and not visited[s.id] and s.playing < s.maxPlayers - 1 then
            pool[#pool + 1] = s.id
        end
    end
    if #pool == 0 then return nil end
    return pool[math.random(1, math.min(#pool, 15))]
end

serverHop = function(reason)
    if hopping then return end
    hopping = true
    stats.hops = stats.hops + 1
    refreshInfo()
    queueSelf()
    for attempt = 1, 20 do
        if not running then break end
        say(("%s - đổi server (lần %d)..."):format(reason, attempt))
        local id = pickServer()
        markVisited(id)
        pcall(function()
            if id then
                TeleportService:TeleportToPlaceInstance(game.PlaceId, id, plr)
            else
                TeleportService:Teleport(game.PlaceId, plr)
            end
        end)
        task.wait(10) -- còn ở đây sau 10 giây nghĩa là chưa đi được, thử server khác
    end
    hopping = false
end

-- ===== Một bước của vòng chạy =====
local function step()
    local hum, hrp = alive()
    if not hum then return end
    setFloat(true)
    -- Map không nhận ra (cfg = nil): vẫn nhặt rương, chỉ bỏ qua phần boss

    -- 1) Boss đang có -> đánh
    local boss = findBoss()
    if boss then
        fightBoss(boss)
        return
    end

    -- 2) Có chìa -> triệu hồi boss
    if cfg and hasTool(cfg.key) then
        summon()
        return
    end
    summonSince = nil

    -- 3) Ở server quá lâu -> đổi
    if tick() - serverStart > MAX_SERVER_TIME then
        serverHop("Ở server quá lâu")
        return
    end

    -- 4) Nhặt rương gần nhất
    local chest, pos = nearestChest(hrp)
    if chest then
        collectChest(chest, pos)
        return
    end

    -- 5) Chưa thấy rương: bay quét từng đảo
    if scanNext(hrp) then return end

    -- 6) Quét hết mà không còn rương -> đổi server
    serverHop("Hết rương")
end

task.spawn(function()
    while gui.Parent do
        if running and not hopping then
            local ok, err = pcall(step)
            if not ok then say("Lỗi: " .. tostring(err)) task.wait(1) end
        end
        task.wait(0.1)
    end
end)

-- Đi xuyên vật cản khi chạy
table.insert(conns, RunService.Stepped:Connect(function()
    local char = plr.Character
    if running and char then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = false end
        end
    end
end))

-- Chống bị kick vì AFK
table.insert(conns, plr.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end))

-- ===== Nút bật / tắt =====
local function setRunning(on)
    running = on
    runBtn.Text = on and "BẬT" or "TẮT"
    runBtn.BackgroundColor3 = on and Color3.fromRGB(40, 150, 80) or Color3.fromRGB(170, 60, 60)
    if on then
        say("Bắt đầu...")
    else
        if currentTween then currentTween:Cancel() end
        setFloat(false)
        say("Đã tắt")
    end
end

runBtn.MouseButton1Click:Connect(function() setRunning(not running) end)

local function cleanup()
    setRunning(false)
    for _, c in ipairs(conns) do c:Disconnect() end
    gui:Destroy()
    env.CKB_STOP = nil
end
env.CKB_STOP = cleanup
closeBtn.MouseButton1Click:Connect(cleanup)

say("Đang tắt")

-- Mới nạp hoặc vừa đổi server -> tự chạy
if env.CKB_AUTORUN then
    env.CKB_AUTORUN = nil
    task.spawn(function()
        say("Chờ game tải...")
        task.wait(4)
        if gui.Parent then setRunning(true) end
    end)
end
]=====]
local E = (getgenv and getgenv()) or _G
E.CKB_SRC = S
E.CKB_AUTORUN = true -- chạy file là tự BẬT
loadstring(S)()
