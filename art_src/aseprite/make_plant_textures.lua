-- Paints the plant sprites, using only colors from game/art/palette.png:
--   blossoms.png  64x64: three cherry blossom sprays and one spray of buds, 32x32 each
--   leaves.png    32x32: a sprout's leaf pair, a leaf cluster, a needle tuft and a seed, 16x16 each
--   needles.png   64x32: two hanging pine needle clumps, 32x32 each
-- Sprites sit on transparent pixels, which Godot cuts away, so each card shows only its shape.
-- Run from the project root in PowerShell:
--   & "C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe" -b `
--     --script-param root=$PWD --script art_src/aseprite/make_plant_textures.lua

local root = app.params["root"]
if not root then
  error("Pass the project folder: --script-param root=<folder>")
end
root = root:gsub("\\", "/")

local GRASS, EARTH, FOREST, BARK, BLOSSOM, ACCENT = 2, 3, 5, 6, 7, 9
local palette_image = Image { fromFile = root .. "/game/art/palette.png" }
local function color(ramp, shade) return palette_image:getPixel(shade, ramp) end

-- Draws inside one cell only, so a sprite never bleeds into its neighbor.
local function cell_painter(image, left, top, size)
  return function(x, y, pixel)
    if x >= 0 and y >= 0 and x < size and y < size then
      image:drawPixel(left + x, top + y, pixel)
    end
  end
end

-- A line one pixel wide from (x0, y0) to (x1, y1).
local function line(put, x0, y0, x1, y1, pixel)
  local steps = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
  for i = 0, steps do
    local t = steps == 0 and 0 or i / steps
    put(math.floor(x0 + (x1 - x0) * t + 0.5), math.floor(y0 + (y1 - y0) * t + 0.5), pixel)
  end
end

-- One cherry blossom, lit from the upper left: pale on top, mid-pink beneath, a rose heart.
local function blossom(put, x, y)
  put(x, y - 1, color(BLOSSOM, 4))
  put(x - 1, y, color(BLOSSOM, 4))
  put(x + 1, y, color(BLOSSOM, 3))
  put(x, y + 1, color(BLOSSOM, 3))
  put(x, y, color(BLOSSOM, 2))
  if math.random() < 0.35 then put(x - 1, y - 1, color(BLOSSOM, 5)) end
  if math.random() < 0.4 then put(x + 1, y + 1, color(BLOSSOM, 2)) end
end

-- A twig with blossoms crowded toward its end, a side twig, and a couple of young leaves.
local function spray(put, size, angle, count)
  local cx, cy = size / 2, size / 2
  local dx, dy = math.cos(angle), math.sin(angle)
  local x0, y0 = cx - dx * size * 0.42, cy - dy * size * 0.42
  local x1, y1 = cx + dx * size * 0.3, cy + dy * size * 0.3
  line(put, x0, y0, (x0 + x1) / 2, (y0 + y1) / 2, color(BARK, 2))
  -- Blossoms open in clumps along the twig, which reads as solid pink from a distance.
  for _ = 1, math.floor(count / 5) do
    local along = math.random() ^ 0.6
    local spread = (math.random() - 0.5) * size * 0.3
    local bx = x0 + (x1 - x0) * along - dy * spread
    local by = y0 + (y1 - y0) * along + dx * spread
    for _ = 1, 5 do
      blossom(put, math.floor(bx + math.random(-2, 2) + 0.5), math.floor(by + math.random(-2, 2) + 0.5))
    end
  end
  for _ = 1, 3 do
    local along = 0.3 + math.random() * 0.5
    local lx, ly = x0 + (x1 - x0) * along + dy * 3, y0 + (y1 - y0) * along - dx * 3
    put(math.floor(lx), math.floor(ly), color(GRASS, 4))
    put(math.floor(lx) + 1, math.floor(ly), color(GRASS, 3))
  end
end

-- A bare twig dotted with closed buds, for the young sapling.
local function buds(put, size)
  line(put, 3, size - 4, size - 6, 6, color(BARK, 1))
  line(put, size / 2, size / 2, size - 4, size / 2 + 4, color(BARK, 2))
  for _ = 1, 9 do
    local t = math.random()
    local bx = math.floor(3 + (size - 9) * t + 0.5)
    local by = math.floor(size - 4 - (size - 10) * t + 0.5)
    put(bx + 1, by - 1, math.random() < 0.5 and color(GRASS, 4) or color(BLOSSOM, 3))
    put(bx + 1, by, color(GRASS, 3))
  end
end

local function leaf(put, x, y, length, lean, light, dark)
  for i = 0, length - 1 do
    local px = math.floor(x + lean * i + 0.5)
    put(px, y - i, i < length / 2 and dark or light)
    if i > 0 and i < length - 1 then put(px + (lean > 0 and 1 or -1), y - i, light) end
  end
end

local function needle_clump(put, size, droop)
  local mid = size / 2
  line(put, 2, mid - 2, size - 3, mid + droop, color(BARK, 1))
  for i = 0, 26 do
    local t = i / 26
    local bx = 2 + (size - 5) * t
    local by = mid - 2 + (droop + 2) * t
    local length = 5 + math.random(0, 5)
    local shade = math.random(1, 3)
    line(put, bx, by, bx - 1 + math.random(-1, 1), by + length, color(FOREST, shade))
    line(put, bx, by, bx + math.random(0, 2), by - length * 0.7, color(FOREST, shade + 1))
  end
end

local function save(name, width, height, paint)
  local sprite = Sprite(width, height, ColorMode.RGB)
  sprite:setPalette(Palette { fromFile = root .. "/art_src/aseprite/commit_grove.gpl" })
  local cel = sprite.cels[1] or sprite:newCel(sprite.layers[1], 1)
  local image = Image(width, height, ColorMode.RGB)
  image:clear(app.pixelColor.rgba(0, 0, 0, 0))
  paint(image)
  cel.image = image
  sprite:saveAs(root .. "/art_src/aseprite/plants/" .. name .. ".aseprite")
  sprite:saveCopyAs(root .. "/game/art/plants/" .. name .. ".png")
  sprite:close()
end

math.randomseed(71)
save("blossoms", 64, 64, function(image)
  spray(cell_painter(image, 0, 0, 32), 32, -0.6, 26)
  spray(cell_painter(image, 32, 0, 32), 32, -0.9, 22)
  spray(cell_painter(image, 0, 32, 32), 32, -0.35, 28)
  buds(cell_painter(image, 32, 32, 32), 32)
end)

math.randomseed(72)
save("leaves", 32, 32, function(image)
  local pair = cell_painter(image, 0, 0, 16)
  line(pair, 8, 15, 8, 9, color(GRASS, 2))
  leaf(pair, 7, 9, 5, -0.8, color(GRASS, 4), color(GRASS, 3))
  leaf(pair, 9, 9, 5, 0.8, color(GRASS, 5), color(GRASS, 3))
  local cluster = cell_painter(image, 16, 0, 16)
  line(cluster, 8, 15, 8, 4, color(BARK, 2))
  for i = 0, 4 do
    leaf(cluster, 8, 13 - i * 2, 4, (i % 2 == 0) and -0.9 or 0.9, color(GRASS, 4), color(GRASS, 2))
  end
  local tuft = cell_painter(image, 0, 16, 16)
  for i = 0, 7 do
    line(tuft, 8, 15, 2 + i * 1.7, 3 + (i % 3), color(FOREST, 1 + i % 3))
  end
  local seed = cell_painter(image, 16, 16, 16)
  line(seed, 8, 7, 8, 10, color(EARTH, 4))
  seed(8, 11, color(BARK, 2))
  seed(7, 11, color(BARK, 3))
  for _, p in ipairs({ { 5, 5 }, { 8, 4 }, { 11, 5 }, { 6, 4 }, { 10, 4 }, { 7, 6 }, { 9, 6 } }) do
    seed(p[1], p[2], color(ACCENT, 1))
  end
end)

math.randomseed(73)
save("needles", 64, 32, function(image)
  needle_clump(cell_painter(image, 0, 0, 32), 32, 5)
  needle_clump(cell_painter(image, 32, 0, 32), 32, 9)
end)
print("plant sprites written")
