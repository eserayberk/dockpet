# Mor yaratık + turuncu Sparta kaskı.  Kullanım:
#   Blender -b -P build_monster.py -- <çıktı klasörü> [samples] [kare1,kare2,...]
import bpy, bmesh, sys, json, os, math
from math import radians
from mathutils import Vector, Matrix
from bpy_extras.object_utils import world_to_camera_view

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else "frames")
SAMPLES = int(argv[1]) if len(argv) > 1 else 128
ONLY = argv[2].split(",") if len(argv) > 2 else None
os.makedirs(OUT, exist_ok=True)

C = 1.25          # gövde merkezi yüksekliği
RES = 400

# ---------------------------------------------------------------- sahne
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

def srgb(h):
    def c(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (c((h >> 16) & 255), c((h >> 8) & 255), c(h & 255), 1)

def link(o, coll=None):
    (coll or scene.collection).objects.link(o)

def active(o):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)

def mat(name, color, rough=0.4, sss=0.0, coat=0.0, metal=0.0, emit=0.0, spec=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = color
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Specular IOR Level"].default_value = spec
    if sss:
        p.inputs["Subsurface Weight"].default_value = sss
        p.inputs["Subsurface Radius"].default_value = (0.6, 0.2, 0.5)
        p.inputs["Subsurface Scale"].default_value = 0.15
    if coat:
        p.inputs["Coat Weight"].default_value = coat
        p.inputs["Coat Roughness"].default_value = 0.15
    if emit:
        p.inputs["Emission Color"].default_value = color
        p.inputs["Emission Strength"].default_value = emit
    return m

def speckled_mat(name, base, spot, rough=0.5):
    m = mat(name, base, rough=rough, sss=0.25, coat=0.25)
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 7.0
    vor.inputs["Randomness"].default_value = 1.0
    nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.13
    ramp.color_ramp.elements[0].color = spot
    ramp.color_ramp.elements[1].position = 0.16
    ramp.color_ramp.elements[1].color = base
    nt.links.new(vor.outputs["Distance"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], p.inputs["Base Color"])
    return m

def sphere(name, loc, scale, material=None, seg=64, rings=40, smooth=True, coll=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if smooth:
        bpy.ops.object.shade_smooth()
    if material:
        o.data.materials.append(material)
    if coll:
        for c in o.users_collection:
            c.objects.unlink(o)
        coll.objects.link(o)
    return o

def box(name, xmin, xmax, ymin, ymax, zmin, zmax, coll=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=((xmin + xmax) / 2, (ymin + ymax) / 2, (zmin + zmax) / 2))
    o = bpy.context.active_object
    o.name = name
    o.scale = (xmax - xmin, ymax - ymin, zmax - zmin)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if coll:
        for c in o.users_collection:
            c.objects.unlink(o)
        coll.objects.link(o)
    return o

def subsurf(o, lv=2):
    m = o.modifiers.new("Subsurf", "SUBSURF")
    m.levels = 1
    m.render_levels = lv
    return m

def bisect(o, z_local, keep_above=True):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, z_local), plane_no=(0, 0, 1),
                           clear_inner=keep_above, clear_outer=not keep_above)
    bm.to_mesh(o.data)
    bm.free()

def apply_bool(target, cutter, op="DIFFERENCE"):
    active(target)
    m = target.modifiers.new("b", "BOOLEAN")
    m.operation = op
    m.object = cutter
    m.solver = "EXACT"
    bpy.ops.object.modifier_apply(modifier=m.name)

def hide(o, h=True):
    o.hide_render = h
    o.hide_viewport = h

cutters = bpy.data.collections.new("Cutters")
scene.collection.children.link(cutters)
cutters.hide_render = True

