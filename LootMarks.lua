-- LootMarks: more markers for the loot key's popup, drawn the way LootPopup.lua describes (STYLES there):
-- a pixel coin, a bouncing "!", a scanner, a die, fel fire, runes, a spirit wisp, shadows, a snail,
-- bubbles, confetti, searchlights and the holiday ones. Also the sparkle over something that just
-- died (LootKill.lua) and the team colors.

local _, ns = ...
local L = ns.L
local Popup = ns.LootPopup
local STYLES, Put, Chance, Turn, Cut, Pick = Popup.STYLES, Popup.Put, Popup.Chance, Popup.Turn, Popup.Cut, Popup.Pick
local Slant = Popup.Slant

local sin, cos, abs, floor, max, min, pi = math.sin, math.cos, math.abs, math.floor, math.max, math.min, math.pi

-- Color sets to put on any marker. No team is named: these are only colors.
local INK = { 0.17, 0.17, 0.20 }
local GOLD, WHITE = { 1, 0.76, 0.16 }, { 1, 1, 1 }
Popup.TEAMS = {
	{ "greengold", L["Green and gold"], { { 0.10, 0.55, 0.22 }, GOLD } },
	{ "greenwhite", L["Green and white"], { { 0.05, 0.60, 0.28 }, WHITE } },
	{ "navyorange", L["Navy and orange"], { { 0.12, 0.24, 0.58 }, { 1, 0.42, 0.08 } } },
	{ "bluegold", L["Blue and gold"], { { 0.10, 0.36, 0.90 }, GOLD } },
	{ "bluesilver", L["Blue and silver"], { { 0.10, 0.36, 0.90 }, { 0.78, 0.82, 0.88 } } },
	{ "redwhiteblue", L["Red, white and blue"], { { 0.92, 0.14, 0.18 }, WHITE, { 0.16, 0.34, 0.90 } } },
	{ "redgold", L["Red and gold"], { { 0.86, 0.10, 0.14 }, GOLD } },
	{ "redwhite", L["Red and white"], { { 0.90, 0.12, 0.16 }, WHITE } },
	{ "purplegold", L["Purple and gold"], { { 0.45, 0.18, 0.80 }, GOLD } },
	{ "tealorange", L["Teal and orange"], { { 0.02, 0.62, 0.66 }, { 1, 0.45, 0.10 } } },
	{ "blackgold", L["Black and gold"], { INK, GOLD } },
	{ "orangeblack", L["Orange and black"], { { 1, 0.42, 0.06 }, INK } },
}

-- Always the same few lights: how many the player asks for plays no part.
local function Third(count)
	return math.ceil(count / 6)
end

-- ---------------------------------------------------------------- games

