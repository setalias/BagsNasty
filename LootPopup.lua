-- LootPopup: what the loot key's popup looks like. Two pieces, both set on the Autoloot Popup page:
-- the plaque (the corpse's name, the key cap and the word Loot) and the marker below it (a beam
-- of light, sparkles and the like) that stands on the corpse. LootKey.lua decides when and where
-- it shows; the settings page draws the same pieces for its preview.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Popup = {}
ns.LootPopup = Popup

Popup.LOOKS = { { "name", L["Name and key"] }, { "plaque", L["Plaque"] }, { "ribbon", L["Ribbon"] },
	{ "key", L["Just the key"] } }
Popup.MARKS = { { "line", L["Line"] }, { "pin", L["Line and ball"] }, { "beam", L["Light beam"] },
	{ "sparkles", L["Sparkles"] }, { "fireflies", L["Fireflies"] }, { "ring", L["Ring"] }, { "none", L["None"] } }
Popup.FONTS = {
	{ "game", L["The game's font"] },
	{ "alegreya", "Alegreya Sans" },
	{ "morpheus", "Morpheus" },
	{ "skurri", "Skurri" },
	{ "arial", "Arial Narrow" },
}
Popup.MAX_LIGHTS = 14 -- the most lights one marker can have

local FONT_FILES = {
	alegreya = ns.MEDIA .. "fonts\\AlegreyaSans-MediumItalic.ttf",
	game = _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
	morpheus = "Fonts\\MORPHEUS.TTF",
	skurri = "Fonts\\skurri.ttf",
	arial = "Fonts\\ARIALN.TTF",
}
local GAP = 3 -- between the plaque and the top of its marker
local PAD = 12 -- around the text on the plaque's backing

local ruler -- measures text; never touches a nameplate, so its answers are never hidden

-- A saved number within its limits, or the default.
function Popup.Number(key, low, high)
	local v = tonumber(ns.db[key]) or ns.DEFAULTS[key]
	return math.max(low, math.min(high, v))
end

-- A saved color as three numbers.
local function Color(key)
	local c = ns.db[key]
	return c[1], c[2], c[3]
end

-- ---------------------------------------------------------------- the marker

-- A number from 0 to 1 that looks random but is always the same for the same i and turn.
local function Chance(i, turn)
	local v = math.sin(i * 12.9898 + turn * 78.233) * 43758.5453
	return v - math.floor(v)
end

-- Puts a light at x, y from the marker's foot. Sizes and places are in the marker's own scale.
local function Put(mark, light, x, y, w, h, alpha)
	local s = mark.scale
	light:ClearAllPoints()
	light:SetPoint("CENTER", mark, "BOTTOM", x * s, y * s)
	light:SetSize(math.max(1, w * s), math.max(1, h * s))
	light:SetAlpha(math.max(0, math.min(1, alpha)))
end

-- Each style: lights = the texture its small lights use, parts = what else it shows, and
-- Draw(mark, t, high), called every frame. t is in seconds, high is the marker's height in its
-- own scale.
local STYLES = {}

STYLES.beam = { lights = "star", parts = { "beam", "core", "glow" }, Draw = function(mark, t, high)
	local breath = math.sin(t * 1.7)
	Put(mark, mark.beam, 0, high / 2, 84, high, 0.88 + 0.12 * breath)
	Put(mark, mark.core, 0, high / 2, 26, high, 0.6 + 0.1 * breath)
	Put(mark, mark.glow, 0, 0, 190 + 8 * breath, 58, 0.9 + 0.1 * breath)
	for i = 1, mark.count do
		local way = (t / (3 + 2 * Chance(i, 1)) + Chance(i, 2)) % 1
		local size = 20 + 20 * Chance(i, 3)
		Put(mark, mark.light[i], 20 * math.sin(way * 5 + i * 2.4), way * high * 0.92, size, size,
			math.sin(way * math.pi))
	end
end }

STYLES.sparkles = { lights = "star", parts = {}, Draw = function(mark, t)
	for i = 1, mark.count do
		local clock = t / (1.1 + 0.9 * Chance(i, 1)) + Chance(i, 2)
		local turn = math.floor(clock)
		local bloom = math.sin((clock - turn) * math.pi)
		local size = (28 + 30 * Chance(i, turn + 3)) * (0.35 + 0.65 * bloom)
		-- A new place over the body each time.
		Put(mark, mark.light[i], (Chance(i, turn + 5) - 0.5) * 130, Chance(i, turn + 7) * 75, size, size, bloom)
	end
end }

