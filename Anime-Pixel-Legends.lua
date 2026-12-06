--[[ ============================================================
     [UPD3] Anime Pixel Legends — TH/EN AUTO HUB v3
     VERIFIED REMOTES
       Story:InvokeServer("start", flatIndex, diffId) | "next" | "leave"
       Setting:FireServer("storyAuto", true|"repeat"|false)
       TeamSave:FireServer("best" | "auto" | "save")
       Roll:InvokeServer(count 1/10/50, bannerId, freeFlag, featuredNowId, tierId)
     ============================================================ ]]
if getgenv().APLHub and getgenv().APLHub.Stop then pcall(getgenv().APLHub.Stop) end

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local TS      = game:GetService("TeleportService")
local VU      = game:GetService("VirtualUser")
local HJS     = game:GetService("HttpService")
local LP      = Players.LocalPlayer
local PG      = LP:WaitForChild("PlayerGui")
local Remotes = RS:WaitForChild("Remotes")

local Hub = { Running = true, Flags = {}, Conns = {}, Threads = {}, Log = {},
              InStage = false, StartedAt = 0, SummonAt = 0, SummonBusy = false }
getgenv().APLHub = Hub

-- ================= SHARED =================
local Defs, Story
pcall(function() Defs  = require(RS.Shared.Defs)  end)
pcall(function() Story = require(RS.Shared.Story) end)