# ---------------------------------------------------------------- malzemeler
PURPLE = srgb(0x8C4FE0)
M_BODY = speckled_mat("Body", PURPLE, srgb(0xC4A0F7))
M_LIMB = mat("Limb", srgb(0x7A3FCC), rough=0.5, sss=0.25, coat=0.2)
M_HELM = mat("Helmet", srgb(0xF26A21), rough=0.28, coat=0.6, spec=0.6)
M_HELM_DK = mat("HelmetDark", srgb(0xD9561A), rough=0.3, coat=0.6)
M_EYE = mat("EyeWhite", srgb(0xFAF8FF), rough=0.12, coat=0.8, sss=0.1)
M_IRIS = mat("Iris", srgb(0x1E1030), rough=0.15, coat=1.0)
M_IRING = mat("IrisRing", srgb(0x34C6B5), rough=0.2, coat=1.0)
M_SHINE = mat("Shine", (1, 1, 1, 1), emit=6.0)
M_MOUTH = mat("Mouth", srgb(0x4A0B24), rough=0.6)
M_TOOTH = mat("Tooth", srgb(0xFFF8EC), rough=0.25, coat=0.5)
M_TONGUE = mat("Tongue", srgb(0xF2607E), rough=0.45, sss=0.3)
M_LINE = mat("Line", srgb(0x2A1240), rough=0.4)

# ---------------------------------------------------------------- gövde
body = sphere("Body", (0, 0, C), (0.95, 0.86, 1.05), M_BODY)
for v in body.data.vertices:                     # tabanı hafif düzleştir
    if v.co.z < -0.82:
        v.co.z = -0.82 + (v.co.z + 0.82) * 0.35
subsurf(body)

def body_front_y(x, z):
    """Gövde yüzeyinin (x, z) noktasındaki ön y değeri (yaklaşık)."""
    dz = (z - C) / 1.05
    r = 1 - (x / 0.95) ** 2 - dz ** 2
    return -0.86 * math.sqrt(max(r, 0.0))

# Ağız kesicileri (biri aktif olur)
MOUTH_Z = C - 0.70
grin_cut = sphere("GrinCut", (0, -0.62, MOUTH_Z), (0.37, 0.32, 0.22), M_MOUTH, smooth=False, coll=cutters)
bisect(grin_cut, 0.0, keep_above=False)          # üst yarıyı at → D şekli
bpy.context.view_layer.objects.active = grin_cut
scream_cut = sphere("ScreamCut", (0, -0.62, MOUTH_Z - 0.08), (0.2, 0.32, 0.24), M_MOUTH, smooth=False, coll=cutters)

mouth_mod = body.modifiers.new("Mouth", "BOOLEAN")
mouth_mod.operation = "DIFFERENCE"
mouth_mod.object = grin_cut
mouth_mod.solver = "EXACT"
mouth_mod.material_mode = "TRANSFER"

def tooth(name, x, ztop, h=0.11, r=0.05):
    y = body_front_y(x, ztop) + 0.06
    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=r, radius2=0.004, depth=h,
                                    location=(x, y, ztop - h / 2), rotation=(math.pi, 0, 0))
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_smooth()
    o.data.materials.append(M_TOOTH)
    return o

grin_teeth = [tooth(f"Tooth{i}", x, MOUTH_Z + 0.005) for i, x in enumerate([-0.24, -0.12, 0.0, 0.12, 0.24])]
scream_teeth = [tooth(f"Fang{i}", x, MOUTH_Z - 0.08 + 0.2, h=0.12, r=0.045) for i, x in enumerate([-0.09, 0.09])]
tongue = sphere("Tongue", (0, -0.5, MOUTH_Z - 0.16), (0.17, 0.14, 0.07), M_TONGUE)

# ---------------------------------------------------------------- kollar / bacaklar
def limb(name, length, radius):
    o = sphere(name, (0, 0, 0), (radius, radius, length / 2), M_LIMB, seg=32, rings=20)
    o.data.transform(Matrix.Translation((0, 0, -length / 2 + radius * 0.6)))   # pivot omuzda
    return o

arms = {}
for side in (-1, 1):
    a = limb(f"Arm{side}", 0.62, 0.14)
    a.location = (0.86 * side, -0.05, C - 0.25)
    arms[side] = a

legs = {}
for side in (-1, 1):
    l = sphere(f"Leg{side}", (0.4 * side, -0.05, 0.27), (0.23, 0.25, 0.3), M_LIMB, seg=32, rings=20)
    for v in l.data.vertices:
        if v.co.z < -0.2:
            v.co.z = -0.2 + (v.co.z + 0.2) * 0.4
    l.location.z = 0.235
    legs[side] = l

