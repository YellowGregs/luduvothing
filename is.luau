-- credits: nish, mmsvon, and ShClark for helpingg and creating this super ass script that was super horribly coded
-- this shit is still wip since im way to busy doing other shit 

local path, scripts = ...
if type(path) ~= "string" or #path == 0 then error("[ruff] saveinstance: no path given ") end 
local floor = math.floor
local bit32 = bit32
local bor, bxor, lshift, rshift = bit32.bor, bit32.bxor, bit32.lshift, bit32.rshift
local byte = string.byte
local pack = string.pack
local function mul64(alo, ahi, blo, bhi)
  local a0, a1 = alo % 65536, floor(alo / 65536)
  local b0, b1 = blo % 65536, floor(blo / 65536)
  local a2, a3 = ahi % 65536, floor(ahi / 65536)
  local b2, b3 = bhi % 65536, floor(bhi / 65536)
  local c0 = a0 * b0
  local c1 = a0 * b1 + a1 * b0
  local c2 = a0 * b2 + a1 * b1 + a2 * b0
  local c3 = a0 * b3 + a1 * b2 + a2 * b1 + a3 * b0
  local r0 = c0 % 65536
  local t1 = c1 + floor(c0 / 65536)
  local r1 = t1 % 65536
  local t2 = c2 + floor(t1 / 65536)
  local r2 = t2 % 65536
  local t3 = c3 + floor(t2 / 65536)
  local r3 = t3 % 65536
  return r0 + r1 * 65536, r2 + r3 * 65536
end

local function add64(alo, ahi, blo, bhi)
  local lo = alo + blo
  local carry = 0
  if lo >= 4294967296 then 
    lo = lo - 4294967296; 
    carry = 1 
  end
  local hi = ahi + bhi + carry
  if hi >= 4294967296 then 
    hi = hi - 4294967296
  end
  return lo, hi
end

local function neg64(lo, hi)
  local nlo = bxor(lo, 0xFFFFFFFF) + 1
  if nlo >= 4294967296 then 
    nlo = nlo - 4294967296; 
    hi = hi + 1 
  end
  return nlo, bxor(hi, 0xFFFFFFFF) % 4294967296
end

local function rotl64(lo, hi, r)
  if r == 32 then 
    return hi, lo 
  end
  if r > 32 then 
    lo, hi = hi, lo; r = r - 32 
  end
  return bor(lshift(lo, r), rshift(hi, 32 - r)), bor(lshift(hi, r), rshift(lo, 32 - r))
end

local function shr64(lo, hi, n)
  if n >= 32 then 
    return rshift(hi, n - 32), 0 
  end
  return bor(rshift(lo, n), lshift(hi, 32 - n)), rshift(hi, n)
end

local P1 = { 0x85EBCA87, 0x9E3779B1 }
local P2 = { 0x27D4EB4F, 0xC2B2AE3D }
local P3 = { 0x9E3779F9, 0x165667B1 }
local P4 = { 0xC2B2AE63, 0x85EBCA77 }
local P5 = { 0x165667C5, 0x27D4EB2F }

local function xround(alo, ahi, ilo, ihi)
  local lo, hi = mul64(ilo, ihi, P2[1], P2[2])
  lo, hi = add64(alo, ahi, lo, hi)
  lo, hi = rotl64(lo, hi, 31)
  return mul64(lo, hi, P1[1], P1[2])
end

local function xmerge(alo, ahi, vlo, vhi)
  local lo, hi = xround(0, 0, vlo, vhi)
  alo, ahi = bxor(alo, lo), bxor(ahi, hi)
  lo, hi = mul64(alo, ahi, P1[1], P1[2])
  return add64(lo, hi, P4[1], P4[2])
end

local function read32(s, i)
  local a, b, c, d = byte(s, i, i + 3)
  return a + b * 256 + c * 65536 + d * 16777216
end

local function read64(s, i)
  local a, b, c, d, e, f, g, h = byte(s, i, i + 7)
  return a + b * 256 + c * 65536 + d * 16777216, e + f * 256 + g * 65536 + h * 16777216
end

local function xxh64(s)
  local len = #s
  local pos = 1
  local hlo, hhi
  if len >= 32 then
    local v1lo, v1hi = add64(P1[1], P1[2], P2[1], P2[2])
    local v2lo, v2hi = P2[1], P2[2]
    local v3lo, v3hi = 0, 0
    local v4lo, v4hi = neg64(P1[1], P1[2])
    local limit = len - 31
    while pos <= limit do
      local ilo, ihi = read64(s, pos); v1lo, v1hi = xround(v1lo, v1hi, ilo, ihi)
      ilo, ihi = read64(s, pos + 8); v2lo, v2hi = xround(v2lo, v2hi, ilo, ihi)
      ilo, ihi = read64(s, pos + 16); v3lo, v3hi = xround(v3lo, v3hi, ilo, ihi)
      ilo, ihi = read64(s, pos + 24); v4lo, v4hi = xround(v4lo, v4hi, ilo, ihi)
      pos = pos + 32
    end
    local r1lo, r1hi = rotl64(v1lo, v1hi, 1)
    local r2lo, r2hi = rotl64(v2lo, v2hi, 7)
    local r3lo, r3hi = rotl64(v3lo, v3hi, 12)
    local r4lo, r4hi = rotl64(v4lo, v4hi, 18)
    local s1lo, s1hi = add64(r1lo, r1hi, r2lo, r2hi)
    local s2lo, s2hi = add64(r3lo, r3hi, r4lo, r4hi)
    hlo, hhi = add64(s1lo, s1hi, s2lo, s2hi)
    hlo, hhi = xmerge(hlo, hhi, v1lo, v1hi)
    hlo, hhi = xmerge(hlo, hhi, v2lo, v2hi)
    hlo, hhi = xmerge(hlo, hhi, v3lo, v3hi)
    hlo, hhi = xmerge(hlo, hhi, v4lo, v4hi)
  else
    hlo, hhi = P5[1], P5[2]
  end
  hlo, hhi = add64(hlo, hhi, len % 4294967296, floor(len / 4294967296))
  while pos + 7 <= len do
    local klo, khi = read64(s, pos)
    klo, khi = xround(0, 0, klo, khi)
    hlo, hhi = bxor(hlo, klo), bxor(hhi, khi)
    hlo, hhi = rotl64(hlo, hhi, 27)
    hlo, hhi = mul64(hlo, hhi, P1[1], P1[2])
    hlo, hhi = add64(hlo, hhi, P4[1], P4[2])
    pos = pos + 8
  end
  if pos + 3 <= len then
    local k = read32(s, pos)
    local klo, khi = mul64(k, 0, P1[1], P1[2])
    hlo, hhi = bxor(hlo, klo), bxor(hhi, khi)
    hlo, hhi = rotl64(hlo, hhi, 23)
    hlo, hhi = mul64(hlo, hhi, P2[1], P2[2])
    hlo, hhi = add64(hlo, hhi, P3[1], P3[2])
    pos = pos + 4
  end
  while pos <= len do
    local k = byte(s, pos)
    local klo, khi = mul64(k, 0, P5[1], P5[2])
    hlo, hhi = bxor(hlo, klo), bxor(hhi, khi)
    hlo, hhi = rotl64(hlo, hhi, 11)
    hlo, hhi = mul64(hlo, hhi, P1[1], P1[2])
    pos = pos + 1
  end
  local slo, shi = shr64(hlo, hhi, 33)
  hlo, hhi = bxor(hlo, slo), bxor(hhi, shi)
  hlo, hhi = mul64(hlo, hhi, P2[1], P2[2])
  slo, shi = shr64(hlo, hhi, 29)
  hlo, hhi = bxor(hlo, slo), bxor(hhi, shi)
  hlo, hhi = mul64(hlo, hhi, P3[1], P3[2])
  slo, shi = shr64(hlo, hhi, 32)
  hlo, hhi = bxor(hlo, slo), bxor(hhi, shi)
  return pack("<I4I4", hlo, hhi)
end

local function u8(n) 
  return string.char(n % 256) 
end
local function u16(n) 
  return pack("<I2", n) 
end
local function u32(n) 
  return pack("<I4", n % 4294967296) 
end
local function f32(x) 
  return pack("<f", x) 
end
local function u64(n) 
  return u32(n % 4294967296) .. u32(floor(n / 4294967296)) 
end
local function u64hl(lo, hi) 
  return u32(lo) .. u32(hi) 
end

local FIXED = {
  [32] = u64hl(0x2867eb9e, 0x6c2df1a2),
  [27] = u64hl(0xea3b347d, 0xe589b7b8),
  [29] = u64hl(0x0761f8f2, 0x0c27fc2b),
  [1] = u64hl(0xf6607c31, 0x0ce556f9),
  [13] = u64hl(0x3b5b3d3b, 0xc1f15c50),
  [19] = u64hl(0x7176bef1, 0x232a4cac),
  [20] = u64hl(0xd982fb4e, 0x4ea86907),
  [9] = u64hl(0x9c98c145, 0xcb4fe791),
  [24] = u64hl(0x680e461d, 0x2714f8c7),
  [25] = u64hl(0x84c73ba1, 0x0d07ddee),
  [3] = u64hl(0x3d2897d6, 0x3a15ed67),
  [5] = u64hl(0x223e0893, 0x2a8761b3),
  [10] = u64hl(0x5a259aa1, 0x7400e1be),
}

