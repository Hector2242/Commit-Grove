-- Builds the Commit Grove palette. Each row is one ramp, darkest color on the left.
-- Shadows lean blue and highlights lean yellow, so shading reads as light rather than gray.
-- The row order must match the ramp numbers in game/world/shaders/palette.gdshaderinc.
-- Run from the project root in PowerShell:
--   & "C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe" -b `
--     --script-param root=$PWD --script art_src/aseprite/make_palette.lua
-- Outputs: game/art/palette.png (read by every world shader), art_src/aseprite/palette.aseprite
-- and art_src/aseprite/commit_grove.gpl (load it in Aseprite when painting textures).

local ramps = {
  { "water",   { "0e2a3f", "134a5e", "176b78", "1f8f8f", "34ad9f", "6cc9b0", "d6f2e4" } },
  { "sky",     { "5d9cc0", "7fb6cc", "a3cdd4", "c4dfd8", "e3eedb" } },
  { "grass",   { "1c3326", "2c4d2f", "436b34", "5f8a3a", "82a645", "a9c15a", "d2d885" } },
  { "earth",   { "3a2a22", "5c4331", "826140", "a8834f", "c9a565", "e2c98d", "f1e2b4" } },
  { "rock",    { "222b38", "34404f", "4b5868", "667483", "8795a0", "aeb8bb" } },
  { "forest",  { "13241f", "1d3a2f", "2a5139", "3d6a42", "5a844a" } },
  { "bark",    { "2b1f1d", "45302a", "634436", "835f47", "a8835f" } },
  { "blossom", { "6b2742", "9a3c5c", "c95a7a", "e88aa2", "f6b8c6", "fde3e6" } },
  { "haze",    { "4f6f86", "6f8ea0", "93adb7", "b8ccce" } },
  { "accent",  { "f2d36b", "f7f3e6", "9c86d6", "e8784f" } },
}

local root = app.params["root"]
if not root then
  error("Pass the project folder: --script-param root=<folder>")
end
root = root:gsub("\\", "/")

local function parse(hex)
  return tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
end

local columns = 8
local sprite = Sprite(columns, #ramps, ColorMode.RGB)
local cel = sprite.cels[1] or sprite:newCel(sprite.layers[1], 1)
local image = cel.image:clone()
local swatches = {}
local gpl = { "GIMP Palette", "Name: Commit Grove", "Columns: " .. columns, "#" }

for row, ramp in ipairs(ramps) do
  for column, hex in ipairs(ramp[2]) do
    local r, g, b = parse(hex)
    image:drawPixel(column - 1, row - 1, app.pixelColor.rgba(r, g, b, 255))
    table.insert(swatches, Color { r = r, g = g, b = b, a = 255 })
    table.insert(gpl, string.format("%3d %3d %3d\t%s %d", r, g, b, ramp[1], column - 1))
  end
end
cel.image = image

local palette = Palette(#swatches)
for i, color in ipairs(swatches) do
  palette:setColor(i - 1, color)
end
sprite:setPalette(palette)

sprite:saveAs(root .. "/art_src/aseprite/palette.aseprite")
sprite:saveCopyAs(root .. "/game/art/palette.png")
local file = assert(io.open(root .. "/art_src/aseprite/commit_grove.gpl", "w"))
file:write(table.concat(gpl, "\n") .. "\n")
file:close()
print("palette: " .. #swatches .. " colors in " .. #ramps .. " ramps")
