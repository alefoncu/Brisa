#!/usr/bin/env python3
"""Genera Resources/Brisa.icon. Las aspas tienen la misma forma que el ventilador animado (FanDial.swift)."""
import json, math, pathlib
OUT = pathlib.Path(__file__).parent / "Brisa.icon"
def svg(body): return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{body}</svg>'
def P(r, a): return f"{512+r*math.sin(a):.1f} {512-r*math.cos(a):.1f}"
def blade(a0, r0, R, sweep, w0, w1, p=1.6):
    """Aspa barrida: borde de ataque curvo, punta redondeada, ángulos en grados."""
    n = 40
    lead = lambda t: math.radians(a0 + sweep * t**p)
    wid = lambda t: math.radians(w0 + (w1 - w0) * math.sin(t*math.pi/2))
    rad = lambda t: r0 + (R - r0) * t
    front = [P(rad(i/n), lead(i/n) + wid(i/n) * (1 - max(0, i/n - .82)/.18 * .12)) for i in range(n+1)]
    back = [P(rad(i/n), lead(i/n)) for i in range(n, -1, -1)]
    tip = [P(R + 14*math.sin(math.pi*i/12), lead(1) + wid(1)*.88*(1 - i/12)) for i in range(1, 12)]
    return "M" + " L".join(front + tip + back) + "Z"
def path(d): return f'<path d="{d}" stroke="#000" stroke-width="10" stroke-linejoin="round"/>'
def arc(R, a, b, w):
    """Banda rellena con puntas redondas: el .icns ignora los trazos y rellenaba el arco entero."""
    big = 1 if b - a > 180 else 0
    o, i, h = R + w/2, R - w/2, w/2
    a, b = math.radians(a), math.radians(b)
    return (f'<path d="M{P(o, a)}A{o} {o} 0 {big} 1 {P(o, b)}A{h} {h} 0 0 1 {P(i, b)}'
            f'A{i} {i} 0 {big} 0 {P(i, a)}A{h} {h} 0 0 1 {P(o, a)}Z" fill="#000"/>')
def circle(r, extra=""): return f'<circle cx="512" cy="512" r="{r}" {extra}/>'
def rgb(h, al=1): return "srgb:" + ",".join(f"{int(h[i:i+2],16)/255:.5f}" for i in (0,2,4)) + f",{al:.5f}"
def grad(a, b, al=1): return {"linear-gradient": [rgb(a, al), rgb(b, al)], "orientation": {"start": {"x":.3,"y":0}, "stop": {"x":.7,"y":1}}}
def solid(h, al=1): return {"solid": rgb(h, al)}
def layer(n, light, dark, glass=True): return {"image-name": n+".svg", "name": n, "glass": glass, "fill-specializations": [{"value": light}, {"appearance":"dark","value": dark}]}
def group(layers, shadow=.5, trans=None, blur=None):
    g = {"layers": layers, "shadow": {"kind":"neutral","opacity":shadow}, "specular": True}
    if trans is not None: g["translucency"] = {"enabled": True, "value": trans}
    if blur is not None: g["blur-material"] = blur
    return g
def write(shapes, groups, bg_light, bg_dark):
    (OUT/"Assets").mkdir(parents=True, exist_ok=True)
    for old in (OUT/"Assets").glob("*.svg"): old.unlink()
    for n, body in shapes.items(): (OUT/"Assets"/f"{n}.svg").write_text(svg(body))
    (OUT/"icon.json").write_text(json.dumps({"fill-specializations": [{"value": bg_light}, {"appearance":"dark","value": bg_dark}], "groups": groups, "supported-platforms": {"squares": ["macOS"]}}, indent=2))

# Turbina con arco de velocidad y su indicador.
end = 250
write({
  "blades": "".join(path(blade(i*360/7, 66, 290, 56, 31, 45)) for i in range(7)),
  "hub": circle(84),
  "arc": arc(376, 0, end, 52), "track": arc(376, end+16, 344, 20),
  "knob": f'<circle cx="{P(376, math.radians(end)).split()[0]}" cy="{P(376, math.radians(end)).split()[1]}" r="42"/>'},
 [group([layer("knob", solid("FFFFFF"), solid("FFFFFF"))], .7),
  group([layer("hub", solid("FFFFFF"), solid("F2FCFF"))], .6),
  group([layer("blades", grad("2BC0EC","1553D2"), grad("A6F3FF","1C9BE0"))], .55, .3),
  group([layer("arc", grad("35D0EE","2167D8"), grad("7FF0FF","2F8FF0")), layer("track", solid("1F4E8C",.2), solid("FFFFFF",.18), False)], .35)],
 grad("FFFFFF","C3E1FA"), grad("17294D","050914"))

