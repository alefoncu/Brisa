import json, pathlib, math
root = pathlib.Path("Resources/Brisa.icon"); a = root / "Assets"
def svg(body): return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{body}</svg>'
blade = "M0-9C4-24 16-40 30-38 34-28 22-14 8-5z"
blades = "".join(f'<path d="{blade}" transform="rotate({i*360/7:.3f})"/>' for i in range(7))
(a/"blades.svg").write_text(svg(f'<g transform="translate(512 512) scale(6.4)" fill="#000">{blades}</g>'))
(a/"hub.svg").write_text(svg('<circle cx="512" cy="512" r="66" fill="#000"/>'))
R = 374
def pt(deg): t = math.radians(deg-90); return f"{512+R*math.cos(t):.1f} {512+R*math.sin(t):.1f}"
(a/"arc.svg").write_text(svg(f'<path d="M{pt(0)}A{R} {R} 0 1 1 {pt(250)}" fill="none" stroke="#000" stroke-width="46" stroke-linecap="round"/>'))
(a/"track.svg").write_text(svg(f'<circle cx="512" cy="512" r="{R}" fill="none" stroke="#000" stroke-width="46"/>'))
def rgb(h, al=1): return "srgb:" + ",".join(f"{int(h[i:i+2],16)/255:.5f}" for i in (0,2,4)) + f",{al:.5f}"
def spec(light, dark): return [{"value": {"solid": light}}, {"appearance": "dark", "value": {"solid": dark}}]
def layer(n, light, dark, glass): return {"image-name": n+".svg", "name": n, "glass": glass, "fill-specializations": spec(light, dark)}
def grad(top, bottom): return {"linear-gradient": [rgb(top), rgb(bottom)], "orientation": {"start": {"x":0.5,"y":0}, "stop": {"x":0.5,"y":1}}}
doc = {
  "fill-specializations": [{"value": grad("F4FAFF","A9D4F7")}, {"appearance": "dark", "value": grad("1B2D55","090F20")}],
  "groups": [
    {"layers": [layer("hub", rgb("FFFFFF"), rgb("EAFBFF"), True)], "shadow": {"kind":"neutral","opacity":0.5}, "specular": True},
    {"layers": [layer("blades", rgb("1F6FD1"), rgb("7FDcFF"), True)], "shadow": {"kind":"neutral","opacity":0.45}, "specular": True, "translucency": {"enabled": True, "value": 0.35}},
    {"layers": [layer("arc", rgb("0A93B8"), rgb("5FE3FF"), True), layer("track", rgb("1F4E8C",0.16), rgb("FFFFFF",0.13), False)], "shadow": {"kind":"neutral","opacity":0.3}, "specular": True},
  ],
  "supported-platforms": {"squares": ["macOS"]},
}
(root/"icon.json").write_text(json.dumps(doc, indent=2))
