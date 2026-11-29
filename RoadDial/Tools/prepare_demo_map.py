"""Extract only licensed road, land and water vectors from the selected R3 design.
Usage: python3 Tools/prepare_demo_map.py PATH/02-Quiet-Orbit-Navigation-Music-R3.svg
The bundled asset suffices for ordinary builds. All UI, scrims and markers are drawn in Swift.
"""
import math
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

svg = "http://www.w3.org/2000/svg"
ET.register_namespace("", svg)
source = ET.parse(sys.argv[1])
layers = next(node for node in source.iter() if node.get("clip-path") == "url(#mapCard)")
world = 256 * 2**11

def projected(lat, lon):
    return ((lon+180)/360*world, (1-math.asinh(math.tan(math.radians(lat)))/math.pi)/2*world)

a, b = projected(30.6527, 104.1291), projected(30.6293, 104.1405)
ref = projected(30.63130, 104.13892)  # the design source's (790,206) anchor
scale = max(abs(a[0]-b[0])/44, abs(a[1]-b[1])/94, world/2**21)
w, h = 242*scale, 263*scale
x = (a[0]+b[0])/2 - w*0.82 + 790-ref[0]
y = (a[1]+b[1])/2 - h*0.36 + 206-ref[1]
out = ET.Element(f"{{{svg}}}svg", width="726", height="789", viewBox=f"{x} {y} {w} {h}")
ET.SubElement(out, f"{{{svg}}}rect", x=str(x), y=str(y), width=str(w), height=str(h), fill="#1b2e24")
for layer in layers:
    if layer.get("clip-path","").startswith("url(#tile") or (layer.tag.endswith("defs") and len(layer) and layer[0].get("id","").startswith("tile")):
        out.append(layer)
assert len(out) == 9
dest = Path(__file__).resolve().parents[1] / "App/Assets.xcassets/ChengduDemo.imageset/map.svg"
ET.ElementTree(out).write(dest, encoding="utf-8", xml_declaration=True)
