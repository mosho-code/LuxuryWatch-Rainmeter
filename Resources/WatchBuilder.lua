--[[
  LuxuryWatch :: WatchBuilder.lua
  ---------------------------------------------------------------------------
  Shared vector engine for all five LuxuryWatch variants.

  * Every dial, bezel, marker, hand, sub-dial and reflection is generated as
    Rainmeter Shape meters (no bitmaps), so the watch stays crisp at any Scale.
  * Static layers are pushed once from Initialize(); only the moving hands,
    chronograph power-reserve indicators and the open-heart balance are
    refreshed from Update() at the 8 Hz skin update rate (Update=125).
  * Written for the Lua 5.1 runtime embedded in Rainmeter 4.5.x.

  Rainmeter docs used:
    https://docs-v4.rainmeter.net/manual/meters/shape/
    https://docs-v4.rainmeter.net/manual/lua-scripting/
    https://docs-v4.rainmeter.net/manual/bangs/
]]

-- ===========================================================================
--  1. Runtime state
-- ===========================================================================

local BASE_C = 200          -- virtual 400 x 400 canvas, centre (200, 200)
local S      = 1.0          -- pixels per virtual unit (Scale variable)
local OX, OY = 200, 200     -- scaled centre (pixels)
local VARIANT = 1
local CITY = 'ALEXANDRIA'
local DAY_FMT = '%#d'
local MONTH_FMT = '%b'

local STEEL = {
    hi   = { r = 248, g = 250, b = 252 },
    light= { r = 188, g = 195, b = 203 },
    mid  = { r = 112, g = 121, b = 131 },
    dark = { r = 44,  g = 48,  b = 55  },
    low  = { r = 150, g = 158, b = 168 },
    deep = { r = 18,  g = 20,  b = 24  },
}

local ROSE = {
    hi   = { r = 255, g = 236, b = 216 },
    light= { r = 240, g = 198, b = 160 },
    mid  = { r = 192, g = 134, b = 96  },
    dark = { r = 102, g = 62,  b = 42  },
    low  = { r = 218, g = 168, b = 130 },
    deep = { r = 58,  g = 32,  b = 21  },
}

local GUN = {
    hi   = { r = 198, g = 204, b = 212 },
    light= { r = 124, g = 131, b = 141 },
    mid  = { r = 64,  g = 68,  b = 76  },
    dark = { r = 23,  g = 25,  b = 29  },
    low  = { r = 99,  g = 105, b = 115 },
    deep = { r = 9,   g = 10,  b = 12  },
}

local WHITE = { r = 255, g = 255, b = 255, a = 255 }
local BLACK = { r = 0, g = 0, b = 0, a = 255 }

-- ===========================================================================
--  2. Small helpers
-- ===========================================================================

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function fmt(v, d)
    d = d or 2
    if type(v) ~= 'number' then return tostring(v) end
    if math.abs(v) < 0.5 * 10 ^ (-d) then v = 0 end
    local s = string.format('%.' .. d .. 'f', v)
    if s:find('%.') then
        s = s:gsub('0+$', ''):gsub('%.$', '')
    end
    if s == '-0' then s = '0' end
    return s
end

local function sc(v, d)           -- virtual units -> pixels
    return fmt(v * S, d or 2)
end

local function C(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 255 }
end

local function col(c, alpha)
    local a = alpha
    if a == nil then a = c.a or 255 end
    return fmt(c.r, 0) .. ',' .. fmt(c.g, 0) .. ',' .. fmt(c.b, 0) .. ',' .. fmt(a, 0)
end

local function A(c, alpha)
    return { r = c.r, g = c.g, b = c.b, a = alpha }
end

local function shade(c, f, alpha)
    return {
        r = clamp(c.r * f, 0, 255),
        g = clamp(c.g * f, 0, 255),
        b = clamp(c.b * f, 0, 255),
        a = alpha or c.a or 255,
    }
end

local function mix(c1, c2, t)
    t = clamp(t, 0, 1)
    return {
        r = c1.r + (c2.r - c1.r) * t,
        g = c1.g + (c2.g - c1.g) * t,
        b = c1.b + (c2.b - c1.b) * t,
        a = (c1.a or 255) + ((c2.a or 255) - (c1.a or 255)) * t,
    }
end

local function triMix(dark, mid, bright, t)
    t = clamp(t, 0, 1)
    if t <= 0.5 then return mix(dark, mid, t * 2) end
    return mix(mid, bright, (t - 0.5) * 2)
end

local function polar(cx, cy, r, aDeg)
    local a = math.rad(aDeg)
    return cx + r * math.sin(a), cy - r * math.cos(a)
end

