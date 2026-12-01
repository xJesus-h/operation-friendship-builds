# Operation Friendship — pipe-room props, built procedurally in Blender (5.x).
# Run:  blender -b -P build_props.py -- <out_dir>
# Each prop: <out_dir>/<name>.blend (editable) + <out_dir>/<name>.glb (Godot).
# Flat-colour materials only (Godot turns them into cel-shaded toon + black outline).
# Blender is Z-up; the glTF export converts to Y-up. Units: metres.
import bpy, bmesh, math, os, random, sys

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)
R = random.Random(7)

_mats = {}
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()

def mat(name, rgb):
    key = (name, rgb)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = 1.0
    _mats[key] = m
    return m

def _link(o, m, parent):
    o.data.materials.append(m)
    if parent:
        o.parent = parent
    return o

def box(name, size, loc, m, rot=(0, 0, 0), parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    return _link(o, m, parent)

def cyl(name, r, depth, loc, m, rot=(0, 0, 0), verts=12, r2=None, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=r, radius2=r if r2 is None else r2, depth=depth)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    for p in me.polygons:
        p.use_smooth = False
    return _link(o, m, parent)

def rock(name, r, loc, m, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
    for v in bm.verts:
        v.co *= 0.75 + R.random() * 0.5
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (R.random() * 3, R.random() * 3, R.random() * 3)
    return _link(o, m, parent)

def text(name, body, size, loc, rot, m, parent=None, extrude=0.004):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = body
    cu.size = size
    cu.extrude = extrude
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    o = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    o.data.materials.append(m)
    bpy.context.view_layer.objects.active = o
    for s in bpy.context.selected_objects:
        s.select_set(False)
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.view_layer.objects.active
    if parent:
        o.parent = parent
    return o

def root(name):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    return e

def save(name):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, name + ".blend"))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              export_yup=True, export_apply=True)
    print("BUILT", name)

RUST = (0.72, 0.42, 0.24); RUST_D = (0.40, 0.19, 0.09); RUST_L = (0.90, 0.62, 0.38)
BOLT = (0.30, 0.28, 0.26); TEAL = (0.14, 0.40, 0.62); TEAL_D = (0.09, 0.26, 0.44)
NAVY = (0.07, 0.13, 0.26); GRILLE = (0.55, 0.58, 0.62); DARK = (0.06, 0.06, 0.07)
LOCKER = (0.20, 0.35, 0.56); LOCKER_D = (0.12, 0.21, 0.35); WOOD = (0.46, 0.31, 0.18)
WOOD_D = (0.28, 0.18, 0.10); CONC = (0.45, 0.43, 0.40); METAL = (0.50, 0.52, 0.55)
OLIVE = (0.36, 0.40, 0.26); OLIVE_D = (0.25, 0.28, 0.18); PAD = (0.18, 0.19, 0.18)
BOOT = (0.17, 0.13, 0.10); YELLOW = (0.95, 0.78, 0.15); RED = (0.75, 0.08, 0.06)

def rust_patches(parent, n, area, z, m_d, m_l, flat_axis="z"):
    """Flat rust/grime patches laid on a surface: area = (xmin, xmax, ymin, ymax)."""
    for i in range(n):
        x = R.uniform(area[0], area[1]); y = R.uniform(area[2], area[3])
        w = R.uniform(0.12, 0.45); l = R.uniform(0.08, 0.3)
        box(f"rust{i}", (w, l, 0.006), (x, y, z), m_d, rot=(0, 0, R.random() * 3), parent=parent)
        if R.random() < 0.5:
            box(f"rustL{i}", (w * 0.4, l * 0.3, 0.008), (x + 0.03, y + 0.02, z), m_l, rot=(0, 0, R.random() * 3), parent=parent)

# ---------------------------------------------------------------- duct_run (plain run; vents are separate prototypes)
def duct_run():
    reset(); r = root("duct_run")
    teal, tealD = mat("duct_teal", TEAL), mat("duct_band", TEAL_D)
    rd, rl = mat("rust_dark", RUST_D), mat("rust_light", RUST_L)
    L, W, H = 5.2, 1.1, 0.5
    box("duct", (L, W, H), (0, 0, 0), teal, parent=r)
    for x in [-2.45, -0.8, 0.8, 2.45]:
        box(f"band{x}", (0.1, W + 0.04, H + 0.04), (x, 0, 0), tealD, parent=r)
        box(f"hanger{x}", (0.05, 0.05, 0.45), (x, 0, H / 2 + 0.22), tealD, parent=r)
    rust_patches(r, 6, (-2.5, 2.5, -0.5, 0.5), -H / 2 - 0.004, rd, rl)
    for side in (-1, 1):
        for i in range(3):
            box(f"streak{side}{i}", (R.uniform(0.05, 0.12), 0.006, R.uniform(0.15, 0.35)),
                (R.uniform(-2.4, 2.4), side * (W / 2 + 0.005), -0.08), rd, parent=r)
    save("duct_run")

# ---------------------------------------------------------------- vent prototypes (3 shapes; Godot varies number + colour)
# Each vent hangs under a duct, opening facing down (-Z). "vent_colour" = the ID colour ring (recoloured per vent in Godot).
def _vent_common(r, frame_m, colour_m):
    pass