STYLES.fireflies = { lights = "glow", parts = {}, Draw = function(mark, t)
	for i = 1, mark.count do
		local a, b = Chance(i, 1), Chance(i, 2)
		local x = 65 * math.sin(t * (0.25 + 0.3 * a) + i * 2.1) + 10 * math.sin(t * 1.3 + i)
		local y = 34 + 28 * math.sin(t * (0.35 + 0.3 * b) + i * 1.3)
		local shine = 0.5 + 0.5 * math.sin(t * (1.2 + a) + i * 1.7)
		Put(mark, mark.light[i], x, y, 34, 34, 0.15 + 0.85 * shine * shine)
	end
end }

STYLES.ring = { lights = "star", few = 0, parts = { "glow", "ring", "ring2" }, Draw = function(mark, t)
	Put(mark, mark.glow, 0, 0, 150, 46, 0.7)
	for n, ring in ipairs({ mark.ring, mark.ring2 }) do
		local way = (t / 2.4 + n / 2) % 1
		local w = 50 + 170 * way
		Put(mark, ring, 0, 0, w, w * 0.32, 1.6 * (1 - way) * math.min(1, way * 6))
	end
end }

STYLES.line = { lights = "star", few = 0, parts = { "stem" }, Draw = function(mark, _, high)
	mark.stem:SetHeight(math.max(1, high * mark.scale))
end }

STYLES.pin = { lights = "star", few = 0, parts = { "stem", "glow", "dot" }, Draw = function(mark, t, high)
	mark.stem:SetHeight(math.max(1, high * mark.scale))
	Put(mark, mark.dot, 0, 0, 12, 12, 1)
	Put(mark, mark.glow, 0, 0, 34, 34, 0.45 + 0.2 * math.sin(t * 2.2))
end }

local FILES = { star = ns.MEDIA .. "loot-star", glow = ns.MEDIA .. "loot-glow" }

-- One light texture. Off the pixel grid, or a small slow light moves in steps.
local function Light(mark, file, layer)
	local tex = mark:CreateTexture(nil, layer or "ARTWORK")
	if file then
		tex:SetTexture(file)
	end
	tex:SetBlendMode("ADD")
	tex:SetSnapToPixelGrid(false)
	tex:SetTexelSnappingBias(0)
	tex:Hide()
	return tex
end

-- A new marker. Its foot, the spot on the corpse, is the middle of its bottom edge.
function Popup.NewMark(parent)
	local mark = CreateFrame("Frame", nil, parent)
	mark:SetSize(10, 10)
	mark.style, mark.scale, mark.count = "none", 1, 0
	mark.beam = Light(mark, ns.MEDIA .. "loot-beam", "BACKGROUND")
	mark.core = Light(mark, ns.MEDIA .. "loot-beam", "BORDER")
	mark.glow = Light(mark, FILES.glow, "BACKGROUND")
	mark.ring = Light(mark, ns.MEDIA .. "loot-ring", "BORDER")
	mark.ring2 = Light(mark, ns.MEDIA .. "loot-ring", "BORDER")
	mark.stem = Kit.Tex(mark, { 1, 1, 1, 1 }, "BORDER")
	mark.stem:SetWidth(2)
	mark.stem:SetPoint("BOTTOM")
	mark.stem:Hide()
	mark.dot = mark:CreateTexture(nil, "ARTWORK")
	mark.dot:SetTexture(ns.MEDIA .. "loot-ball", nil, nil, "TRILINEAR")
	for _, part in ipairs({ mark.stem, mark.dot }) do -- off the pixel grid, or the ball loses its shape
		part:SetSnapToPixelGrid(false)
		part:SetTexelSnappingBias(0)
	end
	mark.dot:Hide()
	mark.light = {}
	return mark
end

