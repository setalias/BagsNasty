-- LootPopup: what the loot key's popup looks like. Two pieces, both set on the Autoloot Popup page:
-- the plaque (the corpse's name, the key cap and the word Loot) and the marker below it (a beam
-- of light, butterflies, fireworks and the like) that stands on the corpse. LootKey.lua decides when and where
-- it shows; the settings page draws the same pieces for its preview.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Popup = {}
ns.LootPopup = Popup

Popup.LOOKS = { { "name", L["Name and key"] }, { "plaque", L["Plaque"] }, { "ribbon", L["Ribbon"] },
	{ "key", L["Just the key"] }, { "dot", L["Just a dot"] }, { "none", L["Nothing"] } }
-- True for a look with words. Without any, only the marker says that there is loot.
function Popup.Worded()
	return ns.db.lootKeyLook ~= "dot" and ns.db.lootKeyLook ~= "none"
end
-- Every marker and its name, as the settings page shows them: the playful ones first, none last.
Popup.MARKS = {
	{ "butterflies", L["Butterflies"] }, { "ghosts", L["Ghost butterflies"] }, { "frogs", L["Frogs"] },
	{ "moths", L["Moths"] }, { "bats", L["Bats"] }, { "snail", L["Snail trail"] }, { "bubbles", L["Bubbles"] },
	{ "hearts", L["Hearts"] },
	{ "aurora", L["Aurora borealis"] },
	{ "felfire", L["Fel fire"] }, { "runes", L["Arcane runes"] }, { "spirit", L["Spirit wisp"] },
	{ "wisps", L["Wisps"] }, { "shadow", L["Shadow tendrils"] }, { "coin", L["Pixel coin"] },
	{ "bang", L["Treasure !"] }, { "d20", L["D20"] },
	{ "glitch", L["Glitch"] }, { "confetti", L["Confetti cannon"] }, { "spotlight", L["Stadium lights"] },
	{ "fireworks", L["Fireworks"] }, { "sparklers", L["Sparklers"] }, { "shamrocks", L["Shamrocks"] },
	{ "eggs", L["Easter eggs"] }, { "feathers", L["Turkey feathers"] },
	{ "snow", L["Snowflakes"] }, { "fireflies", L["Fireflies"] }, { "sparkles", L["Sparkles"] },
	{ "beam", L["Light beam"] }, { "ring", L["Ring"] }, { "pin", L["Line and ball"] }, { "line", L["Line"] },
	{ "none", L["None"] },
}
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
Popup.HINT_LOW, Popup.HINT_HIGH = 8, 30 -- the font size of "Target last", from and to
local HINT_FADE = 44 -- pixels its backing goes on past the words, fading out
local GAP = 3 -- between the plaque and the top of its marker
local TALL = 141 -- how far up a marker reaches at the usual camera distance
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

local WHITE = { 1, 1, 1 }

-- The colors a marker uses, one to three. Without color it is white.
function Popup.Colors(style)
	local key = "lootKey_" .. style .. "_Color"
	local list = {}
	for i = 1, Popup.Number(key .. "s", 0, 3) do
		list[i] = ns.db[key .. i]
	end
	list[1] = list[1] or WHITE
	return list
end