local function arcPts(cx, cy, r, a0, a1, step)
    local span = a1 - a0
    local n = math.max(1, math.ceil(math.abs(span) / (step or 6)))
    local pts = {}
    for i = 0, n do
        local x, y = polar(cx, cy, r, a0 + span * i / n)
        pts[#pts + 1] = { x, y }
    end
    return pts
end

local function gradStops(stops)
    local parts = {}
    for i = 1, #stops do
        local s = stops[i]
        parts[#parts + 1] = col(s[1], s[3]) .. ' ; ' .. fmt(s[2], 3)
    end
    return table.concat(parts, ' | ')
end

local function metalStops(pal)
    return {
        { pal.hi,    0.00 },
        { pal.light, 0.16 },
        { pal.mid,   0.38 },
        { pal.dark,  0.58 },
        { pal.low,   0.76 },
        { pal.hi,    0.92 },
        { pal.mid,   1.00 },
    }
end

-- ===========================================================================
--  3. Static Shape builder
-- ===========================================================================

local Builder = {}
Builder.__index = Builder

-- Rainmeter 4.5 quirk: when a Shape meter's section already contains the
-- placeholder "Shape=..." option, a runtime "!SetOption ... Shape1" is ignored
-- (the placeholder keeps winning slot 1) while Shape2..ShapeN apply normally.
-- So every meter keeps an invisible dummy in slot 1 and real shapes start at 2.
local DUMMY_SHAPE = 'Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0'

function Builder.new(name)
    return setmetatable({
        name = name, items = { [1] = DUMMY_SHAPE }, opts = {}, n = 1, g = 0, p = 0,
    }, Builder)
end

function Builder:add(def, mods)
    local line = def
    if mods and mods ~= '' then line = line .. ' | ' .. mods end
    self.n = self.n + 1
    self.items[self.n] = line
end

-- Gradient modifiers (named option registered on this meter)
function Builder:lin(angle, stops)
    self.g = self.g + 1
    local name = 'LG' .. self.g
    self.opts[name] = fmt(angle, 2) .. ' | ' .. gradStops(stops)
    return 'Fill LinearGradient ' .. name
end

function Builder:rad(offsets, stops)
    self.g = self.g + 1
    local name = 'RG' .. self.g
    local o = {}
    for i = 1, #offsets do o[i] = sc(offsets[i]) end
    self.opts[name] = table.concat(o, ',') .. ' | ' .. gradStops(stops)
    return 'Fill RadialGradient ' .. name
end

function Builder:slin(angle, stops)
    self.g = self.g + 1
    local name = 'SLG' .. self.g
    self.opts[name] = fmt(angle, 2) .. ' | ' .. gradStops(stops)
    return 'Stroke LinearGradient ' .. name
end

-- Closed polygon path. Returns the Shape definition prefix.
function Builder:pathOpt(pts)
    self.p = self.p + 1
    local name = 'P' .. self.p
    local parts = { sc(pts[1][1]) .. ',' .. sc(pts[1][2]) }
    for i = 2, #pts do
        parts[#parts + 1] = 'LineTo ' .. sc(pts[i][1]) .. ',' .. sc(pts[i][2])
    end
    parts[#parts + 1] = 'ClosePath 1'
    self.opts[name] = table.concat(parts, ' | ')
    return 'Path ' .. name
end

-- Open polyline path (not closed). Returns the Shape definition prefix.
function Builder:openPathOpt(pts)
    self.p = self.p + 1
    local name = 'OP' .. self.p
    local parts = { sc(pts[1][1]) .. ',' .. sc(pts[1][2]) }
    for i = 2, #pts do
        parts[#parts + 1] = 'LineTo ' .. sc(pts[i][1]) .. ',' .. sc(pts[i][2])
    end
    self.opts[name] = table.concat(parts, ' | ')
    return 'Path ' .. name
end

function Builder:poly(pts, mods)
    self:add(self:pathOpt(pts), mods)
end

function Builder:open(pts, mods)
    self:add(self:openPathOpt(pts), mods)
end

function Builder:rect(x, y, w, h, r, mods)
    local def = 'Rectangle ' .. sc(x) .. ',' .. sc(y) .. ',' .. sc(w) .. ',' .. sc(h)
    if r and r > 0 then def = def .. ',' .. sc(r) end
    self:add(def, mods)
end

function Builder:ellipse(cx, cy, rx, ry, mods)
    if ry == nil then ry = rx end
    self:add('Ellipse ' .. sc(cx) .. ',' .. sc(cy) .. ',' .. sc(rx) .. ',' .. sc(ry), mods)
end

function Builder:circle(cx, cy, r, mods)
    self:ellipse(cx, cy, r, r, mods)
end

function Builder:line(x1, y1, x2, y2, mods)
    self:add('Line ' .. sc(x1) .. ',' .. sc(y1) .. ',' .. sc(x2) .. ',' .. sc(y2), mods)
end

function Builder:commit()
    -- Named paths and gradients must exist before a Shape option references
    -- them, because every !SetOption re-parses the affected meter.
    for key, value in pairs(self.opts) do
        SKIN:Bang('!SetOption', self.name, key, value)
    end
    for i = 1, self.n do
        SKIN:Bang('!SetOption', self.name, 'Shape' .. i, self.items[i])
    end
end

-- Common modifier strings ---------------------------------------------------

local function fillOnly(c)
    return 'Fill Color ' .. col(c) .. ' | StrokeWidth 0'
end

local function outlined(c, scolor, w)
    return 'Fill Color ' .. col(c) .. ' | StrokeWidth ' .. sc(w, 2) .. ' | Stroke Color ' .. col(scolor)
end

local function strokeOnly(c, w)
    return 'Fill Color 0,0,0,0 | StrokeWidth ' .. sc(w, 2) .. ' | Stroke Color ' .. col(c)
end

local function withCaps(mods, cap)
    return mods .. ' | StrokeStartCap ' .. cap .. ' | StrokeEndCap ' .. cap
end

local function steelGrad(B, pal, angle)
    return B:lin(angle or 225, metalStops(pal))
end

local function setOpt(meter, key, value)
    SKIN:Bang('!SetOption', meter, key, value)
end

local function hideMeter(meter)
    SKIN:Bang('!HideMeter', meter)
end

local function showMeter(meter)
    SKIN:Bang('!ShowMeter', meter)
end

-- String meter styling. X/Y are the anchor point (CenterCenter by default).
local function styleText(meter, text, x, y, px, o)
    o = o or {}
    if text ~= nil then setOpt(meter, 'Text', text) end
    setOpt(meter, 'X', tostring(math.floor(x + 0.5)))
    setOpt(meter, 'Y', tostring(math.floor(y + 0.5)))
    setOpt(meter, 'FontFace', o.font or 'Segoe UI')
    setOpt(meter, 'FontSize', fmt(px * S * 0.75, 2))
    setOpt(meter, 'FontWeight', tostring(o.weight or 400))
    setOpt(meter, 'FontColor', col(o.color or WHITE))
    setOpt(meter, 'StringAlign', o.align or 'CenterCenter')
    showMeter(meter)
end

local function hideText(meter)
    hideMeter(meter)
end

-- ===========================================================================
--  4. Dynamic primitives (hands, gauges, balance wheel)
-- ===========================================================================

-- A primitive is local to an origin (ox, oy in scaled pixels):
--   { kind='poly',    pts={{x,y},...}, mods='...' }
--   { kind='ellipse', x=, y=, rx=, ry=, mods='...' }
--   { kind='line',    x1=, y1=, x2=, y2=, mods='...' }
-- Local +y is down, local -y is up (12 o'clock); angle is clockwise degrees.

local function rotXY(lx, ly, angle, ox, oy)
    local a = math.rad(angle)
    local c, s = math.cos(a), math.sin(a)
    return ox + (lx * c - ly * s) * S, oy + (lx * s + ly * c) * S
end

local function dynPathLocal(pts, angle, ox, oy, closed)
    local parts = {}
    for i = 1, #pts do
        local x, y = rotXY(pts[i][1], pts[i][2], angle, ox, oy)
        if i == 1 then
            parts[#parts + 1] = fmt(x, 2) .. ',' .. fmt(y, 2)
        else
            parts[#parts + 1] = 'LineTo ' .. fmt(x, 2) .. ',' .. fmt(y, 2)
        end
    end
    if closed then parts[#parts + 1] = 'ClosePath 1' end
    return table.concat(parts, ' | ')
end

local function dynGeomLocal(p, angle, ox, oy)
    if p.kind == 'ellipse' then
        local x, y = rotXY(p.x, p.y, angle, ox, oy)
        return 'Ellipse ' .. fmt(x, 2) .. ',' .. fmt(y, 2) .. ',' .. sc(p.rx) .. ',' .. sc(p.ry or p.rx) .. ' | ' .. p.mods
    elseif p.kind == 'line' then
        local x1, y1 = rotXY(p.x1, p.y1, angle, ox, oy)
        local x2, y2 = rotXY(p.x2, p.y2, angle, ox, oy)
        return 'Line ' .. fmt(x1, 2) .. ',' .. fmt(y1, 2) .. ',' .. fmt(x2, 2) .. ',' .. fmt(y2, 2) .. ' | ' .. p.mods
    end
    return ''
end

local function initDynamic(meter, prims, ox, oy)
    showMeter(meter)
    -- paths first, shapes second (a Shape referencing a missing path is dropped)
    for i = 1, #prims do
        if prims[i].kind == 'poly' then
            SKIN:Bang('!SetOption', meter, 'P' .. i, dynPathLocal(prims[i].pts, 0, ox, oy, true))
        end
    end
    for i = 1, #prims do
        local p = prims[i]
        local shapeName = 'Shape' .. (i + 1)   -- slot 1 stays the dummy
        if p.kind == 'poly' then
            SKIN:Bang('!SetOption', meter, shapeName, 'Path P' .. i .. ' | ' .. p.mods)
        else
            SKIN:Bang('!SetOption', meter, shapeName, dynGeomLocal(p, 0, ox, oy))
        end
    end
    SKIN:Bang('!UpdateMeter', meter)
end

local function updateDynamic(meter, prims, angle, ox, oy)
    for i = 1, #prims do
        local p = prims[i]
        if p.kind == 'poly' then
            setOpt(meter, 'P' .. i, dynPathLocal(p.pts, angle, ox, oy, true))
        else
            setOpt(meter, 'Shape' .. (i + 1), dynGeomLocal(p, angle, ox, oy))
        end
    end
    SKIN:Bang('!UpdateMeter', meter)
end

-- Primitive constructors -----------------------------------------------------
local function P(pts, mods) return { kind = 'poly', pts = pts, mods = mods } end
local function E(x, y, rx, ry, mods)
    if ry == nil then ry = rx end
    return { kind = 'ellipse', x = x, y = y, rx = rx, ry = ry, mods = mods }
end
local function L(x1, y1, x2, y2, mods)
    return { kind = 'line', x1 = x1, y1 = y1, x2 = x2, y2 = y2, mods = mods }
end

local function mirrorPts(pts)
    local out = {}
    for i = 1, #pts do out[i] = { -pts[i][1], pts[i][2] } end
    return out
end

-- A closed polygon rotated around (CX, CY) is used for static markers.
local function rotPoly(pts, angle)
    local out = {}
    for i = 1, #pts do
        local a = math.rad(angle)
        local c, s = math.cos(a), math.sin(a)
        out[i] = { OX + (pts[i][1] * c - pts[i][2] * s) * S, OY + (pts[i][1] * s + pts[i][2] * c) * S }
    end
    return out
end

-- ===========================================================================
--  5. Shared watch components
-- ===========================================================================

local function buildShadow(shadowR)
    -- Builder primitives take virtual coordinates and scale them internally,
    -- so the shadow is authored around the virtual centre (200, 200).
    local B = Builder.new('MeterShadow')
    local halo = B:rad({ 0, 0, 0, 0, shadowR, shadowR }, {
        { A(BLACK, 165), 0.74 },
        { A(BLACK, 95),  0.87 },
        { A(BLACK, 0),   1.00 },
    })
    B:circle(203, 207, shadowR, halo .. ' | StrokeWidth 0')
    local contact = B:rad({ 0, 0, 0, 0, shadowR - 5, shadowR - 5 }, {
        { A(BLACK, 205), 0.80 },
        { A(BLACK, 105), 0.92 },
        { A(BLACK, 0),   1.00 },
    })
    B:circle(201, 204, shadowR - 5, contact .. ' | StrokeWidth 0')
    B:commit()
end

-- Round metal case body: gradient disc + rim highlight + brushed rings.
local function roundCaseBase(B, r, pal)
    -- virtual coordinates; Builder scales position and radii by S
    B:circle(200, 200, r, steelGrad(B, pal, 225) .. ' | StrokeWidth 0')
    B:circle(200, 200, r - 0.9, strokeOnly(A(pal.hi, 165), 1.3))
    B:circle(200, 200, r - 4.0, strokeOnly(A(BLACK, 55), 2.0))
    for i = 1, 7 do
        local rr = r - 5.4 - i * 1.25
        local tone = (i % 2 == 0) and A(pal.hi, 18) or A(BLACK, 22)
        B:circle(200, 200, rr, strokeOnly(tone, 0.55))
    end
end

-- A ridged crown at 3 o'clock. bodyX/bodyY describe the crown body.
local function ridgedCrown(B, x, y, w, h, r, pal, vertical)
    local g = steelGrad(B, pal, vertical and 270 or 225)
    B:rect(x - 9, y + h * 0.28, 12, h * 0.44, 2.5, fillOnly(pal.mid) .. '', nil)
    B:rect(x, y, w, h, r, g .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(pal.deep, 210)))
    local n = 5
    for i = 1, n do
        local tx = x + w * i / (n + 1)
        B:line(tx, y + 2.2, tx, y + h - 2.2, strokeOnly(A(pal.deep, 150), 0.85) .. ' | StrokeStartCap Round | StrokeEndCap Round')
        B:line(tx + 0.9, y + 2.6, tx + 0.9, y + h - 2.6, strokeOnly(A(pal.hi, 105), 0.55) .. ' | StrokeStartCap Round | StrokeEndCap Round')
    end
    B:rect(x + 1.2, y + 1.4, w - 2.4, h * 0.28, r * 0.5, 'Fill Color 255,255,255,26 | StrokeWidth 0')
end

local function crownGuards(B, x, y, pal)
    local g = steelGrad(B, pal, 225)
    B:rect(x, y - 25, 14, 11, 4, g .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(pal.deep, 200)))
    B:rect(x, y + 14, 14, 11, 4, g .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(pal.deep, 200)))
end

-- Applied lume materials -----------------------------------------------------
local LUME_COOL = {
    core  = C(228, 247, 255),
    light = C(169, 224, 247),
    edge  = C(84, 157, 194),
    glow  = C(120, 210, 255),
}

local LUME_RACING = {
    core  = C(238, 248, 225),
    light = C(191, 226, 173),
    edge  = C(101, 152, 100),
    glow  = C(170, 235, 150),
}

local LUME_WARM = {
    core  = C(255, 243, 222),
    light = C(241, 209, 168),
    edge  = C(173, 124, 82),
    glow  = C(255, 220, 160),
}

-- ===========================================================================
--  6. VARIANT 1 -- Diver Classic
-- ===========================================================================

local function buildDiverHands()
    local st = STEEL
    local lm = LUME_COOL
    local edge = C(14, 20, 28, 225)
    local hour = {
        -- tail
        P({ {-4.0, 1}, {-4.6, 13}, {-1.8, 16.5}, {1.8, 16.5}, {4.6, 13}, {4.0, 1} },
            outlined(st.dark, edge, 0.8)),
        -- shaft
        P({ {-3.1, -4}, {-3.6, -52}, {-2.2, -58}, {2.2, -58}, {3.6, -52}, {3.1, -4} },
            outlined(st.light, edge, 0.8)),
        P({ {-2.2, -9}, {-0.8, -9}, {-0.9, -52}, {-2.5, -50} }, fillOnly(A(st.hi, 205))),
        P({ {1.2, -9}, {2.4, -9}, {2.7, -50}, {1.4, -53} }, fillOnly(A(st.dark, 120))),
        -- lume strip below the ring
        P({ {-1.5, -28.5}, {-1.5, -8}, {1.5, -8}, {1.5, -28.5} }, fillOnly(lm.core)),
        -- Mercedes ring (shadow, steel, lume)
        E(0.6, -40.6, 11.2, 11.2, strokeOnly(A(BLACK, 150), 4.6)),
        E(0, -41, 10.8, 10.8, strokeOnly(st.hi, 3.9)),
        E(0, -41, 10.8, 10.8, strokeOnly(st.mid, 0.7)),
        E(0, -41, 10.8, 10.8, strokeOnly(lm.light, 1.55)),
        -- tip spear
        P({ {0, -68}, {8.4, -52.6}, {5.0, -48.8}, {0, -50.2}, {-5.0, -48.8}, {-8.4, -52.6} },
            outlined(st.hi, edge, 0.8)),
        P({ {0, -65.2}, {4.4, -53.8}, {0, -54.8}, {-4.4, -53.8} }, fillOnly(lm.core)),
        E(-3.6, -54.4, 1.1, 0.7, fillOnly(A(lm.core, 200))),
    }

    local minute = {
        P({ {-2.5, 1}, {-2.8, 13}, {0, 16.5}, {2.8, 13}, {2.5, 1} },
            outlined(st.dark, edge, 0.8)),
        P({ {-2.9, -3}, {-4.5, -51}, {-3.3, -61}, {0, -98}, {3.3, -61}, {4.5, -51}, {2.9, -3} },
            outlined(st.light, edge, 0.8)),
        P({ {-3.5, -50}, {-1.5, -55}, {-1.4, -10}, {-2.6, -10} }, fillOnly(A(st.hi, 195))),
        P({ {1.4, -10}, {2.6, -10}, {3.5, -50}, {1.6, -56} }, fillOnly(A(st.dark, 115))),
        P({ {-1.65, -7}, {-2.15, -51}, {-1.15, -62}, {0, -86}, {1.15, -62}, {2.15, -51}, {1.65, -7} },
            fillOnly(lm.core)),
        P({ {0, -86}, {0.6, -64}, {0, -56}, {-0.6, -64} }, fillOnly(A(lm.core, 235))),
        E(-2.9, -46, 0.9, 5.5, fillOnly(A(lm.light, 120))),
    }

    local second = {
        -- counterweight
        L(0, 12, 0, 32, withCaps(strokeOnly(A(BLACK, 150), 4.4), 'Round')),
        L(0, 12, 0, 32, withCaps(strokeOnly(st.light, 3.0), 'Round')),
        E(0, 32, 4.0, 4.0, outlined(st.hi, edge, 0.8)),
        -- needle
        L(0, -4, 0, -100, withCaps(strokeOnly(A(BLACK, 150), 2.7), 'Round')),
        L(0, -4, 0, -100, withCaps(strokeOnly(st.hi, 1.35), 'Round')),
        -- lollipop
        E(0.5, -62.5, 7.3, 7.3, outlined(A(BLACK, 140), A(BLACK, 140), 0.6)),
        E(0, -63, 6.8, 6.8, outlined(st.hi, edge, 0.85)),
        E(0, -63, 4.5, 4.5, outlined(lm.core, lm.edge, 0.7)),
        E(-1.3, -64.4, 1.3, 1.1, fillOnly(A(WHITE, 190))),
        -- hub
        E(0.4, 0.8, 5.6, 5.6, fillOnly(A(BLACK, 140))),
        E(0, 0, 5.2, 5.2, outlined(st.hi, edge, 0.9)),
        E(0, 0, 2.5, 2.5, outlined(st.mid, A(BLACK, 170), 0.6)),
        E(-1.6, -1.7, 1.1, 1.1, fillOnly(A(WHITE, 190))),
    }

    return hour, minute, second
end

local function buildDiver()
    local st = STEEL
    buildShadow(186)

    -- ------------------------------------------------------------------ CASE
    local B = Builder.new('MeterCase')
    -- Crown sits behind the case edge
    crownGuards(B, 200 + 148, 200, st)
    ridgedCrown(B, 200 + 166, 200 - 15, 15, 30, 5, st, true)

    roundCaseBase(B, 160, st)

    -- Bezel chamfer and ceramic insert
    B:circle(200, 200, 154.5, steelGrad(B, st, 225) .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(A(st.deep, 220)))
    local ceramic = B:rad({ -34, -42, 0, 0, 172, 172 }, {
        { C(64, 70, 79), 0.00 },
        { C(34, 38, 44), 0.30 },
        { C(15, 17, 20), 0.62 },
        { C(5, 6, 7), 1.00 },
    })
    B:circle(200, 200, 150.6, ceramic .. ' | StrokeWidth 0')
    B:circle(200, 200, 149.9, strokeOnly(A(WHITE, 58), 0.8))
    B:circle(200, 200, 147.4, strokeOnly(A(BLACK, 125), 1.8))
    B:circle(200, 200, 143.8, strokeOnly(A(WHITE, 20), 0.6))

    -- Gloss on the ceramic
    B:open(arcPts(200, 200, 146.2, -72, -18, 4), withCaps(strokeOnly(A(WHITE, 42), 2.2), 'Round'))
    B:open(arcPts(200, 200, 142.6, 128, 164, 4), withCaps(strokeOnly(A(WHITE, 18), 1.4), 'Round'))

    -- 60-minute bezel scale
    for m = 0, 59 do
        local a = m * 6
        local major = (m % 5 == 0)
        local r1, r2 = (major and 140.4 or 144.2), 148.8
        local x1, y1 = polar(200, 200, r1, a)
        local x2, y2 = polar(200, 200, r2, a)
        local tone = major and C(238, 243, 247, 240) or C(215, 223, 230, 150)
        B:line(x1, y1, x2, y2, withCaps(strokeOnly(tone, major and 1.85 or 0.65), 'Round'))
    end

    -- 12 o'clock lume pip (steel frame + luminous triangle)
    B:poly({ {200, 49.2}, {190.6, 66.8}, {209.4, 66.8} }, outlined(st.hi, A(st.deep, 220), 1.1))
    B:poly({ {200, 53.2}, {193.8, 65.0}, {206.2, 65.0} }, fillOnly(LUME_COOL.light))
    B:poly({ {200, 55.4}, {196.2, 63.4}, {203.8, 63.4} }, fillOnly(LUME_COOL.core))

    -- Inner steel chamfer around the dial
    B:circle(200, 200, 112.8, steelGrad(B, st, 225) .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 220)))
    B:circle(200, 200, 110.6, strokeOnly(A(WHITE, 70), 0.8))
    B:commit()

    -- ------------------------------------------------------------------ DIAL
    local D = Builder.new('MeterDial')
    local deepBlue = D:rad({ -22, -28, 0, 0, 156, 156 }, {
        { C(34, 86, 138), 0.00 },
        { C(19, 61, 105), 0.32 },
        { C(9, 34, 64), 0.68 },
        { C(3, 13, 28), 1.00 },
    })
    D:circle(200, 200, 108.2, deepBlue .. ' | StrokeWidth 0')
    D:circle(200, 200, 107.6, strokeOnly(A(BLACK, 115), 2.2))
    -- fine sunray brushing
    for i = 0, 71 do
        local a = i * 5 + 0.5
        local x1, y1 = polar(200, 200, 24, a)
        local x2, y2 = polar(200, 200, 105.8, a)
        local tone = (i % 2 == 0) and A(C(154, 208, 255), 11) or A(BLACK, 12)
        D:line(x1, y1, x2, y2, strokeOnly(tone, 0.8))
    end
    local vignette = D:rad({ 0, 0, 0, 0, 108.2, 108.2 }, {
        { A(BLACK, 0),   0.52 },
        { A(BLACK, 38),  0.80 },
        { A(BLACK, 125), 1.00 },
    })
    D:circle(200, 200, 108.2, vignette .. ' | StrokeWidth 0')
    -- soft pool of light in the centre
    local pool = D:rad({ -10, -14, 0, 0, 74, 74 }, {
        { A(C(106, 176, 236), 40), 0.00 },
        { A(C(86, 156, 220), 14),  0.55 },
        { A(C(86, 156, 220), 0),   1.00 },
    })
    D:circle(200, 200, 74, pool .. ' | StrokeWidth 0')
    D:commit()

    -- --------------------------------------------------------------- DETAILS
    local T = Builder.new('MeterDetails')
    local ivory = C(228, 236, 242)

    -- Minute track on the flange (R 101..106.5)
    for m = 0, 59 do
        local a = m * 6
        local major = (m % 5 == 0)
        local x1, y1 = polar(200, 200, major and 100.4 or 103.0, a)
        local x2, y2 = polar(200, 200, 106.4, a)
        local tone = major and A(ivory, 235) or A(ivory, 125)
        T:line(x1, y1, x2, y2, withCaps(strokeOnly(tone, major and 1.35 or 0.55), 'Round'))
    end

    -- Luminous applied markers
    local lumeRound = T:rad({ 0, 0, 0, 0, 5.0, 5.0 }, {
        { LUME_COOL.core,  0.00 },
        { LUME_COOL.light, 0.52 },
        { LUME_COOL.edge,  1.00 },
    })
    local frameFill = T:lin(225, {
        { st.hi, 0.00 }, { st.mid, 0.48 }, { st.dark, 0.72 }, { st.light, 1.00 },
    })
    local square = { [3] = true, [6] = true, [9] = true, [12] = true }
    for h = 1, 12 do
        if not square[h] then
            local a = h * 30
            local x, y = polar(200, 200, 94.5, a)
            T:circle(x + 0.8, y + 1.0, 6.2, fillOnly(A(BLACK, 145)))
            T:circle(x, y, 6.1, frameFill .. ' | StrokeWidth ' .. sc(0.85) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
            T:circle(x, y, 4.5, lumeRound .. ' | StrokeWidth ' .. sc(0.7) .. ' | Stroke Color ' .. col(A(C(18, 70, 104), 210)))
            T:ellipse(x - 1.3, y - 1.5, 1.5, 1.2, fillOnly(A(WHITE, 130)))
        end
    end

    -- 12 o'clock luminous triangle
    T:poly({ {200.8, 100.2}, {209.8, 82.2}, {191.0, 82.2} }, fillOnly(A(BLACK, 145)))
    T:poly({ {200, 99.0}, {209.0, 81.0}, {191.0, 81.0} }, frameFill .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
    T:poly({ {200, 95.4}, {205.6, 83.4}, {194.4, 83.4} }, fillOnly(LUME_COOL.light))
    T:poly({ {200, 92.6}, {203.5, 84.6}, {196.5, 84.6} }, fillOnly(LUME_COOL.core))

    -- 6 o'clock luminous baton
    T:rect(200 - 5.0 + 0.8, 280.0 + 1.0, 10.0, 22.0, 2.6, fillOnly(A(BLACK, 145)))
    T:rect(200 - 5.0, 280.0, 10.0, 22.0, 2.6, frameFill .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
    T:rect(200 - 3.3, 282.0, 6.6, 18.0, 1.7, fillOnly(LUME_COOL.light) .. ' | StrokeWidth ' .. sc(0.6) .. ' | Stroke Color ' .. col(A(C(18, 70, 104), 200)))
    T:rect(200 - 1.5, 283.4, 3.0, 15.2, 1.2, fillOnly(LUME_COOL.core))

    -- 9 o'clock luminous baton
    T:rect(98.8 + 0.8, 200 - 5.0 + 1.0, 22.0, 10.0, 2.6, fillOnly(A(BLACK, 145)))
    T:rect(98.8, 200 - 5.0, 22.0, 10.0, 2.6, frameFill .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
    T:rect(100.8, 200 - 3.3, 18.0, 6.6, 1.7, fillOnly(LUME_COOL.light) .. ' | StrokeWidth ' .. sc(0.6) .. ' | Stroke Color ' .. col(A(C(18, 70, 104), 200)))
    T:rect(102.2, 200 - 1.5, 15.2, 3.0, 1.2, fillOnly(LUME_COOL.core))

    -- Date window under the cyclops (centre 273, 200)
    local dateCX, dateCY = 200 + 73, 200
    local flange = T:lin(225, {
        { A(st.hi, 240), 0.0 }, { A(st.mid, 240), 0.45 }, { A(st.dark, 240), 0.7 }, { A(st.low, 240), 1.0 },
    })
    T:rect(dateCX - 18.6 + 0.8, dateCY - 14.6 + 1.1, 37.2, 29.2, 5.0, fillOnly(A(BLACK, 150)))
    T:rect(dateCX - 18.6, dateCY - 14.6, 37.2, 29.2, 5.0, flange .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(A(st.deep, 230)))
    local ivoryDisc = T:lin(270, { { C(255, 255, 252), 0.0 }, { C(226, 231, 235), 0.55 }, { C(190, 198, 205), 1.0 } })
    T:rect(dateCX - 15.2, dateCY - 11.4, 30.4, 22.8, 2.8, ivoryDisc .. ' | StrokeWidth ' .. sc(1.1) .. ' | Stroke Color ' .. col(A(C(10, 22, 34), 230)))
    T:line(dateCX - 12.2, dateCY - 9.2, dateCX + 12.2, dateCY - 9.2, withCaps(strokeOnly(A(BLACK, 70), 1.2), 'Round'))
    T:commit()

    -- --------------------------------------------------------------- CRYSTAL
    local G = Builder.new('MeterCrystal')
    local glass = G:rad({ -34, -44, 0, 0, 150, 150 }, {
        { A(WHITE, 34), 0.00 },
        { A(WHITE, 12), 0.34 },
        { A(WHITE, 0),  0.62 },
    })
    G:circle(200, 200, 108.2, glass .. ' | StrokeWidth 0')
    -- sweeping reflections
    G:open(arcPts(200, 200, 93.0, -68, -20, 4), withCaps(strokeOnly(A(WHITE, 44), 5.2), 'Round'))
    G:open(arcPts(200, 200, 84.0, -55, -36, 4), withCaps(strokeOnly(A(WHITE, 26), 2.0), 'Round'))
    G:open(arcPts(200, 200, 97.0, 110, 150, 4), withCaps(strokeOnly(A(WHITE, 16), 2.6), 'Round'))
    G:circle(200, 200, 108.0, strokeOnly(A(WHITE, 48), 1.1))

    -- Cyclops magnifier over the date
    local lens = G:rad({ -6.5, -7.5, 0, 0, 25, 25 }, {
        { A(WHITE, 52), 0.00 },
        { A(WHITE, 16), 0.45 },
        { A(WHITE, 0),  0.85 },
    })
    G:circle(dateCX + 0.6, dateCY + 0.9, 20.8, fillOnly(A(BLACK, 48)))
    G:circle(dateCX, dateCY, 20.8, lens .. ' | StrokeWidth ' .. sc(1.25) .. ' | Stroke Color ' .. col(A(WHITE, 92)))
    G:open(arcPts(dateCX, dateCY, 18.2, -128, -42, 5), withCaps(strokeOnly(A(WHITE, 112), 2.3), 'Round'))
    G:open(arcPts(dateCX, dateCY, 18.6, 62, 112, 5), withCaps(strokeOnly(A(WHITE, 42), 1.5), 'Round'))
    G:circle(dateCX, dateCY, 15.6, strokeOnly(A(C(170, 220, 250), 42), 0.8))
    G:commit()

    -- ------------------------------------------------------------------ TEXT
    styleText('MeterBrand', 'L U X U R Y   W A T C H', OX, OY - 42 * S, 6.4, { color = C(226, 238, 248, 215), weight = 500 })
    styleText('MeterModel', 'DIVER  300M', OX, OY - 33 * S, 5.2, { color = C(176, 208, 236, 170), weight = 400 })
    styleText('MeterCity', CITY, OX, OY + 38 * S, 5.8, { color = C(228, 240, 250, 210), weight = 500 })
    styleText('MeterDate', nil, OX + 73 * S, OY, 12.4, { color = C(10, 22, 36), weight = 700, font = 'Segoe UI' })

    return buildDiverHands()
end

-- ===========================================================================
--  7. VARIANT 2 -- Octagonal Steel
-- ===========================================================================

local function octPts(cx, cy, r, rot)
    local pts = {}
    for i = 0, 7 do
        local x, y = polar(cx, cy, r, (rot or 22.5) + i * 45)
        pts[#pts + 1] = { x, y }
    end
    return pts
end

local function hexPts(cx, cy, r, rot)
    local pts = {}
    for i = 0, 5 do
        local x, y = polar(cx, cy, r, (rot or 0) + i * 60)
        pts[#pts + 1] = { x, y }
    end
    return pts
end

-- Chamfered bar centred on the 12 o'clock axis (local units, -y = up).
local function barPts(halfW, rTop, rBot, chamfer)
    local c = chamfer or 0
    return {
        { -halfW, -rBot }, { -halfW, -rTop + c }, { -halfW + c, -rTop },
        { halfW - c, -rTop }, { halfW, -rTop + c }, { halfW, -rBot },
    }
end

local function shiftPtsX(pts, dx)
    local out = {}
    for i = 1, #pts do out[i] = { pts[i][1] + dx, pts[i][2] } end
    return out
end

local function buildOctagonHands()
    local st = STEEL
    local lm = LUME_COOL
    local edge = C(10, 14, 20, 230)
    local hour = {
        P({ { -2.6, 1 }, { -3.3, 14 }, { 0, 18.5 }, { 3.3, 14 }, { 2.6, 1 } }, outlined(st.dark, edge, 0.8)),
        P({ { -4.7, -6 }, { -4.3, -57 }, { 4.3, -57 }, { 4.7, -6 } }, outlined(st.light, edge, 0.9)),
        P({ { -4.7, -6 }, { -4.3, -57 }, { -1.2, -57 }, { -1.6, -4 } }, fillOnly(A(st.hi, 225))),
        P({ { 1.5, -3 }, { 1.2, -57 }, { 4.3, -57 }, { 4.7, -6 } }, fillOnly(A(st.dark, 165))),
        P({ { -1.95, -12 }, { -1.75, -51 }, { 1.75, -51 }, { 1.95, -12 } }, fillOnly(lm.core)),
        P({ { -1.95, -12 }, { -1.75, -51 }, { 0, -51 }, { 0, -12 } }, fillOnly(A(lm.light, 170))),
    }
    local minute = {
        P({ { -2.2, 1 }, { -2.7, 13 }, { 0, 17.5 }, { 2.7, 13 }, { 2.2, 1 } }, outlined(st.dark, edge, 0.8)),
        P({ { -3.7, -6 }, { -3.0, -84 }, { 0, -101 }, { 3.0, -84 }, { 3.7, -6 } }, outlined(st.light, edge, 0.9)),
        P({ { -3.7, -6 }, { -3.0, -84 }, { -0.8, -99 }, { -1.1, -4 } }, fillOnly(A(st.hi, 225))),
        P({ { 1.0, -3 }, { 0.8, -99 }, { 3.0, -84 }, { 3.7, -6 } }, fillOnly(A(st.dark, 165))),
        P({ { -1.4, -13 }, { -1.2, -80 }, { 0, -92 }, { 1.2, -80 }, { 1.4, -13 } }, fillOnly(lm.core)),
        P({ { -1.4, -13 }, { -1.2, -80 }, { 0, -92 }, { 0, -13 } }, fillOnly(A(lm.light, 170))),
    }
    local second = {
        L(0, 14, 0, -100, withCaps(strokeOnly(A(BLACK, 150), 2.5), 'Round')),
        L(0, 14, 0, -100, withCaps(strokeOnly(C(236, 241, 246), 1.2), 'Round')),
        P({ { 0, -90 }, { 3.3, -101 }, { 0, -112 }, { -3.3, -101 } }, outlined(C(236, 241, 246), edge, 0.7)),
        P({ { 0, -94.5 }, { 1.5, -101 }, { 0, -107 }, { -1.5, -101 } }, fillOnly(lm.core)),
        E(0, 24, 4.3, 4.3, outlined(st.hi, edge, 0.8)),
        E(0.35, 0.7, 5.5, 5.5, fillOnly(A(BLACK, 140))),
        E(0, 0, 5.1, 5.1, outlined(st.hi, edge, 0.9)),
        E(0, 0, 2.4, 2.4, outlined(st.mid, A(BLACK, 170), 0.6)),
        E(-1.4, -1.6, 1.0, 1.0, fillOnly(A(WHITE, 180))),
    }
    return hour, minute, second
end

local function buildOctagon()
    local st = STEEL
    buildShadow(192)

    -- ------------------------------------------------------------------ CASE
    local B = Builder.new('MeterCase')
    crownGuards(B, 200 + 147, 200, st)
    ridgedCrown(B, 200 + 164, 200 - 15, 15, 30, 5, st, true)

    -- round mid-case peeking out behind the octagonal bezel
    B:circle(200, 200, 163.5, steelGrad(B, st, 225) .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
    B:circle(200, 200, 162.4, strokeOnly(A(st.hi, 120), 0.9))

    -- outer octagon flank
    local flank = B:lin(225, {
        { st.deep, 0.0 }, { st.mid, 0.22 }, { st.hi, 0.46 }, { st.mid, 0.66 }, { st.dark, 0.84 }, { st.low, 1.0 },
    })
    B:poly(octPts(200, 200, 167, 22.5), flank .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(A(st.deep, 235)))

    -- brushed bezel top face
    local top = B:lin(225, {
        { st.hi, 0.00 }, { st.light, 0.14 }, { st.mid, 0.34 }, { st.dark, 0.50 },
        { st.low, 0.67 }, { st.hi, 0.84 }, { st.light, 1.00 },
    })
    B:poly(octPts(200, 200, 157, 22.5), top .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.hi, 150)))

    -- inner bevel + dark seat for the dial
    local bevel = B:lin(225, {
        { st.deep, 0.0 }, { st.mid, 0.28 }, { st.hi, 0.52 }, { st.mid, 0.76 }, { st.deep, 1.0 },
    })
    B:poly(octPts(200, 200, 143.5, 22.5), bevel .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 230)))
    B:circle(200, 200, 134.6, fillOnly(C(12, 14, 18)) .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(st.hi, 70)))

    -- brushed hairline texture across the bezel face (skipping the screw heads)
    for i = 0, 71 do
        local k = i % 9
        if k ~= 0 and k ~= 1 and k ~= 8 then
            local a = i * 5
            -- radial distance to an octagon's edge along direction a
            local delta = ((a + 22.5) % 45) - 22.5
            local c = math.cos(math.rad(22.5)) / math.cos(math.rad(delta))
            local rin = 143.5 * c
            if rin < 134.6 then rin = 134.6 end
            local r1, r2 = rin + 1.0, 157.0 * c - 1.8
            if r2 - r1 > 2 then
                local x1, y1 = polar(200, 200, r1, a)
                local x2, y2 = polar(200, 200, r2, a)
                local tone = (i % 2 == 0) and A(WHITE, 24) or A(BLACK, 28)
                B:line(x1, y1, x2, y2, strokeOnly(tone, 0.8))
            end
        end
    end

    -- 8 hex screws on the bezel
    local screwFill = B:rad({ -0.8, -1.0, 0, 0, 6.4, 6.4 }, {
        { C(252, 254, 255), 0.00 }, { C(176, 184, 194), 0.42 }, { C(74, 80, 90), 0.82 }, { C(38, 42, 50), 1.00 },
    })
    for k = 0, 7 do
        local sx, sy = polar(200, 200, 150.4, k * 45)
        B:circle(sx + 0.8, sy + 1.1, 5.7, fillOnly(A(BLACK, 130)))
        B:circle(sx, sy, 5.6, screwFill .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(st.deep, 235)))
        B:circle(sx, sy, 4.7, strokeOnly(A(st.deep, 90), 0.5))
        local rot = (k % 2 == 0) and 12 or 40
        local hp = hexPts(sx, sy, 3.05, rot)
        B:poly(hp, fillOnly(C(20, 23, 28)) .. ' | StrokeWidth ' .. sc(0.6) .. ' | Stroke Color ' .. col(A(st.hi, 95)))
        B:poly({
            { hp[4][1] - 0.25, hp[4][2] - 0.15 }, { hp[5][1] - 0.3, hp[5][2] - 0.2 },
            { hp[6][1] - 0.2, hp[6][2] - 0.25 }, { hp[1][1] - 0.2, hp[1][2] - 0.25 },
        }, fillOnly(A(WHITE, 24)))
    end
    B:commit()

    -- ------------------------------------------------------------------ DIAL
    local D = Builder.new('MeterDial')
    local base = D:rad({ -26, -32, 0, 0, 150, 150 }, {
        { C(52, 60, 74), 0.00 }, { C(30, 36, 46), 0.35 }, { C(15, 18, 24), 0.70 }, { C(6, 8, 11), 1.00 },
    })
    D:circle(200, 200, 113.8, steelGrad(D, st, 225) .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
    D:circle(200, 200, 111.4, base .. ' | StrokeWidth 0')

    -- waffle / tapisserie grid, clipped to the inner dial disc (radius 104)
    local clipR, step = 104.0, 7.4
    for j = -14, 14 do
        local off = j * step
        local half = math.sqrt(math.max(0, clipR * clipR - off * off))
        if half > 1.5 then
            D:line(200 - half, 200 + off, 200 + half, 200 + off, strokeOnly(A(BLACK, 175), 1.3))
            D:line(200 - half, 200 + off + 0.95, 200 + half, 200 + off + 0.95, strokeOnly(A(C(196, 212, 232), 30), 0.6))
            D:line(200 + off, 200 - half, 200 + off, 200 + half, strokeOnly(A(BLACK, 175), 1.3))
            D:line(200 + off + 0.95, 200 - half, 200 + off + 0.95, 200 + half, strokeOnly(A(C(196, 212, 232), 30), 0.6))
        end
    end
    -- chapter ring (annulus painted with a thick stroke) hides the grid ends
    D:circle(200, 200, 107.65, strokeOnly(C(13, 15, 20), 7.3))
    D:circle(200, 200, 104.0, strokeOnly(A(BLACK, 200), 1.2))
    D:circle(200, 200, 103.2, strokeOnly(A(C(170, 190, 215), 40), 0.6))
    D:circle(200, 200, 111.1, strokeOnly(A(C(170, 190, 215), 46), 0.7))

    local vig = D:rad({ 0, 0, 0, 0, 111.4, 111.4 }, {
        { A(BLACK, 0), 0.55 }, { A(BLACK, 40), 0.82 }, { A(BLACK, 130), 1.00 },
    })
    D:circle(200, 200, 111.4, vig .. ' | StrokeWidth 0')
    local pool = D:rad({ -12, -16, 0, 0, 78, 78 }, {
        { A(C(120, 160, 215), 42), 0.00 }, { A(C(90, 130, 190), 14), 0.55 }, { A(C(90, 130, 190), 0), 1.00 },
    })
    D:circle(200, 200, 78, pool .. ' | StrokeWidth 0')
    D:commit()

    -- --------------------------------------------------------------- DETAILS
    local T = Builder.new('MeterDetails')
    local ivory = C(222, 231, 240)

    -- minute track on the chapter ring
    for m = 0, 59 do
        local a = m * 6
        local major = (m % 5 == 0)
        local x1, y1 = polar(200, 200, major and 105.9 or 107.5, a)
        local x2, y2 = polar(200, 200, 110.2, a)
        local tone = major and A(ivory, 235) or A(ivory, 120)
        T:line(x1, y1, x2, y2, withCaps(strokeOnly(tone, major and 1.35 or 0.55), 'Round'))
    end

    -- applied luminous batons
    local frameM = T:lin(225, {
        { st.hi, 0.00 }, { st.light, 0.24 }, { st.mid, 0.5 }, { st.dark, 0.72 }, { st.low, 1.0 },
    }) .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(st.deep, 230))
    local lumeM = T:rad({ 0, 0, 0, 0, 9.5, 9.5 }, {
        { LUME_COOL.core, 0.0 }, { LUME_COOL.light, 0.42 }, { LUME_COOL.edge, 1.0 },
    }) .. ' | StrokeWidth ' .. sc(0.6) .. ' | Stroke Color ' .. col(A(C(16, 62, 96), 200))

    -- 12: double baton
    for _, dx in ipairs({ -4.2, 4.2 }) do
        T:poly(rotPoly(shiftPtsX(barPts(2.25, 102.6, 81.6, 1.3), dx), 0), frameM)
        T:poly(rotPoly(shiftPtsX(barPts(1.25, 100.8, 83.6, 0.8), dx), 0), lumeM)
    end
    for h = 1, 11 do
        if h ~= 3 then
            local a = h * 30
            local len = (h == 6 or h == 9) and 23.0 or 21.0
            T:poly(rotPoly(barPts(2.75, 102.8, 102.8 - len, 1.3), a), frameM)
            T:poly(rotPoly(barPts(1.7, 101.0, 100.9 - len, 0.8), a), lumeM)
        end
    end

    -- framed date window at 3 (centre 275, 200)
    local dcx, dcy = 275, 200
    local frameG = T:lin(225, {
        { A(st.hi, 245), 0.0 }, { A(st.light, 245), 0.28 }, { A(st.mid, 245), 0.6 }, { A(st.low, 245), 1.0 },
    })
    T:rect(dcx - 17.5 + 0.9, dcy - 13.5 + 1.2, 35, 27, 3.2, fillOnly(A(BLACK, 155)))
    T:rect(dcx - 17.5, dcy - 13.5, 35, 27, 3.2, frameG .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(A(st.deep, 235)))
    local ivoryDisc = T:lin(270, {
        { C(255, 255, 252), 0.0 }, { C(226, 231, 235), 0.55 }, { C(190, 198, 205), 1.0 },
    })
    T:rect(dcx - 14.3, dcy - 10.6, 28.6, 21.2, 1.8, ivoryDisc .. ' | StrokeWidth ' .. sc(1.1) .. ' | Stroke Color ' .. col(A(C(8, 18, 30), 235)))
    T:line(dcx - 11.6, dcy - 8.5, dcx + 11.6, dcy - 8.5, withCaps(strokeOnly(A(BLACK, 70), 1.1), 'Round'))
    T:commit()

    -- --------------------------------------------------------------- CRYSTAL
    local G = Builder.new('MeterCrystal')
    local glass = G:rad({ -34, -44, 0, 0, 150, 150 }, {
        { A(WHITE, 30), 0.00 }, { A(WHITE, 10), 0.34 }, { A(WHITE, 0), 0.62 },
    })
    G:circle(200, 200, 111.4, glass .. ' | StrokeWidth 0')
    G:open(arcPts(200, 200, 95.0, -66, -22, 4), withCaps(strokeOnly(A(WHITE, 40), 4.8), 'Round'))
    G:open(arcPts(200, 200, 86.0, -54, -38, 4), withCaps(strokeOnly(A(WHITE, 24), 1.9), 'Round'))
    G:open(arcPts(200, 200, 99.0, 112, 150, 4), withCaps(strokeOnly(A(WHITE, 15), 2.4), 'Round'))
    G:open(arcPts(dcx, dcy, 12.2, -128, -52, 5), withCaps(strokeOnly(A(WHITE, 70), 1.7), 'Round'))
    G:circle(200, 200, 111.2, strokeOnly(A(WHITE, 42), 1.1))
    G:commit()

    -- ------------------------------------------------------------------ TEXT
    styleText('MeterBrand', 'L U X U R Y   W A T C H', OX, OY - 40 * S, 6.2, { color = C(226, 234, 242, 220), weight = 500 })
    styleText('MeterModel', 'OCTAGON  AUTOMATIC', OX, OY - 31 * S, 5.0, { color = C(196, 210, 225, 165), weight = 400 })
    styleText('MeterCity', CITY, OX, OY + 40 * S, 5.6, { color = C(220, 230, 240, 200), weight = 500 })
    styleText('MeterDate', nil, OX + 75 * S, OY, 11.0, { color = C(12, 18, 28), weight = 700, font = 'Segoe UI' })

    return buildOctagonHands()
end

-- ===========================================================================
--  8. RUNTIME -- clock, gauges, variant dispatch
-- ===========================================================================

local hourPrims, minutePrims, secondPrims
local balancePrims
local GAUGES = {}
local initPowerGauge -- forward declaration (defined in the runtime section)

-- ===========================================================================
--  9. VARIANT 3 -- Racing Chronograph
-- ===========================================================================

local CHRONO_RED = C(234, 68, 44)
local CHRONO_AMBER = C(255, 172, 62)

-- Tachymeter scale: value = 3600 / elapsed seconds, angle = elapsed * 6 degrees.
local TACHY = {
    { 500, 43.2 }, { 400, 54.0 }, { 350, 61.7 }, { 300, 72.0 }, { 260, 83.1 }, { 240, 90.0 },
    { 220, 98.2 }, { 200, 108.0 }, { 180, 120.0 }, { 160, 135.0 }, { 150, 144.0 },
    { 140, 154.3 }, { 130, 166.2 }, { 120, 180.0 }, { 110, 196.4 }, { 100, 216.0 },
    { 95, 227.4 }, { 90, 240.0 }, { 85, 254.1 }, { 80, 270.0 }, { 75, 288.0 },
    { 70, 308.6 }, { 65, 332.3 }, { 60, 360.0 },
}

local function buildChronoHands()
    local st = STEEL
    local lm = LUME_RACING
    local edge = C(8, 10, 14, 235)
    local accent = CHRONO_RED
    local hour = {
        P({ { -2.8, 1 }, { -3.6, 15 }, { 0, 19 }, { 3.6, 15 }, { 2.8, 1 } }, outlined(st.dark, edge, 0.8)),
        P({ { -3.4, -8 }, { -5.6, -20 }, { -5.6, -44 }, { 0, -64 }, { 5.6, -44 }, { 5.6, -20 }, { 3.4, -8 } },
            outlined(C(20, 22, 26), edge, 1.0)),
        P({ { -3.4, -8 }, { -5.6, -20 }, { -5.6, -44 }, { 0, -64 }, { -1.0, -22 }, { -1.4, -8 } }, fillOnly(A(st.hi, 215))),
        P({ { 1.4, -8 }, { 1.0, -22 }, { 0, -64 }, { 5.6, -44 }, { 5.6, -20 }, { 3.4, -8 } }, fillOnly(A(C(58, 62, 70), 235))),
        P({ { -2.1, -20 }, { -2.1, -42 }, { 0, -55 }, { 2.1, -42 }, { 2.1, -20 }, { 0, -15 } }, fillOnly(lm.core)),
        P({ { -2.1, -20 }, { -2.1, -42 }, { 0, -55 }, { 0, -15 } }, fillOnly(A(lm.light, 160))),
    }
    local minute = {
        P({ { -2.2, 1 }, { -2.8, 13 }, { 0, 17 }, { 2.8, 13 }, { 2.2, 1 } }, outlined(st.dark, edge, 0.8)),
        P({ { -2.6, -8 }, { -4.8, -22 }, { -4.8, -68 }, { 0, -100 }, { 4.8, -68 }, { 4.8, -22 }, { 2.6, -8 } },
            outlined(C(20, 22, 26), edge, 1.0)),
        P({ { -2.6, -8 }, { -4.8, -22 }, { -4.8, -68 }, { 0, -100 }, { -0.9, -24 }, { -1.1, -8 } }, fillOnly(A(st.hi, 215))),
        P({ { 1.1, -8 }, { 0.9, -24 }, { 0, -100 }, { 4.8, -68 }, { 4.8, -22 }, { 2.6, -8 } }, fillOnly(A(C(58, 62, 70), 235))),
        P({ { -1.65, -24 }, { -1.65, -64 }, { 0, -88 }, { 1.65, -64 }, { 1.65, -24 }, { 0, -19 } }, fillOnly(lm.core)),
        P({ { -1.65, -24 }, { -1.65, -64 }, { 0, -88 }, { 0, -19 } }, fillOnly(A(lm.light, 160))),
    }
    local second = {
        E(0, 30, 5.4, 5.4, outlined(accent, edge, 0.8)),
        L(0, 17, 0, -102, withCaps(strokeOnly(accent, 1.95), 'Round')),
        L(0, 16, 0, -72, withCaps(strokeOnly(A(C(255, 156, 126), 150), 0.6), 'Round')),
        P({ { 0, -112 }, { 3.1, -99 }, { 0, -93 }, { -3.1, -99 } }, outlined(accent, edge, 0.7)),
        E(0.3, 0.6, 7.4, 7.4, fillOnly(A(BLACK, 150))),
        E(0, 0, 7.0, 7.0, outlined(st.hi, edge, 0.9)),
        E(0, 0, 4.5, 4.5, outlined(accent, A(BLACK, 150), 0.7)),
        E(0, 0, 2.2, 2.2, outlined(st.mid, A(BLACK, 170), 0.6)),
        E(-1.9, -2.1, 1.1, 1.1, fillOnly(A(WHITE, 190))),
    }
    return hour, minute, second
end

local function buildChrono()
    local st = STEEL
    local accent = CHRONO_RED
    local ivory = C(230, 236, 242)
    buildShadow(186)

    -- ------------------------------------------------------------------ CASE
    local B = Builder.new('MeterCase')
    -- chronograph pushers at 2 and 4, crown at 3
    local pg = steelGrad(B, st, 270)
    B:rect(200 + 148, 200 - 57, 22, 13, 4.5, pg .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
    B:rect(200 + 148, 200 + 44, 22, 13, 4.5, pg .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 225)))
    B:line(200 + 151, 200 - 50.5, 200 + 167, 200 - 50.5, withCaps(strokeOnly(A(st.hi, 110), 0.7), 'Round'))
    B:line(200 + 151, 200 + 50.5, 200 + 167, 200 + 50.5, withCaps(strokeOnly(A(st.hi, 110), 0.7), 'Round'))
    ridgedCrown(B, 200 + 165, 200 - 16, 16, 32, 5.5, st, true)

    roundCaseBase(B, 160, st)

    -- black ceramic tachymeter bezel
    local ceramic = B:rad({ -36, -44, 0, 0, 176, 176 }, {
        { C(70, 76, 86), 0.00 }, { C(36, 40, 47), 0.30 }, { C(15, 17, 21), 0.62 }, { C(5, 6, 8), 1.00 },
    })
    B:circle(200, 200, 154.6, ceramic .. ' | StrokeWidth 0')
    B:circle(200, 200, 153.9, strokeOnly(A(WHITE, 55), 0.8))
    B:circle(200, 200, 122.8, strokeOnly(A(BLACK, 170), 2.0))
    B:circle(200, 200, 121.9, strokeOnly(A(WHITE, 30), 0.8))
    B:open(arcPts(200, 200, 150.0, -72, -18, 4), withCaps(strokeOnly(A(WHITE, 38), 2.2), 'Round'))
    B:open(arcPts(200, 200, 146.5, 128, 164, 4), withCaps(strokeOnly(A(WHITE, 16), 1.4), 'Round'))
    -- tachymeter ticks
    for i = 1, #TACHY do
        local a = TACHY[i][2]
        local x1, y1 = polar(200, 200, 131.2, a)
        local x2, y2 = polar(200, 200, 134.6, a)
        B:line(x1, y1, x2, y2, withCaps(strokeOnly(A(ivory, 220), 1.0), 'Round'))
    end
    B:circle(200, 200, 121.8, steelGrad(B, st, 225) .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(st.deep, 220)))
    B:commit()

    -- ------------------------------------------------------------------ DIAL
    local D = Builder.new('MeterDial')
    -- matte black: a shallow, low-contrast charcoal gradient with fine graining
    local base = D:rad({ -24, -28, 0, 0, 170, 170 }, {
        { C(30, 31, 35), 0.00 }, { C(19, 20, 23), 0.34 }, { C(10, 10, 12), 0.68 }, { C(3, 3, 4), 1.00 },
    })
    D:circle(200, 200, 120.4, base .. ' | StrokeWidth 0')
    -- circular graining
    for i = 1, 24 do
        local rr = 14 + i * 4.35
        local tone = (i % 2 == 0) and A(WHITE, 6) or A(BLACK, 38)
        D:circle(200, 200, rr, strokeOnly(tone, 0.7))
    end
    local vig = D:rad({ 0, 0, 0, 0, 120.4, 120.4 }, {
        { A(BLACK, 0), 0.52 }, { A(BLACK, 46), 0.82 }, { A(BLACK, 140), 1.00 },
    })
    D:circle(200, 200, 120.4, vig .. ' | StrokeWidth 0')
    D:commit()

    -- --------------------------------------------------------------- DETAILS
    local T = Builder.new('MeterDetails')

    -- minute track
    for m = 0, 59 do
        local a = m * 6
        local major = (m % 5 == 0)
        local x1, y1 = polar(200, 200, major and 110.6 or 114.4, a)
        local x2, y2 = polar(200, 200, 119.0, a)
        local tone = major and A(ivory, 235) or A(ivory, 125)
        T:line(x1, y1, x2, y2, withCaps(strokeOnly(tone, major and 1.35 or 0.55), 'Round'))
    end

    -- applied luminous batons (6 o'clock is left clear for the RAM sub-dial label)
    local frameM = T:lin(225, {
        { st.hi, 0.00 }, { st.light, 0.24 }, { st.mid, 0.5 }, { st.dark, 0.72 }, { st.low, 1.0 },
    }) .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(C(6, 8, 12), 235))
    local lumeM = T:rad({ 0, 0, 0, 0, 9.0, 9.0 }, {
        { LUME_RACING.core, 0.0 }, { LUME_RACING.light, 0.42 }, { LUME_RACING.edge, 1.0 },
    }) .. ' | StrokeWidth ' .. sc(0.6) .. ' | Stroke Color ' .. col(A(C(56, 92, 58), 200))
    for _, dx in ipairs({ -4.0, 4.0 }) do
        T:poly(rotPoly(shiftPtsX(barPts(2.45, 111.0, 92.6, 1.3), dx), 0), frameM)
        T:poly(rotPoly(shiftPtsX(barPts(1.4, 109.2, 94.6, 0.8), dx), 0), lumeM)
    end
    for h = 1, 11 do
        if h ~= 3 and h ~= 6 then
            local a = h * 30
            T:poly(rotPoly(barPts(3.1, 111.2, 93.0, 1.4), a), frameM)
            T:poly(rotPoly(barPts(1.95, 109.4, 95.2, 0.9), a), lumeM)
        end
    end

    -- sub-dial recesses (left: running seconds, right: CPU, bottom: RAM)
    local subPos = { { 138, 200 }, { 262, 200 }, { 200, 252 } }
    local subR = 29.5
    for i = 1, 3 do
        local cx, cy = subPos[i][1], subPos[i][2]
        T:circle(cx + 0.7, cy + 1.0, subR + 0.4, fillOnly(A(BLACK, 120)))
        local g = T:rad({ -9, -11, 0, 0, 38, 38 }, {
            { C(50, 53, 60), 0.00 }, { C(28, 30, 35), 0.40 }, { C(11, 12, 15), 0.80 }, { C(5, 5, 7), 1.00 },
        })
        T:circle(cx, cy, subR, g .. ' | StrokeWidth ' .. sc(1.1) .. ' | Stroke Color ' .. col(A(C(128, 136, 148), 225)))
        T:circle(cx, cy, subR - 1.3, strokeOnly(A(WHITE, 34), 0.6))
        T:circle(cx, cy, 20.4, strokeOnly(A(BLACK, 130), 0.9))
        T:circle(cx, cy, 19.6, strokeOnly(A(WHITE, 26), 0.5))
    end

    -- running-seconds sub-dial: 60 ticks
    for i = 0, 59 do
        local a = i * 6
        local major = (i % 5 == 0)
        local x1, y1 = polar(138, 200, major and 22.0 or 24.0, a)
        local x2, y2 = polar(138, 200, 26.6, a)
        T:line(x1, y1, x2, y2, withCaps(strokeOnly(major and A(ivory, 220) or A(ivory, 120), major and 0.95 or 0.45), 'Round'))
    end

    -- power-reserve tracks for the two gauges
    local trackAccent = T:slin(0, { { CHRONO_RED, 0.0 }, { CHRONO_AMBER, 1.0 } })
    T:open(arcPts(262, 200, 24.6, -135, 135, 6), withCaps(strokeOnly(A(accent, 50), 2.2), 'Round'))
    T:open(arcPts(200, 252, 24.6, -135, 135, 6), withCaps(strokeOnly(A(CHRONO_AMBER, 46), 2.2), 'Round'))

    -- framed date window at 4:30 (centre 267, 268)
    local dcx, dcy = 267, 268
    T:rect(dcx - 14.5 + 0.8, dcy - 10.5 + 1.0, 29, 21, 2.4, fillOnly(A(BLACK, 150)))
    T:rect(dcx - 14.5, dcy - 10.5, 29, 21, 2.4, frameM)
    local ivoryDisc = T:lin(270, {
        { C(255, 255, 252), 0.0 }, { C(226, 231, 235), 0.55 }, { C(192, 200, 207), 1.0 },
    })
    T:rect(dcx - 11.8, dcy - 7.9, 23.6, 15.8, 1.4, ivoryDisc .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(A(C(8, 12, 20), 235)))
    T:commit()

    -- tachymeter numerals on the bezel
    for i = 1, #TACHY do
        local a = TACHY[i][2]
        local x, y = polar(200, 200, 139.4, a)
        styleText('MeterBezelText' .. i, tostring(TACHY[i][1]), x * S, y * S, 5.7,
            { color = C(238, 243, 248, 238), weight = 700, font = 'Segoe UI' })
    end

    -- --------------------------------------------------------------- CRYSTAL
    local G = Builder.new('MeterCrystal')
    local glass = G:rad({ -34, -44, 0, 0, 158, 158 }, {
        { A(WHITE, 28), 0.00 }, { A(WHITE, 9), 0.34 }, { A(WHITE, 0), 0.62 },
    })
    G:circle(200, 200, 120.4, glass .. ' | StrokeWidth 0')
    G:open(arcPts(200, 200, 104.0, -66, -24, 4), withCaps(strokeOnly(A(WHITE, 34), 4.6), 'Round'))
    G:open(arcPts(200, 200, 95.0, -56, -40, 4), withCaps(strokeOnly(A(WHITE, 20), 1.8), 'Round'))
    G:open(arcPts(200, 200, 106.0, 114, 150, 4), withCaps(strokeOnly(A(WHITE, 13), 2.2), 'Round'))
    G:circle(200, 200, 120.2, strokeOnly(A(WHITE, 36), 1.1))
    G:commit()

    -- ------------------------------------------------------------------ TEXT
    styleText('MeterBrand', 'LUXURY WATCH', OX, OY - 52 * S, 7.4, { color = C(236, 240, 246, 232), weight = 600 })
    styleText('MeterModel', 'RACING CHRONOGRAPH', OX, OY - 40.5 * S, 5.0, { color = A(CHRONO_RED, 240), weight = 700 })
    styleText('MeterCity', CITY, OX, OY + 101 * S, 5.4, { color = C(226, 232, 240, 180), weight = 500 })
    styleText('MeterDate', nil, OX + 67 * S, OY + 68 * S, 8.8, { color = C(12, 16, 24), weight = 700, font = 'Segoe UI' })
    styleText('MeterSubLabel1', 'SECONDS', OX - 62 * S, OY + 13.0 * S, 4.8, { color = C(214, 222, 232, 175), weight = 600 })
    styleText('MeterSubLabel2', 'CPU LOAD', OX + 62 * S, OY + 19.5 * S, 4.4, { color = A(CHRONO_RED, 220), weight = 700 })
    styleText('MeterSubVal2', nil, OX + 62 * S, OY + 10.6 * S, 8.4, { color = C(242, 246, 250, 240), weight = 700 })
    styleText('MeterSubLabel3', 'MEM LOAD', OX, OY + 52 * S + 19.5 * S, 4.4, { color = A(CHRONO_AMBER, 225), weight = 700 })
    styleText('MeterSubVal3', nil, OX, OY + 52 * S + 10.6 * S, 8.4, { color = C(242, 246, 250, 240), weight = 700 })

    -- live sub-dial hand + power-reserve gauges
    GAUGES = {}
    GAUGES.secPrims = {
        L(0, 5, 0, -23.0, withCaps(strokeOnly(accent, 1.5), 'Round')),
        E(0, 8.0, 2.6, 2.6, outlined(accent, C(8, 10, 14, 235), 0.6)),
        E(0, 0, 2.5, 2.5, outlined(C(230, 234, 240), C(8, 10, 14, 235), 0.6)),
    }
    GAUGES.cpu = initPowerGauge('MeterGaugeCPU', OX + 62 * S, OY, CHRONO_RED)
    GAUGES.ram = initPowerGauge('MeterGaugeMEM', OX, OY + 52 * S, CHRONO_AMBER)

    return buildChronoHands()
end

-- ===========================================================================
--  10. VARIANT 4 -- Fluted Dress (rose gold)
-- ===========================================================================

-- Register a named gradient option directly on a meter (for dynamic hands).
local function regGrad(meter, name, angle, stops)
    SKIN:Bang('!SetOption', meter, name, fmt(angle, 2) .. ' | ' .. gradStops(stops))
    return name
end

local function fillGrad(meter, name, angle, stops)
    return 'Fill LinearGradient ' .. regGrad(meter, name, angle, stops) .. ' | StrokeWidth ' .. sc(0.8) ..
        ' | Stroke Color ' .. col(C(46, 24, 14, 235))
end

local function buildDressHands()
    local g = ROSE
    local edge = C(46, 24, 14, 235)
    local lit = { { C(255, 242, 224), 0.0 }, { C(242, 200, 162), 0.42 }, { C(188, 128, 88), 1.0 } }
    local dim = { { C(176, 116, 78), 0.0 }, { C(104, 62, 40), 0.5 }, { C(52, 28, 16), 1.0 } }

    local hLit = fillGrad('MeterHandHour', 'HLA', 225, lit)
    local hDim = fillGrad('MeterHandHour', 'HDA', 135, dim)
    local mLit = fillGrad('MeterHandMinute', 'MLA', 225, lit)
    local mDim = fillGrad('MeterHandMinute', 'MDA', 135, dim)
    local sLit = fillGrad('MeterHandSecond', 'SLA', 225, lit)
    local sDim = fillGrad('MeterHandSecond', 'SDA', 135, dim)

    local hour = {
        -- dauphine: lit left facet, shaded right facet, crisp central ridge
        P({ { 0, 11 }, { -5.9, -22 }, { 0, -68 } }, hLit .. ' | Stroke Color ' .. col(edge)),
        P({ { 0, -68 }, { 5.9, -22 }, { 0, 11 } }, hDim .. ' | Stroke Color ' .. col(edge)),
        L(0, 9, 0, -65.5, withCaps(strokeOnly(A(C(255, 246, 232), 215), 0.7), 'Round')),
    }
    local minute = {
        P({ { 0, 13 }, { -4.9, -30 }, { 0, -101 } }, mLit .. ' | Stroke Color ' .. col(edge)),
        P({ { 0, -101 }, { 4.9, -30 }, { 0, 13 } }, mDim .. ' | Stroke Color ' .. col(edge)),
        L(0, 11, 0, -98.0, withCaps(strokeOnly(A(C(255, 246, 232), 215), 0.65), 'Round')),
    }
    local second = {
        L(0, 20, 0, -103, withCaps(strokeOnly(A(edge, 190), 2.4), 'Round')),
        P({ { -1.05, 18 }, { -0.75, -103 }, { 0, -106 }, { 0.75, -103 }, { 1.05, 18 } }, sLit .. ' | Stroke Color ' .. col(A(edge, 150))),
        E(0.3, 24.6, 3.9, 3.9, outlined(A(edge, 200), edge, 0.6)),
        E(0, 24, 3.6, 3.6, sLit .. ' | Stroke Color ' .. col(edge)),
        E(0.35, 0.7, 5.8, 5.8, fillOnly(A(BLACK, 120))),
        E(0, 0, 5.4, 5.4, sLit .. ' | Stroke Color ' .. col(edge)),
        E(0, 0, 2.7, 2.7, sDim .. ' | Stroke Color ' .. col(A(edge, 170))),
        E(-1.6, -1.8, 1.1, 1.1, fillOnly(A(WHITE, 200))),
    }
    return hour, minute, second
end

local function buildDress()
    local g = ROSE
    local edge = C(46, 24, 14, 235)
    buildShadow(184)

    -- ------------------------------------------------------------------ CASE
    local B = Builder.new('MeterCase')
    local gg = steelGrad(B, g, 225)
    B:rect(200 + 141, 200 - 17.5, 14, 8.5, 3, gg .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(g.deep, 215)))
    B:rect(200 + 141, 200 + 9, 14, 8.5, 3, gg .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(g.deep, 215)))
    ridgedCrown(B, 200 + 155, 200 - 11, 13, 22, 4, g, true)

    roundCaseBase(B, 158, g)
    B:circle(200, 200, 156.4, strokeOnly(A(g.hi, 175), 1.2))
    B:circle(200, 200, 154.6, gg .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(g.deep, 220)))

    -- fluted (coin-edge) bezel: 72 alternating lit / shaded facets
    local N = 72
    local step = 360 / N
    local half = step * 0.5
    local rIn, rOut = 127.0, 152.2
    for i = 0, N - 1 do
        local a = i * step
        local f = 0.5 + 0.5 * math.cos(math.rad(a - 315))
        local bright = mix(g.mid, g.hi, 0.25 + 0.75 * f)
        local dark = mix(g.deep, g.mid, 0.18 + 0.5 * f)
        -- lit flank: ridge at a, valley at a + half
        local ridgeIn = { polar(200, 200, rIn, a) }
        local rx, ry = polar(200, 200, rOut, a)
        local vx, vy = polar(200, 200, rOut - 1.3, a + half)
        local vix, viy = polar(200, 200, rIn + 0.7, a + half)
        B:poly({ { ridgeIn[1], ridgeIn[2] }, { rx, ry }, { vx, vy }, { vix, viy } }, fillOnly(bright))
        -- shaded flank: valley at a + half, next ridge at a + step
        local nx, ny = polar(200, 200, rOut, a + step)
        local nrx, nry = polar(200, 200, rIn, a + step)
        B:poly({ { vix, viy }, { vx, vy }, { nx, ny }, { nrx, nry } }, fillOnly(dark))
        -- sharp ridge highlight on the lit side
        local hx1, hy1 = polar(200, 200, rIn + 1.5, a)
        local hx2, hy2 = polar(200, 200, rOut - 1.2, a)
        B:line(hx1, hy1, hx2, hy2, withCaps(strokeOnly(A(g.hi, 70 + 130 * f), 0.75), 'Round'))
    end
    -- inner polished bezel ring around the dial
    local rehaut = B:rad({ -26, -32, 0, 0, 150, 150 }, {
        { g.hi, 0.00 }, { g.light, 0.22 }, { g.mid, 0.48 }, { g.dark, 0.72 }, { g.low, 0.88 }, { g.mid, 1.00 },
    })
    B:circle(200, 200, 127.6, rehaut .. ' | StrokeWidth 0')
    B:circle(200, 200, 126.9, strokeOnly(A(WHITE, 95), 0.8))
    B:circle(200, 200, 124.6, strokeOnly(A(g.deep, 190), 1.3))
    B:circle(200, 200, 123.4, strokeOnly(A(WHITE, 55), 0.6))
    B:commit()

    -- ------------------------------------------------------------------ DIAL
    local D = Builder.new('MeterDial')
    -- dark espresso sunburst so the rose-gold case, indices and hands stand out
    local sun = D:rad({ -30, -36, 0, 0, 160, 160 }, {
        { C(62, 36, 24), 0.00 }, { C(38, 21, 14), 0.30 }, { C(20, 11, 8), 0.62 }, { C(6, 3, 3), 1.00 },
    })
    D:circle(200, 200, 123.2, sun .. ' | StrokeWidth 0')
    for i = 0, 119 do
        local a = i * 3 + 0.7
        local x1, y1 = polar(200, 200, 18, a)
        local x2, y2 = polar(200, 200, 121.5, a)
        -- keep the rays very faint: near the centre they overlap heavily and
        -- would otherwise wash the dial out to copper
        local tone = (i % 2 == 0) and A(C(255, 196, 144), 7) or A(BLACK, 32)
        D:line(x1, y1, x2, y2, strokeOnly(tone, 0.6))
    end
    local vig = D:rad({ 0, 0, 0, 0, 123.2, 123.2 }, {
        { A(BLACK, 0), 0.40 }, { A(BLACK, 66), 0.80 }, { A(BLACK, 160), 1.00 },
    })
    D:circle(200, 200, 123.2, vig .. ' | StrokeWidth 0')
    local pool = D:rad({ -18, -22, 0, 0, 70, 70 }, {
        { A(C(255, 170, 104), 14), 0.00 }, { A(C(230, 136, 80), 5), 0.55 }, { A(C(230, 136, 80), 0), 1.00 },
    })
    D:circle(200, 200, 86, pool .. ' | StrokeWidth 0')
    D:commit()

    -- --------------------------------------------------------------- DETAILS
    local T = Builder.new('MeterDetails')
    local warm = C(244, 216, 184)

    -- minute track (fine pearls + bars)
    for m = 0, 59 do
        local a = m * 6
        local major = (m % 5 == 0)
        local x1, y1 = polar(200, 200, major and 112.4 or 115.6, a)
        local x2, y2 = polar(200, 200, 121.4, a)
        local tone = major and A(warm, 225) or A(warm, 130)
        T:line(x1, y1, x2, y2, withCaps(strokeOnly(tone, major and 1.25 or 0.55), 'Round'))
    end

    -- slender faceted indices
    local litM = T:lin(225, { { C(255, 242, 224), 0.0 }, { C(244, 204, 166), 0.45 }, { C(190, 132, 92), 1.0 } })
    local dimM = T:lin(135, { { C(186, 126, 86), 0.0 }, { C(112, 68, 44), 0.5 }, { C(58, 32, 18), 1.0 } })
    local litEdge = ' | StrokeWidth ' .. sc(0.7) .. ' | Stroke Color ' .. col(A(C(255, 236, 210), 170))
    local dimEdge = ' | StrokeWidth ' .. sc(0.7) .. ' | Stroke Color ' .. col(A(C(30, 14, 8), 210))

    local function facetIndices(dx, halfW, rTop, rNose, rBot)
        local l = { { -halfW + dx, -rTop }, { dx, -rNose }, { dx, -rBot }, { -halfW * 0.46 + dx, -rBot } }
        local r = { { dx, -rNose }, { halfW + dx, -rTop }, { halfW * 0.46 + dx, -rBot }, { dx, -rBot } }
        return l, r
    end
    for _, dx in ipairs({ -4.1, 4.1 }) do
        local l, r = facetIndices(dx, 2.3, 112.0, 114.8, 90.0)
        T:poly(rotPoly(l, 0), litM .. litEdge)
        T:poly(rotPoly(r, 0), dimM .. dimEdge)
    end
    for h = 1, 11 do
        if h ~= 3 then
            local a = h * 30
            local l, r = facetIndices(0, 2.9, 112.4, 115.4, 89.0)
            T:poly(rotPoly(l, a), litM .. litEdge)
            T:poly(rotPoly(r, a), dimM .. dimEdge)
        end
    end

    -- framed date window at 3 (centre 280, 200)
    local dcx, dcy = 280, 200
    local fg = T:lin(225, {
        { g.hi, 0.0 }, { g.light, 0.26 }, { g.mid, 0.56 }, { g.dark, 0.78 }, { g.low, 1.0 },
    })
    T:rect(dcx - 16.5 + 0.8, dcy - 12.5 + 1.0, 33, 25, 3.0, fillOnly(A(BLACK, 150)))
    T:rect(dcx - 16.5, dcy - 12.5, 33, 25, 3.0, fg .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(edge))
    local ivoryDisc = T:lin(270, {
        { C(255, 252, 244), 0.0 }, { C(236, 224, 206), 0.55 }, { C(204, 186, 162), 1.0 },
    })
    T:rect(dcx - 13.0, dcy - 9.2, 26, 18.4, 1.2, ivoryDisc .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(A(C(60, 34, 18), 225)))
    T:rect(dcx - 11.6, dcy - 7.9, 23.2, 15.8, 0.9, 'Fill Color 0,0,0,0 | StrokeWidth ' .. sc(0.55) .. ' | Stroke Color ' .. col(A(C(140, 96, 62), 150)))
    T:commit()

    -- --------------------------------------------------------------- CRYSTAL
    local G = Builder.new('MeterCrystal')
    local glass = G:rad({ -34, -44, 0, 0, 158, 158 }, {
        { A(C(255, 246, 236), 34), 0.00 }, { A(C(255, 240, 226), 11), 0.34 }, { A(C(255, 240, 226), 0), 0.62 },
    })
    G:circle(200, 200, 123.2, glass .. ' | StrokeWidth 0')
    G:open(arcPts(200, 200, 105.0, -66, -24, 4), withCaps(strokeOnly(A(WHITE, 40), 4.4), 'Round'))
    G:open(arcPts(200, 200, 96.0, -56, -40, 4), withCaps(strokeOnly(A(WHITE, 22), 1.7), 'Round'))
    G:open(arcPts(200, 200, 108.0, 114, 150, 4), withCaps(strokeOnly(A(WHITE, 14), 2.2), 'Round'))
    G:circle(200, 200, 123.0, strokeOnly(A(WHITE, 40), 1.0))
    G:commit()

    -- ------------------------------------------------------------------ TEXT
    styleText('MeterBrand', 'LUXURY WATCH', OX, OY - 44 * S, 7.8, { color = C(250, 228, 200, 236), weight = 700, font = 'Georgia' })
    styleText('MeterModel', 'GENEVE', OX, OY - 32.5 * S, 5.4, { color = C(236, 202, 164, 215), weight = 400, font = 'Georgia' })
    styleText('MeterCity', CITY, OX, OY + 42 * S, 5.6, { color = C(234, 200, 162, 205), weight = 400, font = 'Georgia' })
    styleText('MeterDate', nil, OX + 80 * S, OY, 11.6, { color = C(46, 26, 14), weight = 700, font = 'Georgia' })

    return buildDressHands()