local PERCH = (Story and Story.PerChapter) or 5
local NCH   = (Story and Story.Chapters and #Story.Chapters) or 13

local DIFFS = {}
do
  local src = Story and Story.Diffs
  if type(src) == "table" then
    for id, d in pairs(src) do
      if type(d) == "table" then DIFFS[#DIFFS + 1] = { id = tonumber(id) or 1, name = tostring(d.name or id) } end
    end
    table.sort(DIFFS, function(a, b) return a.id < b.id end)
  end
  if #DIFFS == 0 then
    DIFFS = { { id = 1, name = "NORMAL" }, { id = 2, name = "HARD" }, { id = 3, name = "NIGHTMARE" }, { id = 4, name = "ABYSS" } }
  end
end

local CH_LABEL, DIFF_LABEL = {}, {}
for i = 1, NCH do
  local nm = (Story and Story.Chapters and Story.Chapters[i] and Story.Chapters[i].name)
    and string.upper(tostring(Story.Chapters[i].name)) or ("CHAPTER " .. i)
  CH_LABEL[i] = i .. " · " .. nm
end
for i, d in ipairs(DIFFS) do DIFF_LABEL[i] = d.name .. "  (#" .. d.id .. ")" end

local BANNERS, BANNER_IDS = {}, {}
do
  local src = Defs and Defs.Banners
  if type(src) == "table" then
    for _, b in ipairs(src) do
      if b and b.id then
        BANNER_IDS[#BANNER_IDS + 1] = b.id
        BANNERS[#BANNERS + 1] = string.upper(tostring(b.name or b.id)) .. "  (" .. b.id .. ")"
      end
    end
  end
  if #BANNER_IDS == 0 then
    BANNER_IDS = { "goldenage", "cloverrivals", "tempest", "magus", "greattomb", "adolla" }
    for _, id in ipairs(BANNER_IDS) do BANNERS[#BANNERS + 1] = id end
  end
end

-- ================= FLAGS =================
local DEFAULTS = {
  Chapter = 1, Stage = 1, Diff = 1,
  StageDelay = 5, ModeDelay = 10,
  SummonAmt = 1, Banner = "goldenage", SummonDelay = 3,
  AutoRetry = true,
}
for k, v in pairs(DEFAULTS) do Hub.Flags[k] = v end

-- ================= LOG =================
local function toast(txt)
  txt = tostring(txt)
  table.insert(Hub.Log, os.date("%H:%M:%S") .. "  " .. txt)
  if #Hub.Log > 120 then table.remove(Hub.Log, 1) end
  print("[APL] " .. txt)
  if Hub.UI then pcall(function() Hub.UI:SetStatus(txt) end) end
end

-- ================= REMOTE HELPERS =================
local function rem(name) return Remotes:FindFirstChild(name) end

local function invoke(name, ...)
  local r = rem(name)
  if not r then return false, "no remote " .. name end
  local args = table.pack(...)
  local ok, res = pcall(function() return r:InvokeServer(table.unpack(args, 1, args.n)) end)
  if not ok then return false, tostring(res) end
  if type(res) == "table" then
    if res.ok ~= nil then return res.ok and true or false, res end
    return true, res
  end
  return true, res
end

local function fire(name, ...)
  local r = rem(name)
  if not r then return false, "no remote " .. name end
  local args = table.pack(...)
  local ok, err = pcall(function() r:FireServer(table.unpack(args, 1, args.n)) end)
  return ok, tostring(err)
end

-- ================= SAVE DATA =================
function Hub.Data()
  if Hub._data and (os.clock() - (Hub._dataAt or 0)) < 3 then return Hub._data end
  if type(getgc) ~= "function" then return Hub._data end
  for _, v in pairs(getgc(true)) do
    if type(v) == "table" and rawget(v, "gems") and rawget(v, "team") and rawget(v, "dupes") then
      Hub._data, Hub._dataAt = v, os.clock()
      return v
    end
  end
  return Hub._data
end

-- ================= HUD BUTTON AUTOMATION =================
local function hud()
  local rb = PG:FindFirstChild("RollBrawl")
  return rb and rb:FindFirstChild("HUD")
end

local function allButtons()
  local list, h = {}, hud()
  if h then
    for _, d in ipairs(h:GetDescendants()) do
      if d:IsA("TextButton") or d:IsA("ImageButton") then table.insert(list, d) end
    end
  end
  return list
end

local function fireBtn(btn)
  if not btn or not btn.Visible then return false end
  local done = false
  if type(getconnections) == "function" then
    pcall(function()
      for _, c in ipairs(getconnections(btn.MouseButton1Click)) do
        if c.Fire then c:Fire(); done = true end
      end
    end)
  end
  if not done and type(firesignal) == "function" then done = pcall(firesignal, btn.MouseButton1Click) end
  return done
end

function Hub.ClickKeys(keys)
  local hits = {}
  for _, b in ipairs(allButtons()) do
    local nm = string.lower(b.Name)
    local tx = b:IsA("TextButton") and string.lower(tostring(b.Text)) or ""
    for _, k in ipairs(keys) do
      local kk = string.lower(k)
      if string.find(nm, kk, 1, true) or (tx ~= "" and string.find(tx, kk, 1, true)) then
        if fireBtn(b) then table.insert(hits, b.Name) end
        break
      end
    end
  end
  return hits
end

-- ================= STAGE SYSTEM =================
function Hub.Flat(ch, st)
  ch = math.clamp(tonumber(ch) or 1, 1, NCH)
  st = math.clamp(tonumber(st) or 1, 1, PERCH)
  return (ch - 1) * PERCH + st
end

function Hub.StartStage(ch, st, diff)
  ch   = tonumber(ch) or tonumber(Hub.Flags.Chapter) or 1
  st   = tonumber(st) or tonumber(Hub.Flags.Stage) or 1
  diff = tonumber(diff) or tonumber(Hub.Flags.Diff) or 1
  local flat = Hub.Flat(ch, st)
  local ok, res = invoke("Story", "start", flat, diff)
  Hub.StartedAt = os.clock()
  Hub.InStage = ok == true
  toast(ok and string.format("START %d-%d diff %d (flat %d)", ch, st, diff, flat)
           or ("START FAIL: " .. tostring(type(res) == "table" and res.msg or res)))
  return ok, flat
end

function Hub.NextStage() return invoke("Story", "next") end
function Hub.LeaveStage()
  Hub.InStage = false
  local ok = invoke("Story", "leave")
  toast("LEAVE " .. (ok and "ok" or "fail"))
  return ok
end

function Hub.SyncAuto()
  local f = Hub.Flags
  local v = false
  if f.AllStages then v = true
  elseif f.AutoNext then v = true
  elseif f.AutoWaves then v = "repeat" end
  fire("Setting", "storyAuto", v)
  return v
end

function Hub.BestStage(diff)
  local d = Hub.Data()
  if not d or not Story or type(Story.Prog) ~= "function" then return 1, 1, 0 end
  diff = tonumber(diff) or tonumber(Hub.Flags.Diff) or 1
  local ok, prog = pcall(Story.Prog, d, diff)
  if not ok or type(prog) ~= "table" then return 1, 1, 0 end
  local best = 0
  for k, v in pairs(prog) do
    if type(k) == "number" and type(v) == "number" and v > 0 and k > best then best = k end
  end
  if best <= 0 then return 1, 1, 0 end
  local flat = math.min(best + 1, NCH * PERCH)
  return math.floor((flat - 1) / PERCH) + 1, (flat - 1) % PERCH + 1, best
end

-- ================= SUMmon (FIXED) =================
-- Roll:InvokeServer(count, bannerId, freeFlag, featuredNowId, tierId) -> { ok, results, msg }
function Hub.Roll(count, banner, freeFlag)
  count  = tonumber(count) or 1
  if count ~= 10 and count ~= 50 then count = 1 end
  banner = banner or Hub.Flags.Banner or "goldenage"
  local r = rem("Roll")
  if not r then return false, "no Roll remote" end

  Hub.SummonBusy = true
  local res, ok = nil, false
  for attempt = 1, 3 do
    local okc, out = pcall(function() return r:InvokeServer(count, banner, freeFlag, nil, nil) end)
    if not okc then
      Hub.SummonBusy = false
      return false, "invoke error: " .. tostring(out)
    end
    res = out
    if type(res) == "table" and res.ok then ok = true break end
    local msg = type(res) == "table" and string.lower(tostring(res.msg or "")) or ""
    if string.find(msg, "too fast", 1, true) or string.find(msg, "wait", 1, true) then
      task.wait(1 + attempt * 0.8)
    else
      break
    end
  end
  Hub.SummonAt = os.clock()
  Hub.SummonBusy = false

  if ok and type(res) == "table" then
    local n = type(res.results) == "table" and #res.results or count
    toast(string.format("SUMMON x%d %s -> %d card(s)", count, banner, n))
    return true, n
  end

  -- fallback: กดปุ่มในหน้า Roll ของเกม
  local keys = count >= 50 and { "pull50" } or (count >= 10 and { "pull10" } or { "pull1" })
  local hits = Hub.ClickKeys(keys)
  local msg = type(res) == "table" and tostring(res.msg) or tostring(res)
  toast("SUMMON FAIL (" .. msg .. ") ui:" .. (#hits > 0 and table.concat(hits, ",") or "none"))
  return false, msg
end

function Hub.SummonFree()
  local r = rem("Roll")
  if not r then return false end
  local okc, out = pcall(function() return r:InvokeServer(1, Hub.Flags.Banner, "free", nil, nil) end)
  local ok = okc and type(out) == "table" and out.ok
  toast("FREE PULL " .. (ok and "ok" or tostring(out and out.msg)))
  return ok
end

-- ================= OTHER MODES =================
local MODE_KEYS = {
  Dungeon   = { "dungeonsolo", "dungeon", "solo" },
  Infinite  = { "infinite", "endless" },
  Raid      = { "raid" },
  Rush      = { "bossrush", "rush" },
  Elem      = { "elemrush", "elemental" },
  WorldBoss = { "worldboss", "world" },
  Dummy     = { "dummy", "dps" },
}
function Hub.RunMode(key)
  local keys = MODE_KEYS[key]
  if not keys then return false, "unknown mode" end
  local hits = Hub.ClickKeys(keys)
  if #hits > 0 then return true, table.concat(hits, ",") end
  return false, "no button"
end

-- ================= HEROES / REWARDS =================
function Hub.EquipBest()
  fire("TeamSave", "best"); task.wait(0.2)
  fire("TeamSave", "auto"); task.wait(0.2)
  fire("TeamSave", "save")
  toast("EQUIP BEST (TeamSave best/auto/save)")
  return true
end

function Hub.UpgradeHeroes()
  local hits = Hub.ClickKeys({ "upgradeall", "maxall", "upgrade", "levelup" })
  toast("UPGRADE ui:" .. (#hits > 0 and table.concat(hits, ",") or "none"))
  return #hits > 0
end

local CLAIM_KEYS = {
  all = { "claimall", "collectall", "claim" },
  daily = { "dailyclaim", "claimdaily", "daily", "login" },
  missions = { "missionclaim", "claimmission", "mission" },
  event = { "eventclaim", "claimevent", "event" },
}
function Hub.ClaimKind(kind)
  local hits = Hub.ClickKeys(CLAIM_KEYS[kind] or { kind })
  return hits
end
function Hub.ClaimAll()
  local total = 0
  for kind in pairs(CLAIM_KEYS) do total = total + #Hub.ClaimKind(kind) end
  if total > 0 then toast("CLAIM -> " .. total .. " button(s)") end
  return total
end

-- ================= WORKERS =================
-- STAGE
table.insert(Hub.Threads, task.spawn(function()
  while Hub.Running do
    local f = Hub.Flags
    if f.AutoStage then
      local gap = math.max(1, tonumber(f.StageDelay) or 5)
      Hub.SyncAuto()
      if not Hub.InStage then
        Hub.StartStage(f.Chapter, f.Stage, f.Diff)
      elseif (os.clock() - Hub.StartedAt) > (gap * 4) then
        if f.AutoRetry then Hub.InStage = false end
      end
      task.wait(gap)
    else
      task.wait(0.5)
    end
  end
end))

-- MODES
table.insert(Hub.Threads, task.spawn(function()
  while Hub.Running do
    if Hub.Flags.AutoMode and Hub.ActiveMode then
      local ok, info = Hub.RunMode(Hub.ActiveMode)
      if not ok then toast("MODE " .. Hub.ActiveMode .. " -> " .. tostring(info)) end
      task.wait(math.max(1, tonumber(Hub.Flags.ModeDelay) or 10))
    else
      task.wait(0.5)
    end
  end
end))

-- AUTO SUMMON
table.insert(Hub.Threads, task.spawn(function()
  while Hub.Running do
    if Hub.Flags.AutoSummon and not Hub.SummonBusy then
      local amt = tonumber(Hub.Flags.SummonAmt) or 1
      local wait = math.max(1.5, tonumber(Hub.Flags.SummonDelay) or 3)
      if amt >= 50 then wait = math.max(wait, 3) end
      if (os.clock() - Hub.SummonAt) >= wait then
        Hub.Roll(amt, Hub.Flags.Banner)
        task.wait(0.3)
      end
    end
    task.wait(0.25)
  end
end))

-- REWARDS
table.insert(Hub.Threads, task.spawn(function()
  while Hub.Running do
    local f = Hub.Flags
    if f.ClaimAll then Hub.ClaimAll() end
    if f.ClaimDaily then Hub.ClaimKind("daily") end
    if f.ClaimMissions then Hub.ClaimKind("missions") end
    if f.ClaimEvent then Hub.ClaimKind("event") end
    task.wait(30)
  end
end))

-- HEROES
table.insert(Hub.Threads, task.spawn(function()
  while Hub.Running do
    if Hub.Flags.EquipBest then Hub.EquipBest() end
    if Hub.Flags.UpgradeHeroes then Hub.UpgradeHeroes() end
    task.wait(15)
  end
end))

-- Anti-AFK
table.insert(Hub.Conns, LP.Idled:Connect(function()
  pcall(function() VU:CaptureController(); VU:ClickButton2(Vector2.new()) end)
end))

-- ================= CONFIG =================
local CFG_FILE = "APLHub_v3.json"
function Hub.SaveCfg()
  if type(writefile) ~= "function" then return false end
  local out = {}
  for k, v in pairs(Hub.Flags) do
    if type(v) ~= "table" and type(v) ~= "function" then out[k] = v end
  end
  local ok = pcall(writefile, CFG_FILE, HJS:JSONEncode(out))
  toast(ok and "CONFIG SAVED" or "CONFIG SAVE FAIL")
  return ok
end
function Hub.LoadCfg()
  if type(readfile) ~= "function" or type(isfile) ~= "function" or not isfile(CFG_FILE) then return false end
  local ok, raw = pcall(readfile, CFG_FILE)
  if not ok or raw == "" then return false end
  local ok2, tbl = pcall(function() return HJS:JSONDecode(raw) end)
  if ok2 and type(tbl) == "table" then
    for k, v in pairs(tbl) do Hub.Flags[k] = v end
    toast("CONFIG LOADED")
    return true
  end
  return false
end
function Hub.Rejoin()
  toast("REJOINING...")
  pcall(function()
    if type(queue_on_teleport) == "function" and type(readfile) == "function" and isfile("APL_loader.lua") then
      queue_on_teleport(readfile("APL_loader.lua"))
    end
  end)
  pcall(function() TS:Teleport(game.PlaceId, LP) end)
end

-- ================= UI =================
local UI = loadstring(game:HttpGet("https://ai.zeinstore.xyz/prism.luau"))()
Hub.UI = UI
UI:SetTitle("2K | Anime Pixel Legends TH/EN  v3")

-- ---------- STAGE ----------
local S1 = UI:Tab("STAGE"):Section("AUTO STORY / เรื่องราว")
S1:Dropdown({ Name = "Chapter / บท", Options = CH_LABEL, Default = CH_LABEL[1],
  Callback = function(v) Hub.Flags.Chapter = tonumber(string.match(v or "", "^%d+")) or 1 end })
S1:Dropdown({ Name = "Stage / ด่าน", Options = { "1", "2", "3", "4", "5" }, Default = "1",
  Callback = function(v) Hub.Flags.Stage = tonumber(v) or 1 end })
S1:Dropdown({ Name = "Difficulty / ความยาก", Options = DIFF_LABEL, Default = DIFF_LABEL[1],
  Callback = function(v) Hub.Flags.Diff = tonumber(string.match(v or "", "#(%d+)")) or 1 end })
S1:Toggle({ Name = "Auto Play All Waves / เล่นทุกเวฟ", Default = false,
  Callback = function(v) Hub.Flags.AutoWaves = v; Hub.SyncAuto() end })
S1:Toggle({ Name = "Auto Next Stage / ไปด่านถัดไป", Default = false,
  Callback = function(v) Hub.Flags.AutoNext = v; Hub.SyncAuto() end })
S1:Toggle({ Name = "Auto Play All Stages / ไต่ทุกด่าน", Default = false,
  Callback = function(v) Hub.Flags.AllStages = v; Hub.SyncAuto() end })
S1:Toggle({ Name = "Auto Play Stage / เล่นด่านอัตโนมัติ", Default = false,
  Callback = function(v)
    Hub.Flags.AutoStage = v; Hub.InStage = false
    if v then Hub.SyncAuto() else fire("Setting", "storyAuto", false) end
    toast("AUTO STAGE " .. (v and "ON" or "OFF"))
  end })
S1:Toggle({ Name = "Auto Farm Best Stage / ฟาร์มด่านดีสุด", Default = false,
  Callback = function(v)
    Hub.Flags.FarmBest = v
    if v then
      local ch, st, best = Hub.BestStage(Hub.Flags.Diff)
      Hub.Flags.Chapter, Hub.Flags.Stage = ch, st
      Hub.Flags.AutoStage = true; Hub.InStage = false
      fire("Setting", "storyAuto", "repeat")
      toast(string.format("BEST -> %d-%d (cleared flat %d)", ch, st, best))
      Hub.StartStage(ch, st, Hub.Flags.Diff)
    else
      fire("Setting", "storyAuto", false)
    end
  end })
S1:Slider({ Name = "Stage Delay (s) / หน่วงรอบ", Min = 1, Max = 20, Step = 1, Default = 5,
  Callback = function(v) Hub.Flags.StageDelay = v end })
S1:Toggle({ Name = "Auto Retry Battle / ลองใหม่", Default = true,
  Callback = function(v) Hub.Flags.AutoRetry = v end })
S1:Button({ Name = "Start Selected Stage / เริ่มด่าน", Callback = function()
  Hub.InStage = false; Hub.StartStage(Hub.Flags.Chapter, Hub.Flags.Stage, Hub.Flags.Diff)
end })
S1:Button({ Name = "Leave Stage / ออกจากด่าน", Callback = function() Hub.LeaveStage() end })
S1:Button({ Name = "Show Best Stage / ดูด่านดีสุด", Callback = function()
  local ch, st, best = Hub.BestStage(Hub.Flags.Diff)
  toast(string.format("Best = %d-%d (flat %d)", ch, st, best))
end })
S1:Button({ Name = "Auto Farm Boss (Stage 5) / ฟาร์มบอส", Callback = function()
  Hub.Flags.Stage = 5; Hub.Flags.AutoStage = true; Hub.InStage = false
  fire("Setting", "storyAuto", "repeat")
  Hub.StartStage(Hub.Flags.Chapter, 5, Hub.Flags.Diff)
end })

-- ---------- MODES ----------
local S2 = UI:Tab("MODES"):Section("OTHER MODES / โหมดอื่น")
local function modeToggle(label, key)
  S2:Toggle({ Name = label, Default = false, Callback = function(v)
    if v then Hub.ActiveMode, Hub.Flags.AutoMode = key, true
    else
      if Hub.ActiveMode == key then Hub.ActiveMode = nil end
      if not Hub.ActiveMode then Hub.Flags.AutoMode = false end
    end
  end })
end
modeToggle("Auto Dungeon Solo / ดันเจี้ยนเดี่ยว", "Dungeon")
modeToggle("Auto Infinite / อินฟินิตี้", "Infinite")
modeToggle("Auto Raids / เรด", "Raid")
modeToggle("Auto Boss Rush / บอสรัช", "Rush")
modeToggle("Auto Elemental Rush / เอเลเมนทรัช", "Elem")
modeToggle("Auto World Boss / เวิลด์บอส", "WorldBoss")
modeToggle("Auto DPS Dummy / หุ่นทดสอบ", "Dummy")
S2:Slider({ Name = "Mode Delay (s) / หน่วงโหมด", Min = 1, Max = 30, Step = 1, Default = 10,
  Callback = function(v) Hub.Flags.ModeDelay = v end })

-- ---------- HEROES ----------
local S3 = UI:Tab("HEROES"):Section("HERO MANAGEMENT / ฮีโร่")
S3:Toggle({ Name = "Auto Equip Best Team / ใส่ทีมดีสุด", Default = false,
  Callback = function(v) Hub.Flags.EquipBest = v end })
S3:Toggle({ Name = "Auto Upgrade Heroes / อัปเกรดฮีโร่", Default = false,
  Callback = function(v) Hub.Flags.UpgradeHeroes = v end })
S3:Button({ Name = "Equip Best Now / ใส่ทีมเลย", Callback = function() Hub.EquipBest() end })
S3:Button({ Name = "Upgrade Now / อัปเกรดเลย", Callback = function() Hub.UpgradeHeroes() end })

-- ---------- SUMMON ----------
local S4 = UI:Tab("SUMMON"):Section("SUMMON SYSTEM / สุ่มฮีโร่")
S4:Dropdown({ Name = "Summon Amount / จำนวน", Options = { "1", "10", "50" }, Default = "1",
  Callback = function(v) Hub.Flags.SummonAmt = tonumber(v) or 1 end })
S4:Dropdown({ Name = "Banner", Options = BANNERS, Default = BANNERS[1],
  Callback = function(v)
    for _, id in ipairs(BANNER_IDS) do
      if string.find(string.lower(v or ""), "(" .. id .. ")", 1, true) or v == id then
        Hub.Flags.Banner = id; return
      end
    end
    Hub.Flags.Banner = BANNER_IDS[1]
  end })
S4:Slider({ Name = "Summon Delay (s) / หน่วงสุ่ม", Min = 2, Max = 20, Step = 1, Default = 3,
  Callback = function(v) Hub.Flags.SummonDelay = v end })
S4:Toggle({ Name = "Auto Summon / สุ่มอัตโนมัติ", Default = false,
  Callback = function(v) Hub.Flags.AutoSummon = v; toast("AUTO SUMMON " .. (v and "ON" or "OFF")) end })
S4:Button({ Name = "Summon x1 / สุ่ม 1", Callback = function() Hub.Roll(1, Hub.Flags.Banner) end
