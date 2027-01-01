# Makes the test models for the Stage readers.
#
#   /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
#       --python make_fixtures.py -- <folder>
#
# Everything is built from numbers in this file, so a run on another Mac gives the same models.
# Colours set here are linear, which is what Blender's Base Color holds.

import math
import os
import struct
import sys
import zlib

import bmesh
import bpy

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.dirname(os.path.abspath(__file__))
os.makedirs(OUT, exist_ok=True)


def path(name):
    return os.path.join(OUT, name)


def empty_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def box_geometry(size, centre=(0.0, 0.0, 0.0)):
    sx, sy, sz = (s / 2 for s in size)
    cx, cy, cz = centre
    corners = [(cx + x * sx, cy + y * sy, cz + z * sz)
               for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    # Each face counter-clockwise seen from outside.
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return corners, faces


def mesh_object(name, boxes, location=(0.0, 0.0, 0.0)):
    points, faces = [], []
    for size, centre in boxes:
        corners, quads = box_geometry(size, centre)
        base = len(points)
        points += corners
        faces += [tuple(base + i for i in quad) for quad in quads]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    thing = bpy.data.objects.new(name, mesh)
    thing.location = location
    bpy.context.scene.collection.objects.link(thing)
    return thing


def material(name, colour, roughness, metallic=0.0, picture=None):
    made = bpy.data.materials.new(name)
    tree = made.node_tree
    if tree is None or not any(node.type == "BSDF_PRINCIPLED" for node in tree.nodes):
        made.use_nodes = True  # Blender before 5.0 starts a material without nodes.
        tree = made.node_tree
    shader = next(node for node in tree.nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (colour[0], colour[1], colour[2], 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    if picture is not None:
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = picture
        tree.links.new(node.outputs["Color"], shader.inputs["Base Color"])
    made.diffuse_color = (colour[0], colour[1], colour[2], 1.0)
    return made


def write_png(file, width, height, pixel):
    """A plain 8-bit RGB PNG, written by hand so it does not depend on Blender's image saving."""
    rows = b""
    for y in range(height):
        rows += b"\x00" + b"".join(bytes(pixel(x, y)) for x in range(width))

    def chunk(kind, body):
        return (struct.pack(">I", len(body)) + kind + body
                + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF))

    with open(file, "wb") as handle:
        handle.write(b"\x89PNG\r\n\x1a\n")
        handle.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
        handle.write(chunk(b"IDAT", zlib.compress(rows, 9)))
        handle.write(chunk(b"IEND", b""))


def export_glb(name, separate=False):
    bpy.ops.export_scene.gltf(filepath=path(name),
                              export_format="GLTF_SEPARATE" if separate else "GLB",
                              export_apply=True, use_selection=False, export_yup=True)


def export_usd(name):
    bpy.ops.wm.usd_export(filepath=path(name), selected_objects_only=False)


# ---------------------------------------------------------------- desk

def make_desk():
    empty_scene()
    wood = material("Wood", (0.55, 0.27, 0.07), 0.65)
    steel = material("Steel", (0.05, 0.05, 0.06), 0.35, metallic=1.0)
    paint = material("Paint", (0.10, 0.30, 0.60), 0.50)

    # 1.8 wide (X), 0.9 deep (Y), 0.75 tall (Z). The top is 5 cm thick.
    top = mesh_object("Top", [((1.8, 0.9, 0.05), (0, 0, 0))], location=(0, 0, 0.725))
    top.data.materials.append(wood)

    legs = mesh_object("Legs", [((0.06, 0.06, 0.70), (x, y, 0.35))
                                for x in (-0.87, 0.87) for y in (-0.42, 0.42)])
    legs.data.materials.append(steel)

    drawer = mesh_object("Drawer", [((0.5, 0.6, 0.15), (0, 0, 0))], location=(0.4, -0.1, 0.625))
    drawer.data.materials.append(paint)

    export_glb("desk.glb")
    export_glb("desk.gltf", separate=True)
    # A compressed copy, which the Stage must refuse in plain words.
    try:
        bpy.ops.export_scene.gltf(filepath=path("desk_draco.glb"), export_format="GLB", export_apply=True,
                                  export_draco_mesh_compression_enable=True)
    except Exception as problem:
        print("FIXTURES: no draco:", problem)
    export_usd("desk.usdz")
    export_usd("desk.usdc")
    export_usd("desk.usda")
    # The same desk written with Y up, to check that a file that already stands is left alone.
    bpy.ops.wm.usd_export(filepath=path("desk_yup.usdc"), selected_objects_only=False,
                          convert_orientation=True, export_global_forward_selection="NEGATIVE_Z",
                          export_global_up_selection="Y")
    bpy.ops.wm.obj_export(filepath=path("desk.obj"), export_selected_objects=False)
    # STL and PLY cannot say which way is up. Blender writes them Z up unless told otherwise;
    # these two are written Y up, the way the Stage expects a file to stand.
    bpy.ops.wm.stl_export(filepath=path("desk.stl"), forward_axis="NEGATIVE_Z", up_axis="Y")
    bpy.ops.wm.ply_export(filepath=path("desk.ply"), forward_axis="NEGATIVE_Z", up_axis="Y")
    bpy.ops.export_scene.fbx(filepath=path("desk.fbx"), use_selection=False)
    try:
        bpy.ops.wm.alembic_export(filepath=path("desk.abc"), selected=False, as_background_job=False)
    except Exception as problem:
        print("FIXTURES: no alembic:", problem)
    for old in ("desk.blend", "desk.blend1"):  # so a second run leaves no backup copy behind
        if os.path.exists(path(old)):
            os.remove(path(old))
    bpy.ops.wm.save_as_mainfile(filepath=path("desk.blend"), compress=True)


# ---------------------------------------------------------------- crate

def make_crate():
    empty_scene()
    png = path("checker.png")
    # Two colours: the top left quarter is red and the rest is blue, so a picture that has been
    # flipped either way, or turned, can be told from one that has not.
    write_png(png, 64, 64, lambda x, y: (200, 60, 40) if x < 32 and y < 32 else (40, 90, 200))
    picture = bpy.data.images.load(png)
    picture.pack()
    printed = material("Printed", (1.0, 1.0, 1.0), 0.6, picture=picture)
    plain = material("Plain", (0.2, 0.7, 0.3), 0.4)

    # A parent that is moved, turned a quarter turn about Blender's Z and doubled.
    rig = bpy.data.objects.new("Rig", None)
    rig.location = (1.0, 2.0, 0.5)
    rig.rotation_euler = (0.0, 0.0, math.radians(90))
    rig.scale = (2.0, 2.0, 2.0)
    bpy.context.scene.collection.objects.link(rig)

    # A box 1.0 x 0.6 x 0.4 with picture coordinates, sitting off the parent's centre.
    mesh = bpy.data.meshes.new("Crate")
    build = bmesh.new()
    build.loops.layers.uv.verify()  # without a layer to write to, calc_uvs does nothing
    bmesh.ops.create_cube(build, size=1.0, calc_uvs=True)
    for point in build.verts:
        point.co.x *= 1.0
        point.co.y *= 0.6
        point.co.z *= 0.4
    build.to_mesh(mesh)
    build.free()
    crate = bpy.data.objects.new("Crate", mesh)
    crate.parent = rig
    crate.location = (0.5, 0.0, 0.2)
    crate.data.materials.append(printed)
    bpy.context.scene.collection.objects.link(crate)

    # One thing scaled by a negative number on one axis.
    mirror = mesh_object("Mirror", [((0.5, 0.5, 0.5), (0, 0, 0))], location=(-2.0, 0.0, 0.25))
    mirror.scale = (-1.0, 1.5, 1.0)
    mirror.data.materials.append(plain)

    export_glb("crate.glb")
    export_usd("crate.usdz")
    # The same crate with its picture stored as WebP, the way many exporters now write it.
    try:
        bpy.ops.export_scene.gltf(filepath=path("crate_webp.glb"), export_format="GLB", export_apply=True,
                                  export_image_format="WEBP", export_image_quality=100)
    except Exception as problem:
        print("FIXTURES: no webp:", problem)
    # The .mtl names checker.png, which stays beside it.
    bpy.ops.wm.obj_export(filepath=path("crate.obj"), export_selected_objects=False, path_mode="STRIP")


# ---------------------------------------------------------------- strip

def make_strip():
    empty_scene()
    red = material("Red", (0.8, 0.1, 0.1), 0.5)
    blue = material("Blue", (0.1, 0.1, 0.8), 0.5)
    # Four squares in a row on the floor, coloured in turn.
    points = [(x * 0.5, y * 0.5, 0.0) for x in range(5) for y in range(2)]
    faces = [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(4)]
    mesh = bpy.data.meshes.new("Strip")
    mesh.from_pydata(points, [], faces)
    mesh.update()
    mesh.materials.append(red)
    mesh.materials.append(blue)
    for index, face in enumerate(mesh.polygons):
        face.material_index = index % 2
    strip = bpy.data.objects.new("Strip", mesh)
    bpy.context.scene.collection.objects.link(strip)

    export_glb("strip.glb")
    export_usd("strip.usdz")
    bpy.ops.wm.obj_export(filepath=path("strip.obj"), export_selected_objects=False)


# ---------------------------------------------------------------- twins

def make_twins():
    empty_scene()
    # Two objects that share one mesh, so the object's name and the mesh's name differ.
    points, faces = box_geometry((0.4, 0.4, 0.4), (0, 0, 0.2))
    mesh = bpy.data.meshes.new("Box")
    mesh.from_pydata(points, [], faces)
    mesh.update()
    for name, x in (("Left", -1.0), ("Right", 1.0)):
        thing = bpy.data.objects.new(name, mesh)
        thing.location = (x, 0.0, 0.0)
        bpy.context.scene.collection.objects.link(thing)
    export_glb("twins.glb")
    export_usd("twins.usda")


make_desk()
make_crate()
make_strip()
make_twins()
print("FIXTURES: done")