-- Sets a marker up for a style, scale, number of lights and height (all in pixels on screen).
function Popup.SetMark(mark, style, scale, count, high)
	local def = STYLES[style]
	mark.style, mark.scale, mark.high = def and style or "none", scale, high
	mark.count = def and (def.few or math.min(count, Popup.MAX_LIGHTS)) or 0
	mark:SetHeight(math.max(1, high))
	local shown = {}
	for _, part in ipairs(def and def.parts or {}) do
		shown[part] = true
	end
	local r, g, b = Color("lootKeyMarkColor")
	for _, part in ipairs({ "beam", "glow", "ring", "ring2", "dot" }) do
		mark[part]:SetVertexColor(r, g, b)
		mark[part]:SetShown(shown[part] == true)
	end
	mark.stem:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0.25))
	mark.stem:SetShown(shown.stem == true)
	r, g, b = Color("lootKeySparkColor")
	mark.core:SetVertexColor(r, g, b)
	mark.core:SetShown(shown.core == true)
	for i = 1, math.max(mark.count, #mark.light) do
		mark.light[i] = mark.light[i] or Light(mark)
		mark.light[i]:SetShown(i <= mark.count)
		if i <= mark.count then
			mark.light[i]:SetTexture(FILES[def.lights])
			mark.light[i]:SetVertexColor(r, g, b)
		end
	end
	mark:SetShown(def ~= nil)
end

-- Moves a marker's lights to where they are at time t.
function Popup.DrawMark(mark, t)
	local def = STYLES[mark.style]
	if def then
		def.Draw(mark, t, mark.high / mark.scale)
	end
end

-- ---------------------------------------------------------------- the plaque

-- A line of text with a soft dark shadow, readable over any ground.
function Popup.Text(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT_FILES.game, 13, "")
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(1, -1)
	fs:SetWordWrap(false)
	return fs
end

-- The width of a line of our own text. Never given a name the game hides: its width would be
-- hidden too.
local function WidthOf(text, file, size, fallback)
	ruler = ruler or Popup.Text(CreateFrame("Frame", nil, UIParent))
	ruler:SetFont(file, size, "")
	ruler:SetText(text)
	local w = ruler:GetStringWidth()
	return type(w) == "number" and not Kit.IsSecret(w) and w or fallback
end

-- A new popup: the backing, the corpse's name, the key cap and its words, and the marker below.
function Popup.New(parent, name)
	local p = CreateFrame("Frame", name, parent)
	local level = p:GetFrameLevel() or 1
	local gold = Kit.COLORS.gold

	p.back = CreateFrame("Frame", nil, p)
	p.back:SetFrameLevel(level + 1)
	p.back:SetAllPoints()
	p.wash = p.back:CreateTexture(nil, "BACKGROUND")
	p.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
	p.wash:SetAllPoints()

	-- The plaque's thin frame.
	p.frame = CreateFrame("Frame", nil, p.back)
	p.frame:SetAllPoints()
	Kit.Outline(p.frame, gold)

	-- The ribbon: a thin gold line that fades out to the right, a gold left edge and the icon.
	local top = Kit.Tex(p.back, { 1, 1, 1, 1 }, "BORDER")
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	top:SetHeight(1)
	top:SetGradient("HORIZONTAL", CreateColor(gold[1], gold[2], gold[3], 0.9),
		CreateColor(gold[1], gold[2], gold[3], 0))
	local edge = Kit.Tex(p.back, gold, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(2)
	p.icon = p.back:CreateTexture(nil, "ARTWORK")
	p.icon:SetTexture(ns.MEDIA .. "icon")
	p.ribbon = { top, edge, p.icon }

	p.front = CreateFrame("Frame", nil, p)
	p.front:SetFrameLevel(level + 3)
	p.front:SetAllPoints()
	p.name = Popup.Text(p.front)
	p.row = CreateFrame("Frame", nil, p.front)
	p.cap = CreateFrame("Frame", nil, p.row)
	p.cap:SetPoint("LEFT")
	local face = Kit.Tex(p.cap, { 1, 1, 1, 1 }, "BACKGROUND")
	face:SetAllPoints()
	face:SetGradient("VERTICAL", CreateColor(0.10, 0.07, 0.04, 0.95), CreateColor(0.24, 0.18, 0.10, 0.95))
	p.rim = Kit.Outline(p.cap, gold)
	p.key = Popup.Text(p.cap)
	p.key:SetPoint("CENTER")
	p.word = Popup.Text(p.row)
	p.word:SetPoint("LEFT", p.cap, "RIGHT", 7, 0)
	p.space = Popup.Text(p.row)
	p.space:SetPoint("LEFT", p.word, "RIGHT", 9, 0)
	p.space:SetTextColor(Kit.COLORS.dim[1], Kit.COLORS.dim[2], Kit.COLORS.dim[3])

	p.mark = Popup.NewMark(p)
	p.mark:SetFrameLevel(level)
	p.mark:SetPoint("TOP", p, "BOTTOM", 0, -GAP)
	return p
end

-- Lays a popup out for the chosen look, font, size and colors.
-- name may be a hidden (secret) value: it is handed to the game as it is. word: what the key does.
-- space: the word on bag space, or "". reach: how far below the popup the corpse is, in pixels;
-- nil when that is unknown, and then there is no marker. zoom: how big things look out there.
function Popup.Paint(p, name, word, space, reach, zoom)
	local look = ns.db.lootKeyLook
	local file = FONT_FILES[ns.db.lootKeyFont] or FONT_FILES.game
	local size = Popup.Number("lootKeyFontSize", 10, 36)
	local small = math.max(10, math.floor(size * 0.72 + 0.5))
	local justKey, ribbon, plaque = look == "key", look == "ribbon", look == "plaque"
	local wordFile, wordSize = justKey and file or FONT_FILES.game, justKey and size or small
	p.name:SetFont(file, size, "")
	p.name:SetTextColor(Color("lootKeyNameColor"))
	p.key:SetFont(FONT_FILES.game, small, "")
	p.word:SetFont(wordFile, wordSize, "")
	p.space:SetFont(FONT_FILES.game, small, "")
	local r, g, b = Color("lootKeyCapColor")
	p.key:SetTextColor(r, g, b)
	p.rim({ r, g, b, 1 })

	local keyText = ns.Waypoint.Label(ns.db.lootKeyBind)
	p.key:SetText(keyText)
	p.word:SetText(word)
	p.space:SetText(space)
	local capH = small + 9
	local capW = math.max(capH, WidthOf(keyText, FONT_FILES.game, small, small) + 12)
	p.cap:SetSize(capW, capH)
	local rowW = capW + 7 + WidthOf(word, wordFile, wordSize, 30)
	if space ~= "" then
		rowW = rowW + 9 + WidthOf(space, FONT_FILES.game, small, 70)
	end
	p.row:SetSize(rowW, capH)

	local strength = Popup.Number("lootKeyBack", 0, 100) / 100
	r, g, b = Color("lootKeyBackColor")
	p.wash:SetGradient("HORIZONTAL", CreateColor(r, g, b, strength), CreateColor(r, g, b, ribbon and 0 or strength))
	p.wash:SetShown(ribbon or plaque)
	p.frame:SetShown(plaque)
	for _, part in ipairs(p.ribbon) do
		part:SetShown(ribbon)
	end
	p.name:SetShown(not justKey)
	p.name:ClearAllPoints()
	p.row:ClearAllPoints()
	if justKey then
		p:SetSize(rowW, capH)
		p.row:SetPoint("CENTER")
	else
		p.name:SetText(name)
		local h = size + 6 + capH
		if ribbon then
			p.icon:SetSize(h, h)
			p.icon:ClearAllPoints()
			p.icon:SetPoint("LEFT", 12, 0)
			p:SetSize(h + 24 + math.max(size * 11, rowW) + 30, h + 16)
			p.name:SetJustifyH("LEFT")
			p.name:SetPoint("TOPLEFT", h + 24, -7)
			p.name:SetPoint("TOPRIGHT", -10, -7)
			p.row:SetPoint("BOTTOMLEFT", h + 24, 8)
		else
			local pad = plaque and PAD or 0
			local nameW = size * 16
			if plaque then -- as wide as the name, when that may be measured
				nameW = Kit.IsSecret(name) and size * 11 or math.min(nameW, WidthOf(name, file, size, size * 11) + 4)
			end
			p:SetSize(math.max(nameW, rowW) + 2 * pad, h + (plaque and 16 or 0))
			p.name:SetJustifyH("CENTER")
			p.name:SetPoint("TOPLEFT", pad, plaque and -8 or 0)
			p.name:SetPoint("TOPRIGHT", -pad, plaque and -8 or 0)
			p.row:SetPoint("BOTTOM", 0, plaque and 8 or 0)
		end
	end
	p.mark:SetAlpha(Popup.Number("lootKeyMarkOpacity", 10, 100) / 100)
	Popup.SetMark(p.mark, reach and ns.db.lootKeyMark or "none", Popup.Number("lootKeyMarkSize", 50, 200) / 100
		* (zoom or 1), Popup.Number("lootKeyMarkCount", 1, Popup.MAX_LIGHTS), math.max(1, (reach or 1) - GAP))
end