local function chunk(kind, flags, body)
  return u16(kind) .. u16(flags) .. u32(#body) .. (FIXED[kind] or xxh64(body)) .. body
end

local TYPES_BODY = base64decode("__CK_TYPES_B64__")
local MATERIALS_BODY = u32(1) .. u32(2) .. u8(0) .. u8(0) .. u8(0) .. u8(7)
local okDesc, all = pcall(function() return World.Descendants() end)
if not okDesc or type(all) ~= "table" then 
  error("saveinstance: the world is not readable") -- really vague haha 
end

local function rootOf(e)
  local p = e
  for _ = 1, 2000 do
    local par = p.Parent
    if par == nil or par == World then 
      return p 
    end
    p = par
  end
  return p
end

local function compsOf(e)
  local set = {}
  local ok, cs = pcall(function() return e:GetComponents() end)
  if ok and type(cs) == "table" then
    for i = 1, #cs do
      local name = Component.NameOf(cs[i])
      if type(name) == "string" and #name > 0 then set[name] = true end
    end
  end
  return set
end

local runtimeComps = { PrefabInstance = true, User = true, Transient = true, PlayerListStats = true, Avatar = true, ChatBadge = true }
local function runtimeRoot(root)
  local ok, set = pcall(compsOf, root)
  if not ok or type(set) ~= "table" then 
    return false 
  end
  local count = 0
  for cname in pairs(set) do
    count = count + 1
    if runtimeComps[cname] then 
      return true 
    end
  end
  if count <= 1 then
    local okc, children = pcall(function() return root:Children() end)
    if okc and type(children) == "table" and #children == 0 then 
      return true 
    end
  end
  return false
end

local skipCache = {}
local ents, idOf = {}, {}
for i = 1, #all do
  local e = all[i]
  local ok, root = pcall(rootOf, e)
  if ok and root and root ~= World then
    local skip = skipCache[root]
    if skip == nil then
      local okr, value = pcall(runtimeRoot, root)
      skip = okr and value or false
      skipCache[root] = skip
    end
    if not skip then
      ents[#ents + 1] = e
      idOf[e] = #ents
    end
  end
end
all = nil
skipCache = nil

local function getVec(fn)
  local ok, v = pcall(fn)
  if ok and v then
    local okx, x = pcall(function() return v.X end)
    local oky, y = pcall(function() return v.Y end)
    local okz, z = pcall(function() return v.Z end)
    if okx and oky and okz and type(x) == "number" and type(y) == "number" and type(z) == "number" then 
      return x, y, z 
    end
  end
  return 0, 0, 0
end

local function getQuat(fn)
  local ok, rot = pcall(fn)
  if ok and rot then
    local o1, r = pcall(function() return rot.Right end)
    local o2, u = pcall(function() return rot.Up end)
    local o3, f = pcall(function() return rot.Forward end)
    if o1 and o2 and o3 and r and u and f then
      local ok, x, y, z, w = pcall(function()
        local r00, r10, r20 = r.X, r.Y, r.Z
        local r01, r11, r21 = u.X, u.Y, u.Z
        local r02, r12, r22 = -f.X, -f.Y, -f.Z
        local tr = r00 + r11 + r22
        if tr > 0 then
          local s = math.sqrt(tr + 1) * 2
          return (r21 - r12) / s, (r02 - r20) / s, (r10 - r01) / s, 0.25 * s
        elseif r00 > r11 and r00 > r22 then
          local s = math.sqrt(1 + r00 - r11 - r22) * 2
          return 0.25 * s, (r01 + r10) / s, (r02 + r20) / s, (r21 - r12) / s
        elseif r11 > r22 then
          local s = math.sqrt(1 + r11 - r00 - r22) * 2
          return (r01 + r10) / s, 0.25 * s, (r12 + r21) / s, (r02 - r20) / s
        else
          local s = math.sqrt(1 + r22 - r00 - r11) * 2
          return (r02 + r20) / s, (r12 + r21) / s, 0.25 * s, (r10 - r01) / s
        end
      end)
      if ok and type(x) == "number" then 
        return x, y, z, w 
      end
    end
  end
  return 0, 0, 0, 1
end

local function getNum(fn, fallback)
  local ok, v = pcall(fn)
  if ok and type(v) == "number" then 
    return v 
  end
  return fallback
end

local function getBool(fn)
  local ok, v = pcall(fn)
  if ok then 
    return v == true 
  end
  return false
end

local names, nameIdOf = {}, {}
local function nameId(s)
  if type(s) ~= "string" or #s == 0 then 
    s = "Entity" 
  end
  local id = nameIdOf[s]
  if not id then
    id = #names + 1
    names[id] = s
    nameIdOf[s] = id
  end
  return id
end

local SHAPE = { Box = 0, Sphere = 1, Cylinder = 2, Cone = 3, Wedge = 4 }
local function parseU64(text)
  local hi, lo = 0, 0
  for i = 1, #text do
    local digit = byte(text, i) - 48
    if digit >= 0 and digit <= 9 then
      local nlo = lo * 10 + digit
      local carry = floor(nlo / 4294967296)
      nlo = nlo - carry * 4294967296
      hi = (hi * 10 + carry) % 4294967296
      lo = nlo
    end
  end
  return lo, hi
end

local MATERIAL_ASSET = {}
local okMaterials, materialList = pcall(function() return Materials.GetMaterials() end)
if okMaterials and type(materialList) == "table" then
  for i = 1, #materialList do
    local entry = materialList[i]
    if type(entry) == "table" and type(entry.Name) == "string" and type(entry.Id) == "string" then
      local lo, hi = parseU64(entry.Id)
      MATERIAL_ASSET[entry.Name] = { lo, hi }
    end
  end
end
materialList = nil
local function materialAsset(name)
  local asset = MATERIAL_ASSET[name]
  if asset then 
    return asset[1], asset[2] 
  end
  return 0x00000002, 0x07000000
end

local STOCK_MATERIALS = {
  Missing = true, 
  SmoothPlastic = true, 
  Plastic = true, 
  Brick = true, 
  Wood = true, 
  Grass = true, 
  Ice = true,
  Sand = true, 
  Metal = true, 
  Aluminum = true, 
  Rust = true, 
  Neon = true,
  WoodPlanks = true, 
  Marble = true,
  Slate = true, 
  Concrete = true, 
  Granite = true, 
  Pebble = true, 
  Cobblestone = true, 
  DiamondPlate = true,
  Fabric = true, 
  Water = true,
}

local materialScript, shaderPayload = "", ""
local okMaterialGen = pcall(function()
local customMaterials = {}
do
  local okList, list = pcall(function() return Materials.GetMaterials() end)
  if okList and type(list) == "table" then
    for i = 1, #list do
      local entry = list[i]
      if type(entry) == "table" and type(entry.Name) == "string" and type(entry.Id) == "string" and not STOCK_MATERIALS[entry.Name] then
        local lo, hi = parseU64(entry.Id)
        local okSpec, spec = pcall(function() return Materials.GetMaterial(entry.Name) end)
        if okSpec and type(spec) == "table" then
          customMaterials[#customMaterials + 1] = { name = entry.Name, lo = lo, hi = hi, spec = spec }
        end
      end
    end
  end
end
table.sort(customMaterials, function(a, b)
  if a.hi ~= b.hi then return a.hi < b.hi end
  return a.lo < b.lo
end)

local function objField(obj, key)
  if obj == nil then return nil end
  local ok, v = pcall(function() return obj[key] end)
  if ok then return v end
  return nil
end

local function luaString(s)
  local out = string.gsub(s, "[\\\"\n\r\t]", { ["\\"] = "\\\\", ["\""] = "\\\"", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" })
  return "\"" .. out .. "\""
end

local function luaNumber(n)
  if n ~= n or n == math.huge or n == -math.huge then return "0" end
  local s = string.format("%.17g", n)
  if s == "-0" then s = "0" end
  return s
end

local function luaValue(v, depth)
  local t = type(v)
  if t == "nil" then return "nil" end
  if t == "boolean" then return v and "true" or "false" end
  if t == "number" then return luaNumber(v) end
  if t == "string" then return luaString(v) end
  if t == "table" or t == "userdata" or t == "vector" then
    local x, y, z = objField(v, "X"), objField(v, "Y"), objField(v, "Z")
    if type(x) == "number" and type(y) == "number" then
      if type(z) == "number" then return "Vector3.new(" .. luaNumber(x) .. ", " .. luaNumber(y) .. ", " .. luaNumber(z) .. ")" end
      return "Vector2.new(" .. luaNumber(x) .. ", " .. luaNumber(y) .. ")"
    end
    local r, g, b = objField(v, "R"), objField(v, "G"), objField(v, "B")
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
      return "Color.new(" .. luaNumber(r) .. ", " .. luaNumber(g) .. ", " .. luaNumber(b) .. ")"
    end
    if t == "table" and (depth or 0) < 4 then
      local keys = {}
      for k in pairs(v) do
        local kt = type(k)
        if kt == "string" or kt == "number" then keys[#keys + 1] = k end
      end
      table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
      local parts = {}
      for i = 1, #keys do
        local k = keys[i]
        local okv, val = pcall(function() return v[k] end)
        if okv then
          local key = type(k) == "string" and ("[" .. luaString(k) .. "]") or ("[" .. tostring(k) .. "]")
          parts[#parts + 1] = key .. " = " .. luaValue(val, (depth or 0) + 1)
        end
      end
      return "{" .. table.concat(parts, ", ") .. "}"
    end
    return "nil"
  end
  return "nil"
end

local function inferParam(v)
  local t = type(v)
  if t == "number" then return "float", luaNumber(v) end
  if t == "boolean" then return "bool", v and "true" or "false" end
  if t == "string" then return "Texture2D.Handle", nil end
  local x, y, z = objField(v, "X"), objField(v, "Y"), objField(v, "Z")
  if type(x) == "number" and type(y) == "number" then
    if type(z) == "number" then return "float3", "float3(" .. luaNumber(x) .. ", " .. luaNumber(y) .. ", " .. luaNumber(z) .. ")" end
    return "float2", "float2(" .. luaNumber(x) .. ", " .. luaNumber(y) .. ")"
  end
  local r, g, b = objField(v, "R"), objField(v, "G"), objField(v, "B")
  if type(r) == "number" and type(g) == "number" and type(b) == "number" then
    return "[colors wowie] float3", "float3(" .. luaNumber(r) .. ", " .. luaNumber(g) .. ", " .. luaNumber(b) .. ")"
  end
  return nil, nil
end

local EXTRA_MATERIAL_FIELDS = {
  OceanSurface = {
    { "clarity", "float", 78 }, "waveCentre", "seaState", "camPos", "motorEye", "bankSlope", "wakeA", "wakeB",
    "motorDir", "deckA", "deckB", "hullOrigin", "deckPlane", "swimmer", "swimTrail", "lamp",
  },
  SeabedSand = {
    "prints0", "prints1", "prints2", "prints3", "prints4", "prints5", "prints6", "prints7", "prints8", "prints9",
    "prints10", "printOrigin", "beach", "eye", "farRange",
  },
  Submerged = { "eye", "farRange", "water" },
  Timber = { "eye", "farRange", "water" },
  SubmergedFade = { "eye", "farRange", "water", "right", "up", { "focal", "float", 0 } },
  PalmFoliage = { "fadeEye", "fadeRange" },
  LanternGlow = { "lit" },
  NightStars = { "low", "high", "glow", "look" },
}
local FLOAT_PARAMS = { clarity = true, focal = true }
local scannedFields = {}
if type(scripts) == "table" then
  for i = 1, #scripts do
    local text = type(scripts[i]) == "table" and scripts[i].source
    if type(text) == "string" then
      for mat, field in string.gmatch(text, 'Materials%.%a+%s*%(%s*"([%w_]+)"%s*,%s*"([%w_]+)"') do
        if not STOCK_MATERIALS[mat] then
          local set = scannedFields[mat]
          if not set then set = {}; scannedFields[mat] = set end
          set[field] = FLOAT_PARAMS[field] and "float" or "float3"
        end
      end
    end
  end
end

local shaderFields = {}
local function addShaderField(shader, field, typ, default)
  local set = shaderFields[shader]
  if not set then set = { order = {}, map = {} }; shaderFields[shader] = set end
  if set.map[field] then return end
  set.order[#set.order + 1] = field
  if typ == "Texture2D.Handle" then
    set.map[field] = { type = typ }
  else
    local shown = typ:gsub("%[Color%] ", "")
    if not default then
      if shown == "float" then default = "0" elseif shown == "bool" then default = "false" elseif shown == "float2" then default = "float2(0, 0)" else default = "float3(0, 0, 0)" end
    end
    set.map[field] = { type = typ, default = default }
  end
end

local SPEC_KEYS = { "Pipeline", "Model", "Shader", "Blend", "Faces", "Params", "Surface", "Emission", "Studs", "Water", "Physics", "Footsteps", "Impacts" }
local materialDefs = {}
local DEFAULT_SURFACE = "{Tint = Color.new(1, 1, 1), RoughnessMult = 0.5, MetallicMult = 0}"
local function addFiller(lo)
  materialDefs[#materialDefs + 1] = "def({Name = " .. luaString("EmberMaterialGap" .. tostring(lo)) .. ", Pipeline = \"Opaque\", Model = \"UV\", Surface = " .. DEFAULT_SURFACE .. "})"
end

local nextLo = 0
local gapNamespace = #customMaterials > 0 and customMaterials[1].hi == 0x27000000
for i = 1, #customMaterials do
  local m = customMaterials[i]
  local spec = m.spec
  if gapNamespace and m.hi == 0x27000000 then
    while nextLo < m.lo do
      addFiller(nextLo)
      nextLo = nextLo + 1
    end
    if m.lo == nextLo then nextLo = nextLo + 1 end
  end
  local shader = type(spec.Shader) == "string" and #spec.Shader > 0 and string.match(spec.Shader, "^[%w_]+$") or nil
  local parts = { "Name = " .. luaString(m.name) }
  local surface = spec.Surface
  if type(surface) ~= "table" then surface = nil end
  for k = 1, #SPEC_KEYS do
    local key = SPEC_KEYS[k]
    local v = spec[key]
    if v ~= nil then
      if key == "Shader" then
        if shader then parts[#parts + 1] = "Shader = " .. luaString(shader) end
      elseif key == "Blend" or key == "Faces" then
        if shader then parts[#parts + 1] = key .. " = " .. luaValue(v) end
      elseif key == "Params" then
        if shader then parts[#parts + 1] = "Params = " .. luaValue(v) end
      elseif key == "Surface" then
        parts[#parts + 1] = "Surface = " .. luaValue(surface, 0)
      else
        parts[#parts + 1] = key .. " = " .. luaValue(v)
      end
    end
  end
  if not surface then parts[#parts + 1] = "Surface = " .. DEFAULT_SURFACE end
  materialDefs[#materialDefs + 1] = "def({" .. table.concat(parts, ", ") .. "})"
  if shader then
    addShaderField(shader, "mood", "float3")
    if type(spec.Params) == "table" then
      for key, value in pairs(spec.Params) do
        if type(key) == "string" and string.match(key, "^[%a_][%w_]*$") then
          local typ, default = inferParam(value)
          if typ then addShaderField(shader, key, typ, default) end
        end
      end
    end
    local extra = EXTRA_MATERIAL_FIELDS[m.name]
    if extra then
      for j = 1, #extra do
        local item = extra[j]
        if type(item) == "string" then
          addShaderField(shader, item, FLOAT_PARAMS[item] and "float" or "float3")
        else
          addShaderField(shader, item[1], item[2], item[3] and luaNumber(item[3]) or nil)
        end
      end
    end
    local scanned = scannedFields[m.name]
    if scanned then
      for field, typ in pairs(scanned) do addShaderField(shader, field, typ) end
    end
  end
end

materialScript = ""
if #materialDefs > 0 then
  materialScript = "local function def(spec)\n" .. "  local ok, err = pcall(Materials.DefineMaterial, spec)\n" .. "  if not ok then warn(\"materials: \" .. tostring(spec.Name) .. \": \" .. tostring(err)) end\n" .. "end\n" .. table.concat(materialDefs, "\n") .. "\n"
end

local shaderNames = {}
for shader in pairs(shaderFields) do shaderNames[#shaderNames + 1] = shader end
table.sort(shaderNames)
local function b64encode(s)
  local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local out = {}
  local i = 1
  while i <= #s do
    local a, b, c = byte(s, i, i + 2)
    b = b or 0
    c = c or 0
    local n = a * 65536 + b * 256 + c
    local x1 = floor(n / 262144) % 64
    local x2 = floor(n / 4096) % 64
    local x3 = floor(n / 64) % 64
    local x4 = n % 64
    out[#out + 1] = string.sub(alphabet, x1 + 1, x1 + 1) .. string.sub(alphabet, x2 + 1, x2 + 1) ..
      string.sub(alphabet, x3 + 1, x3 + 1) .. string.sub(alphabet, x4 + 1, x4 + 1)
    i = i + 3
  end
  local result = table.concat(out)
  local rem = #s % 3
  if rem == 1 then result = string.sub(result, 1, -3) .. "==" elseif rem == 2 then result = string.sub(result, 1, -2) .. "=" end
  return result
end
local shaderLines = {}
for k = 1, #shaderNames do
  local shader = shaderNames[k]
  local set = shaderFields[shader]
  local lines = {  -- super ass
    "#language slang 2026",
    "import luduvo;",
    "struct EmberFallback : IMaterial",
    "{",
  }
  for j = 1, #set.order do
    local field = set.order[j]
    local info = set.map[field]
    if info.type == "Texture2D.Handle" then
      lines[#lines + 1] = "Texture2D.Handle " .. field .. ";"
    else
      lines[#lines + 1] = "    " .. info.type .. " " .. field .. "=" .. info.default .. ";"
    end
  end
  lines[#lines + 1] = "Surface surface(SurfaceInput i)"
  lines[#lines + 1] = "{"
  lines[#lines + 1] = "return Surface(i);"
  lines[#lines + 1] = "}"
  lines[#lines + 1] = "};"
  lines[#lines + 1] = "export struct Material : IMaterial = EmberFallback;"
  lines[#lines + 1] = ""
  shaderLines[#shaderLines + 1] = shader .. "\t" .. b64encode(table.concat(lines, "\n"))
end
shaderPayload = table.concat(shaderLines, "\n")
customMaterials = nil
shaderFields = nil
scannedFields = nil
materialDefs = nil
shaderLines = nil
end)
if not okMaterialGen then
  materialScript = ""
  shaderPayload = ""
end

local function handle(e, key)
  local ok, h = pcall(function() return e[key] end)
  if ok then return h end
  return nil
end

local function fieldRaw(h, key)
  if h == nil then return nil end
  local ok, v = pcall(function() return h[key] end)
  if ok then return v end
  return nil
end

local function fnum(h, key, fallback)
  return getNum(function() return h[key] end, fallback)
end

local function fbool(h, key)
  return getBool(function() return h[key] end)
end

local function fvec2(h, key)
  local x, y = 0, 0
  local v = fieldRaw(h, key)
  if v ~= nil then
    x = fnum(v, "X", 0)
    y = fnum(v, "Y", 0)
  end
  return x, y
end

local function fvec3(h, key, dx, dy, dz)
  local x, y, z = dx or 0, dy or 0, dz or 0
  local v = fieldRaw(h, key)
  if v ~= nil then
    x = fnum(v, "X", x)
    y = fnum(v, "Y", y)
    z = fnum(v, "Z", z)
  end
  return x, y, z
end

local function fui(h, key, dsx, dsy)
  local sx, sy = dsx or 0, dsy or 0
  local px, py = 0, 0
  local v = fieldRaw(h, key)
  if v ~= nil then
    local s = fieldRaw(v, "Scale")
    if s ~= nil then sx = fnum(s, "X", sx); sy = fnum(s, "Y", sy) end
    local p = fieldRaw(v, "Points")
    if p ~= nil then px = fnum(p, "X", 0); py = fnum(p, "Y", 0) end
  end
  return sx, px, sy, py
end

local function frange(h, key, dmin, dmax)
  local lo, hi = dmin, dmax
  local v = fieldRaw(h, key)
  if v ~= nil then lo = fnum(v, "Min", lo); hi = fnum(v, "Max", hi) end
  return f32(lo) .. f32(hi)
end

local function colorOf(getter)
  local ok, c = pcall(getter)
  if not ok or c == nil then return nil end
  local r = getNum(function() return c.R end, nil)
  local g = getNum(function() return c.G end, nil)
  local b = getNum(function() return c.B end, nil)
  if r == nil or g == nil or b == nil then return nil end
  return r, g, b, getNum(function() return c.A end, 1)
end

local function fcolor(h, key, dr, dg, db, da)
  local r, g, b, a = colorOf(function() return h[key] end)
  if r == nil then return dr or 1, dg or 1, db or 1, da or 1 end
  return r, g, b, a or 1
end

local function enumOf(tbl, value, fallback)
  if type(value) == "string" and tbl[value] ~= nil then return tbl[value] end
  return fallback
end

local function nameRef(s)
  if type(s) == "string" and #s > 0 then return u32(nameId(s)) end
  return u32(0)
end

local function u64Of(v)
  if type(v) == "number" then return u64(floor(v)) end
  if type(v) == "string" and #v > 0 then
    local digits = true
    for i = 1, #v do
      local b = byte(v, i)
      if b < 48 or b > 57 then digits = false; break end
    end
    if digits then
      local lo, hi = parseU64(v)
      return u64hl(lo, hi)
    end
  end
  return u64hl(0, 0)
end

local FACE = { Right = 0, Top = 1, Back = 2, Left = 3, Bottom = 4, Front = 5 }
local AMBIENT_SOURCE = { FollowBackground = 0, Color = 1, Disabled = 2 }
local FOG_MODE = { Linear = 0, Exponential = 1, ExponentialSquared = 2 }
local SIZE_MODE = { Fixed = 0, Fit = 1, Grow = 2 }
local AXIS_ENUM = { Vertical = 0, Horizontal = 1 }
local ALIGN = { Start = 0, Center = 1, End = 2 }
local ALIGN_X = { Left = 0, Center = 1, Right = 2 }
local ALIGN_Y = { Top = 0, Center = 1, Bottom = 2 }
local FONT_FAMILY = { Arimo = 0, Montserrat = 1, Fredoka = 2, Nunito = 3, Roboto = 4, RobotoMono = 5, Oswald = 6, Merriweather = 7, Bangers = 8, LuckiestGuy = 9, PressStart2P = 10, PermanentMarker = 11, Creepster = 12 }
local SCALE_MODE_IMG = { Stretch = 0, Slice = 1, Tile = 2, Fit = 3, Crop = 4 }
local RESAMPLE = { Default = 0, Smooth = 0, Pixelated = 1 }
local JOYSTICK_MODE = { Fixed = 0, Dynamic = 1, Following = 2 }
local CURSOR_SHAPE = { Auto = 0, Arrow = 1, Pointer = 2, Text = 3, Crosshair = 4, ResizeEW = 5, ResizeNS = 6, ResizeNWSE = 7, ResizeNESW = 8, Grab = 9, Grabbing = 10, Wait = 11, Progress = 12, NotAllowed = 13, Move = 14, Hidden = 15 }
local EDGE = { Top = 0, Right = 1, Bottom = 2, Left = 3 }
local INSETS_MODE = { None = 0, CoreUISafeInsets = 1, TopbarSafeInsets = 2 }
local ALPHA_MODE = { Inherit = 0, Opaque = 1, Cutout = 2, Transparent = 3 }
local DOUBLE_SIDED = { Inherit = 0, One = 1, Both = 2 }
local SOUND_BUS = { Master = 0, Music = 1, SFX = 2, UI = 3 }
local ACCESSORY_SLOT = { Hat = 0, Hair = 1, Face = 2, Back = 3, LeftShoulder = 4, RightShoulder = 5, Waist = 6, Front = 7, Neck = 8 }
local SPRITE_FACING = { Camera = 0, CameraWorldUp = 1, VelocityRoll = 2, VelocityPerpendicular = 3, Fixed = 4 }
local SPRITE_BLEND = { Additive = 0, AlphaByDepth = 1, AlphaBySpawnOrder = 2, Cutout = 3 }
local function defaultComp(tid)
  if tid == 186 then return f32(1) .. f32(1) .. f32(1) .. f32(75) .. f32(100) end
  if tid == 291 then return f32(1) .. f32(1) .. f32(1) .. f32(1) .. f32(0.39215687) .. u8(1) .. f32(500) end
  if tid == 374 then return f32(1) end
  if tid == 330 then return f32(0.25) .. f32(0.29) .. f32(0.38) .. f32(1) end
  if tid == 331 or tid == 434 or tid == 435 then return "" end
  if tid == 334 then return f32(1) .. f32(1) .. f32(1) .. f32(1) .. f32(1) .. u8(0) end
  if tid == 335 then return f32(0) .. f32(16) end
  if tid == 336 then return f32(1) .. f32(1) .. f32(1) .. f32(1) .. f32(1) .. f32(1) .. f32(0.25) end
  if tid == 337 then
    return f32(1) .. f32(0.0098) .. f32(1) .. f32(1) .. f32(1) .. f32(4000) .. f32(5000) .. f32(0) .. f32(1) .. f32(30) .. f32(4.9) .. f32(0.44) .. f32(0.3) .. f32(2) .. f32(2) .. f32(0) .. u32(20) .. u8(2) .. f32(1)
  end
  if tid == 214 then return u64hl(0x0000083f, 0x01000000) .. u16(0) .. u8(1) end
  if tid == 187 then return f32(0.35) .. f32(0.5) end
  if tid == 339 then return f32(0.5) .. f32(0.5) .. f32(0.5) .. f32(0.01) .. f32(0) .. f32(300) .. u8(2) end
  return nil
end

local COMP_TID = {
  Position = 1, Rotation = 2, Scale = 3, Collider = 16, Light = 186, SpotCone = 187, Decal = 214, DirectionalLight = 291,
  Background = 330, Atmosphere = 331, Ambient = 334, Exposure = 335, LensFlare = 336, Clouds = 337, Fog = 339,
  AerialPerspective = 434, PlanetGround = 435, SunDisk = 374,
  Velocity = 5, Mesh = 33, PbrMaterial = 34, Sound = 314, SoundAttenuation = 315, SoundPolyphony = 316, SoundBus = 317, SoundCone = 327,
  Attachment = 130, Worn = 219,
  ParticleEmitter = 388, ParticleSpawnRate = 390, ParticleShapeSphere = 396, ParticleVelocityCone = 399, ParticleSprite = 410,
  UIRect = 172, UIOrder = 173, UIPanel = 142, UIBorder = 189, UICorner = 190, UICornerRadii = 359, UIImage = 205,
  UITextStyle = 174, UITextSource = 175, UITextInput = 144, UIListLayout = 158, UIGridLayout = 206, UIScrollFrame = 165,
  UITransform = 358, UIImageScale = 357, UIWindow = 225, UIGroupOpacity = 363, UILineHeight = 372,
  UIScrollBarThickness = 369, UIHitSlop = 370, UIPlaceholderColor = 373, UIJoystick = 253, UIJoystickState = 254,
  UIDock = 376, UIToggleTarget = 378, UIInsetSource = 379, UIScreenInsets = 380, UICursor = 364,
}

local function buildComp(cname, e)
  if cname == "Light" then
    local ok, lt = pcall(function() return e.Light end)
    if not ok or lt == nil then return nil end
    local r, g, b = colorOf(function() return lt.LightColor end)
    return f32(r or 1) .. f32(g or 1) .. f32(b or 1) .. f32(getNum(function() return lt.Intensity end, 75)) .. f32(getNum(function() return lt.Range end, 100))
  end
  if cname == "SpotCone" then
    local ok, sc = pcall(function() return e.SpotCone end)
    if not ok or sc == nil then return nil end
    return f32(getNum(function() return sc.InnerAngle end, 0.35)) .. f32(getNum(function() return sc.OuterAngle end, 0.5))
  end
  if cname == "DirectionalLight" then
    local ok, dl = pcall(function() return e.DirectionalLight end)
    if not ok or dl == nil then return nil end
    local r, g, b = colorOf(function() return dl.DirectionalColor end)
    local mode = 1
    local okm, mv = pcall(function() return dl.DirectionalShadowMode end)
    if okm and mv == "None" then mode = 0 end
    return f32(r or 1) .. f32(g or 1) .. f32(b or 1) .. f32(getNum(function() return dl.DirectionalEnergy end, 1)) .. f32(getNum(function() return dl.DirectionalShadowFill end, 0.39215687)) .. u8(mode) .. f32(getNum(function() return dl.MaxDistance end, 500))
  end
  if cname == "SunDisk" then
    local ok, sd = pcall(function() return e.SunDisk end)
    local scale = 1
    if ok and sd ~= nil then scale = getNum(function() return sd.SunDiskScale end, 1) end
    return f32(scale)
  end
  if cname == "Decal" then
    local ok, d = pcall(function() return e.Decal end)
    if not ok or d == nil then return nil end
    local tlo, thi = 0x0000083f, 0x01000000
    local okt, texture = pcall(function() return d.Texture end)
    if okt and type(texture) == "string" and #texture > 0 then tlo, thi = parseU64(texture) end
    local side = 1
    local oks, sv = pcall(function() return d.Side end)
    if oks and type(sv) == "string" and FACE[sv] ~= nil then side = FACE[sv] end
    return u64hl(tlo, thi) .. u16(floor(getNum(function() return d.Layer end, 0))) .. u8(side)
  end
  if cname == "Background" then
    local ok, bg = pcall(function() return e.Background end)
    if not ok or bg == nil then return nil end
    local r, g, b = colorOf(function() return bg.BackgroundColor end)
    return f32(r or 0.25) .. f32(g or 0.29) .. f32(b or 0.38) .. f32(getNum(function() return bg.BackgroundEnergyMultiplier end, 1))
  end
  if cname == "Ambient" then
    local ok, amb = pcall(function() return World.Ambient end)
    if not ok or amb == nil then return nil end
    local r, g, b = colorOf(function() return amb.Tint end)
    local source = 0
    local oks, sv = pcall(function() return amb.Source end)
    if oks and type(sv) == "string" and AMBIENT_SOURCE[sv] ~= nil then source = AMBIENT_SOURCE[sv] end
    return f32(r or 1) .. f32(g or 1) .. f32(b or 1) .. f32(getNum(function() return amb.Intensity end, 1)) .. f32(getNum(function() return amb.Contribution end, 1)) .. u8(source)
  end
  if cname == "Exposure" then
    local ok, ex = pcall(function() return World.Exposure end)
    if not ok or ex == nil then return nil end
    return f32(getNum(function() return ex.MinEV end, 0)) .. f32(getNum(function() return ex.MaxEV end, 16))
  end
  if cname == "LensFlare" then
    local ok, fl = pcall(function() return World.Flare end)
    if not ok or fl == nil then return nil end
    local r, g, b = colorOf(function() return fl.Tint end)
    return f32(getNum(function() return fl.Intensity end, 1)) .. f32(getNum(function() return fl.Scale end, 1)) .. f32(r or 1) .. f32(g or 1) .. f32(b or 1) .. f32(1) .. f32(0.25)
  end
  if cname == "Clouds" then
    local ok, cl = pcall(function() return World.Clouds end)
    if not ok or cl == nil then return nil end
    local r, g, b = colorOf(function() return cl.Color end)
    local function cn(key, fallback) return getNum(function() return cl[key] end, fallback) end
    return f32(cn("Coverage", 1)) .. f32(cn("Density", 0.0098)) .. f32(r or 1) .. f32(g or 1) .. f32(b or 1) .. f32(cn("BaseHeight", 4000)) .. f32(cn("Thickness", 5000)) .. f32(cn("WindX", 0)) .. f32(cn("WindZ", 1)) .. f32(cn("WindSpeed", 30)) .. f32(cn("EvolutionSpeed", 4.9)) .. f32(cn("Anisotropy", 0.44)) .. f32(cn("Erosion", 0.3)) .. f32(cn("MultipleScattering", 2)) .. f32(cn("PowderStrength", 2)) .. f32(cn("BottomDarkening", 0)) .. u32(floor(cn("Seed", 20))) .. u8(floor(cn("Quality", 2))) .. f32(cn("ShadowStrength", 1))
  end
  if cname == "Fog" then
    local ok, fog = pcall(function() return World.Fog end)
    if not ok or fog == nil then return nil end
    local r, g, b = colorOf(function() return fog.Color end)
    local mode = 2
    local okm, mv = pcall(function() return fog.Mode end)
    if okm and type(mv) == "string" and FOG_MODE[mv] ~= nil then mode = FOG_MODE[mv] end
    return f32(r or 0.5) .. f32(g or 0.5) .. f32(b or 0.5) .. f32(getNum(function() return fog.Density end, 0.01)) .. f32(getNum(function() return fog.Start end, 0)) .. f32(getNum(function() return fog.End end, 300)) .. u8(mode)
  end
  if cname == "Atmosphere" or cname == "AerialPerspective" or cname == "PlanetGround" then return "" end
  if cname == "Velocity" then
    local x, y, z = getVec(function() return e.Velocity end)
    return f32(x) .. f32(y) .. f32(z)
  end
  if cname == "Mesh" then
    return u64Of(handle(e, "Mesh"))
  end
  if cname == "PbrMaterial" then
    local h = handle(e, "PbrMaterial")
    return u64Of(fieldRaw(h, "Albedo")) .. u64Of(fieldRaw(h, "Normal")) .. u64Of(fieldRaw(h, "MetallicRoughness")) .. u64Of(fieldRaw(h, "Occlusion")) .. u64Of(fieldRaw(h, "Emissive")) .. u64Of(fieldRaw(h, "Underlay")) .. f32(fnum(h, "AlphaCutoff", 0.5)) .. u8(enumOf(ALPHA_MODE, fieldRaw(h, "AlphaMode"), 0)) .. u8(enumOf(DOUBLE_SIDED, fieldRaw(h, "DoubleSided"), 0))
  end
  if cname == "Sound" then
    local h = handle(e, "Sound")
    local flags = 0
    if fbool(h, "Playing") then flags = flags + 1 end
    if fbool(h, "Looped") then flags = flags + 4 end
    return u64Of(fieldRaw(h, "SoundId")) .. f32(fnum(h, "Volume", 0.5)) .. f32(fnum(h, "PlaybackSpeed", 1)) ..
      u32(0) .. u8(flags)
  end
  if cname == "SoundAttenuation" then
    local h = handle(e, "SoundAttenuation")
    return f32(fnum(h, "RollOffMinDistance", 10)) .. f32(fnum(h, "RollOffMaxDistance", 10000)) .. f32(fnum(h, "RollOffScale", 1))
  end
  if cname == "SoundPolyphony" then
    local h = handle(e, "SoundPolyphony")
    return u8(floor(fnum(h, "MaxVoices", 1)))
  end
  if cname == "SoundBus" then
    local h = handle(e, "SoundBus")
    local bus = h
    if type(h) ~= "string" then bus = fieldRaw(h, "Bus") end
    return u8(enumOf(SOUND_BUS, bus, 0))
  end
  if cname == "SoundCone" then
    local h = handle(e, "SoundCone")
    return f32(fnum(h, "ConeInnerAngle", 360)) .. f32(fnum(h, "ConeOuterAngle", 360)) .. f32(fnum(h, "ConeOuterGain", 0))
  end
  if cname == "Attachment" then
    local h = handle(e, "Attachment")
    return u8(enumOf(ACCESSORY_SLOT, fieldRaw(h, "Slot"), 0)) .. u8(fbool(h, "IsRoot") and 1 or 0)
  end
  if cname == "Worn" then
    local h = handle(e, "Worn")
    return u64Of(fieldRaw(h, "Asset"))
  end
  if cname == "ParticleEmitter" then
    local h = handle(e, "ParticleEmitter")
    local cx, cy, cz = fvec3(h, "Color", 1, 1, 1)
    local space = 0
    if fieldRaw(h, "Space") == "Local" then space = 1 end
    return u32(floor(fnum(h, "Capacity", 256))) .. frange(h, "Lifetime", 1, 2) .. frange(h, "Size", 0.1, 0.2) .. f32(cx) .. f32(cy) .. f32(cz) .. u8(space)
  end
  if cname == "ParticleSpawnRate" then
    local h = handle(e, "ParticleSpawnRate")
    return f32(fnum(h, "Rate", 20))
  end
  if cname == "ParticleShapeSphere" then
    local h = handle(e, "ParticleShapeSphere")
    local ox, oy, oz = fvec3(h, "Offset", 0, 0, 0)
    return f32(ox) .. f32(oy) .. f32(oz) .. f32(fnum(h, "Radius", 0.5)) .. f32(fnum(h, "Thickness", 1))
  end
  if cname == "ParticleVelocityCone" then
    local h = handle(e, "ParticleVelocityCone")
    local dx, dy, dz = fvec3(h, "Direction", 0, 1, 0)
    return f32(dx) .. f32(dy) .. f32(dz) .. f32(fnum(h, "Angle", 20)) .. frange(h, "Speed", 1, 2)
  end
  if cname == "ParticleSprite" then
    local h = handle(e, "ParticleSprite")
    return u64Of(fieldRaw(h, "Texture")) .. f32(fnum(h, "Emissive", 1)) .. u8(enumOf(SPRITE_FACING, fieldRaw(h, "Facing"), 0)) .. u8(enumOf(SPRITE_BLEND, fieldRaw(h, "Blend"), 0))
  end
  if cname == "UIRect" then
    local h = handle(e, "UIRect")
    local psx, ppx, psy, ppy = fui(h, "Position", 0, 0)
    local ssx, spx, ssy, spy = fui(h, "Size", 1, 1)
    local msx, mpx, msy, mpy = fui(h, "MaxSize", 0, 0)
    local ax, ay = fvec2(h, "AnchorPoint")
    local mnx, mny = fvec2(h, "MinSize")
    return f32(psx) .. f32(ppx) .. f32(psy) .. f32(ppy) .. f32(ssx) .. f32(spx) .. f32(ssy) .. f32(spy) .. f32(msx) .. f32(mpx) .. f32(msy) .. f32(mpy) .. f32(ax) .. f32(ay) .. u8(enumOf(SIZE_MODE, fieldRaw(h, "SizeModeX"), 0)) .. u8(enumOf(SIZE_MODE, fieldRaw(h, "SizeModeY"), 0)) .. f32(fnum(h, "AspectRatio", 0)) .. f32(mnx) .. f32(mny)
  end
  if cname == "UIOrder" then
    local h = handle(e, "UIOrder")
    local z = fnum(h, "ZIndex", 0)
    local l = fnum(h, "LayoutOrder", fnum(h, "Layout", 0))
    return u32(floor(z)) .. u32(floor(l))
  end
  if cname == "UIPanel" then
    local h = handle(e, "UIPanel")
    local r, g, b, a = fcolor(h, "Color", 1, 1, 1, 1)
    return f32(r) .. f32(g) .. f32(b) .. f32(a)
  end
  if cname == "UIBorder" then
    local h = handle(e, "UIBorder")
    local r, g, b, a = fcolor(h, "Color", 1, 1, 1, 1)
    return f32(r) .. f32(g) .. f32(b) .. f32(a) .. f32(fnum(h, "Width", 1)) .. u8(fbool(h, "FocusOnly") and 1 or 0)
  end
  if cname == "UICorner" then
    local h = handle(e, "UICorner")
    local radius = 0
    if type(h) == "number" then radius = h else radius = fnum(h, "Radius", 0) end
    return f32(radius)
  end
  if cname == "UICornerRadii" then
    local h = handle(e, "UICornerRadii")
    local ins = fieldRaw(h, "Radii")
    if ins == nil then ins = h end
    return f32(fnum(ins, "Left", 0)) .. f32(fnum(ins, "Top", 0)) .. f32(fnum(ins, "Right", 0)) .. f32(fnum(ins, "Bottom", 0))
  end
  if cname == "UIImage" then
    local h = handle(e, "UIImage")
    local r, g, b, a = fcolor(h, "Color", 1, 1, 1, 1)
    local rot = fnum(h, "Rotation", fnum(h, "ImageRotation", 0))
    return u64Of(fieldRaw(h, "Asset")) .. u8(floor(r * 255 + 0.5)) .. u8(floor(g * 255 + 0.5)) ..
      u8(floor(b * 255 + 0.5)) .. u8(floor(a * 255 + 0.5)) .. f32(rot)
  end
  if cname == "UITextStyle" then
    local h = handle(e, "UITextStyle")
    local r, g, b, a = fcolor(h, "Color", 1, 1, 1, 1)
    local orr, og, ob, oa = fcolor(h, "OutlineColor", 0, 0, 0, 1)
    local size = fnum(h, "Size", fnum(h, "TextSize", 14))
    local ow = fnum(h, "OutlineWidth", 0)
    local weight = fnum(h, "FontWeight", 400)
    local italic = fbool(h, "Italic") and 1 or 0
    local noTr = fbool(h, "NoTranslate") and 1 or 0
    local hAlign = enumOf(ALIGN_X, fieldRaw(h, "HAlign"), 0)
    local vAlign = enumOf(ALIGN_Y, fieldRaw(h, "VAlign"), 0)
    local font = enumOf(FONT_FAMILY, fieldRaw(h, "FontFamily"), 0)
    local oscale = fnum(h, "OutlineScale", 0)
    return f32(r) .. f32(g) .. f32(b) .. f32(a) .. f32(orr) .. f32(og) .. f32(ob) .. f32(oa) ..
      f32(size) .. f32(ow) .. u8(hAlign) .. u8(vAlign) .. u8(noTr) .. u8(font) .. u16(weight) .. u8(italic) .. f32(oscale)
  end
  if cname == "UITextSource" then
    local h = handle(e, "UITextSource")
    return nameRef(fieldRaw(h, "Text"))
  end
  if cname == "UITextInput" then
    local h = handle(e, "UITextInput")
    local r, g, b, a = fcolor(h, "CursorColor", 1, 1, 1, 1)
    return nameRef(fieldRaw(h, "Placeholder")) .. u32(floor(fnum(h, "MaxLength", 0))) ..
      f32(r) .. f32(g) .. f32(b) .. f32(a) .. u8(fbool(h, "Password") and 1 or 0)
  end
  if cname == "UIListLayout" then
    local h = handle(e, "UIListLayout")
    return u8(enumOf(AXIS_ENUM, fieldRaw(h, "Axis"), 0)) .. u8(enumOf(ALIGN, fieldRaw(h, "Align"), 0)) ..
      u8(enumOf(ALIGN, fieldRaw(h, "Justify"), 0)) .. f32(fnum(h, "Spacing", 0)) .. f32(fnum(h, "MarginLeft", 0)) ..
      f32(fnum(h, "MarginTop", 0)) .. f32(fnum(h, "MarginRight", 0)) .. f32(fnum(h, "MarginBottom", 0))
  end
  if cname == "UIGridLayout" then
    local h = handle(e, "UIGridLayout")
    local cx, cy = fvec2(h, "CellSize")
    if cx == 0 and cy == 0 then cx, cy = 64, 64 end
    return u32(floor(fnum(h, "Columns", 1))) .. f32(cx) .. f32(cy) .. f32(fnum(h, "CellPadding", 0)) ..
      f32(0) .. f32(0) .. f32(0) .. f32(0)
  end
  if cname == "UIScrollFrame" then
    local h = handle(e, "UIScrollFrame")
    local px, py = fvec2(h, "CanvasPosition")
    local sx, sy = fvec2(h, "CanvasScreenSize")
    return f32(px) .. f32(py) .. f32(sx) .. f32(sy)
  end
  if cname == "UITransform" then
    local h = handle(e, "UITransform")
    local sx, sy = fvec2(h, "Scale")
    if sx == 0 and sy == 0 then sx, sy = 1, 1 end
    local px, py = fvec2(h, "PivotPoint")
    return f32(fnum(h, "Rotation", 0)) .. f32(sx) .. f32(sy) .. f32(px) .. f32(py)
  end
  if cname == "UIImageScale" then
    local h = handle(e, "UIImageScale")
    local sc = fieldRaw(h, "SliceCenter")
    local tsx, tsy, tsox, tsoy = 1, 1, 0, 0
    local ts = fieldRaw(h, "TileSize")
    if ts ~= nil then
      local s = fieldRaw(ts, "Scale")
      local p = fieldRaw(ts, "Points")
      if s ~= nil then tsx = fnum(s, "X", 1); tsy = fnum(s, "Y", 1) end
      if p ~= nil then tsox = fnum(p, "X", 0); tsoy = fnum(p, "Y", 0) end
    end
    local rox, roy = fvec2(h, "RectOffset")
    local rsx, rsy = fvec2(h, "RectSize")
    return f32(fnum(sc, "Left", 0)) .. f32(fnum(sc, "Top", 0)) .. f32(fnum(sc, "Right", 0)) .. f32(fnum(sc, "Bottom", 0)) ..
      f32(tsx) .. f32(tsox) .. f32(tsy) .. f32(tsoy) .. f32(rox) .. f32(roy) .. f32(rsx) .. f32(rsy) ..
      f32(fnum(h, "SliceScale", 1)) .. u8(enumOf(SCALE_MODE_IMG, fieldRaw(h, "ScaleType"), 0)) ..
      u8(enumOf(RESAMPLE, fieldRaw(h, "ResampleMode"), 0))
  end
  if cname == "UIWindow" then
    local h = handle(e, "UIWindow")
    return f32(fnum(h, "TitleHeight", 32)) .. f32(fnum(h, "GripSize", 16))
  end
  if cname == "UIGroupOpacity" then
    local h = handle(e, "UIGroupOpacity")
    local v = 0
    if type(h) == "number" then v = h else v = fnum(h, "Opacity", fnum(h, "Value", 0)) end
    return f32(v)
  end
  if cname == "UILineHeight" then
    local h = handle(e, "UILineHeight")
    local v = 1
    if type(h) == "number" then v = h else v = fnum(h, "Value", fnum(h, "LineHeight", 1)) end
    return f32(v)
  end
  if cname == "UIScrollBarThickness" then
    local h = handle(e, "UIScrollBarThickness")
    return f32(fnum(h, "Thickness", fnum(h, "ScrollBarThickness", 0)))
  end
  if cname == "UIHitSlop" then
    local h = handle(e, "UIHitSlop")
    return f32(fnum(h, "Left", 0)) .. f32(fnum(h, "Top", 0)) .. f32(fnum(h, "Right", 0)) .. f32(fnum(h, "Bottom", 0))
  end
  if cname == "UIPlaceholderColor" then
    local h = handle(e, "UIPlaceholderColor")
    local r, g, b = fcolor(h, "Color", 0.7, 0.7, 0.7, 1)
    return f32(r) .. f32(g) .. f32(b)
  end
  if cname == "UIJoystick" then
    local h = handle(e, "UIJoystick")
    return f32(fnum(h, "Radius", 50)) .. f32(fnum(h, "Deadzone", 0)) .. u8(enumOf(JOYSTICK_MODE, fieldRaw(h, "Mode"), 0))
  end
  if cname == "UIJoystickState" then
    local h = handle(e, "UIJoystickState")
    local dx, dy = fvec2(h, "Direction")
    local tx, ty = fvec2(h, "Tip")
    local cx, cy = fvec2(h, "Center")
    return f32(dx) .. f32(dy) .. f32(tx) .. f32(ty) .. f32(cx) .. f32(cy)
  end
  if cname == "UIDock" then
    local h = handle(e, "UIDock")
    return nameRef(fieldRaw(h, "Prefab"))
  end
  if cname == "UIToggleTarget" then
    local h = handle(e, "UIToggleTarget")
    return nameRef(fieldRaw(h, "Prefab"))
  end
  if cname == "UIInsetSource" then
    local h = handle(e, "UIInsetSource")
    return u8(enumOf(EDGE, fieldRaw(h, "Edge"), 0))
  end
  if cname == "UIScreenInsets" then
    local h = handle(e, "UIScreenInsets")
    return u8(enumOf(INSETS_MODE, fieldRaw(h, "Mode"), 0))
  end
  if cname == "UICursor" then
    local h = handle(e, "UICursor")
    local shape = h
    if type(h) ~= "string" then shape = fieldRaw(h, "Shape") end
    return u8(enumOf(CURSOR_SHAPE, shape, 0))
  end
  return nil
end

local TAG_COMPS = {
  ShadowOff = true, RenderDisabled = true, CollisionGroup = true, Overhead = true, AutoRotate = true, Assembly = true,
  UIHidden = true, UIRoot = true, UIClips = true, UIShadeFill = true, UIPopup = true, UISelectionGroup = true,
  UISelectionRingOff = true, UITextTruncate = true, UITextWrapped = true, UIToggleButton = true, UIButton = true,
  UIUnselectable = true, UIScrollFollowing = true, UIFloating = true, UIDisabled = true, UIRichText = true,
}
local PART_TIDS = { 4, 1, 2, 3, 20, 30, 31, 32 }
local partRows = {}
local compRows = {}
local tagRows = {}
local function addComp(tid, id, body)
  local col = compRows[tid]
  if not col then col = {}; compRows[tid] = col end
  col[#col + 1] = u64(id) .. body
end
for i = 1, #ents do
  local e = ents[i]
  local set = compsOf(e)
  local okn, rawName = pcall(function() return e.Name end)
  local ename = okn and type(rawName) == "string" and #rawName > 0 and rawName or "Entity"
  local nid = nameId(ename)
  local isPart = set.Shape ~= nil and set.Color ~= nil and set.Size ~= nil and set.Position ~= nil
  if isPart then
    local px, py, pz = getVec(function() return e.Position end)
    local qx, qy, qz, qw = getQuat(function() return e.Rotation end)
    local sx, sy, sz = getVec(function() return e.Size end)
    local okc, col = pcall(function() return e.Color end)
    local cr, cg, cb = 0.64, 0.64, 0.64
    if okc and col then
      cr = getNum(function() return col.R end, cr)
      cg = getNum(function() return col.G end, cg)
      cb = getNum(function() return col.B end, cb)
    end
    local mat = "Plastic"
    local okm, m = pcall(function() return e.Material end)
    if okm and type(m) == "string" then mat = m end
    local mlo, mhi = materialAsset(mat)
    local anchored = getBool(function() return e.Anchored end)
    local okS, sh = pcall(function() return e.Shape end)
    local shape = okS and type(sh) == "string" and SHAPE[sh] or 0
    if type(shape) ~= "number" then shape = 0 end
    local dampL, dampA, gravity, locks = 0.3, 0.5, 1.0, 0
    local okb, body = pcall(function() return e.Body end)
    if okb and body ~= nil then
      dampL = getNum(function() return body.LinearDamping end, dampL)
      dampA = getNum(function() return body.AngularDamping end, dampA)
      gravity = getNum(function() return body.GravityScale end, gravity)
      if getBool(function() return body.LockPositionX end) then locks = locks + 1 end
      if getBool(function() return body.LockPositionY end) then locks = locks + 2 end
      if getBool(function() return body.LockPositionZ end) then locks = locks + 4 end
      if getBool(function() return body.LockRotationX end) then locks = locks + 8 end
      if getBool(function() return body.LockRotationY end) then locks = locks + 16 end
      if getBool(function() return body.LockRotationZ end) then locks = locks + 32 end
    end
    local transparent = set.Transparency ~= nil
    local flags = 0
    if anchored then flags = flags + 1 end
    if set.Locked ~= nil then flags = flags + 2 end
    if not transparent then flags = flags + 4 end
    local alpha = 0
    if transparent then
      alpha = 0.5
      local okT, tv = pcall(function() return e.Transparency end)
      if okT and tv ~= nil then
        if type(tv) == "number" then
          alpha = tv
        else
          local tvn = getNum(function() return tv.Transparency end, nil)
          if tvn ~= nil then alpha = tvn end
        end
      end
    end
    local rec = u32(nid) .. f32(px) .. f32(py) .. f32(pz) .. f32(qx) .. f32(qy) .. f32(qz) .. f32(qw) .. f32(sx) .. f32(sy) .. f32(sz) .. f32(dampL) .. f32(dampA) .. f32(gravity) .. u32(locks) .. f32(cr) .. f32(cg) .. f32(cb) .. f32(alpha) .. u64hl(mlo, mhi) partRows[#partRows + 1] = u64(i) .. u8(shape) .. u8(flags) .. u16(0) .. rec addComp(16, i, u8(0))
  else
    addComp(4, i, u32(nid))
    if set.Position ~= nil then
      local px, py, pz = getVec(function() return e.Position end)
      addComp(1, i, f32(px) .. f32(py) .. f32(pz))
    end
    if set.Rotation ~= nil then
      local qx, qy, qz, qw = getQuat(function() return e.Rotation end)
      addComp(2, i, f32(qx) .. f32(qy) .. f32(qz) .. f32(qw))
    end
    if set.Scale ~= nil then
      local sx, sy, sz = getVec(function() return e.Size end)
      if sx == 0 and sy == 0 and sz == 0 then sx, sy, sz = 1, 1, 1 end
      addComp(3, i, f32(sx) .. f32(sy) .. f32(sz))
    end
  end
  local tagIds = nil
  for cname in pairs(set) do
    local tid = COMP_TID[cname]
    if tid and not (isPart and cname == "Collider") and not (isPart and (cname == "Position" or cname == "Rotation" or cname == "Scale")) then
      local body = buildComp(cname, e)
      if body == nil then body = defaultComp(tid) end
      if body ~= nil then addComp(tid, i, body) end
    elseif TAG_COMPS[cname] then
      if tagIds == nil then tagIds = {} end
      tagIds[#tagIds + 1] = nameId(cname)
    end
  end
  if tagIds ~= nil then
    tagRows[#tagRows + 1] = { id = i, ids = tagIds }
  end
end

local chunks = {}
local function push(kind, flags, body) chunks[#chunks + 1] = chunk(kind, flags, body) end
push(32, 0, u32(50) .. u32(2) .. u32(0) .. u32(0))
push(27, 0, u64(1) .. u64(0) .. u64(#ents + 1))
push(29, 0, u16(58))
push(1, 0, TYPES_BODY)
push(13, 0, "")
local nb = { u32(#names) }
for i = 1, #names do
  local n = names[i]
  nb[#nb + 1] = u16(#n) .. n
end
push(19, 0, table.concat(nb))
nb = nil
names = nil
nameIdOf = nil
push(20, 0, MATERIALS_BODY)

local pb = { u8(#PART_TIDS) }
for i = 1, #PART_TIDS do pb[#pb + 1] = u16(PART_TIDS[i]) end
pb[#pb + 1] = u32(#partRows)
pb[#pb + 1] = table.concat(partRows)
push(9, 0, table.concat(pb))
pb = nil
partRows = nil

local tids = {}
for tid in pairs(compRows) do tids[#tids + 1] = tid end
table.sort(tids)
for _, tid in ipairs(tids) do
  local col = compRows[tid]
  push(100, tid, u32(#col) .. table.concat(col))
  compRows[tid] = nil
end
tids = nil
compRows = nil
local tb = { u32(#tagRows) }
for i = 1, #tagRows do
  local row = tagRows[i]
  local one = { u64(row.id) .. u16(#row.ids) }
  for j = 1, #row.ids do one[#one + 1] = u32(row.ids[j]) end
  tb[#tb + 1] = table.concat(one)
end
push(24, 0, table.concat(tb))
tb = nil
tagRows = nil

local ob = { u32(#ents) }
for i = 1, #ents do ob[#ob + 1] = u64(i) end
push(25, 0, table.concat(ob))
ob = nil

local trb = {}
for i = 1, #ents do
  local okp, par = pcall(function() return ents[i].Parent end)
  local pid = 0
  if okp and par and par ~= World then
    local p = par
    for _ = 1, 2000 do
      if p == nil or p == World then break end
      local k = idOf[p]
      if k then pid = k; break end
      local ok2, pp = pcall(function() return p.Parent end)
      if not ok2 then break end
      p = pp
    end
  end
  if pid ~= 0 then trb[#trb + 1] = u64(i) .. u64(pid) end
end
push(3, 0, u32(#trb) .. table.concat(trb))
trb = nil
ents = nil
idOf = nil

local srcRows, seenPaths = {}, {}
if type(scripts) == "table" then
  for i = 1, #scripts do
    local entry = scripts[i]
    if type(entry) == "table" and type(entry.path) == "string" and #entry.path > 0 and #entry.path <= 255 and type(entry.source) == "string" then
      local spath = entry.path
      if not seenPaths[spath] then
        seenPaths[spath] = true
        local text = entry.source
        srcRows[#srcRows + 1] = spath .. string.rep("\0", 256 - #spath) .. u8(entry.scope == 2 and 2 or 1) .. u32(#text) .. text
      end
    end
  end
end
if #materialScript > 0 then
  local mpath = "scripts/autorun/EmberMaterials.server.luau" -- grrrrrrrrrrrr
  if not seenPaths[mpath] then
    seenPaths[mpath] = true
    srcRows[#srcRows + 1] = mpath .. string.rep("\0", 256 - #mpath) .. u8(1) .. u32(#materialScript) .. materialScript
  end
end
push(5, 0, u32(0) .. u32(0))
local sb = { u32(#srcRows) }
sb[#sb + 1] = table.concat(srcRows)
push(10, 0, table.concat(sb))
sb = nil
srcRows = nil
seenPaths = nil

local body = table.concat(chunks)
chunks = nil
local digest = xxh64(body)
local file = "LDVH2\0\0\0" .. u32(0) .. digest .. body .. "LDVF" .. digest
body = nil
writefile(path, file)
file = nil

local function isDigits(s)
  if type(s) ~= "string" or #s == 0 then return false end
  for i = 1, #s do
    local b = byte(s, i)
    if b < 48 or b > 57 then return false end
  end
  return true
end
local okAudio, audioLines = pcall(function()
  if type(scripts) ~= "table" then return "" end
  local candidates, seen, templates = {}, {}, {}
  local function addCandidate(p)
    if type(p) ~= "string" or #p < 5 or #p > 160 then return end
    if string.sub(p, -4) ~= ".ogg" then return end
    if not string.find(p, "/", 1, true) then return end
    if string.find(p, "..", 1, true) then return end
    if seen[p] then return end
    seen[p] = true
    candidates[#candidates + 1] = p
  end
  for i = 1, #scripts do
    local entry = scripts[i]
    local text = type(entry) == "table" and entry.source
    if type(text) == "string" then
      for tok in string.gmatch(text, '([%w_%-%./]+%.ogg)') do addCandidate(tok) end
      for tpl in string.gmatch(text, "`[^`\n]-%.ogg`") do
        local cut = string.find(tpl, "{", 1, true)
        if cut then
          local close = string.find(tpl, "}", cut, true)
          if close and not string.find(tpl, "{", close + 1, true) then
            local prefix = string.sub(tpl, 2, cut - 1)
            local suffix = string.sub(tpl, close + 1, -2)
            if string.find(prefix, "/", 1, true) and #prefix + #suffix <= 120 then
              templates[#templates + 1] = { prefix = prefix, suffix = suffix, text = text }
            end
          end
        end
      end
    end
  end
  local resolved, order, tried, attempts = {}, {}, {}, 0
  local function try(p)
    if tried[p] or attempts >= 900 then return end
    tried[p] = true
    attempts = attempts + 1
    local ok, v = pcall(function()
      local s = World.Spawn({ Name = "SndProbe", Sound = { SoundId = p } })
      local id = s.Sound.SoundId
      s:Destroy()
      return id
    end)
    if ok and type(v) == "string" and v ~= p and isDigits(v) and not resolved[p] then
      resolved[p] = v
      order[#order + 1] = p
    end
  end
  for i = 1, #candidates do try(candidates[i]) end
  for i = 1, #templates do
    local tpl = templates[i]
    local words, wseen = {}, {}
    for w in string.gmatch(tpl.text, "[%a_][%w_]*") do
      if #w <= 24 and not wseen[w] then
        wseen[w] = true
        words[#words + 1] = w
      end
    end
    for j = 1, #words do
      if attempts >= 900 then break end
      try(tpl.prefix .. words[j] .. tpl.suffix)
    end
  end
  for i = 1, #order do
    local id = resolved[order[i]]
    pcall(function() Content.Fetch(id, { Timeout = 1 }) end)
  end
  local lines = {}
  for i = 1, #order do
    local p = order[i]
    lines[#lines + 1] = p .. "\t" .. resolved[p]
  end
  return table.concat(lines, "\n")
end)
if not okAudio or type(audioLines) ~= "string" then audioLines = "" end
return path, audioLines, materialScript, shaderPayload