# ---------------------------------------------------------------- gözler
EYE_Z = C + 0.21
EYE_X = 0.34
EYE_R = 0.235
eye_parts = []
iris_pivots = {}
for side in (-1, 1):
    y = body_front_y(EYE_X, EYE_Z) + 0.12
    e = sphere(f"Eye{side}", (EYE_X * side, y, EYE_Z), (EYE_R, EYE_R * 0.8, EYE_R * 1.05), M_EYE)
    piv = bpy.data.objects.new(f"IrisPivot{side}", None)
    link(piv)
    piv.location = e.location
    ring = sphere(f"IrisRing{side}", (0, -EYE_R * 0.8 + 0.01, 0), (0.135, 0.05, 0.14), M_IRING)
    iris = sphere(f"Iris{side}", (0, -EYE_R * 0.8 - 0.012, 0), (0.085, 0.04, 0.09), M_IRIS)
    shine = sphere(f"Shine{side}", (-0.04, -EYE_R * 0.8 - 0.05, 0.05), (0.028, 0.01, 0.028), M_SHINE)
    for o in (ring, iris, shine):
        o.parent = piv
    iris_pivots[side] = piv
    eye_parts += [e, ring, iris, shine]

# kapalı göz (◡) ve sıkılmış göz (> <)
def capsule_between(name, a, b, r, material):
    a, b = Vector(a), Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r, depth=d.length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.name = name
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bpy.ops.object.shade_smooth()
    o.data.materials.append(material)
    caps = []
    for p in (a, b):
        caps.append(sphere(name + "_cap", tuple(p), (r, r, r), material, seg=16, rings=10))
    return [o] + caps

lids, squints = [], []
for side in (-1, 1):
    y = body_front_y(EYE_X, EYE_Z) - 0.1
    cx = EYE_X * side
    pts = [(cx + 0.15 * math.cos(t), y, EYE_Z - 0.02 - 0.09 * math.sin(t)) for t in [i * math.pi / 6 for i in range(7)]]
    for i in range(6):
        lids += capsule_between(f"Lid{side}_{i}", pts[i], pts[i + 1], 0.03, M_LINE)
    tip = (cx - 0.08 * side, y, EYE_Z)
    squints += capsule_between(f"SqA{side}", (cx + 0.08 * side, y, EYE_Z + 0.1), tip, 0.032, M_LINE)
    squints += capsule_between(f"SqB{side}", (cx + 0.08 * side, y, EYE_Z - 0.1), tip, 0.032, M_LINE)

# ---------------------------------------------------------------- kask
HC = C + 0.04
helm = sphere("Helmet", (0, 0, HC), (1.08, 0.99, 1.15), M_HELM, seg=96, rings=64)
bisect(helm, -0.56, keep_above=True)
sol = helm.modifiers.new("Solidify", "SOLIDIFY")
sol.thickness = 0.075
sol.offset = 1.0
sol.use_even_offset = True

helm_cuts = bpy.data.collections.new("HelmetCuts")
cutters.children.link(helm_cuts)
BAR_LO, BAR_HI = C + 0.03, C + 0.43
bar = box("Bar", -0.74, 0.74, -2.0, -0.15, BAR_LO, BAR_HI, coll=helm_cuts)
R = 2.4
bpy.ops.mesh.primitive_cylinder_add(vertices=128, radius=R, depth=5, location=(0, -1, C + 0.36 + R),
                                    rotation=(math.pi / 2, 0, 0))
arc = bpy.context.active_object
apply_bool(bar, arc)                              # üst kenar: ortası aşağı inen kemer
bpy.data.objects.remove(arc)
box("Stem", -0.12, 0.12, -2.0, -0.15, C - 1.2, BAR_LO + 0.01, coll=helm_cuts)
for side in (-1, 1):
    n = box(f"Notch{side}", -0.035, 0.035, -2.0, -0.1, -0.33, 0.33, coll=helm_cuts)
    n.rotation_euler = (0, radians(-22 * side), 0)
    n.location = (0.33 * side, 0, C - 0.27)

hb = helm.modifiers.new("Cuts", "BOOLEAN")
hb.operation = "DIFFERENCE"
hb.operand_type = "COLLECTION"
hb.collection = helm_cuts
hb.solver = "EXACT"
bev = helm.modifiers.new("Bevel", "BEVEL")
bev.width = 0.018
bev.segments = 3
bev.limit_method = "ANGLE"
bev.angle_limit = radians(35)
bev.harden_normals = True
active(helm)
try:
    bpy.ops.object.shade_auto_smooth(angle=radians(35))