-- Color i of a list, starting over after the last.
local function Pick(list, i)
	return list[(i - 1) % #list + 1]
end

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
	alpha = math.max(0, math.min(1, alpha))
	light:SetAlpha(alpha)
	if light.lit then
		light.shine:SetAlpha(alpha * (light.glint or 1))
	end
end

-- Maps a light's picture, and the shine on it: four numbers (its edges) or eight (its corners).
local function Cut(light, ...)
	light:SetTexCoord(...)
	if light.lit then
		light.shine:SetTexCoord(...)
	end
end

-- Turns a light by an angle, against the clock, with its shine.
local function Turn(light, angle)
	light:SetRotation(angle)
	if light.lit then
		light.shine:SetRotation(angle)
	end
end

-- Each style: lights = the texture its small lights use, few = how many there are (else the
-- player's number), parts = what else it shows, own = the first color is for those parts, per =
-- textures for each light, pieces = the picture of each ({ picture, mirrored, own color, and the left
-- and right edge of its part of the picture }), and
-- Draw(mark, t, high), called every frame. t is in seconds, high is the marker's height in its
-- own scale.
local STYLES = {}
-- For the markers in LootMarks.lua.
Popup.STYLES, Popup.Put, Popup.Chance, Popup.FONT = STYLES, Put, Chance, FONT_FILES.game
Popup.Cut, Popup.Turn, Popup.Pick = Cut, Turn, Pick

STYLES.beam = { lights = "star", own = true, parts = { "beam", "core", "glow" }, Draw = function(mark, t, high)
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

-- Moves the corners of a light up (in pixels on screen): top left, bottom left, top right, bottom right.
local function Slant(light, ...)
	for k = 1, light.lit and 2 or 1 do
		local tex = k == 1 and light or light.shine
		if type(tex.SetVertexOffset) == "function" then
			for corner = 1, 4 do
				tex:SetVertexOffset(corner, 0, (select(corner, ...)))
			end
		end
	end
end
Popup.Slant = Slant

-- Puts a pair of wings, lights n and n + 1, one the mirror of the other. open: 1 flat, near 0 folded
-- up. lean: which wing is nearer and looks wider. dim: a folded wing turns out of the light (painted ones).
local function Wings(mark, n, x, y, size, open, lean, alpha, dim)
	local left, right = size * 0.85 * open * (1 - lean), size * 0.85 * open * (1 + lean)
	local lift = 0.42 * size * mark.scale * math.sqrt(math.max(0, 1 - open * open))
	Put(mark, mark.light[n], x - left / 2, y, left, size, alpha)
	Put(mark, mark.light[n + 1], x + right / 2, y, right, size, alpha)
	for k = 0, 1 do
		local wing = mark.light[n + k]
		-- The outer edge goes up, so a folded wing points at you and does not just get narrow.
		local up = lift * (1 + (k == 0 and -lean or lean))
		Slant(wing, k == 0 and up or 0, k == 0 and up or 0, k == 1 and up or 0, k == 1 and up or 0)
		if dim and wing.tint then
			-- The left one faces the light when the wings go up, the right one turns away from it.
			local bright = 1 - (1 - open) * (k == 0 and 0.12 or 0.42)
			wing:SetVertexColor(wing.tint[1] * bright, wing.tint[2] * bright, wing.tint[3] * bright)
			wing.glint = open
		end
	end
end

-- Butterflies: wings and a body. blend: painted, not light, so they show their colors on bright ground too.
local BODY = { 0.62, 0.48, 0.38 } -- of a butterfly
local INSECT = { { "wing", true }, { "wing" }, { "bug", false, BODY } }
STYLES.butterflies = { pieces = INSECT, per = 3, blend = "BLEND", parts = {}, Draw = function(mark, t)
	for i = 1, mark.count do
		local a, b, c = Chance(i, 1), Chance(i, 2), Chance(i, 3)
		local x = 58 * math.sin(t * (0.3 + 0.25 * a) + i * 2.4) + 9 * math.sin(t * 1.9 + i)
		local y = 42 + 32 * math.sin(t * (0.4 + 0.3 * b) + i * 1.7) + 4 * math.sin(t * (4 + a) + i)
		-- Quick beats, then a short glide on open wings.
		local glide = math.max(0, math.sin(t * (0.7 + 0.4 * c) + i * 1.1) * 2 - 1)
		local open = glide + (1 - glide) * (0.22 + 0.78 * math.abs(math.sin(t * (6 + 2 * b) + i)))
		-- Some fly in front, large and clear, others behind the body, small and dimmer; they change places.
		local near = 0.5 + 0.5 * math.sin(t * (0.35 + 0.2 * c) + i * 2.9)
		local size = 15 + 5 * c + 9 * near
		local seen = 0.8 + 0.2 * near
		local lean = 0.16 * math.sin(t * (0.3 + 0.25 * a) + i * 2.4 + 1.6) -- the far wing looks narrower
		local n = i * 3 - 2
		Wings(mark, n, x, y, size, open, lean, seen, true)
		Put(mark, mark.light[n + 2], x, y, size * 0.8, size * 0.8, seen)
	end
end }

-- Ghost butterflies: made of light, they rise out of the body with slow wings and fade away. Each has
-- a soft glow around it and a faint echo of its wings a moment behind.
STYLES.ghosts = { pieces = { { "wing", true }, { "wing" }, { "glow" }, { "wing", true }, { "wing" } },
	per = 5, parts = {}, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local a, c = Chance(i, 1), Chance(i, 3)
		local n, size, pace = i * 5 - 4, 21 + 8 * c, 5 + 2.5 * a
		local clock = t / pace + i / mark.count
		local start = (Chance(i, math.floor(clock) + 4) - 0.5) * 90
		-- The butterfly as it was `ago` seconds before now.
		local function Pose(first, ago, alpha)
			local way = math.max(0, clock % 1 - ago / pace)
			local x = start + 20 * math.sin(way * 7 + i * 1.9)
			local y = 6 + way * high * 0.95 + 3 * math.sin((t - ago) * 2.4 + i)
			local open = 0.3 + 0.7 * math.abs(math.sin((t - ago) * (2.4 + a) + i))
			local shine = math.sin(way * math.pi) * alpha
			Wings(mark, first, x, y, size, open, 0.16 * math.cos(way * 7 + i * 1.9), shine)
			return x, y, shine
		end
		Pose(n + 3, 0.35, 0.3)
		local x, y, shine = Pose(n, 0, 0.85)
		Put(mark, mark.light[n + 2], x, y, size * 2.7, size * 2.7, shine * 0.55)
	end
end }

-- A rocket climbs from the body, bursts and rains down, each time in another place and color.
-- Its first light is the rocket and then the flash, the others are the sparks.
local SPARKS, CLIMB = 16, 0.22
STYLES.fireworks = { lights = "star", pieces = { { "glow" } }, per = SPARKS + 1, parts = {}, Thin = function(count)
	return math.ceil(count / 2)
end, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local clock = t / (2 + 0.7 * Chance(i, 1)) + i / mark.count
		local turn = math.floor(clock)
		local way = clock - turn
		local first = (i - 1) * (SPARKS + 1) + 1
		if mark.turns[i] ~= turn then
			mark.turns[i] = turn
			local c = Pick(mark.colors, i + turn)
			for n = first, first + SPARKS do
				mark.light[n]:SetVertexColor(c[1], c[2], c[3])
			end
		end
		local x, y = (Chance(i, turn + 3) - 0.5) * 110, high * (0.5 + 0.4 * Chance(i, turn + 5))
		local p = (way - CLIMB) / (1 - CLIMB)
		if p < 0 then
			local up = 1 - (way / CLIMB - 1) ^ 2
			Put(mark, mark.light[first], x * (0.3 + 0.7 * up), y * up, 26, 34, 1)
		else
			local flash = math.max(0, 1 - p / 0.6)
			Put(mark, mark.light[first], x, y, 170 - 80 * flash, 170 - 80 * flash, flash * flash)
		end
		local out = p > 0 and 1 - (1 - p) ^ 3 or 0
		for n = 1, SPARKS do
			local angle = (n + Chance(i, turn + 9)) / SPARKS * 2 * math.pi
			-- Every other spark flies less far, so the burst is full and not a ring.
			local reach = (n % 2 == 0 and 62 or 36) * (0.85 + 0.3 * Chance(n, turn + i)) * out
			local shine = p < 0 and 0 or math.min(1, 2.2 * (1 - p)) * (1 - 0.35 * p * (1 + math.sin(t * 17 + n * 2.3)))
			local size = 44 - 14 * p
			Put(mark, mark.light[first + n], x + math.cos(angle) * reach,
				y + math.sin(angle) * reach - 24 * math.max(0, p) ^ 2, size, size, shine)
		end
	end
end }

-- Moths circle a warm light, close and restless.
STYLES.moths = { own = true, pieces = INSECT, per = 3, blend = "BLEND", parts = { "glow" }, Draw = function(mark, t)
	Put(mark, mark.glow, 0, 40, 92 + 5 * math.sin(t * 2.3), 92 + 5 * math.sin(t * 2.3), 0.75 + 0.1 * math.sin(t * 7))
	for i = 1, mark.count do
		local a, c = Chance(i, 1), Chance(i, 3)
		local angle = t * (1.1 + 0.9 * a) * (i % 2 == 0 and 1 or -1) + i * 2.1
		local far = 24 + 20 * c + 7 * math.sin(t * (2.7 + a) + i)
		local x = math.cos(angle) * far + 3 * math.sin(t * 9 + i)
		local y = 40 + math.sin(angle) * far * 0.75 + 3 * math.sin(t * 11 + i * 2)
		local size, n = 13 + 5 * c, i * 3 - 2
		Wings(mark, n, x, y, size, 0.35 + 0.65 * math.abs(math.sin(t * (13 + 4 * a) + i)), 0.1 * math.sin(angle), 1, true)
		Put(mark, mark.light[n + 2], x, y, size * 0.8, size * 0.8, 1)
	end
end }

-- Wisps: soft lights that swirl up around the body, each with a tail.
STYLES.wisps = { lights = "glow", per = 5, parts = {}, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local a, pace = Chance(i, 1), 4.5 + 2 * Chance(i, 2)
		for n = 1, 5 do
			local ago = (n - 1) * 0.09
			local way = ((t - ago) / pace + i / mark.count) % 1
			local angle = way * 9 + i * 2.4
			local size = (n == 1 and 34 or 30 - 4 * n) * (1 + 0.15 * math.sin(t * 5 + i))
			Put(mark, mark.light[(i - 1) * 5 + n], math.cos(angle) * (18 + 34 * a) * (1 - 0.5 * way),
				8 + way * high * 0.8 + 7 * math.sin(angle), size, size, math.sin(way * math.pi) * (n == 1 and 1 or 0.7 - 0.12 * n))
		end
	end
end }

-- Frogs sit, breathe, and now and then hop to another spot around the body.
STYLES.frogs = { lights = "frog", blend = "BLEND", parts = {}, Thin = function(count)
	return math.ceil(count * 0.7)
end, Draw = function(mark, t)
	for i = 1, mark.count do
		local clock = t / (1.6 + 1.3 * Chance(i, 1)) + Chance(i, 2)
		local turn = math.floor(clock)
		local hop = math.max(0, (clock - turn - 0.65) / 0.35)
		-- Where it sits after its n-th hop: its own lane, so they don't pile up.
		local function Spot(n)
			return (i - 0.5) / mark.count * 130 - 65 + (Chance(i, n + 3) - 0.5) * 34, 8 + 26 * Chance(i, n + 5)
		end
		local x1, y1 = Spot(turn)
		local x2, y2 = Spot(turn + 1)
		local size = 25 + 7 * Chance(i, 3)
		local tall = hop > 0 and 1 + 0.18 * math.sin(hop * math.pi) or 1 + 0.03 * math.sin(t * 4 + i)
		Put(mark, mark.light[i], x1 + (x2 - x1) * hop, y1 + (y2 - y1) * hop + 30 * math.sin(hop * math.pi),
			size * (2 - tall), size * tall, 1)
	end
end }

-- Shows a light's picture as a flat thing in the room: turned by spin in its own plane, then tipped by
-- lean (up to about 1) around an axis. All corners are mapped, so it moves smoothly.
local function Tip(light, axis, lean, spin)
	local ax, ay = -math.sin(axis), math.cos(axis) -- the way it gets narrower
	local more = 1 / math.max(0.3, math.cos(lean)) - 1
	local c, s = math.cos(spin), math.sin(spin)
	local function Corner(x, y)
		local k = (x * ax + y * ay) * more
		x, y = x + k * ax, y + k * ay
		return 0.5 + x * c + y * s, 0.5 + x * s - y * c
	end
	local ulx, uly = Corner(-0.5, 0.5)
	local llx, lly = Corner(-0.5, -0.5)
	local urx, ury = Corner(0.5, 0.5)
	local lrx, lry = Corner(0.5, -0.5)
	Cut(light, ulx, uly, llx, lly, urx, ury, lrx, lry)
end

-- Snowflakes of cut ice tumble from the plaque to the body. The near ones are large, clear and quick, the
-- far ones small, faint and slow, and each glints white as it turns through the light.
STYLES.snow = { lights = "snow", blend = "BLEND", parts = {},
	Thin = function(count)
		return count * 2
	end, Draw = function(mark, t, high)
		for i = 1, mark.count do
			local near = Chance(i, 3)
			local clock = t / (7 - 3.2 * near) + Chance(i, 2)
			local turn = math.floor(clock)
			local way = clock - turn
			local size = 15 + 19 * near * near
			local x = (Chance(i, turn + 4) - 0.5) * (120 + 40 * near) + 9 * math.sin(t * 1.1 + i * 2)
			local y = (1 - way) * high * 0.95
			local seen = math.min(1, way * 6, (1 - way) * 4) * (0.6 + 0.4 * near)
			local axis = 2 * math.pi * Chance(i, 6) + t * 0.25 * (i % 2 == 0 and -1 or 1)
			local lean = math.sin(t * (0.9 + 0.8 * Chance(i, 7)) + i * 2)
			local spin = 0.45 * math.sin(t * (0.5 + 0.4 * Chance(i, 8)) + i)
			local light = mark.light[i]
			light.glint = 0.35 + 0.65 * math.max(0, math.cos(lean * 2 - 1)) ^ 6
			Tip(light, axis, lean, spin)
			Put(mark, light, x, y, size, size, seen)
		end
	end }

-- Hearts float up and beat.
STYLES.hearts = { lights = "heart", blend = "BLEND", parts = {}, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local clock = t / (3.2 + 2 * Chance(i, 1)) + i / mark.count
		local turn = math.floor(clock)
		local way = clock - turn
		local beat = 1 + 0.12 * math.max(0, math.sin(t * 6 + i)) ^ 3
		local size = (14 + 12 * Chance(i, 3)) * beat * math.min(1, 0.4 + way * 3)
		Put(mark, mark.light[i], (Chance(i, turn + 4) - 0.5) * 100 + 10 * math.sin(way * 8 + i), 4 + way * high * 0.9,
			size, size, math.min(1, (1 - way) * 2.5))
	end
end }

-- Bats flap around an orange glow.
STYLES.bats = { own = true, pieces = { { "bat", true }, { "bat" } }, per = 2, blend = "BLEND", parts = { "glow" },
	Draw = function(mark, t)
		Put(mark, mark.glow, 0, 14, 170, 80, 0.75 + 0.1 * math.sin(t * 5) + 0.08 * math.sin(t * 13))
		for i = 1, mark.count do
			local a, b, c = Chance(i, 1), Chance(i, 2), Chance(i, 3)
			local x = 66 * math.sin(t * (0.6 + 0.5 * a) + i * 2.2)
			local y = 46 + 32 * math.sin(t * (0.9 + 0.5 * b) + i * 1.4) + 4 * math.sin(t * 8 + i)
			Wings(mark, i * 2 - 1, x, y, 21 + 8 * c, 0.5 + 0.5 * math.abs(math.sin(t * (7 + 3 * a) + i)), 0, 1, true)
		end
	end }

-- The line's height. In three colors it is two pieces, one above the other.
local function DrawStem(mark, high)
	local h = math.max(1, high * mark.scale)
	mark.stem:SetHeight(#mark.colors == 3 and h / 2 or h)
	mark.stem2:SetHeight(h / 2)
end

STYLES.line = { lights = "star", few = 0, parts = { "stem" }, Draw = function(mark, _, high)
	DrawStem(mark, high)
end }

STYLES.pin = { lights = "star", few = 0, parts = { "stem", "glow", "dot" }, Draw = function(mark, t, high)
	DrawStem(mark, high)
	Put(mark, mark.dot, 0, 0, 12, 12, 1)
	Put(mark, mark.glow, 0, 0, 34, 34, 0.45 + 0.2 * math.sin(t * 2.2))
end }

local DOT = 11 -- the size of the look "Just a dot"
local FILES = {}
for _, name in ipairs({ "star", "glow", "wing", "bug", "ball", "frog", "snow", "heart", "bat", "flame",
	"quest", "crown", "pixelcoin", "bang", "scan", "d20", "runes", "snail", "bubble", "paper", "search",
	"shamrock", "egg", "feather", "aurora" }) do
	FILES[name] = ns.MEDIA .. "loot-" .. name
end
-- Painted things with a white light on them, a picture of its own that keeps its color (loot-<name>shine).
local SHINES = { wing = true, frog = true, snow = true, heart = true, bang = true, snail = true, shamrock = true,
	egg = true }
local HEAT = { { 1, 0.74, 0.22 }, { 1, 0.40, 0.08 }, { 0.30, 0.58, 1 } } -- the flames of a kill streak
local FLAMES = 7

-- One light texture. Off the pixel grid, or a small slow light moves in steps.
local function Light(mark, file, layer)
	local tex = mark:CreateTexture(nil, layer or "ARTWORK")
	if file then
		tex:SetTexture(file)
	end
	tex:SetBlendMode("ADD")
	tex.lit, tex.shine, tex.glint, tex.tint = false, false, false, false -- see DressLight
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
	mark.colors, mark.turns = { WHITE }, {}
	mark.beam = Light(mark, ns.MEDIA .. "loot-beam", "BACKGROUND")
	mark.core = Light(mark, ns.MEDIA .. "loot-beam", "BORDER")
	mark.glow = Light(mark, FILES.glow, "BACKGROUND")
	mark.ring = Light(mark, ns.MEDIA .. "loot-ring", "BORDER")
	mark.ring2 = Light(mark, ns.MEDIA .. "loot-ring", "BORDER")
	for _, part in ipairs({ "stem", "stem2" }) do
		mark[part] = Kit.Tex(mark, { 1, 1, 1, 1 }, "BORDER")
		mark[part]:SetWidth(2)
		mark[part]:Hide()
	end
	mark.stem:SetPoint("BOTTOM")
	mark.stem2:SetPoint("BOTTOM", mark.stem, "TOP")
	mark.dot = mark:CreateTexture(nil, "ARTWORK")
	mark.dot:SetTexture(FILES.ball, nil, nil, "TRILINEAR")
	for _, part in ipairs({ mark.stem, mark.stem2, mark.dot }) do -- off the pixel grid, or the ball loses its shape
		part:SetSnapToPixelGrid(false)
		part:SetTexelSnappingBias(0)
	end
	mark.dot.lit = false
	mark.dot:Hide()
	mark.number = mark:CreateFontString(nil, "OVERLAY") -- the die's
	mark.number:SetFont(FONT_FILES.game, 13, "OUTLINE")
	mark.number:Hide()
	mark.light, mark.flame = {}, {}
	return mark
end

-- Gives light n of a marker its picture and color.
local function DressLight(mark, def, n)
	local light = mark.light[n]
	local per = def.per or 1
	local i = math.floor((n - 1) / per) + 1
	local piece = def.pieces and def.pieces[(n - 1) % per + 1] or { def.lights }
	light:SetTexture(FILES[piece[1]], nil, nil, piece[1] == "pixelcoin" and "NEAREST" or "TRILINEAR")
	-- The light on top of it, for painted things: it moves and turns with the light.
	light.lit = def.blend == "BLEND" and SHINES[piece[1]] or false
	light.glint = false
	if light.lit and not light.shine then
		light.shine = Light(mark)
		light.shine:SetAllPoints(light)
		light.shine:SetBlendMode("BLEND")
	end
	if light.shine then
		light.shine:SetShown(light.lit)
		if light.lit then
			light.shine:SetTexture(FILES[piece[1]] .. "shine", nil, nil, "TRILINEAR")
		end
	end
	Turn(light, 0) -- the light may have been another marker's
	Slant(light, 0, 0, 0, 0)
	local from, to = piece[4] or 0, piece[5] or 1
	Cut(light, piece[2] and to or from, piece[2] and from or to, 0, 1)
	light:SetBlendMode(def.blend or "ADD")
	light:SetDrawLayer("ARTWORK", piece[3] and 2 or 0)
	if light.lit then
		light.shine:SetDrawLayer("ARTWORK", 1)
	end
	local c = piece[3] or Pick(mark.colors, i)
	if def.own and not piece[3] and #mark.colors > 1 then -- the first color is the beam's (the lamp's) own
		c = mark.colors[2 + (i - 1) % (#mark.colors - 1)]
	end
	light:SetVertexColor(c[1], c[2], c[3])
	light.tint = c
	if def.Dress then
		def.Dress(mark, light, n)
	end
end

-- The flames of a kill streak around a marker's foot. heat: 0 (none) to 3.
local function SetHeat(mark, heat)
	mark.heat = heat
	for i = 1, heat > 0 and FLAMES or #mark.flame do
		mark.flame[i] = mark.flame[i] or Light(mark, FILES.flame)
		mark.flame[i]:SetShown(heat > 0)
		if heat > 0 then
			mark.flame[i]:SetVertexColor(unpack(HEAT[heat]))
		end
	end
end

-- Moves the flames.
local function DrawHeat(mark, t)
	for i = 1, FLAMES do
		local x = (i - (FLAMES + 1) / 2) / FLAMES * 2 -- -1 to 1, the tallest in the middle
		local flick = 0.8 + 0.2 * math.sin(t * (9 + 3 * Chance(i, 1)) + i * 2) + 0.12 * math.sin(t * 23 + i)
		local h = (34 + 12 * mark.heat) * (1 - 0.55 * x * x) * flick
		Put(mark, mark.flame[i], x * 44 + 2 * math.sin(t * 6 + i), h / 2 - 6, 30, h, 0.85)
	end
end

-- Sets a marker up for a style, scale, number of lights and height (all in pixels on screen).
-- extras (LootFun.Extras, optional): color, in place of its own, heat, the kill streak, and epic, for
-- the die.
function Popup.SetMark(mark, style, scale, count, high, extras)
	local def = STYLES[style]
	mark.style, mark.scale, mark.high = def and style or "none", scale, high
	count = math.min(count, Popup.MAX_LIGHTS)
	mark.count = def and (def.few or def.Thin and def.Thin(count) or count) or 0
	mark.colors, mark.turns = def and Popup.Colors(style) or { WHITE }, {}
	if extras and extras.color then
		mark.colors = { extras.color }
	end
	mark.epic, mark.rollAt = extras and extras.epic or false, false
	mark.number:Hide()
	SetHeat(mark, extras and extras.heat or 0)
	mark:SetHeight(math.max(1, high))
	local shown = {}
	for _, part in ipairs(def and def.parts or {}) do
		shown[part] = true
	end
	local one, two, three = Pick(mark.colors, 1), Pick(mark.colors, 2), Pick(mark.colors, 3)
	for part, c in pairs({ beam = one, glow = one, ring = one, dot = one, ring2 = two, core = two }) do
		mark[part]:SetVertexColor(c[1], c[2], c[3])
		mark[part]:SetShown(shown[part] == true)
	end
	-- The line fades towards the plaque, through all its colors.
	local split = #mark.colors == 3
	mark.stem:SetGradient("VERTICAL", CreateColor(one[1], one[2], one[3], 1),
		CreateColor(two[1], two[2], two[3], split and 0.62 or 0.25))
	mark.stem2:SetGradient("VERTICAL", CreateColor(two[1], two[2], two[3], 0.62),
		CreateColor(three[1], three[2], three[3], 0.25))
	mark.stem:SetShown(shown.stem == true)
	mark.stem2:SetShown(shown.stem == true and split)
	local used = mark.count * (def and def.per or 1)
	for n = 1, math.max(used, #mark.light) do
		mark.light[n] = mark.light[n] or Light(mark)
		mark.light[n]:SetShown(n <= used)
		if n <= used then
			DressLight(mark, def, n)
		elseif mark.light[n].shine then
			mark.light[n].shine:Hide()
		end
	end
	mark:SetShown(def ~= nil or mark.heat > 0)
end

-- True when the player can say how many lights a marker has.
function Popup.Counts(style)
	return STYLES[style] ~= nil and not STYLES[style].few
end

-- Moves a marker's lights to where they are at time t.
function Popup.DrawMark(mark, t)
	local def = STYLES[mark.style]
	if def then
		def.Draw(mark, t, mark.high / mark.scale)
	end
	if mark.heat > 0 then
		DrawHeat(mark, t)
	end
end

-- ---------------------------------------------------------------- the burst

-- A burst for a rare drop: a flash, a ring and sparks, once. It lives on its own, because the popup
-- goes as soon as the corpse is empty.
local BURST, BURST_SPARKS = 1.2, 20 -- seconds, most sparks

-- Moves a burst along; over: it hides itself.
local function DrawBurst(b)
	local p = (GetTime() - b.since) / BURST
	if p >= 1 then
		b:Hide()
		return
	end
	local out = 1 - (1 - p) ^ 3
	Put(b, b.glow, 0, 0, 90 + 150 * out, 90 + 150 * out, (1 - p) ^ 2)
	Put(b, b.ring, 0, 0, 40 + 210 * out, (40 + 210 * out) * 0.45, 1.3 * (1 - p) ^ 1.5)
	for i = 1, b.count do
		local angle = (i + Chance(i, 1) * 0.6) / b.count * 2 * math.pi
		local reach = (i % 2 == 0 and 105 or 62) * (0.8 + 0.35 * Chance(i, 2)) * out
		local size = 48 - 18 * p
		Put(b, b.light[i], math.cos(angle) * reach, math.sin(angle) * reach * 0.85 + 26 * out - 60 * p * p, size, size,
			math.min(1, 2 * (1 - p)) * (1 - 0.3 * p * (1 + math.sin(p * 40 + i * 2.3))))
	end
end

-- A new burst, hidden. Anchored by its middle.
function Popup.NewBurst()
	local b = CreateFrame("Frame", nil, UIParent)
	b:SetSize(1, 1)
	b:SetFrameStrata("MEDIUM")
	b:Hide()
	b.glow, b.ring, b.light = Light(b, FILES.glow, "BACKGROUND"), Light(b, ns.MEDIA .. "loot-ring", "BORDER"), {}
	b.glow:Show()
	b.ring:Show()
	for i = 1, BURST_SPARKS do
		b.light[i] = Light(b, FILES.star)
	end
	b:SetScript("OnUpdate", DrawBurst)
	return b
end

-- Lights a burst in a color. quality: 3 (rare) to 5 (legendary), larger each time. quiet: half the
-- size, faint and without the ring.
function Popup.StartBurst(b, color, quality, quiet)
	b.since, b.scale = GetTime(), (0.25 + 0.16 * quality) * (quiet and 0.5 or 1)
	b.count = quiet and 8 or 5 * quality - 5
	b:SetAlpha(quiet and 0.4 or 0.65)
	b.ring:SetShown(not quiet)
	for i, light in ipairs(b.light) do
		light:SetShown(i <= b.count)
		light:SetVertexColor(color[1], color[2], color[3])
	end
	b.glow:SetVertexColor(color[1], color[2], color[3])
	b.ring:SetVertexColor(color[1], color[2], color[3])
	b:Show()
	DrawBurst(b)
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

-- A key cap, painted (media/art/key-cap.png, tools/make-lootpin.py). For a long key name its two halves
-- move apart and the column between them is stretched. Fit(w, h): the cap's size.
local function NewCap(parent)
	local cap = CreateFrame("Frame", nil, parent)
	local t = {}
	for n = 1, 3 do
		t[n] = cap:CreateTexture(nil, "BACKGROUND")
		t[n]:SetTexture(ns.MEDIA .. "loot-cap", nil, nil, "TRILINEAR")
		t[n]:SetSnapToPixelGrid(false)
		t[n]:SetTexelSnappingBias(0)
	end
	t[1]:SetPoint("TOPLEFT")
	t[2]:SetTexCoord(0.49, 0.51, 0, 1)
	t[3]:SetPoint("TOPRIGHT")
	t[3]:SetTexCoord(0.5, 1, 0, 1)
	function cap.Fit(w, h)
		cap:SetSize(w, h)
		local long = w > h
		t[1]:SetSize(long and h / 2 or w, h)
		t[1]:SetTexCoord(0, long and 0.5 or 1, 0, 1)
		t[2]:ClearAllPoints()
		t[2]:SetPoint("TOPLEFT", h / 2, 0)
		t[2]:SetSize(math.max(1, w - h), h)
		t[2]:SetShown(long)
		t[3]:SetSize(h / 2, h)
		t[3]:SetShown(long)
	end
	return cap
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

	-- Up to three thin stripes along the bottom, in the marker's colors.
	p.stripes = {}
	for i = 1, 3 do
		p.stripes[i] = Kit.Tex(p.back, { 1, 1, 1, 1 }, "ARTWORK")
		p.stripes[i]:SetHeight(2)
	end

	p.front = CreateFrame("Frame", nil, p)
	p.front:SetFrameLevel(level + 3)
	p.front:SetAllPoints()
	p.name = Popup.Text(p.front)
	p.row = CreateFrame("Frame", nil, p.front)
	p.cap = NewCap(p.row)
	p.cap:SetPoint("LEFT")
	p.key = Popup.Text(p.cap)
	p.key:SetPoint("CENTER")
	p.word = Popup.Text(p.row)
	p.word:SetPoint("LEFT", p.cap, "RIGHT", 7, 0)
	p.space = Popup.Text(p.row)
	p.space:SetPoint("LEFT", p.word, "RIGHT", 9, 0)
	p.space:SetTextColor(Kit.COLORS.dim[1], Kit.COLORS.dim[2], Kit.COLORS.dim[3])

	p.dot = p.front:CreateTexture(nil, "ARTWORK")
	p.dot:SetTexture(FILES.ball, nil, nil, "TRILINEAR")
	p.dot:SetSnapToPixelGrid(false)
	p.dot:SetTexelSnappingBias(0)
	p.dot:SetSize(DOT, DOT)
	p.dot:SetPoint("CENTER")
	p.dot:Hide()

	-- What a corpse is, above the name: the quest mark and the crown.
	p.badges = {}
	for _, kind in ipairs({ "quest", "crown" }) do
		local badge = p.front:CreateTexture(nil, "OVERLAY")
		badge:SetTexture(FILES[kind], nil, nil, "TRILINEAR")
		badge:Hide()
		p.badges[kind] = badge
	end

	p.mark = Popup.NewMark(p)
	p.mark:SetFrameLevel(level)
	p.mark:SetPoint("TOP", p, "BOTTOM", 0, -GAP)
	return p
end

-- A really small popup that offers one more press: the key, a word, and along its bottom edge a very
-- thin bar that runs out. Paint(word, left): left goes from 1 to 0.
function Popup.NewHint(parent)
	local gold = Kit.COLORS.gold
	local h = CreateFrame("Frame", nil, parent)
	h:SetFrameStrata("DIALOG") -- over other addons' bars
	h:EnableMouse(false)
	h:Hide()

	-- A picture in two halves that is strongest in the middle and fades out to both ends.
	local function Fading(layer, color, strength)
		local halves = {}
		for n, side in ipairs({ "RIGHT", "LEFT" }) do
			local t = h:CreateTexture(nil, layer)
			t:SetTexture("Interface\\Buttons\\WHITE8X8")
			local full = CreateColor(color[1], color[2], color[3], strength)
			local none = CreateColor(color[1], color[2], color[3], 0)
			t:SetGradient("HORIZONTAL", n == 1 and none or full, n == 1 and full or none)
			halves[n] = t
			halves[side] = t
		end
		return halves
	end
	-- The backing is even behind the words and fades out beside them.
	local dark = { 0.05, 0.03, 0.08, 0.8 }
	local wash, middle = Fading("BACKGROUND", dark, dark[4]), Kit.Tex(h, dark, "BACKGROUND")
	middle:SetPoint("TOPLEFT", HINT_FADE, 0)
	middle:SetPoint("BOTTOMRIGHT", -HINT_FADE, 0)
	wash.RIGHT:SetPoint("TOPLEFT")
	wash.RIGHT:SetPoint("BOTTOMLEFT")
	wash.LEFT:SetPoint("TOPRIGHT")
	wash.LEFT:SetPoint("BOTTOMRIGHT")
	for n = 1, 2 do
		wash[n]:SetWidth(HINT_FADE)
	end
	local top = Fading("BORDER", gold, 0.45)
	top.RIGHT:SetPoint("TOPRIGHT", h, "TOP")
	top.LEFT:SetPoint("TOPLEFT", h, "TOP")
	-- The time left: a faint line, and a bright one on it that closes in on the middle.
	local rail, bar = Fading("BORDER", gold, 0.25), Fading("ARTWORK", gold, 1)
	for _, line in ipairs({ rail, bar }) do
		line.RIGHT:SetPoint("BOTTOMRIGHT", h, "BOTTOM")
		line.LEFT:SetPoint("BOTTOMLEFT", h, "BOTTOM")
	end
	for n = 1, 2 do
		top[n]:SetHeight(1)
		rail[n]:SetHeight(1)
		bar[n]:SetHeight(2)
	end

	local cap = NewCap(h)
	local letter = CreateFrame("Frame", nil, h)
	letter:SetFrameLevel((cap:GetFrameLevel() or 1) + 1)
	letter:SetAllPoints(cap)
	local key, text = Popup.Text(letter), Popup.Text(h)
	key:SetPoint("CENTER", 0, 1)
	text:SetTextColor(1, 0.96, 0.88)
	text:SetPoint("LEFT", cap, "RIGHT", 8, 0)

	local half = 80
	function h.Paint(word, left)
		local label = ns.Waypoint.Label(ns.db.lootKeyBind)
		local size = Popup.Number("lootKeyBackSize", Popup.HINT_LOW, Popup.HINT_HIGH)
		if h.shows ~= label .. word .. size then
			h.shows = label .. word .. size
			key:SetFont(FONT_FILES.game, size - 1, "")
			text:SetFont(FONT_FILES.game, size, "")
			key:SetText(label)
			text:SetText(word)
			local capH = size + 8
			local capW = math.max(capH, WidthOf(label, FONT_FILES.game, size - 1, 10) + 12)
			local inner = capW + 8 + WidthOf(word, FONT_FILES.game, size, 64)
			cap.Fit(capW, capH)
			cap:ClearAllPoints()
			cap:SetPoint("LEFT", h, "CENTER", -inner / 2, 0)
			half = inner / 2 + HINT_FADE
			h:SetSize(half * 2, capH + 12)
			for n = 1, 2 do
				top[n]:SetWidth(half)
				rail[n]:SetWidth(half)
			end
		end
		key:SetTextColor(Color("lootKeyCapColor"))
		for n = 1, 2 do
			bar[n]:SetWidth(math.max(0.5, half * left))
		end
		-- In quickly, out softly.
		h:SetAlpha(math.max(0.05, math.min(1, 0.3 + (1 - left) * 14, left * 7)))
	end
	return h
end

-- Lays a popup out for the chosen look, font, size and colors.
-- name may be a hidden (secret) value: it is handed to the game as it is. word: what the key does.
-- space: the word on bag space, or "". reach: how far below the popup the corpse is, in pixels;
-- nil when that is unknown, and then there is no marker. zoom: how big things look out there.
-- extras: what LootFun.Extras says about the corpse. low: the marker has to fit below the popup (the
-- settings page).
function Popup.Paint(p, name, word, space, reach, zoom, extras, low)
	local look = ns.db.lootKeyLook
	if look == "none" and not reach and (not ns.db.lootKeyLookChosen or ns.LootKey.IsUnlocked()) then
		look = "key" -- no marker without a nameplate: there would be no sign of the loot at all
	end
	local file = FONT_FILES[ns.db.lootKeyFont] or FONT_FILES.game
	local size = Popup.Number("lootKeyFontSize", 10, 36)
	local small = math.max(10, math.floor(size * 0.72 + 0.5))
	local justKey, ribbon, plaque = look == "key", look == "ribbon", look == "plaque"
	p.name:SetFont(file, size, "")
	p.name:SetTextColor(Color("lootKeyNameColor"))
	p.key:SetFont(FONT_FILES.game, small, "")
	p.word:SetFont(FONT_FILES.game, small, "")
	p.space:SetFont(FONT_FILES.game, small, "")
	local r, g, b = Color("lootKeyCapColor")
	p.key:SetTextColor(r, g, b)
	p.dot:SetVertexColor(r, g, b)
	p.dot:SetShown(look == "dot")
	local worded = look ~= "dot" and look ~= "none"
	p.row:SetShown(worded)

	local keyText = ns.Waypoint.Label(ns.db.lootKeyBind)
	p.key:SetText(keyText)
	p.word:SetText(word)
	p.space:SetText(space)
	local capH = small + 9
	local capW = math.max(capH, WidthOf(keyText, FONT_FILES.game, small, small) + 12)
	p.cap.Fit(capW, capH)
	local rowW = capW + 7 + WidthOf(word, FONT_FILES.game, small, 30)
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
	p.name:SetShown(worded and not justKey)
	p.name:ClearAllPoints()
	p.row:ClearAllPoints()
	if not worded then
		p:SetSize(DOT, DOT)
	elseif justKey then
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
	local badge = size * 1.2 + 14
	local both = extras and extras.quest and extras.crown
	for kind, tex in pairs(p.badges) do
		tex:SetShown(extras and extras[kind] and true or false)
		tex:SetSize(badge, badge)
		tex:ClearAllPoints()
		tex:SetPoint("BOTTOM", p, "TOP", both and (kind == "quest" and -0.45 or 0.45) * badge or 0, 4)
	end
	local style = ns.LootFun.Style()
	style = reach and STYLES[style] and style or "none"
	local stripes = ns.db.lootKeyStripes and (ribbon or plaque) and style ~= "none" and Popup.Colors(style) or {}
	for i, stripe in ipairs(p.stripes) do
		local c = stripes[i]
		stripe:SetShown(c ~= nil)
		stripe:ClearAllPoints()
		stripe:SetPoint("BOTTOMLEFT", 1, 1 + 2 * (#stripes - i))
		stripe:SetPoint("BOTTOMRIGHT", -1, 1 + 2 * (#stripes - i))
		if c then
			stripe:SetVertexColor(c[1], c[2], c[3])
		end
	end
	p.mark:SetAlpha(style == "none" and 1 or Popup.Number("lootKey_" .. style .. "_Opacity", 10, 100) / 100)
	-- The marker stands on the corpse. Only the line goes all the way up to the popup; the others keep their
	-- height, so moving the popup or the marker never stretches them.
	local high = math.max(1, (reach or 1) - GAP)
	if not low and style ~= "line" and style ~= "pin" then
		high = TALL * (zoom or 1)
	end
	p.mark:ClearAllPoints()
	p.mark:SetPoint("BOTTOM", p, "BOTTOM", 0, -(reach or 1))
	Popup.SetMark(p.mark, style, Popup.Number("lootKeyMarkSize", 50, 200) / 100 * (zoom or 1),
		Popup.Number("lootKeyMarkCount", 1, Popup.MAX_LIGHTS), high, reach and extras or nil)
end