end

-- ===========================================================================
--  11. VARIANT 5 -- Open Heart Mechanical
-- ===========================================================================

local BLUED = {
    { C(150, 198, 255), 0.00 }, { C(70, 124, 232), 0.25 }, { C(24, 58, 158), 0.55 },
    { C(8, 22, 74), 0.80 }, { C(36, 80, 186), 1.00 },
}

local function gearPts(cx, cy, rOut, rRoot, teeth, rot)
    local pts = {}
    local step = 360 / teeth
    local q = { { 0.00, rRoot }, { 0.14, rOut }, { 0.36, rOut }, { 0.50, rRoot } }
    for k = 0, teeth - 1 do
        local a = (rot or 0) + k * step
        for j = 1, 4 do
            local x, y = polar(cx, cy, q[j][2], a + q[j][1] * step)
            pts[#pts + 1] = { x, y }
        end
    end
    return pts
end

-- Closed band between two radii, from a0 to a1 (degrees, clockwise).
local function arcBand(cx, cy, r1, r2, a0, a1, step)
    local pts = {}
    local outer = arcPts(cx, cy, r2, a0, a1, step)
    local inner = arcPts(cx, cy, r1, a1, a0, step)
    for i = 1, #outer do pts[#pts + 1] = outer[i] end
    for i = 1, #inner do pts[#pts + 1] = inner[i] end
    return pts
end

local function buildOpenHeartHands()
    local edge = C(4, 8, 24, 235)
    local lm = LUME_COOL
    local hBlue = 'Fill LinearGradient ' .. regGrad('MeterHandHour', 'HBL', 180, BLUED) ..
        ' | StrokeWidth ' .. sc(0.85) .. ' | Stroke Color ' .. col(edge)
    local mBlue = 'Fill LinearGradient ' .. regGrad('MeterHandMinute', 'MBL', 180, BLUED) ..
        ' | StrokeWidth ' .. sc(0.85) .. ' | Stroke Color ' .. col(edge)
    local sBlue = 'Fill LinearGradient ' .. regGrad('MeterHandSecond', 'SBL', 180, BLUED) ..
        ' | StrokeWidth ' .. sc(0.7) .. ' | Stroke Color ' .. col(A(edge, 220))

    local hour = {
        -- tail
        P({ { -3.2, 7 }, { -4.4, 15 }, { 0, 20 }, { 4.4, 15 }, { 3.2, 7 }, { 0, 9 } }, hBlue),
        -- leaf blade
        P({ { -4.4, -8 }, { -7.4, -24 }, { 0, -72 }, { 7.4, -24 }, { 4.4, -8 }, { 0, -5 } }, hBlue),
        -- facets
        P({ { -7.4, -24 }, { 0, -72 }, { 0, -9 }, { -4.4, -8 } }, fillOnly(A(C(160, 205, 255), 58))),
        P({ { 0, -72 }, { 7.4, -24 }, { 4.4, -8 }, { 0, -9 } }, fillOnly(A(C(0, 6, 28), 74))),
        -- luminous core
        P({ { -1.45, -22 }, { -1.0, -56 }, { 0, -63 }, { 1.0, -56 }, { 1.45, -22 }, { 0, -17 } }, fillOnly(lm.core)),
        P({ { -1.45, -22 }, { -1.0, -56 }, { 0, -63 }, { 0, -17 } }, fillOnly(A(lm.light, 170))),
    }
    local minute = {
        P({ { -2.6, 7 }, { -3.5, 14 }, { 0, 18 }, { 3.5, 14 }, { 2.6, 7 }, { 0, 9 } }, mBlue),
        P({ { -3.6, -9 }, { -6.0, -30 }, { 0, -102 }, { 6.0, -30 }, { 3.6, -9 }, { 0, -6 } }, mBlue),
        P({ { -6.0, -30 }, { 0, -102 }, { 0, -10 }, { -3.6, -9 } }, fillOnly(A(C(160, 205, 255), 58))),
        P({ { 0, -102 }, { 6.0, -30 }, { 3.6, -9 }, { 0, -10 } }, fillOnly(A(C(0, 6, 28), 74))),
        P({ { -1.2, -27 }, { -0.8, -80 }, { 0, -90 }, { 0.8, -80 }, { 1.2, -27 }, { 0, -22 } }, fillOnly(lm.core)),
        P({ { -1.2, -27 }, { -0.8, -80 }, { 0, -90 }, { 0, -22 } }, fillOnly(A(lm.light, 170))),
    }
    local second = {
        P({ { -3.4, 20 }, { 0, 15 }, { 3.4, 20 }, { 3.1, 27 }, { 0, 30 }, { -3.1, 27 } }, sBlue),
        L(0, 17, 0, -104, withCaps(strokeOnly(A(edge, 190), 2.3), 'Round')),
        P({ { -1.05, 16 }, { -0.7, -104 }, { 0, -108 }, { 0.7, -104 }, { 1.05, 16 } }, sBlue),
        P({ { 0, -114 }, { 2.8, -102 }, { 0, -95 }, { -2.8, -102 } }, sBlue),
        E(0.35, 0.7, 5.8, 5.8, fillOnly(A(BLACK, 130))),
        E(0, 0, 5.4, 5.4, sBlue),
        E(0, 0, 2.3, 2.3, fillOnly(C(10, 18, 52)) .. ' | StrokeWidth ' .. sc(0.5) .. ' | Stroke Color ' .. col(A(C(120, 170, 255), 150))),
        E(-1.6, -1.8, 1.1, 1.1, fillOnly(A(WHITE, 190))),
    }
    return hour, minute, second
end

local function buildOpenHeart()
    local g = GUN
    local edge = C(6, 8, 12, 235)
    local ax, ay, ar = 200, 252, 35.2        -- open-heart aperture
    local accent = C(226, 178, 104)          -- warm movement gold
    buildShadow(186)

    -- ------------------------------------------------------------------ CASE
    local B = Builder.new('MeterCase')
    crownGuards(B, 200 + 148, 200, g)
    ridgedCrown(B, 200 + 165, 200 - 15, 15, 30, 5, g, true)
    roundCaseBase(B, 160, g)
    -- polished bezel
    local bez = B:rad({ -30, -38, 0, 0, 190, 190 }, {
        { g.hi, 0.00 }, { g.light, 0.16 }, { g.mid, 0.36 }, { g.dark, 0.56 },
        { g.low, 0.72 }, { g.hi, 0.86 }, { g.mid, 1.00 },
    })
    B:circle(200, 200, 154.8, bez .. ' | StrokeWidth ' .. sc(1.0) .. ' | Stroke Color ' .. col(edge))
    B:circle(200, 200, 153.8, strokeOnly(A(WHITE, 70), 0.8))
    B:circle(200, 200, 149.2, strokeOnly(A(BLACK, 70), 2.4))
    B:circle(200, 200, 131.2, strokeOnly(A(WHITE, 36), 0.8))
    B:open(arcPts(200, 200, 148.0, -66, -14, 4), withCaps(strokeOnly(A(WHITE, 82), 2.6), 'Round'))
    B:open(arcPts(200, 200, 146.0, 126, 168, 4), withCaps(strokeOnly(A(WHITE, 30), 1.6), 'Round'))
    B:circle(200, 200, 128.8, steelGrad(B, g, 225) .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(edge))
    B:circle(200, 200, 126.8, strokeOnly(A(WHITE, 60), 0.7))
    B:commit()

    -- ------------------------------------------------------------------ DIAL
    local D = Builder.new('MeterDial')
    local base = D:rad({ -26, -32, 0, 0, 160, 160 }, {
        { C(52, 55, 62), 0.00 }, { C(31, 33, 39), 0.32 }, { C(15, 16, 20), 0.66 }, { C(6, 6, 8), 1.00 },
    })
    D:circle(200, 200, 124.6, base .. ' | StrokeWidth 0')

    -- Cotes de Geneve: vertical stripes with a soft sheen on alternating bands
    local R = 123.4
    local stripe = 8.0
    local n = math.floor(R / stripe)
    for j = -n, n do
        local x1, x2 = j * stripe - stripe * 0.5, j * stripe + stripe * 0.5
        if x2 > -R and x1 < R then
            local c1 = clamp(x1 / R, -1, 1)
            local c2 = clamp(x2 / R, -1, 1)
            local h1 = math.sqrt(math.max(0, R * R - x1 * x1))
            local h2 = math.sqrt(math.max(0, R * R - x2 * x2))
            local tone = (j % 2 == 0) and A(C(190, 200, 216), 17) or A(BLACK, 44)
            D:poly({ { 200 + x1, 200 - h1 }, { 200 + x2, 200 - h2 }, { 200 + x2, 200 + h2 }, { 200 + x1, 200 + h1 } },
                fillOnly(tone) .. ' | StrokeWidth 0')
            D:line(200 + x1, 200 - h1, 200 + x1, 200 + h1, strokeOnly(A(WHITE, 20), 0.6))
        end
    end
    local vig = D:rad({ 0, 0, 0, 0, 124.6, 124.6 }, {
        { A(BLACK, 0), 0.50 }, { A(BLACK, 50), 0.80 }, { A(BLACK, 160), 1.00 },
    })
    D:circle(200, 200, 124.6, vig .. ' | StrokeWidth 0')
    local pool = D:rad({ -14, -20, 0, 0, 86, 86 }, {
        { A(C(130, 170, 230), 36), 0.00 }, { A(C(100, 140, 200), 12), 0.55 }, { A(C(100, 140, 200), 0), 1.00 },
    })
    D:circle(200, 200, 86, pool .. ' | StrokeWidth 0')
    D:commit()

    -- --------------------------------------------------------------- DETAILS
    local T = Builder.new('MeterDetails')
    local ivory = C(224, 232, 242)

    -- minute track
    for m = 0, 59 do
        local a = m * 6
        local major = (m % 5 == 0)
        local x1, y1 = polar(200, 200, major and 113.6 or 117.0, a)
        local x2, y2 = polar(200, 200, 122.8, a)
        local tone = major and A(ivory, 230) or A(ivory, 120)
        T:line(x1, y1, x2, y2, withCaps(strokeOnly(tone, major and 1.3 or 0.55), 'Round'))
    end

    -- applied luminous batons (12 double, 3 left clear for the date)
    local frameM = T:lin(225, {
        { g.hi, 0.00 }, { g.light, 0.24 }, { g.mid, 0.5 }, { g.dark, 0.72 }, { g.low, 1.0 },
    }) .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(edge)
    local lumeM = T:rad({ 0, 0, 0, 0, 9.5, 9.5 }, {
        { LUME_COOL.core, 0.0 }, { LUME_COOL.light, 0.42 }, { LUME_COOL.edge, 1.0 },
    }) .. ' | StrokeWidth ' .. sc(0.6) .. ' | Stroke Color ' .. col(A(C(16, 62, 96), 200))
    for _, dx in ipairs({ -4.1, 4.1 }) do
        T:poly(rotPoly(shiftPtsX(barPts(2.3, 114.2, 94.0, 1.3), dx), 0), frameM)
        T:poly(rotPoly(shiftPtsX(barPts(1.3, 112.5, 95.9, 0.8), dx), 0), lumeM)
    end
    for h = 1, 11 do
        if h ~= 3 then
            local a = h * 30
            local bot = (h == 6) and 95.5 or 93.5
            T:poly(rotPoly(barPts(2.85, 114.4, bot, 1.3), a), frameM)
            T:poly(rotPoly(barPts(1.75, 112.7, bot + 1.9, 0.8), a), lumeM)
        end
    end

    -- framed date at 3 (luminescent numerals on a dark disc; centre 277, 200)
    local dcx, dcy = 277, 200
    T:rect(dcx - 16.5 + 0.8, dcy - 12.5 + 1.0, 33, 25, 3.4, fillOnly(A(BLACK, 150)))
    T:rect(dcx - 16.5, dcy - 12.5, 33, 25, 3.4, frameM)
    local darkDisc = T:lin(270, { { C(38, 42, 50), 0.0 }, { C(20, 22, 27), 0.5 }, { C(8, 9, 12), 1.0 } })
    T:rect(dcx - 13.4, dcy - 9.6, 26.8, 19.2, 1.6, darkDisc .. ' | StrokeWidth ' .. sc(0.9) .. ' | Stroke Color ' .. col(A(WHITE, 46)))
    T:line(dcx - 11.2, dcy - 7.8, dcx + 11.2, dcy - 7.8, withCaps(strokeOnly(A(WHITE, 34), 0.8), 'Round'))

    -- ------------------------------------------------------ OPEN-HEART APERTURE
    local apFill = T:rad({ -8, -9, 0, 0, ar + 2, ar + 2 }, {
        { C(44, 38, 30), 0.00 }, { C(22, 19, 15), 0.45 }, { C(6, 5, 5), 0.85 }, { C(2, 2, 2), 1.00 },
    })
    T:circle(ax, ay, ar, apFill .. ' | StrokeWidth 0')
    T:circle(ax, ay, ar - 1.6, strokeOnly(A(BLACK, 170), 3.2))

    -- gear train (three wheels meshing inside the aperture)
    local function gear(cx, cy, rOut, rRoot, teeth, rot, hub)
        local fill = T:rad({ -rOut * 0.25, -rOut * 0.3, 0, 0, rOut * 1.5, rOut * 1.5 }, {
            { C(196, 160, 104), 0.00 }, { C(128, 100, 64), 0.35 }, { C(70, 54, 36), 0.70 }, { C(34, 26, 18), 1.00 },
        })
        T:poly(gearPts(cx, cy, rOut, rRoot, teeth, rot), fill .. ' | StrokeWidth ' .. sc(0.6) .. ' | Stroke Color ' .. col(A(C(12, 10, 8), 220)))
        T:circle(cx, cy, hub, strokeOnly(A(C(30, 24, 18), 230), 1.1))
        T:circle(cx, cy, hub * 0.42, fillOnly(C(14, 12, 10)) .. ' | StrokeWidth ' .. sc(0.5) .. ' | Stroke Color ' .. col(A(C(196, 160, 104), 170)))
    end
    gear(ax - 18, ay - 9, 14.0, 11.2, 12, 7, 4.0)
    gear(ax + 17, ay + 9, 11.5, 9.0, 10, 20, 3.3)
    gear(ax + 14, ay - 16, 8.6, 6.6, 8, 12, 2.6)

    -- hairspring (static spiral under the oscillating balance wheel)
    local spiral = {}
    local sSteps = 144
    for i = 0, sSteps do
        local t = i / sSteps
        local x, y = polar(ax, ay, 3.3 + t * 8.9, t * 4.0 * 360)
        spiral[#spiral + 1] = { x, y }
    end
    T:open(spiral, withCaps(strokeOnly(A(C(126, 170, 255), 195), 0.55), 'Round'))

    -- bridges crossing the movement
    local brFill1 = T:lin(225, {
        { C(150, 155, 164), 0.00 }, { C(74, 78, 86), 0.28 }, { C(30, 32, 37), 0.58 },
        { C(62, 66, 73), 0.84 }, { C(160, 165, 174), 1.00 },
    })
    local brFill2 = T:lin(45, {
        { C(130, 136, 146), 0.00 }, { C(62, 66, 74), 0.32 }, { C(24, 26, 30), 0.64 }, { C(120, 125, 134), 1.00 },
    })
    -- top bridge (over the top of the wheel)
    T:poly(arcBand(ax, ay, 25.2, 32.2, 194, 346, 5), brFill1 .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(edge, 230)))
    T:open(arcPts(ax, ay, 30.4, 206, 334, 5), withCaps(strokeOnly(A(WHITE, 86), 0.7), 'Round'))
    T:open(arcPts(ax, ay, 26.4, 200, 340, 5), withCaps(strokeOnly(A(BLACK, 130), 1.2), 'Round'))
    -- lower-right bridge
    T:poly(arcBand(ax, ay, 12.4, 18.0, 48, 128, 5), brFill2 .. ' | StrokeWidth ' .. sc(0.8) .. ' | Stroke Color ' .. col(A(edge, 230)))
    T:open(arcPts(ax, ay, 16.6, 58, 118, 5), withCaps(strokeOnly(A(WHITE, 76), 0.6), 'Round'))
    -- bridge screws
    for _, a in ipairs({ 203, 337 }) do
        local sx, sy = polar(ax, ay, 28.7, a)
        T:circle(sx, sy, 2.1, outlined(C(214, 180, 122), C(24, 18, 12, 230), 0.6))
        local h1x, h1y = polar(sx, sy, 1.4, a + 40)
        local h2x, h2y = polar(sx, sy, 1.4, a + 220)
        T:line(h1x, h1y, h2x, h2y, strokeOnly(A(C(40, 28, 14), 220), 0.6))
    end

    -- jewel and chaton at the balance centre
    T:circle(ax, ay, 4.3, strokeOnly(accent, 0.9))
    T:circle(ax, ay, 3.0, fillOnly(C(214, 44, 70)) .. ' | StrokeWidth ' .. sc(0.5) .. ' | Stroke Color ' .. col(A(C(90, 12, 30), 230)))
    T:circle(ax - 0.8, ay - 0.8, 0.85, fillOnly(A(WHITE, 200)))

    -- aperture frame ring (drawn last so it trims gear edges)
    local ringG = T:lin(225, {
        { g.hi, 0.0 }, { g.light, 0.2 }, { accent, 0.45 }, { C(120, 88, 52), 0.7 }, { g.hi, 1.0 },
    })
    T:circle(ax, ay, ar + 0.9, strokeOnly(C(8, 8, 10), 4.6))
    T:circle(ax, ay, ar + 0.9, strokeOnly(A(accent, 255), 1.9) .. ' | Stroke LinearGradient AR')
    T.opts.AR = fmt(225, 2) .. ' | ' .. gradStops({
        { g.hi, 0.0 }, { g.light, 0.2 }, { accent, 0.45 }, { C(130, 94, 54), 0.7 }, { g.hi, 1.0 },
    })
    T:circle(ax, ay, ar + 4.4, strokeOnly(A(BLACK, 120), 1.6))
    T:circle(ax, ay, ar + 5.4, strokeOnly(A(WHITE, 30), 0.6))
    T:commit()

    -- --------------------------------------------------------------- CRYSTAL
    local G = Builder.new('MeterCrystal')
    local glass = G:rad({ -34, -44, 0, 0, 158, 158 }, {
        { A(WHITE, 28), 0.00 }, { A(WHITE, 9), 0.34 }, { A(WHITE, 0), 0.62 },
    })
    G:circle(200, 200, 126.4, glass .. ' | StrokeWidth 0')
    G:open(arcPts(200, 200, 108.0, -66, -24, 4), withCaps(strokeOnly(A(WHITE, 36), 4.6), 'Round'))
    G:open(arcPts(200, 200, 99.0, -56, -40, 4), withCaps(strokeOnly(A(WHITE, 20), 1.8), 'Round'))
    G:open(arcPts(200, 200, 110.0, 114, 150, 4), withCaps(strokeOnly(A(WHITE, 14), 2.2), 'Round'))
    G:circle(200, 200, 126.2, strokeOnly(A(WHITE, 38), 1.0))
    G:commit()

    -- ------------------------------------------------------------------ TEXT
    styleText('MeterBrand', 'LUXURY WATCH', OX, OY - 53 * S, 7.0, { color = C(228, 234, 242, 228), weight = 600 })
    styleText('MeterModel', 'OPEN HEART', OX, OY - 42 * S, 5.2, { color = A(C(132, 174, 255), 235), weight = 700 })
    styleText('MeterCity', CITY, OX, OY - 31 * S, 5.0, { color = C(186, 196, 212, 195), weight = 500 })
    styleText('MeterDate', nil, OX + 77 * S, OY, 11.0, { color = C(232, 238, 246), weight = 700, font = 'Segoe UI' })

    -- oscillating balance wheel (primitives local to the aperture centre)
    balancePrims = {
        E(0.6, 0.9, 22.0, 22.0, strokeOnly(A(BLACK, 130), 3.2)),
        E(0, 0, 22.0, 22.0, strokeOnly(C(212, 168, 98), 2.6)),
        E(0, 0, 20.75, 20.75, strokeOnly(A(C(255, 232, 176), 150), 0.55)),
        E(0, 0, 23.25, 23.25, strokeOnly(A(C(60, 40, 18), 210), 0.5)),
        L(0, -3, 0, -20.4, withCaps(strokeOnly(C(206, 214, 224), 2.3), 'Round')),
        L(-2.6, 1.6, -17.6, 10.2, withCaps(strokeOnly(C(206, 214, 224), 2.3), 'Round')),
        L(2.6, 1.6, 17.6, 10.2, withCaps(strokeOnly(C(206, 214, 224), 2.3), 'Round')),
        E(0, 0, 4.0, 4.0, outlined(C(60, 64, 72), C(10, 12, 16), 0.7)),
        E(0, 0, 1.9, 1.9, outlined(C(224, 54, 78), C(70, 10, 20), 0.5)),
        E(-0.6, -0.6, 0.7, 0.7, fillOnly(A(WHITE, 170))),
    }
    for k = 0, 5 do
        local sx, sy = polar(0, 0, 22.0, k * 60 + 30)
        balancePrims[#balancePrims + 1] = E(sx, sy, 1.55, 1.55, outlined(C(244, 208, 140), C(70, 44, 18, 220), 0.5))
    end

    return buildOpenHeartHands()
end

local function hideOptionalMeters()
    local names = {
        'MeterDateMonth', 'MeterBrand', 'MeterModel', 'MeterCity',
        'MeterSubLabel1', 'MeterSubLabel2', 'MeterSubLabel3',
        'MeterSubVal2', 'MeterSubVal3',
        'MeterGaugeSEC', 'MeterGaugeCPU', 'MeterGaugeMEM',
        'MeterBalance',
    }
    -- only meters that actually exist in Shared.inc are hidden (hiding a
    -- missing meter logs an error in Rainmeter)
    for i = 1, 24 do names[#names + 1] = 'MeterBezelText' .. i end
    for i = 1, #names do hideMeter(names[i]) end
end

-- ---- mechanical sweep clock (8 Hz with sub-second interpolation) -----------
local clockLastS, clockLastC, clockBoundary
local wallS, wallFrac = 0, 0

local function resetClock()
    clockLastS, clockLastC, clockBoundary = nil, nil, nil
    wallS, wallFrac = os.time(), 0
end

-- os.time() supplies whole seconds. os.clock() supplies a high-resolution
-- wall-clock reference; a small phase-locked loop aligns both and then
-- interpolates the sub-second part for a true sweeping second hand.
local function readClock()
    local s = os.time()
    local c = os.clock()
    if clockLastS == nil then
        clockLastS, clockLastC = s, c
    elseif s ~= clockLastS then
        local step = s - clockLastS
        if step == 1 then
            local mid = (clockLastC + c) * 0.5
            if clockBoundary == nil then
                clockBoundary = mid
            else
                local e = (mid - clockBoundary) % 1
                if e > 0.5 then e = e - 1 end
                clockBoundary = clockBoundary + e * 0.08
            end
        else
            clockBoundary = nil
        end
        clockLastS, clockLastC = s, c
    else
        clockLastC = c
    end
    wallS = s
    if clockBoundary ~= nil then
        wallFrac = (c - clockBoundary) % 1
    else
        wallFrac = 0
    end
end

local function updateHands()
    local t = os.date('*t', wallS)
    local secs = t.sec + wallFrac
    local mins = t.min + secs / 60
    local hrs  = (t.hour % 12) + mins / 60
    updateDynamic('MeterHandHour', hourPrims, hrs * 30, OX, OY)
    updateDynamic('MeterHandMinute', minutePrims, mins * 6, OX, OY)
    updateDynamic('MeterHandSecond', secondPrims, secs * 6, OX, OY)
    if VARIANT == 3 then
        updateDynamic('MeterGaugeSEC', GAUGES.secPrims, secs * 6, OX - 62 * S, OY)
    end
end

-- ---- chronograph CPU / MEM power-reserve gauges ----------------------------
local function absPath(pts, closed)
    local parts = {}
    for i = 1, #pts do
        if i == 1 then
            parts[#parts + 1] = sc(pts[i][1]) .. ',' .. sc(pts[i][2])
        else
            parts[#parts + 1] = 'LineTo ' .. sc(pts[i][1]) .. ',' .. sc(pts[i][2])
        end
    end
    if closed then parts[#parts + 1] = 'ClosePath 1' end
    return table.concat(parts, ' | ')
end

local function needlePts(cx, cy, angle, rTip, halfW)
    local tx, ty = polar(cx, cy, rTip, angle)
    local lx, ly = polar(cx, cy, 3.2, angle - 90)
    local rx, ry = polar(cx, cy, 3.2, angle + 90)
    lx, ly = cx + (lx - cx) + (0 - 0), cy + (ly - cy)
    -- Shift the base pair outward along the needle's own axis
    local bx, by = polar(cx, cy, 3.2, angle)
    local dx = bx - cx
    local dy = by - cy
    lx, ly = lx + dx, ly + dy
    rx, ry = rx + dx, ry + dy
    local tailX, tailY = polar(cx, cy, 5.2, angle + 180)
    return { { tx, ty }, { lx, ly }, { tailX, tailY }, { rx, ry } }
end

initPowerGauge = function(meter, gx, gy, accent)
    local r = 24.6
    showMeter(meter)
    local a0, span = -135, 270
    -- paths first, shapes second
    setOpt(meter, 'P1', absPath(arcPts(gx, gy, r, a0, a0 + 2, 4), false))
    setOpt(meter, 'P2', absPath(needlePts(gx, gy, a0, 23.6, 1.7), true))
    -- slot 1 stays the dummy shape (see DUMMY_SHAPE); real shapes start at 2
    SKIN:Bang('!SetOption', meter, 'Shape2',
        'Path P1 | Fill Color 0,0,0,0 | StrokeWidth ' .. sc(2.6) .. ' | Stroke Color ' .. col(accent) ..
        ' | StrokeStartCap Round | StrokeEndCap Round')
    SKIN:Bang('!SetOption', meter, 'Shape3', 'Path P2 | Fill Color ' .. col(accent) .. ' | StrokeWidth 0')
    SKIN:Bang('!SetOption', meter, 'Shape4',
        'Ellipse ' .. sc(gx) .. ',' .. sc(gy) .. ',' .. sc(2.7) .. ' | Fill Color ' .. col(C(230, 234, 240)) ..
        ' | StrokeWidth ' .. sc(0.7) .. ' | Stroke Color ' .. col(C(12, 14, 18)))
    SKIN:Bang('!UpdateMeter', meter)
    return { meter = meter, gx = gx, gy = gy, r = r, a0 = a0, span = span, accent = accent, shown = 0, text = -1 }
end

local function renderPowerGauge(g, value, labelMeter)
    value = clamp(value, 0, 100)
    local sweep = g.span * value / 100
    local pts
    if sweep < 1.2 then
        pts = arcPts(g.gx, g.gy, g.r, g.a0, g.a0 + 1.2, 1.2)
    else
        pts = arcPts(g.gx, g.gy, g.r, g.a0, g.a0 + sweep, 6)
    end
    setOpt(g.meter, 'P1', absPath(pts, false))
    setOpt(g.meter, 'P2', absPath(needlePts(g.gx, g.gy, g.a0 + sweep, 23.6, 1.7), true))
    SKIN:Bang('!UpdateMeter', g.meter)
    local rounded = math.floor(value + 0.5)
    if rounded ~= g.text then
        g.text = rounded
        setOpt(labelMeter, 'Text', tostring(rounded) .. '%')
        SKIN:Bang('!UpdateMeter', labelMeter)
    end
end

local function readPercent(measure)
    local m = SKIN:GetMeasure(measure)
    if not m then return 0 end
    local v = m:GetValue() or 0
    local lo = m:GetMinValue() or 0
    local hi = m:GetMaxValue() or 100
    if hi <= lo then return 0 end
    return clamp((v - lo) / (hi - lo) * 100, 0, 100)
end

local function updateGauges()
    local cpu = readPercent('MeasureCPU')
    local ram = readPercent('MeasureRAM')
    local cg, rgg = GAUGES.cpu, GAUGES.ram
    if cg then
        cg.shown = cg.shown + (cpu - cg.shown) * 0.22
        renderPowerGauge(cg, cg.shown, 'MeterSubVal2')
    end
    if rgg then
        rgg.shown = rgg.shown + (ram - rgg.shown) * 0.22
        renderPowerGauge(rgg, rgg.shown, 'MeterSubVal3')
    end
end

-- ---- variant dispatch ------------------------------------------------------

local BUILD = {}

BUILD[1] = buildDiver
BUILD[2] = buildOctagon
BUILD[3] = buildChrono
BUILD[4] = buildDress
BUILD[5] = buildOpenHeart

-- Rainmeter calls Initialize() once when the skin is loaded (build the chosen
-- variant and commit all static layers), then Update() on every skin tick
-- (Update=125 in Shared.inc). Update() returns the fraction of a second
-- (0..1) so the sweep stays in step with the wall clock.
function Initialize()
    S = tonumber(SKIN:GetVariable('Scale', '1.0')) or 1.0
    if S <= 0 then S = 1.0 end
    S = clamp(S, 0.3, 4.0)
    OX, OY = BASE_C * S, BASE_C * S
    VARIANT = math.floor(tonumber(SKIN:GetVariable('Variant', '1')) or 1)
    if not BUILD[VARIANT] then VARIANT = 1 end
    CITY = string.upper(SKIN:GetVariable('CityText', 'Alexandria') or 'Alexandria')

    GAUGES = {}
    balancePrims = nil
    hideOptionalMeters()

    local h, m, s = BUILD[VARIANT]()
    hourPrims, minutePrims, secondPrims = h, m, s
    initDynamic('MeterHandHour', hourPrims, OX, OY)
    initDynamic('MeterHandMinute', minutePrims, OX, OY)
    initDynamic('MeterHandSecond', secondPrims, OX, OY)

    if VARIANT == 3 and GAUGES.secPrims then
        initDynamic('MeterGaugeSEC', GAUGES.secPrims, OX - 62 * S, OY)
    end
    if VARIANT == 5 and balancePrims then
        initDynamic('MeterBalance', balancePrims, OX, OY + 52 * S)
    end

    resetClock()
    SKIN:Bang('!UpdateMeter', '*')
    SKIN:Bang('!Redraw')
end

function Update()
    readClock()
    updateHands()
    if VARIANT == 3 then updateGauges() end
    if VARIANT == 5 and balancePrims then
        local angle = 128 * math.sin(4 * math.pi * wallFrac)
        updateDynamic('MeterBalance', balancePrims, angle, OX, OY + 52 * S)
    end
    SKIN:Bang('!Redraw')
    return wallFrac
end

-- Called by the context-menu actions so a new variant inherits the current
-- window position instead of jumping to the top-left of the screen.
function SwitchVariant(file)
    local x, y = SKIN:GetX(), SKIN:GetY()
    SKIN:Bang('!DeactivateConfig', 'LuxuryWatch')
    SKIN:Bang('!ActivateConfig', 'LuxuryWatch', file)
    SKIN:Bang('!Move', tostring(x), tostring(y), 'LuxuryWatch')
end