except Exception as ex:
    print("auto smooth:", ex)

# sorguç (önden bakınca dar tümsek)
crest = sphere("Crest", (0, 0.02, HC + 1.12), (0.17, 0.66, 0.34), M_HELM_DK, seg=48, rings=32)
subsurf(crest, 1)
crest_base = sphere("CrestBase", (0, 0.02, HC + 1.0), (0.24, 0.7, 0.16), M_HELM_DK, seg=48, rings=32)

# ---------------------------------------------------------------- zemin gölgesi
bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, 0))
ground = bpy.context.active_object
ground.name = "Ground"
ground.is_shadow_catcher = True

# ---------------------------------------------------------------- ışık + kamera
def area(name, loc, target, energy, size, color=(1, 1, 1)):
    d = bpy.data.lights.new(name, "AREA")
    d.energy = energy
    d.size = size
    d.color = color
    o = bpy.data.objects.new(name, d)
    link(o)
    o.location = loc
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y")
    return o

area("Key", (-3.5, -5, 5.5), (0, 0, 1.2), 900, 4, (1, 0.96, 0.92))
area("Fill", (5, -4, 2), (0, 0, 1.2), 300, 4, (0.85, 0.9, 1))
area("Rim", (1.5, 5, 4.5), (0, 0, 1.4), 900, 3, (0.9, 0.85, 1))
area("Face", (0, -4, 1.1), (0, 0, 1.4), 120, 2)

world = bpy.data.worlds.new("W")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.55, 0.65, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6

cam_d = bpy.data.cameras.new("Cam")
cam_d.type = "ORTHO"
cam_d.ortho_scale = 3.7
cam = bpy.data.objects.new("Cam", cam_d)
link(cam)
cam.location = (0, -14, 1.15 + 14 * math.tan(radians(6)))
cam.rotation_euler = (radians(84), 0, 0)
scene.camera = cam

# ---------------------------------------------------------------- render ayarları
r = scene.render
r.engine = "CYCLES"
r.resolution_x = RES
r.resolution_y = RES
r.film_transparent = True
r.image_settings.file_format = "PNG"
r.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.cycles.device = "CPU"
if os.environ.get("DOCKPET_GPU"):
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for dev in prefs.devices:
        dev.use = True
    scene.cycles.device = "GPU"

# ---------------------------------------------------------------- pozlar
def pose(look=0.0, look_up=0.0, eyes="open", mouth="grin", arms_up=False, leg_up=0, shadow=True):
    for o in eye_parts:
        hide(o, eyes != "open")
    for o in lids:
        hide(o, eyes != "closed")
    for o in squints:
        hide(o, eyes != "squint")
    for side, p in iris_pivots.items():
        p.rotation_euler = (radians(look_up), 0, radians(look))
    mouth_mod.object = grin_cut if mouth == "grin" else scream_cut
    for o in grin_teeth:
        hide(o, mouth != "grin")
    for o in scream_teeth:
        hide(o, mouth != "scream")
    hide(tongue, mouth != "grin")
    for side, a in arms.items():
        a.rotation_euler = (0, radians((-135 if arms_up else -18) * side), 0)
    for side, l in legs.items():
        l.location.z = 0.235 + (0.12 if leg_up == side else 0) - (0.05 if not shadow else 0)
    hide(ground, not shadow)

FRAMES = {
    "idle":   dict(),
    "look_l": dict(look=-28),
    "look_r": dict(look=28),
    "blink":  dict(eyes="closed"),
    "walk1":  dict(look=0, leg_up=-1),
    "walk2":  dict(look=0, leg_up=1),
    "drag":   dict(eyes="squint", mouth="scream", arms_up=True, shadow=False),
    "air":    dict(look_up=-12, mouth="scream", arms_up=True, shadow=False),
}

for name, kw in FRAMES.items():
    if ONLY and name not in ONLY:
        continue
    pose(**kw)
    r.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)

# ayakların görüntüdeki satırı (üstten piksel) → uygulama hizalaması için
uv = world_to_camera_view(scene, cam, Vector((0, 0, 0)))
meta = {"size": RES, "foot_row": round((1 - uv.y) * RES, 2), "center_col": round(uv.x * RES, 2)}
with open(os.path.join(OUT, "meta.json"), "w") as f:
    json.dump(meta, f)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(OUT), "monster.blend"))
print("META", meta)