def vent_round():
    reset(); r = root("vent_round")
    col, grille, dark = mat("vent_colour", (0.9, 0.8, 0.2)), mat("grille", GRILLE), mat("fan_dark", DARK)
    cyl("ring", 0.40, 0.06, (0, 0, -0.02), col, verts=24, parent=r)
    cyl("rim", 0.34, 0.09, (0, 0, -0.05), grille, verts=24, parent=r)
    cyl("hole", 0.28, 0.1, (0, 0, -0.06), dark, verts=24, parent=r)
    cyl("hub", 0.07, 0.12, (0, 0, -0.09), grille, verts=10, parent=r)
    for b in range(5):
        box(f"blade{b}", (0.5, 0.07, 0.012), (0, 0, -0.1), grille, rot=(0.3, 0, b * math.pi / 5), parent=r)
    save("vent_round")

def vent_square():
    reset(); r = root("vent_square")
    col, grille, dark = mat("vent_colour", (0.9, 0.8, 0.2)), mat("grille", GRILLE), mat("fan_dark", DARK)
    box("ring", (0.78, 0.78, 0.05), (0, 0, -0.02), col, parent=r)
    box("frame", (0.66, 0.66, 0.08), (0, 0, -0.05), grille, parent=r)
    box("hole", (0.54, 0.54, 0.09), (0, 0, -0.06), dark, parent=r)
    for k in range(6):   # louvres
        box(f"louvre{k}", (0.54, 0.05, 0.012), (0, -0.23 + k * 0.092, -0.1), grille, rot=(0.55, 0, 0), parent=r)
    save("vent_square")

def vent_octagon():
    reset(); r = root("vent_octagon")
    col, grille, dark = mat("vent_colour", (0.9, 0.8, 0.2)), mat("grille", GRILLE), mat("fan_dark", DARK)
    cyl("ring", 0.42, 0.06, (0, 0, -0.02), col, verts=8, rot=(0, 0, math.pi / 8), parent=r)
    cyl("rim", 0.35, 0.09, (0, 0, -0.05), grille, verts=8, rot=(0, 0, math.pi / 8), parent=r)
    cyl("hole", 0.29, 0.1, (0, 0, -0.06), dark, verts=8, rot=(0, 0, math.pi / 8), parent=r)
    for k in range(3):   # cage bars, both ways
        box(f"barx{k}", (0.58, 0.035, 0.035), (0, -0.15 + k * 0.15, -0.11), grille, parent=r)
        box(f"bary{k}", (0.035, 0.58, 0.035), (-0.15 + k * 0.15, 0, -0.12), grille, parent=r)
    save("vent_octagon")

# ---------------------------------------------------------------- burst_pipe
def burst_pipe():
    reset(); r = root("burst_pipe")
    rust, rd, rl, bolt = mat("pipe_rust", RUST), mat("rust_dark", RUST_D), mat("rust_light", RUST_L), mat("bolt", BOLT)
    dark = mat("pipe_inside", DARK)
    # pipe along X, radius 0.3, length 4
    cyl("pipe", 0.3, 4.0, (0, 0, 0), rust, rot=(0, math.pi / 2, 0), verts=16, parent=r)
    for fx in (-1.3, 1.3):
        cyl(f"flange{fx}", 0.41, 0.13, (fx, 0, 0), rust, rot=(0, math.pi / 2, 0), verts=16, parent=r)
        for k in range(8):
            a = k * math.tau / 8
            cyl(f"bolt{fx}_{k}", 0.045, 0.2, (fx, math.cos(a) * 0.35, math.sin(a) * 0.35), bolt,
                rot=(0, math.pi / 2, 0), verts=6, parent=r)
    # the split: a dark gash on top with torn metal petals bent outward
    box("gash", (0.5, 0.14, 0.04), (0.25, 0, 0.29), dark, parent=r)
    for k, (dx, ang) in enumerate([(-0.05, 0.6), (0.2, -0.5), (0.45, 0.7), (0.1, -0.9), (0.35, 0.4)]):
        box(f"petal{k}", (0.16, 0.12, 0.02), (0.25 + dx - 0.2, 0.09 * (1 if k % 2 else -1), 0.33),
            rust, rot=(ang, 0.2 * k, 0), parent=r)
    # rust on the top half
    for i in range(16):
        x = R.uniform(-1.8, 1.8); a = R.uniform(0.3, 2.8)
        y, z = math.cos(a) * 0.302, math.sin(a) * 0.302
        box(f"rust{i}", (R.uniform(0.15, 0.5), R.uniform(0.08, 0.18), 0.008), (x, y, z), rd if i % 3 else rl,
            rot=(a - math.pi / 2, 0, 0), parent=r)
    save("burst_pipe")