-- A big 8-bit coin that spins in steps, as old games drew it, and square sparks that blink around it.
local COIN_STEPS = { 1, 0.75, 0.375, 0.125, 0.375, 0.75 }
STYLES.coin = { few = 1, per = 5, blend = "BLEND", parts = {},
	pieces = { { "pixelcoin" }, { "paper" }, { "paper" }, { "paper" }, { "paper" } }, Draw = function(mark, t)
		local hop = abs(sin(t * 2.2))
		local y = 34 + 4 * floor(hop * 4)
		Put(mark, mark.light[1], 0, y, 56 * COIN_STEPS[floor(t * 9) % #COIN_STEPS + 1], 56, 1)
		for n = 2, 5 do
			local clock = t * 1.6 + n / 4
			local turn = floor(clock)
			local on = (clock - turn) < 0.45
			Put(mark, mark.light[n], (Chance(n, turn) - 0.5) * 96, y - 34 + 70 * Chance(n, turn + 5), 6, 6, on and 1 or 0)
		end
	end }

-- A bouncing "!" that squashes a little when it lands, over a soft light.
STYLES.bang = { few = 1, lights = "bang", blend = "BLEND", parts = { "glow" }, Draw = function(mark, t)
	local hop = abs(sin(t * 3.1))
	local flat = max(0, 1 - hop * 5) * 0.18
	Put(mark, mark.glow, 0, 4, 120 - 40 * hop, 40 - 12 * hop, 0.8 - 0.35 * hop)
	Put(mark, mark.light[1], 0, 36 * (1 - flat) + 26 * hop, 66 * (1 + flat), 72 * (1 - flat), 1)
end }

-- A scanner's square that flickers, with its colors slipping apart and a line sweeping over the body.
STYLES.glitch = { few = 1, per = 8, parts = {}, pieces = { { "scan" }, { "scan", false, { 1, 0.10, 0.45 } },
	{ "scan", false, { 0.10, 0.45, 1 } }, { "paper" }, { "paper" }, { "paper" }, { "paper" }, { "paper" } },
	Draw = function(mark, t)
		local beat = floor(t * 14)
		local jump = Chance(3, floor(t * 1.7)) > 0.45 and Chance(1, beat) > 0.5
		local dx = jump and (Chance(2, beat) - 0.5) * 22 or 0
		local dim = Chance(4, beat) > 0.9 and 0.35 or 1
		Put(mark, mark.light[1], dx * 0.4, 42, 84, 84, 0.85 * dim)
		Put(mark, mark.light[2], dx + 3, 42, 84, 84, (jump and 0.8 or 0.25) * dim)
		Put(mark, mark.light[3], -dx - 3, 42, 84, 84, (jump and 0.8 or 0.25) * dim)
		local sweep = (t / 1.8) % 1
		Put(mark, mark.light[4], 0, 6 + 72 * sweep, 76, 2.5, 0.9 * sin(sweep * pi))
		for n = 5, 8 do -- torn strips
			local w = 14 + 40 * Chance(n, beat)
			Put(mark, mark.light[n], (Chance(n, beat + 3) - 0.5) * 80, 6 + 72 * Chance(n, beat + 7), w, 3,
				jump and 0.7 or 0)
		end
	end }

-- A die lying on the ground after p (0 to 1) of its roll, with a number once it lies still.
-- It drops in, bounces twice and turns ever slower.
local function Die(mark, p, number, gold)
	local die = mark.light[1]
	local left = (1 - p) ^ 2
	Turn(die, left * 5 * pi)
	Put(mark, die, -70 * left, 28 + 62 * abs(cos(p * 2.5 * pi)) * left, 58, 58, min(1, p * 8))
	Put(mark, mark.glow, -70 * left, 4, 90, 26, gold and p >= 1 and 1 or 0.35)
	local text = mark.number
	text:SetFont(Popup.FONT, max(5, floor(17 * mark.scale + 0.5)), "OUTLINE")
	text:SetText(number)
	text:SetTextColor(1, gold and 0.84 or 1, gold and 0.30 or 1)
	text:ClearAllPoints()
	text:SetPoint("CENTER", mark, "BOTTOM", 0, 27 * mark.scale)
	text:SetShown(p >= 1)
end

-- A twenty-sided die, rolled again and again. It shows 20 only when epic loot lies there.
local ROLL, REST = 1.1, 2.6 -- seconds it rolls and lies still
STYLES.d20 = { few = 1, lights = "d20", blend = "BLEND", parts = { "glow" }, Draw = function(mark, t)
	if mark.rollAt then
		Die(mark, min(1, (GetTime() - mark.rollAt) / 0.5), 20, true)
		return
	end
	local clock = t / (ROLL + REST)
	local turn = floor(clock)
	Die(mark, min(1, (clock - turn) * (ROLL + REST) / ROLL), mark.epic and 20 or 1 + floor(19 * Chance(7, turn % 1000)),
		mark.epic)
end }

-- ---------------------------------------------------------------- magic

-- Curtains of northern light that wave over the body. Each is a row of slices that lie half over each other
-- and bend with it; where the curtain turns away from you it glows, as in the sky. Its foot has one color and
-- its top another.
local SLICES = 24
STYLES.aurora = { lights = "aurora", per = SLICES, blend = "BLEND", parts = {}, Thin = function(count)
	return math.ceil(count / 3)
end, Dress = function(mark, light, n)
	local i = floor((n - 1) / SLICES) + 1
	local three = #mark.colors == 3 -- the third is the top of all of them
	local foot = three and mark.colors[2 - i % 2] or Pick(mark.colors, i)
	local top = three and mark.colors[3] or Pick(mark.colors, i + 1)
	light:SetGradient("VERTICAL", CreateColor(foot[1], foot[2], foot[3], 1), CreateColor(top[1], top[2], top[3], 1))
end, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local back = (i - 1) / max(1, mark.count - 1) -- the ones behind stand higher and are fainter
		-- The curtain at u, -1 to 1 along it: where it stands, how tall it is, how bright.
		local function At(u)
			local x = 78 * u + 13 * sin(u * 4.2 + t * 0.55 + i * 2.1) + 5 * sin(u * 8 - t * 0.8 + i)
			local foot = 12 + 24 * back + 10 * sin(u * 3.1 - t * 0.45 + i * 1.7)
			local ray = 0.5 + 0.3 * sin(u * 9 + t * 1.1 + i * 3) + 0.2 * sin(u * 17 - t * 1.7 + i)
			return x, foot, high * (0.62 + 0.42 * ray) * (1 - 0.3 * u * u), ray
		end
		local step = 2 / (SLICES - 1)
		for n = 1, SLICES do
			local u = (n - 1) * step - 1
			local _, y, tall, ray = At(u)
			local x1, y1, tall1 = At(u - step)
			local x2, y2, tall2 = At(u + step)
			local wide = max(3, abs(x2 - x1))
			local glow = min(1.5, 2 * 78 * step / wide) ^ 0.6
			local light = mark.light[(i - 1) * SLICES + n]
			Put(mark, light, (x1 + x2) / 2, y + tall / 2, wide, tall,
				(0.70 + 0.40 * ray) * glow * (1 - u * u * u * u) * (0.9 + 0.1 * sin(t * 0.6 + i)) * (1 - 0.25 * back))
			if x2 < x1 then -- it runs the other way here
				y1, tall1, y2, tall2 = y2, tall2, y1, tall1
			end
			local s = mark.scale
			Slant(light, (y1 + tall1 - y - tall) * s, (y1 - y) * s, (y2 + tall2 - y - tall) * s, (y2 - y) * s)
		end
	end
end }

-- Flames lick up from the body, tall ones behind and low ones before them, and embers fly.
local LICKS = 4
STYLES.felfire = { per = LICKS + 1, parts = { "glow" }, Thin = function(count)
	return math.ceil(count / 2) + 1
end, pieces = { { "flame" }, { "flame" }, { "flame" }, { "flame" }, { "glow" } }, Draw = function(mark, t, high)
	Put(mark, mark.glow, 0, 6, 190 + 10 * sin(t * 5), 70, 0.75)
	for i = 1, mark.count do
		for n = 1, LICKS do
			local k = (i - 1) * LICKS + n
			local all = mark.count * LICKS
			local x = ((k - 0.5) / all * 2 - 1) -- -1 to 1
			-- Each tongue grows, tears off and starts again.
			local way = (t * (0.9 + 0.5 * Chance(k, 1)) + Chance(k, 2)) % 1
			local tall = (30 + 62 * Chance(k, 3)) * (1 - 0.6 * x * x) * (0.45 + 0.75 * way)
			Put(mark, mark.light[(i - 1) * (LICKS + 1) + n], x * 60 + 5 * sin(t * 4 + k * 1.7), tall / 2 - 4 + 16 * way,
				(40 + 18 * Chance(k, 4)) * (1 - 0.35 * way), tall, min(1, way * 6) * (1 - way) ^ 0.5)
		end
		local way = (t / (1.3 + Chance(i, 6)) + Chance(i, 7)) % 1
		Put(mark, mark.light[i * (LICKS + 1)], (Chance(i, 8) - 0.5) * 90 + 12 * sin(way * 9 + i), way * high, 11, 11,
			sin(way * pi))
	end
end }

-- A circle of runes on the ground that turns slowly, one lighting up after the other.
STYLES.runes = { few = 3, per = 4, parts = { "glow", "ring", "ring2" }, pieces = { { "runes", false, nil, 0, 0.25 },
	{ "runes", false, nil, 0.25, 0.5 }, { "runes", false, nil, 0.5, 0.75 }, { "runes", false, nil, 0.75, 1 } },
	Draw = function(mark, t)
		Put(mark, mark.glow, 0, 4, 210, 84, 0.35 + 0.08 * sin(t * 1.6))
		Put(mark, mark.ring, 0, 4, 214, 84, 0.75)
		Put(mark, mark.ring2, 0, 4, 134, 52, 0.55)
		for n = 1, 12 do
			local angle = t * 0.28 + n / 12 * 2 * pi
			local near = 1 - 0.22 * sin(angle) -- the far ones look smaller
			local lit = max(0, sin(t * 1.5 - n / 12 * 2 * pi)) ^ 4
			Put(mark, mark.light[n], cos(angle) * 78, 6 + sin(angle) * 29 + 5 * lit, 23 * near, 19 * near,
				0.6 + 0.4 * lit)
		end
	end }

-- One soft orb that circles the body with a long tail, now behind it and now before it.
local TAIL = 14
STYLES.spirit = { per = TAIL + 2, parts = { "glow" }, Thin = Third, lights = "glow", Draw = function(mark, t)
	Put(mark, mark.glow, 0, 6, 150, 46, 0.3)
	for i = 1, mark.count do
		local first = (i - 1) * (TAIL + 2)
		-- Where it is at a time, and how near.
		local function At(when)
			local angle = when * 1.7 + (i - 1) / mark.count * 2 * pi
			return cos(angle) * 62, 40 + sin(angle) * 20 + 9 * sin(when * 1.1 + i), 1 - 0.28 * sin(angle)
		end
		local x, y, near = At(t)
		local breath = 1 + 0.08 * sin(t * 3.3)
		Put(mark, mark.light[first + 1], x, y, 74 * near * breath, 74 * near * breath, 0.55)
		Put(mark, mark.light[first + 2], x, y, 30 * near, 30 * near, 1)
		for n = 1, TAIL do
			local tx, ty, tn = At(t - n * 0.06)
			local size = 26 * tn * (1 - n / (TAIL + 4))
			Put(mark, mark.light[first + 2 + n], tx, ty - n * 0.7, size, size, 0.5 * (1 - n / (TAIL + 1)))
		end
	end
end }

-- Dark smoke that grows out of the body in curling arms, over a faint glow in the first color.
local PUFFS = 11
STYLES.shadow = { own = true, lights = "glow", per = PUFFS, blend = "BLEND", parts = { "glow" },
	Draw = function(mark, t)
		Put(mark, mark.glow, 0, 6, 180, 64, 0.8 + 0.12 * sin(t * 1.9))
		for i = 1, mark.count do
			local side = (i - 0.5) / mark.count * 2 - 1
			local tall = 52 + 40 * Chance(i, 1) + 8 * sin(t * 0.9 + i)
			for n = 1, PUFFS do
				local way = n / PUFFS
				-- The bend grows towards the tip and wanders up the arm.
				local curl = 26 * way ^ 1.5 * sin(way * 4.2 - t * 1.5 + i * 2)
				local size = 36 * (1 - way) + 9
				Put(mark, mark.light[(i - 1) * PUFFS + n], side * 52 * (1 - 0.15 * way) + curl, way * tall, size, size,
					0.95 - 0.45 * way)
			end
		end
	end }

-- ---------------------------------------------------------------- cute

-- A snail that crawls round the body and leaves a glowing path. It shrinks and grows as it pulls
-- itself along.
local TRAIL = 16
STYLES.snail = { per = TRAIL + 1, blend = "BLEND", parts = {}, Thin = Third, lights = "glow",
	pieces = (function()
		local pieces = {}
		for n = 1, TRAIL do
			pieces[n] = { "glow", false, { 0.62, 1, 0.80 } }
		end
		pieces[TRAIL + 1] = { "snail" }
		return pieces
	end)(), Draw = function(mark, t)
		for i = 1, mark.count do
			local first = (i - 1) * (TRAIL + 1)
			local function At(when)
				local angle = when * 0.35 + i * 2.1
				return sin(angle) * (68 - 9 * i), 6 + 9 * i + 9 * cos(angle), cos(angle)
			end
			for n = 1, TRAIL do
				local x, y = At(t - 0.35 - n * 0.24)
				Put(mark, mark.light[first + n], x, y - 6, 26, 12, 0.75 * (1 - n / (TRAIL + 1)))
			end
			local x, y, way = At(t)
			local pull = 0.07 * sin(t * 3)
			local snail = mark.light[first + TRAIL + 1]
			local right = way > 0
			Cut(snail, right and 0 or 1, right and 1 or 0, 0, 1)
			-- It turns round at the ends of its path instead of flipping.
			Put(mark, snail, x, y + 8, 34 * (1 + pull) * min(1, 0.25 + abs(way) * 5), 34 * (1 - pull), 1)
		end
	end }

-- Soap bubbles wobble up and pop at the top.
STYLES.bubbles = { per = 2, parts = {}, pieces = { { "bubble" }, { "star" } }, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local clock = t / (3.4 + 1.8 * Chance(i, 1)) + i / mark.count
		local turn = floor(clock)
		local way = clock - turn
		local top = high * (0.6 + 0.35 * Chance(i, turn + 3))
		local up = min(1, way / 0.92)
		local pop = max(0, (way - 0.92) / 0.08)
		local size = (16 + 18 * Chance(i, turn + 5)) * min(1, 0.3 + way * 4) * (1 + 0.5 * pop)
		local x = (Chance(i, turn + 7) - 0.5) * 110 + 9 * sin(way * 9 + i)
		local wobble = 0.06 * sin(t * 6 + i * 2)
		Put(mark, mark.light[i * 2 - 1], x, 6 + up * top, size * (1 + wobble), size * (1 - wobble), (1 - pop) * 0.95)
		Put(mark, mark.light[i * 2], x, 6 + up * top, size * 1.9, size * 1.9, pop > 0 and 1 - pop or 0)
	end
end }

-- ---------------------------------------------------------------- game day

-- Paper shot up from both sides of the body, tumbling down slowly, every few seconds again.
local PAPERS, SHOT = 8, 3.6 -- slips for each light the player asks for; seconds
STYLES.confetti = { lights = "paper", per = 1, blend = "BLEND", parts = {}, Thin = function(count)
	return count * PAPERS
end, Draw = function(mark, t, high)
	for n = 1, mark.count do
		local side = n % 2 == 0 and 1 or -1
		local clock = t / SHOT + (side > 0 and 0.12 or 0)
		local turn = floor(clock)
		local way = clock - turn
		local a, b, c = Chance(n, turn + 1), Chance(n, turn + 3), Chance(n, turn + 5)
		-- Fast up, held back by the air, then a slow fall.
		local out = 1 - math.exp(-way * 9)
		local x = side * 34 - side * (25 + 80 * a) * out + 6 * sin(t * 3 + n)
		local y = 4 + high * (0.55 + 0.6 * b) * out - (55 + 70 * c) * way * way
		local slip = mark.light[n]
		Turn(slip, t * (2 + 3 * a) * side + n)
		Put(mark, slip, x, max(1, y), 8 * abs(sin(t * (4 + 4 * c) + n)) + 1, 6, min(1, way * 25, (1 - way) * 4))
	end
end }

-- Two searchlights that swing across each other over the body.
STYLES.spotlight = { few = 1, per = 4, parts = {}, pieces = { { "search" }, { "search" }, { "glow" }, { "glow" } },
	Draw = function(mark, t, high)
		local long = high * 1.25
		for n = 1, 2 do
			local side = n == 1 and -1 or 1
			local lean = side * (0.42 + 0.24 * sin(t * 0.9 + n * 1.3)) -- to the left is above zero
			local beam = mark.light[n]
			local c = mark.colors[(n - 1) % #mark.colors + 1]
			beam:SetVertexColor(c[1], c[2], c[3])
			mark.light[n + 2]:SetVertexColor(c[1], c[2], c[3])
			Turn(beam, lean)
			-- It turns about its middle, so the middle moves and the foot stays.
			Put(mark, beam, side * 46 - sin(lean) * long / 2, cos(lean) * long / 2, 62, long, 0.95)
			Put(mark, mark.light[n + 2], side * 46, 2, 54, 26, 1)
		end
	end }

-- ---------------------------------------------------------------- holidays

-- Shamrocks rise from the body, swaying.
STYLES.shamrocks = { lights = "shamrock", blend = "BLEND", parts = {}, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local clock = t / (3.6 + 2 * Chance(i, 1)) + i / mark.count
		local turn = floor(clock)
		local way = clock - turn
		local size = (20 + 12 * Chance(i, 3)) * min(1, 0.3 + way * 4)
		Turn(mark.light[i], 0.5 * sin(t * 1.4 + i * 2))
		Put(mark, mark.light[i], (Chance(i, turn + 4) - 0.5) * 110 + 9 * sin(way * 6 + i), 6 + way * high * 0.85, size, size,
			min(1, (1 - way) * 3))
	end
end }

-- Painted eggs lie around the body, rock, and hop now and then.
STYLES.eggs = { lights = "egg", blend = "BLEND", parts = {}, Thin = function(count)
	return math.ceil(count * 0.8)
end, Draw = function(mark, t)
	for i = 1, mark.count do
		local clock = t / (2.2 + 1.6 * Chance(i, 1)) + Chance(i, 2)
		local way = clock - floor(clock)
		local hop = max(0, (way - 0.78) / 0.22)
		local size = 27 + 7 * Chance(i, 3)
		local rock = 0.20 * sin(t * 5 + i) * max(0, min(1, (way - 0.4) * 4)) * (hop > 0 and 0.4 or 1)
		Turn(mark.light[i], rock)
		Put(mark, mark.light[i], (i - 0.5) / mark.count * 136 - 68 - rock * 12, 10 + 24 * Chance(i, 5) + 20 * sin(hop * pi),
			size, size, 1)
	end
end }

-- Handheld sparklers that write loops in the air, spraying sparks.
local SPRAY = 22
STYLES.sparklers = { lights = "star", per = SPRAY + 1, parts = {}, Thin = function(count)
	return math.ceil(count / 3)
end, Draw = function(mark, t)
	for i = 1, mark.count do
		local first = (i - 1) * (SPRAY + 1) + 1
		local function At(when)
			local angle = when * 2.1 * (i % 2 == 0 and -1 or 1) + i * 1.9
			return (i - (mark.count + 1) / 2) * 62 + 24 * sin(angle), 46 + 18 * sin(angle * 2)
		end
		local x, y = At(t)
		local size = 46 + 10 * sin(t * 31 + i)
		Put(mark, mark.light[first], x, y, size, size, 1)
		for n = 1, SPRAY do
			local clock = t / 0.5 + n / SPRAY
			local turn = floor(clock) % 1000
			local way = clock - floor(clock)
			-- A spark starts where the sparkler was then.
			local fromX, fromY = At(t - way * 0.5)
			local angle = Chance(n, turn + i) * 2 * pi
			local reach = (14 + 30 * Chance(n, turn + 7)) * (1 - (1 - way) ^ 2)
			Put(mark, mark.light[first + n], fromX + cos(angle) * reach, fromY + sin(angle) * reach - 14 * way * way,
				20 - 8 * way, 20 - 8 * way, 1 - way)
		end
	end
end }

-- Feathers rock down to the body like falling leaves.
STYLES.feathers = { lights = "feather", blend = "BLEND", parts = {}, Draw = function(mark, t, high)
	for i = 1, mark.count do
		local clock = t / (4.5 + 2 * Chance(i, 1)) + i / mark.count
		local turn = floor(clock)
		local way = clock - turn
		local swing = sin(t * 1.7 + i * 2.1)
		local size = 30 + 9 * Chance(i, 3)
		Turn(mark.light[i], 1.1 * cos(t * 1.7 + i * 2.1) + (i % 2 == 0 and 0.4 or -0.4))
		Put(mark, mark.light[i], (Chance(i, turn + 4) - 0.5) * 90 + 22 * swing,
			8 + (1 - way) * high * 0.9 + 5 * swing * swing, size, size, min(1, way * 6, (1 - way) * 5))
	end
end }

-- ---------------------------------------------------------------- something died

-- The sparkle over something that just died, once: a faint ring runs out while a few small lights wind
-- up out of the body and go. Unlike the loot marker, everything moves upwards. t: seconds since the
-- death.
Popup.KILL_LIGHTS = 8
Popup.KILL_TIME = 1.5 -- seconds until the last light is gone
local RISE = 0.95 -- seconds one light lives
STYLES.kill = { lights = "star", parts = { "ring", "glow" }, Draw = function(mark, t, high)
	local p = min(1, t / 0.6)
	local w = 40 + 150 * (1 - (1 - p) ^ 2)
	Put(mark, mark.ring, 0, 0, w, w * 0.36, 0.9 * (1 - p))
	Put(mark, mark.glow, 0, 6, 120, 48, 0.5 * max(0, 1 - t / 0.9))
	for i = 1, mark.count do
		local way = (t - (i - 1) / mark.count * (Popup.KILL_TIME - RISE)) / RISE
		local on = way > 0 and way < 1
		way = max(0, min(1, way))
		local angle = way * 6 + i * 2.4
		local size = 30 - 14 * way
		Put(mark, mark.light[i], cos(angle) * 42 * (1 - 0.6 * way), 6 + way * high + 7 * sin(angle), size, size,
			on and sin(way * pi) or 0)
	end
end }

-- A die that lands on 20 beside epic loot, once. mark: a marker of its own.
function Popup.StartRoll(mark, scale)
	Popup.SetMark(mark, "d20", scale, 1, 90)
	mark.rollAt = GetTime()
end
