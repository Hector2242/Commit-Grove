-- Paints the 32x32 tiling ground and rock textures, using only colors from game/art/palette.png.
-- Every shape wraps around the edges, so each texture tiles without seams.
-- Run from the project root in PowerShell:
--   & "C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe" -b `
--     --script-param root=$PWD --script art_src/aseprite/make_textures.lua
-- Writes art_src/aseprite/textures/<name>.aseprite to touch up by hand, and game/art/textures/<name>.png for Godot.
-- Rerunning overwrites hand edits, so after touching up a texture, export it from Aseprite instead.

local root = app.params["root"]
if not root then
  error("Pass the project folder: --script-param root=<folder>")
end
root = root:gsub("\\", "/")

local SIZE = 32
local WATER, SKY, GRASS, EARTH, ROCK, FOREST = 0, 1, 2, 3, 4, 5
local palette_image = Image { fromFile = root .. "/game/art/palette.png" }

local function color(ramp, shade)
  return palette_image:getPixel(shade, ramp)
end

local function put(image, x, y, pixel)
  image:drawPixel(x % SIZE, y % SIZE, pixel)
end

-- Smooth noise that wraps around the texture edges: random values on a coarse grid, blended.
local function tiling_noise(cells)
  local grid = {}
  for i = 0, cells * cells - 1 do
    grid[i] = math.random()
  end
  local function at(ix, iy)
    return grid[(iy % cells) * cells + (ix % cells)]
  end
  return function(x, y)
    local fx, fy = x / SIZE * cells, y / SIZE * cells
    local x0, y0 = math.floor(fx), math.floor(fy)
    local tx, ty = fx - x0, fy - y0
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    local top = at(x0, y0) + (at(x0 + 1, y0) - at(x0, y0)) * tx
    local bottom = at(x0, y0 + 1) + (at(x0 + 1, y0 + 1) - at(x0, y0 + 1)) * tx
    return top + (bottom - top) * ty
  end
end

-- Two shades in soft patches: `dark` where the noise is low, `light` where it is high.
local function patches(image, cells, threshold, dark, light)
  local noise = tiling_noise(cells)
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      put(image, x, y, noise(x, y) < threshold and dark or light)
    end
  end
end

local function scatter(count, draw)
  for _ = 1, count do
    draw(math.random(0, SIZE - 1), math.random(0, SIZE - 1))
  end
end

-- A small tuft lit from the upper left: bright tip, body, shadow at the root.
local function tuft(image, x, y, tip, body, shadow)
  put(image, x, y - 1, tip)
  put(image, x, y, body)
  put(image, x + 1, y, body)
  put(image, x - 1, y + 1, shadow)
end

-- A pebble two pixels wide with a highlight on top and a shadow underneath.
local function pebble(image, x, y, highlight, body, shadow)
  put(image, x, y, highlight)
  put(image, x + 1, y, body)
  put(image, x, y + 1, body)
  put(image, x + 1, y + 1, shadow)
end

local painters = {}

function painters.grass(image)
  patches(image, 4, 0.55, color(GRASS, 2), color(GRASS, 3))
  scatter(55, function(x, y) tuft(image, x, y, color(GRASS, 4), color(GRASS, 3), color(GRASS, 1)) end)
  scatter(28, function(x, y) put(image, x, y, color(GRASS, 1)) end)
end

-- Grass in the shade of a dip or a cloud: one step darker, fewer bright tips.
function painters.shaded_grass(image)
  patches(image, 4, 0.5, color(GRASS, 1), color(GRASS, 2))
  scatter(45, function(x, y) tuft(image, x, y, color(GRASS, 3), color(GRASS, 2), color(GRASS, 0)) end)
  scatter(20, function(x, y) put(image, x, y, color(GRASS, 0)) end)
end

function painters.dry(image)
  patches(image, 4, 0.62, color(EARTH, 2), color(EARTH, 3))
  scatter(24, function(x, y) put(image, x, y, color(EARTH, 1)) end)
  scatter(30, function(x, y) tuft(image, x, y, color(EARTH, 5), color(EARTH, 4), color(EARTH, 1)) end)
  scatter(8, function(x, y) tuft(image, x, y, color(GRASS, 5), color(GRASS, 4), color(EARTH, 1)) end)
  scatter(6, function(x, y) pebble(image, x, y, color(EARTH, 5), color(EARTH, 3), color(EARTH, 0)) end)
end

function painters.sand(image)
  patches(image, 4, 0.45, color(EARTH, 4), color(EARTH, 5))
  -- Ripples: short wavy dark lines, each with a bright edge above it.
  scatter(9, function(x, y)
    local length = math.random(4, 7)
    for i = 0, length - 1 do
      local wave = (i % 4 == 2) and 1 or 0
      put(image, x + i, y + wave, color(EARTH, 3))
      put(image, x + i, y + wave - 1, color(EARTH, 6))
    end
  end)
  scatter(10, function(x, y) put(image, x, y, color(EARTH, 2)) end)
end

function painters.lakebed(image)
  patches(image, 4, 0.5, color(EARTH, 1), color(EARTH, 2))
  scatter(9, function(x, y)
    put(image, x, y, color(GRASS, 2))
    put(image, x + 1, y, color(GRASS, 1))
    put(image, x, y + 1, color(GRASS, 1))
  end)
  scatter(8, function(x, y) pebble(image, x, y, color(EARTH, 4), color(EARTH, 3), color(EARTH, 1)) end)
end

function painters.moss(image)
  patches(image, 4, 0.5, color(FOREST, 2), color(FOREST, 3))
  scatter(34, function(x, y)
    put(image, x, y, color(GRASS, 4))
    put(image, x + 1, y, color(GRASS, 3))
    put(image, x, y + 1, color(GRASS, 3))
    put(image, x + 1, y + 1, color(FOREST, 2))
  end)
  scatter(8, function(x, y) put(image, x, y, color(GRASS, 5)) end)
end

-- Weathered rock: soft patches of two mid tones, lit bumps and shaded pits from a finer noise,
-- and wandering cracks with a bright lip on their upper side.
function painters.rock(image)
  patches(image, 4, 0.5, color(ROCK, 3), color(ROCK, 4))
  local relief = tiling_noise(8)
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      local height = relief(x, y)
      if height > 0.78 then put(image, x, y, color(ROCK, 5))
      elseif height < 0.2 then put(image, x, y, color(ROCK, 2)) end
    end
  end
  scatter(7, function(x, y)
    for _ = 1, math.random(6, 12) do
      put(image, x, y, color(ROCK, 1))
      put(image, x, y - 1, color(ROCK, 5))
      x = x + 1
      y = y + math.random(-1, 1)
    end
  end)
  scatter(6, function(x, y) put(image, x, y, color(ROCK, 5)) end)
  scatter(5, function(x, y) put(image, x, y, color(FOREST, 4)) end)
end

local names = { "grass", "shaded_grass", "dry", "sand", "lakebed", "moss", "rock" }
local grove_palette = Palette { fromFile = root .. "/art_src/aseprite/commit_grove.gpl" }
for index, name in ipairs(names) do
  math.randomseed(100 + index)
  local sprite = Sprite(SIZE, SIZE, ColorMode.RGB)
  sprite:setPalette(grove_palette)
  local cel = sprite.cels[1] or sprite:newCel(sprite.layers[1], 1)
  local image = Image(SIZE, SIZE, ColorMode.RGB)
  painters[name](image)
  cel.image = image
  sprite:saveAs(root .. "/art_src/aseprite/textures/" .. name .. ".aseprite")
  sprite:saveCopyAs(root .. "/game/art/textures/" .. name .. ".png")
  sprite:close()
end
print("textures: " .. #names .. " written")