# ---------------------------------------------------------------- lockers
def lockers():
    reset(); r = root("lockers")
    blue, blueD, dark, metal = mat("locker_blue", LOCKER), mat("locker_dark", LOCKER_D), mat("locker_inside", DARK), mat("handle", METAL)
    rd = mat("rust_dark", RUST_D)
    for i in range(3):
        x = (i - 1) * 0.52
        box(f"body{i}", (0.5, 0.5, 1.9), (x, 0, 0.95), blueD, parent=r)
        if i == 2:   # one door ajar: dark inside, door swung 40 degrees on its hinge
            box("inside", (0.44, 0.02, 1.8), (x, -0.24, 0.95), dark, parent=r)
            hinge = root("hinge"); hinge.parent = r; hinge.location = (x - 0.25, -0.26, 0.95); hinge.rotation_euler = (0, 0, -0.7)
            door = box("door2", (0.48, 0.03, 1.84), (0.24, 0, 0), blue, parent=hinge)
            for v in range(4):
                box(f"slit2_{v}", (0.3, 0.01, 0.025), (0.24, -0.02, 0.75 - v * 0.06), blueD, parent=hinge)
            box("handle2", (0.03, 0.03, 0.14), (0.42, -0.03, 0.05), metal, parent=hinge)
        else:
            d = box(f"door{i}", (0.46, 0.03, 1.82), (x, -0.26, 0.95), blue, parent=r)
            if i == 0:   # dented door: tilted inset panel
                box("dent", (0.25, 0.02, 0.35), (x + 0.05, -0.27, 0.6), blueD, rot=(0.08, 0.1, 0.05), parent=r)
            for v in range(4):
                box(f"slit{i}_{v}", (0.3, 0.01, 0.025), (x, -0.28, 1.7 - v * 0.06), blueD, parent=r)
            box(f"handle{i}", (0.03, 0.03, 0.14), (x + 0.17, -0.29, 1.0), metal, parent=r)
        box(f"grime{i}", (0.46, 0.012, 0.3), (x, -0.28, 0.15), rd, parent=r)
    box("top", (1.6, 0.52, 0.04), (0, 0, 1.92), blueD, parent=r)
    save("lockers")

# ---------------------------------------------------------------- debris_crate
def debris_crate():
    reset(); r = root("debris_crate")
    wood, woodD, metal, conc, char = mat("wood", WOOD), mat("wood_dark", WOOD_D), mat("sheet_metal", METAL), mat("concrete", CONC), mat("charred", (0.1, 0.08, 0.07))
    # broken crate: three sides + split lid
    box("c_back", (0.9, 0.05, 0.55), (0, 0.27, 0.27), wood, parent=r)
    box("c_left", (0.05, 0.55, 0.55), (-0.43, 0, 0.27), wood, parent=r)
    box("c_bottom", (0.9, 0.55, 0.05), (0, 0, 0.02), woodD, parent=r)
    box("c_lid", (0.6, 0.55, 0.04), (0.1, -0.1, 0.5), wood, rot=(0.5, 0.15, 0.3), parent=r)
    for k in range(3):
        box(f"slat{k}", (0.9, 0.04, 0.12), (0, 0.29, 0.1 + k * 0.18), woodD, parent=r)
    # splintered planks, sheet metal and concrete chunks
    for k in range(9):
        box(f"plank{k}", (R.uniform(0.4, 1.0), R.uniform(0.06, 0.12), 0.03),
            (R.uniform(-1.2, 1.2), R.uniform(-1.0, 1.0), 0.03 + R.random() * 0.1),
            [wood, woodD, char][k % 3], rot=(R.uniform(-0.3, 0.3), R.uniform(-0.4, 0.4), R.random() * 3), parent=r)
    for k in range(3):
        box(f"sheet{k}", (R.uniform(0.4, 0.7), R.uniform(0.3, 0.5), 0.015),
            (R.uniform(-1.0, 1.0), R.uniform(-0.9, 0.9), 0.06), metal, rot=(R.uniform(-0.4, 0.4), R.uniform(-0.3, 0.3), R.random() * 3), parent=r)
    for k in range(8):
        rock(f"chunk{k}", R.uniform(0.06, 0.16), (R.uniform(-1.3, 1.3), R.uniform(-1.1, 1.1), 0.05), conc, parent=r)
    save("debris_crate")

# ---------------------------------------------------------------- fuse_alarm (fuse box + red alarm lamp)
def fuse_alarm():
    reset(); r = root("fuse_alarm")
    grey, dark, red, glow, cable = mat("fuse_grey", (0.55, 0.57, 0.6)), mat("fuse_dark", (0.25, 0.26, 0.28)), mat("switch_red", RED), mat("alarm_glass_glow", (1.0, 0.15, 0.08)), mat("cable", DARK)
    box("box", (0.36, 0.14, 0.5), (0, 0.07, 1.4), grey, parent=r)
    box("door_line", (0.005, 0.005, 0.46), (0, 0.142, 1.4), dark, parent=r)
    box("switch", (0.06, 0.04, 0.1), (0.1, 0.15, 1.5), red, parent=r)
    box("label", (0.18, 0.004, 0.06), (-0.05, 0.142, 1.58), mat("label_yel", YELLOW), parent=r)
    cyl("conduit", 0.025, 1.1, (0.12, 0.05, 2.15), cable, parent=r, verts=6)
    cyl("cable_down", 0.02, 0.9, (-0.1, 0.04, 0.7), cable, parent=r, verts=6)
    # alarm lamp above: bracket + base + red dome
    box("bracket", (0.06, 0.25, 0.06), (0, 0.12, 2.2), dark, parent=r)
    cyl("lamp_base", 0.09, 0.06, (0, 0.25, 2.2), dark, rot=(math.pi / 2, 0, 0), parent=r, verts=10)
    cyl("lamp_dome", 0.08, 0.16, (0, 0.25, 2.3), glow, parent=r, verts=10, r2=0.05)
    save("fuse_alarm")

