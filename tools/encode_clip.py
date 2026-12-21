# Encodes a folder of PNG frames into an H.264 MP4 with Blender's video sequencer.
# Usage: blender -b --factory-startup --python tools/encode_clip.py -- <frames folder> <output .mp4>
import os
import sys

import bpy

frames, output = sys.argv[sys.argv.index("--") + 1:][:2]
names = sorted(n for n in os.listdir(frames) if n.startswith("frame") and n.endswith(".png"))
scene = bpy.context.scene
editor = scene.sequence_editor_create()
strip = editor.strips.new_image("clip", os.path.join(frames, names[0]), channel=1, frame_start=1)
for name in names[1:]:
    strip.elements.append(name)
first = bpy.data.images.load(os.path.join(frames, names[0]))
scene.render.resolution_x, scene.render.resolution_y = first.size
scene.render.resolution_percentage = 100
scene.render.fps = 30
scene.frame_start, scene.frame_end = 1, len(names)
# Blender 5 picks a video output through media_type before the FFMPEG format is offered.
if hasattr(scene.render.image_settings, "media_type"):
    scene.render.image_settings.media_type = "VIDEO"
scene.render.image_settings.file_format = "FFMPEG"
scene.render.ffmpeg.format = "MPEG4"
scene.render.ffmpeg.codec = "H264"
scene.render.ffmpeg.constant_rate_factor = "HIGH"
scene.render.filepath = output
bpy.ops.render.render(animation=True)
print("ENCODED", len(names), "frames to", output)
