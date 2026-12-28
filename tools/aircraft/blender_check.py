# SPDX-License-Identifier: GPL-3.0-only
"""Check the Godot source model with Blender's independent glTF importer."""

import json
import struct
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
MODEL = HERE.parents[1] / "game" / "art" / "plane" / ("pilot.glb" if "--pilot" in sys.argv else "pt_sdv.glb")


def verify():
    if not bpy.app.background or bpy.data.filepath:
        raise RuntimeError("Run in a fresh Blender process with --background --factory-startup")
    with MODEL.open("rb") as src:
        header, version, size, length, kind = struct.unpack("<4sIII4s", src.read(20))
        if (header, version, size, kind) != (b"glTF", 2, MODEL.stat().st_size, b"JSON"):
            raise ValueError("Unexpected GLB header")
        data = json.loads(src.read(length))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODEL), import_pack_images=True, loglevel=40)
    total = 0
    for node in data["nodes"]:
        piece = bpy.data.objects[node["name"]]
        for index in node.get("children", []):
            child = bpy.data.objects[data["nodes"][index]["name"]]
            if child.parent != piece:
                raise ValueError(f"Invalid parent of {child.name}")
        if piece.name.startswith("break_"):
            piece.hide_viewport = True
            piece.hide_render = True
        if "mesh" not in node:
            continue
        mesh = piece.data
        if mesh.validate(verbose=True, clean_customdata=False):
            raise ValueError(f"Blender had to repair {piece.name}")
        expected = sum(
            data["accessors"][p["indices"]]["count"] for p in data["meshes"][node["mesh"]]["primitives"]
        )
        if len(mesh.polygons) * 3 != expected:
            raise ValueError(f"Triangle count changed in {piece.name}")
        total += len(mesh.polygons)

    for image in data["images"]:
        name = image["uri"]
        tex = bpy.data.images[name]
        if not tex.packed_file or min(tex.size) == 0:
            raise ValueError(f"Missing image {name}")
    print(f"{MODEL.name} | {len(data['nodes'])} nodes | {total:,} triangles | {len(data['images'])} textures")

    if "--editor-copy" in sys.argv:
        output = HERE / "preview" / (MODEL.stem + ".blend")
        output.parent.mkdir(exist_ok=True)
        if output.exists():
            raise FileExistsError(f"Preserving existing editor file {output}")
        bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True, copy=True)


if __name__ == "__main__":
    verify()