# ---------------------------------------------------------------- danger_sign
def danger_sign():
    reset(); r = root("danger_sign")
    yel, red, blk, wall = mat("sign_yellow", (0.93, 0.85, 0.6)), mat("sign_red", RED), mat("sign_black", DARK), mat("sign_rust", RUST_D)
    box("plate", (0.6, 0.02, 0.45), (0, 0, 0), yel, parent=r)
    box("band", (0.6, 0.022, 0.13), (0, 0, 0.14), red, parent=r)
    text("t1", "DANGER", 0.09, (0, -0.013, 0.14), (math.pi / 2, 0, 0), mat("sign_white", (0.97, 0.95, 0.9)), parent=r)
    text("t2", "PIPELINE", 0.075, (0, -0.013, 0.0), (math.pi / 2, 0, 0), blk, parent=r)
    text("t3", "HIGH PRESSURE", 0.045, (0, -0.013, -0.1), (math.pi / 2, 0, 0), blk, parent=r)
    box("tri", (0.1, 0.02, 0.1), (0.22, -0.003, -0.14), mat("tri_yel", YELLOW), rot=(0, math.pi / 4, 0), parent=r)
    box("worn", (0.14, 0.023, 0.1), (-0.24, 0, -0.18), wall, rot=(0, 0.4, 0), parent=r)
    for k in range(4):
        cyl(f"rivet{k}", 0.012, 0.03, ((-0.27 if k % 2 else 0.27), -0.01, (0.19 if k < 2 else -0.19)), mat("rivet", BOLT), rot=(math.pi / 2, 0, 0), parent=r, verts=6)
    save("danger_sign")

# ---------------------------------------------------------------- legs_kit (first-person legs, cutscene kit)
def xtube(name, r0, r1, length, m, start, ang_y=0.0, verts=10, parent=None):
    """Tapered tube from `start` along +X, tilted by ang_y (positive = rising)."""
    dx, dz = math.cos(ang_y) * length, math.sin(ang_y) * length
    mid = (start[0] + dx / 2, start[1], start[2] + dz / 2)
    return cyl(name, r1, length, mid, m, rot=(0, math.pi / 2 - ang_y, 0), verts=verts, r2=r0, parent=parent)

def knee_pad(name, at, tilt, pad_m, strap_m, parent):
    shell = cyl(name + "_shell", 0.085, 0.05, at, pad_m, rot=(0, tilt, 0), verts=10, r2=0.06, parent=parent)
    cyl(name + "_cap", 0.05, 0.03, (at[0] + math.sin(tilt) * 0.035, at[1], at[2] + math.cos(tilt) * 0.035), pad_m,
        rot=(0, tilt, 0), verts=10, r2=0.03, parent=parent)
    for k in (-1, 1):
        cyl(f"{name}_strap{k}", 0.095, 0.022, (at[0] + k * 0.07 * math.cos(tilt), at[1], at[2] - k * 0.07 * math.sin(tilt) - 0.02),
            strap_m, rot=(0, tilt + math.pi / 2, 0), verts=10, parent=parent)

def boot(name, at, m_up, m_sole, m_lace, parent):
    box(name + "_upper", (0.26, 0.13, 0.2), (at[0], at[1], at[2] + 0.02), m_up, parent=parent)
    box(name + "_toe", (0.14, 0.12, 0.11), (at[0] + 0.16, at[1], at[2] - 0.025), m_up, parent=parent)
    box(name + "_sole", (0.36, 0.14, 0.04), (at[0] + 0.05, at[1], at[2] - 0.09), m_sole, parent=parent)
    for k in range(4):
        box(f"{name}_lace{k}", (0.012, 0.1, 0.008), (at[0] - 0.06 + k * 0.045, at[1], at[2] + 0.125), m_lace, parent=parent)

def legs_kit():
    reset(); r = root("legs_kit")
    olive, oliveD, pad, strap = mat("trouser_olive", (0.38, 0.42, 0.27)), mat("trouser_dark", (0.27, 0.3, 0.19)), mat("knee_pad", (0.17, 0.18, 0.18)), mat("strap", DARK)
    bootM, sole, lace = mat("boot_khaki", (0.44, 0.42, 0.3)), mat("boot_sole", (0.12, 0.1, 0.08)), mat("lace", (0.2, 0.18, 0.14))
    brass, pouch = mat("brass", (0.78, 0.62, 0.25)), mat("pouch", (0.3, 0.34, 0.21))
    # left leg: flat on the floor under the pipe
    xtube("thighL", 0.085, 0.07, 0.5, olive, (0.0, -0.13, 0.0), parent=r)
    xtube("shinL", 0.065, 0.055, 0.45, oliveD, (0.5, -0.13, -0.01), parent=r)
    knee_pad("padL", (0.5, -0.13, 0.06), 0.0, pad, strap, r)
    boot("bootL", (1.02, -0.13, 0.03), bootM, sole, lace, r)
    for k in range(3):
        cyl(f"cargo_fold{k}", 0.088, 0.015, (0.12 + k * 0.12, -0.13, 0.0), oliveD, rot=(0, math.pi / 2, 0), verts=10, parent=r)
    # right leg: bent up over the pipe, knee pad facing the camera
    knee = (0.42, 0.15, 0.42)
    xtube("thighR", 0.085, 0.072, 0.6, olive, (0.0, 0.15, 0.03), ang_y=0.62, parent=r)
    xtube("shinR", 0.066, 0.055, 0.55, oliveD, (knee[0] + 0.04, 0.15, knee[2]), ang_y=-0.9, parent=r)
    knee_pad("padR", (knee[0] + 0.06, 0.15, knee[2] + 0.06), -0.6, pad, strap, r)
    boot("bootR", (0.83, 0.15, 0.03), bootM, sole, lace, r)
    # thigh pouch with rounds, as on the cutscene soldier
    box("pouch_body", (0.16, 0.06, 0.12), (0.25, -0.24, 0.03), pouch, parent=r)
    for k in range(4):
        cyl(f"round{k}", 0.009, 0.06, (0.2 + k * 0.03, -0.27, 0.11), brass, verts=6, parent=r)
    save("legs_kit")

# ---------------------------------------------------------------- fp_arm (first-person arm parts, cutscene kit)
# Parts are separate named objects; Godot's hands.gd puts each on its joint. Godot -Z (forward) = Blender +Y,
# Godot +Y (up) = Blender +Z. Fingers grow along +Y from their joint.
SKIN = (0.86, 0.62, 0.47); GLOVE = (0.07, 0.07, 0.075); GLOVE_PAD = (0.2, 0.2, 0.21)
SLEEVE = (0.33, 0.38, 0.24); SLEEVE_D = (0.24, 0.28, 0.17); PATCH = (0.18, 0.2, 0.13)

def bevel_box(name, size, loc, m, off=0.006, parent=None):
    o = box(name, size, loc, m, parent=parent)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=off, segments=2, affect="EDGES")
    bm.to_mesh(o.data); bm.free()
    return o

def tube(name, r0, r1, length, m, y0=0.0, verts=8, parent=None, cap_tip=False):
    """Tapered tube along +Y from y0, optional rounded tip."""
    o = cyl(name, r0, length, (0, y0 + length / 2, 0), m, rot=(-math.pi / 2, 0, 0), verts=verts, r2=r1, parent=parent)
    if cap_tip:
        bm = bmesh.new(); bm.from_mesh(o.data)
        top = [v for v in bm.verts if v.co.z > length / 2 - 1e-4]
        for v in top:   # pull the cap ring in to round the fingertip
            v.co.x *= 0.7; v.co.y *= 0.7
        bm.to_mesh(o.data); bm.free()
    return o

def fp_arm():
    reset(); r = root("fp_arm")
    skin, glove, pad = mat("skin", SKIN), mat("glove", GLOVE), mat("glove_pad", GLOVE_PAD)
    sleeve, sleeveD, patch = mat("sleeve_olive", SLEEVE), mat("sleeve_fold", SLEEVE_D), mat("sleeve_patch", PATCH)
    strap, buckle = mat("wrist_strap", (0.12, 0.12, 0.12)), mat("buckle", (0.45, 0.45, 0.42))
    # sleeve: tapered olive tube from the wrist back, with fold rings and a rolled cuff
    s = root("sleeve"); s.parent = r
    tube("sleeve_tube", 0.044, 0.05, 0.42, sleeve, y0=-0.5, verts=10, parent=s)
    for k, y in enumerate([-0.45, -0.33, -0.2]):
        cyl(f"sleeve_fold{k}", 0.052, 0.018, (0, y, 0.002), sleeveD, rot=(-math.pi / 2, 0, 0.2 * k), verts=10, parent=s)
    cyl("sleeve_cuff", 0.054, 0.04, (0, -0.1, 0), sleeveD, rot=(-math.pi / 2, 0, 0), verts=10, parent=s)
    bevel_box("sleeve_patch_plate", (0.055, 0.07, 0.012), (0, -0.3, 0.05), patch, off=0.004, parent=s)
    # glove wrist: strap + buckle
    w = root("wrist"); w.parent = r
    cyl("wrist_wrap", 0.047, 0.05, (0, -0.07, 0), glove, rot=(-math.pi / 2, 0, 0), verts=10, parent=w)
    box("wrist_strap", (0.1, 0.024, 0.01), (0, -0.075, 0.046), strap, parent=w)
    box("wrist_buckle", (0.018, 0.026, 0.012), (0.04, -0.075, 0.048), buckle, parent=w)
    # palm: bevelled glove block with the hard knuckle pad on the back
    p = root("palm"); p.parent = r
    bevel_box("palm_glove", (0.098, 0.12, 0.036), (0, 0, 0), glove, off=0.008, parent=p)
    bevel_box("knuckle_plate", (0.08, 0.04, 0.012), (0, 0.035, 0.022), pad, off=0.004, parent=p)
    for k in range(4):
        cyl(f"knuckle{k}", 0.011, 0.012, (-0.03 + k * 0.02, 0.05, 0.03), pad, verts=8, parent=p)
    bevel_box("back_vent", (0.04, 0.03, 0.006), (0, -0.02, 0.019), pad, off=0.002, parent=p)
    # fingers: glove base (fingerless), bare skin tips with a glove rim; thumb the same
    lengths = [0.05, 0.055, 0.052, 0.042]
    for i, L in enumerate(lengths):
        fb = root(f"f{i}_base"); fb.parent = r
        tube(f"f{i}_base_m", 0.011, 0.0105, L, glove, verts=8, parent=fb)
        ft = root(f"f{i}_tip"); ft.parent = r
        tube(f"f{i}_tip_m", 0.0098, 0.0085, L * 0.8, skin, verts=8, parent=ft, cap_tip=True)
        cyl(f"f{i}_rim", 0.0108, 0.006, (0, 0.003, 0), glove, rot=(-math.pi / 2, 0, 0), verts=8, parent=ft)
    tb = root("thumb_base"); tb.parent = r
    tube("thumb_base_m", 0.0125, 0.0115, 0.045, glove, verts=8, parent=tb)
    tt = root("thumb_tip"); tt.parent = r
    tube("thumb_tip_m", 0.011, 0.0095, 0.035, skin, verts=8, parent=tt, cap_tip=True)
    cyl("thumb_rim", 0.012, 0.006, (0, 0.003, 0), glove, rot=(-math.pi / 2, 0, 0), verts=8, parent=tt)
    save("fp_arm")

# ---------------------------------------------------------------- soldier_body (full body, posable joints)
# Faces Blender -Y (Godot +Z). Limbs hang along -Z from their joint empties; Godot poses them by rotating
# the joints (x = swing forward/back, z = spread). Same kit as fp_arm + legs_kit.
def joint(name, loc, parent):
    e = root(name); e.parent = parent; e.location = loc
    return e

def limb(name, r0, r1, length, m, parent, verts=10):
    """Tapered limb from its joint down -Z."""
    return cyl(name, r1, length, (0, 0, -length / 2), m, verts=verts, r2=r0, parent=parent)

def soldier_body():
    reset(); r = root("soldier")
    skin, hair, stub = mat("skin", SKIN), mat("hair", (0.16, 0.11, 0.07)), mat("stubble", (0.5, 0.38, 0.3))
    sleeve, sleeveD, patch = mat("sleeve_olive", SLEEVE), mat("sleeve_fold", SLEEVE_D), mat("sleeve_patch", PATCH)
    vest, vestD, pouch = mat("vest", (0.3, 0.34, 0.21)), mat("vest_dark", (0.21, 0.24, 0.15)), mat("pouch", (0.27, 0.31, 0.19))
    glove, pad = mat("glove", GLOVE), mat("glove_pad", GLOVE_PAD)
    trouser, trouserD, kpad, strap = mat("trouser_olive", (0.38, 0.42, 0.27)), mat("trouser_dark", (0.27, 0.3, 0.19)), mat("knee_pad", (0.17, 0.18, 0.18)), mat("strap", DARK)
    bootM, sole, lace, brass = mat("boot_khaki", (0.44, 0.42, 0.3)), mat("boot_sole", (0.12, 0.1, 0.08)), mat("lace", (0.2, 0.18, 0.14)), mat("brass", (0.78, 0.62, 0.25))
    radio, metal, white = mat("radio", (0.12, 0.13, 0.12)), mat("buckle", (0.45, 0.45, 0.42)), mat("patch_text", (0.78, 0.78, 0.66))

    hips = joint("hips", (0, 0, 1.0), r)
    box("pelvis", (0.34, 0.22, 0.2), (0, 0, -0.02), trouser, parent=hips)
    box("belt", (0.36, 0.24, 0.06), (0, 0, 0.07), strap, parent=hips)
    box("belt_buckle", (0.06, 0.02, 0.05), (0, -0.125, 0.07), metal, parent=hips)
    spine = joint("spine", (0, 0, 0.08), hips)
    box("torso", (0.36, 0.21, 0.5), (0, 0, 0.25), sleeve, parent=spine)
    bevel_box("vest_front", (0.4, 0.07, 0.38), (0, -0.11, 0.27), vest, off=0.015, parent=spine)
    bevel_box("vest_back", (0.4, 0.07, 0.4), (0, 0.11, 0.27), vest, off=0.015, parent=spine)
    for sx in (-1, 1):
        box(f"vest_strap{sx}", (0.07, 0.26, 0.04), (sx * 0.13, 0, 0.47), vestD, parent=spine)
        box(f"cummerbund{sx}", (0.04, 0.2, 0.16), (sx * 0.19, 0, 0.16), vestD, parent=spine)
    for k in range(3):   # magazine pouches across the front
        bevel_box(f"mag_pouch{k}", (0.1, 0.05, 0.13), (-0.11 + k * 0.11, -0.16, 0.18), pouch, off=0.008, parent=spine)
        box(f"mag_flap{k}", (0.1, 0.055, 0.03), (-0.11 + k * 0.11, -0.165, 0.245), vestD, parent=spine)
    box("admin_pouch", (0.16, 0.04, 0.1), (0, -0.155, 0.36), pouch, parent=spine)
    for k in range(5):   # rounds on the vest, as in the cutscene
        cyl(f"vest_round{k}", 0.009, 0.06, (0.05 + k * 0.022, -0.19, 0.06), brass, verts=6, parent=spine)
    box("radio", (0.07, 0.045, 0.13), (-0.14, -0.13, 0.5), radio, parent=spine)          # radio on the left shoulder strap
    cyl("radio_antenna", 0.006, 0.22, (-0.16, -0.13, 0.66), radio, verts=6, parent=spine)
    box("radio_knob", (0.015, 0.015, 0.02), (-0.125, -0.13, 0.575), metal, parent=spine)

    neck = joint("neck", (0, 0, 0.49), spine)
    cyl("neck_m", 0.06, 0.08, (0, 0, 0.04), skin, verts=8, parent=neck)
    head = joint("head", (0, 0, 0.06), neck)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.11)
    for v in bm.verts:
        v.co.z *= 1.15; v.co.y *= 1.05
    me = bpy.data.meshes.new("head_m"); bm.to_mesh(me); bm.free()
    ho = bpy.data.objects.new("head_m", me); bpy.context.collection.objects.link(ho); ho.location = (0, 0, 0.12); ho.data.materials.append(skin); ho.parent = head
    hb = bmesh.new(); bmesh.ops.create_icosphere(hb, subdivisions=2, radius=0.118)
    bmesh.ops.delete(hb, geom=[v for v in hb.verts if v.co.z < -0.01 and v.co.y < 0.02], context="VERTS")
    for v in hb.verts:
        v.co.z = v.co.z * 1.12 + 0.01
    hm = bpy.data.meshes.new("hair_m"); hb.to_mesh(hm); hb.free()
    hr = bpy.data.objects.new("hair_m", hm); bpy.context.collection.objects.link(hr); hr.location = (0, 0.01, 0.14); hr.data.materials.append(hair); hr.parent = head
    box("stubble_jaw", (0.17, 0.08, 0.06), (0, -0.055, 0.04), stub, parent=head)
    box("nose", (0.03, 0.04, 0.05), (0, -0.115, 0.13), skin, parent=head)
    for sx in (-1, 1):
        box(f"brow{sx}", (0.05, 0.015, 0.014), (sx * 0.04, -0.108, 0.175), hair, parent=head)
        box(f"eye{sx}", (0.03, 0.01, 0.012), (sx * 0.04, -0.11, 0.155), mat("eye", DARK), parent=head)
        cyl(f"ear{sx}", 0.025, 0.02, (sx * 0.115, 0, 0.13), skin, rot=(0, math.pi / 2, 0), verts=8, parent=head)

    for side, sx in (("L", 1), ("R", -1)):   # character's left = +X
        sh = joint(f"shoulder_{side}", (sx * 0.23, 0, 0.47), spine)
        cyl(f"deltoid_{side}", 0.065, 0.1, (0, 0, -0.03), sleeve, verts=10, parent=sh)
        limb(f"upper_arm_{side}", 0.058, 0.05, 0.29, sleeve, sh)
        cyl(f"sleeve_fold_{side}", 0.056, 0.02, (0, 0, -0.18), sleeveD, verts=10, parent=sh)
        if side == "L":   # OPERATION FRIENDSHIP patch on the left upper arm
            bevel_box("arm_patch", (0.012, 0.06, 0.07), (0.058, 0, -0.1), patch, off=0.003, parent=sh)
            text("arm_patch_text", "OPERATION\nFRIENDSHIP", 0.0085, (0.065, 0, -0.1), (math.pi / 2, 0, math.pi / 2), white, parent=sh, extrude=0.0008)
        el = joint(f"elbow_{side}", (0, 0, -0.29), sh)
        limb(f"forearm_{side}", 0.05, 0.043, 0.25, sleeve, el)
        cyl(f"cuff_{side}", 0.05, 0.04, (0, 0, -0.2), sleeveD, verts=10, parent=el)
        wr = joint(f"wrist_{side}", (0, 0, -0.25), el)
        cyl(f"wrist_wrap_{side}", 0.045, 0.04, (0, 0, -0.01), glove, verts=10, parent=wr)
        bevel_box(f"hand_{side}", (0.035, 0.09, 0.1), (0, 0, -0.07), glove, off=0.01, parent=wr)
        bevel_box(f"knuckles_{side}", (0.012, 0.06, 0.035), (0, -0.0, -0.08), pad, off=0.004, parent=wr)
        for k in range(4):
            limb(f"finger_{side}{k}", 0.009, 0.008, 0.045, skin, joint(f"fj_{side}{k}", (0, -0.03 + k * 0.02, -0.12), wr), verts=6)
        limb(f"thumb_{side}", 0.011, 0.009, 0.045, glove, joint(f"tj_{side}", (0, -0.05, -0.05), wr), verts=6)

        hp = joint(f"hip_{side}", (sx * 0.1, 0, -0.06), hips)
        limb(f"thigh_{side}", 0.09, 0.075, 0.45, trouser, hp)
        for k in range(2):
            cyl(f"cargo_{side}{k}", 0.092, 0.015, (0, 0, -0.12 - k * 0.12), trouserD, verts=10, parent=hp)
        box(f"thigh_pouch_{side}", (0.06, 0.15, 0.13), (sx * 0.085, 0, -0.22), mat("pouch", (0.27, 0.31, 0.19)), parent=hp)
        kn = joint(f"knee_{side}", (0, 0, -0.45), hp)
        limb(f"shin_{side}", 0.07, 0.058, 0.42, trouserD, kn)
        cyl(f"knee_pad_{side}", 0.08, 0.05, (0, -0.06, -0.02), kpad, rot=(math.pi / 2, 0, 0), verts=10, r2=0.055, parent=kn)
        cyl(f"knee_strap_{side}", 0.078, 0.02, (0, 0, -0.08), strap, verts=10, parent=kn)
        an = joint(f"ankle_{side}", (0, 0, -0.42), kn)
        box(f"boot_{side}", (0.13, 0.26, 0.16), (0, -0.04, -0.06), bootM, parent=an)
        box(f"boot_toe_{side}", (0.12, 0.1, 0.09), (0, -0.16, -0.095), bootM, parent=an)
        box(f"boot_sole_{side}", (0.14, 0.32, 0.035), (0, -0.07, -0.15), sole, parent=an)
        for k in range(4):
            box(f"lace_{side}{k}", (0.08, 0.012, 0.008), (0, -0.12 + k * 0.035, 0.0 - k * 0.02), lace, parent=an)
    save("soldier_body")

# ---------------------------------------------------------------- elevator_door (corridor)
# Origin at floor centre, faces Blender -Y. Door panels are separate nodes (door_L / door_R) for the game.
def elevator_door():
    reset(); r = root("elevator_door")
    frame, steel, steelD = mat("frame_steel", (0.28, 0.3, 0.33)), mat("door_steel", (0.6, 0.63, 0.68)), mat("door_line", (0.38, 0.4, 0.44))
    rd, rl, yel, blk = mat("rust_dark", RUST_D), mat("rust_light", RUST_L), mat("hazard_yellow", (0.95, 0.78, 0.1)), mat("hazard_black", DARK)
    glow, red = mat("button_glow", (1.0, 0.75, 0.2)), mat("button_red_glow", (1.0, 0.15, 0.1))
    for sx in (-1, 1):   # posts
        bevel_box(f"post{sx}", (0.14, 0.16, 2.45), (sx * 0.62, 0, 1.225), frame, off=0.01, parent=r)
    bevel_box("header", (1.38, 0.16, 0.22), (0, 0, 2.34), frame, off=0.01, parent=r)
    for side, sx in (("L", -1), ("R", 1)):
        d = root(f"door_{side}"); d.parent = r; d.location = (sx * 0.27, -0.02, 0)
        box(f"panel_{side}", (0.54, 0.05, 2.2), (0, 0, 1.1), steel, parent=d)
        for k in range(3):
            box(f"rib_{side}{k}", (0.02, 0.055, 2.0), (-0.15 + k * 0.15, 0, 1.1), steelD, parent=d)
        box(f"scuff_{side}", (0.3, 0.056, 0.5), (sx * -0.05, 0, 0.35), rd, parent=d)
        box(f"dent_{side}", (0.18, 0.057, 0.22), (0.05, 0, 1.3 + sx * 0.3), steelD, parent=d)
    box("seam", (0.01, 0.06, 2.2), (0, -0.02, 1.1), blk, parent=r)
    # floor indicator housing above, call panel on the right
    bevel_box("indicator_box", (0.5, 0.1, 0.2), (0, -0.06, 2.62), frame, off=0.01, parent=r)
    box("indicator_face", (0.42, 0.01, 0.12), (0, -0.115, 2.62), blk, parent=r)
    bevel_box("call_panel", (0.14, 0.05, 0.3), (0.82, -0.06, 1.25), frame, off=0.008, parent=r)
    cyl("call_up", 0.025, 0.02, (0.82, -0.09, 1.31), glow, rot=(math.pi / 2, 0, 0), verts=10, parent=r)
    cyl("call_down", 0.025, 0.02, (0.82, -0.09, 1.19), red, rot=(math.pi / 2, 0, 0), verts=10, parent=r)
    # hazard threshold stripes + rust streaks on the frame
    for k in range(7):
        box(f"haz{k}", (0.16, 0.2, 0.012), (-0.6 + k * 0.2, -0.1, 0.006), yel if k % 2 == 0 else blk, rot=(0, 0, 0.5), parent=r)
    for k, x in enumerate((-0.62, 0.62, 0.2)):
        box(f"streak{k}", (0.06, 0.165, 0.4 + k * 0.1), (x, -0.001, 1.9 - k * 0.1), rd, parent=r)
    save("elevator_door")

for f in (elevator_door, soldier_body, fp_arm, duct_run, vent_round, vent_square, vent_octagon, burst_pipe, lockers, debris_crate, fuse_alarm, danger_sign, legs_kit):
    f()
